import Foundation

struct PartnerProfile: Equatable {
    let displayName: String
    let address: String
    let phone: String
    let partnerCode: String
    let partnerKind: String
    let version: Int
}

struct PartnerAvailableProject: Equatable, Identifiable {
    let projectId: String
    let projectName: String
    let workerCount: Int
    let active: Bool
    var id: String { projectId }
}

struct PartnerRecruitmentProjectRow: Equatable, Identifiable {
    let projectId: String
    let projectName: String
    let totalWorkers: Int
    let onCount: Int
    let offCount: Int
    let unconfirmedCount: Int
    var id: String { projectId }
}

struct PartnerRecruitmentPeriodRow: Equatable, Identifiable {
    let periodKey: String
    let totalWorkers: Int
    let onCount: Int
    let offCount: Int
    let unconfirmedCount: Int
    var id: String { periodKey }
}

struct PartnerRecruitmentSummary: Equatable {
    let vendorId: String
    let vendorName: String
    let dateFrom: String
    let dateTo: String
    let projectId: String?
    let groupBy: String
    let totalWorkers: Int
    let onCount: Int
    let offCount: Int
    let unconfirmedCount: Int
    let byProject: [PartnerRecruitmentProjectRow]
    let byPeriod: [PartnerRecruitmentPeriodRow]
    let availableProjects: [PartnerAvailableProject]
}

struct PartnerWorkerItem: Equatable, Identifiable {
    let entryId: String
    let fullName: String?
    let employeeCode: String
    let projectId: String
    let projectName: String
    let firstWorkDate: String
    let employmentStatus: String
    var id: String { entryId }
}

struct PartnerWorkersPage: Equatable {
    let items: [PartnerWorkerItem]
    let total: Int
    let page: Int
    let pageSize: Int
    let availableProjects: [PartnerAvailableProject]
}

struct PartnerFinancePartnerSummary: Equatable {
    let partnerKind: String
    let partnerId: String
    let displayName: String
    let taxType: String?
}

struct PartnerFinancePeriod: Equatable, Identifiable {
    let periodId: String
    let periodCode: String
    let label: String
    let startDate: String
    let endDate: String
    let status: String
    var id: String { periodId }
}

struct PartnerFinanceResolvedPeriod: Equatable {
    let periodId: String?
    let periodCode: String?
    let label: String?
    let startDate: String
    let endDate: String
    let status: String?
    let month: String?
}

struct PartnerFinanceSummary: Equatable {
    let payableMinor: String
    let subLedgerAdvanceMinor: String
    let sharedAdvanceBalanceMinor: String
    let sharedAdvanceMovementCount: Int
    let overduePayableMinor: String?
    let overdueEntryCount: Int?
    let subLedgerCount: Int
    let hasAnyLedger: Bool

    init(
        payableMinor: String,
        subLedgerAdvanceMinor: String,
        sharedAdvanceBalanceMinor: String,
        sharedAdvanceMovementCount: Int,
        overduePayableMinor: String? = nil,
        overdueEntryCount: Int? = nil,
        subLedgerCount: Int,
        hasAnyLedger: Bool
    ) {
        self.payableMinor = payableMinor
        self.subLedgerAdvanceMinor = subLedgerAdvanceMinor
        self.sharedAdvanceBalanceMinor = sharedAdvanceBalanceMinor
        self.sharedAdvanceMovementCount = sharedAdvanceMovementCount
        self.overduePayableMinor = overduePayableMinor
        self.overdueEntryCount = overdueEntryCount
        self.subLedgerCount = subLedgerCount
        self.hasAnyLedger = hasAnyLedger
    }
}

struct PartnerFinanceSubLedger: Equatable, Identifiable {
    let bookKey: String
    let ledgerScope: String
    let projectId: String?
    let projectDisplayName: String?
    let contractType: String
    let currentBalanceMinor: String
    let balanceDirection: String
    let payableMinor: String
    let advanceMinor: String
    let overduePayableMinor: String?
    let overdueEntryCount: Int?
    let entryCount: Int
    let latestEffectiveDate: String?
    var id: String { bookKey }

