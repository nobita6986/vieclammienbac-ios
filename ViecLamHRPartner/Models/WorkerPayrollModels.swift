import Foundation

// MARK: - Payroll Hub Sub-Tabs

enum WorkerPayrollSubTab: String, CaseIterable, Identifiable, Equatable {
    case check
    case payslips
    case advances

    var id: String { rawValue }

    var label: String {
        switch self {
        case .check: return "Check công"
        case .payslips: return "Phiếu lương"
        case .advances: return "Ứng lương"
        }
    }

    var systemImage: String {
        switch self {
        case .check: return "checkmark.circle"
        case .payslips: return "doc.text"
        case .advances: return "wallet.pass"
        }
    }

    static func fromQueryValue(_ raw: String?) -> WorkerPayrollSubTab? {
        guard let norm = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !norm.isEmpty else {
            return nil
        }
        switch norm {
        case "check", "workday", "workday-check", "workdays":
            return .check
        case "payslip", "payslips", "salary":
            return .payslips
        case "advance", "advances", "salary-advances":
            return .advances
        default:
            return nil
        }
    }
}

// MARK: - Forward-Compatible Codable Helpers

/// Decodes JSON number or numeric string into `Double?` without failing on unknown/malformed values.
struct FlexibleOptionalDouble: Codable, Equatable {
    let value: Double?

    init(_ value: Double?) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            value = nil
            return
        }
        if let d = try? container.decode(Double.self), d.isFinite {
            value = d == 0 ? 0 : d
            return
        }
        if let i = try? container.decode(Int.self) {
            value = Double(i)
            return
        }
        if let s = try? container.decode(String.self) {
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if let d = Double(trimmed), d.isFinite {
                value = d == 0 ? 0 : d
                return
            }
        }
        value = nil
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

/// Decodes VND decimal string or JSON number into a normalized string (default `"0"`).
struct FlexibleVndAmount: Codable, Equatable {
    let rawString: String

    init(_ rawString: String) {
        self.rawString = rawString
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            rawString = "0"
            return
        }
        if let s = try? container.decode(String.self) {
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            rawString = trimmed.isEmpty ? "0" : trimmed
            return
        }
        if let i = try? container.decode(Int64.self) {
            rawString = String(i)
            return
        }
        if let d = try? container.decode(Double.self), d.isFinite {
            rawString = String(format: "%.0f", d.rounded())
            return
        }
        rawString = "0"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawString)
    }
}

// MARK: - Shared Worker & Period Models

struct WorkerPayrollWorkerSummary: Codable, Equatable {
    let workerAccountId: String
    let workerId: String?
    let workerCode: String?
    let displayName: String

    enum CodingKeys: String, CodingKey {
        case workerAccountId = "worker_account_id"
        case workerId = "worker_id"
        case workerCode = "worker_code"
        case displayName = "display_name"
    }

    init(
        workerAccountId: String = "",
        workerId: String? = nil,
        workerCode: String? = nil,
        displayName: String = ""
    ) {
        self.workerAccountId = workerAccountId
        self.workerId = workerId
        self.workerCode = workerCode
        self.displayName = displayName
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        workerAccountId = (try? c.decodeIfPresent(String.self, forKey: .workerAccountId)) ?? ""
        workerId = (try? c.decodeIfPresent(String.self, forKey: .workerId))?.nilIfEmpty
        workerCode = (try? c.decodeIfPresent(String.self, forKey: .workerCode))?.nilIfEmpty
        displayName = (try? c.decodeIfPresent(String.self, forKey: .displayName)) ?? ""
    }
}

struct WorkerPayrollPeriod: Codable, Equatable, Identifiable {
    let periodId: String
    let periodCode: String
    let label: String
    let defaultStartDate: String?
    let defaultEndDate: String?
    let status: String

    var id: String { periodId }

    enum CodingKeys: String, CodingKey {
        case periodId = "period_id"
        case periodCode = "period_code"
        case label
        case defaultStartDate = "default_start_date"
        case defaultEndDate = "default_end_date"
        case status
    }

    init(
        periodId: String,
        periodCode: String,
        label: String,
        defaultStartDate: String? = nil,
        defaultEndDate: String? = nil,
        status: String = "OPEN"
    ) {
        self.periodId = periodId
        self.periodCode = periodCode
        self.label = label
        self.defaultStartDate = defaultStartDate
        self.defaultEndDate = defaultEndDate
        self.status = status
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        periodId = (try? c.decodeIfPresent(String.self, forKey: .periodId)) ?? ""
        periodCode = (try? c.decodeIfPresent(String.self, forKey: .periodCode)) ?? ""
        label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? periodCode
        defaultStartDate = (try? c.decodeIfPresent(String.self, forKey: .defaultStartDate))?.nilIfEmpty
        defaultEndDate = (try? c.decodeIfPresent(String.self, forKey: .defaultEndDate))?.nilIfEmpty
        status = ((try? c.decodeIfPresent(String.self, forKey: .status)) ?? "OPEN").uppercased()
    }
}

// MARK: - Workday Check Models

