import SwiftUI

struct WorkerProfileView: View {
    let actor: PortalActor
    let workerService: WorkerPortalService
    var onOpenReferrals: () -> Void = {}
    var onOpenComplaints: () -> Void = {}
    let onOpenChangePassword: () -> Void
    let onSessionExpired: () -> Void
    let onLogout: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore
    @State private var profile: WorkerPortalProfile? = nil
    @State private var loading: Bool = true
    @State private var errorMessage: String? = nil

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        HStack(spacing: 8) {
                            Image(systemName: "person.text.rectangle.fill")
                                .foregroundStyle(themeStore.palette.primary)
                            Text(profile?.displayName ?? actor.displayName)
                                .font(.headline.weight(.bold))
                                .foregroundStyle(SemanticColors.textPrimary)
                        }
                        Spacer()
                        HrpStatusBadge(
                            text: "Chỉ đọc",
                            icon: "lock.fill",
                            containerColor: SemanticColors.surfaceMuted,
                            contentColor: SemanticColors.textSecondary,
                            borderColor: SemanticColors.borderSubtle
                        )
                    }

                    if loading {
                        ProgressView().tint(themeStore.palette.primary)
                    } else if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(SemanticColors.dangerText)
                        Button("Thử lại") {
                            Task { await load() }
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(themeStore.palette.primary)
                    }

                    if let workerCode = profile?.workerCode?.nilIfEmpty {
                        infoRow("Mã hồ sơ NLĐ", value: workerCode)
                    }
                    let cccdValue = profile?.cccdPlain
                        ?? actor.workerAccount?.cccdDisplay
                        ?? profile?.cccdMasked
                        ?? "************"
                    infoRow("CCCD", value: cccdValue)
                    infoRow(
                        "Trạng thái",
                        value: WorkerFormatters.formatAccountStateVi(
                            profile?.accountState ?? actor.workerAccount?.accountState
                        )
                    )
                    infoRow(
                        "Hồ sơ đã xác minh",
                        value: "\(profile?.verifiedEpisodeCount ?? actor.workerAccount?.verifiedEpisodeCount ?? 0) đợt làm việc"
                    )
                    if let activated = profile?.activatedAt {
                        infoRow("Kích hoạt lúc", value: AttendanceDateUtils.formatIsoDateVi(String(activated.prefix(10))))
                    }
                }
                .padding(16)
                .hrpCardSurface()

                if profile?.mustChangePassword ?? actor.mustChangePassword {
                    HStack(spacing: 10) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(SemanticColors.infoText)
                        Text("Bạn có thể tự nguyện đổi mật khẩu bất cứ lúc nào để bảo mật tài khoản.")
                            .font(.caption)
                            .foregroundStyle(SemanticColors.infoText)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(SemanticColors.infoBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                            .stroke(SemanticColors.infoBorder, lineWidth: 0.8)
                    )
                    .accessibilityIdentifier("worker_voluntary_password_notice")
                }

                VStack(alignment: .leading, spacing: 10) {
                    HrpSectionHeading(title: "Tiện ích người lao động")

                    Button {
                        HapticsManager.lightImpact()
                        onOpenReferrals()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "person.2.fill")
                                .foregroundStyle(themeStore.palette.primary)
                                .frame(width: 34, height: 34)
                                .background(themeStore.palette.primaryLight, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Giới thiệu bạn bè")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(SemanticColors.textPrimary)
                                Text("Gửi thông tin người quen hoặc chia sẻ link tin tuyển dụng")
                                    .font(.caption)
                                    .foregroundStyle(SemanticColors.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(SemanticColors.textMuted)
                        }
                        .padding(12)
                        .frame(minHeight: 56)
                        .hrpMutedTile()
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityIdentifier("worker_profile_referrals_button")

                    Button {
                        HapticsManager.lightImpact()
                        onOpenComplaints()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.bubble.fill")
                                .foregroundStyle(SemanticColors.warningText)
                                .frame(width: 34, height: 34)
                                .background(SemanticColors.warningBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Khiếu nại / Phản ánh")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(SemanticColors.textPrimary)
                                Text("Gửi phản ánh kèm tối đa 3 ảnh, hỗ trợ bảo mật HR / BQT")
                                    .font(.caption)
                                    .foregroundStyle(SemanticColors.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(SemanticColors.textMuted)
                        }
                        .padding(12)
                        .frame(minHeight: 56)
                        .hrpMutedTile()
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityIdentifier("worker_profile_complaints_button")
                }
                .padding(14)
                .hrpCardSurface()

                Button {
                    HapticsManager.lightImpact()
                    onOpenChangePassword()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "key.fill")
                            .foregroundStyle(themeStore.palette.primary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Đổi mật khẩu (Tự nguyện)")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(SemanticColors.textPrimary)
                            Text("Cập nhật mật khẩu cá nhân của NLĐ")
                                .font(.caption)
                                .foregroundStyle(SemanticColors.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SemanticColors.textMuted)
                    }
                    .padding(14)
                    .frame(minHeight: 56)
                    .hrpCardSurface()
                }
                .buttonStyle(HrpPressableButtonStyle())
                .accessibilityIdentifier("worker_change_password_button")

                HrpContactChannelsCard(
                    title: "Liên hệ hỗ trợ HRPartner",
                    idPrefix: "worker_profile_contact"
                )

                VStack(alignment: .leading, spacing: 10) {
                    HrpSectionHeading(title: "Chủ đề màu sắc")
                    HrpThemeDotsRow(
                        selectedThemeId: themeStore.selectedThemeId,
                        onSelectTheme: { themeStore.selectTheme($0) },
                        dotSize: 30,
                        accessibilityPrefix: "account_theme_"
                    )
                    Text("Đang dùng: \(themeStore.palette.name)")
                        .font(.caption)
                        .foregroundStyle(SemanticColors.textSecondary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hrpCardSurface()
                .accessibilityIdentifier("account_theme_section")

                Button {
                    HapticsManager.warning()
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
                .buttonStyle(HrpPressableButtonStyle())
                .accessibilityIdentifier("worker_logout_button")
            }
            .padding(16)
        }
        .background(themeStore.palette.background)
        .task(id: actor.appUserId) {
            await load()
        }
        .accessibilityIdentifier("worker_profile_screen")
    }

    private func infoRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(SemanticColors.textSecondary)
            Spacer()
            Text(value)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(SemanticColors.textPrimary)
        }
    }

    @MainActor
    private func load() async {
        loading = true
        errorMessage = nil
        defer { loading = false }
        do {
            profile = try await workerService.fetchProfile()
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                onSessionExpired()
                return
            }
            errorMessage = err.message
        } catch {
            errorMessage = "Không thể tải hồ sơ người lao động."
        }
    }
}