    init(
        bookKey: String,
        ledgerScope: String,
        projectId: String?,
        projectDisplayName: String?,
        contractType: String,
        currentBalanceMinor: String,
        balanceDirection: String,
        payableMinor: String,
        advanceMinor: String,
        overduePayableMinor: String? = nil,
        overdueEntryCount: Int? = nil,
        entryCount: Int,
        latestEffectiveDate: String?
    ) {
        self.bookKey = bookKey
        self.ledgerScope = ledgerScope
        self.projectId = projectId
        self.projectDisplayName = projectDisplayName
        self.contractType = contractType
        self.currentBalanceMinor = currentBalanceMinor
        self.balanceDirection = balanceDirection
        self.payableMinor = payableMinor
        self.advanceMinor = advanceMinor
        self.overduePayableMinor = overduePayableMinor
        self.overdueEntryCount = overdueEntryCount
        self.entryCount = entryCount
        self.latestEffectiveDate = latestEffectiveDate
    }
}

struct PartnerFinanceOverview: Equatable {
    let vendorDisplayName: String
    let partner: PartnerFinancePartnerSummary?
    let summary: PartnerFinanceSummary
    let subLedgers: [PartnerFinanceSubLedger]
    let availableProjects: [PartnerAvailableProject]
    let periods: [PartnerFinancePeriod]

    var partnerDisplayName: String {
        partner?.displayName.nilIfEmpty ?? vendorDisplayName
    }

    init(
        vendorDisplayName: String,
        partner: PartnerFinancePartnerSummary? = nil,
        summary: PartnerFinanceSummary,
        subLedgers: [PartnerFinanceSubLedger],
        availableProjects: [PartnerAvailableProject],
        periods: [PartnerFinancePeriod] = []
    ) {
        self.vendorDisplayName = vendorDisplayName
        self.partner = partner
        self.summary = summary
        self.subLedgers = subLedgers
        self.availableProjects = availableProjects
        self.periods = periods
    }
}

struct PartnerFinanceTransactionItem: Equatable, Identifiable {
    let transactionId: String
    let sourceKind: String
    let ledgerScope: String
    let effectiveDate: String
    let dueDate: String?
    let referenceDocumentNo: String?
    let taxType: String?
    let remainingPayableMinor: String?
    let dueStatus: String?
    let overdueDays: Int?
    let documentNo: String
    let projectDisplayName: String?
    let contractType: String?
    let transactionType: String
    let transactionCategory: String
    let amountMinor: String
    let balanceDeltaMinor: String
    let balanceAfterMinor: String
    let isReversed: Bool
    let reversedDocumentNo: String?
    var id: String { transactionId }

    init(
        transactionId: String,
        sourceKind: String,
        ledgerScope: String,
        effectiveDate: String,
        dueDate: String? = nil,
        referenceDocumentNo: String? = nil,
        taxType: String? = nil,
        remainingPayableMinor: String? = nil,
        dueStatus: String? = nil,
        overdueDays: Int? = nil,
        documentNo: String,
        projectDisplayName: String?,
        contractType: String?,
        transactionType: String,
        transactionCategory: String,
        amountMinor: String,
        balanceDeltaMinor: String,
        balanceAfterMinor: String,
        isReversed: Bool,
        reversedDocumentNo: String? = nil
    ) {
        self.transactionId = transactionId
        self.sourceKind = sourceKind
        self.ledgerScope = ledgerScope
        self.effectiveDate = effectiveDate
        self.dueDate = dueDate
        self.referenceDocumentNo = referenceDocumentNo
        self.taxType = taxType
        self.remainingPayableMinor = remainingPayableMinor
        self.dueStatus = dueStatus
        self.overdueDays = overdueDays
        self.documentNo = documentNo
        self.projectDisplayName = projectDisplayName
        self.contractType = contractType
        self.transactionType = transactionType
        self.transactionCategory = transactionCategory
        self.amountMinor = amountMinor
        self.balanceDeltaMinor = balanceDeltaMinor
        self.balanceAfterMinor = balanceAfterMinor
        self.isReversed = isReversed
        self.reversedDocumentNo = reversedDocumentNo
    }
}

struct PartnerFinanceTransactionsPage: Equatable {
    let filterMonth: String?
    let filterPeriodId: String?
    let filterDueStatus: String?
    let page: Int
    let pageSize: Int
    let totalCount: Int
    let totalPages: Int
    let items: [PartnerFinanceTransactionItem]

