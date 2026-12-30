import Combine
import SwiftUI

// MARK: - Unified Payroll Hub (Check công · Phiếu lương · Ứng lương)

struct WorkerPayrollView: View {
    let workerService: WorkerPortalService
    @Binding var requestedSubTab: WorkerPayrollSubTab?
    @Binding var requestedAdvanceMonth: String?
    var onOpenComplaints: () -> Void = {}
    let onSessionExpired: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore
    @State private var selectedSubTab: WorkerPayrollSubTab = .check
    @State private var advanceMonthOverride: String? = nil

    var body: some View {
        VStack(spacing: 0) {
            Picker("Phân mục bảng lương", selection: $selectedSubTab) {
                ForEach(WorkerPayrollSubTab.allCases) { tab in
                    Text(tab.label).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .background(themeStore.palette.background)
            .accessibilityIdentifier("worker_payroll_subtab_picker")

            Group {
                switch selectedSubTab {
                case .check:
                    WorkerWorkdayCheckView(
                        workerService: workerService,
                        onOpenComplaints: onOpenComplaints,
                        onSessionExpired: onSessionExpired
                    )
                case .payslips:
                    WorkerPayslipsView(
                        workerService: workerService,
                        onJumpToSalaryAdvances: { periodCode in
                            advanceMonthOverride = WorkerPayrollContract.validAdvanceMonth(fromPeriodCode: periodCode)
                            HapticsManager.selection()
                            selectedSubTab = .advances
                        },
                        onOpenComplaints: onOpenComplaints,
                        onSessionExpired: onSessionExpired
                    )
                case .advances:
                    WorkerSalaryAdvancesView(
                        workerService: workerService,
                        requestedMonth: $advanceMonthOverride,
                        embeddedInPayrollHub: true,
                        onSessionExpired: onSessionExpired
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(themeStore.palette.background)
        .onAppear {
            applyPendingNavigationIfNeeded()
        }
        .onChange(of: requestedSubTab) { _ in
            applyPendingNavigationIfNeeded()
        }
        .onChange(of: requestedAdvanceMonth) { _ in
            applyPendingNavigationIfNeeded()
        }
        .accessibilityIdentifier("vlmb_payroll_hub_screen")
    }

    private func applyPendingNavigationIfNeeded() {
        if let sub = requestedSubTab {
            selectedSubTab = sub
            requestedSubTab = nil
        }
        if let month = requestedAdvanceMonth {
            advanceMonthOverride = WorkerPayrollContract.validAdvanceMonth(fromPeriodCode: month)
            requestedAdvanceMonth = nil
        }
    }
}

// MARK: - Workday Check ViewModel & View

@MainActor
final class WorkerWorkdayCheckViewModel: ObservableObject {
    @Published var periods: [WorkerPayrollPeriod] = []
    @Published var items: [WorkerWorkdayCheckItem] = []
    @Published var selectedPeriodId: String? = nil
    @Published var loading: Bool = true
    @Published var errorMessage: String? = nil
    @Published var actionError: String? = nil
    @Published var successToast: String? = nil
    @Published var confirmingRowId: String? = nil
    @Published var sessionExpired: Bool = false

    private let workerService: WorkerPortalService
    private var loadToken: Int = 0

    init(workerService: WorkerPortalService) {
        self.workerService = workerService
    }

    var verifiedItems: [WorkerWorkdayCheckItem] {
        items.filter(\.isVerifiedMatch)
    }

    func selectPeriod(_ periodId: String?) async {
        let next = periodId?.nilIfEmpty
        selectedPeriodId = next
        await load(periodId: next)
    }

    func load(periodId: String? = nil) async {
        loadToken += 1
        let token = loadToken
        let targetPeriod = periodId ?? selectedPeriodId
        if items.isEmpty {
            loading = true
        }
        errorMessage = nil
        actionError = nil
        defer {
            if token == loadToken {
                loading = false
            }
        }
        do {
            let res = try await workerService.fetchWorkdayChecks(periodId: targetPeriod)
            guard token == loadToken && !Task.isCancelled else { return }
            if !res.periods.isEmpty || targetPeriod == nil {
                periods = res.periods
            }
            items = res.items
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            guard token == loadToken && !Task.isCancelled else { return }
            if err.isSessionExpired {
                sessionExpired = true
                return
            }
            errorMessage = err.message
        } catch {
            guard token == loadToken && !Task.isCancelled else { return }
            errorMessage = "Không tải được dữ liệu check công."
        }
    }

    func confirmWorkday(item: WorkerWorkdayCheckItem) async {
        guard confirmingRowId == nil else { return }
        confirmingRowId = item.rowId
        actionError = nil
        successToast = nil
        defer { confirmingRowId = nil }
        do {
            let result = try await workerService.confirmWorkdayCheck(rowId: item.rowId)
            HapticsManager.success()
            successToast = result.alreadyConfirmed
                ? "Bạn đã xác nhận công đúng trước đó (\(item.periodLabel))."
                : "Đã xác nhận công đúng cho \(item.projectName) · \(item.periodLabel)."
            await load(periodId: selectedPeriodId)
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                sessionExpired = true
                return
            }
            HapticsManager.error()
            actionError = err.message
        } catch {
            HapticsManager.error()
            actionError = "Không thể xác nhận công đúng lúc này. Vui lòng thử lại."
        }
    }

    func submitDispute(
        item: WorkerWorkdayCheckItem,
        reasonCode: WorkerWorkdayDisputeReasonCode,
        reasonText: String,
        expectedWorkdays: Double?,
        idempotencyKey: String
    ) async throws -> WorkerWorkdayDisputeCreateResult {
        do {
            let result = try await workerService.createWorkdayDispute(
                entryId: item.entryId,
                periodId: item.periodId,
                reasonCode: reasonCode,
                reasonText: reasonText,
                expectedWorkdays: expectedWorkdays,
                note: nil,
                idempotencyKey: idempotencyKey
            )
            HapticsManager.success()
            let codeSuffix = result.requestCode.nilIfEmpty.map { " (\($0))" } ?? ""
            successToast = "Đã gửi báo sai công\(codeSuffix). QLDA & Kế toán sẽ đối chiếu lại."
            await load(periodId: selectedPeriodId)
            return result
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                sessionExpired = true
            }
            throw err
        }
    }
}

struct WorkerWorkdayCheckView: View {
    let workerService: WorkerPortalService
    var onOpenComplaints: () -> Void = {}
    let onSessionExpired: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore
    @StateObject private var viewModel: WorkerWorkdayCheckViewModel
    @State private var disputeTarget: WorkerWorkdayCheckItem? = nil
    @State private var nowDate: Date = Date()
    private let countdownTimer = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    init(
        workerService: WorkerPortalService,
        onOpenComplaints: @escaping () -> Void = {},
        onSessionExpired: @escaping () -> Void
    ) {
        self.workerService = workerService
        self.onOpenComplaints = onOpenComplaints
        self.onSessionExpired = onSessionExpired
        _viewModel = StateObject(wrappedValue: WorkerWorkdayCheckViewModel(workerService: workerService))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    HrpSectionHeading(title: "Check công hàng tháng")
                    Spacer()
                    Button {
                        HapticsManager.lightImpact()
                        Task { await viewModel.load() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(themeStore.palette.primary)
                            .frame(width: 34, height: 34)
                            .background(themeStore.palette.primaryLight, in: Circle())
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityLabel("Làm mới bảng công")
                }

                if !viewModel.periods.isEmpty {
                    periodFilterBar
                }

                if let toast = viewModel.successToast {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(SemanticColors.successText)
                        Text(toast)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SemanticColors.successText)
                        Spacer(minLength: 4)
                        Button {
                            viewModel.successToast = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(SemanticColors.successText)
                        }
                    }
                    .padding(12)
                    .background(SemanticColors.successBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous).stroke(SemanticColors.successBorder, lineWidth: 0.8))
                    .accessibilityIdentifier("workday_check_success_banner")
                }

                if let actionError = viewModel.actionError {
                    Text(actionError)
                        .font(.caption)
                        .foregroundStyle(SemanticColors.dangerText)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous).stroke(SemanticColors.dangerBorder, lineWidth: 0.8))
                        .accessibilityIdentifier("workday_check_action_error")
                }

                if viewModel.loading && viewModel.items.isEmpty {
                    VStack(spacing: 10) {
                        ProgressView().tint(themeStore.palette.primary)
                        Text("Đang tải bảng công…")
                            .font(.footnote)
                            .foregroundStyle(SemanticColors.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
                    .hrpCardSurface()
                } else if let errorMessage = viewModel.errorMessage, viewModel.items.isEmpty {
                    errorCard(errorMessage)
                } else if viewModel.verifiedItems.isEmpty {
                    emptyStateCard
                } else {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(viewModel.verifiedItems) { item in
                            workdayCheckCard(item)
                        }
                    }
                }

                complaintsCalloutCard
            }
            .padding(16)
        }
        .background(themeStore.palette.background)
        .refreshable {
            await viewModel.load()
        }
        .task {
            await viewModel.load()
        }
        .onReceive(countdownTimer) { tick in
            nowDate = tick
        }
        .onChange(of: viewModel.sessionExpired) { expired in
            if expired { onSessionExpired() }
        }
        .sheet(item: $disputeTarget) { item in
            WorkdayDisputeSheet(
                item: item,
                onSubmit: { reasonCode, reasonText, expectedWorkdays, idemKey in
                    try await viewModel.submitDispute(
                        item: item,
                        reasonCode: reasonCode,
                        reasonText: reasonText,
                        expectedWorkdays: expectedWorkdays,
                        idempotencyKey: idemKey
                    )
                }
            )
            .environmentObject(themeStore)
        }
        .accessibilityIdentifier("worker_workday_check_screen")
    }

    private var periodFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                periodChip(title: "Tất cả các kỳ", selected: viewModel.selectedPeriodId == nil, id: "workday_period_all") {
                    Task { await viewModel.selectPeriod(nil) }
                }
                ForEach(viewModel.periods) { period in
                    periodChip(
                        title: period.label,
                        selected: viewModel.selectedPeriodId == period.periodId,
                        id: "workday_period_\(period.periodId)"
                    ) {
                        Task { await viewModel.selectPeriod(period.periodId) }
                    }
                }
            }
        }
    }

    private func periodChip(title: String, selected: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button {
            HapticsManager.selection()
            action()
        } label: {
            Text(title)
                .font(.footnote.weight(.bold))
                .foregroundStyle(selected ? .white : SemanticColors.textPrimary)
                .padding(.horizontal, 14)
                .frame(minHeight: 38)
                .background(selected ? themeStore.palette.primary : SemanticColors.surface, in: Capsule())
                .overlay(Capsule().stroke(selected ? themeStore.palette.primary : SemanticColors.borderSubtle, lineWidth: 0.9))
        }
        .buttonStyle(HrpPressableButtonStyle())
        .accessibilityIdentifier(id)
    }

    private func workdayCheckCard(_ item: WorkerWorkdayCheckItem) -> some View {
        let windowMeta = WorkerPayrollContract.workdayWindowBadgeMeta(item.checkWindowStatus)
        let confirmMeta = WorkerPayrollContract.workdayConfirmationBadgeMeta(item.confirmationState)
        let countdown = WorkerPayrollContract.formatCountdown(deadlineIso: item.checkDeadlineAt, now: nowDate)
        let isConfirming = viewModel.confirmingRowId == item.rowId

        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.projectName)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(SemanticColors.textPrimary)
                        Text("Mã NV: \(item.employeeCode)")
                            .font(.caption.monospaced())
                            .foregroundStyle(SemanticColors.textSecondary)
                    }
                    Spacer(minLength: 6)
                    HrpStatusBadge(
                        text: item.periodLabel.nilIfEmpty ?? item.periodCode,
                        containerColor: themeStore.palette.primaryLight,
                        contentColor: themeStore.palette.primaryDark
                    )
                }

                FlowWrapLayout(spacing: 6) {
                    payrollBadge(windowMeta)
                    payrollBadge(confirmMeta)
                }
            }

            // Countdown / status banner
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "clock.fill")
                    .font(.caption)
                    .foregroundStyle(item.checkWindowStatus == "OPEN" && !countdown.expired ? themeStore.palette.primary : SemanticColors.textMuted)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    if item.checkWindowStatus == "OPEN" {
                        Text(countdown.label)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(countdown.expired ? SemanticColors.textSecondary : SemanticColors.textPrimary)
                        if let dl = item.checkDeadlineAt {
                            Text("Hạn check công: \(AttendanceDateUtils.formatTimestampVi(dl))")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(SemanticColors.textSecondary)
                        }
                    } else if item.checkWindowStatus == "FINALIZED" {
                        Text("Kế toán đã chốt công sang làm lương")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SemanticColors.successText)
                        if let fin = item.workdayFinalizedAt {
                            Text("Chốt lúc: \(AttendanceDateUtils.formatTimestampVi(fin))")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(SemanticColors.textSecondary)
                        }
                    } else {
                        Text("Đã hết thời gian check công")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SemanticColors.textSecondary)
                        if let dl = item.checkDeadlineAt {
                            Text("Hạn: \(AttendanceDateUtils.formatTimestampVi(dl)) · Chờ kế toán chốt công")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(SemanticColors.textMuted)
                        }
                    }
                    if let confirmedAt = item.confirmedAt {
                        Text("Xác nhận lúc: \(AttendanceDateUtils.formatTimestampVi(confirmedAt))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(SemanticColors.textMuted)
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)
            .accessibilityIdentifier("workday_check_countdown_\(item.rowId)")

            if let disputeCode = item.disputeRequestCode {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption2)
                        .foregroundStyle(SemanticColors.dangerText)
                    Text("Phiếu báo sai công: \(disputeCode)\(item.disputeStatus.map { " (\($0))" } ?? "")")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SemanticColors.dangerText)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous).stroke(SemanticColors.dangerBorder, lineWidth: 0.7))
            }

            // Workdays grid
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                workdayMetricTile("Công HC", value: WorkerPayrollContract.formatWorkdayNumber(item.hcWorkdays), highlighted: false)
                workdayMetricTile("Công CN", value: WorkerPayrollContract.formatWorkdayNumber(item.cnWorkdays), highlighted: false)
                workdayMetricTile("Công lễ", value: WorkerPayrollContract.formatWorkdayNumber(item.holidayWorkdays), highlighted: false)
                workdayMetricTile("Tổng công", value: WorkerPayrollContract.formatWorkdayNumber(item.totalWorkdays), highlighted: true)
                workdayMetricTile("Tổng giờ", value: item.totalHours != nil ? "\(WorkerPayrollContract.formatWorkdayNumber(item.totalHours))h" : "—", highlighted: false)
                if item.prevMonthWorkdays != nil {
                    workdayMetricTile("Công tháng trước", value: WorkerPayrollContract.formatWorkdayNumber(item.prevMonthWorkdays), highlighted: false)
                }
            }

            if item.canConfirm || item.canDispute {
                HStack(spacing: 8) {
                    if item.canConfirm {
                        Button {
                            Task { await viewModel.confirmWorkday(item: item) }
                        } label: {
                            HStack(spacing: 6) {
                                if isConfirming {
                                    ProgressView().tint(.white)
                                } else {
                                    Image(systemName: "checkmark.circle.fill")
                                }
                                Text(isConfirming ? "Đang xác nhận…" : "Xác nhận đúng công")
                                    .font(.caption.weight(.bold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .disabled(viewModel.confirmingRowId != nil)
                        .accessibilityIdentifier("workday_confirm_btn_\(item.rowId)")
                    }

                    if item.canDispute {
                        Button {
                            HapticsManager.lightImpact()
                            disputeTarget = item
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.bubble")
                                Text("Báo sai công")
                                    .font(.caption.weight(.bold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(SemanticColors.dangerText)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(SemanticColors.dangerBg.opacity(0.6), in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous).stroke(SemanticColors.dangerBorder, lineWidth: 0.9))
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .disabled(viewModel.confirmingRowId != nil)
                        .accessibilityIdentifier("workday_dispute_btn_\(item.rowId)")
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hrpCardSurface()
        .accessibilityIdentifier("workday_check_card_\(item.rowId)")
    }

    private func workdayMetricTile(_ label: String, value: String, highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(highlighted ? themeStore.palette.primaryDark : SemanticColors.textSecondary)
                .lineLimit(1)
            Text(value)
                .font(.subheadline.weight(.heavy).monospacedDigit())
                .foregroundStyle(highlighted ? themeStore.palette.primaryDark : SemanticColors.textPrimary)
                .lineLimit(1)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            highlighted ? themeStore.palette.primaryLight : SemanticColors.surfaceMuted,
            in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                .stroke(highlighted ? themeStore.palette.primary.opacity(0.35) : SemanticColors.borderSubtle.opacity(0.7), lineWidth: 0.7)
        )
    }

    private var emptyStateCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.circle")
                .font(.title2)
                .foregroundStyle(SemanticColors.textMuted)
            Text("Chưa có bảng công nào được phát hành")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(SemanticColors.textPrimary)
            Text("Khi kế toán dự án phát hành bảng công hàng tháng, số ngày công và nút xác nhận sẽ hiển thị tại đây.")
                .font(.footnote)
                .foregroundStyle(SemanticColors.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .hrpCardSurface()
        .accessibilityIdentifier("workday_check_empty")
    }

    private func errorCard(_ message: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title2)
                .foregroundStyle(SemanticColors.dangerText)
            Text(message)
                .font(.footnote)
                .foregroundStyle(SemanticColors.dangerText)
                .multilineTextAlignment(.center)
            Button {
                Task { await viewModel.load() }
            } label: {
                Text("Thử lại")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 40)
                    .background(themeStore.palette.primary, in: Capsule())
            }
            .buttonStyle(HrpPressableButtonStyle())
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .hrpCardSurface()
    }

    private var complaintsCalloutCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Cần gửi thêm ảnh chứng từ hoặc phản ánh khác?")
                .font(.caption.weight(.bold))
                .foregroundStyle(SemanticColors.textPrimary)
            Button {
                HapticsManager.lightImpact()
                onOpenComplaints()
            } label: {
                Label("Mở mục Kiến nghị - Khiếu nại", systemImage: "exclamationmark.bubble.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(themeStore.palette.primary)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(themeStore.palette.primaryLight, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
            }
            .buttonStyle(HrpPressableButtonStyle())
        }
        .padding(12)
        .hrpCardSurface()
    }
}

private struct WorkdayDisputeSheet: View {
    let item: WorkerWorkdayCheckItem
    let onSubmit: (WorkerWorkdayDisputeReasonCode, String, Double?, String) async throws -> WorkerWorkdayDisputeCreateResult

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var themeStore: ThemeStore

    @State private var reasonCode: WorkerWorkdayDisputeReasonCode = .missingWorkdays
    @State private var expectedWorkdaysText: String = ""
    @State private var reasonText: String = ""
    @State private var busy: Bool = false
    @State private var errorMessage: String? = nil
    @State private var idempotencyKey: String = PublicJobsContract.newIdempotencyKey()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.projectName)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(SemanticColors.textPrimary)
                        Text("\(item.periodLabel) · Mã NV: \(item.employeeCode)")
                            .font(.caption)
                            .foregroundStyle(SemanticColors.textSecondary)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .hrpMutedTile()

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Loại sai lệch")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SemanticColors.textSecondary)
                        ForEach(WorkerWorkdayDisputeReasonCode.allCases) { opt in
                            let selected = reasonCode == opt
                            Button {
                                HapticsManager.selection()
                                reasonCode = opt
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                                        .foregroundStyle(selected ? themeStore.palette.primary : SemanticColors.textMuted)
                                    Text(opt.label)
                                        .font(.footnote.weight(selected ? .bold : .regular))
                                        .foregroundStyle(SemanticColors.textPrimary)
                                    Spacer()
                                }
                                .padding(10)
                                .background(selected ? themeStore.palette.primaryLight : SemanticColors.surface, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous).stroke(selected ? themeStore.palette.primary : SemanticColors.borderSubtle, lineWidth: 0.8))
                            }
                            .buttonStyle(.plain)
                            .disabled(busy)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Số ngày công thực tế (tùy chọn)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SemanticColors.textSecondary)
                        TextField("VD: 26", text: $expectedWorkdaysText)
                            .keyboardType(.decimalPad)
                            .disabled(busy)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous).stroke(SemanticColors.borderSubtle, lineWidth: 0.8))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Mô tả chi tiết sai lệch *")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SemanticColors.textSecondary)
                        TextEditor(text: $reasonText)
                            .frame(minHeight: 96)
                            .padding(8)
                            .disabled(busy)
                            .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous).stroke(SemanticColors.borderSubtle, lineWidth: 0.8))
                            .accessibilityIdentifier("workday_dispute_reason_input")
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(SemanticColors.dangerText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                }
                .padding(16)
            }
            .background(themeStore.palette.background)
            .scrollDismissesKeyboard(.interactively)
            .dismissKeyboardOnTapOutside()
            .navigationTitle("Báo sai công")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                        .disabled(busy)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    submit()
                } label: {
                    HStack(spacing: 8) {
                        if busy { ProgressView().tint(.white) }
                        Text(busy ? "Đang gửi…" : "Gửi báo sai công")
                            .font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(busy)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
                .accessibilityIdentifier("workday_dispute_submit_button")
            }
        }
        .hrpSheetPresentation(detents: [.medium, .large])
    }

    private func submit() {
        guard !busy else { return }
        let trimmed = reasonText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 5 else {
            errorMessage = "Vui lòng mô tả cụ thể sai lệch ngày công (tối thiểu 5 ký tự)."
            HapticsManager.warning()
            return
        }
        let expNum = Double(expectedWorkdaysText.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "."))
        busy = true
        errorMessage = nil
        let key = idempotencyKey
        Task {
            defer { busy = false }
            do {
                _ = try await onSubmit(reasonCode, trimmed, expNum, key)
                dismiss()
            } catch let err as PortalApiError {
                HapticsManager.error()
                errorMessage = err.message
            } catch {
                HapticsManager.error()
                errorMessage = "Không thể gửi báo sai công lúc này."
            }
        }
    }
}

