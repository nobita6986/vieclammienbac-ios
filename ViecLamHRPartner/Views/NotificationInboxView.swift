import SwiftUI
import UIKit
import UserNotifications

// MARK: - Header Bell Button

struct NotificationBellButton: View {
    let unreadCount: Int
    let action: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore

    private var badgeText: String {
        unreadCount > 99 ? "99+" : "\(unreadCount)"
    }

    var body: some View {
        Button {
            HapticsManager.lightImpact()
            action()
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: unreadCount > 0 ? "bell.badge.fill" : "bell.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SemanticColors.textPrimary)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.92), in: Circle())
                    .overlay(Circle().stroke(themeStore.palette.topBarBorder, lineWidth: 0.8))

                if unreadCount > 0 {
                    Text(badgeText)
                        .font(.system(size: 10, weight: .heavy).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, unreadCount > 9 ? 5 : 4)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(SemanticColors.dangerText, in: Capsule())
                        .overlay(Capsule().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: 4, y: -4)
                        .accessibilityIdentifier("header_notification_badge")
                }
            }
            .frame(width: 44, height: 44)
        }
        .buttonStyle(HrpPressableButtonStyle())
        .accessibilityLabel(unreadCount > 0 ? "Thông báo, có \(unreadCount) tin chưa đọc" : "Thông báo")
        .accessibilityIdentifier("header_notification_bell_button")
    }
}

// MARK: - Smart Permission Rationale Sheet

struct PushPermissionRationaleSheet: View {
    let onEnable: () -> Void
    let onDismissLater: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Image(systemName: "bell.badge.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(themeStore.palette.primary)
                        .frame(width: 76, height: 76)
                        .background(themeStore.palette.primaryLight, in: Circle())
                        .padding(.top, 8)

                    VStack(spacing: 6) {
                        Text("Bật thông báo để không bỏ lỡ quyền lợi")
                            .font(.headline.weight(.heavy))
                            .foregroundStyle(SemanticColors.textPrimary)
                            .multilineTextAlignment(.center)
                        Text("Việc làm HRPartner chỉ gửi thông báo thực sự hữu ích và bạn có thể tắt bất cứ lúc nào trong Hồ sơ.")
                            .font(.footnote)
                            .foregroundStyle(SemanticColors.textSecondary)
                            .multilineTextAlignment(.center)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        benefitRow(
                            icon: "checkmark.circle.fill",
                            color: SemanticColors.successText,
                            title: "Lịch check công & Phiếu lương",
                            subtitle: "Nhắc kịp thời khi mở cửa sổ check công, phát hành phiếu lương và đã chi lương."
                        )
                        benefitRow(
                            icon: "wallet.pass.fill",
                            color: SemanticColors.infoText,
                            title: "Ứng lương & Khiếu nại",
                            subtitle: "Báo ngay khi phiếu ứng lương được duyệt/chi tiền hoặc khiếu nại có phản hồi."
                        )
                        benefitRow(
                            icon: "flame.fill",
                            color: themeStore.palette.primary,
                            title: "Việc hot lương cao gần bạn",
                            subtitle: "Cập nhật nhanh các đơn tuyển thưởng lớn tại khu công nghiệp bạn quan tâm."
                        )
                    }
                    .padding(14)
                    .hrpCardSurface()
                }
                .padding(16)
            }
            .background(themeStore.palette.background)
            .navigationTitle("Thông báo")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    Button {
                        HapticsManager.lightImpact()
                        onEnable()
                    } label: {
                        Text("Bật thông báo ngay")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityIdentifier("push_rationale_enable_button")

                    Button {
                        HapticsManager.selection()
                        onDismissLater()
                    } label: {
                        Text("Để sau")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(SemanticColors.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 40)
                    }
                    .accessibilityIdentifier("push_rationale_later_button")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
            }
        }
        .hrpSheetPresentation(detents: [.medium, .large])
        .accessibilityIdentifier("push_permission_rationale_sheet")
    }

    private func benefitRow(icon: String, color: Color, title: String, subtitle: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(color)
                .frame(width: 28, height: 28)
                .background(color.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SemanticColors.textPrimary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(SemanticColors.textSecondary)
            }
        }
    }
}

// MARK: - Profile Notification Preferences Card (2 Toggles)

struct PushNotificationSettingsCard: View {
    @ObservedObject var pushManager: VlmbPushNotificationManager
    var idPrefix: String = "push_settings"

    @EnvironmentObject private var themeStore: ThemeStore
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HrpSectionHeading(title: "Cài đặt thông báo")