    init(
        filterMonth: String? = nil,
        filterPeriodId: String? = nil,
        filterDueStatus: String? = nil,
        page: Int,
        pageSize: Int,
        totalCount: Int,
        totalPages: Int,
        items: [PartnerFinanceTransactionItem]
    ) {
        self.filterMonth = filterMonth
        self.filterPeriodId = filterPeriodId
        self.filterDueStatus = filterDueStatus
        self.page = page
        self.pageSize = pageSize
        self.totalCount = totalCount
        self.totalPages = totalPages
        self.items = items
    }
}

struct PartnerFinanceMonthlyTotals: Equatable {
    let subLedgerCount: Int
    let obligationsInMonthMinor: String
    let paidInMonthMinor: String
    let advancedInMonthMinor: String
    let closingPayableMinor: String
    let closingAdvanceMinor: String
    let overduePayableMinor: String?
    let overdueEntryCount: Int?

    init(
        subLedgerCount: Int,
        obligationsInMonthMinor: String,
        paidInMonthMinor: String,
        advancedInMonthMinor: String,
        closingPayableMinor: String,
        closingAdvanceMinor: String,
        overduePayableMinor: String? = nil,
        overdueEntryCount: Int? = nil
    ) {
        self.subLedgerCount = subLedgerCount
        self.obligationsInMonthMinor = obligationsInMonthMinor
        self.paidInMonthMinor = paidInMonthMinor
        self.advancedInMonthMinor = advancedInMonthMinor
        self.closingPayableMinor = closingPayableMinor
        self.closingAdvanceMinor = closingAdvanceMinor
        self.overduePayableMinor = overduePayableMinor
        self.overdueEntryCount = overdueEntryCount
    }
}

struct PartnerFinanceMonthlyRow: Equatable, Identifiable {
    let bookKey: String
    let projectId: String
    let projectDisplayName: String
    let contractType: String
    let balanceBeforeMonthMinor: String
    let obligationsInMonthMinor: String
    let paidAndAdvancedInMonthMinor: String
    let closingBalanceMinor: String
    let closingDirection: String
    let overduePayableMinor: String?
    let overdueEntryCount: Int?
    let inMonthEntryCount: Int
    var id: String { bookKey }

    init(
        bookKey: String,
        projectId: String,
        projectDisplayName: String,
        contractType: String,
        balanceBeforeMonthMinor: String,
        obligationsInMonthMinor: String,
        paidAndAdvancedInMonthMinor: String,
        closingBalanceMinor: String,
        closingDirection: String,
        overduePayableMinor: String? = nil,
        overdueEntryCount: Int? = nil,
        inMonthEntryCount: Int
    ) {
        self.bookKey = bookKey
        self.projectId = projectId
        self.projectDisplayName = projectDisplayName
        self.contractType = contractType
        self.balanceBeforeMonthMinor = balanceBeforeMonthMinor
        self.obligationsInMonthMinor = obligationsInMonthMinor
        self.paidAndAdvancedInMonthMinor = paidAndAdvancedInMonthMinor
        self.closingBalanceMinor = closingBalanceMinor
        self.closingDirection = closingDirection
        self.overduePayableMinor = overduePayableMinor
        self.overdueEntryCount = overdueEntryCount
        self.inMonthEntryCount = inMonthEntryCount
    }
}

struct PartnerFinanceMonthlyLegacyRow: Equatable, Identifiable {
    let id: String
    let balanceBeforeMonthMinor: String
    let obligationsInMonthMinor: String
    let paidAndAdvancedInMonthMinor: String
    let closingBalanceMinor: String
    let closingDirection: String
    let overduePayableMinor: String?
    let overdueEntryCount: Int?
    let inMonthEntryCount: Int

    init(
        id: String,
        balanceBeforeMonthMinor: String,
        obligationsInMonthMinor: String,
        paidAndAdvancedInMonthMinor: String,
        closingBalanceMinor: String,
        closingDirection: String,
        overduePayableMinor: String? = nil,
        overdueEntryCount: Int? = nil,
        inMonthEntryCount: Int
    ) {
        self.id = id
        self.balanceBeforeMonthMinor = balanceBeforeMonthMinor
        self.obligationsInMonthMinor = obligationsInMonthMinor
        self.paidAndAdvancedInMonthMinor = paidAndAdvancedInMonthMinor
        self.closingBalanceMinor = closingBalanceMinor
        self.closingDirection = closingDirection
        self.overduePayableMinor = overduePayableMinor
        self.overdueEntryCount = overdueEntryCount
        self.inMonthEntryCount = inMonthEntryCount
    }
}

