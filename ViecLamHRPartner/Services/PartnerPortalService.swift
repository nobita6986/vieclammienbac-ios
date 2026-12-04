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
        contractType: String = "all"
    ) async throws -> PartnerFinanceOverview {
        var comps = URLComponents()
        comps.path = "/api/partner/finance"
        var qItems = [URLQueryItem(name: "contract_type", value: contractType)]
        if let p = projectId?.nilIfEmpty { qItems.append(URLQueryItem(name: "project_id", value: p)) }
        comps.queryItems = qItems

        let json = try await httpClient.getJson(comps.string ?? "/api/partner/finance", step: "partner_finance_overview")
        guard let ov = json["overview"] as? [String: Any] else {
            throw PortalApiError(statusCode: 200, backendCode: "CONTRACT_INVALID", message: "Thiếu tổng quan Sổ công nợ.")
        }
        let sum = (ov["summary"] as? [String: Any]) ?? [:]
        let ledgers = ((ov["sub_ledgers"] as? [[String: Any]]) ?? []).map { o in
            PartnerFinanceSubLedger(
                bookKey: (o["book_key"] as? String) ?? "",
                ledgerScope: (o["ledger_scope"] as? String) ?? "",
                projectId: (o["project_id"] as? String)?.nilIfEmpty,
                projectDisplayName: (o["project_display_name"] as? String)?.nilIfEmpty,
                contractType: (o["contract_type"] as? String) ?? "",
                currentBalanceMinor: Self.minorString(o["current_balance_minor"]),
                balanceDirection: (o["balance_direction"] as? String) ?? "BALANCED",
                payableMinor: Self.minorString(o["payable_minor"]),
                advanceMinor: Self.minorString(o["advance_minor"]),
                entryCount: (o["entry_count"] as? Int) ?? 0,
                latestEffectiveDate: (o["latest_effective_date"] as? String)?.nilIfEmpty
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
        return PartnerFinanceOverview(
            vendorDisplayName: ((ov["vendor"] as? [String: Any])?["display_name"] as? String) ?? "",
            summary: PartnerFinanceSummary(
                payableMinor: Self.minorString(sum["payable_minor"]),
                subLedgerAdvanceMinor: Self.minorString(sum["sub_ledger_advance_minor"]),
                sharedAdvanceBalanceMinor: Self.minorString(sum["shared_advance_balance_minor"]),
                sharedAdvanceMovementCount: (sum["shared_advance_movement_count"] as? Int) ?? 0,
                subLedgerCount: (sum["sub_ledger_count"] as? Int) ?? ledgers.count,
                hasAnyLedger: (sum["has_any_ledger"] as? Bool) ?? false
            ),
            subLedgers: ledgers,
            availableProjects: projects
        )
    }

    func fetchFinanceTransactions(
        projectId: String? = nil,
        contractType: String = "all",
        month: String? = nil,
        category: String = "all",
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
        if let m = month?.nilIfEmpty { qItems.append(URLQueryItem(name: "month", value: m)) }
        comps.queryItems = qItems

        let json = try await httpClient.getJson(comps.string ?? "/api/partner/finance/transactions", step: "partner_finance_tx")
        guard let tx = json["transactions"] as? [String: Any] else {
            throw PortalApiError(statusCode: 200, backendCode: "CONTRACT_INVALID", message: "Thiếu danh sách giao dịch công nợ.")
        }
        let pg = (tx["pagination"] as? [String: Any]) ?? [:]
        let items = ((tx["items"] as? [[String: Any]]) ?? []).map { o in
            PartnerFinanceTransactionItem(
                transactionId: (o["transaction_id"] as? String) ?? "",
                sourceKind: (o["source_kind"] as? String) ?? "",
                ledgerScope: (o["ledger_scope"] as? String) ?? "",
                effectiveDate: (o["effective_date"] as? String) ?? "",
                documentNo: (o["document_no"] as? String) ?? "",
                projectDisplayName: (o["project_display_name"] as? String)?.nilIfEmpty,
                contractType: (o["contract_type"] as? String)?.nilIfEmpty,
                transactionType: (o["transaction_type"] as? String) ?? "",
                transactionCategory: (o["transaction_category"] as? String) ?? "",
                amountMinor: Self.minorString(o["amount_minor"]),
                balanceDeltaMinor: Self.minorString(o["balance_delta_minor"]),
                balanceAfterMinor: Self.minorString(o["balance_after_minor"]),
                isReversed: (o["is_reversed"] as? Bool) ?? false
            )
        }
        return PartnerFinanceTransactionsPage(
            page: (pg["page"] as? Int) ?? page,
            pageSize: (pg["page_size"] as? Int) ?? pageSize,
            totalCount: (pg["total_count"] as? Int) ?? items.count,
            totalPages: (pg["total_pages"] as? Int) ?? 1,
            items: items
        )
    }

    func fetchFinanceMonthlyReport(
        month: String,
        projectId: String? = nil,
        contractType: String = "all"
    ) async throws -> PartnerFinanceMonthlyReport {
        var comps = URLComponents()
        comps.path = "/api/partner/finance/monthly"
        var qItems = [
            URLQueryItem(name: "month", value: month),
            URLQueryItem(name: "contract_type", value: contractType)
        ]
        if let p = projectId?.nilIfEmpty { qItems.append(URLQueryItem(name: "project_id", value: p)) }
        comps.queryItems = qItems

        let json = try await httpClient.getJson(comps.string ?? "/api/partner/finance/monthly", step: "partner_finance_monthly")
        guard let rep = json["report"] as? [String: Any] else {
            throw PortalApiError(statusCode: 200, backendCode: "CONTRACT_INVALID", message: "Thiếu báo cáo công nợ theo tháng.")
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
                inMonthEntryCount: (r["in_month_entry_count"] as? Int) ?? 0
            )
        }
        let filtersMonth = ((rep["filters"] as? [String: Any])?["month"] as? String) ?? month
        return PartnerFinanceMonthlyReport(
            month: filtersMonth,
            totals: PartnerFinanceMonthlyTotals(
                subLedgerCount: (tot["sub_ledger_count"] as? Int) ?? rows.count,
                obligationsInMonthMinor: Self.minorString(tot["obligations_in_month_minor"]),
                paidInMonthMinor: Self.minorString(tot["paid_in_month_minor"]),
                advancedInMonthMinor: Self.minorString(tot["advanced_in_month_minor"]),
                closingPayableMinor: Self.minorString(tot["closing_payable_minor"]),
                closingAdvanceMinor: Self.minorString(tot["closing_advance_minor"])
            ),
            rows: rows
        )
    }

    private static func parseProfile(_ p: [String: Any], fallbackVersion: Int = 1) -> PartnerProfile {
        PartnerProfile(
            displayName: ((p["display_name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            address: ((p["address"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            phone: ((p["phone"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            partnerCode: ((p["partner_code"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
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
        if let i = raw as? Int { return "\(i)" }
        return "0"
    }
}
