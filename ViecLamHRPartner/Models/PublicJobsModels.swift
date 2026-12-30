import Foundation

struct PublicJobsQuery: Equatable {
    var q: String? = nil
    var provinceCode: String? = nil
    var industrialParkCode: String? = nil
    var laborTypeKey: String? = nil
    var shiftPattern: String? = nil
    var genderRequirement: String? = nil
    var salaryAdvanceAvailable: Bool = false
    var sort: String = PublicJobsContract.sortUpdatedDesc
    var page: Int = 1
    var pageSize: Int = PublicJobsContract.defaultPageSize

    var hasActiveFilters: Bool {
        q?.nilIfEmpty != nil
            || provinceCode?.nilIfEmpty != nil
            || industrialParkCode?.nilIfEmpty != nil
            || laborTypeKey?.nilIfEmpty != nil
            || shiftPattern?.nilIfEmpty != nil
            || genderRequirement?.nilIfEmpty != nil
            || salaryAdvanceAvailable
    }

    var activeDialogFilterCount: Int {
        var count = 0
        if provinceCode?.nilIfEmpty != nil { count += 1 }
        if industrialParkCode?.nilIfEmpty != nil { count += 1 }
        if laborTypeKey?.nilIfEmpty != nil { count += 1 }
        if shiftPattern?.nilIfEmpty != nil { count += 1 }
        if genderRequirement?.nilIfEmpty != nil { count += 1 }
        if salaryAdvanceAvailable { count += 1 }
        return count
    }
}

struct PublicJobLocation: Equatable {
    let provinceCode: String
    let provinceName: String
    let industrialParkCode: String
    let industrialParkName: String
}

struct PublicJobLaborTypeSummary: Equatable, Identifiable {
    let laborTypeKey: String
    let displayName: String
    var id: String { laborTypeKey }
}

struct PublicJobGeneral: Equatable {
    let customerName: String
    let investmentOrigin: String?
    let manufacturingIndustry: String?
    let jobDescription: String
    let environmentTypes: [String]
    let workPostures: [String]
    let shiftPattern: String
    let shiftDetails: String?
    let laborTypes: [PublicJobLaborTypeSummary]
    let supplyScheduleText: String?
    let expectedHeadcount: Int?
}

struct PublicJobCandidate: Equatable {
    let ageMin: Int?
    let ageMax: Int?
    let genderRequirement: String
    let genderLabel: String
    let educationRequirement: String
    let experienceRequired: Bool
    let experienceDetails: String?
    let acceptFormerCustomerWorkers: Bool
    let entryAssessmentText: String?
    let otherRequirementsText: String?
}

struct PublicJobCompensation: Equatable {
    let baseSalaryVnd: String?
    let baseSalaryConditions: String?
    let attendanceBonusVnd: String?
    let attendanceBonusConditions: String?
    let livingAllowanceVnd: String?
    let livingAllowanceConditions: String?
    let seniorityAllowanceVnd: String?
    let seniorityAllowanceConditions: String?
    let eyesightAllowanceVnd: String?
    let eyesightAllowanceConditions: String?
    let otherAllowanceText: String?
    let averageIncomeMinVnd: String?
    let averageIncomeMaxVnd: String?
    let salaryPaymentSchedule: String?
    let salaryAdvanceAvailable: Bool
    let salaryAdvanceAmountVnd: String?
    let salaryAdvanceSchedule: String?
    let weeklySalaryAvailable: Bool
    let weeklySalaryPaymentSchedule: String?
    let dayShift8hVnd: String?
    let dayShift11hVnd: String?
    let nightShift8hVnd: String?
    let nightShift11hVnd: String?
    let sundayDay11hVnd: String?
    let sundayNight11hVnd: String?
    let holidayDay11hVnd: String?
    let holidayNight11hVnd: String?
    let ppeProvided: Bool
    let ppeDetails: String?
    let otherBenefits: String?
}

struct PublicJobDocuments: Equatable {
    let requireOriginalCccdAndCopy: Bool
    let requireCertifiedResume: Bool
    let requireHealthCertificateWithin6Months: Bool
    let requirePhoto3x4: Bool
    let requireDegreeOrCertificate: Bool
    let requireSocialInsuranceBook: Bool
    let requireOtherDocuments: Bool
    let otherDocumentsText: String?
}

struct PublicJobItem: Equatable, Identifiable {
    let id: String
    let briefId: String
    let publicSlug: String
    let version: Int
    let publishedAt: String
    let updatedAt: String
    let location: PublicJobLocation
    let general: PublicJobGeneral
    let candidate: PublicJobCandidate
    let compensation: PublicJobCompensation
    let documents: PublicJobDocuments
    let contactPhone: String?
    let contactName: String?
    let contactRole: String?

    init(
        id: String,
        briefId: String,
        publicSlug: String,
        version: Int,
        publishedAt: String,
        updatedAt: String,
        location: PublicJobLocation,
        general: PublicJobGeneral,
        candidate: PublicJobCandidate,
        compensation: PublicJobCompensation,
        documents: PublicJobDocuments,
        contactPhone: String? = nil,
        contactName: String? = nil,
        contactRole: String? = nil
    ) {
        self.id = id
        self.briefId = briefId
        self.publicSlug = publicSlug
        self.version = version
        self.publishedAt = publishedAt
        self.updatedAt = updatedAt
        self.location = location
        self.general = general
        self.candidate = candidate
        self.compensation = compensation
        self.documents = documents
        self.contactPhone = contactPhone
        self.contactName = contactName
        self.contactRole = contactRole
    }