struct PartnerFinanceMonthlyReport: Equatable {
    let month: String?
    let partner: PartnerFinancePartnerSummary?
    let period: PartnerFinanceResolvedPeriod?
    let totals: PartnerFinanceMonthlyTotals
    let rows: [PartnerFinanceMonthlyRow]
    let legacyRows: [PartnerFinanceMonthlyLegacyRow]

    init(
        month: String?,
        partner: PartnerFinancePartnerSummary? = nil,
        period: PartnerFinanceResolvedPeriod? = nil,
        totals: PartnerFinanceMonthlyTotals,
        rows: [PartnerFinanceMonthlyRow],
        legacyRows: [PartnerFinanceMonthlyLegacyRow] = []
    ) {
        self.month = month
        self.partner = partner
        self.period = period
        self.totals = totals
        self.rows = rows
        self.legacyRows = legacyRows
    }
}

enum PartnerFinanceFormatters {
    private static let yearMonthRegex = try! NSRegularExpression(pattern: "^([0-9]{4})-(0[1-9]|1[0-2])$")
    static let dueStatusFilterOptions: [(value: String, label: String)] = [
        ("all", "Tất cả"),
        ("OVERDUE", "Quá hạn"),
        ("DUE_TODAY", "Đến hạn hôm nay"),
        ("UPCOMING", "Sắp đến hạn"),
        ("PAID", "Đã thanh toán"),
        ("NO_DUE_DATE", "Không có hạn")
    ]

    static func formatVndMinor(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "0 ₫" }
        let negative = trimmed.hasPrefix("-")
        var unsigned = trimmed
        if unsigned.hasPrefix("-") || unsigned.hasPrefix("+") {
            unsigned.removeFirst()
        }
        guard !unsigned.isEmpty, unsigned.allSatisfy({ $0 >= "0" && $0 <= "9" }) else {
            return "0 ₫"
        }
        let stripped = String(unsigned.drop(while: { $0 == "0" }))
        let normalized = stripped.isEmpty ? "0" : stripped
        if normalized == "0" { return "0 ₫" }

