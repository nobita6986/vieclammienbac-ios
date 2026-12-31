import SwiftUI

struct PartnerProfileView: View {
    let actor: PortalActor
    let partnerService: PartnerPortalService
    @ObservedObject var pushManager: VlmbPushNotificationManager = .shared
    let onProfileUpdated: (String) -> Void
    let onOpenChangePassword: () -> Void
    let onSessionExpired: () -> Void
    let onLogout: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore
    @State private var profile: PartnerProfile? = nil
    @State private var displayNameInput: String = ""
    @State private var phoneInput: String = ""
    @State private var addressInput: String = ""
    @State private var loading: Bool = true
    @State private var saving: Bool = false
    @State private var errorMessage: String? = nil
    @State private var successMessage: String? = nil
    @State private var idempotencyKey: String = PublicJobsContract.newIdempotencyKey()

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        HStack(spacing: 8) {
                            Image(systemName: "person.text.rectangle.fill")
                                .foregroundStyle(themeStore.palette.primary)
                            Text("Hồ sơ của tôi")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(SemanticColors.textPrimary)
                        }
                        Spacer()
                        HrpStatusBadge(
                            text: "\(actor.role?.badgeLabel ?? "Đối tác") · \(profile?.partnerCode.nilIfEmpty ?? actor.partnerAccount?.partnerCode ?? "")",
                            containerColor: themeStore.palette.primaryLight,
                            contentColor: themeStore.palette.primaryDark
                        )
                    }

                    if loading {
                        ProgressView().tint(themeStore.palette.primary)
                    } else {
                        field("Tên hiển thị", text: $displayNameInput, id: "partner_profile_display_name")
                        field("Số điện thoại", text: $phoneInput, keyboard: .phonePad, id: "partner_profile_phone")
                        field("Địa chỉ", text: $addressInput, id: "partner_profile_address")

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.caption)
                                .foregroundStyle(SemanticColors.dangerText)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }

                        if let successMessage {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(SemanticColors.successText)
                                Text(successMessage)
                                    .font(.caption)
                                    .foregroundStyle(SemanticColors.successText)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.successBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            .accessibilityIdentifier("partner_profile_save_success")
                        }

                        Button {
                            saveProfile()
                        } label: {
                            HStack(spacing: 8) {
                                if saving { ProgressView().tint(.white) }
                                Text(saving ? "Đang lưu…" : "Lưu thay đổi")
                                    .font(.subheadline.weight(.bold))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .disabled(saving || profile == nil || displayNameInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("partner_profile_save_button")
                    }
                }
                .padding(16)
                .hrpCardSurface()

                if actor.mustChangePassword {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(SemanticColors.warningText)
                        Text("Vui lòng đổi mật khẩu mặc định để bảo mật tài khoản đối tác.")
                            .font(.caption)
                            .foregroundStyle(SemanticColors.warningText)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(SemanticColors.warningBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                            .stroke(SemanticColors.warningBorder, lineWidth: 0.8)
                    )
                    .accessibilityIdentifier("partner_must_change_password_notice")
                }

                Button {
                    HapticsManager.lightImpact()
                    onOpenChangePassword()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "key.fill")
                            .foregroundStyle(themeStore.palette.primary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Đổi mật khẩu")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(SemanticColors.textPrimary)
                            Text("Cập nhật mật khẩu tài khoản đối tác")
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
                .accessibilityIdentifier("partner_change_password_button")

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

                PushNotificationSettingsCard(
                    pushManager: pushManager,
                    idPrefix: "partner_profile_push"
                )

                PortalLegalLinksCard(
                    title: "Pháp lý & Bảo mật",
                    baseUrl: PortalEnvironment.defaultBaseUrl,
                    idPrefix: "partner_profile_legal"
                )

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
                .accessibilityIdentifier("partner_logout_button")
            }
            .padding(16)
        }
        .background(themeStore.palette.background)
        .scrollDismissesKeyboard(.interactively)
        .dismissKeyboardOnTapOutside()
        .task(id: actor.appUserId) {
            displayNameInput = actor.displayName
            await load()
        }
        .accessibilityIdentifier("partner_profile_screen")
    }

    private func field(_ label: String, text: Binding<String>, keyboard: UIKeyboardType = .default, id: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(SemanticColors.textSecondary)
            TextField(label, text: text)
                .keyboardType(keyboard)
                .disabled(saving)
                .onChange(of: text.wrappedValue) { _ in
                    errorMessage = nil
                    successMessage = nil
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                        .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                )
                .accessibilityIdentifier(id)
        }
    }

    @MainActor
    private func load() async {
        loading = true
        errorMessage = nil
        defer { loading = false }
        do {
            let loaded = try await partnerService.fetchProfile()
            profile = loaded
            displayNameInput = loaded.displayName
            phoneInput = loaded.phone
            addressInput = loaded.address
            idempotencyKey = PublicJobsContract.newIdempotencyKey()
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                onSessionExpired()
                return
            }
            errorMessage = err.message
        } catch {
            errorMessage = "Không thể tải hồ sơ đối tác."
        }
    }

    private func saveProfile() {
        guard !saving, let currentVersion = profile?.version else { return }
        saving = true
        errorMessage = nil
        successMessage = nil
        let key = idempotencyKey
        Task {
            defer { saving = false }
            do {
                let updated = try await partnerService.updateProfile(
                    displayName: displayNameInput,
                    address: addressInput,
                    phone: phoneInput,
                    expectedVersion: currentVersion,
                    idempotencyKey: key
                )
                profile = updated
                idempotencyKey = PublicJobsContract.newIdempotencyKey()
                successMessage = "Đã cập nhật hồ sơ."
                HapticsManager.success()
                onProfileUpdated(updated.displayName)
            } catch let err as PortalApiError {
                if err.isSessionExpired {
                    onSessionExpired()
                    return
                }
                HapticsManager.error()
                errorMessage = err.message
            } catch {
                HapticsManager.error()
                errorMessage = "Không thể lưu hồ sơ. Vui lòng thử lại."
            }
        }
    }
}

struct PartnerRecruitmentView: View {
    let partnerService: PartnerPortalService
    let onSessionExpired: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore
    @State private var groupBy: String = "month"
    @State private var selectedProjectId: String? = nil
    @State private var summary: PartnerRecruitmentSummary? = nil
    @State private var loading: Bool = true
    @State private var errorMessage: String? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    HrpSectionHeading(title: "Tuyển dụng của tôi")