struct WorkerWorkdayCheckItem: Codable, Equatable, Identifiable {
    let rowId: String
    let batchId: String
    let periodId: String
    let periodCode: String
    let periodLabel: String
    let projectId: String
    let projectName: String
    let entryId: String
    let employeeCode: String
    let totalWorkdays: Double?
    let hcWorkdays: Double?
    let cnWorkdays: Double?
    let holidayWorkdays: Double?
    let prevMonthWorkdays: Double?
    let totalHours: Double?
    let matchTier: String
    let publishedAt: String?
    let checkOpenedAt: String?
    let checkDeadlineAt: String?
    let workdayFinalizedAt: String?
    let checkWindowDays: Int
    let checkWindowStatus: String
    let confirmationState: String?
    let confirmedAt: String?
    let workerNote: String?
    let disputeRequestId: String?
    let disputeRequestCode: String?
    let disputeStatus: String?
    let canConfirm: Bool
    let canDispute: Bool

    var id: String { rowId }

    var isVerifiedMatch: Bool {
        let tier = matchTier.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return tier.isEmpty || tier == "AUTO_DETERMINISTIC" || tier == "CONFIRMED_MANUAL"
    }

    enum CodingKeys: String, CodingKey {
        case rowId = "row_id"
        case batchId = "batch_id"
        case periodId = "period_id"
        case periodCode = "period_code"
        case periodLabel = "period_label"
        case projectId = "project_id"
        case projectName = "project_name"
        case entryId = "entry_id"
        case employeeCode = "employee_code"
        case totalWorkdays = "total_workdays"
        case hcWorkdays = "hc_workdays"
        case cnWorkdays = "cn_workdays"
        case holidayWorkdays = "holiday_workdays"
        case prevMonthWorkdays = "prev_month_workdays"
        case totalHours = "total_hours"
        case matchTier = "match_tier"
        case publishedAt = "published_at"
        case checkOpenedAt = "check_opened_at"
        case checkDeadlineAt = "check_deadline_at"
        case workdayFinalizedAt = "workday_finalized_at"
        case checkWindowDays = "check_window_days"
        case checkWindowStatus = "check_window_status"
        case confirmationState = "confirmation_state"
        case confirmedAt = "confirmed_at"
        case workerNote = "worker_note"
        case disputeRequestId = "dispute_request_id"
        case disputeRequestCode = "dispute_request_code"
        case disputeStatus = "dispute_status"
        case canConfirm = "can_confirm"
        case canDispute = "can_dispute"
    }

