import Foundation

enum PortalRole: String, Equatable {
    case worker = "NLĐ"
    case vendor = "Vendor"
    case collaborator = "CTV"

    var badgeLabel: String { rawValue }
}

struct WorkerAccountInfo: Equatable, Decodable {
    let cccdMasked: String?
    let cccdLast4: String?
    let accountState: String
    var mustChangePassword: Bool
    let verifiedEpisodeCount: Int
    var cccdPlain: String?
    var loginUsername: String?
    var accountOrigin: String?
    var registrationPhone: String?
    var referralCode: String?

    enum CodingKeys: String, CodingKey {
        case cccdMasked = "cccd_masked"
        case cccdLast4 = "cccd_last4"
        case accountState = "account_state"
        case mustChangePassword = "must_change_password"
        case verifiedEpisodeCount = "verified_episode_count"
        case cccdPlain = "cccd"
        case loginUsername = "login_username"
        case accountOrigin = "account_origin"
        case registrationPhone = "registration_phone"
        case referralCode = "referral_code"
    }

    init(
        cccdMasked: String? = nil,
        cccdLast4: String? = nil,
        accountState: String,
        mustChangePassword: Bool,
        verifiedEpisodeCount: Int,
        cccdPlain: String? = nil,
        loginUsername: String? = nil,
        accountOrigin: String? = nil,
        registrationPhone: String? = nil,
        referralCode: String? = nil
    ) {
        self.cccdMasked = cccdMasked?.nilIfEmpty
        self.cccdLast4 = cccdLast4?.nilIfEmpty
        self.accountState = accountState
        self.mustChangePassword = mustChangePassword
        self.verifiedEpisodeCount = verifiedEpisodeCount
        self.cccdPlain = cccdPlain?.nilIfEmpty
        self.loginUsername = loginUsername?.nilIfEmpty
        self.accountOrigin = accountOrigin?.nilIfEmpty
        self.registrationPhone = registrationPhone?.nilIfEmpty
        self.referralCode = referralCode?.nilIfEmpty
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawMasked = try container.decodeIfPresent(String.self, forKey: .cccdMasked)?.nilIfEmpty
        let rawLast4 = try container.decodeIfPresent(String.self, forKey: .cccdLast4)?.nilIfEmpty
        self.cccdMasked = rawMasked
        self.cccdLast4 = rawLast4
        self.accountState = (try container.decodeIfPresent(String.self, forKey: .accountState))?.nilIfEmpty ?? "ACTIVE"
        self.mustChangePassword = (try container.decodeIfPresent(Bool.self, forKey: .mustChangePassword)) ?? false
        self.verifiedEpisodeCount = (try container.decodeIfPresent(Int.self, forKey: .verifiedEpisodeCount)) ?? 0
        self.cccdPlain = try container.decodeIfPresent(String.self, forKey: .cccdPlain)?.nilIfEmpty
        self.loginUsername = try container.decodeIfPresent(String.self, forKey: .loginUsername)?.nilIfEmpty
        self.accountOrigin = try container.decodeIfPresent(String.self, forKey: .accountOrigin)?.nilIfEmpty
        self.registrationPhone = try container.decodeIfPresent(String.self, forKey: .registrationPhone)?.nilIfEmpty
        self.referralCode = try container.decodeIfPresent(String.self, forKey: .referralCode)?.nilIfEmpty
    }

    var cccdDisplay: String {
        if let plain = cccdPlain?.nilIfEmpty {
            return plain
        }
        return cccdMasked?.nilIfEmpty ?? "Chưa cập nhật"
    }
}

struct WorkerRegistrationResponse: Equatable {
    let actor: PortalActor
    let workerAccountId: String
    let workerCode: String?
    let loginUsername: String
    let registrationPhone: String
    let referralCode: String
    let accountOrigin: String
    let cccdMasked: String?
    let cccdLast4: String?
}

struct PartnerAccountInfo: Equatable {
    let partnerKind: String
    let partnerCode: String
    let accountState: String
    var mustChangePassword: Bool
}

struct PortalActor: Equatable {
    let appUserId: String
    var displayName: String
    var workerAccount: WorkerAccountInfo?
    var partnerAccount: PartnerAccountInfo?

    var isWorker: Bool { workerAccount != nil && partnerAccount == nil }

