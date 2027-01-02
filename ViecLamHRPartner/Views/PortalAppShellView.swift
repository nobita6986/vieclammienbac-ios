import SwiftUI

struct PortalAppShellView: View {
    let httpClient: PortalHttpClient
    let authService: PortalAuthService
    let publicJobsService: PublicJobsService
    let workerService: WorkerPortalService
    let partnerService: PartnerPortalService
    let notificationService: NotificationService
    @ObservedObject var pushManager: VlmbPushNotificationManager
    @Binding var deepLinkPath: String?

    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var themeStore: ThemeStore
    @State private var currentActor: PortalActor? = nil
    @State private var bootstrappingSession: Bool = true
    @State private var activeTab: PortalAppTab = .jobs
    @State private var sessionEpoch: Int = 0

    @State private var accountMenuOpen: Bool = false
    @State private var changePasswordOpen: Bool = false
    @State private var themePickerOpen: Bool = false
    @State private var notificationInboxOpen: Bool = false
    @State private var notificationInboxInitialTab: NotificationInboxTab = .promo
    @State private var toastState: (message: String, style: HrpToastBanner.Style)? = nil
    @State private var sessionExpiredNotice: String? = nil
    @State private var pendingPostLoginDeepLink: String? = nil
    @State private var pendingJobSlug: String? = nil
    @State private var activeIncomingRefCode: String? = nil
    @State private var activeIncomingCampaignId: String? = nil
    @State private var pendingComplaintId: String? = nil
    @State private var pendingPayrollSubTab: WorkerPayrollSubTab? = nil
    @State private var pendingSalaryAdvanceMonth: String? = nil
    @State private var workerReferralCode: String? = nil
    @State private var workerShareBaseUrl: String? = nil