    init(
        rowId: String,
        batchId: String = "",
        periodId: String,
        periodCode: String,
        periodLabel: String,
        projectId: String,
        projectName: String,
        entryId: String,
        employeeCode: String,
        totalWorkdays: Double? = nil,
        hcWorkdays: Double? = nil,
        cnWorkdays: Double? = nil,
        holidayWorkdays: Double? = nil,
        prevMonthWorkdays: Double? = nil,
        totalHours: Double? = nil,
        matchTier: String = "AUTO_DETERMINISTIC",
        publishedAt: String? = nil,
        checkOpenedAt: String? = nil,
        checkDeadlineAt: String? = nil,
        workdayFinalizedAt: String? = nil,
        checkWindowDays: Int = 3,
        checkWindowStatus: String = "OPEN",
        confirmationState: String? = nil,
        confirmedAt: String? = nil,
        workerNote: String? = nil,
        disputeRequestId: String? = nil,
        disputeRequestCode: String? = nil,
        disputeStatus: String? = nil,
        canConfirm: Bool = false,
        canDispute: Bool = false
    ) {
        self.rowId = rowId
        self.batchId = batchId
        self.periodId = periodId
        self.periodCode = periodCode
        self.periodLabel = periodLabel
        self.projectId = projectId
        self.projectName = projectName
        self.entryId = entryId
        self.employeeCode = employeeCode
        self.totalWorkdays = totalWorkdays
        self.hcWorkdays = hcWorkdays
        self.cnWorkdays = cnWorkdays
        self.holidayWorkdays = holidayWorkdays
        self.prevMonthWorkdays = prevMonthWorkdays
        self.totalHours = totalHours
        self.matchTier = matchTier
        self.publishedAt = publishedAt
        self.checkOpenedAt = checkOpenedAt
        self.checkDeadlineAt = checkDeadlineAt
        self.workdayFinalizedAt = workdayFinalizedAt
        self.checkWindowDays = checkWindowDays
        self.checkWindowStatus = checkWindowStatus
        self.confirmationState = confirmationState
        self.confirmedAt = confirmedAt
        self.workerNote = workerNote
        self.disputeRequestId = disputeRequestId
        self.disputeRequestCode = disputeRequestCode
        self.disputeStatus = disputeStatus
        self.canConfirm = canConfirm
        self.canDispute = canDispute
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rowId = (try? c.decodeIfPresent(String.self, forKey: .rowId)) ?? ""
        batchId = (try? c.decodeIfPresent(String.self, forKey: .batchId)) ?? ""
        periodId = (try? c.decodeIfPresent(String.self, forKey: .periodId)) ?? ""
        periodCode = (try? c.decodeIfPresent(String.self, forKey: .periodCode)) ?? ""
        periodLabel = (try? c.decodeIfPresent(String.self, forKey: .periodLabel)) ?? periodCode
        projectId = (try? c.decodeIfPresent(String.self, forKey: .projectId)) ?? ""
        projectName = (try? c.decodeIfPresent(String.self, forKey: .projectName)) ?? ""
        entryId = (try? c.decodeIfPresent(String.self, forKey: .entryId)) ?? ""
        employeeCode = (try? c.decodeIfPresent(String.self, forKey: .employeeCode)) ?? ""
        totalWorkdays = (try? c.decodeIfPresent(FlexibleOptionalDouble.self, forKey: .totalWorkdays))?.value
        hcWorkdays = (try? c.decodeIfPresent(FlexibleOptionalDouble.self, forKey: .hcWorkdays))?.value
        cnWorkdays = (try? c.decodeIfPresent(FlexibleOptionalDouble.self, forKey: .cnWorkdays))?.value
        holidayWorkdays = (try? c.decodeIfPresent(FlexibleOptionalDouble.self, forKey: .holidayWorkdays))?.value
        prevMonthWorkdays = (try? c.decodeIfPresent(FlexibleOptionalDouble.self, forKey: .prevMonthWorkdays))?.value
        totalHours = (try? c.decodeIfPresent(FlexibleOptionalDouble.self, forKey: .totalHours))?.value
        matchTier = (try? c.decodeIfPresent(String.self, forKey: .matchTier)) ?? "AUTO_DETERMINISTIC"
        publishedAt = (try? c.decodeIfPresent(String.self, forKey: .publishedAt))?.nilIfEmpty
        checkOpenedAt = (try? c.decodeIfPresent(String.self, forKey: .checkOpenedAt))?.nilIfEmpty
        checkDeadlineAt = (try? c.decodeIfPresent(String.self, forKey: .checkDeadlineAt))?.nilIfEmpty
        workdayFinalizedAt = (try? c.decodeIfPresent(String.self, forKey: .workdayFinalizedAt))?.nilIfEmpty
        checkWindowDays = (try? c.decodeIfPresent(Int.self, forKey: .checkWindowDays)) ?? 3
        checkWindowStatus = ((try? c.decodeIfPresent(String.self, forKey: .checkWindowStatus)) ?? "EXPIRED").uppercased()
        confirmationState = (try? c.decodeIfPresent(String.self, forKey: .confirmationState))?.nilIfEmpty?.uppercased()
        confirmedAt = (try? c.decodeIfPresent(String.self, forKey: .confirmedAt))?.nilIfEmpty
        workerNote = (try? c.decodeIfPresent(String.self, forKey: .workerNote))?.nilIfEmpty
        disputeRequestId = (try? c.decodeIfPresent(String.self, forKey: .disputeRequestId))?.nilIfEmpty
        disputeRequestCode = (try? c.decodeIfPresent(String.self, forKey: .disputeRequestCode))?.nilIfEmpty
        disputeStatus = (try? c.decodeIfPresent(String.self, forKey: .disputeStatus))?.nilIfEmpty
        canConfirm = (try? c.decodeIfPresent(Bool.self, forKey: .canConfirm)) ?? false
        canDispute = (try? c.decodeIfPresent(Bool.self, forKey: .canDispute)) ?? false
    }
}

struct WorkerWorkdayCheckList: Codable, Equatable {
    let ok: Bool
    let worker: WorkerPayrollWorkerSummary
    let periods: [WorkerPayrollPeriod]
    let items: [WorkerWorkdayCheckItem]

    enum CodingKeys: String, CodingKey {
        case ok, worker, periods, items
    }

    init(
        ok: Bool = true,
        worker: WorkerPayrollWorkerSummary,
        periods: [WorkerPayrollPeriod],
        items: [WorkerWorkdayCheckItem]
    ) {
        self.ok = ok
        self.worker = worker
        self.periods = periods
        self.items = items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ok = (try? c.decodeIfPresent(Bool.self, forKey: .ok)) ?? true
        worker = (try? c.decodeIfPresent(WorkerPayrollWorkerSummary.self, forKey: .worker)) ?? WorkerPayrollWorkerSummary()
        periods = (try? c.decodeIfPresent([WorkerPayrollPeriod].self, forKey: .periods)) ?? []
        items = (try? c.decodeIfPresent([WorkerWorkdayCheckItem].self, forKey: .items)) ?? []
    }
}

struct WorkerWorkdayConfirmation: Codable, Equatable {
    let confirmationId: String
    let rowId: String
    let periodId: String
    let projectId: String
    let confirmationState: String
    let confirmedAt: String
    let workerNote: String?

    enum CodingKeys: String, CodingKey {
        case confirmationId = "confirmation_id"
        case rowId = "row_id"
        case periodId = "period_id"
        case projectId = "project_id"
        case confirmationState = "confirmation_state"
        case confirmedAt = "confirmed_at"
        case workerNote = "worker_note"
    }