    var isVendor: Bool { partnerAccount?.partnerKind == "VENDOR" }
    var isCollaborator: Bool { partnerAccount?.partnerKind == "COLLABORATOR" }
    var isPartner: Bool { isVendor || isCollaborator }

    var role: PortalRole? {
        if isWorker { return .worker }
        if isVendor { return .vendor }
        if isCollaborator { return .collaborator }
        return nil
    }

    var mustChangePassword: Bool {
        workerAccount?.mustChangePassword == true || partnerAccount?.mustChangePassword == true
    }

    var headerSubtitle: String? {
        guard let role else { return nil }
        return "\(role.badgeLabel) · \(displayName)"
    }
}

enum PortalAppTab: String, CaseIterable, Hashable, Identifiable {
    case jobs
    case intro
    case contact
    case login

    // Worker ("NLĐ")
    case workerAttendance = "worker_attendance"
    case workerEpisodes = "worker_history"
    case workerPayroll = "worker_payroll"
    case workerProfile = "worker_profile"
    case workerComplaints = "worker_complaints"
    case workerReferrals = "worker_referrals"

    // Vendor
    case partnerRecruitment = "partner_recruitment"
    case partnerWorkers = "partner_workers"
    case partnerFinance = "partner_finance"

    // Shared Partner (Vendor + CTV)
    case partnerProfile = "partner_profile"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .jobs: return "Việc làm"
        case .intro: return "Giới thiệu"
        case .contact: return "Liên hệ"
        case .login: return "Đăng nhập"
        case .workerAttendance: return "Chấm công"
        case .workerEpisodes: return "Lịch sử"
        case .workerPayroll: return "Bảng lương"
        case .workerProfile: return "Hồ sơ"
        case .workerComplaints: return "Khiếu nại"
        case .workerReferrals: return "Giới thiệu"
        case .partnerRecruitment: return "Tuyển dụng"
        case .partnerWorkers: return "NLĐ"
        case .partnerFinance: return "Công nợ"
        case .partnerProfile: return "Hồ sơ"
        }
    }

    var systemImage: String {
        switch self {
        case .jobs: return "briefcase"
        case .intro: return "info.circle"
        case .contact: return "phone"
        case .login: return "rectangle.portrait.and.arrow.right"
        case .workerAttendance: return "clock.badge.checkmark"
        case .workerEpisodes: return "clock.arrow.circlepath"
        case .workerPayroll: return "wallet.pass"
        case .workerProfile: return "person.text.rectangle"
        case .workerComplaints: return "exclamationmark.bubble"
        case .workerReferrals: return "person.2"
        case .partnerRecruitment: return "chart.bar"
        case .partnerWorkers: return "person.3"
        case .partnerFinance: return "wallet.pass"
        case .partnerProfile: return "person.text.rectangle"
        }
    }

    var selectedSystemImage: String {
        switch self {
        case .jobs: return "briefcase.fill"
        case .intro: return "info.circle.fill"
        case .contact: return "phone.fill"
        case .login: return "rectangle.portrait.and.arrow.right.fill"
        case .workerAttendance: return "clock.badge.checkmark.fill"
        case .workerEpisodes: return "clock.arrow.circlepath"
        case .workerPayroll: return "wallet.pass.fill"
        case .workerProfile: return "person.text.rectangle.fill"
        case .workerComplaints: return "exclamationmark.bubble.fill"
        case .workerReferrals: return "person.2.fill"
        case .partnerRecruitment: return "chart.bar.fill"
        case .partnerWorkers: return "person.3.fill"
        case .partnerFinance: return "wallet.pass.fill"
        case .partnerProfile: return "person.text.rectangle.fill"
        }
    }
}

enum NotificationInboxTab: String, CaseIterable, Identifiable, Equatable {
    case promo
    case personal

    var id: String { rawValue }

    var label: String {
        switch self {
        case .promo: return "Việc hot & Tin mới"
        case .personal: return "Của tôi"
        }
    }
}

enum DeepLinkDecision: Equatable {
    case openTab(PortalAppTab)
    case denied(fallbackTab: PortalAppTab, message: String)
}

struct PortalDeepLinkExtras: Equatable {
    let jobSlug: String?
    let referralCode: String?
    let complaintId: String?
    let payrollSubTab: WorkerPayrollSubTab?
    let salaryAdvanceMonth: String?
    let campaignId: String?
    let openNotificationsInbox: Bool
    let notificationsTab: NotificationInboxTab?