    var contactDisplayLabel: String {
        let cleanName = contactName?.nilIfEmpty
        switch contactRole?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "PROJECT_MANAGER":
            return cleanName.map { "QLDA · \($0)" } ?? "QLDA"
        case "POSTER":
            return cleanName ?? "Người đăng tin"
        default:
            return cleanName ?? "Liên hệ"
        }
    }

    var contactTelUrl: URL? {
        guard let phone = contactPhone?.nilIfEmpty else { return nil }
        let digits = PublicJobsContract.dialableDigits(phone)
        let digitCount = digits.filter(\.isNumber).count
        guard digitCount >= 6 else { return nil }
        return URL(string: "tel:\(digits)")
    }

    var incomeRangeDisplay: String? {
        PublicJobsContract.formatIncomeRange(
            minVnd: compensation.averageIncomeMinVnd,
            maxVnd: compensation.averageIncomeMaxVnd
        )
    }

    var baseSalaryDisplay: String? {
        PublicJobsContract.formatVnd(compensation.baseSalaryVnd)
    }

    var shiftPatternDisplay: String {
        PublicJobsContract.shiftPatternLabels[general.shiftPattern] ?? "Khác"
    }

    var laborTypesDisplay: String {
        general.laborTypes.map(\.displayName).joined(separator: " · ")
    }

    var genderDisplay: String {
        candidate.genderLabel.nilIfEmpty
            ?? PublicJobsContract.genderRequirementLabels[candidate.genderRequirement]
            ?? "Nam/Nữ"
    }

    var ageRangeDisplay: String? {
        PublicJobsContract.formatAgeRange(ageMin: candidate.ageMin, ageMax: candidate.ageMax)
    }

    var educationDisplay: String {
        PublicJobsContract.educationRequirementLabels[candidate.educationRequirement] ?? "Không yêu cầu"
    }

    var environmentDisplay: String? {
        let labels = general.environmentTypes.compactMap { PublicJobsContract.environmentTypeLabels[$0] ?? $0.nilIfEmpty }
        return labels.isEmpty ? nil : labels.joined(separator: ", ")
    }

    var workPosturesDisplay: String? {
        let labels = general.workPostures.compactMap { PublicJobsContract.workPostureLabels[$0] ?? $0.nilIfEmpty }
        return labels.isEmpty ? nil : labels.joined(separator: ", ")
    }

    /// Shift rates table entries; empty when all 8 shift-rate fields are nil/blank so UI can hide the entire section.
    var nonEmptyShiftRateRows: [(label: String, value: String)] {
        let pairs: [(String, String?)] = [
            ("Ca ngày 8h", compensation.dayShift8hVnd),
            ("Ca ngày 11h", compensation.dayShift11hVnd),
            ("Ca đêm 8h", compensation.nightShift8hVnd),
            ("Ca đêm 11h", compensation.nightShift11hVnd),
            ("Chủ nhật ngày 11h", compensation.sundayDay11hVnd),
            ("Chủ nhật đêm 11h", compensation.sundayNight11hVnd),
            ("Ngày lễ ngày 11h", compensation.holidayDay11hVnd),
            ("Ngày lễ đêm 11h", compensation.holidayNight11hVnd)
        ]
        return pairs.compactMap { label, vnd in
            guard let formatted = PublicJobsContract.formatVnd(vnd) else { return nil }
            return (label, formatted)
        }
    }
}

struct PublicJobsPagination: Equatable {
    let page: Int
    let pageSize: Int
    let totalCount: Int
    let totalPages: Int
}

struct PublicJobProvinceFacet: Equatable, Identifiable {
    let provinceCode: String
    let displayName: String
    let jobCount: Int
    var id: String { provinceCode }
}

struct PublicJobIndustrialParkFacet: Equatable, Identifiable {
    let industrialParkCode: String
    let provinceCode: String
    let displayName: String
    let jobCount: Int
    var id: String { industrialParkCode }
}

struct PublicJobLaborTypeFacet: Equatable, Identifiable {
    let laborTypeKey: String
    let displayName: String
    let jobCount: Int
    var id: String { laborTypeKey }
}

struct PublicJobsFacets: Equatable {
    let totalPublishedCount: Int
    let provinces: [PublicJobProvinceFacet]
    let industrialParks: [PublicJobIndustrialParkFacet]
    let laborTypes: [PublicJobLaborTypeFacet]
}

struct PublicJobsListResult: Equatable {
    let items: [PublicJobItem]
    let pagination: PublicJobsPagination
    let facets: PublicJobsFacets
}

struct PublicJobDetailResult: Equatable {
    let matchStatus: String
    let canonicalSlug: String
    let item: PublicJobItem
    let relatedItems: [PublicJobItem]
}

struct QuickApplySubmitResult: Equatable {
    let status: String
    let applicationId: String
    let submittedAt: String
    let idempotentReplay: Bool
}

struct HrpCompanyHotline: Equatable, Identifiable {
    let display: String
    let digits: String
    let telUri: String
    var id: String { digits }
}