    init(
        confirmationId: String,
        rowId: String,
        periodId: String,
        projectId: String,
        confirmationState: String,
        confirmedAt: String,
        workerNote: String? = nil
    ) {
        self.confirmationId = confirmationId
        self.rowId = rowId
        self.periodId = periodId
        self.projectId = projectId
        self.confirmationState = confirmationState
        self.confirmedAt = confirmedAt
        self.workerNote = workerNote
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        confirmationId = (try? c.decodeIfPresent(String.self, forKey: .confirmationId)) ?? ""
        rowId = (try? c.decodeIfPresent(String.self, forKey: .rowId)) ?? ""
        periodId = (try? c.decodeIfPresent(String.self, forKey: .periodId)) ?? ""
        projectId = (try? c.decodeIfPresent(String.self, forKey: .projectId)) ?? ""
        confirmationState = ((try? c.decodeIfPresent(String.self, forKey: .confirmationState)) ?? "CONFIRMED_BY_WORKER").uppercased()
        confirmedAt = (try? c.decodeIfPresent(String.self, forKey: .confirmedAt)) ?? ""
        workerNote = (try? c.decodeIfPresent(String.self, forKey: .workerNote))?.nilIfEmpty
    }
}

struct WorkerConfirmWorkdayResult: Codable, Equatable {
    let ok: Bool
    let confirmation: WorkerWorkdayConfirmation
    let alreadyConfirmed: Bool

    enum CodingKeys: String, CodingKey {
        case ok, confirmation
        case alreadyConfirmed = "already_confirmed"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ok = (try? c.decodeIfPresent(Bool.self, forKey: .ok)) ?? true
        confirmation = try c.decode(WorkerWorkdayConfirmation.self, forKey: .confirmation)
        alreadyConfirmed = (try? c.decodeIfPresent(Bool.self, forKey: .alreadyConfirmed)) ?? false
    }
}

enum WorkerWorkdayDisputeReasonCode: String, CaseIterable, Identifiable, Equatable {
    case missingWorkdays = "MISSING_WORKDAYS"
    case wrongHours = "WRONG_HOURS"
    case missingOvertime = "MISSING_OVERTIME"
    case other = "OTHER"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .missingWorkdays: return "Thiếu ngày công so với thực tế đi làm"
        case .wrongHours: return "Sai số giờ thực tế / tăng ca"
        case .missingOvertime: return "Thiếu công Chủ nhật / ngày lễ"
        case .other: return "Khiếu nại công / lương khác"
        }
    }
}

struct WorkerWorkdayDisputeCreateResult: Equatable {
    let requestId: String
    let requestCode: String
    let status: String
}

// MARK: - Payslip Models

struct WorkerPayslipItem: Codable, Equatable, Identifiable {
    let payslipRowId: String
    let payslipBatchId: String
    let periodId: String
    let periodCode: String
    let periodLabel: String
    let projectId: String
    let projectName: String
    let entryId: String
    let employeeCode: String
    let totalWorkdays: Double?
    let baseSalaryVnd: String
    let overtimeSalaryVnd: String
    let allowanceBonusVnd: String
    let grossIncomeVnd: String
    let advanceDeductionVnd: String
    let systemAdvanceDeductionVnd: String
    let otherDeductionVnd: String
    let netPayVnd: String
    let paymentStatus: String
    let publishedAt: String?
    let paidAt: String?
    let confirmationState: String?
    let confirmedAt: String?
    let workerNote: String?
    let disputeRequestId: String?
    let disputeRequestCode: String?
    let disputeStatus: String?
    let canConfirm: Bool
    let canDispute: Bool

    var id: String { payslipRowId }

    var isPaid: Bool {
        paymentStatus.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "PAID"
    }

    enum CodingKeys: String, CodingKey {
        case payslipRowId = "payslip_row_id"
        case payslipBatchId = "payslip_batch_id"
        case periodId = "period_id"
        case periodCode = "period_code"
        case periodLabel = "period_label"
        case projectId = "project_id"
        case projectName = "project_name"
        case entryId = "entry_id"
        case employeeCode = "employee_code"
        case totalWorkdays = "total_workdays"
        case baseSalaryVnd = "base_salary_vnd"
        case overtimeSalaryVnd = "overtime_salary_vnd"
        case allowanceBonusVnd = "allowance_bonus_vnd"
        case grossIncomeVnd = "gross_income_vnd"
        case advanceDeductionVnd = "advance_deduction_vnd"
        case systemAdvanceDeductionVnd = "system_advance_deduction_vnd"
        case otherDeductionVnd = "other_deduction_vnd"
        case netPayVnd = "net_pay_vnd"
        case paymentStatus = "payment_status"
        case publishedAt = "published_at"
        case paidAt = "paid_at"
        case confirmationState = "confirmation_state"
        case confirmedAt = "confirmed_at"
        case workerNote = "worker_note"
        case disputeRequestId = "dispute_request_id"
        case disputeRequestCode = "dispute_request_code"
        case disputeStatus = "dispute_status"
        case canConfirm = "can_confirm"
        case canDispute = "can_dispute"
    }

