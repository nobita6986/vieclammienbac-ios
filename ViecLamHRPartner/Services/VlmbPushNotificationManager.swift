import Combine
import Foundation
import Security
import UIKit
import UserNotifications

// MARK: - Testable System Bridge for UNUserNotificationCenter & UIApplication

protocol VlmbPushSystemBridge: AnyObject {
    func setNotificationDelegate(_ delegate: UNUserNotificationCenterDelegate)
    func currentAuthorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization() async -> Bool
    func registerForRemoteNotifications()
    func setAppIconBadgeCount(_ count: Int) async
}

final class SystemVlmbPushBridge: VlmbPushSystemBridge {
    static let shared = SystemVlmbPushBridge()

    func setNotificationDelegate(_ delegate: UNUserNotificationCenterDelegate) {
        UNUserNotificationCenter.current().delegate = delegate
    }

    func currentAuthorizationStatus() async -> UNAuthorizationStatus {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus
    }

    func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])) ?? false
    }

    func registerForRemoteNotifications() {
        DispatchQueue.main.async {
            UIApplication.shared.registerForRemoteNotifications()
        }
    }

    func setAppIconBadgeCount(_ count: Int) async {
        let safeCount = max(0, count)
        if #available(iOS 17.0, *) {
            try? await UNUserNotificationCenter.current().setBadgeCount(safeCount)
        } else {
            await MainActor.run {
                UIApplication.shared.applicationIconBadgeNumber = safeCount
            }
        }
    }
}

final class NoopVlmbPushBridge: VlmbPushSystemBridge {
    var status: UNAuthorizationStatus = .notDetermined
    var grantOnRequest: Bool = true
    var requestAuthCallCount: Int = 0
    var registerRemoteCallCount: Int = 0
    var lastBadgeCount: Int? = nil

    func setNotificationDelegate(_ delegate: UNUserNotificationCenterDelegate) {}

    func currentAuthorizationStatus() async -> UNAuthorizationStatus { status }

    func requestAuthorization() async -> Bool {
        requestAuthCallCount += 1
        status = grantOnRequest ? .authorized : .denied
        return grantOnRequest
    }

    func registerForRemoteNotifications() {
        registerRemoteCallCount += 1
    }

    func setAppIconBadgeCount(_ count: Int) async {
        lastBadgeCount = max(0, count)
    }
}

// MARK: - Keychain Helper for Stable Push Device ID

protocol VlmbPushDeviceIdStore {
    func loadDeviceId() -> String?
    func saveDeviceId(_ deviceId: String)
}

final class KeychainPushDeviceIdStore: VlmbPushDeviceIdStore {
    private let service = "vn.hrp.jobs.push.device"
    private let account = "vlmb_push_device_id_v1"
    private let defaultsKey = "vlmb_push_device_id_v1"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func loadDeviceId() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        if SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
           let data = result as? Data,
           let str = String(data: data, encoding: .utf8)?.nilIfEmpty {
            if defaults.string(forKey: defaultsKey) != str {
                defaults.set(str, forKey: defaultsKey)
            }
            return str
        }
        if let fallback = defaults.string(forKey: defaultsKey)?.nilIfEmpty {
            saveToKeychain(fallback)
            return fallback
        }
        return nil
    }

    func saveDeviceId(_ deviceId: String) {
        defaults.set(deviceId, forKey: defaultsKey)
        saveToKeychain(deviceId)
    }

    private func saveToKeychain(_ value: String) {
        guard let data = value.data(using: .utf8) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
}

final class InMemoryPushDeviceIdStore: VlmbPushDeviceIdStore {
    private var stored: String?

    init(initial: String? = nil) {
        self.stored = initial
    }

    func loadDeviceId() -> String? { stored }
    func saveDeviceId(_ deviceId: String) { stored = deviceId }
}

// MARK: - VlmbPushNotificationManager