    init(
        jobSlug: String? = nil,
        referralCode: String? = nil,
        complaintId: String? = nil,
        payrollSubTab: WorkerPayrollSubTab? = nil,
        salaryAdvanceMonth: String? = nil,
        campaignId: String? = nil,
        openNotificationsInbox: Bool = false,
        notificationsTab: NotificationInboxTab? = nil
    ) {
        self.jobSlug = jobSlug
        self.referralCode = referralCode
        self.complaintId = complaintId
        self.payrollSubTab = payrollSubTab
        self.salaryAdvanceMonth = salaryAdvanceMonth
        self.campaignId = campaignId
        self.openNotificationsInbox = openNotificationsInbox
        self.notificationsTab = notificationsTab
    }

    static let empty = PortalDeepLinkExtras()
}

enum PortalRouteGuard {
    private static let refQueryCodeRegex = try! NSRegularExpression(pattern: "^[A-Z0-9_-]{3,40}$")
    private static let safePathIdRegex = try! NSRegularExpression(pattern: "^[A-Za-z0-9._-]{1,128}$")

    static func tabsForRole(_ actor: PortalActor?) -> [PortalAppTab] {
        guard let actor else {
            return [.jobs, .intro, .contact, .login]
        }
        if actor.isWorker {
            return [.jobs, .workerPayroll, .workerAttendance, .workerReferrals, .workerProfile]
        }
        if actor.isVendor {
            return [.jobs, .partnerRecruitment, .partnerWorkers, .partnerFinance, .partnerProfile]
        }
        if actor.isCollaborator {
            return [.jobs, .partnerFinance, .partnerProfile, .intro, .contact]
        }
        return [.jobs]
    }

    static func isTabAccessible(_ tab: PortalAppTab, for actor: PortalActor?) -> Bool {
        if tabsForRole(actor).contains(tab) {
            return true
        }
        if actor?.isWorker == true && (
            tab == .workerAttendance
            || tab == .workerEpisodes
            || tab == .workerComplaints
            || tab == .workerReferrals
        ) {
            return true
        }
        return false
    }

    static func defaultLandingTab(_ actor: PortalActor?) -> PortalAppTab {
        guard let actor else { return .jobs }
        if actor.isWorker { return .jobs }
        if actor.isVendor { return .partnerRecruitment }
        if actor.isCollaborator { return .partnerProfile }
        return .jobs
    }