    var body: some View {
        Group {
            if bootstrappingSession {
                bootstrapSplash
            } else {
                mainShell
            }
        }
        .task {
            await bootstrapSessionIfNeeded()
        }
        .task(id: currentActor?.appUserId) {
            await prefetchWorkerReferralCodeIfNeeded()
        }
        .onChange(of: deepLinkPath) { newValue in
            consumeDeepLinkIfReady(newValue)
        }
        .onChange(of: pushManager.pendingRouteAction) { _ in
            consumePendingPushRouteIfReady()
        }
        .onChange(of: bootstrappingSession) { ready in
            if !ready {
                consumeDeepLinkIfReady(deepLinkPath)
                consumePendingPushRouteIfReady()
                Task {
                    await pushManager.refreshAuthorizationStatusAndPromptIfNeeded(triggerRationale: true)
                    await pushManager.syncDeviceRegistration(force: false)
                    await pushManager.refreshUnreadCount(isWorker: currentActor?.isWorker == true)
                }
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active && !bootstrappingSession {
                Task {
                    await pushManager.refreshAuthorizationStatusAndPromptIfNeeded(triggerRationale: false)
                    await pushManager.refreshUnreadCount(isWorker: currentActor?.isWorker == true)
                }
            }
        }
        .sheet(isPresented: $notificationInboxOpen) {
            NotificationInboxView(
                notificationService: notificationService,
                pushManager: pushManager,
                isWorker: currentActor?.isWorker == true,
                initialTab: notificationInboxInitialTab,
                onOpenDeepLink: { path, campaignId in
                    if let cid = PublicJobsContract.sanitizeCampaignId(campaignId) {
                        activeIncomingCampaignId = cid
                    }
                    deepLinkPath = path
                },
                onOpenLogin: {
                    activeTab = .login
                },
                onSessionExpired: { handleSessionExpired() }
            )
            .environmentObject(themeStore)
        }
        .sheet(isPresented: $pushManager.shouldShowPermissionRationale) {
            PushPermissionRationaleSheet(
                onEnable: {
                    Task {
                        await pushManager.confirmPermissionRationaleAndRequestAuthorization()
                    }
                },
                onDismissLater: {
                    pushManager.dismissPermissionRationale()
                }
            )
            .environmentObject(themeStore)
        }
        .sheet(isPresented: $accountMenuOpen) {
            if let actor = currentActor {
                AccountMenuSheet(
                    actor: actor,
                    onNavigateTab: { tab in
                        toastState = nil
                        activeTab = tab
                    },
                    onOpenChangePassword: { changePasswordOpen = true },
                    onOpenThemePicker: { themePickerOpen = true },
                    onLogout: { performLogout() }
                )
                .environmentObject(themeStore)
            }
        }
        .sheet(isPresented: $changePasswordOpen) {
            if let actor = currentActor {
                ChangePasswordSheet(
                    authService: authService,
                    isWorkerVoluntaryNotice: actor.isWorker,
                    onSessionExpired: { handleSessionExpired() },
                    onSuccess: { msg in
                        if currentActor?.workerAccount != nil {
                            currentActor?.workerAccount?.mustChangePassword = false
                        }
                        if currentActor?.partnerAccount != nil {
                            currentActor?.partnerAccount?.mustChangePassword = false
                        }
                        sessionEpoch += 1
                        toastState = (msg, .success)
                    }
                )
                .environmentObject(themeStore)
            }
        }
        .sheet(isPresented: $themePickerOpen) {
            ThemePickerSheet()
                .environmentObject(themeStore)
        }
    }

    private var bootstrapSplash: some View {
        ZStack {
            themeStore.palette.background.ignoresSafeArea()
            VStack(spacing: 14) {
                Image("HRPLogoIcon")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 64, height: 64)
                    .padding(10)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                            .stroke(themeStore.palette.topBarBorder, lineWidth: 0.8)
                    )
                Text("Việc làm HRPartner")
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(SemanticColors.textPrimary)
                ProgressView()
                    .tint(themeStore.palette.primary)
                Text("Đang khôi phục phiên đăng nhập…")
                    .font(.caption)
                    .foregroundStyle(SemanticColors.textSecondary)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusHero)
        }
        .accessibilityIdentifier("portal_bootstrap_splash")
    }

    private var mainShell: some View {
        let visibleTabs = PortalRouteGuard.tabsForRole(currentActor)
        let effectiveTab = PortalRouteGuard.isTabAccessible(activeTab, for: currentActor)
            ? activeTab
            : PortalRouteGuard.defaultLandingTab(currentActor)
        let highlightedBottomTab: PortalAppTab = (
            effectiveTab == .workerComplaints
            || effectiveTab == .workerEpisodes
        )
            ? .workerProfile
            : effectiveTab

        return VStack(spacing: 0) {
            topBar

            ZStack(alignment: .top) {
                tabContent(for: effectiveTab)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id("\(sessionEpoch)-\(effectiveTab.rawValue)")

                if let toast = toastState {
                    HrpToastBanner(
                        message: toast.message,
                        style: toast.style,
                        onDismiss: { toastState = nil }
                    )
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            PortalBottomTabBar(
                tabs: visibleTabs,
                selectedTab: highlightedBottomTab,
                onSelect: { tab in
                    toastState = nil
                    activeTab = tab
                }
            )
        }
        .background(themeStore.palette.background)
        .animation(.easeInOut(duration: 0.2), value: toastState != nil)
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Image("HRPLogoIcon")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 30, height: 30)
                    .frame(width: 40, height: 40)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                            .stroke(themeStore.palette.topBarBorder, lineWidth: 0.8)
                    )
                    .shadow(color: Color.black.opacity(0.04), radius: 3, x: 0, y: 1)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Việc làm HRPartner")
                        .font(.system(size: 17, weight: .heavy))
                        .foregroundStyle(SemanticColors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    if let subtitle = currentActor?.headerSubtitle {
                        Text(subtitle)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(SemanticColors.textSecondary)
                            .lineLimit(1)
                            .accessibilityIdentifier("header_actor_subtitle")
                    }
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 4) {
                NotificationBellButton(
                    unreadCount: currentActor?.isWorker == true ? pushManager.unreadCount : 0
                ) {
                    notificationInboxInitialTab = (currentActor?.isWorker == true && pushManager.unreadCount > 0)
                        ? .personal
                        : .promo
                    notificationInboxOpen = true
                }

                if currentActor != nil {
                    Button {
                        HapticsManager.lightImpact()
                        accountMenuOpen = true
                    } label: {
                        Image(systemName: "line.3.horizontal")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(SemanticColors.textPrimary)
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(0.92), in: Circle())
                            .overlay(Circle().stroke(themeStore.palette.topBarBorder, lineWidth: 0.8))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityLabel("Menu tài khoản")
                    .accessibilityIdentifier("header_account_menu_button")
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .background(themeStore.palette.topBar.opacity(0.88))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(SemanticColors.borderSubtle.opacity(0.85))
                .frame(height: 0.5)
        }
    }

    @ViewBuilder
    private func tabContent(for tab: PortalAppTab) -> some View {
        switch tab {
        case .jobs:
            PublicJobsView(
                service: publicJobsService,
                workerActor: currentActor?.isWorker == true ? currentActor : nil,
                pendingDeepLinkSlug: pendingJobSlug,
                onConsumeDeepLinkSlug: { pendingJobSlug = nil },
                incomingRefCode: activeIncomingRefCode,
                incomingCampaignId: activeIncomingCampaignId,
                workerReferralCode: workerReferralCode,
                workerShareBaseUrl: workerShareBaseUrl,
                defaultBaseUrl: httpClient.normalizedBaseUrl,
                onProvinceFilterChanged: { provinceCode in
                    Task {
                        await pushManager.updatePreferredProvince(code: provinceCode)
                    }
                },
                onSessionExpired: { handleSessionExpired() }
            )
        case .intro:
            PublicIntroView()
        case .contact:
            PublicContactView()
        case .login:
            PortalLoginView(
                authService: authService,
                sessionExpiredNotice: sessionExpiredNotice,
                onLoginSuccess: { actor in
                    let pending = pendingPostLoginDeepLink
                    pendingPostLoginDeepLink = nil
                    sessionExpiredNotice = nil
                    toastState = nil
                    currentActor = actor
                    sessionEpoch += 1
                    let nav = PortalRouteGuard.resolvePostLoginNavigation(actor: actor, pendingDeepLink: pending)
                    let extras = PortalRouteGuard.parseDeepLinkExtras(pending)
                    if nav.tab == .workerComplaints {
                        pendingComplaintId = extras.complaintId
                    } else if nav.tab == .workerPayroll {
                        pendingPayrollSubTab = extras.payrollSubTab
                        pendingSalaryAdvanceMonth = extras.salaryAdvanceMonth
                    }
                    activeTab = nav.tab
                    if extras.openNotificationsInbox && nav.warningMessage == nil {
                        notificationInboxInitialTab = extras.notificationsTab ?? (actor.isWorker ? .personal : .promo)
                        notificationInboxOpen = true
                    }
                    if let warning = nav.warningMessage {
                        toastState = (warning, .warning)
                    }
                    Task {
                        await pushManager.syncDeviceRegistration(force: true)
                        await pushManager.refreshUnreadCount(isWorker: actor.isWorker)
                    }
                },
                onBrowseJobs: {
                    activeTab = .jobs
                },
                onRegisterSuccess: { registration in
                    pendingPostLoginDeepLink = nil
                    sessionExpiredNotice = nil
                    currentActor = registration.actor
                    if !registration.referralCode.isEmpty {
                        workerReferralCode = registration.referralCode
                        toastState = ("Đăng ký thành công! Mã giới thiệu của bạn: \(registration.referralCode)", .success)
                    } else {
                        toastState = ("Đăng ký tài khoản thành công!", .success)
                    }
                    sessionEpoch += 1
                    activeTab = .workerReferrals
                    Task {
                        await pushManager.syncDeviceRegistration(force: true)
                        await pushManager.refreshUnreadCount(isWorker: true)
                    }
                }
            )
        case .workerAttendance:
            WorkerAttendanceView(
                workerService: workerService,
                onSessionExpired: { handleSessionExpired() }
            )
        case .workerEpisodes:
            WorkerEpisodesView(
                workerService: workerService,
                onBack: { activeTab = .workerProfile },
                onSessionExpired: { handleSessionExpired() }
            )
        case .workerPayroll:
            WorkerPayrollView(
                workerService: workerService,
                requestedSubTab: $pendingPayrollSubTab,
                requestedAdvanceMonth: $pendingSalaryAdvanceMonth,
                onOpenComplaints: {
                    toastState = nil
                    activeTab = .workerComplaints
                },
                onSessionExpired: { handleSessionExpired() }
            )
        case .workerProfile:
            if let actor = currentActor {
                WorkerProfileView(
                    actor: actor,
                    workerService: workerService,
                    pushManager: pushManager,
                    onOpenEpisodes: {
                        toastState = nil
                        activeTab = .workerEpisodes
                    },
                    onOpenAttendance: {
                        toastState = nil
                        activeTab = .workerAttendance
                    },
                    onOpenSalaryAdvances: {
                        toastState = nil
                        pendingPayrollSubTab = .advances
                        activeTab = .workerPayroll
                    },
                    onOpenReferrals: {
                        toastState = nil
                        activeTab = .workerReferrals
                    },
                    onOpenComplaints: {
                        toastState = nil
                        activeTab = .workerComplaints
                    },
                    onOpenChangePassword: { changePasswordOpen = true },
                    onSessionExpired: { handleSessionExpired() },
                    onLogout: { performLogout() }
                )
            }
        case .workerComplaints:
            if currentActor?.isWorker == true {
                WorkerComplaintsView(
                    workerService: workerService,
                    initialComplaintId: pendingComplaintId,
                    onConsumeInitialComplaintId: { pendingComplaintId = nil },
                    onBack: { activeTab = .workerProfile },
                    onSessionExpired: { handleSessionExpired() }
                )
            }
        case .workerReferrals:
            if currentActor?.isWorker == true {
                WorkerReferralsView(
                    workerService: workerService,
                    initialReferralCode: workerReferralCode,
                    initialShareBaseUrl: workerShareBaseUrl,
                    onReferralCodeLoaded: { code, baseUrl in
                        workerReferralCode = code
                        workerShareBaseUrl = baseUrl
                    },
                    onBack: nil,
                    onSessionExpired: { handleSessionExpired() }
                )
            }
        case .partnerRecruitment:
            if currentActor?.isVendor == true {
                PartnerRecruitmentView(
                    partnerService: partnerService,
                    onSessionExpired: { handleSessionExpired() }
                )
            }
        case .partnerWorkers:
            if currentActor?.isVendor == true {
                PartnerWorkersView(
                    partnerService: partnerService,
                    onSessionExpired: { handleSessionExpired() }
                )
            }
        case .partnerFinance:
            if currentActor?.isPartner == true {
                PartnerFinanceView(
                    partnerService: partnerService,
                    onSessionExpired: { handleSessionExpired() }
                )
            }
        case .partnerProfile:
            if let actor = currentActor {
                PartnerProfileView(
                    actor: actor,
                    partnerService: partnerService,
                    pushManager: pushManager,
                    onProfileUpdated: { newName in
                        if var updated = currentActor {
                            updated.displayName = newName
                            currentActor = updated
                        }
                    },
                    onOpenChangePassword: { changePasswordOpen = true },
                    onSessionExpired: { handleSessionExpired() },
                    onLogout: { performLogout() }
                )
            }
        }
    }

    @MainActor
    private func bootstrapSessionIfNeeded() async {
        guard authService.hasStoredSessionCookies else {
            bootstrappingSession = false
            return
        }
        do {
            if let restored = try await authService.fetchSession() {
                currentActor = restored
                sessionEpoch += 1
                activeTab = PortalRouteGuard.defaultLandingTab(restored)
            }
        } catch {
            // Keep guest fallback on startup transient network error
        }
        bootstrappingSession = false
    }

    private func consumePendingPushRouteIfReady() {
        guard !bootstrappingSession,
              let routeAction = pushManager.consumePendingRouteAction() else {
            return
        }
        if let cid = routeAction.campaignId {
            activeIncomingCampaignId = cid
        }
        deepLinkPath = routeAction.deepLinkPath
    }

    private func consumeDeepLinkIfReady(_ rawPath: String?) {
        guard !bootstrappingSession, let rawPath = rawPath?.nilIfEmpty else { return }
        let extras = PortalRouteGuard.parseDeepLinkExtras(rawPath)
        if let ref = extras.referralCode {
            activeIncomingRefCode = ref
        }
        if let cid = extras.campaignId {
            activeIncomingCampaignId = cid
        }
        if let slug = extras.jobSlug {
            pendingJobSlug = slug
        }
        if let deferred = PortalRouteGuard.normalizedDeferredDeepLink(rawPath, actor: currentActor) {
            pendingPostLoginDeepLink = deferred
        }
        switch PortalRouteGuard.resolveDeepLink(rawPath, actor: currentActor) {
        case .openTab(let target):
            if target == .workerComplaints, let cid = extras.complaintId {
                pendingComplaintId = cid
            } else if target == .workerPayroll {
                pendingPayrollSubTab = extras.payrollSubTab
                pendingSalaryAdvanceMonth = extras.salaryAdvanceMonth
            }
            activeTab = target
            if extras.openNotificationsInbox {
                notificationInboxInitialTab = extras.notificationsTab
                    ?? (currentActor?.isWorker == true ? .personal : .promo)
                notificationInboxOpen = true
            }
        case .denied(let fallback, let message):
            toastState = (message, .warning)
            activeTab = fallback
        }
        deepLinkPath = nil
    }

    @MainActor
    private func prefetchWorkerReferralCodeIfNeeded() async {
        guard currentActor?.isWorker == true else {
            workerReferralCode = nil
            workerShareBaseUrl = nil
            return
        }
        do {
            let page = try await workerService.fetchReferrals(limit: 1, offset: 0)
            if !page.referralCode.isEmpty {
                workerReferralCode = page.referralCode
                workerShareBaseUrl = page.shareBaseUrl
            }
        } catch {
            // Non-blocking background prefetch; WorkerReferralsView retries on demand.
        }
    }

    @MainActor
    private func handleSessionExpired() {
        httpClient.cookieStore.clearHost(httpClient.normalizedBaseUrl)
        currentActor = nil
        pendingPostLoginDeepLink = nil
        pendingComplaintId = nil
        pendingPayrollSubTab = nil
        pendingSalaryAdvanceMonth = nil
        activeIncomingRefCode = nil
        workerReferralCode = nil
        workerShareBaseUrl = nil
        sessionEpoch += 1
        accountMenuOpen = false
        changePasswordOpen = false
        notificationInboxOpen = false
        sessionExpiredNotice = "Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại."
        toastState = nil
        activeTab = .login
        Task {
            await pushManager.handleLogoutKeepingGuestRegistration()
        }
    }

    @MainActor
    private func performLogout() {
        Task {
            await authService.logout()
            currentActor = nil
            pendingPostLoginDeepLink = nil
            pendingComplaintId = nil
            pendingPayrollSubTab = nil
            pendingSalaryAdvanceMonth = nil
            activeIncomingRefCode = nil
            workerReferralCode = nil
            workerShareBaseUrl = nil
            sessionEpoch += 1
            accountMenuOpen = false
            changePasswordOpen = false
            notificationInboxOpen = false
            sessionExpiredNotice = nil
            toastState = nil
            activeTab = .jobs
            await pushManager.handleLogoutKeepingGuestRegistration()
        }
    }
}

