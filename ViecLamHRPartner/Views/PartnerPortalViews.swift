import SwiftUI

struct PartnerProfileView: View {
    let actor: PortalActor
    let partnerService: PartnerPortalService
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
                            text: "\(actor.role?.badgeLabel ?? "Đối tác") · \(actor.partnerAccount?.partnerCode ?? "")",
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

    var body: some View {
        ScrollView {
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
                } else {
                    ForEach(workersPage?.items ?? []) { w in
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
            .padding(16)
        }
        .background(themeStore.palette.background)
        .scrollDismissesKeyboard(.interactively)
        .dismissKeyboardOnTapOutside()
        .task(id: "\(searchQuery)|\(page)") {
            await load()
        }
        .accessibilityIdentifier("partner_workers_screen")
    }

    @MainActor
    private func load() async {
        loading = true
        errorMessage = nil
        defer { loading = false }
        do {
            workersPage = try await partnerService.fetchWorkers(page: page, search: searchQuery.nilIfEmpty)
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                onSessionExpired()
                return
            }
            errorMessage = err.message
        } catch {
            errorMessage = "Không thể tải danh sách NLĐ."
        }
    }
}

struct PartnerFinanceView: View {
    let partnerService: PartnerPortalService
    let onSessionExpired: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore
    @State private var selectedTab: Int = 0
    @State private var selectedMonth: String = PartnerFinanceFormatters.currentYearMonthVn()
    @State private var overview: PartnerFinanceOverview? = nil
    @State private var transactions: PartnerFinanceTransactionsPage? = nil
    @State private var monthly: PartnerFinanceMonthlyReport? = nil
    @State private var loading: Bool = true
    @State private var errorMessage: String? = nil

    var body: some View {
        VStack(spacing: 0) {
            Picker("Chế độ xem", selection: $selectedTab) {
                Text("Tổng quan").tag(0)
                Text("Giao dịch").tag(1)
                Text("Theo tháng").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(SemanticColors.surface)

            ScrollView {
                VStack(spacing: 10) {
                    if loading {
                        ProgressView().tint(themeStore.palette.primary)
                            .padding(24)
                    } else if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(SemanticColors.dangerText)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            .accessibilityIdentifier("partner_finance_error_box")
                    } else if selectedTab == 0, let ov = overview {
                        VStack(alignment: .leading, spacing: 8) {
                            HrpSectionHeading(title: "Số dư Sổ công nợ")
                            financeRow("HRP còn phải trả", amount: PartnerFinanceFormatters.formatVndMinor(ov.summary.payableMinor), color: SemanticColors.successText)
                            financeRow("Dư ứng theo sổ dự án", amount: PartnerFinanceFormatters.formatVndMinor(ov.summary.subLedgerAdvanceMinor), color: SemanticColors.textPrimary)
                            financeRow("Quỹ ứng chung", amount: PartnerFinanceFormatters.formatVndMinor(ov.summary.sharedAdvanceBalanceMinor), color: themeStore.palette.primary)
                        }
                        .padding(14)
                        .hrpCardSurface()

                        ForEach(ov.subLedgers) { ledger in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(ledger.projectDisplayName ?? ledger.ledgerScope)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(SemanticColors.textPrimary)
                                Text(PartnerFinanceFormatters.contractTypeLabel(ledger.contractType))
                                    .font(.caption)
                                    .foregroundStyle(SemanticColors.textSecondary)
                                financeRow(
                                    PartnerFinanceFormatters.directionLabel(ledger.balanceDirection),
                                    amount: PartnerFinanceFormatters.formatVndMinor(ledger.currentBalanceMinor),
                                    color: themeStore.palette.primary
                                )
                            }
                            .padding(12)
                            .hrpCardSurface()
                        }
                    } else if selectedTab == 1 {
                        ForEach(transactions?.items ?? []) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(item.documentNo)
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .foregroundStyle(SemanticColors.textPrimary)
                                    Spacer()
                                    Text(item.effectiveDate)
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(SemanticColors.textMuted)
                                }
                                Text(item.projectDisplayName ?? item.ledgerScope)
                                    .font(.caption)
                                    .foregroundStyle(SemanticColors.textSecondary)
                                financeRow(item.transactionCategory, amount: PartnerFinanceFormatters.formatVndMinor(item.amountMinor), color: themeStore.palette.primary)
                            }
                            .padding(12)
                            .hrpCardSurface()
                        }
                    } else {
                        HStack {
                            Button {
                                selectedMonth = PartnerFinanceFormatters.shiftYearMonth(selectedMonth, delta: -1)
                            } label: {
                                Image(systemName: "chevron.left")
                                    .frame(width: 44, height: 44)
                            }
                            Spacer()
                            Text("Tháng \(selectedMonth)")
                                .font(.subheadline.weight(.bold).monospacedDigit())
                            Spacer()
                            Button {
                                selectedMonth = PartnerFinanceFormatters.shiftYearMonth(selectedMonth, delta: 1)
                            } label: {
                                Image(systemName: "chevron.right")
                                    .frame(width: 44, height: 44)
                            }
                        }
                        .padding(.horizontal, 8)
                        .hrpCardSurface()

                        if let rep = monthly {
                            VStack(alignment: .leading, spacing: 6) {
                                HrpSectionHeading(title: "Tổng hợp tháng \(rep.month)")
                                financeRow("Phát sinh trong tháng", amount: PartnerFinanceFormatters.formatVndMinor(rep.totals.obligationsInMonthMinor), color: SemanticColors.textPrimary)
                                financeRow("Đã chi trả trong tháng", amount: PartnerFinanceFormatters.formatVndMinor(rep.totals.paidInMonthMinor), color: SemanticColors.successText)
                                Divider()
                                financeRow("Cuối kỳ còn phải trả", amount: PartnerFinanceFormatters.formatVndMinor(rep.totals.closingPayableMinor), color: themeStore.palette.primary)
                            }
                            .padding(14)
                            .hrpCardSurface()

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
                                }
                                .padding(12)
                                .hrpCardSurface()
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(themeStore.palette.background)
        }
        .task(id: "\(selectedTab)|\(selectedMonth)") {
            await load()
        }
        .accessibilityIdentifier("partner_finance_screen")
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

    @MainActor
    private func load() async {
        loading = true
        errorMessage = nil
        defer { loading = false }
        do {
            switch selectedTab {
            case 0:
                overview = try await partnerService.fetchFinanceOverview()
            case 1:
                transactions = try await partnerService.fetchFinanceTransactions(page: 1)
            default:
                monthly = try await partnerService.fetchFinanceMonthlyReport(month: selectedMonth)
            }
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                onSessionExpired()
                return
            }
            errorMessage = err.message
        } catch {
            errorMessage = "Không thể tải Sổ công nợ."
        }
    }
}
