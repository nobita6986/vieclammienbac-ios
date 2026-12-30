import SwiftUI
import UIKit

final class VlmbAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Ensure UNUserNotificationCenterDelegate is registered as early as possible for cold-start push taps
        SystemVlmbPushBridge.shared.setNotificationDelegate(VlmbPushNotificationManager.shared)
        return true
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        Task { @MainActor in
            VlmbPushNotificationManager.shared.didRegisterForRemoteNotifications(deviceToken: deviceToken)
        }
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        Task { @MainActor in
            VlmbPushNotificationManager.shared.didFailToRegisterForRemoteNotifications(error: error)
        }
    }
}

@main
struct ViecLamHRPartnerApp: App {
    @UIApplicationDelegateAdaptor(VlmbAppDelegate.self) var appDelegate
    @StateObject private var themeStore = ThemeStore()
    @StateObject private var pushManager = VlmbPushNotificationManager.shared
    @State private var pendingDeepLinkPath: String? = nil

    private let httpClient: PortalHttpClient
    private let authService: PortalAuthService
    private let publicJobsService: PublicJobsService
    private let workerService: WorkerPortalService
    private let partnerService: PartnerPortalService
    private let notificationService: NotificationService

    init() {
        let cookieStore = HostScopedCookieStore()
        let client = PortalHttpClient(
            baseUrl: PortalEnvironment.defaultBaseUrl,
            cookieStore: cookieStore
        )
        let notifService = NotificationService(httpClient: client)
        self.httpClient = client
        self.authService = PortalAuthService(httpClient: client)
        self.publicJobsService = PublicJobsService(httpClient: client)
        self.workerService = WorkerPortalService(httpClient: client)
        self.partnerService = PartnerPortalService(httpClient: client)
        self.notificationService = notifService
        VlmbPushNotificationManager.shared.configure(notificationService: notifService)
    }

    var body: some Scene {
        WindowGroup {
            PortalAppShellView(
                httpClient: httpClient,
                authService: authService,
                publicJobsService: publicJobsService,
                workerService: workerService,
                partnerService: partnerService,
                notificationService: notificationService,
                pushManager: pushManager,
                deepLinkPath: $pendingDeepLinkPath
            )
            .environmentObject(themeStore)
            .preferredColorScheme(.light)
            .tint(themeStore.palette.primary)
            .onOpenURL { url in
                if let path = PortalRouteGuard.extractDeepLinkPath(
                    from: url,
                    allowedHost: PortalEnvironment.defaultServerHost
                ) {
                    pendingDeepLinkPath = path
                }
            }
        }
    }
}