struct HrpCompanyAboutSection: Equatable, Identifiable {
    let title: String
    let paragraphs: [String]
    var id: String { title }
}

struct HrpCompanyProfile: Equatable {
    let legalName: String
    let englishName: String
    let brandName: String
    let taxCode: String
    let tagline: String
    let address: String
    let hotlines: [HrpCompanyHotline]
    let email: String
    let emailMailtoUri: String
    let website: String
    let zaloOaLabel: String
    let zaloOaUrl: String
    let facebookFanpageLabel: String
    let facebookFanpageUrl: String
    let mapExternalUrl: String
    let services: [String]
    let aboutSections: [HrpCompanyAboutSection]
}

enum HrpCompanyProfileData {
    static let bodHotlineDisplay = "0366 060 116"
    static let bodHotlineDigits = "0366060116"
    static let bodHotlineTel = "tel:0366060116"

    static let profile = HrpCompanyProfile(
        legalName: "CÔNG TY TNHH HRP VIỆT NAM",
        englishName: "HRP VIET NAM COMPANY LIMITED",
        brandName: "HRP Việt Nam",
        taxCode: "2500754513",
        tagline: "Connecting for Success.",
        address: "Khu đất DV Tân Ngọc, Thống Nhất, Bắc Kế, Xã Bình Tuyền, Tỉnh Phú Thọ, Việt Nam",
        hotlines: [
            HrpCompanyHotline(display: "0211 2216999", digits: "02112216999", telUri: "tel:02112216999"),
            HrpCompanyHotline(display: bodHotlineDisplay, digits: bodHotlineDigits, telUri: bodHotlineTel)
        ],
        email: "nhanluchrp@gmail.com",
        emailMailtoUri: "mailto:nhanluchrp@gmail.com",
        website: "https://hrpartner.vn",
        zaloOaLabel: "Zalo OA HRPartner",
        zaloOaUrl: "https://zalo.me/513711630796103098",
        facebookFanpageLabel: "Fanpage Facebook",
        facebookFanpageUrl: "https://www.facebook.com/profile.php?id=61592484350338",
        mapExternalUrl: "https://www.google.com/maps?q=21.314035,105.680883",
        services: [
            "Cung ứng và cho thuê lại lao động thời vụ ngắn hạn, dài hạn",
            "Dịch vụ gia công và kiểm tra, phân loại linh kiện điện tử",
            "Dịch vụ giới thiệu lao động, việc làm",
            "Dịch vụ bốc xếp hàng hóa",
            "Dịch vụ đóng gói hàng hóa"
        ],
        aboutSections: [
            HrpCompanyAboutSection(
                title: "HRP Việt Nam – Kết nối doanh nghiệp và người lao động",
                paragraphs: [
                    "Công ty TNHH HRP Việt Nam hoạt động trong lĩnh vực cung ứng, tuyển dụng, đào tạo và quản lý nhân sự. Với đội ngũ giàu kinh nghiệm cùng mạng lưới cộng tác viên tại nhiều tỉnh thành, HRP hướng tới việc đáp ứng nhanh chóng nhu cầu nhân lực, cung cấp đúng người, đúng việc và đồng hành lâu dài cùng doanh nghiệp cũng như người lao động.",
                    "HRP cung cấp các giải pháp nhân sự từ lao động thời vụ, ngắn hạn và dài hạn đến tuyển dụng, đào tạo, thuê ngoài, quản lý và điều phối nhân lực tại nhà máy, công trường, kho bãi. Mỗi nhu cầu tuyển dụng được theo sát từ khâu tìm kiếm, sàng lọc đến hỗ trợ người lao động tiếp cận công việc phù hợp.",
                    "Hoạt động của HRP được xây dựng trên các giá trị tận tâm, đạo đức, tôn trọng và tuân thủ. Công ty cam kết minh bạch, tuân thủ pháp luật lao động, chú trọng an toàn và bảo đảm quyền lợi chính đáng của người lao động."
                ]
            ),
            HrpCompanyAboutSection(
                title: "Sàn Việc Làm Miền Bắc",
                paragraphs: [
                    "Sàn Việc Làm Miền Bắc là nền tảng kết nối tuyển dụng của HRP, giúp người lao động dễ dàng tìm kiếm các cơ hội việc làm rõ ràng, phù hợp tại khu vực phía Bắc. Thông tin tuyển dụng được trình bày trực quan, hỗ trợ người tìm việc xem chi tiết và gửi đơn ứng tuyển thuận tiện.",
                    "Đối với doanh nghiệp, nền tảng giúp công bố nhu cầu tuyển dụng, tiếp cận ứng viên và phối hợp với HRP trong quá trình tuyển chọn nhân sự. Đây là cầu nối số giữa doanh nghiệp, HRP và người lao động, hướng tới một thị trường tuyển dụng minh bạch, nhanh chóng và bền vững.",
                    "HRP Việt Nam không chỉ cung cấp nhân lực mà còn mong muốn trở thành người bạn đồng hành tin cậy, giúp doanh nghiệp ổn định sản xuất và giúp người lao động tìm được công việc phù hợp."
                ]
            )
        ]
    )
}

enum PublicJobsContract {
    static let schemaVersion = 1
    static let defaultPageSize = 12
    static let maxPageSize = 50
    static let maxQueryLength = 120
    static let maxSlugLength = 120
    static let maxRelatedItems = 3