@MainActor
final class WorkerEpisodesViewModel: ObservableObject {
    @Published var episodes: [WorkerEpisodeSummary] = []
    @Published var page: Int = 1
    @Published var pageSize: Int = 25
    @Published var total: Int = 0
    @Published var loading: Bool = true
    @Published var isLoadingMore: Bool = false
    @Published var errorMessage: String? = nil
    @Published var sessionExpired: Bool = false

    private let workerService: WorkerPortalService

    init(workerService: WorkerPortalService) {
        self.workerService = workerService
    }

    var canLoadMore: Bool {
        !loading && !isLoadingMore && episodes.count < total
    }

    func loadInitial() async {
        loading = true
        errorMessage = nil
        defer { loading = false }
        do {
            let res = try await workerService.fetchEpisodes(page: 1, pageSize: pageSize)
            episodes = res.episodes
            page = res.page
            pageSize = res.pageSize
            total = res.total
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                sessionExpired = true
                return
            }
            if err.statusCode == 404 || err.backendCode == "WORKER_EPISODE_NOT_FOUND" {
                episodes = []
                page = 1
                total = 0
                errorMessage = nil
                return
            }
            errorMessage = err.message
        } catch {
            errorMessage = "Không thể tải lịch sử làm việc."
        }
    }

    func loadMore() async {
        guard canLoadMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        let nextPage = page + 1
        do {
            let res = try await workerService.fetchEpisodes(page: nextPage, pageSize: pageSize)
            var seen = Set(episodes.map(\.entryId))
            let merged = episodes + res.episodes.filter { seen.insert($0.entryId).inserted }
            episodes = merged
            page = res.page
            pageSize = res.pageSize
            total = max(res.total, merged.count)
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                sessionExpired = true
                return
            }
            errorMessage = err.message
        } catch {
            errorMessage = "Không thể tải thêm đợt làm việc."
        }
    }
}

struct WorkerEpisodesView: View {
    let workerService: WorkerPortalService
    let onSessionExpired: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore
    @StateObject private var viewModel: WorkerEpisodesViewModel
    @State private var selectedEntryId: String? = nil