            if pushManager.authorizationStatus == .denied {
                HStack(spacing: 8) {
                    Image(systemName: "bell.slash.fill")
                        .foregroundStyle(SemanticColors.warningText)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Thông báo đang bị tắt trên iPhone")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(SemanticColors.warningText)
                        Text("Mở Cài đặt để cho phép nhận thông báo việc hot và công–lương.")
                            .font(.caption2)
                            .foregroundStyle(SemanticColors.warningText)
                    }
                    Spacer()
                    Button("Mở Cài đặt") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(themeStore.palette.primary)
                }
                .padding(10)
                .background(SemanticColors.warningBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous).stroke(SemanticColors.warningBorder, lineWidth: 0.8))
            } else if pushManager.authorizationStatus == .notDetermined {
                Button {
                    Task {
                        await pushManager.confirmPermissionRationaleAndRequestAuthorization()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "bell.badge.fill")
                            .foregroundStyle(themeStore.palette.primary)
                        Text("Bật quyền nhận thông báo đẩy trên thiết bị")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(themeStore.palette.primaryDark)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(themeStore.palette.primary)
                    }
                    .padding(10)
                    .background(themeStore.palette.primaryLight, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
            }

            Toggle(
                isOn: Binding(
                    get: { pushManager.optInPromo },
                    set: { next in
                        HapticsManager.selection()
                        Task {
                            await pushManager.updatePreferences(
                                optInPromo: next,
                                optInPersonal: pushManager.optInPersonal
                            )
                        }
                    }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Nhận tin việc hot & thưởng cao")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SemanticColors.textPrimary)
                    Text("Tin tuyển dụng mới, ưu đãi và thưởng giới thiệu (tối đa 2 tin/ngày)")
                        .font(.caption2)
                        .foregroundStyle(SemanticColors.textSecondary)
                }
            }
            .tint(themeStore.palette.primary)
            .padding(10)
            .hrpMutedTile()
            .accessibilityIdentifier("\(idPrefix)_opt_in_promo_toggle")

            Toggle(
                isOn: Binding(
                    get: { pushManager.optInPersonal },
                    set: { next in
                        HapticsManager.selection()
                        Task {
                            await pushManager.updatePreferences(
                                optInPromo: pushManager.optInPromo,
                                optInPersonal: next
                            )
                        }
                    }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Thông báo công–lương & cá nhân")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SemanticColors.textPrimary)
                    Text("Nhắc check công, phiếu lương, ứng lương, khiếu nại và giới thiệu")
                        .font(.caption2)
                        .foregroundStyle(SemanticColors.textSecondary)
                }
            }
            .tint(themeStore.palette.primary)
            .padding(10)
            .hrpMutedTile()
            .accessibilityIdentifier("\(idPrefix)_opt_in_personal_toggle")

            if let err = pushManager.lastSyncError {
                Text(err)
                    .font(.caption2)
                    .foregroundStyle(SemanticColors.dangerText)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hrpCardSurface()
        .accessibilityIdentifier("\(idPrefix)_section")
    }
}

// MARK: - 2-Tab Notification Inbox ViewModel & View

@MainActor
final class NotificationInboxViewModel: ObservableObject {
    @Published var publicItems: [PublicJobNotificationItem] = []
    @Published var loadingPublic: Bool = true
    @Published var publicError: String? = nil

    @Published var personalItems: [WorkerPersonalNotificationItem] = []
    @Published var unreadCount: Int = 0
    @Published var loadingPersonal: Bool = false
    @Published var personalError: String? = nil
    @Published var markingAllRead: Bool = false
    @Published var sessionExpired: Bool = false

    private let notificationService: NotificationService
    private let pushManager: VlmbPushNotificationManager

    init(
        notificationService: NotificationService,
        pushManager: VlmbPushNotificationManager
    ) {
        self.notificationService = notificationService
        self.pushManager = pushManager
    }

    func loadPublicNotifications() async {
        if publicItems.isEmpty {
            loadingPublic = true
        }
        publicError = nil
        defer { loadingPublic = false }
        do {
            let page = try await notificationService.fetchPublicNotifications(
                provinceCode: pushManager.preferredProvinceCode,
                limit: 30,
                offset: 0
            )
            publicItems = page.items
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            publicError = err.message
        } catch {
            publicError = "Không tải được danh sách tin mới."
        }
    }