        var grouped = ""
        for (idx, ch) in normalized.reversed().enumerated() {
            if idx > 0 && idx % 3 == 0 {
                grouped.append(".")
            }
            grouped.append(ch)
        }
        let formatted = String(grouped.reversed())
        return negative ? "-\(formatted) ₫" : "\(formatted) ₫"
    }

    static func currentYearMonthVn(now: Date = Date()) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = AttendanceDateUtils.vnTimeZone
        let comps = cal.dateComponents([.year, .month], from: now)
        return String(format: "%04d-%02d", comps.year ?? 2026, comps.month ?? 1)
    }

    static func shiftYearMonth(_ yearMonth: String, delta: Int) -> String {
        let trimmed = yearMonth.trimmingCharacters(in: .whitespacesAndNewlines)
        let nsRange = NSRange(location: 0, length: trimmed.utf16.count)
        let baseYear: Int
        let baseMonth: Int
        if let m = yearMonthRegex.firstMatch(in: trimmed, range: nsRange),
           let yRange = Range(m.range(at: 1), in: trimmed),
           let mRange = Range(m.range(at: 2), in: trimmed),
           let y = Int(trimmed[yRange]),
           let mo = Int(trimmed[mRange]) {
            baseYear = y
            baseMonth = mo
        } else {
            baseYear = 2026
            baseMonth = 1
        }
        let rawTotal = baseYear * 12 + (baseMonth - 1) + delta
        let clamped = min(max(rawTotal, 1970 * 12), 2999 * 12 + 11)
        return String(format: "%04d-%02d", clamped / 12, (clamped % 12) + 1)
    }

    static func directionLabel(_ direction: String) -> String {
        switch direction.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "PAYABLE": return "HRP còn phải trả"
        case "ADVANCE": return "Đối tác đang dư ứng"
        default: return "Cân bằng"
        }
    }

    static func taxTypeLabel(_ raw: String?) -> String {
        switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "VAT": return "Thuế GTGT (VAT)"
        case "TNCN": return "Thuế TNCN"
        default: return "Chưa phân loại"
        }
    }

    static func dueStatusLabel(_ raw: String?, overdueDays: Int? = nil) -> String? {
        switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "OVERDUE":
            if let overdueDays, overdueDays > 0 {
                return "Quá hạn \(overdueDays) ngày"
            }
            return "Quá hạn"
        case "DUE_TODAY":
            return "Đến hạn hôm nay"
        case "UPCOMING":
            return "Sắp đến hạn"
        case "PAID":
            return "Đã thanh toán"
        case "NO_DUE_DATE":
            return "Không có hạn"
        default:
            return nil
        }
    }

    static func periodStatusLabel(_ raw: String?) -> String? {
        switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "OPEN": return "Đang mở"
        case "CLOSED": return "Đã khóa"
        default: return nil
        }
    }

    static func ledgerScopeLabel(_ rawScope: String) -> String {
        switch rawScope.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "PROJECT_ACCOUNTANT": return "Sổ công nợ dự án"
        case "LEGACY_UNALLOCATED": return "Sổ dư trước phân bổ"
        case "SHARED_ADVANCE": return "Quỹ ứng chung"
        default: return "Sổ công nợ"
        }
    }

    static func transactionCategoryLabel(_ rawCategory: String) -> String {
        switch rawCategory.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "OPENING": return "Số dư đầu kỳ"
        case "OBLIGATION": return "Phát sinh công nợ"
        case "PAYMENT": return "Thanh toán"
        case "ADVANCE": return "Tạm ứng"
        case "OFFSET": return "Cấn trừ"
        case "REFUND": return "Hoàn ứng"
        case "ADJUSTMENT": return "Điều chỉnh"
        case "REVERSAL": return "Phiếu đảo"
        default: return "Giao dịch công nợ"
        }
    }

    static func transactionTypeLabel(_ rawType: String, category: String = "", sourceKind: String = "") -> String {
        switch rawType.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "OPENING_PAYABLE": return "Đầu kỳ phải trả"
        case "OPENING_ADVANCE": return "Đầu kỳ dư ứng"
        case "DEBT_RECORDED": return "Ghi nhận công nợ"
        case "PAYROLL_RECORDED": return "Ghi nhận bảng lương"
        case "PAYMENT_RECORDED": return "Thanh toán"
        case "ADVANCE_RECORDED": return "Tạm ứng theo dự án"
        case "ADVANCE_OFFSET_RECORDED": return "Cấn trừ tạm ứng"
        case "ADJUSTMENT_INCREASE": return "Điều chỉnh tăng"
        case "ADJUSTMENT_DECREASE": return "Điều chỉnh giảm"
        case "ADVANCE_FUNDED": return "Cấp quỹ ứng chung"
        case "VENDOR_REFUND_RECORDED": return "Hoàn ứng"
        case "REVERSAL":
            return sourceKind.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "SHARED_ADVANCE"
                ? "Phiếu đảo (Ứng chung)"
                : "Phiếu đảo"
        default:
            return transactionCategoryLabel(category)
        }
    }

    static func hasPositiveMinorAmount(_ raw: String?) -> Bool {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return false
        }
        guard !trimmed.hasPrefix("-"), trimmed.allSatisfy({ $0 >= "0" && $0 <= "9" }) else {
            return false
        }
        return trimmed.contains { $0 != "0" }
    }

    static func formatIsoDateRangeVi(startDate: String?, endDate: String?) -> String? {
        guard let start = startDate?.nilIfEmpty, let end = endDate?.nilIfEmpty else { return nil }
        return "\(AttendanceDateUtils.formatIsoDateVi(start)) – \(AttendanceDateUtils.formatIsoDateVi(end))"
    }

    static func formatMonthlyReportHeading(_ report: PartnerFinanceMonthlyReport) -> String {
        if let m = report.month?.nilIfEmpty {
            return "Tổng hợp tháng \(m)"
        }
        if let label = report.period?.label?.nilIfEmpty {
            return "Tổng hợp \(label)"
        }
        if let range = formatIsoDateRangeVi(startDate: report.period?.startDate, endDate: report.period?.endDate) {
            return "Tổng hợp kỳ \(range)"
        }
        return "Tổng hợp công nợ theo kỳ"
    }

    static func contractTypeLabel(_ code: String?) -> String {
        switch code?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "ALL", nil, "": return "Tất cả loại HĐ"
        case "SEASONAL": return "Thời vụ"
        case "OFFICIAL": return "Chính thức"
        case "UNCLASSIFIED": return "Chưa phân loại"
        default: return code?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
    }
}
