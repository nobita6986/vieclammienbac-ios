import Foundation

final class PartnerPortalService {
    private let httpClient: PortalHttpClient

    init(httpClient: PortalHttpClient) {
        self.httpClient = httpClient
    }

    func fetchProfile() async throws -> PartnerProfile {
        let json = try await httpClient.getJson("/api/partner/profile", step: "partner_profile")
        guard let p = json["profile"] as? [String: Any] else {
            throw PortalApiError(statusCode: 200, backendCode: "CONTRACT_INVALID", message: "Thiếu thông tin hồ sơ đối tác.")
        }
        return Self.parseProfile(p)
    }

    func updateProfile(
        displayName: String,
        address: String,
        phone: String,
        expectedVersion: Int,
        idempotencyKey: String
    ) async throws -> PartnerProfile {
        let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else {
            throw PortalApiError(statusCode: 400, backendCode: "PARTNER_INVALID", message: "Tên hiển thị không được để trống.")
        }
        let payload: [String: Any] = [
            "display_name": cleanName,
            "address": address.trimmingCharacters(in: .whitespacesAndNewlines),
            "phone": phone.trimmingCharacters(in: .whitespacesAndNewlines),
            "expected_version": expectedVersion,
            "idempotency_key": idempotencyKey
        ]
        let json = try await httpClient.patchJson(
            "/api/partner/profile",
            bodyJson: payload,
            extraHeaders: ["Idempotency-Key": idempotencyKey],
            step: "partner_profile_update"
        )
        guard let p = json["profile"] as? [String: Any] else {
            throw PortalApiError(statusCode: 200, backendCode: "CONTRACT_INVALID", message: "Thiếu dữ liệu hồ sơ sau cập nhật.")
        }
        return Self.parseProfile(p, fallbackVersion: expectedVersion)
    }

    func fetchRecruitmentSummary(
        fromDate: String? = nil,
        toDate: String? = nil,
        projectId: String? = nil,
        groupBy: String = "month"
    ) async throws -> PartnerRecruitmentSummary {
        var comps = URLComponents()
        comps.path = "/api/partner/recruitment/summary"
        var qItems = [URLQueryItem(name: "group_by", value: groupBy.nilIfEmpty ?? "month")]
        if let f = fromDate?.nilIfEmpty { qItems.append(URLQueryItem(name: "from_date", value: f)) }
        if let t = toDate?.nilIfEmpty { qItems.append(URLQueryItem(name: "to_date", value: t)) }
        if let p = projectId?.nilIfEmpty { qItems.append(URLQueryItem(name: "project_id", value: p)) }
        comps.queryItems = qItems

        let json = try await httpClient.getJson(comps.string ?? "/api/partner/recruitment/summary", step: "partner_recruitment")
        guard let s = json["summary"] as? [String: Any] else {
            throw PortalApiError(statusCode: 200, backendCode: "CONTRACT_INVALID", message: "Thiếu dữ liệu tuyển dụng Vendor.")
        }
        let byProject = ((s["by_project"] as? [[String: Any]]) ?? []).map { o in
            PartnerRecruitmentProjectRow(
                projectId: (o["project_id"] as? String) ?? "",
                projectName: (o["project_name"] as? String) ?? "",
                totalWorkers: (o["total_workers"] as? Int) ?? 0,
                onCount: (o["on_count"] as? Int) ?? 0,
                offCount: (o["off_count"] as? Int) ?? 0,
                unconfirmedCount: (o["unconfirmed_count"] as? Int) ?? 0
            )
        }
        let byPeriod = ((s["by_period"] as? [[String: Any]]) ?? []).map { o in
            PartnerRecruitmentPeriodRow(
                periodKey: (o["period_key"] as? String) ?? "",
                totalWorkers: (o["total_workers"] as? Int) ?? 0,
                onCount: (o["on_count"] as? Int) ?? 0,
                offCount: (o["off_count"] as? Int) ?? 0,
                unconfirmedCount: (o["unconfirmed_count"] as? Int) ?? 0
            )
        }
        return PartnerRecruitmentSummary(
            vendorId: (s["vendor_id"] as? String) ?? "",
            vendorName: (s["vendor_name"] as? String) ?? "",
            dateFrom: (s["date_from"] as? String) ?? "",
            dateTo: (s["date_to"] as? String) ?? "",
            projectId: (s["project_id"] as? String)?.nilIfEmpty,
            groupBy: (s["group_by"] as? String) ?? "month",
            totalWorkers: (s["total_workers"] as? Int) ?? 0,
            onCount: (s["on_count"] as? Int) ?? 0,
            offCount: (s["off_count"] as? Int) ?? 0,
            unconfirmedCount: (s["unconfirmed_count"] as? Int) ?? 0,
            byProject: byProject,
            byPeriod: byPeriod,
            availableProjects: Self.parseAvailableProjects(s["available_projects"] as? [[String: Any]])
        )
    }