    static func resolveDeepLink(_ rawPath: String?, actor: PortalActor?) -> DeepLinkDecision {
        let strippedQuery = (rawPath ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "?", maxSplits: 1)
            .first
            .map(String.init) ?? ""
        var clean = strippedQuery.lowercased()
        while clean.count > 1 && clean.hasSuffix("/") {
            clean.removeLast()
        }

        if clean.isEmpty || clean == "/" || clean.hasPrefix("/viec-lam") || clean.hasPrefix("/jobs") {
            return .openTab(.jobs)
        }
        if clean == "/notifications" {
            return .openTab(defaultLandingTab(actor))
        }
        if clean == "/gioi-thieu" {
            return .openTab(.intro)
        }
        if clean == "/lien-he" {
            return .openTab(.contact)
        }
        if clean == "/login" {
            return .openTab(actor == nil ? .login : defaultLandingTab(actor))
        }

        if clean.hasPrefix("/worker") {
            if clean == "/worker/notifications" {
                if let actor, actor.isWorker {
                    return .openTab(.jobs)
                }
                if actor == nil {
                    return .denied(fallbackTab: .login, message: "Vui lòng đăng nhập tài khoản NLĐ để xem thông báo cá nhân.")
                }
                return .denied(
                    fallbackTab: defaultLandingTab(actor),
                    message: "Tài khoản này không có quyền truy cập khu vực NLĐ."
                )
            }
            guard let actor else {
                return .denied(fallbackTab: .login, message: "Vui lòng đăng nhập tài khoản NLĐ để tiếp tục.")
            }
            guard actor.isWorker else {
                return .denied(
                    fallbackTab: defaultLandingTab(actor),
                    message: "Tài khoản này không có quyền truy cập khu vực NLĐ."
                )
            }
            if clean.hasPrefix("/worker/attendance") {
                return .openTab(.workerAttendance)
            }
            if clean.hasPrefix("/worker/history") || clean.hasPrefix("/worker/episodes") {
                return .openTab(.workerEpisodes)
            }
            if clean.hasPrefix("/worker/payroll") || clean.hasPrefix("/worker/salary-advances") {
                return .openTab(.workerPayroll)
            }
            if clean == "/worker/complaints" || clean.hasPrefix("/worker/complaints/") {
                return .openTab(.workerComplaints)
            }
            if clean == "/worker/referrals" || clean.hasPrefix("/worker/referrals/") {
                return .openTab(.workerReferrals)
            }
            return .openTab(.workerProfile)
        }

        if clean.hasPrefix("/partner") {
            guard let actor else {
                return .denied(fallbackTab: .login, message: "Vui lòng đăng nhập tài khoản Vendor / CTV để tiếp tục.")
            }
            guard actor.isPartner else {
                return .denied(
                    fallbackTab: defaultLandingTab(actor),
                    message: "Tài khoản NLĐ không có quyền truy cập cổng Đối tác."
                )
            }
            let isVendorOnlyRoute = clean.hasPrefix("/partner/recruitment")
                || clean.hasPrefix("/partner/workers")
            if actor.isCollaborator && isVendorOnlyRoute {
                return .denied(fallbackTab: .partnerProfile, message: "Tài khoản CTV không có quyền truy cập mục này.")
            }
            if clean.hasPrefix("/partner/finance") {
                return .openTab(.partnerFinance)
            }
            if clean.hasPrefix("/partner/recruitment") {
                return .openTab(.partnerRecruitment)
            }
            if clean.hasPrefix("/partner/workers") {
                return .openTab(.partnerWorkers)
            }
            return .openTab(.partnerProfile)
        }

        return .denied(
            fallbackTab: defaultLandingTab(actor),
            message: "Trang này không khả dụng trên app Việc làm HRPartner."
        )
    }

    static func normalizedDeferredDeepLink(_ rawPath: String?, actor: PortalActor?) -> String? {
        guard actor == nil, let trimmed = rawPath?.nilIfEmpty else { return nil }
        if case .denied(let fallback, _) = resolveDeepLink(trimmed, actor: nil), fallback == .login {
            return trimmed
        }
        return nil
    }

    static func resolvePostLoginNavigation(
        actor: PortalActor,
        pendingDeepLink: String?
    ) -> (tab: PortalAppTab, warningMessage: String?) {
        guard let pending = pendingDeepLink?.nilIfEmpty else {
            return (defaultLandingTab(actor), nil)
        }
        switch resolveDeepLink(pending, actor: actor) {
        case .openTab(let target):
            return (target, nil)
        case .denied(let fallback, let message):
            return (fallback, message)
        }
    }

    static func extractDeepLinkPath(from url: URL, allowedHost: String) -> String? {
        func appendQueryIfPresent(_ path: String) -> String {
            if let q = url.query?.nilIfEmpty {
                return "\(path)?\(q)"
            }
            return path
        }

        let scheme = url.scheme?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if scheme == "http" || scheme == "https" {
            let expectedHost = allowedHost.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let actualHost = url.host?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
            guard !expectedHost.isEmpty, actualHost == expectedHost else { return nil }
            let path = url.path.isEmpty ? "/" : url.path
            return appendQueryIfPresent(path)
        }
        if scheme == "vlmb" {
            let hostPart = url.host?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let pathPart = url.path
            if !hostPart.isEmpty {
                return appendQueryIfPresent("/\(hostPart)\(pathPart)")
            }
            return appendQueryIfPresent(pathPart.isEmpty ? "/" : pathPart)
        }
        if scheme == nil {
            return appendQueryIfPresent(url.path.isEmpty ? "/" : url.path)
        }
        return nil
    }

    static func sanitizeIncomingRefCode(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        let upper = trimmed.uppercased()
        let range = NSRange(location: 0, length: upper.utf16.count)
        guard refQueryCodeRegex.firstMatch(in: upper, range: range) != nil else { return nil }
        return upper
    }

    static func parseDeepLinkExtras(_ rawPath: String?) -> PortalDeepLinkExtras {
        guard let trimmed = rawPath?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return .empty
        }
        let components = URLComponents(string: trimmed)
        let pathOnly: String
        if let parsedPath = components?.path, !parsedPath.isEmpty {
            pathOnly = parsedPath
        } else {
            pathOnly = trimmed.split(separator: "?", maxSplits: 1).first.map(String.init) ?? ""
        }
        let segments = pathOnly.split(separator: "/").map(String.init)

