import SwiftUI

struct WorkerProfileView: View {
    let actor: PortalActor
    let workerService: WorkerPortalService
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
                        infoRow("Kích hoạt lúc", value: String(activated.prefix(10)))
                    }
                }
                .padding(16)
                .hrpCardSurface()

                if actor.mustChangePassword {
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

struct WorkerEpisodesView: View {
    let workerService: WorkerPortalService
    let onSessionExpired: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore
    @State private var episodes: [WorkerEpisodeSummary] = []
    @State private var loading: Bool = true
    @State private var errorMessage: String? = nil
    @State private var selectedEntryId: String? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HrpSectionHeading(title: "Lịch sử làm việc")

                if loading {
                    ProgressView()
                        .tint(themeStore.palette.primary)
                        .frame(maxWidth: .infinity)
                        .padding(24)
                } else if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(SemanticColors.dangerText)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                } else if episodes.isEmpty {
                    Text("Chưa có lịch sử đợt làm việc nào được liên kết.")
                        .font(.footnote)
                        .foregroundStyle(SemanticColors.textSecondary)
                        .padding(16)
                        .frame(maxWidth: .infinity)
                        .hrpCardSurface()
                } else {
                    ForEach(episodes) { ep in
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
                                Text("Ngày vào làm: \(ep.firstWorkDate)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(SemanticColors.textMuted)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .hrpCardSurface()
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .accessibilityIdentifier("worker_episode_\(ep.entryId)")
                    }
                }
            }
            .padding(16)
        }
        .background(themeStore.palette.background)
        .refreshable { await load() }
        .task { await load() }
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

    @MainActor
    private func load() async {
        loading = true
        errorMessage = nil
        defer { loading = false }
        do {
            let page = try await workerService.fetchEpisodes(page: 1)
            episodes = page.episodes
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                onSessionExpired()
                return
            }
            errorMessage = err.message
        } catch {
            errorMessage = "Không thể tải lịch sử làm việc."
        }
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
                            row("Ngày vào làm", value: d.firstWorkDate)
                            row("Trạng thái", value: WorkerFormatters.formatEmploymentStatusVi(d.employmentStatus))
                            if let eff = d.employmentStatusEffectiveDate { row("Hiệu lực từ", value: eff) }
                            if let leave = d.leaveDate { row("Ngày nghỉ", value: leave) }
                            if let rec = d.recruiterName { row("Người tuyển dụng", value: rec) }
                            row("CCCD", value: d.cccdMasked)
                            if let phone = d.phoneMasked { row("SĐT", value: phone) }
                            if let addr = d.addressMasked { row("Địa chỉ", value: addr) }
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
                                        Text(ev.effectiveDate ?? String(ev.appliedAt.prefix(10)))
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