    func fetchWorkers(
        page: Int = 1,
        pageSize: Int = 20,
        search: String? = nil,
        projectId: String? = nil
    ) async throws -> PartnerWorkersPage {
        var comps = URLComponents()
        comps.path = "/api/partner/workers"
        var qItems = [
            URLQueryItem(name: "page", value: "\(max(1, page))"),
            URLQueryItem(name: "page_size", value: "\(min(max(1, pageSize), 100))")
        ]
        if let s = search?.nilIfEmpty { qItems.append(URLQueryItem(name: "search", value: s)) }
        if let p = projectId?.nilIfEmpty { qItems.append(URLQueryItem(name: "project_id", value: p)) }
        comps.queryItems = qItems

        let json = try await httpClient.getJson(comps.string ?? "/api/partner/workers", step: "partner_workers")
        guard let w = json["workers"] as? [String: Any] else {
            throw PortalApiError(statusCode: 200, backendCode: "CONTRACT_INVALID", message: "Thiếu danh sách NLĐ của Vendor.")
        }
        let items = ((w["items"] as? [[String: Any]]) ?? []).map { obj in
            PartnerWorkerItem(
                entryId: (obj["entry_id"] as? String) ?? "",
                fullName: (obj["full_name"] as? String)?.nilIfEmpty,
                employeeCode: (obj["employee_code"] as? String) ?? "",
                projectId: (obj["project_id"] as? String) ?? "",
                projectName: (obj["project_name"] as? String) ?? "",
                firstWorkDate: (obj["first_work_date"] as? String) ?? "",
                employmentStatus: (obj["employment_status"] as? String) ?? "UNCONFIRMED"
            )
        }
        return PartnerWorkersPage(
            items: items,
            total: (w["total"] as? Int) ?? items.count,
            page: max(1, (w["page"] as? Int) ?? page),
            pageSize: max(1, (w["page_size"] as? Int) ?? pageSize),
            availableProjects: Self.parseAvailableProjects(w["available_projects"] as? [[String: Any]])
        )
    }