// MARK: - Payslips ViewModel & View

@MainActor
final class WorkerPayslipsViewModel: ObservableObject {
    @Published var periods: [WorkerPayrollPeriod] = []
    @Published var items: [WorkerPayslipItem] = []
    @Published var selectedPeriodId: String? = nil
    @Published var loading: Bool = true
    @Published var errorMessage: String? = nil
    @Published var actionError: String? = nil
    @Published var successToast: String? = nil
    @Published var confirmingRowId: String? = nil
    @Published var sessionExpired: Bool = false

    private let workerService: WorkerPortalService
    private var loadToken: Int = 0

    init(workerService: WorkerPortalService) {
        self.workerService = workerService
    }

    func selectPeriod(_ periodId: String?) async {
        let next = periodId?.nilIfEmpty
        selectedPeriodId = next
        await load(periodId: next)
    }

    func load(periodId: String? = nil) async {
        loadToken += 1
        let token = loadToken
        let targetPeriod = periodId ?? selectedPeriodId
        if items.isEmpty {
            loading = true
        }
        errorMessage = nil
        actionError = nil
        defer {
            if token == loadToken {
                loading = false
            }
        }
        do {
            let res = try await workerService.fetchPayslips(periodId: targetPeriod)
            guard token == loadToken && !Task.isCancelled else { return }
            if !res.periods.isEmpty || targetPeriod == nil {
                periods = res.periods
            }
            items = res.items
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            guard token == loadToken && !Task.isCancelled else { return }
            if err.isSessionExpired {
                sessionExpired = true
                return
            }
            errorMessage = err.message
        } catch {
            guard token == loadToken && !Task.isCancelled else { return }
            errorMessage = "Không tải được phiếu lương của bạn."
        }
    }