    init(
        payslipRowId: String,
        payslipBatchId: String = "",
        periodId: String,
        periodCode: String,
        periodLabel: String,
        projectId: String,
        projectName: String,
        entryId: String,
        employeeCode: String,
        totalWorkdays: Double? = nil,
        baseSalaryVnd: String = "0",
        overtimeSalaryVnd: String = "0",
        allowanceBonusVnd: String = "0",
        grossIncomeVnd: String = "0",
        advanceDeductionVnd: String = "0",
        systemAdvanceDeductionVnd: String = "0",
        otherDeductionVnd: String = "0",
        netPayVnd: String = "0",
        paymentStatus: String = "UNPAID",
        publishedAt: String? = nil,
        paidAt: String? = nil,
        confirmationState: String? = nil,
        confirmedAt: String? = nil,
        workerNote: String? = nil,
        disputeRequestId: String? = nil,
        disputeRequestCode: String? = nil,
        disputeStatus: String? = nil,
        canConfirm: Bool = false,
        canDispute: Bool = false
    ) {
        self.payslipRowId = payslipRowId
        self.payslipBatchId = payslipBatchId
        self.periodId = periodId
        self.periodCode = periodCode
        self.periodLabel = periodLabel
        self.projectId = projectId
        self.projectName = projectName
        self.entryId = entryId
        self.employeeCode = employeeCode
        self.totalWorkdays = totalWorkdays
        self.baseSalaryVnd = baseSalaryVnd
        self.overtimeSalaryVnd = overtimeSalaryVnd
        self.allowanceBonusVnd = allowanceBonusVnd
        self.grossIncomeVnd = grossIncomeVnd
        self.advanceDeductionVnd = advanceDeductionVnd
        self.systemAdvanceDeductionVnd = systemAdvanceDeductionVnd
        self.otherDeductionVnd = otherDeductionVnd
        self.netPayVnd = netPayVnd
        self.paymentStatus = paymentStatus
        self.publishedAt = publishedAt
        self.paidAt = paidAt
        self.confirmationState = confirmationState
        self.confirmedAt = confirmedAt
        self.workerNote = workerNote
        self.disputeRequestId = disputeRequestId
        self.disputeRequestCode = disputeRequestCode
        self.disputeStatus = disputeStatus
        self.canConfirm = canConfirm
        self.canDispute = canDispute
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        payslipRowId = (try? c.decodeIfPresent(String.self, forKey: .payslipRowId)) ?? ""
        payslipBatchId = (try? c.decodeIfPresent(String.self, forKey: .payslipBatchId)) ?? ""
        periodId = (try? c.decodeIfPresent(String.self, forKey: .periodId)) ?? ""
        periodCode = (try? c.decodeIfPresent(String.self, forKey: .periodCode)) ?? ""
        periodLabel = (try? c.decodeIfPresent(String.self, forKey: .periodLabel)) ?? periodCode
        projectId = (try? c.decodeIfPresent(String.self, forKey: .projectId)) ?? ""
        projectName = (try? c.decodeIfPresent(String.self, forKey: .projectName)) ?? ""
        entryId = (try? c.decodeIfPresent(String.self, forKey: .entryId)) ?? ""
        employeeCode = (try? c.decodeIfPresent(String.self, forKey: .employeeCode)) ?? ""
        totalWorkdays = (try? c.decodeIfPresent(FlexibleOptionalDouble.self, forKey: .totalWorkdays))?.value
        baseSalaryVnd = (try? c.decodeIfPresent(FlexibleVndAmount.self, forKey: .baseSalaryVnd))?.rawString ?? "0"
        overtimeSalaryVnd = (try? c.decodeIfPresent(FlexibleVndAmount.self, forKey: .overtimeSalaryVnd))?.rawString ?? "0"
        allowanceBonusVnd = (try? c.decodeIfPresent(FlexibleVndAmount.self, forKey: .allowanceBonusVnd))?.rawString ?? "0"
        grossIncomeVnd = (try? c.decodeIfPresent(FlexibleVndAmount.self, forKey: .grossIncomeVnd))?.rawString ?? "0"
        advanceDeductionVnd = (try? c.decodeIfPresent(FlexibleVndAmount.self, forKey: .advanceDeductionVnd))?.rawString ?? "0"
        systemAdvanceDeductionVnd = (try? c.decodeIfPresent(FlexibleVndAmount.self, forKey: .systemAdvanceDeductionVnd))?.rawString ?? "0"
        otherDeductionVnd = (try? c.decodeIfPresent(FlexibleVndAmount.self, forKey: .otherDeductionVnd))?.rawString ?? "0"
        netPayVnd = (try? c.decodeIfPresent(FlexibleVndAmount.self, forKey: .netPayVnd))?.rawString ?? "0"
        paymentStatus = ((try? c.decodeIfPresent(String.self, forKey: .paymentStatus)) ?? "UNPAID").uppercased()
        publishedAt = (try? c.decodeIfPresent(String.self, forKey: .publishedAt))?.nilIfEmpty
        paidAt = (try? c.decodeIfPresent(String.self, forKey: .paidAt))?.nilIfEmpty
        confirmationState = (try? c.decodeIfPresent(String.self, forKey: .confirmationState))?.nilIfEmpty?.uppercased()
        confirmedAt = (try? c.decodeIfPresent(String.self, forKey: .confirmedAt))?.nilIfEmpty
        workerNote = (try? c.decodeIfPresent(String.self, forKey: .workerNote))?.nilIfEmpty
        disputeRequestId = (try? c.decodeIfPresent(String.self, forKey: .disputeRequestId))?.nilIfEmpty
        disputeRequestCode = (try? c.decodeIfPresent(String.self, forKey: .disputeRequestCode))?.nilIfEmpty
        disputeStatus = (try? c.decodeIfPresent(String.self, forKey: .disputeStatus))?.nilIfEmpty
        canConfirm = (try? c.decodeIfPresent(Bool.self, forKey: .canConfirm)) ?? false
        canDispute = (try? c.decodeIfPresent(Bool.self, forKey: .canDispute)) ?? false
    }
}