    func fetchFinanceOverview(
        projectId: String? = nil,
        contractType: String = "all",
        periodMode: String? = nil,
        periodId: String? = nil,
        month: String? = nil,
        fromDate: String? = nil,
        toDate: String? = nil
    ) async throws -> PartnerFinanceOverview {
        var comps = URLComponents()
        comps.path = "/api/partner/finance"
        var qItems = [URLQueryItem(name: "contract_type", value: contractType)]
        if let p = projectId?.nilIfEmpty { qItems.append(URLQueryItem(name: "project_id", value: p)) }
        if let pid = Self.optionalCleanString(periodId) {
            qItems.append(URLQueryItem(name: "period_id", value: pid))
        } else if let pm = Self.optionalCleanString(periodMode)?.lowercased() {
            qItems.append(URLQueryItem(name: "period_mode", value: pm))
        } else if let m = Self.optionalCleanString(month) {
            qItems.append(URLQueryItem(name: "month", value: m))
        } else {
            if let fd = Self.optionalCleanString(fromDate) {
                qItems.append(URLQueryItem(name: "from_date", value: fd))
            }
            if let td = Self.optionalCleanString(toDate) {
                qItems.append(URLQueryItem(name: "to_date", value: td))
            }
        }
        comps.queryItems = qItems

        let json = try await httpClient.getJson(comps.string ?? "/api/partner/finance", step: "partner_finance_overview")
        guard let ov = json["overview"] as? [String: Any] else {
            throw PortalApiError(statusCode: 200, backendCode: "CONTRACT_INVALID", message: "Thiếu tổng quan Sổ công nợ.")
        }
        let sum = (ov["summary"] as? [String: Any]) ?? [:]
        let partner = Self.parseFinancePartnerSummary(ov["partner"])
        // Prefer overview.period_window per envelope convention; fall back to root if absent or null.
        let periodWindow = Self.parseFinancePeriodWindow(ov["period_window"])
            ?? Self.parseFinancePeriodWindow(json["period_window"])
        let vendorName = Self.optionalCleanString((ov["vendor"] as? [String: Any])?["display_name"]) ?? ""
        let ledgers = ((ov["sub_ledgers"] as? [[String: Any]]) ?? []).map { o in
            PartnerFinanceSubLedger(
                bookKey: (o["book_key"] as? String) ?? "",
                ledgerScope: (o["ledger_scope"] as? String) ?? "",
                projectId: Self.optionalCleanString(o["project_id"]),
                projectDisplayName: Self.optionalCleanString(o["project_display_name"]),
                contractType: (o["contract_type"] as? String) ?? "",
                currentBalanceMinor: Self.minorString(o["current_balance_minor"]),
                balanceDirection: (o["balance_direction"] as? String) ?? "BALANCED",
                payableMinor: Self.minorString(o["payable_minor"]),
                advanceMinor: Self.minorString(o["advance_minor"]),
                overduePayableMinor: Self.optionalMinorString(o["overdue_payable_minor"]),
                overdueEntryCount: Self.optionalInt(o["overdue_entry_count"]),
                entryCount: (o["entry_count"] as? Int) ?? 0,
                latestEffectiveDate: Self.optionalCleanString(o["latest_effective_date"]),
                openingBalanceMinor: Self.optionalMinorString(o["opening_balance_minor"]),
                periodPayableMinor: Self.optionalMinorString(o["period_payable_minor"]),
                periodPaidMinor: Self.optionalMinorString(o["period_paid_minor"]),
                periodPaymentMinor: Self.optionalMinorString(o["period_payment_minor"]),
                periodAdvanceOffsetMinor: Self.optionalMinorString(o["period_advance_offset_minor"]),
                periodEntryCount: Self.optionalInt(o["period_entry_count"])
            )
        }
        let projects = ((ov["available_projects"] as? [[String: Any]]) ?? []).map { p in
            PartnerAvailableProject(
                projectId: (p["project_id"] as? String) ?? "",
                projectName: (p["display_name"] as? String) ?? "",
                workerCount: (p["worker_count"] as? Int) ?? 0,
                active: (p["active"] as? Bool) ?? true
            )
        }
        let periods = ((ov["periods"] as? [[String: Any]]) ?? []).compactMap { pr -> PartnerFinancePeriod? in
            guard let pid = Self.optionalCleanString(pr["period_id"]) else { return nil }
            return PartnerFinancePeriod(
                periodId: pid,
                periodCode: Self.optionalCleanString(pr["period_code"]) ?? "",
                label: Self.optionalCleanString(pr["label"]) ?? Self.optionalCleanString(pr["period_code"]) ?? "",
                startDate: Self.optionalCleanString(pr["start_date"]) ?? "",
                endDate: Self.optionalCleanString(pr["end_date"]) ?? "",
                status: (Self.optionalCleanString(pr["status"]) ?? "OPEN").uppercased()
            )
        }
        return PartnerFinanceOverview(
            vendorDisplayName: partner?.displayName.nilIfEmpty ?? vendorName,
            partner: partner,
            periodWindow: periodWindow,
            summary: PartnerFinanceSummary(
                payableMinor: Self.minorString(sum["payable_minor"]),
                subLedgerAdvanceMinor: Self.minorString(sum["sub_ledger_advance_minor"]),
                sharedAdvanceBalanceMinor: Self.minorString(sum["shared_advance_balance_minor"]),
                sharedAdvanceMovementCount: (sum["shared_advance_movement_count"] as? Int) ?? 0,
                overduePayableMinor: Self.optionalMinorString(sum["overdue_payable_minor"]),
                overdueEntryCount: Self.optionalInt(sum["overdue_entry_count"]),
                subLedgerCount: (sum["sub_ledger_count"] as? Int) ?? ledgers.count,
                hasAnyLedger: (sum["has_any_ledger"] as? Bool) ?? false,
                totalOpeningBalanceMinor: Self.optionalMinorString(sum["total_opening_balance_minor"]),
                totalPeriodPayableMinor: Self.optionalMinorString(sum["total_period_payable_minor"]),
                totalPeriodPaidMinor: Self.optionalMinorString(sum["total_period_paid_minor"])
            ),
            subLedgers: ledgers,
            availableProjects: projects,
            periods: periods
        )
    }