        var jobSlug: String? = nil
        var complaintId: String? = nil
        var payrollSubTab: WorkerPayrollSubTab? = nil
        var salaryAdvanceMonth: String? = nil
        var openNotificationsInbox = false
        var notificationsTab: NotificationInboxTab? = nil

        let queryItems = components?.queryItems ?? []
        let firstSegment = segments.first?.lowercased() ?? ""
        let secondSegment = segments.count >= 2 ? segments[1].lowercased() : ""

        if segments.count >= 2 && (firstSegment == "viec-lam" || firstSegment == "jobs") {
            let candidateSlug = segments[1].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if PublicJobsContract.isValidJobSlug(candidateSlug) {
                jobSlug = candidateSlug
            }
        } else if segments.count >= 3
                    && firstSegment == "worker"
                    && secondSegment == "complaints" {
            let candidateId = segments[2].trimmingCharacters(in: .whitespacesAndNewlines)
            let range = NSRange(location: 0, length: candidateId.utf16.count)
            if candidateId != "." && candidateId != ".."
                && safePathIdRegex.firstMatch(in: candidateId, range: range) != nil {
                complaintId = candidateId
            }
        } else if segments.count >= 2 && firstSegment == "worker" && secondSegment == "payroll" {
            let rawTab = queryItems.first(where: { $0.name.lowercased() == "tab" })?.value
            payrollSubTab = WorkerPayrollSubTab.fromQueryValue(rawTab) ?? .check
        } else if segments.count >= 2 && firstSegment == "worker" && secondSegment == "salary-advances" {
            payrollSubTab = .advances
            let rawMonth = queryItems.first(where: { $0.name.lowercased() == "month" })?.value
            salaryAdvanceMonth = WorkerPayrollContract.validAdvanceMonth(fromPeriodCode: rawMonth)
        } else if firstSegment == "notifications" {
            openNotificationsInbox = true
            let rawTab = queryItems.first(where: { $0.name.lowercased() == "tab" })?.value?.lowercased()
            notificationsTab = (rawTab == "personal" || rawTab == "mine") ? .personal : .promo
        } else if segments.count >= 2 && firstSegment == "worker" && secondSegment == "notifications" {
            openNotificationsInbox = true
            notificationsTab = .personal
        }

        let rawRef = queryItems.first(where: { $0.name.lowercased() == "ref" })?.value
        let refCode = sanitizeIncomingRefCode(rawRef)
        let rawCampaignId = queryItems.first(where: { $0.name.lowercased() == "campaign_id" })?.value
        let campaignId = PublicJobsContract.sanitizeCampaignId(rawCampaignId)

        return PortalDeepLinkExtras(
            jobSlug: jobSlug,
            referralCode: refCode,
            complaintId: complaintId,
            payrollSubTab: payrollSubTab,
            salaryAdvanceMonth: salaryAdvanceMonth,
            campaignId: campaignId,
            openNotificationsInbox: openNotificationsInbox,
            notificationsTab: notificationsTab
        )
    }
}

enum PortalAuthContract {
    private static let cccdRegex = try! NSRegularExpression(pattern: "^[0-9]{12}$")
    private static let vnPhone10Regex = try! NSRegularExpression(pattern: "^0[0-9]{9}$")
    private static let workerUidRegex = try! NSRegularExpression(pattern: "^[a-zA-Z0-9][a-zA-Z0-9._-]{2,47}$")
    private static let partnerCodeRegex = try! NSRegularExpression(pattern: "^[a-z0-9][a-z0-9._-]{0,63}$")

    static let workerIdentifierErrorMessage = "Nhập 12 số CCCD, 10 số SĐT, mã NLĐ (VD: NLD-2026-0001) hoặc username không dấu, không khoảng trắng."

    static func isWorkerCccd(_ value: String) -> Bool {
        let range = NSRange(location: 0, length: value.utf16.count)
        return cccdRegex.firstMatch(in: value, range: range) != nil
    }

    static func isWorkerPhone(_ value: String) -> Bool {
        let range = NSRange(location: 0, length: value.utf16.count)
        return vnPhone10Regex.firstMatch(in: value, range: range) != nil
    }

