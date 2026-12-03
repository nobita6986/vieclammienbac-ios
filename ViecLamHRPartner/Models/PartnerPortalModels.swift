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

struct PartnerFinanceSummary: Equatable {
    let payableMinor: String
    let subLedgerAdvanceMinor: String
    let sharedAdvanceBalanceMinor: String
    let sharedAdvanceMovementCount: Int
    let subLedgerCount: Int
    let hasAnyLedger: Bool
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
    let entryCount: Int
    let latestEffectiveDate: String?
    var id: String { bookKey }
}

struct PartnerFinanceOverview: Equatable {
    let vendorDisplayName: String
    let summary: PartnerFinanceSummary
    let subLedgers: [PartnerFinanceSubLedger]
    let availableProjects: [PartnerAvailableProject]
}

struct PartnerFinanceTransactionItem: Equatable, Identifiable {
    let transactionId: String
    let sourceKind: String
    let ledgerScope: String
    let effectiveDate: String
    let documentNo: String
    let projectDisplayName: String?
    let contractType: String?
    let transactionType: String
    let transactionCategory: String
    let amountMinor: String
    let balanceDeltaMinor: String
    let balanceAfterMinor: String
    let isReversed: Bool
    var id: String { transactionId }
}

struct PartnerFinanceTransactionsPage: Equatable {
    let page: Int
    let pageSize: Int
    let totalCount: Int
    let totalPages: Int
    let items: [PartnerFinanceTransactionItem]
}

struct PartnerFinanceMonthlyTotals: Equatable {
    let subLedgerCount: Int
    let obligationsInMonthMinor: String
    let paidInMonthMinor: String
    let advancedInMonthMinor: String
    let closingPayableMinor: String
    let closingAdvanceMinor: String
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
    let inMonthEntryCount: Int
    var id: String { bookKey }
}

struct PartnerFinanceMonthlyReport: Equatable {
    let month: String
    let totals: PartnerFinanceMonthlyTotals
    let rows: [PartnerFinanceMonthlyRow]
}

enum PartnerFinanceFormatters {
    private static let yearMonthRegex = try! NSRegularExpression(pattern: "^([0-9]{4})-(0[1-9]|1[0-2])$")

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
        case "ADVANCE": return "Vendor đang dư ứng"
        default: return "Cân bằng"
        }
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