                    Picker("Nhóm theo", selection: $groupBy) {
                        Text("Theo tháng").tag("month")
                        Text("Theo ngày").tag("day")
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: groupBy) { _ in HapticsManager.selection() }

                    if let projects = summary?.availableProjects, !projects.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                chip(title: "Tất cả dự án", selected: selectedProjectId == nil) {
                                    selectedProjectId = nil
                                }
                                ForEach(projects) { proj in
                                    chip(
                                        title: "\(proj.projectName) (\(proj.workerCount))",
                                        selected: selectedProjectId == proj.projectId
                                    ) {
                                        selectedProjectId = proj.projectId
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(14)
                .hrpCardSurface()

                if loading {
                    ProgressView().tint(themeStore.palette.primary)
                        .frame(maxWidth: .infinity)
                        .padding(24)
                } else if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(SemanticColors.dangerText)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                } else if let data = summary {
                    HStack(spacing: 8) {
                        kpiCard("Tổng NLĐ", value: "\(data.totalWorkers)", color: themeStore.palette.primary)
                        kpiCard("Đang làm", value: "\(data.onCount)", color: SemanticColors.successText)
                        kpiCard("Đã nghỉ", value: "\(data.offCount)", color: SemanticColors.textSecondary)
                    }

                    if !data.byProject.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HrpSectionHeading(title: "Theo dự án")
                            ForEach(data.byProject) { row in
                                HStack {
                                    Text(row.projectName)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(SemanticColors.textPrimary)
                                    Spacer()
                                    Text("\(row.onCount)/\(row.totalWorkers) ON")
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .foregroundStyle(SemanticColors.successText)
                                }
                                .padding(10)
                                .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusXS)
                            }
                        }
                        .padding(14)
                        .hrpCardSurface()
                    }

                    if !data.byPeriod.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HrpSectionHeading(title: data.groupBy == "day" ? "Theo ngày" : "Theo tháng")
                            ForEach(data.byPeriod) { row in
                                HStack {
                                    Text(row.periodKey)
                                        .font(.caption.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(SemanticColors.textPrimary)
                                    Spacer()
                                    Text("\(row.totalWorkers) NLĐ (ON \(row.onCount))")
                                        .font(.caption.monospacedDigit())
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
        .task(id: "\(groupBy)|\(selectedProjectId ?? "")") {
            await load()
        }
        .accessibilityIdentifier("partner_recruitment_screen")
    }

    private func chip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            HapticsManager.selection()
            action()
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(selected ? themeStore.palette.primaryDark : SemanticColors.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    selected ? themeStore.palette.primaryLight : SemanticColors.surfaceMuted,
                    in: Capsule()
                )
                .overlay(
                    Capsule().stroke(selected ? themeStore.palette.primary : SemanticColors.borderSubtle, lineWidth: 0.8)
                )
        }
    }

    private func kpiCard(_ label: String, value: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title3.weight(.heavy).monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.caption2)
                .foregroundStyle(SemanticColors.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(12)
        .hrpCardSurface()
    }

    @MainActor
    private func load() async {
        loading = true
        errorMessage = nil
        defer { loading = false }
        do {
            summary = try await partnerService.fetchRecruitmentSummary(
                projectId: selectedProjectId,
                groupBy: groupBy
            )
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                onSessionExpired()
                return
            }
            errorMessage = err.message
        } catch {
            errorMessage = "Không thể tải số liệu tuyển dụng Vendor."
        }
    }
}

struct PartnerWorkersView: View {
    let partnerService: PartnerPortalService
    let onSessionExpired: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore
    @State private var searchInput: String = ""
    @State private var searchQuery: String = ""
    @State private var page: Int = 1
    @State private var workersPage: PartnerWorkersPage? = nil
    @State private var loading: Bool = true
    @State private var errorMessage: String? = nil

    private var totalPages: Int {
        guard let wp = workersPage else { return 1 }
        return PartnerWorkersPagination.totalPages(total: wp.total, pageSize: wp.pageSize)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear
                        .frame(height: 0)
                        .id("partner_workers_top")

                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                HrpSectionHeading(title: "Danh sách NLĐ")
                                Spacer()
                                if let total = workersPage?.total {
                                    HrpStatusBadge(
                                        text: "\(total) NLĐ",
                                        containerColor: SemanticColors.infoBg,
                                        contentColor: SemanticColors.infoText,
                                        borderColor: SemanticColors.infoBorder
                                    )
                                }
                            }

                            HStack(spacing: 8) {
                                Image(systemName: "magnifyingglass")
                                    .foregroundStyle(SemanticColors.textMuted)
                                TextField("Tìm theo tên hoặc mã NV…", text: $searchInput)
                                    .submitLabel(.search)
                                    .onSubmit {
                                        searchQuery = searchInput
                                        page = 1
                                    }
                                    .accessibilityIdentifier("partner_workers_search_input")
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                        .padding(14)
                        .hrpCardSurface()

                        if loading {
                            ProgressView().tint(themeStore.palette.primary)
                                .frame(maxWidth: .infinity)
                                .padding(24)
                        } else if let errorMessage {
                            Text(errorMessage)
                                .font(.caption)
                                .foregroundStyle(SemanticColors.dangerText)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        } else if let wp = workersPage {
                            if wp.items.isEmpty {
                                workersEmptyState
                            } else {
                                if let range = PartnerWorkersPagination.displayRange(
                                    page: wp.page,
                                    pageSize: wp.pageSize,
                                    total: wp.total,
                                    itemCount: wp.items.count
                                ) {
                                    Text("Hiển thị \(range.start)–\(range.end) / \(wp.total) NLĐ")
                                        .font(.caption2.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(SemanticColors.textSecondary)
                                        .padding(.horizontal, 2)
                                        .accessibilityIdentifier("partner_workers_count_summary")
                                }

                                ForEach(wp.items) { w in
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(w.fullName ?? w.employeeCode)
                                                .font(.subheadline.weight(.bold))
                                                .foregroundStyle(SemanticColors.textPrimary)
                                            Spacer()
                                            HrpStatusBadge(
                                                text: WorkerFormatters.formatEmploymentStatusVi(w.employmentStatus),
                                                containerColor: w.employmentStatus == "ON" ? SemanticColors.successBg : SemanticColors.surfaceMuted,
                                                contentColor: w.employmentStatus == "ON" ? SemanticColors.successText : SemanticColors.textSecondary
                                            )
                                        }
                                        Text("\(w.projectName) · Mã: \(w.employeeCode)")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(SemanticColors.textSecondary)
                                        Text("Vào làm: \(w.firstWorkDate)")
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(SemanticColors.textMuted)
                                    }
                                    .padding(12)
                                    .hrpCardSurface()
                                    .accessibilityIdentifier("partner_worker_\(w.entryId)")
                                }
                            }
                        }