    func fetchFinanceTransactions(
        projectId: String? = nil,
        contractType: String = "all",
        periodId: String? = nil,
        month: String? = nil,
        category: String = "all",
        dueStatus: String? = nil,
        page: Int = 1,
        pageSize: Int = 25
    ) async throws -> PartnerFinanceTransactionsPage {
        var comps = URLComponents()
        comps.path = "/api/partner/finance/transactions"
        var qItems = [
            URLQueryItem(name: "contract_type", value: contractType),
            URLQueryItem(name: "category", value: category),
            URLQueryItem(name: "page", value: "\(max(1, page))"),
            URLQueryItem(name: "page_size", value: "\(min(max(1, pageSize), 100))")
        ]
        if let p = projectId?.nilIfEmpty { qItems.append(URLQueryItem(name: "project_id", value: p)) }
        if let pid = Self.optionalCleanString(periodId) {
            // Backend #74 forbids sending both period_id and month simultaneously
            qItems.append(URLQueryItem(name: "period_id", value: pid))
        } else if let m = Self.optionalCleanString(month) {
            qItems.append(URLQueryItem(name: "month", value: m))
        }
        if let ds = Self.optionalCleanString(dueStatus), ds.lowercased() != "all" {
            qItems.append(URLQueryItem(name: "due_status", value: ds.uppercased()))
        }
        comps.queryItems = qItems

        let json = try await httpClient.getJson(comps.string ?? "/api/partner/finance/transactions", step: "partner_finance_tx")
        guard let tx = json["transactions"] as? [String: Any] else {
            throw PortalApiError(statusCode: 200, backendCode: "CONTRACT_INVALID", message: "Thiếu danh sách giao dịch công nợ.")
        }
        let filters = tx["filters"] as? [String: Any]
        let pg = (tx["pagination"] as? [String: Any]) ?? [:]
        let items = ((tx["items"] as? [[String: Any]]) ?? []).map { o in
            PartnerFinanceTransactionItem(
                transactionId: (o["transaction_id"] as? String) ?? "",
                sourceKind: (o["source_kind"] as? String) ?? "",
                ledgerScope: (o["ledger_scope"] as? String) ?? "",
                effectiveDate: (o["effective_date"] as? String) ?? "",
                dueDate: Self.optionalCleanString(o["due_date"]),
                referenceDocumentNo: Self.optionalCleanString(o["reference_document_no"]),
                taxType: Self.optionalCleanString(o["tax_type"])?.uppercased(),
                remainingPayableMinor: Self.optionalMinorString(o["remaining_payable_minor"]),
                dueStatus: Self.optionalCleanString(o["due_status"])?.uppercased(),
                overdueDays: Self.optionalInt(o["overdue_days"]),
                documentNo: (o["document_no"] as? String) ?? "",
                projectDisplayName: Self.optionalCleanString(o["project_display_name"]),
                contractType: Self.optionalCleanString(o["contract_type"]),
                transactionType: (o["transaction_type"] as? String) ?? "",
                transactionCategory: (o["transaction_category"] as? String) ?? "",
                amountMinor: Self.minorString(o["amount_minor"]),
                balanceDeltaMinor: Self.minorString(o["balance_delta_minor"]),
                balanceAfterMinor: Self.minorString(o["balance_after_minor"]),
                isReversed: (o["is_reversed"] as? Bool) ?? false,
                reversedDocumentNo: Self.optionalCleanString(o["reversed_document_no"])
            )
        }
        return PartnerFinanceTransactionsPage(
            filterMonth: Self.optionalCleanString(filters?["month"]),
            filterPeriodId: Self.optionalCleanString(filters?["period_id"]),
            filterDueStatus: Self.optionalCleanString(filters?["due_status"])?.uppercased(),
            page: (pg["page"] as? Int) ?? page,
            pageSize: (pg["page_size"] as? Int) ?? pageSize,
            totalCount: (pg["total_count"] as? Int) ?? items.count,
            totalPages: max(1, (pg["total_pages"] as? Int) ?? 1),
            items: items
        )
    }