    func confirmPayslip(item: WorkerPayslipItem) async {
        guard confirmingRowId == nil else { return }
        confirmingRowId = item.payslipRowId
        actionError = nil
        successToast = nil
        defer { confirmingRowId = nil }
        do {
            let res = try await workerService.confirmPayslip(rowId: item.payslipRowId)
            HapticsManager.success()
            successToast = res.alreadyConfirmed
                ? "Bạn đã xác nhận phiếu lương này trước đó."
                : "Đã xác nhận phiếu lương đúng (\(item.projectName) · \(item.periodLabel))."
            await load(periodId: selectedPeriodId)
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                sessionExpired = true
                return
            }
            HapticsManager.error()
            actionError = err.message
        } catch {
            HapticsManager.error()
            actionError = "Không thể xác nhận phiếu lương lúc này. Vui lòng thử lại."
        }
    }

    func disputePayslip(
        item: WorkerPayslipItem,
        reasonText: String,
        idempotencyKey: String
    ) async throws -> WorkerConfirmPayslipResult {
        do {
            let res = try await workerService.disputePayslip(
                rowId: item.payslipRowId,
                reasonText: reasonText,
                idempotencyKey: idempotencyKey
            )
            HapticsManager.success()
            let codeSuffix = res.dispute?.requestCode.nilIfEmpty.map { " (\($0))" } ?? ""
            successToast = "Đã gửi báo sai lương\(codeSuffix). Kế toán dự án sẽ kiểm tra lại."
            await load(periodId: selectedPeriodId)
            return res
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                sessionExpired = true
            }
            throw err
        }
    }
}