                        if errorMessage == nil, workersPage != nil, totalPages > 1 {
                            workersPaginationBar(totalPages: totalPages)
                        }
                    }
                    .padding(16)
                }
            }
            .background(themeStore.palette.background)
            .scrollDismissesKeyboard(.interactively)
            .dismissKeyboardOnTapOutside()
            .onChange(of: page) { _ in
                withAnimation(.easeInOut(duration: 0.2)) {
                    proxy.scrollTo("partner_workers_top", anchor: .top)
                }
            }
        }
        .task(id: "\(searchQuery)|\(page)") {
            await load()
        }
        .accessibilityIdentifier("partner_workers_screen")
    }

    private var workersEmptyState: some View {
        let hasSearch = searchQuery.nilIfEmpty != nil
        return VStack(spacing: 6) {
            Image(systemName: hasSearch ? "magnifyingglass" : "person.2")
                .font(.title3)
                .foregroundStyle(SemanticColors.textMuted)
            Text(hasSearch ? "Không tìm thấy NLĐ phù hợp" : "Chưa có NLĐ nào")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SemanticColors.textSecondary)
            Text(
                hasSearch
                    ? "Thử tìm bằng tên hoặc mã nhân viên khác."
                    : "Danh sách người lao động của đối tác sẽ hiển thị tại đây."
            )
            .font(.caption)
            .foregroundStyle(SemanticColors.textMuted)
            .multilineTextAlignment(.center)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .hrpCardSurface()
        .accessibilityIdentifier("partner_workers_empty")
    }

    private func workersPaginationBar(totalPages: Int) -> some View {
        let prevDisabled = loading || page <= 1
        let nextDisabled = loading || page >= totalPages
        return HStack(spacing: 8) {
            Button {
                guard !prevDisabled else { return }
                HapticsManager.selection()
                page -= 1
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.caption.weight(.bold))
                    Text("Trước")
                        .font(.caption.weight(.bold))
                }
                .foregroundStyle(prevDisabled ? SemanticColors.textMuted : themeStore.palette.primary)
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
                .background(
                    prevDisabled ? SemanticColors.surfaceMuted : themeStore.palette.primaryLight,
                    in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                )
            }
            .buttonStyle(.plain)
            .disabled(prevDisabled)
            .accessibilityIdentifier("partner_workers_prev_page")

            Spacer()

            Text("Trang \(min(page, totalPages)) / \(totalPages)")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(SemanticColors.textPrimary)
                .accessibilityIdentifier("partner_workers_page_indicator")

            Spacer()

            Button {
                guard !nextDisabled else { return }
                HapticsManager.selection()
                page += 1
            } label: {
                HStack(spacing: 4) {
                    Text("Sau")
                        .font(.caption.weight(.bold))
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                }
                .foregroundStyle(nextDisabled ? SemanticColors.textMuted : themeStore.palette.primary)
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
                .background(
                    nextDisabled ? SemanticColors.surfaceMuted : themeStore.palette.primaryLight,
                    in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                )
            }
            .buttonStyle(.plain)
            .disabled(nextDisabled)
            .accessibilityIdentifier("partner_workers_next_page")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .hrpCardSurface()
    }

    @MainActor
    private func load() async {
        loading = true
        errorMessage = nil
        var willClamp = false
        defer {
            if !Task.isCancelled && !willClamp {
                loading = false
            }
        }
        do {
            let loaded = try await partnerService.fetchWorkers(page: page, search: searchQuery.nilIfEmpty)
            guard !Task.isCancelled else { return }
            let resolvedTotalPages = PartnerWorkersPagination.totalPages(total: loaded.total, pageSize: loaded.pageSize)
            if resolvedTotalPages > 0 && page > resolvedTotalPages {
                willClamp = true
                page = resolvedTotalPages
                return
            }
            workersPage = loaded
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            guard !Task.isCancelled else { return }
            if err.isSessionExpired {
                onSessionExpired()
                return
            }
            errorMessage = err.message
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = "Không thể tải danh sách NLĐ."
        }
    }
}

@MainActor
final class PartnerFinanceViewModel: ObservableObject {
    @Published var selectedTab: Int = 0
    @Published var overview: PartnerFinanceOverview? = nil
    @Published var periods: [PartnerFinancePeriod] = []
    @Published var selectedOverviewPeriod: PartnerFinanceOverviewPeriod = .current
    @Published var selectedBalanceFilter: PartnerFinanceBalanceFilter = .all

    @Published var transactionItems: [PartnerFinanceTransactionItem] = []
    @Published var transactionsPage: Int = 1
    @Published var transactionsTotalPages: Int = 1
    @Published var transactionsTotalCount: Int = 0
    @Published var selectedTxPeriodId: String? = nil
    @Published var selectedTxMonth: String? = nil
    @Published var selectedDueStatus: String = "all"
    @Published var isLoadingMoreTransactions: Bool = false

    @Published var selectedMonthlyPeriodId: String? = nil
    @Published var selectedMonthlyMonth: String = PartnerFinanceFormatters.currentYearMonthVn()
    @Published var monthly: PartnerFinanceMonthlyReport? = nil

    @Published var loading: Bool = true
    @Published var errorMessage: String? = nil

    private let partnerService: PartnerPortalService
    private let onSessionExpired: () -> Void
    private var overviewLoadGeneration: Int = 0

    init(
        partnerService: PartnerPortalService,
        onSessionExpired: @escaping () -> Void = {}
    ) {
        self.partnerService = partnerService
        self.onSessionExpired = onSessionExpired
    }

    var canLoadMoreTransactions: Bool {
        transactionsPage < transactionsTotalPages
    }

    var filteredSubLedgers: [PartnerFinanceSubLedger] {
        PartnerFinanceOverviewHelper.filterAndSort(
            overview?.subLedgers ?? [],
            filter: selectedBalanceFilter
        )
    }

    var isAllTimeOverview: Bool {
        if let pw = overview?.periodWindow {
            return pw.isAllTime
        }
        return selectedOverviewPeriod == .all
    }