private struct PortalBottomTabBar: View {
    let tabs: [PortalAppTab]
    let selectedTab: PortalAppTab
    let onSelect: (PortalAppTab) -> Void

    @EnvironmentObject private var themeStore: ThemeStore

    var body: some View {
        HStack(spacing: 2) {
            ForEach(tabs) { tab in
                let selected = tab == selectedTab
                Button {
                    HapticsManager.selection()
                    onSelect(tab)
                } label: {
                    VStack(spacing: 3) {
                        ZStack {
                            // Never animate from Color.clear (transparent black); use primaryLight.opacity(0) to avoid dark flash
                            Capsule()
                                .fill(
                                    selected
                                        ? themeStore.palette.primaryLight
                                        : themeStore.palette.primaryLight.opacity(0)
                                )
                                .frame(width: 46, height: 28)

                            Image(systemName: selected ? tab.selectedSystemImage : tab.systemImage)
                                .font(.system(size: 18, weight: selected ? .semibold : .regular))
                                .foregroundStyle(selected ? themeStore.palette.primary : SemanticColors.textMuted)
                        }

                        Text(tab.label)
                            .font(.system(size: 11, weight: selected ? .bold : .medium))
                            .foregroundStyle(selected ? themeStore.palette.primary : SemanticColors.textMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .animation(.easeOut(duration: 0.16), value: selectedTab)
                .accessibilityIdentifier("bottom_nav_\(tab.rawValue)")
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
        .padding(.bottom, 2)
        .background(.ultraThinMaterial)
        .background(SemanticColors.surface.opacity(0.92))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(SemanticColors.borderSubtle.opacity(0.85))
                .frame(height: 0.5)
        }
        .accessibilityIdentifier("portal_bottom_nav_bar")
    }
}

private struct AccountMenuSheet: View {
    let actor: PortalActor
    let onNavigateTab: (PortalAppTab) -> Void
    let onOpenChangePassword: () -> Void
    let onOpenThemePicker: () -> Void
    let onLogout: () -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var themeStore: ThemeStore

    private var myWorkItems: [(tab: PortalAppTab, title: String, icon: String, id: String)] {
        if actor.isWorker {
            return [
                (.workerAttendance, "Chấm công", "clock.badge.checkmark.fill", "menu_worker_attendance"),
                (.workerEpisodes, "Lịch sử làm việc", "clock.arrow.circlepath", "menu_worker_history"),
                (.workerPayroll, "Công – Lương – Ứng lương", "wallet.pass.fill", "menu_worker_payroll"),
                (.workerReferrals, "Giới thiệu bạn bè", "person.2.fill", "menu_worker_referrals"),
                (.workerComplaints, WorkerComplaintsCopy.screenTitle, "exclamationmark.bubble.fill", "menu_worker_complaints"),
                (.workerProfile, "Hồ sơ NLĐ", "person.text.rectangle.fill", "menu_worker_profile")
            ]
        }
        if actor.isVendor {
            return [
                (.partnerRecruitment, "Tuyển dụng của tôi", "chart.bar.fill", "menu_vendor_recruitment"),
                (.partnerWorkers, "Danh sách NLĐ", "person.3.fill", "menu_vendor_workers"),
                (.partnerFinance, "Sổ công nợ", "wallet.pass.fill", "menu_vendor_finance"),
                (.partnerProfile, "Hồ sơ của tôi", "person.text.rectangle.fill", "menu_vendor_profile")
            ]
        }
        if actor.isCollaborator {
            return [
                (.partnerFinance, "Sổ công nợ", "wallet.pass.fill", "menu_ctv_finance"),
                (.partnerProfile, "Hồ sơ của tôi", "person.text.rectangle.fill", "menu_ctv_profile")
            ]
        }
        return []
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("CỔNG VIỆC LÀM")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(SemanticColors.textMuted)

                    // MANDATORY: "Việc đang tuyển" comes BEFORE "Công việc của tôi"
                    menuRow(
                        title: "Việc đang tuyển",
                        icon: "briefcase.fill",
                        highlighted: true,
                        id: "menu_public_jobs_first"
                    ) {
                        dismiss()
                        onNavigateTab(.jobs)
                    }

                    if !myWorkItems.isEmpty {
                        Divider().padding(.vertical, 4)
                        Text("CÔNG VIỆC CỦA TÔI")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(SemanticColors.textMuted)

                        ForEach(myWorkItems, id: \.id) { item in
                            menuRow(title: item.title, icon: item.icon, highlighted: false, id: item.id) {
                                dismiss()
                                onNavigateTab(item.tab)
                            }
                        }
                    }

                    Divider().padding(.vertical, 4)

                    menuRow(title: "Đổi mật khẩu", icon: "key.fill", highlighted: false, id: "menu_change_password") {
                        dismiss()
                        onOpenChangePassword()
                    }

                    menuRow(title: "Chủ đề màu sắc", icon: "paintpalette.fill", highlighted: false, id: "menu_theme_picker") {
                        dismiss()
                        onOpenThemePicker()
                    }
                }
                .padding(16)
            }
            .background(themeStore.palette.background)
            .navigationTitle(actor.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    HapticsManager.warning()
                    dismiss()
                    onLogout()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                        Text("Đăng xuất")
                            .font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(SemanticColors.dangerText)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                            .stroke(SemanticColors.dangerBorder, lineWidth: 1)
                    )
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
                .accessibilityIdentifier("account_menu_logout_button")
            }
        }
        .hrpSheetPresentation(detents: [.medium, .large])
        .accessibilityIdentifier("account_menu_dialog")
    }