    func loadPersonalNotifications(isWorker: Bool) async {
        guard isWorker else {
            personalItems = []
            unreadCount = 0
            loadingPersonal = false
            return
        }
        if personalItems.isEmpty {
            loadingPersonal = true
        }
        personalError = nil
        defer { loadingPersonal = false }
        do {
            let page = try await notificationService.fetchWorkerNotifications(limit: 40, offset: 0)
            personalItems = page.items
            unreadCount = page.unreadCount
            await pushManager.setUnreadCount(page.unreadCount)
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                sessionExpired = true
                return
            }
            personalError = err.message
        } catch {
            personalError = "Không tải được hộp thư cá nhân."
        }
    }

    func markRead(item: WorkerPersonalNotificationItem) async {
        guard !item.isRead else { return }
        // Optimistic update
        let nowIso = ISO8601DateFormatter().string(from: Date())
        if let idx = personalItems.firstIndex(where: { $0.notificationId == item.notificationId }) {
            let current = personalItems[idx]
            personalItems[idx] = WorkerPersonalNotificationItem(
                notificationId: current.notificationId,
                eventType: current.eventType,
                title: current.title,
                body: current.body,
                deepLinkPath: current.deepLinkPath,
                readAt: nowIso,
                createdAt: current.createdAt
            )
            let nextUnread = max(0, unreadCount - 1)
            unreadCount = nextUnread
            await pushManager.setUnreadCount(nextUnread)
        }
        do {
            if let serverUnread = try await notificationService.markWorkerNotificationRead(notificationId: item.notificationId) {
                unreadCount = serverUnread
                await pushManager.setUnreadCount(serverUnread)
            }
        } catch let err as PortalApiError where err.isSessionExpired {
            sessionExpired = true
        } catch {
            // Best-effort mark read
        }
    }

    func markAllRead() async {
        guard !markingAllRead, unreadCount > 0 else { return }
        markingAllRead = true
        defer { markingAllRead = false }
        do {
            try await notificationService.markAllWorkerNotificationsRead()
            let nowIso = ISO8601DateFormatter().string(from: Date())
            personalItems = personalItems.map { item in
                if item.isRead { return item }
                return WorkerPersonalNotificationItem(
                    notificationId: item.notificationId,
                    eventType: item.eventType,
                    title: item.title,
                    body: item.body,
                    deepLinkPath: item.deepLinkPath,
                    readAt: nowIso,
                    createdAt: item.createdAt
                )
            }
            unreadCount = 0
            await pushManager.setUnreadCount(0)
            HapticsManager.success()
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                sessionExpired = true
                return
            }
            personalError = err.message
        } catch {
            personalError = "Không thể đánh dấu đã đọc tất cả lúc này."
        }
    }
}

struct NotificationInboxView: View {
    let notificationService: NotificationService
    @ObservedObject var pushManager: VlmbPushNotificationManager
    let isWorker: Bool
    let initialTab: NotificationInboxTab
    let onOpenDeepLink: (String, String?) -> Void
    let onOpenLogin: () -> Void
    let onSessionExpired: () -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var themeStore: ThemeStore
    @StateObject private var viewModel: NotificationInboxViewModel
    @State private var selectedTab: NotificationInboxTab