    func fetchFinanceMonthlyReport(
        month: String? = nil,
        periodId: String? = nil,
        projectId: String? = nil,
        contractType: String = "all"
    ) async throws -> PartnerFinanceMonthlyReport {
        var comps = URLComponents()
        comps.path = "/api/partner/finance/monthly"
        var qItems = [
            URLQueryItem(name: "contract_type", value: contractType)
        ]
        let cleanPeriodId = Self.optionalCleanString(periodId)
        let resolvedQueryMonth = cleanPeriodId == nil
            ? (Self.optionalCleanString(month) ?? PartnerFinanceFormatters.currentYearMonthVn())
            : nil
        if let cleanPeriodId {
            // Backend #74 forbids sending both period_id and month simultaneously
            qItems.append(URLQueryItem(name: "period_id", value: cleanPeriodId))
        } else if let resolvedQueryMonth {
            qItems.append(URLQueryItem(name: "month", value: resolvedQueryMonth))
        }
        if let p = projectId?.nilIfEmpty { qItems.append(URLQueryItem(name: "project_id", value: p)) }
        comps.queryItems = qItems

        let json = try await httpClient.getJson(comps.string ?? "/api/partner/finance/monthly", step: "partner_finance_monthly")
        guard let rep = json["report"] as? [String: Any] else {
            throw PortalApiError(statusCode: 200, backendCode: "CONTRACT_INVALID", message: "Thiếu báo cáo công nợ theo kỳ.")
        }
        let tot = (rep["totals"] as? [String: Any]) ?? [:]
        let rows = ((rep["rows"] as? [[String: Any]]) ?? []).map { r in
            PartnerFinanceMonthlyRow(
                bookKey: (r["book_key"] as? String) ?? "",
                projectId: (r["project_id"] as? String) ?? "",
                projectDisplayName: (r["project_display_name"] as? String) ?? "",
                contractType: (r["contract_type"] as? String) ?? "",
                balanceBeforeMonthMinor: Self.minorString(r["balance_before_month_minor"]),
                obligationsInMonthMinor: Self.minorString(r["obligations_in_month_minor"]),
                paidAndAdvancedInMonthMinor: Self.minorString(r["paid_and_advanced_in_month_minor"]),
                closingBalanceMinor: Self.minorString(r["closing_balance_minor"]),
                closingDirection: (r["closing_direction"] as? String) ?? "BALANCED",
                overduePayableMinor: Self.optionalMinorString(r["overdue_payable_minor"]),
                overdueEntryCount: Self.optionalInt(r["overdue_entry_count"]),
                inMonthEntryCount: (r["in_month_entry_count"] as? Int) ?? 0
            )
        }
        let filtersObj = rep["filters"] as? [String: Any]
        let filtersMonth: String?
        if let filtersObj, filtersObj.keys.contains("month") {
            // Preserve true nil when backend returns filters.month: null (never coerce to "null")
            filtersMonth = Self.optionalCleanString(filtersObj["month"])
        } else {
            filtersMonth = resolvedQueryMonth
        }
        let periodObj = (rep["period"] as? [String: Any]).map { pr in
            PartnerFinanceResolvedPeriod(
                periodId: Self.optionalCleanString(pr["period_id"]),
                periodCode: Self.optionalCleanString(pr["period_code"]),
                label: Self.optionalCleanString(pr["label"]),
                startDate: Self.optionalCleanString(pr["start_date"]) ?? "",
                endDate: Self.optionalCleanString(pr["end_date"]) ?? "",
                status: Self.optionalCleanString(pr["status"])?.uppercased(),
                month: Self.optionalCleanString(pr["month"])
            )
        }
        let legacyRows = ((rep["legacy_rows"] as? [[String: Any]]) ?? []).enumerated().map { idx, lr in
            PartnerFinanceMonthlyLegacyRow(
                id: "legacy-\(idx)",
                balanceBeforeMonthMinor: Self.minorString(lr["balance_before_month_minor"]),
                obligationsInMonthMinor: Self.minorString(lr["obligations_in_month_minor"]),
                paidAndAdvancedInMonthMinor: Self.minorString(lr["paid_and_advanced_in_month_minor"]),
                closingBalanceMinor: Self.minorString(lr["closing_balance_minor"]),
                closingDirection: (lr["closing_direction"] as? String) ?? "BALANCED",
                overduePayableMinor: Self.optionalMinorString(lr["overdue_payable_minor"]),
                overdueEntryCount: Self.optionalInt(lr["overdue_entry_count"]),
                inMonthEntryCount: (lr["in_month_entry_count"] as? Int) ?? 0
            )
        }
        return PartnerFinanceMonthlyReport(
            month: filtersMonth,
            partner: Self.parseFinancePartnerSummary(rep["partner"]),
            period: periodObj,
            totals: PartnerFinanceMonthlyTotals(
                subLedgerCount: (tot["sub_ledger_count"] as? Int) ?? rows.count,
                obligationsInMonthMinor: Self.minorString(tot["obligations_in_month_minor"]),
                paidInMonthMinor: Self.minorString(tot["paid_in_month_minor"]),
                advancedInMonthMinor: Self.minorString(tot["advanced_in_month_minor"]),
                closingPayableMinor: Self.minorString(tot["closing_payable_minor"]),
                closingAdvanceMinor: Self.minorString(tot["closing_advance_minor"]),
                overduePayableMinor: Self.optionalMinorString(tot["overdue_payable_minor"]),
                overdueEntryCount: Self.optionalInt(tot["overdue_entry_count"])
            ),
            rows: rows,
            legacyRows: legacyRows
        )
    }