struct WorkerPayslipList: Codable, Equatable {
    let ok: Bool
    let worker: WorkerPayrollWorkerSummary
    let periods: [WorkerPayrollPeriod]
    let items: [WorkerPayslipItem]

    enum CodingKeys: String, CodingKey {
        case ok, worker, periods, items
    }

    init(
        ok: Bool = true,
        worker: WorkerPayrollWorkerSummary,
        periods: [WorkerPayrollPeriod],
        items: [WorkerPayslipItem]
    ) {
        self.ok = ok
        self.worker = worker
        self.periods = periods
        self.items = items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ok = (try? c.decodeIfPresent(Bool.self, forKey: .ok)) ?? true
        worker = (try? c.decodeIfPresent(WorkerPayrollWorkerSummary.self, forKey: .worker)) ?? WorkerPayrollWorkerSummary()
        periods = (try? c.decodeIfPresent([WorkerPayrollPeriod].self, forKey: .periods)) ?? []
        items = (try? c.decodeIfPresent([WorkerPayslipItem].self, forKey: .items)) ?? []
    }
}

struct WorkerPayslipConfirmation: Codable, Equatable {
    let confirmationId: String
    let payslipRowId: String
    let periodId: String
    let projectId: String
    let confirmationState: String
    let confirmedAt: String
    let disputeRequestId: String?
    let workerNote: String?

    enum CodingKeys: String, CodingKey {
        case confirmationId = "confirmation_id"
        case payslipRowId = "payslip_row_id"
        case periodId = "period_id"
        case projectId = "project_id"
        case confirmationState = "confirmation_state"
        case confirmedAt = "confirmed_at"
        case disputeRequestId = "dispute_request_id"
        case workerNote = "worker_note"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        confirmationId = (try? c.decodeIfPresent(String.self, forKey: .confirmationId)) ?? ""
        payslipRowId = (try? c.decodeIfPresent(String.self, forKey: .payslipRowId)) ?? ""
        periodId = (try? c.decodeIfPresent(String.self, forKey: .periodId)) ?? ""
        projectId = (try? c.decodeIfPresent(String.self, forKey: .projectId)) ?? ""
        confirmationState = ((try? c.decodeIfPresent(String.self, forKey: .confirmationState)) ?? "CONFIRMED_BY_WORKER").uppercased()
        confirmedAt = (try? c.decodeIfPresent(String.self, forKey: .confirmedAt)) ?? ""
        disputeRequestId = (try? c.decodeIfPresent(String.self, forKey: .disputeRequestId))?.nilIfEmpty
        workerNote = (try? c.decodeIfPresent(String.self, forKey: .workerNote))?.nilIfEmpty
    }
}

struct WorkerPayslipDisputeSummary: Codable, Equatable {
    let requestId: String
    let requestCode: String
    let status: String
    let projectId: String
    let periodId: String
    let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case requestId = "request_id"
        case requestCode = "request_code"
        case status
        case projectId = "project_id"
        case periodId = "period_id"
        case createdAt = "created_at"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        requestId = (try? c.decodeIfPresent(String.self, forKey: .requestId)) ?? ""
        requestCode = (try? c.decodeIfPresent(String.self, forKey: .requestCode)) ?? ""
        status = (try? c.decodeIfPresent(String.self, forKey: .status)) ?? ""
        projectId = (try? c.decodeIfPresent(String.self, forKey: .projectId)) ?? ""
        periodId = (try? c.decodeIfPresent(String.self, forKey: .periodId)) ?? ""
        createdAt = (try? c.decodeIfPresent(String.self, forKey: .createdAt))?.nilIfEmpty
    }
}

struct WorkerConfirmPayslipResult: Codable, Equatable {
    let ok: Bool
    let confirmation: WorkerPayslipConfirmation
    let alreadyConfirmed: Bool
    let dispute: WorkerPayslipDisputeSummary?

    enum CodingKeys: String, CodingKey {
        case ok, confirmation
        case alreadyConfirmed = "already_confirmed"
        case dispute
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ok = (try? c.decodeIfPresent(Bool.self, forKey: .ok)) ?? true
        confirmation = try c.decode(WorkerPayslipConfirmation.self, forKey: .confirmation)
        alreadyConfirmed = (try? c.decodeIfPresent(Bool.self, forKey: .alreadyConfirmed)) ?? false
        dispute = try? c.decodeIfPresent(WorkerPayslipDisputeSummary.self, forKey: .dispute)
    }
}

// MARK: - Payroll Contract & Formatters

struct WorkerPayrollBadgeMeta: Equatable {
    enum Tone: Equatable {
        case success
        case warning
        case danger
        case info
        case neutral
    }

    let label: String
    let tone: Tone
}

struct WorkerWorkdayCountdown: Equatable {
    let expired: Bool
    let label: String
}