    init(workerService: WorkerPortalService, onSessionExpired: @escaping () -> Void) {
        self.workerService = workerService
        self.onSessionExpired = onSessionExpired
        _viewModel = StateObject(wrappedValue: WorkerEpisodesViewModel(workerService: workerService))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HrpSectionHeading(title: "Lịch sử làm việc")

                if viewModel.loading && viewModel.episodes.isEmpty {
                    ProgressView()
                        .tint(themeStore.palette.primary)
                        .frame(maxWidth: .infinity)
                        .padding(24)
                } else if let errorMessage = viewModel.errorMessage, viewModel.episodes.isEmpty {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(SemanticColors.dangerText)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                } else if viewModel.episodes.isEmpty {
                    Text("Chưa có lịch sử làm việc được xác nhận.")
                        .font(.footnote)
                        .foregroundStyle(SemanticColors.textSecondary)
                        .padding(16)
                        .frame(maxWidth: .infinity)
                        .hrpCardSurface()
                        .accessibilityIdentifier("worker_episodes_empty")
                } else {
                    Text("Đang hiển thị \(viewModel.episodes.count) / \(viewModel.total) đợt làm việc")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(SemanticColors.textSecondary)
                        .accessibilityIdentifier("worker_episodes_count_header")

                    ForEach(viewModel.episodes) { ep in
                        Button {
                            HapticsManager.lightImpact()
                            selectedEntryId = ep.entryId
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(ep.projectName)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(themeStore.palette.primary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    HrpStatusBadge(
                                        text: WorkerFormatters.formatEmploymentStatusVi(ep.employmentStatus),
                                        containerColor: ep.employmentStatus == "ON" ? SemanticColors.successBg : SemanticColors.surfaceMuted,
                                        contentColor: ep.employmentStatus == "ON" ? SemanticColors.successText : SemanticColors.textSecondary
                                    )
                                }
                                Text("Mã NV: \(ep.employeeCode) · \(ep.laborTypeDisplay)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(SemanticColors.textSecondary)
                                Text("Ngày vào làm: \(AttendanceDateUtils.formatIsoDateVi(ep.firstWorkDate))")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(SemanticColors.textMuted)
                                if let leaveDate = ep.leaveDate?.nilIfEmpty {
                                    Text("Ngày nghỉ: \(AttendanceDateUtils.formatIsoDateVi(leaveDate))")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(SemanticColors.textMuted)
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .hrpCardSurface()
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .accessibilityIdentifier("worker_episode_\(ep.entryId)")
                    }

                    if viewModel.canLoadMore {
                        HrpLoadMoreButton(
                            title: "Tải thêm đợt làm việc",
                            isLoading: viewModel.isLoadingMore
                        ) {
                            Task { await viewModel.loadMore() }
                        }
                        .accessibilityIdentifier("worker_episodes_load_more")
                    }
                }
            }
            .padding(16)
        }
        .background(themeStore.palette.background)
        .refreshable { await viewModel.loadInitial() }
        .task { await viewModel.loadInitial() }
        .onChange(of: viewModel.sessionExpired) { expired in
            if expired { onSessionExpired() }
        }
        .sheet(item: Binding(
            get: { selectedEntryId.map { EpisodeSheetItem(entryId: $0) } },
            set: { selectedEntryId = $0?.entryId }
        )) { item in
            WorkerEpisodeDetailSheet(
                entryId: item.entryId,
                workerService: workerService,
                onSessionExpired: onSessionExpired
            )
            .environmentObject(themeStore)
        }
        .accessibilityIdentifier("worker_episodes_screen")
    }
}

private struct EpisodeSheetItem: Identifiable {
    let entryId: String
    var id: String { entryId }
}

private struct WorkerEpisodeDetailSheet: View {
    let entryId: String
    let workerService: WorkerPortalService
    let onSessionExpired: () -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var themeStore: ThemeStore
    @State private var detail: WorkerEpisodeDetail? = nil
    @State private var loading: Bool = true
    @State private var errorMessage: String? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if loading {
                        ProgressView().tint(themeStore.palette.primary)
                            .frame(maxWidth: .infinity)
                            .padding(24)
                    } else if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(SemanticColors.dangerText)
                    } else if let d = detail {
                        VStack(alignment: .leading, spacing: 8) {
                            row("Dự án", value: d.projectName)
                            row("Mã nhân viên", value: d.employeeCode)
                            row("Hình thức", value: d.laborTypeDisplay)
                            row("Ngày vào làm", value: AttendanceDateUtils.formatIsoDateVi(d.firstWorkDate))
                            row("Trạng thái", value: WorkerFormatters.formatEmploymentStatusVi(d.employmentStatus))
                            if let eff = d.employmentStatusEffectiveDate?.nilIfEmpty {
                                row("Hiệu lực từ", value: AttendanceDateUtils.formatIsoDateVi(eff))
                            }
                            if let leave = d.leaveDate?.nilIfEmpty {
                                row("Ngày nghỉ", value: AttendanceDateUtils.formatIsoDateVi(leave))
                            }
                            if let rec = d.recruiterName?.nilIfEmpty { row("Người tuyển dụng", value: rec) }
                            row("Ngày sinh", value: d.dateOfBirth?.nilIfEmpty.map(AttendanceDateUtils.formatIsoDateVi) ?? "Chưa cập nhật")
                            row("CCCD", value: d.cccdMasked)
                            if let phone = d.phoneMasked?.nilIfEmpty { row("SĐT", value: phone) }
                            if let addr = d.addressMasked?.nilIfEmpty { row("Địa chỉ", value: addr) }
                        }
                        .padding(14)
                        .hrpCardSurface()

                        if !d.employmentStatusHistory.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                HrpSectionHeading(title: "Lịch sử trạng thái")
                                ForEach(d.employmentStatusHistory) { ev in
                                    HStack {
                                        Text(WorkerFormatters.formatEmploymentStatusVi(ev.status))
                                            .font(.caption.weight(.semibold))
                                        Spacer()
                                        Text(AttendanceDateUtils.formatIsoDateVi(ev.effectiveDate?.nilIfEmpty ?? String(ev.appliedAt.prefix(10))))
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(SemanticColors.textSecondary)
                                    }
                                    .padding(10)
                                    .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusXS)
                                }
                            }
                            .padding(14)
                            .hrpCardSurface()
                        }
                    }
                }
                .padding(16)
            }
            .background(themeStore.palette.background)
            .navigationTitle(detail?.projectName ?? "Chi tiết đợt làm việc")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
        .task(id: entryId) {
            loading = true
            defer { loading = false }
            do {
                detail = try await workerService.fetchEpisodeDetail(entryId: entryId)
            } catch is CancellationError {
                return
            } catch let err as PortalApiError {
                if err.isSessionExpired {
                    dismiss()
                    onSessionExpired()
                    return
                }
                errorMessage = err.message
            } catch {
                errorMessage = "Không thể tải chi tiết đợt làm việc."
            }
        }
        .hrpSheetPresentation(detents: [.medium, .large])
        .accessibilityIdentifier("worker_episode_detail_dialog")
    }

    private func row(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(SemanticColors.textSecondary)
            Spacer()
            Text(value)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(SemanticColors.textPrimary)
                .multilineTextAlignment(.trailing)
        }
    }
}