final class VlmbPushNotificationManager: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = VlmbPushNotificationManager()

    private static let optInPromoKey = "vlmb_push_opt_in_promo_v1"
    private static let optInPersonalKey = "vlmb_push_opt_in_personal_v1"
    private static let preferredProvinceCodeKey = "vlmb_push_preferred_province_code_v1"
    private static let rationaleDismissedKey = "vlmb_push_rationale_seen_v1"

    @Published var optInPromo: Bool
    @Published var optInPersonal: Bool
    @Published var preferredProvinceCode: String?
    @Published var unreadCount: Int = 0
    @Published var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published var shouldShowPermissionRationale: Bool = false
    @Published var pendingRouteAction: VlmbPushRouteAction? = nil
    @Published var isSyncingDevice: Bool = false
    @Published var lastSyncError: String? = nil
    @Published private(set) var currentDeviceTokenHex: String? = nil
    @Published private(set) var lastSyncedFingerprint: String? = nil

    private var notificationService: NotificationService?
    private let defaults: UserDefaults
    private let deviceIdStore: VlmbPushDeviceIdStore
    private let systemBridge: VlmbPushSystemBridge
    private let apnsEnvironmentProvider: () -> String
    private var cachedDeviceId: String?
    private var isConfigured: Bool = false
    private var onForegroundPushRefresh: (() -> Void)?

    init(
        notificationService: NotificationService? = nil,
        defaults: UserDefaults = .standard,
        deviceIdStore: VlmbPushDeviceIdStore = KeychainPushDeviceIdStore(),
        systemBridge: VlmbPushSystemBridge = SystemVlmbPushBridge.shared,
        apnsEnvironmentProvider: @escaping () -> String = { NotificationContract.defaultApnsEnvironment }
    ) {
        self.notificationService = notificationService
        self.defaults = defaults
        self.deviceIdStore = deviceIdStore
        self.systemBridge = systemBridge
        self.apnsEnvironmentProvider = apnsEnvironmentProvider
        self.optInPromo = defaults.object(forKey: Self.optInPromoKey) as? Bool ?? true
        self.optInPersonal = defaults.object(forKey: Self.optInPersonalKey) as? Bool ?? true
        self.preferredProvinceCode = defaults.string(forKey: Self.preferredProvinceCodeKey)?.nilIfEmpty
        super.init()
    }

    func configure(
        notificationService: NotificationService,
        onForegroundPushRefresh: (() -> Void)? = nil
    ) {
        self.notificationService = notificationService
        self.onForegroundPushRefresh = onForegroundPushRefresh
        if !isConfigured {
            isConfigured = true
            systemBridge.setNotificationDelegate(self)
        }
    }

    func getOrCreateDeviceId() -> String {
        if let cached = cachedDeviceId, !cached.isEmpty {
            return cached
        }
        if let loaded = deviceIdStore.loadDeviceId()?.nilIfEmpty {
            cachedDeviceId = loaded
            return loaded
        }
        let fresh = UUID().uuidString.lowercased()
        deviceIdStore.saveDeviceId(fresh)
        cachedDeviceId = fresh
        return fresh
    }

    @MainActor
    func refreshAuthorizationStatusAndPromptIfNeeded(triggerRationale: Bool = true) async {
        let status = await systemBridge.currentAuthorizationStatus()
        authorizationStatus = status

        switch status {
        case .authorized, .provisional, .ephemeral:
            systemBridge.registerForRemoteNotifications()
        case .notDetermined:
            let seenRationale = defaults.bool(forKey: Self.rationaleDismissedKey)
            if triggerRationale && !seenRationale {
                shouldShowPermissionRationale = true
            }
        case .denied:
            break
        @unknown default:
            break
        }
    }

    @MainActor
    func dismissPermissionRationale() {
        defaults.set(true, forKey: Self.rationaleDismissedKey)
        shouldShowPermissionRationale = false
    }

    @MainActor
    func confirmPermissionRationaleAndRequestAuthorization() async {
        defaults.set(true, forKey: Self.rationaleDismissedKey)
        shouldShowPermissionRationale = false
        let granted = await systemBridge.requestAuthorization()
        authorizationStatus = await systemBridge.currentAuthorizationStatus()
        if granted {
            systemBridge.registerForRemoteNotifications()
        }
    }

    @MainActor
    func didRegisterForRemoteNotifications(deviceToken: Data) {
        let hex = NotificationContract.encodeDeviceTokenHex(deviceToken)
        guard !hex.isEmpty else { return }
        currentDeviceTokenHex = hex
        Task {
            await syncDeviceRegistration(force: true)
        }
    }

    @MainActor
    func didFailToRegisterForRemoteNotifications(error: Error) {
        lastSyncError = error.localizedDescription
    }

    @MainActor
    func updatePreferences(optInPromo: Bool, optInPersonal: Bool) async {
        self.optInPromo = optInPromo
        self.optInPersonal = optInPersonal
        defaults.set(optInPromo, forKey: Self.optInPromoKey)
        defaults.set(optInPersonal, forKey: Self.optInPersonalKey)
        await syncDeviceRegistration(force: true)
    }

    @MainActor
    func updatePreferredProvince(code: String?) async {
        let clean = code?.nilIfEmpty
        guard clean != preferredProvinceCode else { return }
        preferredProvinceCode = clean
        if let clean {
            defaults.set(clean, forKey: Self.preferredProvinceCodeKey)
        } else {
            defaults.removeObject(forKey: Self.preferredProvinceCodeKey)
        }
        await syncDeviceRegistration(force: true)
    }

    /// Syncs device push registration (`PUT /api/public/jobs/push-devices`) for both guests and authenticated workers.
    /// When a worker logs out, calling `syncDeviceRegistration(force: true)` keeps guest registration active on the server
    /// while clearing the server-side `worker_id` link (since the session cookie is cleared).
    @MainActor
    func syncDeviceRegistration(force: Bool = false) async {
        guard let service = notificationService,
              let tokenHex = currentDeviceTokenHex?.nilIfEmpty else {
            return
        }
        let deviceId = getOrCreateDeviceId()
        let env = apnsEnvironmentProvider()
        let fingerprint = "\(deviceId)|\(tokenHex)|\(env)|\(optInPromo)|\(optInPersonal)|\(preferredProvinceCode ?? "")"
        if !force && fingerprint == lastSyncedFingerprint {
            return
        }

        isSyncingDevice = true
        lastSyncError = nil
        defer { isSyncingDevice = false }

        do {
            try await service.upsertPushDevice(
                deviceId: deviceId,
                pushTokenHex: tokenHex,
                apnsEnvironment: env,
                optInPromo: optInPromo,
                optInPersonal: optInPersonal,
                preferredProvinceCode: preferredProvinceCode
            )
            lastSyncedFingerprint = fingerprint
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            lastSyncError = err.message
        } catch {
            lastSyncError = "Không thể đồng bộ cài đặt thông báo."
        }
    }

    @MainActor
    func refreshUnreadCount(isWorker: Bool) async {
        guard isWorker, let service = notificationService else {
            await setUnreadCount(0)
            return
        }
        do {
            let page = try await service.fetchWorkerNotifications(limit: 1, offset: 0)
            await setUnreadCount(page.unreadCount)
        } catch {
            // Non-blocking background refresh
        }
    }

    @MainActor
    func setUnreadCount(_ count: Int) async {
        let safe = max(0, count)
        unreadCount = safe
        await systemBridge.setAppIconBadgeCount(safe)
    }

    @MainActor
    func handleLogoutKeepingGuestRegistration() async {
        await setUnreadCount(0)
        // Unlink worker_id while keeping guest device active for promo push, then refresh guest registration if token available
        if let service = notificationService {
            let deviceId = getOrCreateDeviceId()
            try? await service.deletePushDevice(deviceId: deviceId, keepGuest: true)
        }
        await syncDeviceRegistration(force: true)
    }

    @MainActor
    func trackCampaignOpenBestEffort(campaignId: String?) {
        guard let cleanId = PublicJobsContract.sanitizeCampaignId(campaignId),
              let service = notificationService else {
            return
        }
        let deviceId = getOrCreateDeviceId()
        Task {
            try? await service.trackCampaignOpen(campaignId: cleanId, deviceId: deviceId)
        }
    }

    @MainActor
    func consumePendingRouteAction() -> VlmbPushRouteAction? {
        let current = pendingRouteAction
        pendingRouteAction = nil
        return current
    }

    /// Processes a tapped notification payload (cold-start or warm-start). Exposed for deterministic XCTests.
    @MainActor
    func handleNotificationTap(userInfo: [AnyHashable: Any]) {
        guard let payload = VlmbPushPayload.parse(userInfo: userInfo) else { return }

        if let campaignId = payload.campaignId {
            trackCampaignOpenBestEffort(campaignId: campaignId)
        }
        if let notifId = payload.notificationId, let service = notificationService {
            Task {
                try? await service.markWorkerNotificationRead(notificationId: notifId)
            }
        }

        let resolvedPath: String
        if let path = payload.deepLinkPath?.nilIfEmpty {
            resolvedPath = path
        } else if payload.notificationId != nil {
            resolvedPath = "/worker/notifications"
        } else {
            resolvedPath = "/notifications"
        }

        pendingRouteAction = VlmbPushRouteAction(
            deepLinkPath: resolvedPath,
            campaignId: payload.campaignId,
            notificationId: payload.notificationId
        )
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let userInfo = notification.request.content.userInfo
        if let payload = VlmbPushPayload.parse(userInfo: userInfo) {
            Task { @MainActor [weak self] in
                if let badge = payload.badge {
                    await self?.setUnreadCount(badge)
                }
                self?.onForegroundPushRefresh?()
            }
        }
        completionHandler([.banner, .badge, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        Task { @MainActor [weak self] in
            self?.handleNotificationTap(userInfo: userInfo)
            completionHandler()
        }
    }
}