    func loadCurrentTab() async {
        let shouldLoadOverview = overview == nil || selectedTab == 0
        overviewLoadGeneration += 1
        let gen = overviewLoadGeneration
        loading = true
        errorMessage = nil
        defer {
            if gen == overviewLoadGeneration {
                loading = false
            }
        }
        do {
            if shouldLoadOverview {
                let ov = try await partnerService.fetchFinanceOverview(
                    periodMode: selectedOverviewPeriod.periodModeParam,
                    periodId: selectedOverviewPeriod.periodIdParam
                )
                guard gen == overviewLoadGeneration else { return }
                overview = ov
                periods = ov.periods
            }
            if selectedTab == 1 {
                try await fetchTransactionsPage(page: 1, append: false)
            } else if selectedTab == 2 {
                monthly = try await partnerService.fetchFinanceMonthlyReport(
                    month: selectedMonthlyPeriodId == nil ? selectedMonthlyMonth : nil,
                    periodId: selectedMonthlyPeriodId
                )
            }
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            guard gen == overviewLoadGeneration else { return }
            if err.isSessionExpired {
                onSessionExpired()
                return
            }
            errorMessage = err.message
        } catch {
            guard gen == overviewLoadGeneration else { return }
            errorMessage = "Không thể tải Sổ công nợ."
        }
    }

    func selectOverviewPeriod(_ period: PartnerFinanceOverviewPeriod) async {
        guard period != selectedOverviewPeriod || errorMessage != nil else { return }
        selectedOverviewPeriod = period
        overviewLoadGeneration += 1
        let gen = overviewLoadGeneration
        loading = true
        errorMessage = nil
        defer {
            if gen == overviewLoadGeneration {
                loading = false
            }
        }
        do {
            let ov = try await partnerService.fetchFinanceOverview(
                periodMode: period.periodModeParam,
                periodId: period.periodIdParam
            )
            guard gen == overviewLoadGeneration else { return }
            overview = ov
            periods = ov.periods
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            guard gen == overviewLoadGeneration else { return }
            if err.isSessionExpired {
                onSessionExpired()
                return
            }
            errorMessage = err.message
        } catch {
            guard gen == overviewLoadGeneration else { return }
            errorMessage = "Không thể tải Sổ công nợ."
        }
    }

    func selectTab(_ tab: Int) async {
        selectedTab = tab
        await loadCurrentTab()
    }

    func selectTxPeriod(_ periodId: String?) async {
        selectedTxPeriodId = periodId?.nilIfEmpty
        if selectedTxPeriodId != nil {
            selectedTxMonth = nil
        }
        await reloadTransactions()
    }

    func selectDueStatus(_ dueStatus: String) async {
        selectedDueStatus = dueStatus
        await reloadTransactions()
    }

    func selectMonthlyPeriod(_ periodId: String?) async {
        selectedMonthlyPeriodId = periodId?.nilIfEmpty
        await reloadMonthlyReport()
    }

    func shiftMonthlyMonth(delta: Int) async {
        selectedMonthlyPeriodId = nil
        selectedMonthlyMonth = PartnerFinanceFormatters.shiftYearMonth(selectedMonthlyMonth, delta: delta)
        await reloadMonthlyReport()
    }

    func loadMoreTransactions() async {
        guard !isLoadingMoreTransactions, canLoadMoreTransactions else { return }
        isLoadingMoreTransactions = true
        defer { isLoadingMoreTransactions = false }
        do {
            try await fetchTransactionsPage(page: transactionsPage + 1, append: true)
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                onSessionExpired()
                return
            }
            errorMessage = err.message
        } catch {
            errorMessage = "Không thể tải thêm giao dịch."
        }
    }

    private func reloadTransactions() async {
        loading = true
        errorMessage = nil
        defer { loading = false }
        do {
            try await fetchTransactionsPage(page: 1, append: false)
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                onSessionExpired()
                return
            }
            errorMessage = err.message
        } catch {
            errorMessage = "Không thể tải danh sách giao dịch."
        }
    }

    private func reloadMonthlyReport() async {
        loading = true
        errorMessage = nil
        defer { loading = false }
        do {
            monthly = try await partnerService.fetchFinanceMonthlyReport(
                month: selectedMonthlyPeriodId == nil ? selectedMonthlyMonth : nil,
                periodId: selectedMonthlyPeriodId
            )
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                onSessionExpired()
                return
            }
            errorMessage = err.message
        } catch {
            errorMessage = "Không thể tải báo cáo công nợ theo kỳ."
        }
    }

    private func fetchTransactionsPage(page: Int, append: Bool) async throws {
        let txPage = try await partnerService.fetchFinanceTransactions(
            periodId: selectedTxPeriodId,
            month: selectedTxPeriodId == nil ? selectedTxMonth : nil,
            dueStatus: selectedDueStatus,
            page: page,
            pageSize: 25
        )
        transactionsPage = txPage.page
        transactionsTotalPages = txPage.totalPages
        transactionsTotalCount = txPage.totalCount
        if append {
            var merged = transactionItems
            let seen = Set(merged.map(\.transactionId))
            for item in txPage.items where !seen.contains(item.transactionId) {
                merged.append(item)
            }
            transactionItems = merged
        } else {
            transactionItems = txPage.items
        }
    }
}

struct PartnerFinanceView: View {
    @StateObject private var viewModel: PartnerFinanceViewModel
    @EnvironmentObject private var themeStore: ThemeStore

    init(partnerService: PartnerPortalService, onSessionExpired: @escaping () -> Void) {
        _viewModel = StateObject(
            wrappedValue: PartnerFinanceViewModel(partnerService: partnerService, onSessionExpired: onSessionExpired)
        )
    }