struct WorkerPayslipsView: View {
    let workerService: WorkerPortalService
    let onJumpToSalaryAdvances: (String?) -> Void
    var onOpenComplaints: () -> Void = {}
    let onSessionExpired: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore
    @StateObject private var viewModel: WorkerPayslipsViewModel
    @State private var disputeTarget: WorkerPayslipItem? = nil

    init(
        workerService: WorkerPortalService,
        onJumpToSalaryAdvances: @escaping (String?) -> Void,
        onOpenComplaints: @escaping () -> Void = {},
        onSessionExpired: @escaping () -> Void
    ) {
        self.workerService = workerService
        self.onJumpToSalaryAdvances = onJumpToSalaryAdvances
        self.onOpenComplaints = onOpenComplaints
        self.onSessionExpired = onSessionExpired
        _viewModel = StateObject(wrappedValue: WorkerPayslipsViewModel(workerService: workerService))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    HrpSectionHeading(title: "Phiếu lương hàng tháng")
                    Spacer()
                    Button {
                        HapticsManager.lightImpact()
                        Task { await viewModel.load() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(themeStore.palette.primary)
                            .frame(width: 34, height: 34)
                            .background(themeStore.palette.primaryLight, in: Circle())
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityLabel("Làm mới phiếu lương")
                }

                if !viewModel.periods.isEmpty {
                    periodFilterBar
                }

                if let toast = viewModel.successToast {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(SemanticColors.successText)
                        Text(toast)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SemanticColors.successText)
                        Spacer(minLength: 4)
                        Button {
                            viewModel.successToast = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(SemanticColors.successText)
                        }
                    }
                    .padding(12)
                    .background(SemanticColors.successBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous).stroke(SemanticColors.successBorder, lineWidth: 0.8))
                    .accessibilityIdentifier("payslip_success_banner")
                }

                if let actionError = viewModel.actionError {
                    Text(actionError)
                        .font(.caption)
                        .foregroundStyle(SemanticColors.dangerText)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous).stroke(SemanticColors.dangerBorder, lineWidth: 0.8))
                        .accessibilityIdentifier("payslip_action_error")
                }

                if viewModel.loading && viewModel.items.isEmpty {
                    VStack(spacing: 10) {
                        ProgressView().tint(themeStore.palette.primary)
                        Text("Đang tải phiếu lương…")
                            .font(.footnote)
                            .foregroundStyle(SemanticColors.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
                    .hrpCardSurface()
                } else if let errorMessage = viewModel.errorMessage, viewModel.items.isEmpty {
                    errorCard(errorMessage)
                } else if viewModel.items.isEmpty {
                    emptyStateCard
                } else {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(viewModel.items) { item in
                            payslipCard(item)
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(themeStore.palette.background)
        .refreshable {
            await viewModel.load()
        }
        .task {
            await viewModel.load()
        }
        .onChange(of: viewModel.sessionExpired) { expired in
            if expired { onSessionExpired() }
        }
        .sheet(item: $disputeTarget) { item in
            PayslipDisputeSheet(
                item: item,
                onSubmit: { reasonText, idemKey in
                    try await viewModel.disputePayslip(
                        item: item,
                        reasonText: reasonText,
                        idempotencyKey: idemKey
                    )
                }
            )
            .environmentObject(themeStore)
        }
        .accessibilityIdentifier("worker_payslips_screen")
    }

    private var periodFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                periodChip(title: "Tất cả các kỳ", selected: viewModel.selectedPeriodId == nil, id: "payslip_period_all") {
                    Task { await viewModel.selectPeriod(nil) }
                }
                ForEach(viewModel.periods) { period in
                    periodChip(
                        title: period.label,
                        selected: viewModel.selectedPeriodId == period.periodId,
                        id: "payslip_period_\(period.periodId)"
                    ) {
                        Task { await viewModel.selectPeriod(period.periodId) }
                    }
                }
            }
        }
    }

    private func periodChip(title: String, selected: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button {
            HapticsManager.selection()
            action()
        } label: {
            Text(title)
                .font(.footnote.weight(.bold))
                .foregroundStyle(selected ? .white : SemanticColors.textPrimary)
                .padding(.horizontal, 14)
                .frame(minHeight: 38)
                .background(selected ? themeStore.palette.primary : SemanticColors.surface, in: Capsule())
                .overlay(Capsule().stroke(selected ? themeStore.palette.primary : SemanticColors.borderSubtle, lineWidth: 0.9))
        }
        .buttonStyle(HrpPressableButtonStyle())
        .accessibilityIdentifier(id)
    }

    private func payslipCard(_ item: WorkerPayslipItem) -> some View {
        let payMeta = WorkerPayrollContract.payslipPaymentBadgeMeta(item.paymentStatus)
        let confirmMeta = WorkerPayrollContract.payslipConfirmationBadgeMeta(item.confirmationState)
        let isConfirming = viewModel.confirmingRowId == item.payslipRowId

        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.projectName)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(SemanticColors.textPrimary)
                        Text("Mã NV: \(item.employeeCode) · Tổng công: \(WorkerPayrollContract.formatWorkdayNumber(item.totalWorkdays))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(SemanticColors.textSecondary)
                    }
                    Spacer(minLength: 6)
                    HrpStatusBadge(
                        text: item.periodLabel.nilIfEmpty ?? item.periodCode,
                        containerColor: themeStore.palette.primaryLight,
                        contentColor: themeStore.palette.primaryDark
                    )
                }

                FlowWrapLayout(spacing: 6) {
                    payrollBadge(payMeta)
                    payrollBadge(confirmMeta)
                }
            }

            // Net Pay Hero Banner
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Thực lĩnh")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SemanticColors.heroIncomeText.opacity(0.9))
                    Spacer()
                    Image(systemName: "banknote.fill")
                        .foregroundStyle(SemanticColors.successText)
                }
                Text(WorkerPayrollContract.formatVnd(item.netPayVnd))
                    .font(.title2.weight(.heavy).monospacedDigit())
                    .foregroundStyle(SemanticColors.heroIncomeText)
                    .accessibilityIdentifier("payslip_net_pay_\(item.payslipRowId)")
                if let paidAt = item.paidAt {
                    Text("Đã chi lương lúc \(AttendanceDateUtils.formatTimestampVi(paidAt))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(SemanticColors.heroIncomeText.opacity(0.85))
                } else if let publishedAt = item.publishedAt {
                    Text("Công bố lúc \(AttendanceDateUtils.formatTimestampVi(publishedAt))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(SemanticColors.heroIncomeText.opacity(0.85))
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SemanticColors.heroIncomeBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous).stroke(SemanticColors.heroIncomeBorder, lineWidth: 0.8))

            // Earnings & Deductions breakdown
            VStack(spacing: 7) {
                breakdownRow("Lương cơ bản", value: WorkerPayrollContract.formatVnd(item.baseSalaryVnd))
                breakdownRow("Lương tăng ca", value: WorkerPayrollContract.formatVnd(item.overtimeSalaryVnd))
                breakdownRow("Phụ cấp / Thưởng", value: WorkerPayrollContract.formatVnd(item.allowanceBonusVnd))
                Divider()
                breakdownRow("Tổng thu nhập", value: WorkerPayrollContract.formatVnd(item.grossIncomeVnd), bold: true)
                Divider()

                HStack(alignment: .center, spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Đã trừ ứng lương")
                            .font(.caption)
                            .foregroundStyle(SemanticColors.textSecondary)
                        Button {
                            onJumpToSalaryAdvances(item.periodCode)
                        } label: {
                            HStack(spacing: 4) {
                                Text("Xem Lịch sử ứng lương")
                                    .font(.caption2.weight(.bold))
                                Image(systemName: "arrow.right.circle.fill")
                                    .font(.caption2)
                            }
                            .foregroundStyle(themeStore.palette.primary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("payslip_jump_advances_\(item.payslipRowId)")
                    }
                    Spacer()
                    Text("-\(WorkerPayrollContract.formatVnd(item.advanceDeductionVnd))")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(SemanticColors.dangerText)
                }

                breakdownRow(
                    "Khấu trừ khác",
                    value: "-\(WorkerPayrollContract.formatVnd(item.otherDeductionVnd))",
                    valueColor: SemanticColors.textPrimary
                )
            }
            .padding(12)
            .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)

            if let disputeCode = item.disputeRequestCode {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption2)
                        .foregroundStyle(SemanticColors.dangerText)
                    Text("Phiếu báo sai lương: \(disputeCode)\(item.disputeStatus.map { " (\($0))" } ?? "")")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SemanticColors.dangerText)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous).stroke(SemanticColors.dangerBorder, lineWidth: 0.7))
            }

            if item.canConfirm || item.canDispute {
                HStack(spacing: 8) {
                    if item.canConfirm {
                        Button {
                            Task { await viewModel.confirmPayslip(item: item) }
                        } label: {
                            HStack(spacing: 6) {
                                if isConfirming {
                                    ProgressView().tint(.white)
                                } else {
                                    Image(systemName: "checkmark.circle.fill")
                                }
                                Text(isConfirming ? "Đang xác nhận…" : "Xác nhận phiếu lương")
                                    .font(.caption.weight(.bold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .disabled(viewModel.confirmingRowId != nil)
                        .accessibilityIdentifier("payslip_confirm_btn_\(item.payslipRowId)")
                    }

                    if item.canDispute {
                        Button {
                            HapticsManager.lightImpact()
                            disputeTarget = item
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.bubble")
                                Text("Báo sai lương")
                                    .font(.caption.weight(.bold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(SemanticColors.dangerText)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(SemanticColors.dangerBg.opacity(0.6), in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous).stroke(SemanticColors.dangerBorder, lineWidth: 0.9))
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .disabled(viewModel.confirmingRowId != nil)
                        .accessibilityIdentifier("payslip_dispute_btn_\(item.payslipRowId)")
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hrpCardSurface()
        .accessibilityIdentifier("payslip_card_\(item.payslipRowId)")
    }

    private func breakdownRow(
        _ label: String,
        value: String,
        bold: Bool = false,
        valueColor: Color = SemanticColors.textPrimary
    ) -> some View {
        HStack {
            Text(label)
                .font(bold ? .caption.weight(.bold) : .caption)
                .foregroundStyle(bold ? SemanticColors.textPrimary : SemanticColors.textSecondary)
            Spacer()
            Text(value)
                .font((bold ? Font.footnote : Font.caption).weight(bold ? .heavy : .semibold).monospacedDigit())
                .foregroundStyle(valueColor)
        }
    }

    private var emptyStateCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "doc.text")
                .font(.title2)
                .foregroundStyle(SemanticColors.textMuted)
            Text("Chưa có phiếu lương nào được phát hành")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(SemanticColors.textPrimary)
            Text("Sau khi kế toán chốt công và công bố bảng lương dự án, phiếu lương chi tiết sẽ hiển thị tại đây.")
                .font(.footnote)
                .foregroundStyle(SemanticColors.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .hrpCardSurface()
        .accessibilityIdentifier("payslips_empty")
    }

    private func errorCard(_ message: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title2)
                .foregroundStyle(SemanticColors.dangerText)
            Text(message)
                .font(.footnote)
                .foregroundStyle(SemanticColors.dangerText)
                .multilineTextAlignment(.center)
            Button {
                Task { await viewModel.load() }
            } label: {
                Text("Thử lại")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 40)
                    .background(themeStore.palette.primary, in: Capsule())
            }
            .buttonStyle(HrpPressableButtonStyle())
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .hrpCardSurface()
    }
}

private struct PayslipDisputeSheet: View {
    let item: WorkerPayslipItem
    let onSubmit: (String, String) async throws -> WorkerConfirmPayslipResult

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var themeStore: ThemeStore

    @State private var reasonText: String = ""
    @State private var busy: Bool = false
    @State private var errorMessage: String? = nil
    @State private var idempotencyKey: String = PublicJobsContract.newIdempotencyKey()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.projectName)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(SemanticColors.textPrimary)
                        Text("\(item.periodLabel) · Thực lĩnh hiển thị: \(WorkerPayrollContract.formatVnd(item.netPayVnd))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(SemanticColors.textSecondary)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .hrpMutedTile()

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Nội dung sai lệch trên phiếu lương *")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SemanticColors.textSecondary)
                        TextEditor(text: $reasonText)
                            .frame(minHeight: 110)
                            .padding(8)
                            .disabled(busy)
                            .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous).stroke(SemanticColors.borderSubtle, lineWidth: 0.8))
                            .accessibilityIdentifier("payslip_dispute_reason_input")
                        Text("VD: Khoản phụ cấp chuyên cần hoặc khấu trừ ứng lương chưa khớp với thực tế.")
                            .font(.caption2)
                            .foregroundStyle(SemanticColors.textMuted)
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(SemanticColors.dangerText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                }
                .padding(16)
            }
            .background(themeStore.palette.background)
            .scrollDismissesKeyboard(.interactively)
            .dismissKeyboardOnTapOutside()
            .navigationTitle("Báo sai lương")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                        .disabled(busy)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    submit()
                } label: {
                    HStack(spacing: 8) {
                        if busy { ProgressView().tint(.white) }
                        Text(busy ? "Đang gửi…" : "Gửi báo sai lương")
                            .font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(busy)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
                .accessibilityIdentifier("payslip_dispute_submit_button")
            }
        }
        .hrpSheetPresentation(detents: [.medium, .large])
    }

    private func submit() {
        guard !busy else { return }
        let trimmed = reasonText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 5 else {
            errorMessage = "Vui lòng mô tả cụ thể khoản lương / khấu trừ chưa đúng (tối thiểu 5 ký tự)."
            HapticsManager.warning()
            return
        }
        busy = true
        errorMessage = nil
        let key = idempotencyKey
        Task {
            defer { busy = false }
            do {
                _ = try await onSubmit(trimmed, key)
                dismiss()
            } catch let err as PortalApiError {
                HapticsManager.error()
                errorMessage = err.message
            } catch {
                HapticsManager.error()
                errorMessage = "Không thể gửi báo sai lương lúc này."
            }
        }
    }
}

private func payrollBadge(_ meta: WorkerPayrollBadgeMeta) -> some View {
    let style: (bg: Color, fg: Color, border: Color) = {
        switch meta.tone {
        case .success:
            return (SemanticColors.successBg, SemanticColors.successText, SemanticColors.successBorder)
        case .warning:
            return (SemanticColors.warningBg, SemanticColors.warningText, SemanticColors.warningBorder)
        case .danger:
            return (SemanticColors.dangerBg, SemanticColors.dangerText, SemanticColors.dangerBorder)
        case .info:
            return (SemanticColors.infoBg, SemanticColors.infoText, SemanticColors.infoBorder)
        case .neutral:
            return (SemanticColors.surfaceMuted, SemanticColors.textSecondary, SemanticColors.borderSubtle)
        }
    }()
    return HrpStatusBadge(
        text: meta.label,
        containerColor: style.bg,
        contentColor: style.fg,
        borderColor: style.border
    )
}
