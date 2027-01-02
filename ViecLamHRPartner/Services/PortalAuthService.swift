import Foundation

final class PortalAuthService {
    private let httpClient: PortalHttpClient

    init(httpClient: PortalHttpClient) {
        self.httpClient = httpClient
    }

    var hasStoredSessionCookies: Bool {
        httpClient.cookieStore.hasCookies(forBaseUrl: httpClient.normalizedBaseUrl)
    }

    func loginWorker(rawIdentifier: String, password: String) async throws -> PortalActor {
        guard let normalizedIdentifier = PortalAuthContract.normalizeWorkerIdentifier(rawIdentifier) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "WORKER_IDENTIFIER_INVALID",
                message: PortalAuthContract.workerIdentifierErrorMessage
            )
        }
        guard !password.isEmpty else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "AUTH_REQUEST_INVALID",
                message: "Vui lòng nhập mật khẩu."
            )
        }
        let payload: [String: Any] = [
            "email": normalizedIdentifier,
            "password": password,
            "login_mode": "worker"
        ]
        let (_, json) = try await httpClient.postJson("/api/auth/login", bodyJson: payload, step: "auth_login_worker")
        var actor = try PortalAuthContract.parseActorEnvelope(json)
        if var worker = actor.workerAccount {
            let resolvedPlain = worker.cccdPlain?.nilIfEmpty
                ?? (PortalAuthContract.isWorkerCccd(normalizedIdentifier) ? normalizedIdentifier : nil)
            if let resolvedPlain {
                httpClient.cookieStore.saveWorkerCccd(
                    baseUrlOrHost: httpClient.normalizedBaseUrl,
                    appUserId: actor.appUserId,
                    cccdLast4: worker.cccdLast4 ?? "",
                    cccdPlain: resolvedPlain
                )
                worker.cccdPlain = resolvedPlain
            } else if let cached = httpClient.cookieStore.loadWorkerCccd(
                baseUrlOrHost: httpClient.normalizedBaseUrl,
                appUserId: actor.appUserId,
                cccdLast4: worker.cccdLast4 ?? ""
            ) {
                worker.cccdPlain = cached
            }
            actor.workerAccount = worker
        }
        return actor
    }

    func registerWorker(
        displayName: String,
        phone: String,
        username: String,
        password: String,
        cccd: String? = nil
    ) async throws -> WorkerRegistrationResponse {
        let payload = try PortalAuthContract.buildWorkerRegistrationPayload(
            displayName: displayName,
            phone: phone,
            username: username,
            password: password,
            cccd: cccd
        )
        let (_, json) = try await httpClient.postJson(
            "/api/public/worker-register",
            bodyJson: payload,
            allowEmptySuccess: false,
            step: "auth_register_worker"
        )
        let response = try PortalAuthContract.parseWorkerRegistrationResponse(json)
        var actor = response.actor
        if var worker = actor.workerAccount, let providedCccd = payload["cccd"] as? String {
            httpClient.cookieStore.saveWorkerCccd(
                baseUrlOrHost: httpClient.normalizedBaseUrl,
                appUserId: actor.appUserId,
                cccdLast4: worker.cccdLast4 ?? "",
                cccdPlain: providedCccd
            )
            worker.cccdPlain = providedCccd
            actor.workerAccount = worker
        }
        return WorkerRegistrationResponse(
            actor: actor,
            workerAccountId: response.workerAccountId,
            workerCode: response.workerCode,
            loginUsername: response.loginUsername,
            registrationPhone: response.registrationPhone,
            referralCode: response.referralCode,
            accountOrigin: response.accountOrigin,
            cccdMasked: response.cccdMasked,
            cccdLast4: response.cccdLast4
        )
    }

    func loginPartner(rawPartnerCode: String, password: String) async throws -> PortalActor {
        let code = rawPartnerCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard PortalAuthContract.isValidPartnerCode(code) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "AUTH_REQUEST_INVALID",
                message: "Mã Vendor / CTV không hợp lệ."
            )
        }
        guard !password.isEmpty else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "AUTH_REQUEST_INVALID",
                message: "Vui lòng nhập mật khẩu."
            )
        }
        let payload: [String: Any] = [
            "email": code,
            "password": password,
            "login_mode": "partner"
        ]
        let (_, json) = try await httpClient.postJson("/api/auth/login", bodyJson: payload, step: "auth_login_partner")
        return try PortalAuthContract.parseActorEnvelope(json)
    }

    func fetchSession() async throws -> PortalActor? {
        do {
            let json = try await httpClient.getJson("/api/auth/session", step: "auth_session")
            var actor = try PortalAuthContract.parseActorEnvelope(json)
            if var worker = actor.workerAccount, worker.cccdPlain?.nilIfEmpty == nil {
                if let cached = httpClient.cookieStore.loadWorkerCccd(
                    baseUrlOrHost: httpClient.normalizedBaseUrl,
                    appUserId: actor.appUserId,
                    cccdLast4: worker.cccdLast4 ?? ""
                ) {
                    worker.cccdPlain = cached
                    actor.workerAccount = worker
                }
            }
            return actor
        } catch let apiErr as PortalApiError {
            if apiErr.isSessionExpired || apiErr.isForbidden {
                httpClient.cookieStore.clearHost(httpClient.normalizedBaseUrl)
                return nil
            }
            throw apiErr
        }
    }

    func logout() async {
        _ = try? await httpClient.postJson("/api/auth/logout", bodyJson: nil, step: "auth_logout")
        httpClient.cookieStore.clearHost(httpClient.normalizedBaseUrl)
    }

    func changePassword(
        currentPassword: String,
        newPassword: String,
        confirmPassword: String
    ) async throws {
        guard !currentPassword.isEmpty else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "PASSWORD_CHANGE_INVALID",
                message: "Vui lòng nhập mật khẩu hiện tại."
            )
        }
        guard newPassword.count >= 8 else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "PASSWORD_CHANGE_INVALID",
                message: "Mật khẩu mới phải có ít nhất 8 ký tự."
            )
        }
        guard newPassword == confirmPassword else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "PASSWORD_CHANGE_INVALID",
                message: "Xác nhận mật khẩu mới không khớp."
            )
        }
        let payload: [String: Any] = [
            "currentPassword": currentPassword,
            "newPassword": newPassword,
            "confirmPassword": confirmPassword
        ]
        _ = try await httpClient.postJson("/api/auth/change-password", bodyJson: payload, step: "auth_change_password")
    }
}