    init(viewModel: PartnerFinanceViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Chế độ xem", selection: $viewModel.selectedTab) {
                Text("Tổng quan").tag(0)
                Text("Giao dịch").tag(1)
                Text(viewModel.periods.isEmpty ? "Theo tháng" : "Theo kỳ").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(SemanticColors.surface)

            ScrollView {
                VStack(spacing: 10) {
                    if viewModel.selectedTab == 0 {
                        overviewFiltersSection
                    } else if viewModel.selectedTab == 1 {
                        transactionFiltersSection
                    } else if viewModel.selectedTab == 2 {
                        monthlyPeriodFiltersSection
                    }

                    if viewModel.loading {
                        ProgressView().tint(themeStore.palette.primary)
                            .padding(24)
                    } else if let errorMessage = viewModel.errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(SemanticColors.dangerText)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            .accessibilityIdentifier("partner_finance_error_box")
                    } else if viewModel.selectedTab == 0, let ov = viewModel.overview {
                        overviewTabContent(ov)
                    } else if viewModel.selectedTab == 1 {
                        transactionsTabContent
                    } else if viewModel.selectedTab == 2, let rep = viewModel.monthly {
                        monthlyTabContent(rep)
                    }
                }
                .padding(16)
            }
            .background(themeStore.palette.background)
            .refreshable {
                await viewModel.loadCurrentTab()
            }
        }
        .task(id: viewModel.selectedTab) {
            await viewModel.loadCurrentTab()
        }
        .accessibilityIdentifier("partner_finance_screen")
    }

    @ViewBuilder
    private var overviewFiltersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Kỳ công nợ")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(SemanticColors.textSecondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        filterChip(
                            title: "Kỳ hiện tại",
                            selected: viewModel.selectedOverviewPeriod == .current,
                            id: "finance_overview_period_current"
                        ) {
                            Task { await viewModel.selectOverviewPeriod(.current) }
                        }
                        ForEach(viewModel.periods) { period in
                            filterChip(
                                title: period.label,
                                selected: viewModel.selectedOverviewPeriod == .period(period.periodId),
                                id: "finance_overview_period_\(period.periodId)"
                            ) {
                                Task { await viewModel.selectOverviewPeriod(.period(period.periodId)) }
                            }
                        }
                        filterChip(
                            title: "Tất cả kỳ",
                            selected: viewModel.selectedOverviewPeriod == .all,
                            id: "finance_overview_period_all"
                        ) {
                            Task { await viewModel.selectOverviewPeriod(.all) }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Lọc số dư")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(SemanticColors.textSecondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(PartnerFinanceBalanceFilter.allCases) { opt in
                            filterChip(
                                title: opt.label,
                                selected: viewModel.selectedBalanceFilter == opt,
                                id: "finance_overview_balance_\(opt.rawValue)"
                            ) {
                                viewModel.selectedBalanceFilter = opt
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
        .hrpCardSurface()
    }

    @ViewBuilder
    private func overviewTabContent(_ ov: PartnerFinanceOverview) -> some View {
        let filteredSubLedgers = viewModel.filteredSubLedgers
        let isAllTime = viewModel.isAllTimeOverview
        let summary = PartnerFinanceOverviewHelper.displaySummary(
            overview: ov,
            filteredLedgers: filteredSubLedgers,
            filter: viewModel.selectedBalanceFilter
        )
        let showOpeningRow = summary.totalOpeningBalanceMinor.map {
            !isAllTime || PartnerFinanceFormatters.isNonZeroMinorAmount($0)
        } ?? false
        let hasPeriodSummaryRows = showOpeningRow
            || summary.totalPeriodPayableMinor != nil
            || summary.totalPeriodPaidMinor != nil

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                HrpSectionHeading(title: "Số dư Sổ công nợ")
                Spacer()
                if let partner = ov.partner {
                    HrpStatusBadge(
                        text: PartnerFinanceFormatters.taxTypeLabel(partner.taxType),
                        containerColor: themeStore.palette.primaryLight,
                        contentColor: themeStore.palette.primaryDark
                    )
                }
            }
            if !ov.partnerDisplayName.isEmpty {
                Text(ov.partnerDisplayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SemanticColors.textSecondary)
            }
            if let pw = ov.periodWindow {
                let windowLabel = pw.label?.nilIfEmpty ?? (pw.isAllTime ? "Tất cả kỳ" : nil)
                let windowRange = PartnerFinanceFormatters.formatIsoDateRangeVi(
                    startDate: pw.startDate,
                    endDate: pw.endDate
                )
                let windowStatus = PartnerFinanceFormatters.periodStatusLabel(pw.status)
                if windowLabel != nil || windowRange != nil || windowStatus != nil {
                    HStack(spacing: 6) {
                        if let windowLabel {
                            Text(windowLabel)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(SemanticColors.textPrimary)
                        }
                        if let windowRange {
                            Text("(\(windowRange))")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(SemanticColors.textSecondary)
                        }
                        Spacer(minLength: 4)
                        if let windowStatus {
                            let isOpen = pw.status?.uppercased() == "OPEN"
                            HrpStatusBadge(
                                text: windowStatus,
                                containerColor: isOpen ? SemanticColors.successBg : SemanticColors.surfaceMuted,
                                contentColor: isOpen ? SemanticColors.successText : SemanticColors.textSecondary,
                                borderColor: isOpen ? SemanticColors.successBorder : SemanticColors.borderSubtle
                            )
                        }
                    }
                }
            }
            if let partner = ov.partner {
                financeRow("Loại thuế áp dụng", amount: PartnerFinanceFormatters.taxTypeLabel(partner.taxType), color: SemanticColors.textPrimary)
            }
            if viewModel.selectedBalanceFilter != .all {
                Text("Đang lọc: \(viewModel.selectedBalanceFilter.label) (\(filteredSubLedgers.count)/\(ov.subLedgers.count) sổ)")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(themeStore.palette.primaryDark)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(themeStore.palette.primaryLight, in: Capsule())
            }
            if hasPeriodSummaryRows {
                if showOpeningRow, let opening = summary.totalOpeningBalanceMinor {
                    financeRow("Số dư đầu kỳ", amount: PartnerFinanceFormatters.formatVndMinor(opening), color: SemanticColors.textSecondary)
                }
                if let periodPayable = summary.totalPeriodPayableMinor {
                    financeRow(
                        isAllTime ? "Tổng nợ PS" : "Nợ trong kỳ",
                        amount: PartnerFinanceFormatters.formatVndMinor(periodPayable),
                        color: SemanticColors.textPrimary
                    )
                }
                if let periodPaid = summary.totalPeriodPaidMinor {
                    financeRow("Đã thanh toán", amount: PartnerFinanceFormatters.formatVndMinor(periodPaid), color: SemanticColors.successText)
                }
                Divider().overlay(SemanticColors.borderSubtle.opacity(0.6))
            }
            financeRow("HRP còn phải trả", amount: PartnerFinanceFormatters.formatVndMinor(summary.payableMinor), color: SemanticColors.successText)
            financeRow("Đã ứng theo sổ dự án", amount: PartnerFinanceFormatters.formatVndMinor(summary.subLedgerAdvanceMinor), color: SemanticColors.textPrimary)
            financeRow("Quỹ ứng chung", amount: PartnerFinanceFormatters.formatVndMinor(summary.sharedAdvanceBalanceMinor), color: themeStore.palette.primary)

            if PartnerFinanceFormatters.hasPositiveMinorAmount(summary.overduePayableMinor) || (summary.overdueEntryCount ?? 0) > 0 {
                overdueSummaryRow(
                    minor: summary.overduePayableMinor ?? "0",
                    count: summary.overdueEntryCount
                )
            }
        }
        .padding(14)
        .hrpCardSurface()

        if !ov.summary.hasAnyLedger || ov.subLedgers.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.title3)
                    .foregroundStyle(SemanticColors.textMuted)
                Text("Chưa có sổ công nợ")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SemanticColors.textSecondary)
                Text("Các khoản công nợ theo dự án sẽ hiển thị tại đây khi phát sinh giao dịch.")
                    .font(.caption)
                    .foregroundStyle(SemanticColors.textMuted)
                    .multilineTextAlignment(.center)
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .hrpCardSurface()
            .accessibilityIdentifier("partner_finance_overview_empty")
        } else if filteredSubLedgers.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .font(.title3)
                    .foregroundStyle(SemanticColors.textMuted)
                Text("Không có sổ công nợ khớp bộ lọc \"\(viewModel.selectedBalanceFilter.label)\"")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SemanticColors.textSecondary)
                    .multilineTextAlignment(.center)
                Button {
                    HapticsManager.selection()
                    viewModel.selectedBalanceFilter = .all
                } label: {
                    Text("Xem tất cả")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(themeStore.palette.primary)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 36)
                        .background(themeStore.palette.primaryLight, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .hrpCardSurface()
            .accessibilityIdentifier("partner_finance_overview_filter_empty")
        } else {
            ForEach(filteredSubLedgers) { ledger in
                subLedgerCard(ledger, isAllTime: isAllTime)
            }
        }
    }

    private func subLedgerCard(_ ledger: PartnerFinanceSubLedger, isAllTime: Bool) -> some View {
        let isOverdue = PartnerFinanceOverviewHelper.isOverdue(ledger)
        let isNonZero = PartnerFinanceFormatters.isNonZeroMinorAmount(ledger.currentBalanceMinor)
        let remainingColor: Color = isOverdue
            ? SemanticColors.dangerText
            : (isNonZero ? themeStore.palette.primary : SemanticColors.textSecondary)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                HrpStatusBadge(
                    text: PartnerFinanceFormatters.contractTypeLabel(ledger.contractType),
                    containerColor: SemanticColors.surfaceMuted,
                    contentColor: SemanticColors.textSecondary,
                    borderColor: SemanticColors.borderSubtle
                )
                Spacer(minLength: 4)
                if isOverdue {
                    let countText = ledger.overdueEntryCount.flatMap { $0 > 0 ? "Quá hạn (\($0))" : nil } ?? "Quá hạn"
                    HrpStatusBadge(
                        text: countText,
                        containerColor: SemanticColors.dangerBg,
                        contentColor: SemanticColors.dangerText,
                        borderColor: SemanticColors.dangerBorder
                    )
                }
            }

            Text(ledger.projectDisplayName ?? PartnerFinanceFormatters.ledgerScopeLabel(ledger.ledgerScope))
                .font(.subheadline.weight(.bold))
                .foregroundStyle(SemanticColors.textPrimary)

            Divider().overlay(SemanticColors.borderSubtle.opacity(0.6))

            if ledger.hasPeriodMetrics {
                if let opening = ledger.openingBalanceMinor,
                   !isAllTime || PartnerFinanceFormatters.isNonZeroMinorAmount(opening) {
                    financeRow("Số dư đầu kỳ", amount: PartnerFinanceFormatters.formatVndMinor(opening), color: SemanticColors.textSecondary)
                }
                if let payable = ledger.periodPayableMinor {
                    financeRow(
                        isAllTime ? "Tổng nợ PS" : "Nợ trong kỳ",
                        amount: PartnerFinanceFormatters.formatVndMinor(payable),
                        color: SemanticColors.textPrimary
                    )
                }
                if let paid = ledger.periodPaidMinor {
                    financeRow("Đã thanh toán", amount: PartnerFinanceFormatters.formatVndMinor(paid), color: SemanticColors.successText)
                }
                financeRow("Còn lại", amount: PartnerFinanceFormatters.formatVndMinor(ledger.currentBalanceMinor), color: remainingColor)
                if PartnerFinanceFormatters.hasPositiveMinorAmount(ledger.advanceMinor) {
                    financeRow("Đã ứng", amount: PartnerFinanceFormatters.formatVndMinor(ledger.advanceMinor), color: SemanticColors.warningText)
                }
            } else {
                financeRow(
                    PartnerFinanceFormatters.directionLabel(ledger.balanceDirection),
                    amount: PartnerFinanceFormatters.formatVndMinor(ledger.currentBalanceMinor),
                    color: themeStore.palette.primary
                )
            }

            if isOverdue {
                overdueSummaryRow(
                    minor: ledger.overduePayableMinor ?? "0",
                    count: ledger.overdueEntryCount
                )
            }
        }
        .padding(12)
        .hrpCardSurface()
        .accessibilityIdentifier("partner_finance_subledger_\(ledger.bookKey)")
    }

    @ViewBuilder
    private var transactionFiltersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !viewModel.periods.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Kỳ công nợ")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(SemanticColors.textSecondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            filterChip(
                                title: "Tất cả kỳ",
                                selected: viewModel.selectedTxPeriodId == nil,
                                id: "finance_tx_period_all"
                            ) {
                                Task { await viewModel.selectTxPeriod(nil) }
                            }
                            ForEach(viewModel.periods) { period in
                                filterChip(
                                    title: period.label,
                                    selected: viewModel.selectedTxPeriodId == period.periodId,
                                    id: "finance_tx_period_\(period.periodId)"
                                ) {
                                    Task { await viewModel.selectTxPeriod(period.periodId) }
                                }
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Trạng thái hạn")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(SemanticColors.textSecondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(PartnerFinanceFormatters.dueStatusFilterOptions, id: \.value) { opt in
                            filterChip(
                                title: opt.label,
                                selected: viewModel.selectedDueStatus == opt.value,
                                id: "finance_tx_due_\(opt.value)"
                            ) {
                                Task { await viewModel.selectDueStatus(opt.value) }
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
        .hrpCardSurface()
    }

    @ViewBuilder
    private var transactionsTabContent: some View {
        if viewModel.transactionItems.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.title3)
                    .foregroundStyle(SemanticColors.textMuted)
                Text("Chưa có giao dịch")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SemanticColors.textSecondary)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .hrpCardSurface()
            .accessibilityIdentifier("partner_finance_tx_empty")
        } else {
            HStack {
                Text("Đang hiển thị \(viewModel.transactionItems.count) / \(viewModel.transactionsTotalCount) giao dịch")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(SemanticColors.textSecondary)
                Spacer()
            }
            .padding(.horizontal, 2)

            ForEach(viewModel.transactionItems) { item in
                transactionCard(item)
            }

            if viewModel.canLoadMoreTransactions {
                HrpLoadMoreButton(
                    title: "Tải thêm giao dịch",
                    isLoading: viewModel.isLoadingMoreTransactions
                ) {
                    Task { await viewModel.loadMoreTransactions() }
                }
                .accessibilityIdentifier("partner_finance_tx_load_more")
            }
        }
    }

    private func transactionCard(_ item: PartnerFinanceTransactionItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(item.documentNo)
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(SemanticColors.textPrimary)
                if item.isReversed {
                    HrpStatusBadge(
                        text: "Đã đảo",
                        containerColor: SemanticColors.dangerBg,
                        contentColor: SemanticColors.dangerText,
                        borderColor: SemanticColors.dangerBorder
                    )
                }
                Spacer()
                Text(AttendanceDateUtils.formatIsoDateVi(item.effectiveDate))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(SemanticColors.textMuted)
            }

            HStack(spacing: 6) {
                Text(item.projectDisplayName ?? PartnerFinanceFormatters.ledgerScopeLabel(item.ledgerScope))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(SemanticColors.textSecondary)
                if let contractType = item.contractType?.nilIfEmpty {
                    Text("· \(PartnerFinanceFormatters.contractTypeLabel(contractType))")
                        .font(.caption2)
                        .foregroundStyle(SemanticColors.textMuted)
                }
            }

            financeRow(
                PartnerFinanceFormatters.transactionTypeLabel(
                    item.transactionType,
                    category: item.transactionCategory,
                    sourceKind: item.sourceKind
                ),
                amount: PartnerFinanceFormatters.formatVndMinor(item.amountMinor),
                color: themeStore.palette.primary
            )

            if let taxType = item.taxType {
                financeRow("Loại thuế", amount: PartnerFinanceFormatters.taxTypeLabel(taxType), color: SemanticColors.textPrimary)
            }

            if let refNo = item.referenceDocumentNo?.nilIfEmpty {
                financeRow("Chứng từ tham chiếu", amount: refNo, color: SemanticColors.textSecondary)
            }

            if let revNo = item.reversedDocumentNo?.nilIfEmpty {
                let label = item.isReversed ? "Chứng từ đảo" : "Đảo chứng từ gốc"
                financeRow(label, amount: revNo, color: SemanticColors.dangerText)
            }

            if item.dueDate != nil || item.dueStatus != nil {
                HStack(spacing: 8) {
                    if let due = item.dueDate?.nilIfEmpty {
                        Text("Hạn phải trả: \(AttendanceDateUtils.formatIsoDateVi(due))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(SemanticColors.textSecondary)
                    }
                    Spacer()
                    if let dueLabel = PartnerFinanceFormatters.dueStatusLabel(item.dueStatus, overdueDays: item.overdueDays) {
                        let style = dueStatusBadgeColors(item.dueStatus)
                        HrpStatusBadge(
                            text: dueLabel,
                            containerColor: style.bg,
                            contentColor: style.fg,
                            borderColor: style.border
                        )
                    }
                }
            }

            if PartnerFinanceFormatters.hasPositiveMinorAmount(item.remainingPayableMinor) {
                let isOverdue = item.dueStatus?.uppercased() == "OVERDUE"
                financeRow(
                    isOverdue ? "Nợ quá hạn còn lại" : "Còn phải trả",
                    amount: PartnerFinanceFormatters.formatVndMinor(item.remainingPayableMinor ?? "0"),
                    color: isOverdue ? SemanticColors.dangerText : SemanticColors.textPrimary
                )
            }
        }
        .padding(12)
        .hrpCardSurface()
        .accessibilityIdentifier("partner_finance_tx_item_\(item.transactionId)")
    }

    @ViewBuilder
    private var monthlyPeriodFiltersSection: some View {
        VStack(spacing: 8) {
            if !viewModel.periods.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Chọn kỳ công nợ")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(SemanticColors.textSecondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            filterChip(
                                title: "Theo tháng",
                                selected: viewModel.selectedMonthlyPeriodId == nil,
                                id: "finance_monthly_mode_month"
                            ) {
                                Task { await viewModel.selectMonthlyPeriod(nil) }
                            }
                            ForEach(viewModel.periods) { period in
                                filterChip(
                                    title: period.label,
                                    selected: viewModel.selectedMonthlyPeriodId == period.periodId,
                                    id: "finance_monthly_period_\(period.periodId)"
                                ) {
                                    Task { await viewModel.selectMonthlyPeriod(period.periodId) }
                                }
                            }
                        }
                    }
                }
                .padding(12)
                .hrpCardSurface()
            }

            if viewModel.selectedMonthlyPeriodId == nil {
                HStack {
                    Button {
                        Task { await viewModel.shiftMonthlyMonth(delta: -1) }
                    } label: {
                        Image(systemName: "chevron.left")
                            .frame(width: 44, height: 44)
                    }
                    Spacer()
                    Text("Tháng \(viewModel.selectedMonthlyMonth)")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                    Spacer()
                    Button {
                        Task { await viewModel.shiftMonthlyMonth(delta: 1) }
                    } label: {
                        Image(systemName: "chevron.right")
                            .frame(width: 44, height: 44)
                    }
                }
                .padding(.horizontal, 8)
                .hrpCardSurface()
            }
        }
    }

    @ViewBuilder
    private func monthlyTabContent(_ rep: PartnerFinanceMonthlyReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                HrpSectionHeading(title: PartnerFinanceFormatters.formatMonthlyReportHeading(rep))
                Spacer()
                if let statusLabel = PartnerFinanceFormatters.periodStatusLabel(rep.period?.status) {
                    let isOpen = rep.period?.status?.uppercased() == "OPEN"
                    HrpStatusBadge(
                        text: statusLabel,
                        containerColor: isOpen ? SemanticColors.successBg : SemanticColors.surfaceMuted,
                        contentColor: isOpen ? SemanticColors.successText : SemanticColors.textSecondary,
                        borderColor: isOpen ? SemanticColors.successBorder : SemanticColors.borderSubtle
                    )
                }
            }
            if let range = PartnerFinanceFormatters.formatIsoDateRangeVi(
                startDate: rep.period?.startDate,
                endDate: rep.period?.endDate
            ) {
                Text("Khoảng ngày: \(range)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(SemanticColors.textSecondary)
            }
            if let partner = rep.partner ?? viewModel.overview?.partner {
                financeRow("Loại thuế áp dụng", amount: PartnerFinanceFormatters.taxTypeLabel(partner.taxType), color: SemanticColors.textPrimary)
            }
            financeRow("Phát sinh trong kỳ", amount: PartnerFinanceFormatters.formatVndMinor(rep.totals.obligationsInMonthMinor), color: SemanticColors.textPrimary)
            financeRow("Đã chi trả trong kỳ", amount: PartnerFinanceFormatters.formatVndMinor(rep.totals.paidInMonthMinor), color: SemanticColors.successText)
            Divider()
            financeRow("Cuối kỳ còn phải trả", amount: PartnerFinanceFormatters.formatVndMinor(rep.totals.closingPayableMinor), color: themeStore.palette.primary)
            if PartnerFinanceFormatters.hasPositiveMinorAmount(rep.totals.overduePayableMinor) || (rep.totals.overdueEntryCount ?? 0) > 0 {
                overdueSummaryRow(
                    minor: rep.totals.overduePayableMinor ?? "0",
                    count: rep.totals.overdueEntryCount
                )
            }
        }
        .padding(14)
        .hrpCardSurface()

        if rep.rows.isEmpty && rep.legacyRows.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.title3)
                    .foregroundStyle(SemanticColors.textMuted)
                Text("Không có sổ công nợ phát sinh trong kỳ này.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SemanticColors.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .hrpCardSurface()
            .accessibilityIdentifier("partner_finance_monthly_empty")
        } else {
            ForEach(rep.rows) { row in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(row.projectDisplayName) (\(PartnerFinanceFormatters.contractTypeLabel(row.contractType)))")
                        .font(.caption.weight(.bold))
                    financeRow("Đầu kỳ", amount: PartnerFinanceFormatters.formatVndMinor(row.balanceBeforeMonthMinor), color: SemanticColors.textSecondary)
                    financeRow(
                        "Cuối kỳ (\(PartnerFinanceFormatters.directionLabel(row.closingDirection)))",
                        amount: PartnerFinanceFormatters.formatVndMinor(row.closingBalanceMinor),
                        color: SemanticColors.textPrimary
                    )
                    if PartnerFinanceFormatters.hasPositiveMinorAmount(row.overduePayableMinor) || (row.overdueEntryCount ?? 0) > 0 {
                        overdueSummaryRow(
                            minor: row.overduePayableMinor ?? "0",
                            count: row.overdueEntryCount
                        )
                    }
                }
                .padding(12)
                .hrpCardSurface()
            }

            if !rep.legacyRows.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HrpSectionHeading(title: "Sổ dư trước phân bổ")
                    ForEach(rep.legacyRows) { lrow in
                        VStack(alignment: .leading, spacing: 4) {
                            financeRow("Đầu kỳ", amount: PartnerFinanceFormatters.formatVndMinor(lrow.balanceBeforeMonthMinor), color: SemanticColors.textSecondary)
                            financeRow("Phát sinh trong kỳ", amount: PartnerFinanceFormatters.formatVndMinor(lrow.obligationsInMonthMinor), color: SemanticColors.textPrimary)
                            financeRow("Đã chi trả & ứng", amount: PartnerFinanceFormatters.formatVndMinor(lrow.paidAndAdvancedInMonthMinor), color: SemanticColors.successText)
                            financeRow(
                                "Cuối kỳ (\(PartnerFinanceFormatters.directionLabel(lrow.closingDirection)))",
                                amount: PartnerFinanceFormatters.formatVndMinor(lrow.closingBalanceMinor),
                                color: themeStore.palette.primary
                            )
                            if PartnerFinanceFormatters.hasPositiveMinorAmount(lrow.overduePayableMinor) || (lrow.overdueEntryCount ?? 0) > 0 {
                                overdueSummaryRow(
                                    minor: lrow.overduePayableMinor ?? "0",
                                    count: lrow.overdueEntryCount
                                )
                            }
                        }
                        .padding(10)
                        .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusXS)
                    }
                }
                .padding(12)
                .hrpCardSurface()
                .accessibilityIdentifier("partner_finance_monthly_legacy_section")
            }
        }
    }

    private func filterChip(title: String, selected: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button {
            HapticsManager.selection()
            action()
        } label: {
            Text(title)
                .font(.caption2.weight(.bold))
                .foregroundStyle(selected ? .white : SemanticColors.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    selected ? themeStore.palette.primary : SemanticColors.surfaceMuted,
                    in: Capsule()
                )
                .overlay(
                    Capsule().stroke(selected ? themeStore.palette.primary : SemanticColors.borderSubtle, lineWidth: 0.7)
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func overdueSummaryRow(minor: String, count: Int?) -> some View {
        let countSuffix = (count ?? 0) > 0 ? " (\(count!) khoản)" : ""
        return HStack {
            Text("Nợ quá hạn\(countSuffix)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(SemanticColors.dangerText)
            Spacer()
            Text(PartnerFinanceFormatters.formatVndMinor(minor))
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(SemanticColors.dangerText)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                .stroke(SemanticColors.dangerBorder, lineWidth: 0.7)
        )
    }

    private func dueStatusBadgeColors(_ rawStatus: String?) -> (bg: Color, fg: Color, border: Color) {
        switch rawStatus?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "OVERDUE":
            return (SemanticColors.dangerBg, SemanticColors.dangerText, SemanticColors.dangerBorder)
        case "DUE_TODAY", "UPCOMING":
            return (SemanticColors.warningBg, SemanticColors.warningText, SemanticColors.warningBorder)
        case "PAID":
            return (SemanticColors.successBg, SemanticColors.successText, SemanticColors.successBorder)
        default:
            return (SemanticColors.surfaceMuted, SemanticColors.textSecondary, SemanticColors.borderSubtle)
        }
    }

    private func financeRow(_ label: String, amount: String, color: Color) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(SemanticColors.textSecondary)
            Spacer()
            Text(amount)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(color)
        }
    }
}