struct WorkerPayrollComingSoonView: View {
    let onBrowseJobs: () -> Void
    @EnvironmentObject private var themeStore: ThemeStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: "wallet.pass.fill")
                        .font(.title3)
                        .foregroundStyle(themeStore.palette.primary)
                        .frame(width: 44, height: 44)
                        .background(themeStore.palette.primaryLight, in: Circle())

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Bảng lương & Lịch sử ứng lương")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(SemanticColors.textPrimary)
                        HrpStatusBadge(
                            text: "Chờ triển khai",
                            containerColor: themeStore.palette.primaryLight,
                            contentColor: themeStore.palette.primaryDark
                        )
                    }
                }

                Text("Hai phân hệ Bảng lương hàng tháng và Lịch sử ứng lương dành cho NLĐ hiện đang ở trạng thái Chờ triển khai.")
                    .font(.footnote)
                    .foregroundStyle(SemanticColors.textSecondary)

                payrollRow(icon: "doc.text.fill", title: "Bảng lương")
                payrollRow(icon: "clock.arrow.circlepath", title: "Lịch sử ứng lương")

                Button {
                    HapticsManager.lightImpact()
                    onBrowseJobs()
                } label: {
                    Label("Xem việc đang tuyển", systemImage: "briefcase")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(themeStore.palette.primary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                .stroke(themeStore.palette.primary.opacity(0.4), lineWidth: 1)
                        )
                }
                .buttonStyle(HrpPressableButtonStyle())
                .accessibilityIdentifier("payroll_browse_jobs_button")
            }
            .padding(16)
            .hrpCardSurface()
            .padding(16)
        }
        .background(themeStore.palette.background)
        .accessibilityIdentifier("vlmb_payroll_screen")
    }

    private func payrollRow(icon: String, title: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(themeStore.palette.primary)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SemanticColors.textPrimary)
                Text("Chờ triển khai")
                    .font(.caption)
                    .foregroundStyle(SemanticColors.textMuted)
            }
            Spacer()
        }
        .padding(12)
        .hrpMutedTile()
    }
}
