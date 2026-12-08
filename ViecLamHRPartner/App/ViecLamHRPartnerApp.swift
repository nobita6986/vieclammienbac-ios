import SwiftUI

@main
struct ViecLamHRPartnerApp: App {
    @StateObject private var themeStore = ThemeStore()
    @State private var pendingDeepLinkPath: String? = nil

    private let httpClient: PortalHttpClient
    private let authService: PortalAuthService
    private let publicJobsService: PublicJobsService
    private let workerService: WorkerPortalService
    private let partnerService: PartnerPortalService

    init() {
        let cookieStore = HostScopedCookieStore()
        let client = PortalHttpClient(
            baseUrl: PortalEnvironment.defaultBaseUrl,
            cookieStore: cookieStore
        )
        self.httpClient = client
        self.authService = PortalAuthService(httpClient: client)
        self.publicJobsService = PublicJobsService(httpClient: client)
        self.workerService = WorkerPortalService(httpClient: client)
        self.partnerService = PartnerPortalService(httpClient: client)
    }

    var body: some Scene {
        WindowGroup {
            PortalAppShellView(
                httpClient: httpClient,
                authService: authService,
                publicJobsService: publicJobsService,
                workerService: workerService,
                partnerService: partnerService,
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