    static let sortUpdatedDesc = "updated_desc"
    static let sortPublishedDesc = "published_desc"

    static let errorContractInvalid = "Dữ liệu từ cổng việc làm công khai không đúng định dạng hợp lệ."
    static let errorPublicJobsUnavailable = "Cổng việc làm công khai tạm thời không khả dụng. Vui lòng thử lại sau."

    static let environmentTypeLabels: [String: String] = [
        "CLEAN_ROOM": "Phòng sạch",
        "NORMAL_ROOM": "Phòng thường",
        "SEMI_CLEAN_ROOM": "Phòng bán sạch"
    ]

    static let workPostureLabels: [String: String] = [
        "STANDING": "Đứng",
        "SITTING": "Ngồi"
    ]

    static let shiftPatternLabels: [String: String] = [
        "DAY_ONLY": "Chuyên ngày",
        "TWO_SHIFTS": "Hai ca",
        "THREE_SHIFTS": "Ba ca",
        "OTHER": "Khác"
    ]

    static let genderRequirementLabels: [String: String] = [
        "FEMALE": "Nữ",
        "MALE": "Nam",
        "ANY": "Nam/Nữ"
    ]

    static let educationRequirementLabels: [String: String] = [
        "SECONDARY": "THCS (Cấp 2)",
        "HIGH_SCHOOL": "THPT (Cấp 3)",
        "NONE": "Không yêu cầu"
    ]

    static let forbiddenInternalKeys: Set<String> = [
        "manager_name", "manager_phone", "project", "project_id",
        "industrial_park_id", "province_id", "created_by_app_user_id",
        "created_by_display_name", "updated_by_app_user_id", "updated_by_display_name",
        "withdrawn_by_app_user_id", "withdrawn_by_display_name", "withdrawn_at",
        "allowed_actions", "can_edit", "can_withdraw"
    ]

    private static let slugRegex = try! NSRegularExpression(pattern: "^[a-z0-9]+(?:-[a-z0-9]+)*$")
    private static let idempotencyRegex = try! NSRegularExpression(pattern: "^[A-Za-z0-9._:-]{16,128}$")
    private static let vndRegex = try! NSRegularExpression(pattern: "^(0|[1-9][0-9]*)$")
    private static let vn84Regex = try! NSRegularExpression(pattern: "^84[0-9]{8,10}$")
    private static let vnLocalRegex = try! NSRegularExpression(pattern: "^0[0-9]{9,10}$")

    private static let vnNumberFormatter: NumberFormatter = {
        let nf = NumberFormatter()
        nf.locale = Locale(identifier: "vi_VN")
        nf.numberStyle = .decimal
        nf.groupingSeparator = "."
        return nf
    }()

    static func newIdempotencyKey() -> String {
        UUID().uuidString.lowercased()
    }

    static func isValidJobSlug(_ slug: String) -> Bool {
        let clean = slug.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= maxSlugLength else { return false }
        let range = NSRange(location: 0, length: clean.utf16.count)
        return slugRegex.firstMatch(in: clean, range: range) != nil
    }

    static func isValidIdempotencyKey(_ key: String) -> Bool {
        let range = NSRange(location: 0, length: key.utf16.count)
        return idempotencyRegex.firstMatch(in: key, range: range) != nil
    }