    private static func parseFinancePeriodWindow(_ raw: Any?) -> PartnerFinancePeriodWindow? {
        guard let pw = raw as? [String: Any] else { return nil }
        let window = PartnerFinancePeriodWindow(
            mode: optionalCleanString(pw["mode"])?.lowercased(),
            periodId: optionalCleanString(pw["period_id"]),
            periodCode: optionalCleanString(pw["period_code"]),
            label: optionalCleanString(pw["label"]),
            startDate: optionalCleanString(pw["start_date"]),
            endDate: optionalCleanString(pw["end_date"]),
            status: optionalCleanString(pw["status"])?.uppercased(),
            month: optionalCleanString(pw["month"])
        )
        guard window.mode != nil || window.periodId != nil || window.periodCode != nil
            || window.label != nil || window.startDate != nil || window.month != nil else {
            return nil
        }
        return window
    }

    private static func parseFinancePartnerSummary(_ raw: Any?) -> PartnerFinancePartnerSummary? {
        guard let p = raw as? [String: Any] else { return nil }
        let displayName = optionalCleanString(p["display_name"]) ?? ""
        let partnerId = optionalCleanString(p["partner_id"]) ?? ""
        let partnerKind = (optionalCleanString(p["partner_kind"]) ?? "").uppercased()
        guard !partnerKind.isEmpty || !displayName.isEmpty || !partnerId.isEmpty else { return nil }
        return PartnerFinancePartnerSummary(
            partnerKind: partnerKind,
            partnerId: partnerId,
            displayName: displayName,
            taxType: optionalCleanString(p["tax_type"])?.uppercased()
        )
    }

    private static func optionalCleanString(_ raw: Any?) -> String? {
        guard let s = raw as? String else { return nil }
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.lowercased() != "null" else { return nil }
        return trimmed
    }

    private static func optionalMinorString(_ raw: Any?) -> String? {
        guard !(raw is NSNull), raw != nil else { return nil }
        if let s = optionalCleanString(raw) { return s }
        guard !(raw is Bool) else { return nil }
        if let i64 = raw as? Int64 { return "\(i64)" }
        if let i = raw as? Int { return "\(i)" }
        return nil
    }

    private static func optionalInt(_ raw: Any?) -> Int? {
        if let i = raw as? Int { return i }
        if let n = raw as? NSNumber, !(raw is Bool) { return n.intValue }
        return nil
    }

    private static func parseProfile(_ p: [String: Any], fallbackVersion: Int = 1) -> PartnerProfile {
        PartnerProfile(
            displayName: ((p["display_name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            address: ((p["address"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            phone: ((p["phone"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            partnerCode: optionalCleanString(p["partner_code"]) ?? optionalCleanString(p["code"]) ?? "",
            partnerKind: ((p["partner_kind"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            version: (p["version"] as? Int) ?? fallbackVersion
        )
    }

    private static func parseAvailableProjects(_ arr: [[String: Any]]?) -> [PartnerAvailableProject] {
        (arr ?? []).map { o in
            let name = (o["project_name"] as? String)?.nilIfEmpty ?? (o["display_name"] as? String) ?? ""
            return PartnerAvailableProject(
                projectId: (o["project_id"] as? String) ?? "",
                projectName: name,
                workerCount: (o["worker_count"] as? Int) ?? 0,
                active: (o["active"] as? Bool) ?? true
            )
        }
    }

    private static func minorString(_ raw: Any?) -> String {
        if let s = raw as? String, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return s.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !(raw is Bool) else { return "0" }
        if let i64 = raw as? Int64 { return "\(i64)" }
        if let i = raw as? Int { return "\(i)" }
        return "0"
    }
}