    static func normalizeWorkerCccd(_ raw: String) -> String? {
        let cleaned = raw.replacingOccurrences(of: "[\\s.-]+", with: "", options: .regularExpression)
        guard isWorkerCccd(cleaned) else { return nil }
        return cleaned
    }

    static func normalizeRegistrationPhone(_ raw: String) -> String? {
        guard let normalized = PublicJobsContract.normalizeVietnamPhone(raw),
              isWorkerPhone(normalized) else {
            return nil
        }
        return normalized
    }

    static func normalizeWorkerUsername(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isNewline) else { return nil }
        let range = NSRange(location: 0, length: trimmed.utf16.count)
        guard workerUidRegex.firstMatch(in: trimmed, range: range) != nil else { return nil }
        return trimmed.lowercased()
    }

    static func normalizeWorkerIdentifier(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isNewline) else { return nil }
        if isWorkerCccd(trimmed) {
            return trimmed
        }
        if isWorkerPhone(trimmed) {
            return trimmed
        }
        let range = NSRange(location: 0, length: trimmed.utf16.count)
        guard workerUidRegex.firstMatch(in: trimmed, range: range) != nil else { return nil }
        return trimmed.lowercased()
    }

    static func buildWorkerRegistrationPayload(
        displayName: String,
        phone: String,
        username: String,
        password: String,
        cccd: String?
    ) throws -> [String: Any] {
        guard let cleanName = PublicJobsContract.normalizeApplicantName(displayName) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "WORKER_DISPLAY_NAME_INVALID",
                field: "display_name",
                message: "Họ và tên không hợp lệ. Vui lòng nhập từ 2 đến 120 ký tự."
            )
        }
        guard let cleanPhone = normalizeRegistrationPhone(phone) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "WORKER_PHONE_INVALID",
                field: "phone",
                message: "Số điện thoại không hợp lệ. Vui lòng nhập đúng 10 số bắt đầu bằng 0."
            )
        }
        guard let cleanUsername = normalizeWorkerUsername(username) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "WORKER_USERNAME_INVALID",
                field: "username",
                message: "Username không hợp lệ (3–48 ký tự gồm chữ thường không dấu, số, . _ -)."
            )
        }
        guard password.count >= 8 else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "WORKER_PASSWORD_WEAK",
                field: "password",
                message: "Mật khẩu phải có ít nhất 8 ký tự."
            )
        }

        var payload: [String: Any] = [
            "display_name": cleanName,
            "phone": cleanPhone,
            "username": cleanUsername,
            "password": password
        ]

        if let rawCccd = cccd?.trimmingCharacters(in: .whitespacesAndNewlines), !rawCccd.isEmpty {
            guard let cleanCccd = normalizeWorkerCccd(rawCccd) else {
                throw PortalApiError(
                    statusCode: 400,
                    backendCode: "WORKER_CCCD_INVALID",
                    field: "cccd",
                    message: "Số CCCD không hợp lệ. Vui lòng nhập đúng 12 chữ số hoặc để trống."
                )
            }
            payload["cccd"] = cleanCccd
        }

        return payload
    }

    static func parseWorkerRegistrationResponse(_ json: [String: Any]) throws -> WorkerRegistrationResponse {
        var actor = try parseActorEnvelope(json)
        let workerAccountId = (json["worker_account_id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let workerCode = (json["worker_code"] as? String)?.nilIfEmpty
        let loginUsername = (json["login_username"] as? String)?.nilIfEmpty
            ?? actor.workerAccount?.loginUsername
            ?? ""
        let registrationPhone = (json["registration_phone"] as? String)?.nilIfEmpty
            ?? actor.workerAccount?.registrationPhone
            ?? ""
        let referralCode = (json["referral_code"] as? String)?.nilIfEmpty
            ?? actor.workerAccount?.referralCode
            ?? ""
        let accountOrigin = (json["account_origin"] as? String)?.nilIfEmpty
            ?? actor.workerAccount?.accountOrigin
            ?? "SELF_REGISTERED"
        let cccdMasked = (json["cccd_masked"] as? String)?.nilIfEmpty
            ?? actor.workerAccount?.cccdMasked
        let cccdLast4 = (json["cccd_last4"] as? String)?.nilIfEmpty
            ?? actor.workerAccount?.cccdLast4

        if var w = actor.workerAccount {
            w.loginUsername = w.loginUsername ?? loginUsername.nilIfEmpty
            w.registrationPhone = w.registrationPhone ?? registrationPhone.nilIfEmpty
            w.referralCode = w.referralCode ?? referralCode.nilIfEmpty
            w.accountOrigin = w.accountOrigin ?? accountOrigin.nilIfEmpty
            actor.workerAccount = w
        }

        return WorkerRegistrationResponse(
            actor: actor,
            workerAccountId: workerAccountId,
            workerCode: workerCode,
            loginUsername: loginUsername,
            registrationPhone: registrationPhone,
            referralCode: referralCode,
            accountOrigin: accountOrigin,
            cccdMasked: cccdMasked,
            cccdLast4: cccdLast4
        )
    }

    static func isValidPartnerCode(_ raw: String) -> Bool {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard normalized != "__system_vendor__" else { return false }
        let range = NSRange(location: 0, length: normalized.utf16.count)
        return partnerCodeRegex.firstMatch(in: normalized, range: range) != nil
    }

    static func parseActorEnvelope(_ json: [String: Any]) throws -> PortalActor {
        guard (json["ok"] as? Bool) == true else {
            throw PortalApiError(statusCode: 200, backendCode: "CONTRACT_INVALID", message: "Phản hồi xác thực không hợp lệ.")
        }
        guard let actorObj = json["actor"] as? [String: Any] else {
            throw PortalApiError(statusCode: 200, backendCode: "ACTOR_MISSING", message: "Thiếu thông tin tài khoản từ máy chủ.")
        }
        let appUserId = (actorObj["app_user_id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let displayName = (actorObj["display_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !appUserId.isEmpty, !displayName.isEmpty else {
            throw PortalApiError(statusCode: 200, backendCode: "ACTOR_INVALID", message: "Thông tin tài khoản không hợp lệ.")
        }

        let workerObj = actorObj["worker_account"] as? [String: Any]
        let partnerObj = actorObj["partner_account"] as? [String: Any]

        if (workerObj != nil && partnerObj != nil) || (workerObj == nil && partnerObj == nil) {
            throw PortalApiError(
                statusCode: 403,
                backendCode: "ACCOUNT_NOT_AVAILABLE",
                message: "Tài khoản HRP nội bộ vui lòng đăng nhập trên ứng dụng HRP BI."
            )
        }

        var worker: WorkerAccountInfo?
        if let w = workerObj {
            worker = WorkerAccountInfo(
                cccdMasked: (w["cccd_masked"] as? String)?.nilIfEmpty,
                cccdLast4: (w["cccd_last4"] as? String)?.nilIfEmpty,
                accountState: (w["account_state"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "ACTIVE",
                mustChangePassword: (w["must_change_password"] as? Bool) ?? false,
                verifiedEpisodeCount: (w["verified_episode_count"] as? Int) ?? 0,
                cccdPlain: (w["cccd"] as? String)?.nilIfEmpty,
                loginUsername: (w["login_username"] as? String)?.nilIfEmpty,
                accountOrigin: (w["account_origin"] as? String)?.nilIfEmpty,
                registrationPhone: (w["registration_phone"] as? String)?.nilIfEmpty,
                referralCode: (w["referral_code"] as? String)?.nilIfEmpty
            )
        }

        var partner: PartnerAccountInfo?
        if let p = partnerObj {
            let kind = ((p["partner_kind"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard kind == "VENDOR" || kind == "COLLABORATOR" else {
                throw PortalApiError(statusCode: 403, backendCode: "ACCOUNT_NOT_AVAILABLE", message: "Loại đối tác không hợp lệ.")
            }
            partner = PartnerAccountInfo(
                partnerKind: kind,
                partnerCode: ((p["partner_code"] as? String)?.nilIfEmpty ?? (p["code"] as? String)?.nilIfEmpty ?? ""),
                accountState: ((p["account_state"] as? String) ?? "ACTIVE").trimmingCharacters(in: .whitespacesAndNewlines),
                mustChangePassword: (p["must_change_password"] as? Bool) ?? false
            )
        }

        return PortalActor(
            appUserId: appUserId,
            displayName: displayName,
            workerAccount: worker,
            partnerAccount: partner
        )
    }
}