    init(
        notificationService: NotificationService,
        pushManager: VlmbPushNotificationManager,
        isWorker: Bool,
        initialTab: NotificationInboxTab = .promo,
        onOpenDeepLink: @escaping (String, String?) -> Void,
        onOpenLogin: @escaping () -> Void,
        onSessionExpired: @escaping () -> Void
    ) {
        self.notificationService = notificationService
        self.pushManager = pushManager
        self.isWorker = isWorker
        self.initialTab = initialTab
        self.onOpenDeepLink = onOpenDeepLink
        self.onOpenLogin = onOpenLogin
        self.onSessionExpired = onSessionExpired
        _selectedTab = State(initialValue: initialTab)
        _viewModel = StateObject(
            wrappedValue: NotificationInboxViewModel(
                notificationService: notificationService,
                pushManager: pushManager
            )
        )
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Hộp thư thông báo", selection: $selectedTab) {
                    ForEach(NotificationInboxTab.allCases) { tab in
                        if tab == .personal && viewModel.unreadCount > 0 {
                            Text("\(tab.label) (\(viewModel.unreadCount))").tag(tab)
                        } else {
                            Text(tab.label).tag(tab)
                        }
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(themeStore.palette.background)
                .accessibilityIdentifier("notification_inbox_tab_picker")

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if selectedTab == .promo {
                            promoTabContent
                        } else {
                            personalTabContent
                        }
                    }
                    .padding(16)
                }
                .background(themeStore.palette.background)
                .refreshable {
                    if selectedTab == .promo {
                        await viewModel.loadPublicNotifications()
                    } else {
                        await viewModel.loadPersonalNotifications(isWorker: isWorker)
                    }
                }
            }
            .navigationTitle("Hộp thư thông báo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
                if selectedTab == .personal && isWorker && viewModel.unreadCount > 0 {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            Task { await viewModel.markAllRead() }
                        } label: {
                            Text(viewModel.markingAllRead ? "Đang lưu…" : "Đọc tất cả")
                                .font(.caption.weight(.bold))
                        }
                        .disabled(viewModel.markingAllRead)
                        .accessibilityIdentifier("notification_inbox_read_all_button")
                    }
                }
            }
        }
        .task {
            await viewModel.loadPublicNotifications()
            if isWorker {
                await viewModel.loadPersonalNotifications(isWorker: true)
            }
        }
        .onChange(of: viewModel.sessionExpired) { expired in
            if expired {
                dismiss()
                onSessionExpired()
            }
        }
        .hrpSheetPresentation(detents: [.large])
        .accessibilityIdentifier("notification_inbox_screen")
    }

    @ViewBuilder
    private var promoTabContent: some View {
        if viewModel.loadingPublic && viewModel.publicItems.isEmpty {
            VStack(spacing: 10) {
                ProgressView().tint(themeStore.palette.primary)
                Text("Đang tải tin việc hot & ưu đãi…")
                    .font(.footnote)
                    .foregroundStyle(SemanticColors.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 36)
            .hrpCardSurface()
        } else if let err = viewModel.publicError, viewModel.publicItems.isEmpty {
            errorState(err) {
                Task { await viewModel.loadPublicNotifications() }
            }
        } else if viewModel.publicItems.isEmpty {
            emptyState(
                icon: "megaphone",
                title: "Chưa có tin việc hot mới",
                subtitle: "Các tin việc làm nổi bật, thưởng cao và ưu đãi sẽ hiển thị tại đây."
            )
            .accessibilityIdentifier("notification_inbox_promo_empty")
        } else {
            LazyVStack(spacing: 12) {
                ForEach(viewModel.publicItems) { item in
                    promoCard(item)
                }
            }
        }
    }

    private func promoCard(_ item: PublicJobNotificationItem) -> some View {
        let cat = item.resolvedCategory
        return Button {
            HapticsManager.lightImpact()
            pushManager.trackCampaignOpenBestEffort(campaignId: item.campaignId)
            let targetPath = item.deepLinkPath?.nilIfEmpty ?? "/viec-lam"
            dismiss()
            onOpenDeepLink(targetPath, item.campaignId)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    HrpStatusBadge(
                        text: cat.label,
                        icon: cat.systemImage,
                        containerColor: themeStore.palette.primaryLight,
                        contentColor: themeStore.palette.primaryDark
                    )
                    Spacer()
                    if let ts = item.effectiveTimestamp {
                        Text(AttendanceDateUtils.formatTimestampVi(ts))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(SemanticColors.textMuted)
                    }
                }

                if let url = resolvedImageUrl(item.imageUrl) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(maxWidth: .infinity)
                                .frame(height: 140)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        default:
                            EmptyView()
                        }
                    }
                }

                Text(item.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SemanticColors.textPrimary)
                    .multilineTextAlignment(.leading)

                if !item.body.isEmpty {
                    Text(item.body)
                        .font(.caption)
                        .foregroundStyle(SemanticColors.textSecondary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(3)
                }

                HStack {
                    Text(item.ctaLabel?.nilIfEmpty ?? "Xem chi tiết")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(themeStore.palette.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(themeStore.palette.primary)
                }
                .padding(.top, 2)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .hrpCardSurface()
        }
        .buttonStyle(HrpPressableButtonStyle())
        .accessibilityIdentifier("notification_promo_card_\(item.campaignId)")
    }

    @ViewBuilder
    private var personalTabContent: some View {
        if !isWorker {
            VStack(spacing: 12) {
                Image(systemName: "person.badge.key.fill")
                    .font(.title)
                    .foregroundStyle(themeStore.palette.primary)
                Text("Đăng nhập tài khoản NLĐ")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SemanticColors.textPrimary)
                Text("Đăng nhập bằng số CCCD để xem thông báo lịch check công, phiếu lương, ứng lương và khiếu nại cá nhân.")
                    .font(.caption)
                    .foregroundStyle(SemanticColors.textSecondary)
                    .multilineTextAlignment(.center)
                Button {
                    HapticsManager.lightImpact()
                    dismiss()
                    onOpenLogin()
                } label: {
                    Text("Đăng nhập ngay")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22)
                        .frame(minHeight: 44)
                        .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .hrpCardSurface()
            .accessibilityIdentifier("notification_inbox_personal_guest_prompt")
        } else if viewModel.loadingPersonal && viewModel.personalItems.isEmpty {
            VStack(spacing: 10) {
                ProgressView().tint(themeStore.palette.primary)
                Text("Đang tải thông báo cá nhân…")
                    .font(.footnote)
                    .foregroundStyle(SemanticColors.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 36)
            .hrpCardSurface()
        } else if let err = viewModel.personalError, viewModel.personalItems.isEmpty {
            errorState(err) {
                Task { await viewModel.loadPersonalNotifications(isWorker: true) }
            }
        } else if viewModel.personalItems.isEmpty {
            emptyState(
                icon: "bell",
                title: "Bạn chưa có thông báo cá nhân",
                subtitle: "Khi có bảng công mới, phiếu lương, ứng lương hoặc phản hồi khiếu nại, thông báo sẽ hiện tại đây."
            )
            .accessibilityIdentifier("notification_inbox_personal_empty")
        } else {
            LazyVStack(spacing: 10) {
                ForEach(viewModel.personalItems) { item in
                    personalCard(item)
                }
            }
        }
    }

    private func personalCard(_ item: WorkerPersonalNotificationItem) -> some View {
        Button {
            HapticsManager.lightImpact()
            Task { await viewModel.markRead(item: item) }
            if let path = item.deepLinkPath?.nilIfEmpty {
                dismiss()
                onOpenDeepLink(path, nil)
            }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: NotificationContract.eventIcon(for: item.eventType))
                    .font(.subheadline)
                    .foregroundStyle(item.isRead ? SemanticColors.textMuted : themeStore.palette.primary)
                    .frame(width: 34, height: 34)
                    .background(
                        item.isRead ? SemanticColors.surfaceMuted : themeStore.palette.primaryLight,
                        in: Circle()
                    )

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .center, spacing: 6) {
                        if !item.isRead {
                            Circle()
                                .fill(themeStore.palette.primary)
                                .frame(width: 8, height: 8)
                        }
                        Text(item.title)
                            .font(.subheadline.weight(item.isRead ? .semibold : .bold))
                            .foregroundStyle(SemanticColors.textPrimary)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if !item.body.isEmpty {
                        Text(item.body)
                            .font(.caption)
                            .foregroundStyle(SemanticColors.textSecondary)
                            .multilineTextAlignment(.leading)
                    }

                    if let ts = item.createdAt {
                        Text(AttendanceDateUtils.formatTimestampVi(ts))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(SemanticColors.textMuted)
                    }
                }

                if item.deepLinkPath?.nilIfEmpty != nil {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(SemanticColors.textMuted)
                        .padding(.top, 4)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                item.isRead ? SemanticColors.surface : themeStore.palette.primaryLight.opacity(0.35),
                in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                    .stroke(item.isRead ? SemanticColors.borderSubtle.opacity(0.85) : themeStore.palette.primary.opacity(0.35), lineWidth: 0.8)
            )
        }
        .buttonStyle(HrpPressableButtonStyle())
        .accessibilityIdentifier("notification_personal_card_\(item.notificationId)")
    }

    private func resolvedImageUrl(_ raw: String?) -> URL? {
        guard let trimmed = raw?.nilIfEmpty else { return nil }
        if trimmed.hasPrefix("/") {
            return URL(string: "\(PortalEnvironment.defaultBaseUrl)\(trimmed)")
        }
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            return nil
        }
        return url
    }

    private func emptyState(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(SemanticColors.textMuted)
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(SemanticColors.textPrimary)
            Text(subtitle)
                .font(.footnote)
                .foregroundStyle(SemanticColors.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .hrpCardSurface()
    }

    private func errorState(_ message: String, retry: @escaping () -> Void) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title2)
                .foregroundStyle(SemanticColors.dangerText)
            Text(message)
                .font(.footnote)
                .foregroundStyle(SemanticColors.dangerText)
                .multilineTextAlignment(.center)
            Button("Thử lại", action: retry)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .frame(minHeight: 40)
                .background(themeStore.palette.primary, in: Capsule())
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .hrpCardSurface()
    }
}