    private func menuRow(
        title: String,
        icon: String,
        highlighted: Bool,
        id: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            HapticsManager.lightImpact()
            action()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(themeStore.palette.primary)
                    .frame(width: 24)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SemanticColors.textPrimary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SemanticColors.textMuted)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .frame(minHeight: 46)
            .background(
                highlighted ? themeStore.palette.primaryLight.opacity(0.75) : SemanticColors.surface,
                in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                    .stroke(SemanticColors.borderSubtle, lineWidth: 0.7)
            )
        }
        .buttonStyle(HrpPressableButtonStyle())
        .accessibilityIdentifier(id)
    }
}

private struct ThemePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var themeStore: ThemeStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(HrpPalette.all) { palette in
                        let selected = palette.id == themeStore.selectedThemeId
                        Button {
                            HapticsManager.selection()
                            themeStore.selectTheme(palette.id)
                        } label: {
                            HStack(spacing: 12) {
                                Circle()
                                    .fill(palette.primary)
                                    .frame(width: 26, height: 26)
                                    .overlay(Circle().stroke(Color.white, lineWidth: 2))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(palette.name)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(selected ? palette.primaryDark : SemanticColors.textPrimary)
                                    Text(palette.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(SemanticColors.textSecondary)
                                }
                                Spacer()
                                if selected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(palette.primary)
                                }
                            }
                            .padding(12)
                            .frame(minHeight: 54)
                            .background(
                                selected ? palette.primaryLight : SemanticColors.surface,
                                in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                    .stroke(selected ? palette.primary : SemanticColors.borderSubtle, lineWidth: selected ? 1.4 : 0.7)
                            )
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                    }
                }
                .padding(16)
            }
            .background(themeStore.palette.background)
            .navigationTitle("Chủ đề màu sắc")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
        .hrpSheetPresentation(detents: [.medium])
    }
}