enum WorkerPayrollContract {
    private static let safeUuidRegex = try! NSRegularExpression(
        pattern: "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"
    )

    static func isUuid(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let range = NSRange(location: 0, length: trimmed.utf16.count)
        return safeUuidRegex.firstMatch(in: trimmed, range: range) != nil
    }

    static func buildWorkdayCheckPath(periodId: String? = nil) throws -> String {
        try buildPeriodFilteredPath(basePath: "/api/worker/workday-check", periodId: periodId)
    }

    static func buildPayslipsPath(periodId: String? = nil) throws -> String {
        try buildPeriodFilteredPath(basePath: "/api/worker/payslips", periodId: periodId)
    }

    private static func buildPeriodFilteredPath(basePath: String, periodId: String?) throws -> String {
        guard let cleanPeriod = periodId?.trimmingCharacters(in: .whitespacesAndNewlines),
              !cleanPeriod.isEmpty else {
            return basePath
        }
        guard isUuid(cleanPeriod) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "WORKER_INVALID",
                field: "period_id",
                message: "Kỳ bảng công / lương không hợp lệ."
            )
        }
        var comps = URLComponents()
        comps.path = basePath
        comps.queryItems = [URLQueryItem(name: "period_id", value: cleanPeriod)]
        return comps.string ?? "\(basePath)?period_id=\(cleanPeriod)"
    }

    static func buildConfirmWorkdayPayload(rowId: String, workerNote: String? = nil) throws -> [String: Any] {
        let cleanRowId = rowId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isUuid(cleanRowId) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "WORKER_INVALID",
                message: "Mã dòng bảng công không hợp lệ."
            )
        }
        var payload: [String: Any] = ["row_id": cleanRowId]
        if let cleanNote = workerNote?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
            payload["worker_note"] = String(cleanNote.prefix(1000))
        }
        return payload
    }

    static func buildWorkdayDisputePayload(
        entryId: String,
        periodId: String,
        reasonCode: WorkerWorkdayDisputeReasonCode,
        reasonText: String,
        expectedWorkdays: Double? = nil,
        note: String? = nil,
        idempotencyKey: String
    ) throws -> [String: Any] {
        let cleanReason = reasonText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanReason.count >= 5 else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "WORKER_INVALID",
                field: "reason_text",
                message: "Vui lòng mô tả cụ thể sai lệch ngày công (tối thiểu 5 ký tự)."
            )
        }
        var payload: [String: Any] = [
            "entry_id": entryId.trimmingCharacters(in: .whitespacesAndNewlines),
            "period_id": periodId.trimmingCharacters(in: .whitespacesAndNewlines),
            "reason_code": reasonCode.rawValue,
            "reason_text": String(cleanReason.prefix(1000)),
            "note": note?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? NSNull(),
            "idempotency_key": idempotencyKey
        ]
        if let exp = expectedWorkdays, exp.isFinite, exp >= 0 {
            payload["expected_workdays"] = exp
        } else {
            payload["expected_workdays"] = NSNull()
        }
        return payload
    }

    static func buildConfirmPayslipPayload(
        action: String,
        reasonText: String? = nil,
        workerNote: String? = nil,
        idempotencyKey: String? = nil
    ) throws -> [String: Any] {
        let normalizedAction = action.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard normalizedAction == "CONFIRM" || normalizedAction == "DISPUTE" else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "WORKER_INVALID",
                message: "Thao tác xác nhận phiếu lương không hợp lệ."
            )
        }
        var payload: [String: Any] = ["action": normalizedAction]
        if let cleanNote = workerNote?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
            payload["worker_note"] = String(cleanNote.prefix(1000))
        }
        if normalizedAction == "DISPUTE" {
            let cleanReason = reasonText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard cleanReason.count >= 5 else {
                throw PortalApiError(
                    statusCode: 400,
                    backendCode: "WORKER_INVALID",
                    field: "reason_text",
                    message: "Vui lòng mô tả cụ thể khoản lương / khấu trừ chưa đúng (tối thiểu 5 ký tự)."
                )
            }
            payload["reason_text"] = String(cleanReason.prefix(1000))
        }
        if let cleanKey = idempotencyKey?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
            payload["idempotency_key"] = cleanKey
        }
        return payload
    }

    static func decodeWorkdayCheckList(from jsonObject: [String: Any]) throws -> WorkerWorkdayCheckList {
        let data = try JSONSerialization.data(withJSONObject: jsonObject)
        return try JSONDecoder().decode(WorkerWorkdayCheckList.self, from: data)
    }

    static func decodeConfirmWorkdayResult(from jsonObject: [String: Any]) throws -> WorkerConfirmWorkdayResult {
        let data = try JSONSerialization.data(withJSONObject: jsonObject)
        return try JSONDecoder().decode(WorkerConfirmWorkdayResult.self, from: data)
    }

    static func decodePayslipList(from jsonObject: [String: Any]) throws -> WorkerPayslipList {
        let data = try JSONSerialization.data(withJSONObject: jsonObject)
        return try JSONDecoder().decode(WorkerPayslipList.self, from: data)
    }

    static func decodeConfirmPayslipResult(from jsonObject: [String: Any]) throws -> WorkerConfirmPayslipResult {
        let data = try JSONSerialization.data(withJSONObject: jsonObject)
        return try JSONDecoder().decode(WorkerConfirmPayslipResult.self, from: data)
    }

    static func parseWorkdayDisputeCreateEnvelope(_ json: [String: Any]) throws -> WorkerWorkdayDisputeCreateResult {
        let dataObj = json["data"] as? [String: Any]
        let disputeObj = (dataObj?["dispute"] as? [String: Any]) ?? (json["dispute"] as? [String: Any])
        let requestId = (disputeObj?["request_id"] as? String)?.nilIfEmpty ?? ""
        let requestCode = (disputeObj?["request_code"] as? String)?.nilIfEmpty ?? ""
        let status = (disputeObj?["status"] as? String)?.nilIfEmpty ?? "IN_PROGRESS"
        return WorkerWorkdayDisputeCreateResult(
            requestId: requestId,
            requestCode: requestCode,
            status: status
        )
    }

    static func formatWorkdayNumber(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        if value.rounded() == value {
            return String(Int(value))
        }
        var formatted = String(format: "%.2f", value)
        while formatted.hasSuffix("0") {
            formatted.removeLast()
        }
        if formatted.hasSuffix(".") {
            formatted.removeLast()
        }
        return formatted
    }

    static func formatVnd(_ raw: String?) -> String {
        let normalized = WorkerSalaryAdvanceContract.normalizeVndAmountString(raw)
        return PartnerFinanceFormatters.formatVndMinor(normalized)
    }

    static func formatCountdown(deadlineIso: String?, now: Date = Date()) -> WorkerWorkdayCountdown {
        guard let deadlineIso = deadlineIso?.nilIfEmpty else {
            return WorkerWorkdayCountdown(expired: false, label: "Chưa có hạn check công")
        }
        guard let deadlineDate = AttendanceDateUtils.parseUtcTimestamp(deadlineIso) else {
            return WorkerWorkdayCountdown(expired: false, label: "—")
        }
        let diffSeconds = deadlineDate.timeIntervalSince(now)
        if diffSeconds <= 0 {
            return WorkerWorkdayCountdown(expired: true, label: "Đã hết thời gian check công")
        }
        let totalMinutes = Int(floor(diffSeconds / 60.0))
        let days = totalMinutes / (60 * 24)
        let hours = (totalMinutes % (60 * 24)) / 60
        let minutes = totalMinutes % 60
        if days >= 1 {
            return WorkerWorkdayCountdown(expired: false, label: "Còn \(days) ngày \(hours) giờ")
        }
        if hours >= 1 {
            return WorkerWorkdayCountdown(expired: false, label: "Còn \(hours) giờ \(minutes) phút")
        }
        return WorkerWorkdayCountdown(expired: false, label: "Còn \(max(1, minutes)) phút")
    }

    static func workdayWindowBadgeMeta(_ status: String) -> WorkerPayrollBadgeMeta {
        switch status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "OPEN":
            return WorkerPayrollBadgeMeta(label: "Đang mở check công", tone: .warning)
        case "FINALIZED":
            return WorkerPayrollBadgeMeta(label: "Đã chốt công", tone: .success)
        default:
            return WorkerPayrollBadgeMeta(label: "Hết hạn check công", tone: .neutral)
        }
    }

    static func workdayConfirmationBadgeMeta(_ state: String?) -> WorkerPayrollBadgeMeta {
        switch state?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "CONFIRMED_BY_WORKER":
            return WorkerPayrollBadgeMeta(label: "Đã xác nhận công đúng", tone: .success)
        case "AUTO_CONFIRMED":
            return WorkerPayrollBadgeMeta(label: "Tự động xác nhận", tone: .info)
        case "DISPUTED":
            return WorkerPayrollBadgeMeta(label: "Đang khiếu nại công", tone: .danger)
        default:
            return WorkerPayrollBadgeMeta(label: "Chờ bạn xác nhận", tone: .warning)
        }
    }

    static func payslipPaymentBadgeMeta(_ status: String) -> WorkerPayrollBadgeMeta {
        if status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "PAID" {
            return WorkerPayrollBadgeMeta(label: "Đã thanh toán", tone: .success)
        }
        return WorkerPayrollBadgeMeta(label: "Chờ thanh toán", tone: .warning)
    }

    static func payslipConfirmationBadgeMeta(_ state: String?) -> WorkerPayrollBadgeMeta {
        switch state?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "CONFIRMED_BY_WORKER":
            return WorkerPayrollBadgeMeta(label: "Đã xác nhận phiếu lương", tone: .success)
        case "DISPUTED":
            return WorkerPayrollBadgeMeta(label: "Đang báo sai lương", tone: .danger)
        default:
            return WorkerPayrollBadgeMeta(label: "Chờ bạn kiểm tra", tone: .info)
        }
    }

    static func validAdvanceMonth(fromPeriodCode periodCode: String?) -> String? {
        guard let trimmed = periodCode?.trimmingCharacters(in: .whitespacesAndNewlines),
              WorkerSalaryAdvanceContract.isValidMonth(trimmed) else {
            return nil
        }
        return trimmed
    }
}