    static func normalizeApplicantName(_ raw: String) -> String? {
        if raw.range(of: "[\\x00-\\x1F\\x7F]", options: .regularExpression) != nil {
            return nil
        }
        let collapsed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " {2,}", with: " ", options: .regularExpression)
        guard (2...120).contains(collapsed.count) else { return nil }
        return collapsed
    }

    static func normalizeVietnamPhone(_ raw: String) -> String? {
        if raw.range(of: "[\\x00-\\x1F\\x7F]", options: .regularExpression) != nil {
            return nil
        }
        let compact = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "[\\s.-]+", with: "", options: .regularExpression)
        let normalized: String
        if compact.hasPrefix("+84") {
            normalized = "0" + compact.dropFirst(3)
        } else if vn84Regex.firstMatch(in: compact, range: NSRange(location: 0, length: compact.utf16.count)) != nil {
            normalized = "0" + compact.dropFirst(2)
        } else {
            normalized = compact
        }
        let range = NSRange(location: 0, length: normalized.utf16.count)
        guard vnLocalRegex.firstMatch(in: normalized, range: range) != nil else { return nil }
        return normalized
    }

    static func formatVnd(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        let range = NSRange(location: 0, length: trimmed.utf16.count)
        guard vndRegex.firstMatch(in: trimmed, range: range) != nil else { return nil }
        if trimmed == "0" { return "0 đ" }
        if let decimal = Decimal(string: trimmed) {
            let formatted = vnNumberFormatter.string(from: decimal as NSDecimalNumber) ?? trimmed
            return "\(formatted) đ"
        }
        return "\(trimmed) đ"
    }

    static func formatIncomeRange(minVnd: String?, maxVnd: String?) -> String? {
        let minText = formatVnd(minVnd)
        let maxText = formatVnd(maxVnd)
        switch (minText, maxText) {
        case let (.some(a), .some(b)):
            return a == b ? a : "\(a) – \(b)"
        case let (.some(a), .none):
            return "Từ \(a)"
        case let (.none, .some(b)):
            return "Đến \(b)"
        case (.none, .none):
            return nil
        }
    }

    static func formatAgeRange(ageMin: Int?, ageMax: Int?) -> String? {
        let validMin = ageMin.flatMap { (15...70).contains($0) ? $0 : nil }
        let validMax = ageMax.flatMap { (15...70).contains($0) ? $0 : nil }
        switch (validMin, validMax) {
        case let (.some(a), .some(b)):
            return a == b ? "\(a) tuổi" : "\(a) – \(b) tuổi"
        case let (.some(a), .none):
            return "Từ \(a) tuổi"
        case let (.none, .some(b)):
            return "Đến \(b) tuổi"
        case (.none, .none):
            return nil
        }
    }

    static func formatHeadcount(_ count: Int?) -> String? {
        guard let count, count >= 0 else { return nil }
        let formatted = vnNumberFormatter.string(from: NSNumber(value: count)) ?? "\(count)"
        return "\(formatted) người"
    }

    private static let phoneDisplaySeparators: Set<Character> = Set(" -.()\u{00A0}")

    static func dialableDigits(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasLeadingPlus = trimmed.hasPrefix("+")
        let body = hasLeadingPlus ? trimmed.dropFirst() : trimmed[...]
        var digits = ""
        for ch in body {
            if ch.isASCII && ch.isNumber {
                digits.append(ch)
            } else if !phoneDisplaySeparators.contains(ch) {
                return ""
            }
        }
        guard !digits.isEmpty else { return "" }
        return hasLeadingPlus ? "+\(digits)" : digits
    }

    static func buildListPath(_ query: PublicJobsQuery) -> String {
        var comps = URLComponents()
        comps.path = "/api/public/jobs"
        var items: [URLQueryItem] = [
            URLQueryItem(name: "page", value: "\(max(1, query.page))"),
            URLQueryItem(name: "page_size", value: "\(min(max(1, query.pageSize), maxPageSize))"),
            URLQueryItem(name: "sort", value: query.sort == sortPublishedDesc ? sortPublishedDesc : sortUpdatedDesc),
            URLQueryItem(name: "include_contact", value: "true")
        ]
        if let q = query.q?.nilIfEmpty {
            items.append(URLQueryItem(name: "q", value: String(q.prefix(maxQueryLength))))
        }
        if let p = query.provinceCode?.nilIfEmpty {
            items.append(URLQueryItem(name: "province_code", value: p))
        }
        if let ip = query.industrialParkCode?.nilIfEmpty {
            items.append(URLQueryItem(name: "industrial_park_code", value: ip))
        }
        if let lt = query.laborTypeKey?.nilIfEmpty {
            items.append(URLQueryItem(name: "labor_type_key", value: lt))
        }
        if let sp = query.shiftPattern?.nilIfEmpty {
            items.append(URLQueryItem(name: "shift_pattern", value: sp))
        }
        if let gr = query.genderRequirement?.nilIfEmpty {
            items.append(URLQueryItem(name: "gender_requirement", value: gr))
        }
        if query.salaryAdvanceAvailable {
            items.append(URLQueryItem(name: "salary_advance_available", value: "true"))
        }
        comps.queryItems = items
        return comps.string ?? "/api/public/jobs?include_contact=true"
    }

    static func buildDetailPath(slug: String) -> String {
        let cleanSlug = slug.trimmingCharacters(in: .whitespacesAndNewlines)
        var comps = URLComponents()
        comps.path = "/api/public/jobs/\(cleanSlug)"
        comps.queryItems = [URLQueryItem(name: "include_contact", value: "true")]
        return comps.string ?? "/api/public/jobs/\(cleanSlug)?include_contact=true"
    }

    private static let campaignIdRegex = try! NSRegularExpression(
        pattern: "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"
    )

    static func sanitizeCampaignId(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        let range = NSRange(location: 0, length: trimmed.utf16.count)
        guard campaignIdRegex.firstMatch(in: trimmed, range: range) != nil else { return nil }
        return trimmed.lowercased()
    }

    static func buildQuickApplyPayload(
        applicantName: String,
        applicantPhone: String,
        idempotencyKey: String,
        refCode: String? = nil,
        campaignId: String? = nil
    ) throws -> [String: Any] {
        guard let name = normalizeApplicantName(applicantName) else {
            throw PortalApiError(
                statusCode: 422,
                backendCode: "APPLICATION_VALIDATION_FAILED",
                field: "applicant_name",
                message: "Họ và tên phải từ 2 đến 120 ký tự và không chứa ký tự điều khiển."
            )
        }
        guard let phone = normalizeVietnamPhone(applicantPhone) else {
            throw PortalApiError(
                statusCode: 422,
                backendCode: "APPLICATION_VALIDATION_FAILED",
                field: "applicant_phone",
                message: "Số điện thoại Việt Nam chưa hợp lệ (VD: 0912345678 hoặc +84912345678)."
            )
        }
        guard isValidIdempotencyKey(idempotencyKey) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "INVALID_IDEMPOTENCY_KEY",
                message: "Mã phiên gửi đơn ứng tuyển không hợp lệ. Vui lòng thử lại."
            )
        }
        var payload: [String: Any] = [
            "applicant_name": name,
            "applicant_phone": phone,
            "idempotency_key": idempotencyKey
        ]
        if let cleanRef = refCode?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
            payload["ref_code"] = cleanRef.uppercased()
        }
        if let cleanCampaignId = sanitizeCampaignId(campaignId) {
            payload["campaign_id"] = cleanCampaignId
        }
        return payload
    }

    static func buildWorkerProfileApplyPayload(
        supplementalPhone: String?,
        idempotencyKey: String,
        refCode: String? = nil,
        campaignId: String? = nil
    ) throws -> [String: Any] {
        guard isValidIdempotencyKey(idempotencyKey) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "INVALID_IDEMPOTENCY_KEY",
                message: "Mã phiên gửi đơn ứng tuyển không hợp lệ. Vui lòng thử lại."
            )
        }
        var payload: [String: Any] = [
            "use_worker_profile": true,
            "idempotency_key": idempotencyKey
        ]
        if let rawPhone = supplementalPhone?.nilIfEmpty {
            guard let normalized = normalizeVietnamPhone(rawPhone) else {
                throw PortalApiError(
                    statusCode: 422,
                    backendCode: "APPLICATION_VALIDATION_FAILED",
                    field: "applicant_phone",
                    message: "Số điện thoại Việt Nam chưa hợp lệ (VD: 0912345678 hoặc +84912345678)."
                )
            }
            payload["applicant_phone"] = normalized
        }
        if let cleanRef = refCode?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
            payload["ref_code"] = cleanRef.uppercased()
        }
        if let cleanCampaignId = sanitizeCampaignId(campaignId) {
            payload["campaign_id"] = cleanCampaignId
        }
        return payload
    }

    static func parseListEnvelope(_ root: [String: Any]) throws -> PublicJobsListResult {
        try rejectForbiddenKeys(in: root)
        guard (root["schema_version"] as? Int) == schemaVersion,
              let data = root["data"] as? [String: Any] else {
            throw PortalApiError(statusCode: 200, backendCode: "PUBLIC_JOBS_CONTRACT_INVALID", message: errorContractInvalid)
        }
        guard let rawItems = data["items"] as? [[String: Any]],
              let pgObj = data["pagination"] as? [String: Any],
              let facetsObj = data["facets"] as? [String: Any] else {
            throw PortalApiError(statusCode: 200, backendCode: "PUBLIC_JOBS_CONTRACT_INVALID", message: errorContractInvalid)
        }
        let pagination = PublicJobsPagination(
            page: max(1, (pgObj["page"] as? Int) ?? 1),
            pageSize: max(1, (pgObj["page_size"] as? Int) ?? defaultPageSize),
            totalCount: max(0, (pgObj["total_count"] as? Int) ?? rawItems.count),
            totalPages: max(0, (pgObj["total_pages"] as? Int) ?? 1)
        )
        let items = try rawItems.map { try parseJobItem($0) }
        let facets = try parseFacets(facetsObj)
        return PublicJobsListResult(items: items, pagination: pagination, facets: facets)
    }

    static func parseDetailEnvelope(_ root: [String: Any]) throws -> PublicJobDetailResult {
        try rejectForbiddenKeys(in: root)
        guard (root["schema_version"] as? Int) == schemaVersion,
              let data = root["data"] as? [String: Any],
              let matchStatus = (data["match_status"] as? String)?.nilIfEmpty,
              let canonicalSlug = (data["canonical_slug"] as? String)?.nilIfEmpty,
              let itemObj = data["item"] as? [String: Any],
              let rawRelated = data["related_items"] as? [[String: Any]] else {
            throw PortalApiError(statusCode: 200, backendCode: "PUBLIC_JOBS_CONTRACT_INVALID", message: errorContractInvalid)
        }
        let item = try parseJobItem(itemObj)
        let related = try rawRelated.prefix(maxRelatedItems).map { try parseJobItem($0) }
        return PublicJobDetailResult(
            matchStatus: matchStatus,
            canonicalSlug: canonicalSlug,
            item: item,
            relatedItems: related
        )
    }

    static func parseQuickApplyEnvelope(_ root: [String: Any]) throws -> QuickApplySubmitResult {
        try rejectForbiddenKeys(in: root)
        guard (root["schema_version"] as? Int) == schemaVersion,
              let data = root["data"] as? [String: Any],
              let status = (data["status"] as? String)?.nilIfEmpty,
              status == "ACCEPTED",
              let applicationId = (data["application_id"] as? String)?.nilIfEmpty,
              let submittedAt = (data["submitted_at"] as? String)?.nilIfEmpty,
              let idempotentReplay = data["idempotent_replay"] as? Bool else {
            throw PortalApiError(statusCode: 200, backendCode: "PUBLIC_JOBS_CONTRACT_INVALID", message: errorContractInvalid)
        }
        return QuickApplySubmitResult(
            status: status,
            applicationId: applicationId,
            submittedAt: submittedAt,
            idempotentReplay: idempotentReplay
        )
    }

    static func parseJobItem(_ obj: [String: Any]) throws -> PublicJobItem {
        try rejectForbiddenKeys(in: obj)
        guard let id = (obj["id"] as? String)?.nilIfEmpty,
              let briefId = (obj["brief_id"] as? String)?.nilIfEmpty,
              let slug = (obj["public_slug"] as? String)?.nilIfEmpty,
              let version = obj["version"] as? Int,
              let publishedAt = (obj["published_at"] as? String)?.nilIfEmpty,
              let updatedAt = (obj["updated_at"] as? String)?.nilIfEmpty,
              let locObj = obj["location"] as? [String: Any],
              let genObj = obj["general"] as? [String: Any],
              let candObj = obj["candidate"] as? [String: Any],
              let compObj = obj["compensation"] as? [String: Any],
              let docsObj = obj["documents"] as? [String: Any] else {
            throw PortalApiError(statusCode: 200, backendCode: "PUBLIC_JOBS_CONTRACT_INVALID", message: errorContractInvalid)
        }
        let location = PublicJobLocation(
            provinceCode: (locObj["province_code"] as? String)?.nilIfEmpty ?? "",
            provinceName: (locObj["province_name"] as? String)?.nilIfEmpty ?? "",
            industrialParkCode: (locObj["industrial_park_code"] as? String)?.nilIfEmpty ?? "",
            industrialParkName: (locObj["industrial_park_name"] as? String)?.nilIfEmpty ?? ""
        )
        let rawLaborTypes = (genObj["labor_types"] as? [[String: Any]]) ?? []
        let laborTypes = rawLaborTypes.compactMap { lt -> PublicJobLaborTypeSummary? in
            guard let k = (lt["labor_type_key"] as? String)?.nilIfEmpty,
                  let name = (lt["display_name"] as? String)?.nilIfEmpty else { return nil }
            return PublicJobLaborTypeSummary(laborTypeKey: k, displayName: name)
        }
        let general = PublicJobGeneral(
            customerName: (genObj["customer_name"] as? String)?.nilIfEmpty ?? "",
            investmentOrigin: (genObj["investment_origin"] as? String)?.nilIfEmpty,
            manufacturingIndustry: (genObj["manufacturing_industry"] as? String)?.nilIfEmpty,
            jobDescription: (genObj["job_description"] as? String)?.nilIfEmpty ?? "",
            environmentTypes: (genObj["environment_types"] as? [String]) ?? [],
            workPostures: (genObj["work_postures"] as? [String]) ?? [],
            shiftPattern: (genObj["shift_pattern"] as? String)?.nilIfEmpty ?? "OTHER",
            shiftDetails: (genObj["shift_details"] as? String)?.nilIfEmpty,
            laborTypes: laborTypes,
            supplyScheduleText: (genObj["supply_schedule_text"] as? String)?.nilIfEmpty,
            expectedHeadcount: genObj["expected_headcount"] as? Int
        )
        let candidate = PublicJobCandidate(
            ageMin: candObj["age_min"] as? Int,
            ageMax: candObj["age_max"] as? Int,
            genderRequirement: (candObj["gender_requirement"] as? String)?.nilIfEmpty ?? "ANY",
            genderLabel: (candObj["gender_label"] as? String)?.nilIfEmpty ?? "",
            educationRequirement: (candObj["education_requirement"] as? String)?.nilIfEmpty ?? "NONE",
            experienceRequired: (candObj["experience_required"] as? Bool) ?? false,
            experienceDetails: (candObj["experience_details"] as? String)?.nilIfEmpty,
            acceptFormerCustomerWorkers: (candObj["accept_former_customer_workers"] as? Bool) ?? false,
            entryAssessmentText: (candObj["entry_assessment_text"] as? String)?.nilIfEmpty,
            otherRequirementsText: (candObj["other_requirements_text"] as? String)?.nilIfEmpty
        )
        let compensation = PublicJobCompensation(
            baseSalaryVnd: vndString(compObj["base_salary_vnd"]),
            baseSalaryConditions: (compObj["base_salary_conditions"] as? String)?.nilIfEmpty,
            attendanceBonusVnd: vndString(compObj["attendance_bonus_vnd"]),
            attendanceBonusConditions: (compObj["attendance_bonus_conditions"] as? String)?.nilIfEmpty,
            livingAllowanceVnd: vndString(compObj["living_allowance_vnd"]),
            livingAllowanceConditions: (compObj["living_allowance_conditions"] as? String)?.nilIfEmpty,
            seniorityAllowanceVnd: vndString(compObj["seniority_allowance_vnd"]),
            seniorityAllowanceConditions: (compObj["seniority_allowance_conditions"] as? String)?.nilIfEmpty,
            eyesightAllowanceVnd: vndString(compObj["eyesight_allowance_vnd"]),
            eyesightAllowanceConditions: (compObj["eyesight_allowance_conditions"] as? String)?.nilIfEmpty,
            otherAllowanceText: (compObj["other_allowance_text"] as? String)?.nilIfEmpty,
            averageIncomeMinVnd: vndString(compObj["average_income_min_vnd"]),
            averageIncomeMaxVnd: vndString(compObj["average_income_max_vnd"]),
            salaryPaymentSchedule: (compObj["salary_payment_schedule"] as? String)?.nilIfEmpty,
            salaryAdvanceAvailable: (compObj["salary_advance_available"] as? Bool) ?? false,
            salaryAdvanceAmountVnd: vndString(compObj["salary_advance_amount_vnd"]),
            salaryAdvanceSchedule: (compObj["salary_advance_schedule"] as? String)?.nilIfEmpty,
            weeklySalaryAvailable: (compObj["weekly_salary_available"] as? Bool) ?? false,
            weeklySalaryPaymentSchedule: (compObj["weekly_salary_payment_schedule"] as? String)?.nilIfEmpty,
            dayShift8hVnd: vndString(compObj["day_shift_8h_vnd"]),
            dayShift11hVnd: vndString(compObj["day_shift_11h_vnd"]),
            nightShift8hVnd: vndString(compObj["night_shift_8h_vnd"]),
            nightShift11hVnd: vndString(compObj["night_shift_11h_vnd"]),
            sundayDay11hVnd: vndString(compObj["sunday_day_11h_vnd"]),
            sundayNight11hVnd: vndString(compObj["sunday_night_11h_vnd"]),
            holidayDay11hVnd: vndString(compObj["holiday_day_11h_vnd"]),
            holidayNight11hVnd: vndString(compObj["holiday_night_11h_vnd"]),
            ppeProvided: (compObj["ppe_provided"] as? Bool) ?? false,
            ppeDetails: (compObj["ppe_details"] as? String)?.nilIfEmpty,
            otherBenefits: (compObj["other_benefits"] as? String)?.nilIfEmpty
        )
        let documents = PublicJobDocuments(
            requireOriginalCccdAndCopy: (docsObj["require_original_cccd_and_copy"] as? Bool) ?? false,
            requireCertifiedResume: (docsObj["require_certified_resume"] as? Bool) ?? false,
            requireHealthCertificateWithin6Months: (docsObj["require_health_certificate_within_6_months"] as? Bool) ?? false,
            requirePhoto3x4: (docsObj["require_photo_3x4"] as? Bool) ?? false,
            requireDegreeOrCertificate: (docsObj["require_degree_or_certificate"] as? Bool) ?? false,
            requireSocialInsuranceBook: (docsObj["require_social_insurance_book"] as? Bool) ?? false,
            requireOtherDocuments: (docsObj["require_other_documents"] as? Bool) ?? false,
            otherDocumentsText: (docsObj["other_documents_text"] as? String)?.nilIfEmpty
        )
        return PublicJobItem(
            id: id,
            briefId: briefId,
            publicSlug: slug,
            version: version,
            publishedAt: publishedAt,
            updatedAt: updatedAt,
            location: location,
            general: general,
            candidate: candidate,
            compensation: compensation,
            documents: documents,
            contactPhone: (obj["contact_phone"] as? String)?.nilIfEmpty,
            contactName: (obj["contact_name"] as? String)?.nilIfEmpty,
            contactRole: (obj["contact_role"] as? String)?.nilIfEmpty?.uppercased()
        )
    }

    private static func parseFacets(_ obj: [String: Any]) throws -> PublicJobsFacets {
        let totalPublished = (obj["total_published_count"] as? Int) ?? 0
        let provinces = ((obj["provinces"] as? [[String: Any]]) ?? []).compactMap { p -> PublicJobProvinceFacet? in
            guard let code = (p["province_code"] as? String)?.nilIfEmpty,
                  let name = (p["display_name"] as? String)?.nilIfEmpty else { return nil }
            return PublicJobProvinceFacet(provinceCode: code, displayName: name, jobCount: (p["job_count"] as? Int) ?? 0)
        }
        let parks = ((obj["industrial_parks"] as? [[String: Any]]) ?? []).compactMap { p -> PublicJobIndustrialParkFacet? in
            guard let code = (p["industrial_park_code"] as? String)?.nilIfEmpty,
                  let prov = (p["province_code"] as? String)?.nilIfEmpty,
                  let name = (p["display_name"] as? String)?.nilIfEmpty else { return nil }
            return PublicJobIndustrialParkFacet(
                industrialParkCode: code,
                provinceCode: prov,
                displayName: name,
                jobCount: (p["job_count"] as? Int) ?? 0
            )
        }
        let laborTypes = ((obj["labor_types"] as? [[String: Any]]) ?? []).compactMap { lt -> PublicJobLaborTypeFacet? in
            guard let key = (lt["labor_type_key"] as? String)?.nilIfEmpty,
                  let name = (lt["display_name"] as? String)?.nilIfEmpty else { return nil }
            return PublicJobLaborTypeFacet(laborTypeKey: key, displayName: name, jobCount: (lt["job_count"] as? Int) ?? 0)
        }
        return PublicJobsFacets(
            totalPublishedCount: totalPublished,
            provinces: provinces,
            industrialParks: parks,
            laborTypes: laborTypes
        )
    }

    private static func vndString(_ value: Any?) -> String? {
        if let s = value as? String { return s.nilIfEmpty }
        if let n = value as? Int { return "\(n)" }
        return nil
    }

    private static func rejectForbiddenKeys(in value: Any) throws {
        if let obj = value as? [String: Any] {
            for (key, nested) in obj {
                if forbiddenInternalKeys.contains(key) {
                    throw PortalApiError(
                        statusCode: 200,
                        backendCode: "PUBLIC_JOBS_FORBIDDEN_FIELD",
                        message: errorContractInvalid
                    )
                }
                try rejectForbiddenKeys(in: nested)
            }
        } else if let arr = value as? [Any] {
            for elem in arr {
                try rejectForbiddenKeys(in: elem)
            }
        }
    }
}
