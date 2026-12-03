import Foundation
import Security

protocol KeychainBacking {
    func loadData() -> Data?
    func saveData(_ data: Data)
    func deleteData()
}

final class SecurityKeychainBacking: KeychainBacking {
    private let service: String
    private let account: String

    init(
        service: String = "vn.com.vieclammienbac.app.portal",
        account: String = "host_scoped_cookie_store_v1"
    ) {
        self.service = service
        self.account = account
    }

    func loadData() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return data
    }

    func saveData(_ data: Data) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(addQuery as CFDictionary, nil)
        }
    }

    func deleteData() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

final class InMemoryKeychainBacking: KeychainBacking {
    private let lock = NSLock()
    private var storage: Data?

    func loadData() -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func saveData(_ data: Data) {
        lock.lock()
        defer { lock.unlock() }
        storage = data
    }

    func deleteData() {
        lock.lock()
        defer { lock.unlock() }
        storage = nil
    }
}

struct HostScopedCookie: Codable, Equatable {
    let host: String
    let path: String
    let name: String
    let value: String
    let expiresAtEpoch: TimeInterval?
    let secure: Bool
    let httpOnly: Bool
}

private struct StoredWorkerCccd: Codable, Equatable {
    let appUserId: String
    let cccdLast4: String
    let cccdPlain: String
}

private struct PersistedCookieVault: Codable {
    var cookies: [HostScopedCookie]
    var workerCccds: [String: StoredWorkerCccd]
}

/// Strictly host-only cookie store backed by iOS Keychain.
/// Any `Domain=` attribute on `Set-Cookie` is stripped so cookies on `x-ai.click`,
/// `hrpartner.vn`, and `bi.*` are never shared across hosts.
final class HostScopedCookieStore {
    private let backing: KeychainBacking
    private let nowProvider: () -> Date
    private let lock = NSLock()
    private var loaded = false
    private var cookies: [HostScopedCookie] = []
    private var workerCccds: [String: StoredWorkerCccd] = [:]

    init(
        backing: KeychainBacking = SecurityKeychainBacking(),
        nowProvider: @escaping () -> Date = { Date() }
    ) {
        self.backing = backing
        self.nowProvider = nowProvider
    }

    static func normalizeHost(_ baseUrlOrHost: String) -> String {
        let trimmed = baseUrlOrHost.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), let host = url.host, !host.isEmpty {
            return host.lowercased()
        }
        return trimmed.lowercased()
    }

    private func ensureLoadedLocked() {
        guard !loaded else { return }
        loaded = true
        guard let data = backing.loadData(), !data.isEmpty else { return }
        guard let vault = try? JSONDecoder().decode(PersistedCookieVault.self, from: data) else {
            return
        }
        let nowEpoch = nowProvider().timeIntervalSince1970
        cookies = vault.cookies.filter { cookie in
            if let exp = cookie.expiresAtEpoch {
                return exp > nowEpoch
            }
            return true
        }
        workerCccds = vault.workerCccds
    }

    private func persistLocked() {
        let nowEpoch = nowProvider().timeIntervalSince1970
        let persistable = cookies.filter { cookie in
            guard let exp = cookie.expiresAtEpoch else {
                // Keep session cookies in Keychain across app launches until explicit logout or 401
                return true
            }
            return exp > nowEpoch
        }
        let vault = PersistedCookieVault(cookies: persistable, workerCccds: workerCccds)
        if let data = try? JSONEncoder().encode(vault) {
            backing.saveData(data)
        }
    }

    func saveFromResponse(url: URL, allHeaderFields: [AnyHashable: Any]) {
        guard let rawHost = url.host?.lowercased(), !rawHost.isEmpty else { return }
        var stringHeaders: [String: String] = [:]
        for (k, v) in allHeaderFields {
            if let ks = k as? String, let vs = v as? String {
                stringHeaders[ks] = vs
            }
        }
        let parsed = HTTPCookie.cookies(withResponseHeaderFields: stringHeaders, for: url)
        let fallbackParsed = parsed.isEmpty ? parseSetCookieFallback(headers: stringHeaders, requestUrl: url) : parsed
        guard !fallbackParsed.isEmpty else { return }

        let nowEpoch = nowProvider().timeIntervalSince1970
        lock.lock()
        defer { lock.unlock() }
        ensureLoadedLocked()

        for item in fallbackParsed {
            let path = item.path.isEmpty ? "/" : item.path
            let name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }

            cookies.removeAll { $0.host == rawHost && $0.path == path && $0.name == name }

            if let exp = item.expiresDate?.timeIntervalSince1970, exp <= nowEpoch {
                continue
            }
            // Strip Domain= semantics by pinning strictly to `rawHost`
            cookies.append(
                HostScopedCookie(
                    host: rawHost,
                    path: path,
                    name: name,
                    value: item.value,
                    expiresAtEpoch: item.expiresDate?.timeIntervalSince1970,
                    secure: item.isSecure,
                    httpOnly: item.isHTTPOnly
                )
            )
        }
        persistLocked()
    }

    /// Directly saves an `HTTPCookie` as strictly host-only for `baseUrlOrHost` (ignoring `cookie.domain`).
    func saveHostOnlyCookie(_ cookie: HTTPCookie, for url: URL) {
        guard let rawHost = url.host?.lowercased(), !rawHost.isEmpty else { return }
        let nowEpoch = nowProvider().timeIntervalSince1970
        let path = cookie.path.isEmpty ? "/" : cookie.path
        let name = cookie.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }

        lock.lock()
        defer { lock.unlock() }
        ensureLoadedLocked()

        cookies.removeAll { $0.host == rawHost && $0.path == path && $0.name == name }
        if let exp = cookie.expiresDate?.timeIntervalSince1970, exp <= nowEpoch {
            persistLocked()
            return
        }
        cookies.append(
            HostScopedCookie(
                host: rawHost,
                path: path,
                name: name,
                value: cookie.value,
                expiresAtEpoch: cookie.expiresDate?.timeIntervalSince1970,
                secure: cookie.isSecure,
                httpOnly: cookie.isHTTPOnly
            )
        )
        persistLocked()
    }

    func cookies(for url: URL) -> [HostScopedCookie] {
        guard let targetHost = url.host?.lowercased(), !targetHost.isEmpty else { return [] }
        let isHttps = url.scheme?.lowercased() == "https"
        let requestPath = url.path.isEmpty ? "/" : url.path
        let nowEpoch = nowProvider().timeIntervalSince1970

        lock.lock()
        defer { lock.unlock() }
        ensureLoadedLocked()

        var expiredAny = false
        var matched: [HostScopedCookie] = []
        cookies.removeAll { cookie in
            if let exp = cookie.expiresAtEpoch, exp <= nowEpoch {
                expiredAny = true
                return true
            }
            return false
        }
        for cookie in cookies {
            guard cookie.host == targetHost else { continue }
            if cookie.secure && !isHttps { continue }
            guard Self.pathMatches(requestPath: requestPath, cookiePath: cookie.path) else { continue }
            matched.append(cookie)
        }
        if expiredAny {
            persistLocked()
        }
        return matched
    }

    func cookieHeaderValue(for url: URL) -> String? {
        let matched = cookies(for: url)
        guard !matched.isEmpty else { return nil }
        return matched.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
    }

    func hasCookies(forBaseUrl baseUrlOrHost: String) -> Bool {
        let targetHost = Self.normalizeHost(baseUrlOrHost)
        guard !targetHost.isEmpty else { return false }
        let nowEpoch = nowProvider().timeIntervalSince1970

        lock.lock()
        defer { lock.unlock() }
        ensureLoadedLocked()

        return cookies.contains { cookie in
            guard cookie.host == targetHost else { return false }
            if let exp = cookie.expiresAtEpoch {
                return exp > nowEpoch
            }
            return true
        }
    }

    func cookieNames(forHost host: String) -> Set<String> {
        let target = Self.normalizeHost(host)
        lock.lock()
        defer { lock.unlock() }
        ensureLoadedLocked()
        return Set(cookies.filter { $0.host == target }.map(\.name))
    }

    func saveWorkerCccd(baseUrlOrHost: String, appUserId: String, cccdLast4: String, cccdPlain: String) {
        let host = Self.normalizeHost(baseUrlOrHost)
        let uid = appUserId.trimmingCharacters(in: .whitespacesAndNewlines)
        let plain = cccdPlain.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty, !uid.isEmpty, !plain.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        ensureLoadedLocked()
        workerCccds[host] = StoredWorkerCccd(
            appUserId: uid,
            cccdLast4: cccdLast4.trimmingCharacters(in: .whitespacesAndNewlines),
            cccdPlain: plain
        )
        persistLocked()
    }

    func loadWorkerCccd(baseUrlOrHost: String, appUserId: String, cccdLast4: String) -> String? {
        let host = Self.normalizeHost(baseUrlOrHost)
        let uid = appUserId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty, !uid.isEmpty else { return nil }
        lock.lock()
        defer { lock.unlock() }
        ensureLoadedLocked()
        guard let stored = workerCccds[host], stored.appUserId == uid else { return nil }
        let cleanLast4 = cccdLast4.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanLast4.isEmpty && !stored.cccdLast4.isEmpty && stored.cccdLast4 != cleanLast4 {
            return nil
        }
        return stored.cccdPlain
    }

    func clearHost(_ baseUrlOrHost: String) {
        let targetHost = Self.normalizeHost(baseUrlOrHost)
        guard !targetHost.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        ensureLoadedLocked()
        let beforeCount = cookies.count
        cookies.removeAll { $0.host == targetHost }
        let removedCccd = workerCccds.removeValue(forKey: targetHost) != nil
        if cookies.count != beforeCount || removedCccd {
            persistLocked()
        }
    }

    func clearAll() {
        lock.lock()
        defer { lock.unlock() }
        loaded = true
        cookies.removeAll()
        workerCccds.removeAll()
        backing.deleteData()
    }

    private static func pathMatches(requestPath: String, cookiePath: String) -> Bool {
        if requestPath == cookiePath { return true }
        if !requestPath.hasPrefix(cookiePath) { return false }
        if cookiePath.hasSuffix("/") { return true }
        let nextIndex = requestPath.index(requestPath.startIndex, offsetBy: cookiePath.count)
        return nextIndex < requestPath.endIndex && requestPath[nextIndex] == "/"
    }

    /// Fallback parser when `HTTPCookie.cookies(withResponseHeaderFields:for:)` rejects a cookie
    /// whose `Domain=` attribute does not match strict RFC rules; we still strip `Domain=` to host-only.
    private func parseSetCookieFallback(headers: [String: String], requestUrl: URL) -> [HTTPCookie] {
        guard let rawSetCookie = headers.first(where: { $0.key.caseInsensitiveCompare("Set-Cookie") == .orderedSame })?.value,
              !rawSetCookie.isEmpty else {
            return []
        }
        // Rewrite Domain= attributes to request host so Foundation parses attributes cleanly, then we strip to host-only.
        let parts = rawSetCookie.split(separator: ";").map { String($0).trimmingCharacters(in: .whitespaces) }
        guard let first = parts.first, let eqIdx = first.firstIndex(of: "=") else { return [] }
        let name = String(first[..<eqIdx]).trimmingCharacters(in: .whitespaces)
        let value = String(first[first.index(after: eqIdx)...]).trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return [] }

        var path = "/"
        var secure = false
        var httpOnly = false
        var expiresDate: Date?
        for attr in parts.dropFirst() {
            let lower = attr.lowercased()
            if lower == "secure" {
                secure = true
            } else if lower == "httponly" {
                httpOnly = true
            } else if lower.hasPrefix("path=") {
                let p = String(attr.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                if !p.isEmpty { path = p }
            } else if lower.hasPrefix("max-age="),
                      let sec = TimeInterval(String(attr.dropFirst(8)).trimmingCharacters(in: .whitespaces)) {
                expiresDate = nowProvider().addingTimeInterval(sec)
            }
        }
        var props: [HTTPCookiePropertyKey: Any] = [
            .name: name,
            .value: value,
            .domain: requestUrl.host ?? "",
            .path: path
        ]
        if secure { props[.secure] = "TRUE" }
        if httpOnly { props[HTTPCookiePropertyKey("HttpOnly")] = "TRUE" }
        if let expiresDate { props[.expires] = expiresDate }
        return HTTPCookie(properties: props).map { [$0] } ?? []
    }
}
