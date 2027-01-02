import Foundation

struct WorkerPortalProfile: Equatable, Decodable {
    let workerAccountId: String
    let workerId: String?
    let workerCode: String?
    let appUserId: String
    let displayName: String
    let cccdMasked: String?
    let cccdLast4: String?
    let accountState: String
    let activatedAt: String?
    let mustChangePassword: Bool
    let passwordChangedAt: String?
    let verifiedEpisodeCount: Int
    let version: Int
    var cccdPlain: String?
    var loginUsername: String?
    var accountOrigin: String?
    var registrationPhone: String?
    var referralCode: String?

    enum CodingKeys: String, CodingKey {
        case workerAccountId = "worker_account_id"
        case workerId = "worker_id"
        case workerCode = "worker_code"
        case appUserId = "app_user_id"
        case displayName = "display_name"
        case cccdMasked = "cccd_masked"
        case cccdLast4 = "cccd_last4"
        case accountState = "account_state"
        case activatedAt = "activated_at"
        case mustChangePassword = "must_change_password"
        case passwordChangedAt = "password_changed_at"
        case verifiedEpisodeCount = "verified_episode_count"
        case version
        case cccdPlain = "cccd"
        case loginUsername = "login_username"
        case accountOrigin = "account_origin"
        case registrationPhone = "registration_phone"
        case referralCode = "referral_code"
    }

    init(
        workerAccountId: String,
        workerId: String? = nil,
        workerCode: String? = nil,
        appUserId: String,
        displayName: String,
        cccdMasked: String? = nil,
        cccdLast4: String? = nil,
        accountState: String,
        activatedAt: String?,
        mustChangePassword: Bool,
        passwordChangedAt: String?,
        verifiedEpisodeCount: Int,
        version: Int,
        cccdPlain: String? = nil,
        loginUsername: String? = nil,
        accountOrigin: String? = nil,
        registrationPhone: String? = nil,
        referralCode: String? = nil
    ) {
        self.workerAccountId = workerAccountId
        self.workerId = workerId
        self.workerCode = workerCode
        self.appUserId = appUserId
        self.displayName = displayName
        self.cccdMasked = cccdMasked?.nilIfEmpty
        self.cccdLast4 = cccdLast4?.nilIfEmpty
        self.accountState = accountState
        self.activatedAt = activatedAt
        self.mustChangePassword = mustChangePassword
        self.passwordChangedAt = passwordChangedAt
        self.verifiedEpisodeCount = verifiedEpisodeCount
        self.version = version
        self.cccdPlain = cccdPlain?.nilIfEmpty
        self.loginUsername = loginUsername?.nilIfEmpty
        self.accountOrigin = accountOrigin?.nilIfEmpty
        self.registrationPhone = registrationPhone?.nilIfEmpty
        self.referralCode = referralCode?.nilIfEmpty
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.workerAccountId = (try container.decodeIfPresent(String.self, forKey: .workerAccountId)) ?? ""
        self.workerId = try container.decodeIfPresent(String.self, forKey: .workerId)?.nilIfEmpty
        self.workerCode = try container.decodeIfPresent(String.self, forKey: .workerCode)?.nilIfEmpty
        self.appUserId = (try container.decodeIfPresent(String.self, forKey: .appUserId)) ?? ""
        self.displayName = ((try container.decodeIfPresent(String.self, forKey: .displayName)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        self.cccdMasked = try container.decodeIfPresent(String.self, forKey: .cccdMasked)?.nilIfEmpty
        self.cccdLast4 = try container.decodeIfPresent(String.self, forKey: .cccdLast4)?.nilIfEmpty
        self.accountState = (try container.decodeIfPresent(String.self, forKey: .accountState))?.nilIfEmpty ?? "ACTIVE"
        self.activatedAt = try container.decodeIfPresent(String.self, forKey: .activatedAt)?.nilIfEmpty
        self.mustChangePassword = (try container.decodeIfPresent(Bool.self, forKey: .mustChangePassword)) ?? false
        self.passwordChangedAt = try container.decodeIfPresent(String.self, forKey: .passwordChangedAt)?.nilIfEmpty
        self.verifiedEpisodeCount = (try container.decodeIfPresent(Int.self, forKey: .verifiedEpisodeCount)) ?? 0
        self.version = (try container.decodeIfPresent(Int.self, forKey: .version)) ?? 1
        self.cccdPlain = try container.decodeIfPresent(String.self, forKey: .cccdPlain)?.nilIfEmpty
        self.loginUsername = try container.decodeIfPresent(String.self, forKey: .loginUsername)?.nilIfEmpty
        self.accountOrigin = try container.decodeIfPresent(String.self, forKey: .accountOrigin)?.nilIfEmpty
        self.registrationPhone = try container.decodeIfPresent(String.self, forKey: .registrationPhone)?.nilIfEmpty
        self.referralCode = try container.decodeIfPresent(String.self, forKey: .referralCode)?.nilIfEmpty
    }

    var cccdDisplay: String {
        cccdPlain?.nilIfEmpty ?? cccdMasked?.nilIfEmpty ?? "Chưa cập nhật"
    }
}

struct WorkerEpisodeSummary: Equatable, Identifiable {
    let entryId: String
    let linkId: String
    let employeeCode: String
    let projectId: String
    let projectName: String
    let firstWorkDate: String
    let laborType: String
    let laborTypeDisplay: String
    let providerType: String
    let employmentStatus: String
    let employmentStatusEffectiveDate: String?
    let leaveDate: String?
    let verifiedAt: String
    let entryVersion: Int
    var id: String { entryId }
}

struct WorkerEpisodesPage: Equatable {
    let workerAccountId: String
    let page: Int
    let pageSize: Int
    let total: Int
    let episodes: [WorkerEpisodeSummary]
}

struct WorkerEpisodeStatusEvent: Equatable, Identifiable {
    let eventId: String
    let status: String
    let effectiveDate: String?
    let leaveDate: String?
    let version: Int
    let appliedAt: String
    var id: String { eventId }
}

struct WorkerEpisodeDetail: Equatable {
    let workerAccountId: String
    let entryId: String
    let employeeCode: String
    let projectId: String
    let projectName: String
    let firstWorkDate: String
    let laborTypeDisplay: String
    let providerType: String
    let recruiterName: String?
    let employmentStatus: String
    let employmentStatusEffectiveDate: String?
    let leaveDate: String?
    let displayName: String
    let gender: String?
    let dateOfBirth: String?
    let cccdMasked: String?
    let addressMasked: String?
    let phoneMasked: String?
    let employmentStatusHistory: [WorkerEpisodeStatusEvent]
}

struct AttendanceProjectLocation: Equatable {
    let address: String?
    let latitude: Double?
    let longitude: Double?
    let radiusMeters: Int
    let confirmedAt: String?
}

struct AttendanceEligibleEpisode: Equatable, Identifiable {
    let entryId: String
    let employeeCode: String
    let firstWorkDate: String
    let projectId: String
    let projectDisplayName: String
    let projectVersion: Int
    let location: AttendanceProjectLocation
    var id: String { entryId }
}

struct AttendanceIneligibleEpisode: Equatable, Identifiable {
    let entryId: String
    let employeeCode: String
    let projectId: String
    let projectDisplayName: String
    let firstWorkDate: String
    let latestStatus: String?
    let reason: String
    var id: String { entryId }
}

struct AttendanceOpenShift: Equatable {
    let eventId: String
    let entryId: String
    let projectId: String
    let currentEntryProjectId: String?
    let projectChangedMidShift: Bool
    let checkoutAllowed: Bool
    let shiftBusinessDate: String
    let recordedAt: String
}

struct AttendanceStaleOpenShift: Equatable {
    let eventId: String
    let entryId: String
    let projectId: String
    let shiftBusinessDate: String
    let recordedAt: String
    let status: String
    let currentEntryProjectId: String?
    let projectChangedMidShift: Bool

    init(
        eventId: String,
        entryId: String,
        projectId: String,
        shiftBusinessDate: String,
        recordedAt: String,
        status: String,
        currentEntryProjectId: String? = nil,
        projectChangedMidShift: Bool = false
    ) {
        self.eventId = eventId
        self.entryId = entryId
        self.projectId = projectId
        self.shiftBusinessDate = shiftBusinessDate
        self.recordedAt = recordedAt
        self.status = status
        self.currentEntryProjectId = currentEntryProjectId
        self.projectChangedMidShift = projectChangedMidShift
    }
}

struct AttendanceGpsPolicy: Equatable {
    let maxRadiusMeters: Int
    let maxAccuracyMeters: Int
    let maxGpsAgeSeconds: Int
}

struct WorkerAttendanceContext: Equatable {
    let workerAccountId: String
    let serverNow: String
    let todayVn: String
    let eligibleEpisodes: [AttendanceEligibleEpisode]
    let selectionRequired: Bool
    let openShift: AttendanceOpenShift?
    let staleOpenShift: AttendanceStaleOpenShift?
    let ineligibleEpisodes: [AttendanceIneligibleEpisode]
    let hMaxHours: Int
    let photoRequired: Bool
    let gpsPolicy: AttendanceGpsPolicy
}

struct WorkerAttendancePunchRequest: Equatable {
    let clientRequestId: String
    let punchType: String
    let latitude: Double
    let longitude: Double
    let accuracyMeters: Double
    let gpsCapturedAtUtc: String
    let entryId: String?
    let pairedCheckinId: String?
    let photoJpegBytes: Data?
}

struct WorkerAttendancePunchResult: Equatable {
    let eventId: String
    let punchType: String
    let recordedAt: String
    let replayed: Bool
}

struct WorkerAttendanceHistoryItem: Equatable, Identifiable {
    let eventId: String
    let checkoutEventId: String?
    let project: String
    let recordedAt: String
    let checkoutAt: String?
    let checkinPhotoState: String
    let checkoutPhotoState: String
    let status: String
    var id: String { eventId }
}

struct WorkerAttendanceHistoryPage: Equatable {
    let items: [WorkerAttendanceHistoryItem]
    let hasMore: Bool
}

enum WorkerFormatters {
    static func formatAccountStateVi(_ rawState: String?) -> String {
        switch rawState?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case nil, "", "ACTIVE":
            return "Đang hoạt động"
        case "PENDING", "PENDING_ACTIVATION":
            return "Chờ kích hoạt"
        case "LOCKED", "SUSPENDED":
            return "Đang tạm khóa"
        case "DISABLED", "INACTIVE":
            return "Ngừng hoạt động"
        default:
            return "Đang hoạt động"
        }
    }

    static func formatEmploymentStatusVi(_ status: String) -> String {
        switch status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "ON": return "Đang làm"
        case "OFF": return "Đã nghỉ"
        default: return "Chờ xác nhận"
        }
    }

    static func formatIneligibleReason(_ ep: AttendanceIneligibleEpisode) -> String {
        switch ep.reason.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "LOCATION_UNCONFIRMED":
            return "Dự án chưa xác nhận tọa độ chấm công"
        case "NOT_STARTED":
            return "Chưa đến ngày bắt đầu (\(AttendanceDateUtils.formatIsoDateVi(ep.firstWorkDate)))"
        case "NOT_ON":
            return "Hồ sơ chưa ở trạng thái đang làm việc"
        case "NOT_SUBMITTED":
            return "Hồ sơ chưa được gửi xác nhận"
        case "ENTRY_VOIDED":
            return "Hồ sơ làm việc đã bị hủy"
        case "PROJECT_INACTIVE":
            return "Dự án hiện không còn hoạt động"
        default:
            return "Chưa đủ điều kiện chấm công"
        }
    }

    static func formatAttendanceHistoryStatusVi(_ status: String) -> String {
        switch status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "COMPLETED":
            return "Đủ lượt"
        case "OPEN":
            return "Đang trong ca"
        case "PROJECT_CHANGED_MID_SHIFT":
            return "Đổi dự án giữa ca"
        default:
            return "Thiếu lượt Ra"
        }
    }

    static func resolveStaleProjectName(
        stale: AttendanceStaleOpenShift,
        context: WorkerAttendanceContext,
        historyItems: [WorkerAttendanceHistoryItem]
    ) -> String? {
        if let eligible = context.eligibleEpisodes.first(where: { $0.projectId == stale.projectId }),
           let name = eligible.projectDisplayName.nilIfEmpty {
            return name
        }
        if let ineligible = context.ineligibleEpisodes.first(where: { $0.projectId == stale.projectId }),
           let name = ineligible.projectDisplayName.nilIfEmpty {
            return name
        }
        return historyItems.first(where: { $0.eventId == stale.eventId })?.project.nilIfEmpty
    }

    static func formatStaleOpenShiftBannerText(
        stale: AttendanceStaleOpenShift,
        context: WorkerAttendanceContext,
        historyItems: [WorkerAttendanceHistoryItem]
    ) -> String {
        let projectSuffix = resolveStaleProjectName(
            stale: stale,
            context: context,
            historyItems: historyItems
        ).map { " (\($0))" } ?? ""

        let staleStatusLabel: String
        switch stale.status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "PROJECT_CHANGED_MID_SHIFT":
            staleStatusLabel = "Đã đổi dự án giữa ca"
        case "MISSING_CHECKOUT":
            staleStatusLabel = "Thiếu lượt Ra"
        default:
            staleStatusLabel = "Chưa ghi giờ ra"
        }
        return "Ca ngày \(AttendanceDateUtils.formatIsoDateVi(stale.shiftBusinessDate))\(projectSuffix) chưa có lượt Ra (\(staleStatusLabel))."
    }
}

enum AttendanceDateUtils {
    static let vnTimeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? TimeZone(secondsFromGMT: 7 * 3600)!
    static let utcTimeZone = TimeZone(secondsFromGMT: 0)!
    private static let posixLocale = Locale(identifier: "en_US_POSIX")
    private static let isoDateRegex = try! NSRegularExpression(pattern: "^\\d{4}-\\d{2}-\\d{2}$")

    private static var vnCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = vnTimeZone
        cal.locale = posixLocale
        return cal
    }

    private static var utcNoonCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = utcTimeZone
        cal.locale = posixLocale
        return cal
    }

    static func isValidIsoDate(_ raw: String?) -> Bool {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              isoDateRegex.firstMatch(in: trimmed, range: NSRange(location: 0, length: trimmed.utf16.count)) != nil else {
            return false
        }
        return parseUtcNoonDate(trimmed) != nil
    }

    static func todayIsoVietnam(now: Date = Date()) -> String {
        let comps = vnCalendar.dateComponents([.year, .month, .day], from: now)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }

    static func formatTimeHmsVietnam(now: Date = Date()) -> String {
        let comps = vnCalendar.dateComponents([.hour, .minute, .second], from: now)
        return String(format: "%02d:%02d:%02d", comps.hour ?? 0, comps.minute ?? 0, comps.second ?? 0)
    }

    static func parseUtcTimestamp(_ isoUtc: String?) -> Date? {
        guard let raw = isoUtc?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f1.date(from: raw) { return d }
        let f2 = ISO8601DateFormatter()
        f2.formatOptions = [.withInternetDateTime]
        return f2.date(from: raw)
    }

    static func formatTimestampVi(_ isoUtc: String?) -> String {
        guard let date = parseUtcTimestamp(isoUtc) else {
            return isoUtc?.nilIfEmpty ?? "—"
        }
        let fmt = DateFormatter()
        fmt.locale = posixLocale
        fmt.timeZone = vnTimeZone
        fmt.dateFormat = "HH:mm dd/MM/yyyy"
        return fmt.string(from: date)
    }

    static func isoDateVietnam(fromTimestamp isoUtc: String?) -> String? {
        guard let date = parseUtcTimestamp(isoUtc) else { return nil }
        let fmt = DateFormatter()
        fmt.locale = posixLocale
        fmt.timeZone = vnTimeZone
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: date)
    }

    static func formatShiftTimeDisplay(_ isoUtc: String?, shiftDateIso: String?) -> String {
        guard let date = parseUtcTimestamp(isoUtc) else { return "--:--" }
        let fmtHm = DateFormatter()
        fmtHm.locale = posixLocale
        fmtHm.timeZone = vnTimeZone
        fmtHm.dateFormat = "HH:mm"
        let hm = fmtHm.string(from: date)

        let itemDate = isoDateVietnam(fromTimestamp: isoUtc)
        if let shiftDateIso = shiftDateIso?.nilIfEmpty, let itemDate, itemDate != shiftDateIso {
            let fmtDm = DateFormatter()
            fmtDm.locale = posixLocale
            fmtDm.timeZone = vnTimeZone
            fmtDm.dateFormat = "dd/MM"
            return "\(hm) \(fmtDm.string(from: date))"
        }
        return hm
    }

    static func formatIsoDateVi(_ isoDate: String) -> String {
        let parts = isoDate.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "-")
        guard parts.count == 3 else { return isoDate }
        return "\(parts[2])/\(parts[1])/\(parts[0])"
    }

    static func formatVietnameseWeekdayAndDate(_ isoDate: String) -> String {
        let dateVi = formatIsoDateVi(isoDate)
        guard let date = parseUtcNoonDate(isoDate) else { return dateVi }
        let weekday = utcNoonCalendar.component(.weekday, from: date)
        let label: String
        switch weekday {
        case 2: label = "Thứ Hai"
        case 3: label = "Thứ Ba"
        case 4: label = "Thứ Tư"
        case 5: label = "Thứ Năm"
        case 6: label = "Thứ Sáu"
        case 7: label = "Thứ Bảy"
        case 1: label = "Chủ Nhật"
        default: label = ""
        }
        return label.isEmpty ? dateVi : "\(label), \(dateVi)"
    }

    static func formatMonthYearVi(_ isoDate: String) -> String {
        guard let date = parseUtcNoonDate(isoDate) else { return isoDate }
        let comps = utcNoonCalendar.dateComponents([.year, .month], from: date)
        return String(format: "Tháng %02d, %d", comps.month ?? 1, comps.year ?? 2026)
    }

    static func yearMonth(fromIsoDate isoDate: String) -> String? {
        guard isValidIsoDate(isoDate) else { return nil }
        return String(isoDate.trimmingCharacters(in: .whitespacesAndNewlines).prefix(7))
    }

    static func shiftYearMonth(_ yearMonth: String, delta: Int) -> String {
        PartnerFinanceFormatters.shiftYearMonth(yearMonth, delta: delta)
    }

    static func formatYearMonthHeadingVi(_ yearMonth: String) -> String {
        formatMonthYearVi("\(yearMonth)-01")
    }

    static func monthCalendarCells(for yearMonth: String) -> [String?] {
        let trimmed = yearMonth.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let firstDay = parseUtcNoonDate("\(trimmed)-01"),
              let daysRange = utcNoonCalendar.range(of: .day, in: .month, for: firstDay) else {
            return []
        }
        let weekday = utcNoonCalendar.component(.weekday, from: firstDay)
        let leadingBlanks = (weekday + 5) % 7
        var cells = [String?](repeating: nil, count: leadingBlanks)
        for day in 1...daysRange.count {
            cells.append(String(format: "%@-%02d", trimmed, day))
        }
        while cells.count % 7 != 0 {
            cells.append(nil)
        }
        return cells
    }

    static func addDays(_ isoDate: String, deltaDays: Int) -> String {
        guard let date = parseUtcNoonDate(isoDate),
              let shifted = utcNoonCalendar.date(byAdding: .day, value: deltaDays, to: date) else {
            return isoDate
        }
        return formatUtcNoonIso(shifted)
    }

    static func dayOfMonth(_ isoDate: String) -> Int {
        guard let date = parseUtcNoonDate(isoDate) else { return 1 }
        return utcNoonCalendar.component(.day, from: date)
    }

    static func weekdayShortLabelVi(_ isoDate: String) -> String {
        guard let date = parseUtcNoonDate(isoDate) else { return "T2" }
        switch utcNoonCalendar.component(.weekday, from: date) {
        case 2: return "T2"
        case 3: return "T3"
        case 4: return "T4"
        case 5: return "T5"
        case 6: return "T6"
        case 7: return "T7"
        case 1: return "CN"
        default: return "T2"
        }
    }

    static func resolveSlidingWindowEnd(
        selectedIso: String?,
        currentWindowEnd: String?,
        todayIso: String
    ) -> String {
        let safeToday = isValidIsoDate(todayIso) ? todayIso.trimmingCharacters(in: .whitespacesAndNewlines) : todayIsoVietnam()
        let windowEnd: String
        if let cur = currentWindowEnd, isValidIsoDate(cur), cur <= safeToday {
            windowEnd = cur
        } else {
            windowEnd = safeToday
        }
        guard let sel = selectedIso, isValidIsoDate(sel) else {
            return windowEnd
        }
        let clampedSel = min(sel, safeToday)
        let windowStart = addDays(windowEnd, deltaDays: -6)
        if clampedSel >= windowStart && clampedSel <= windowEnd {
            return windowEnd
        }
        let shifted = addDays(clampedSel, deltaDays: 3)
        return min(shifted, safeToday)
    }

    static func parseUtcNoonDate(_ isoDate: String) -> Date? {
        let trimmed = isoDate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isoDateRegex.firstMatch(in: trimmed, range: NSRange(location: 0, length: trimmed.utf16.count)) != nil else {
            return nil
        }
        let parts = trimmed.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]),
              let m = Int(parts[1]),
              let d = Int(parts[2]),
              (1...12).contains(m),
              (1...31).contains(d) else { return nil }
        var comps = DateComponents()
        comps.calendar = utcNoonCalendar
        comps.timeZone = utcTimeZone
        comps.year = y
        comps.month = m
        comps.day = d
        comps.hour = 12
        comps.minute = 0
        comps.second = 0
        guard let date = utcNoonCalendar.date(from: comps) else { return nil }
        let check = utcNoonCalendar.dateComponents([.year, .month, .day], from: date)
        guard check.year == y, check.month == m, check.day == d else { return nil }
        return date
    }

    static func formatUtcNoonIso(_ date: Date) -> String {
        let comps = utcNoonCalendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }
}

// MARK: - Worker Complaints

enum WorkerComplaintCategory: String, CaseIterable, Identifiable, Equatable {
    case attendance = "ATTENDANCE"
    case payrollAdvance = "PAYROLL_ADVANCE"
    case workplaceEnvironment = "WORKPLACE_ENVIRONMENT"
    case projectManager = "PROJECT_MANAGER"

    var id: String { rawValue }

    var displayLabel: String {
        switch self {
        case .attendance: return "Chấm công"
        case .payrollAdvance: return "Lương & Ứng lương"
        case .workplaceEnvironment: return "Môi trường làm việc"
        case .projectManager: return "Quản lý dự án"
        }
    }

    var shortHint: String {
        switch self {
        case .attendance: return "Thiếu công, sai giờ"
        case .payrollAdvance: return "Sai lương, ứng tiền"
        case .workplaceEnvironment: return "Xưởng, ăn ở, an toàn"
        case .projectManager: return "Gửi riêng cấp trên"
        }
    }

    var systemImage: String {
        switch self {
        case .attendance: return "clock.badge.exclamationmark"
        case .payrollAdvance: return "banknote"
        case .workplaceEnvironment: return "building.2"
        case .projectManager: return "lock.shield"
        }
    }

    var forcesConfidentialToPm: Bool {
        self == .projectManager
    }

    static func displayLabel(forRaw raw: String) -> String {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if let known = WorkerComplaintCategory(rawValue: normalized) {
            return known.displayLabel
        }
        if normalized == "OTHER" || normalized.isEmpty {
            return "Khác"
        }
        return normalized
    }
}

enum WorkerComplaintStatus: String, CaseIterable, Identifiable, Equatable {
    case open = "OPEN"
    case inProgress = "IN_PROGRESS"
    case resolved = "RESOLVED"
    case rejected = "REJECTED"

    var id: String { rawValue }

    var displayLabel: String {
        switch self {
        case .open: return "Mới gửi"
        case .inProgress: return "Đang xử lý"
        case .resolved: return "Đã xong"
        case .rejected: return "Từ chối"
        }
    }

    static func isClosed(rawStatus: String) -> Bool {
        let norm = rawStatus.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return norm == WorkerComplaintStatus.resolved.rawValue
            || norm == WorkerComplaintStatus.rejected.rawValue
    }

    static func displayLabel(forRaw raw: String) -> String {
        let norm = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch norm {
        case "OPEN": return "Mới gửi"
        case "IN_PROGRESS": return "Đang xử lý"
        case "RESOLVED": return "Đã xong"
        case "REJECTED": return "Từ chối"
        default: return norm.isEmpty ? "Đang cập nhật" : norm
        }
    }
}

struct WorkerComplaintCounts: Equatable {
    let total: Int
    let open: Int
    let inProgress: Int
    let resolved: Int
    let rejected: Int

    static let zero = WorkerComplaintCounts(total: 0, open: 0, inProgress: 0, resolved: 0, rejected: 0)
}

struct WorkerComplaintEpisodeOption: Equatable, Identifiable {
    let entryId: String
    let employeeCode: String
    let projectId: String
    let projectName: String
    let firstWorkDate: String
    let employmentStatus: String

    var id: String { entryId }
}

struct ComplaintContactPerson: Equatable, Identifiable {
    let displayName: String
    let roleLabel: String
    let phone: String?

    var id: String { "\(displayName)|\(roleLabel)|\(phone ?? "")" }
}

struct WorkerComplaintSummary: Equatable, Identifiable {
    let complaintId: String
    let complaintCode: String
    let category: String
    let isConfidentialToPm: Bool
    let routingTier: String
    let title: String
    let status: String
    let entryId: String?
    let projectId: String?
    let projectName: String?
    let photoCount: Int
    let messageCount: Int
    let resolutionSummary: String?
    let version: Int
    let createdAt: String
    let updatedAt: String
    let resolvedAt: String?
    let assignedHandlerName: String?
    let appealedAt: String?
    let appealCount: Int
    let canAppeal: Bool

    var id: String { complaintId }

    var isAppealed: Bool {
        appealedAt?.nilIfEmpty != nil || appealCount > 0
    }

    var isHrBodOnly: Bool {
        isConfidentialToPm
            || isAppealed
            || routingTier.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "HR_BOD_ONLY"
    }

    var isClosed: Bool {
        WorkerComplaintStatus.isClosed(rawStatus: status)
    }
}

struct WorkerComplaintsPage: Equatable {
    let workerAccountId: String
    let total: Int
    let limit: Int
    let offset: Int
    let counts: WorkerComplaintCounts
    let items: [WorkerComplaintSummary]
    let episodes: [WorkerComplaintEpisodeOption]
}

struct WorkerComplaintPhoto: Equatable, Identifiable {
    let photoId: String
    let sortOrder: Int
    let mimeType: String
    let sizeBytes: Int
    let url: String
    let createdAt: String

    var id: String { photoId }
}

struct WorkerComplaintMessage: Equatable, Identifiable {
    let messageId: String
    let senderKind: String
    let senderDisplayLabel: String
    let senderRoleLabel: String?
    let senderPhone: String?
    let visibility: String
    let body: String
    let createdAt: String

    var id: String { messageId }

    var isWorkerSender: Bool {
        senderKind.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "WORKER"
    }
}

struct WorkerComplaintDetail: Equatable, Identifiable {
    let complaintId: String
    let complaintCode: String
    let category: String
    let isConfidentialToPm: Bool
    let routingTier: String
    let title: String
    let description: String
    let status: String
    let entryId: String?
    let projectId: String?
    let projectName: String?
    let resolutionSummary: String?
    let version: Int
    let createdAt: String
    let updatedAt: String
    let resolvedAt: String?
    let photos: [WorkerComplaintPhoto]
    let messages: [WorkerComplaintMessage]
    let hotlinePhone: String
    let hotlineTel: String
    let recipientsSummary: String?
    let projectManagers: [ComplaintContactPerson]
    let assignedHandler: ComplaintContactPerson?
    let resolvedByHandler: ComplaintContactPerson?
    let canAppeal: Bool
    let appealCount: Int
    let appealedAt: String?
    let appealReason: String?

    var id: String { complaintId }

    var isAppealed: Bool {
        appealedAt?.nilIfEmpty != nil || appealCount > 0
    }

    var isHrBodOnly: Bool {
        isConfidentialToPm
            || isAppealed
            || routingTier.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "HR_BOD_ONLY"
    }

    var isClosed: Bool {
        WorkerComplaintStatus.isClosed(rawStatus: status)
    }

    var hotlineTelUrl: URL? {
        WorkerComplaintContract.makeTelUrl(from: hotlineTel) ?? URL(string: HrpCompanyProfileData.bodHotlineTel)
    }

    var publicMessages: [WorkerComplaintMessage] {
        messages.filter { $0.visibility.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() != "INTERNAL_ONLY" }
    }
}

struct WorkerComplaintCreateResult: Equatable {
    let idempotentReplay: Bool
    let complaint: WorkerComplaintDetail
}

struct WorkerComplaintAppealResult: Equatable {
    let idempotentReplay: Bool
    let complaint: WorkerComplaintDetail
}

struct WorkerComplaintMessageCreateResult: Equatable {
    let idempotentReplay: Bool
    let message: WorkerComplaintMessage
}

struct WorkerComplaintPhotoUpload: Equatable, Identifiable {
    let id: String
    let fileName: String
    let mimeType: String
    let data: Data

    init(
        id: String = UUID().uuidString,
        fileName: String,
        mimeType: String = "image/jpeg",
        data: Data
    ) {
        self.id = id
        self.fileName = fileName
        self.mimeType = mimeType
        self.data = data
    }
}

enum WorkerComplaintContract {
    static let maxPhotos = 10
    static let maxPhotoBytes = 10 * 1024 * 1024
    static let minDescriptionLength = 10
    static let maxDescriptionLength = 4000
    static let minMessageLength = 1
    static let maxMessageLength = 4000
    static let minAppealReasonLength = 10
    static let maxAppealReasonLength = 2000
    static let allowedPhotoMimeTypes: Set<String> = ["image/jpeg", "image/png", "image/webp"]

    static func makeTelUrl(from rawPhone: String?) -> URL? {
        guard let raw = rawPhone?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let stripped = raw.lowercased().hasPrefix("tel:") ? String(raw.dropFirst(4)) : raw
        let allowed = CharacterSet(charactersIn: "+0123456789")
        let digits = String(stripped.unicodeScalars.filter { allowed.contains($0) })
        guard digits.count >= 6 else { return nil }
        return URL(string: "tel:\(digits)")
    }

    static func formatRoutingTierVi(_ raw: String, isConfidentialToPm: Bool = false) -> String {
        let norm = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if isConfidentialToPm || norm == "HR_BOD_ONLY" {
            return "Gửi riêng cấp trên"
        }
        if norm == "PROJECT_AND_HR" {
            return "Công ty hỗ trợ"
        }
        return norm.isEmpty ? "Công ty hỗ trợ" : norm
    }

    static func buildCreateMultipartParts(
        category: WorkerComplaintCategory,
        description: String,
        entryId: String?,
        photos: [WorkerComplaintPhotoUpload],
        idempotencyKey: String
    ) throws -> (fields: [(name: String, value: String)], files: [MultipartFilePart]) {
        let trimmedDescription = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (minDescriptionLength...maxDescriptionLength).contains(trimmedDescription.count) else {
            throw PortalApiError(
                statusCode: 422,
                backendCode: "WORKER_COMPLAINT_INVALID_INPUT",
                field: "description",
                message: "Nội dung khiếu nại phải từ \(minDescriptionLength) đến \(maxDescriptionLength) ký tự."
            )
        }
        guard PublicJobsContract.isValidIdempotencyKey(idempotencyKey) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "INVALID_IDEMPOTENCY_KEY",
                message: "Mã phiên gửi khiếu nại không hợp lệ. Vui lòng thử lại."
            )
        }
        guard photos.count <= maxPhotos else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "WORKER_COMPLAINT_TOO_MANY_PHOTOS",
                message: "Chỉ được đính kèm tối đa \(maxPhotos) ảnh bằng chứng cho mỗi khiếu nại."
            )
        }

        var fileParts: [MultipartFilePart] = []
        for (idx, photo) in photos.enumerated() {
            let mime = photo.mimeType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard allowedPhotoMimeTypes.contains(mime) else {
                throw PortalApiError(
                    statusCode: 422,
                    backendCode: "WORKER_COMPLAINT_PHOTO_INVALID",
                    message: "Ảnh đính kèm không hợp lệ (chỉ hỗ trợ JPG, PNG hoặc WebP)."
                )
            }
            guard !photo.data.isEmpty, photo.data.count <= maxPhotoBytes else {
                throw PortalApiError(
                    statusCode: 413,
                    backendCode: "WORKER_COMPLAINT_PHOTO_TOO_LARGE",
                    message: "Ảnh bằng chứng vượt quá dung lượng tối đa 10 MB."
                )
            }
            let safeName = photo.fileName.nilIfEmpty ?? "complaint-\(idx + 1).jpg"
            fileParts.append(
                MultipartFilePart(
                    fieldName: "photos",
                    fileName: safeName,
                    mimeType: mime,
                    data: photo.data
                )
            )
        }

        var fields: [(name: String, value: String)] = [
            ("category", category.rawValue),
            ("description", trimmedDescription),
            ("idempotency_key", idempotencyKey)
        ]
        if let cleanEntry = entryId?.nilIfEmpty {
            fields.append(("entry_id", cleanEntry))
        }

        return (fields, fileParts)
    }

    static func buildMessagePayload(body: String, idempotencyKey: String) throws -> [String: Any] {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (minMessageLength...maxMessageLength).contains(trimmed.count) else {
            throw PortalApiError(
                statusCode: 422,
                backendCode: "WORKER_COMPLAINT_INVALID_INPUT",
                field: "body",
                message: "Nội dung phản hồi phải từ \(minMessageLength) đến \(maxMessageLength) ký tự."
            )
        }
        guard PublicJobsContract.isValidIdempotencyKey(idempotencyKey) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "INVALID_IDEMPOTENCY_KEY",
                message: "Mã phiên gửi phản hồi không hợp lệ. Vui lòng thử lại."
            )
        }
        return [
            "body": trimmed,
            "idempotency_key": idempotencyKey
        ]
    }

    static func buildAppealPayload(reason: String, idempotencyKey: String) throws -> [String: Any] {
        let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (minAppealReasonLength...maxAppealReasonLength).contains(trimmed.count) else {
            throw PortalApiError(
                statusCode: 422,
                backendCode: "WORKER_COMPLAINT_INVALID_INPUT",
                field: "reason",
                message: "Lý do gửi lên Ban Giám đốc phải từ \(minAppealReasonLength) đến \(maxAppealReasonLength) ký tự."
            )
        }
        guard PublicJobsContract.isValidIdempotencyKey(idempotencyKey) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "INVALID_IDEMPOTENCY_KEY",
                message: "Mã phiên yêu cầu không hợp lệ. Vui lòng thử lại."
            )
        }
        return [
            "reason": trimmed,
            "idempotency_key": idempotencyKey
        ]
    }

    static func parseComplaintsPage(_ json: [String: Any]) -> WorkerComplaintsPage {
        let countsObj = json["counts"] as? [String: Any]
        let counts = WorkerComplaintCounts(
            total: (countsObj?["total"] as? Int) ?? 0,
            open: (countsObj?["open"] as? Int) ?? 0,
            inProgress: (countsObj?["in_progress"] as? Int) ?? 0,
            resolved: (countsObj?["resolved"] as? Int) ?? 0,
            rejected: (countsObj?["rejected"] as? Int) ?? 0
        )

        let rawItems = (json["items"] as? [[String: Any]]) ?? []
        let items = rawItems.map { obj in
            let isConf = (obj["is_confidential_to_pm"] as? Bool) ?? false
            let tier = (obj["routing_tier"] as? String)?.nilIfEmpty ?? (isConf ? "HR_BOD_ONLY" : "PROJECT_AND_HR")
            return WorkerComplaintSummary(
                complaintId: (obj["complaint_id"] as? String) ?? "",
                complaintCode: (obj["complaint_code"] as? String) ?? "",
                category: (obj["category"] as? String) ?? "OTHER",
                isConfidentialToPm: isConf,
                routingTier: tier,
                title: (obj["title"] as? String) ?? "",
                status: (obj["status"] as? String) ?? "OPEN",
                entryId: (obj["entry_id"] as? String)?.nilIfEmpty,
                projectId: (obj["project_id"] as? String)?.nilIfEmpty,
                projectName: (obj["project_name"] as? String)?.nilIfEmpty,
                photoCount: (obj["photo_count"] as? Int) ?? 0,
                messageCount: (obj["message_count"] as? Int) ?? 0,
                resolutionSummary: (obj["resolution_summary"] as? String)?.nilIfEmpty,
                version: (obj["version"] as? Int) ?? 1,
                createdAt: (obj["created_at"] as? String) ?? "",
                updatedAt: (obj["updated_at"] as? String) ?? "",
                resolvedAt: (obj["resolved_at"] as? String)?.nilIfEmpty,
                assignedHandlerName: (obj["assigned_handler_name"] as? String)?.nilIfEmpty,
                appealedAt: (obj["appealed_at"] as? String)?.nilIfEmpty,
                appealCount: (obj["appeal_count"] as? Int) ?? 0,
                canAppeal: (obj["can_appeal"] as? Bool) ?? false
            )
        }

        let rawEpisodes = (json["episodes"] as? [[String: Any]]) ?? []
        let episodes = rawEpisodes.map { ep in
            WorkerComplaintEpisodeOption(
                entryId: (ep["entry_id"] as? String) ?? "",
                employeeCode: (ep["employee_code"] as? String) ?? "",
                projectId: (ep["project_id"] as? String) ?? "",
                projectName: (ep["project_name"] as? String) ?? "",
                firstWorkDate: (ep["first_work_date"] as? String) ?? "",
                employmentStatus: (ep["employment_status"] as? String) ?? ""
            )
        }

        return WorkerComplaintsPage(
            workerAccountId: (json["worker_account_id"] as? String) ?? "",
            total: (json["total"] as? Int) ?? items.count,
            limit: max(1, (json["limit"] as? Int) ?? 20),
            offset: max(0, (json["offset"] as? Int) ?? 0),
            counts: counts,
            items: items,
            episodes: episodes
        )
    }

    static func parseComplaintDetailEnvelope(_ json: [String: Any]) throws -> WorkerComplaintDetail {
        let container = (json["data"] as? [String: Any]) ?? json
        guard let obj = container["complaint"] as? [String: Any] else {
            throw PortalApiError(
                statusCode: 200,
                backendCode: "CONTRACT_INVALID",
                message: "Thiếu dữ liệu chi tiết khiếu nại từ máy chủ."
            )
        }
        return parseComplaintDetail(obj)
    }

    static func parseComplaintCreateEnvelope(_ json: [String: Any]) throws -> WorkerComplaintCreateResult {
        let container = (json["data"] as? [String: Any]) ?? json
        let complaint = try parseComplaintDetailEnvelope(container)
        return WorkerComplaintCreateResult(
            idempotentReplay: (container["idempotent_replay"] as? Bool) ?? false,
            complaint: complaint
        )
    }

    static func parseComplaintAppealEnvelope(_ json: [String: Any]) throws -> WorkerComplaintAppealResult {
        let container = (json["data"] as? [String: Any]) ?? json
        let complaint = try parseComplaintDetailEnvelope(container)
        return WorkerComplaintAppealResult(
            idempotentReplay: (container["idempotent_replay"] as? Bool) ?? false,
            complaint: complaint
        )
    }

    static func parseComplaintMessageCreateEnvelope(_ json: [String: Any]) throws -> WorkerComplaintMessageCreateResult {
        guard let msgObj = json["message"] as? [String: Any] else {
            throw PortalApiError(
                statusCode: 200,
                backendCode: "CONTRACT_INVALID",
                message: "Thiếu dữ liệu phản hồi khiếu nại từ máy chủ."
            )
        }
        return WorkerComplaintMessageCreateResult(
            idempotentReplay: (json["idempotent_replay"] as? Bool) ?? false,
            message: parseComplaintMessage(msgObj)
        )
    }

    static func parseContactPerson(_ obj: [String: Any]?) -> ComplaintContactPerson? {
        guard let obj,
              let displayName = (obj["display_name"] as? String)?.nilIfEmpty else {
            return nil
        }
        return ComplaintContactPerson(
            displayName: displayName,
            roleLabel: (obj["role_label"] as? String)?.nilIfEmpty ?? "",
            phone: (obj["phone"] as? String)?.nilIfEmpty
        )
    }

    static func parseComplaintDetail(_ obj: [String: Any]) -> WorkerComplaintDetail {
        let isConf = (obj["is_confidential_to_pm"] as? Bool) ?? false
        let appealedAt = (obj["appealed_at"] as? String)?.nilIfEmpty
        let appealCount = (obj["appeal_count"] as? Int) ?? (appealedAt != nil ? 1 : 0)
        let tier = (obj["routing_tier"] as? String)?.nilIfEmpty
            ?? ((isConf || appealedAt != nil) ? "HR_BOD_ONLY" : "PROJECT_AND_HR")
        let isHrBodOnly = isConf
            || appealedAt != nil
            || appealCount > 0
            || tier.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "HR_BOD_ONLY"

        let rawPhotos = (obj["photos"] as? [[String: Any]]) ?? []
        let photos = rawPhotos.map { p in
            WorkerComplaintPhoto(
                photoId: (p["photo_id"] as? String) ?? "",
                sortOrder: (p["sort_order"] as? Int) ?? 0,
                mimeType: (p["mime_type"] as? String) ?? "image/jpeg",
                sizeBytes: (p["size_bytes"] as? Int) ?? 0,
                url: (p["url"] as? String) ?? "",
                createdAt: (p["created_at"] as? String) ?? ""
            )
        }.sorted { $0.sortOrder < $1.sortOrder }

        let rawMessages = (obj["messages"] as? [[String: Any]]) ?? []
        let messages = rawMessages.map { parseComplaintMessage($0) }

        let rawPms = (obj["project_managers"] as? [[String: Any]]) ?? []
        let projectManagers: [ComplaintContactPerson] = isHrBodOnly
            ? []
            : rawPms.compactMap { parseContactPerson($0) }

        return WorkerComplaintDetail(
            complaintId: (obj["complaint_id"] as? String) ?? "",
            complaintCode: (obj["complaint_code"] as? String) ?? "",
            category: (obj["category"] as? String) ?? "OTHER",
            isConfidentialToPm: isConf,
            routingTier: tier,
            title: (obj["title"] as? String) ?? "",
            description: (obj["description"] as? String) ?? "",
            status: (obj["status"] as? String) ?? "OPEN",
            entryId: (obj["entry_id"] as? String)?.nilIfEmpty,
            projectId: (obj["project_id"] as? String)?.nilIfEmpty,
            projectName: (obj["project_name"] as? String)?.nilIfEmpty,
            resolutionSummary: (obj["resolution_summary"] as? String)?.nilIfEmpty,
            version: (obj["version"] as? Int) ?? 1,
            createdAt: (obj["created_at"] as? String) ?? "",
            updatedAt: (obj["updated_at"] as? String) ?? "",
            resolvedAt: (obj["resolved_at"] as? String)?.nilIfEmpty,
            photos: photos,
            messages: messages,
            hotlinePhone: (obj["hotline_phone"] as? String)?.nilIfEmpty ?? HrpCompanyProfileData.bodHotlineDisplay,
            hotlineTel: (obj["hotline_tel"] as? String)?.nilIfEmpty ?? HrpCompanyProfileData.bodHotlineDigits,
            recipientsSummary: (obj["recipients_summary"] as? String)?.nilIfEmpty,
            projectManagers: projectManagers,
            assignedHandler: parseContactPerson(obj["assigned_handler"] as? [String: Any]),
            resolvedByHandler: parseContactPerson(obj["resolved_by_handler"] as? [String: Any]),
            canAppeal: (obj["can_appeal"] as? Bool) ?? false,
            appealCount: appealCount,
            appealedAt: appealedAt,
            appealReason: (obj["appeal_reason"] as? String)?.nilIfEmpty
        )
    }

    static func parseComplaintMessage(_ obj: [String: Any]) -> WorkerComplaintMessage {
        let senderKind = (obj["sender_kind"] as? String) ?? "STAFF"
        let defaultLabel = senderKind.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "WORKER"
            ? "Bạn"
            : "Nhân sự / Ban Điều hành"
        return WorkerComplaintMessage(
            messageId: (obj["message_id"] as? String) ?? "",
            senderKind: senderKind,
            senderDisplayLabel: (obj["sender_display_label"] as? String)?.nilIfEmpty ?? defaultLabel,
            senderRoleLabel: (obj["sender_role_label"] as? String)?.nilIfEmpty,
            senderPhone: (obj["sender_phone"] as? String)?.nilIfEmpty,
            visibility: (obj["visibility"] as? String) ?? "PUBLIC",
            body: (obj["body"] as? String) ?? "",
            createdAt: (obj["created_at"] as? String) ?? ""
        )
    }
}

// MARK: - Worker Job Referrals

enum WorkerReferralProgressStatus: String, CaseIterable, Identifiable, Equatable {
    case submitted = "SUBMITTED"
    case contacting = "CONTACTING"
    case hired = "HIRED"
    case notEligible = "NOT_ELIGIBLE"

    var id: String { rawValue }

    var displayLabel: String {
        switch self {
        case .submitted: return "Đã gửi"
        case .contacting: return "Đã liên hệ"
        case .hired: return "Đã đi làm"
        case .notEligible: return "Chưa phù hợp"
        }
    }

    static func displayLabel(forRaw raw: String) -> String {
        let norm = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if let known = WorkerReferralProgressStatus(rawValue: norm) {
            return known.displayLabel
        }
        return norm.isEmpty ? "Đã gửi" : norm
    }
}

struct WorkerReferralCounts: Equatable {
    let total: Int
    let submitted: Int
    let contacting: Int
    let hired: Int
    let notEligible: Int

    static let zero = WorkerReferralCounts(total: 0, submitted: 0, contacting: 0, hired: 0, notEligible: 0)
}

struct WorkerReferralItem: Equatable, Identifiable {
    let referralId: String
    let sourceMode: String
    let candidateName: String
    let candidatePhoneMasked: String
    let briefId: String?
    let jobTitle: String?
    let projectId: String?
    let projectName: String?
    let progressStatus: String
    let note: String?
    let createdAt: String
    let updatedAt: String

    var id: String { referralId }
}

struct WorkerReferralActiveJob: Equatable, Identifiable {
    let briefId: String
    let publicSlug: String
    let jobTitle: String
    let projectId: String
    let projectName: String

    var id: String { briefId }
}

struct WorkerReferralsPage: Equatable {
    let workerAccountId: String
    let referralCode: String
    let shareBaseUrl: String
    let counts: WorkerReferralCounts
    let total: Int
    let limit: Int
    let offset: Int
    let items: [WorkerReferralItem]
    let activeJobs: [WorkerReferralActiveJob]
}

struct WorkerReferralCreateResult: Equatable {
    let idempotentReplay: Bool
    let referral: WorkerReferralItem
}

enum WorkerReferralContract {
    static let maxNoteLength = 1000
    private static let canonicalReferralCodeRegex = try! NSRegularExpression(
        pattern: "^GT-[23456789ABCDEFGHJKMNPQRSTVWXYZ]{8}$"
    )

    static func isValidReferralCode(_ raw: String) -> Bool {
        let upper = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let range = NSRange(location: 0, length: upper.utf16.count)
        return canonicalReferralCodeRegex.firstMatch(in: upper, range: range) != nil
    }

    static func formatSourceModeVi(_ raw: String) -> String {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "DIRECT_FORM": return "Nhập trực tiếp"
        case "REFERRAL_LINK": return "Qua link chia sẻ"
        default: return raw.nilIfEmpty ?? "Giới thiệu"
        }
    }

    static func buildJobShareUrl(
        baseUrl: String,
        publicSlug: String,
        referralCode: String
    ) -> URL? {
        guard let cleanCode = referralCode.nilIfEmpty?.uppercased(),
              PublicJobsContract.isValidJobSlug(publicSlug) else {
            return nil
        }
        let cleanBase = PortalHttpClient.normalizeBaseUrl(baseUrl)
        let cleanSlug = publicSlug.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var comps = URLComponents(string: "\(cleanBase)/viec-lam/\(cleanSlug)") else {
            return nil
        }
        comps.queryItems = [URLQueryItem(name: "ref", value: cleanCode)]
        return comps.url
    }

    static func buildPortalShareUrl(
        baseUrl: String,
        referralCode: String
    ) -> URL? {
        guard let cleanCode = referralCode.nilIfEmpty?.uppercased() else { return nil }
        let cleanBase = PortalHttpClient.normalizeBaseUrl(baseUrl)
        guard var comps = URLComponents(string: "\(cleanBase)/viec-lam") else {
            return nil
        }
        comps.queryItems = [URLQueryItem(name: "ref", value: cleanCode)]
        return comps.url
    }

    static func buildCreatePayload(
        candidateName: String,
        candidatePhone: String,
        briefId: String?,
        note: String?,
        idempotencyKey: String
    ) throws -> [String: Any] {
        guard let validName = PublicJobsContract.normalizeApplicantName(candidateName) else {
            throw PortalApiError(
                statusCode: 422,
                backendCode: "WORKER_REFERRAL_INVALID_INPUT",
                field: "candidate_name",
                message: "Họ và tên người được giới thiệu phải từ 2 đến 120 ký tự."
            )
        }
        guard let validPhone = PublicJobsContract.normalizeVietnamPhone(candidatePhone) else {
            throw PortalApiError(
                statusCode: 422,
                backendCode: "WORKER_REFERRAL_INVALID_INPUT",
                field: "candidate_phone",
                message: "Số điện thoại Việt Nam chưa hợp lệ (VD: 0912345678 hoặc +84912345678)."
            )
        }
        let cleanNote = note?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        if let cleanNote, cleanNote.count > maxNoteLength {
            throw PortalApiError(
                statusCode: 422,
                backendCode: "WORKER_REFERRAL_INVALID_INPUT",
                field: "note",
                message: "Ghi chú giới thiệu tối đa \(maxNoteLength) ký tự."
            )
        }
        guard PublicJobsContract.isValidIdempotencyKey(idempotencyKey) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "INVALID_IDEMPOTENCY_KEY",
                message: "Mã phiên gửi giới thiệu không hợp lệ. Vui lòng thử lại."
            )
        }
        var payload: [String: Any] = [
            "candidate_name": validName,
            "candidate_phone": validPhone,
            "idempotency_key": idempotencyKey
        ]
        if let cleanBrief = briefId?.nilIfEmpty {
            payload["brief_id"] = cleanBrief
        }
        if let cleanNote {
            payload["note"] = cleanNote
        }
        return payload
    }

    static func parseReferralsPage(_ json: [String: Any]) -> WorkerReferralsPage {
        let countsObj = json["counts"] as? [String: Any]
        let counts = WorkerReferralCounts(
            total: (countsObj?["total"] as? Int) ?? 0,
            submitted: (countsObj?["submitted"] as? Int) ?? 0,
            contacting: (countsObj?["contacting"] as? Int) ?? 0,
            hired: (countsObj?["hired"] as? Int) ?? 0,
            notEligible: (countsObj?["not_eligible"] as? Int) ?? 0
        )

        let rawItems = (json["items"] as? [[String: Any]]) ?? []
        let items = rawItems.map { parseReferralItem($0) }

        let rawJobs = (json["active_jobs"] as? [[String: Any]]) ?? []
        let activeJobs = rawJobs.compactMap { j -> WorkerReferralActiveJob? in
            guard let briefId = (j["brief_id"] as? String)?.nilIfEmpty else { return nil }
            return WorkerReferralActiveJob(
                briefId: briefId,
                publicSlug: (j["public_slug"] as? String) ?? "",
                jobTitle: (j["job_title"] as? String) ?? "",
                projectId: (j["project_id"] as? String) ?? "",
                projectName: (j["project_name"] as? String) ?? ""
            )
        }

        return WorkerReferralsPage(
            workerAccountId: (json["worker_account_id"] as? String) ?? "",
            referralCode: (json["referral_code"] as? String) ?? "",
            shareBaseUrl: (json["share_base_url"] as? String)?.nilIfEmpty ?? PortalEnvironment.defaultBaseUrl,
            counts: counts,
            total: (json["total"] as? Int) ?? items.count,
            limit: max(1, (json["limit"] as? Int) ?? 30),
            offset: max(0, (json["offset"] as? Int) ?? 0),
            items: items,
            activeJobs: activeJobs
        )
    }

    static func parseReferralCreateEnvelope(_ json: [String: Any]) throws -> WorkerReferralCreateResult {
        guard let refObj = json["referral"] as? [String: Any] else {
            throw PortalApiError(
                statusCode: 200,
                backendCode: "CONTRACT_INVALID",
                message: "Thiếu dữ liệu giới thiệu từ máy chủ."
            )
        }
        return WorkerReferralCreateResult(
            idempotentReplay: (json["idempotent_replay"] as? Bool) ?? false,
            referral: parseReferralItem(refObj)
        )
    }

    static func parseReferralItem(_ obj: [String: Any]) -> WorkerReferralItem {
        WorkerReferralItem(
            referralId: (obj["referral_id"] as? String) ?? "",
            sourceMode: (obj["source_mode"] as? String) ?? "DIRECT_FORM",
            candidateName: (obj["candidate_name"] as? String) ?? "",
            candidatePhoneMasked: (obj["candidate_phone_masked"] as? String) ?? "",
            briefId: (obj["brief_id"] as? String)?.nilIfEmpty,
            jobTitle: (obj["job_title"] as? String)?.nilIfEmpty,
            projectId: (obj["project_id"] as? String)?.nilIfEmpty,
            projectName: (obj["project_name"] as? String)?.nilIfEmpty,
            progressStatus: (obj["progress_status"] as? String) ?? "SUBMITTED",
            note: (obj["note"] as? String)?.nilIfEmpty,
            createdAt: (obj["created_at"] as? String) ?? "",
            updatedAt: (obj["updated_at"] as? String) ?? ""
        )
    }
}

// MARK: - Worker Salary Advances

enum WorkerSalaryAdvanceStatusTone: Equatable {
    case success
    case info
    case warning
    case danger
    case neutral
}

struct WorkerSalaryAdvanceStatusBadge: Equatable {
    let label: String
    let tone: WorkerSalaryAdvanceStatusTone
}

struct WorkerSalaryAdvanceEvidencePhoto: Equatable, Identifiable {
    let version: Int
    let evidenceKind: String
    let mimeType: String
    let sizeBytes: Int
    let uploadedAt: String?
    let previewUrl: String?

    var id: Int { version }
}

struct WorkerSalaryAdvanceItem: Equatable, Identifiable {
    let requestId: String
    let voucherCode: String
    let workerEntryId: String?
    let employeeCode: String?
    let projectId: String?
    let projectName: String?
    let requestedAmountVnd: String
    let paymentMethod: String
    let requestState: String
    let evidenceReviewState: String?
    let isDisbursed: Bool
    let disbursedAt: String?
    let decidedAt: String?
    let createdAt: String?
    let effectiveDate: String?
    let evidencePhotos: [WorkerSalaryAdvanceEvidencePhoto]

    var id: String { requestId }
}

struct WorkerSalaryAdvanceSummary: Equatable {
    let totalCount: Int
    let approvedCount: Int
    let approvedAmountVnd: String
    let disbursedCount: Int
    let disbursedAmountVnd: String
    let pendingCount: Int
    let thisMonthAmountVnd: String

    static let zero = WorkerSalaryAdvanceSummary(
        totalCount: 0,
        approvedCount: 0,
        approvedAmountVnd: "0",
        disbursedCount: 0,
        disbursedAmountVnd: "0",
        pendingCount: 0,
        thisMonthAmountVnd: "0"
    )
}

struct WorkerSalaryAdvancePage: Equatable {
    let ok: Bool
    let workerAccountId: String
    let page: Int
    let pageSize: Int
    let total: Int
    let month: String?
    let availableMonths: [String]
    let summary: WorkerSalaryAdvanceSummary
    let items: [WorkerSalaryAdvanceItem]
}

struct WorkerSalaryAdvanceDisplaySummary: Equatable {
    let disbursedCount: Int
    let disbursedAmountVnd: String
    let waitingCount: Int
    let waitingAmountVnd: String
    let rejectedOrClosedCount: Int
    let totalSlipCount: Int
    let lifetimeDisbursedAmountVnd: String?

    var shouldShowLifetimeDisbursedCard: Bool {
        guard let lifetimeStr = lifetimeDisbursedAmountVnd else { return false }
        let lifetime = PartnerFinanceFormatters.parseMinorDecimal(lifetimeStr) ?? 0
        let period = PartnerFinanceFormatters.parseMinorDecimal(disbursedAmountVnd) ?? 0
        return lifetime > period
    }

    var secondaryRightTitle: String {
        shouldShowLifetimeDisbursedCard ? "Tổng đã nhận" : "Tổng phiếu"
    }

    var secondaryRightValue: String {
        if shouldShowLifetimeDisbursedCard, let lifetimeStr = lifetimeDisbursedAmountVnd {
            return PartnerFinanceFormatters.formatVndMinor(lifetimeStr)
        }
        return "\(totalSlipCount) phiếu"
    }

    var secondaryRightSubtitle: String {
        if shouldShowLifetimeDisbursedCard {
            return "Tất cả các tháng"
        }
        if rejectedOrClosedCount > 0 {
            return "\(rejectedOrClosedCount) không duyệt/khác"
        }
        if totalSlipCount == 0 {
            return "Chưa có phiếu"
        }
        return "\(disbursedCount) đã nhận"
    }

    var waitingDisplayValue: String {
        if waitingCount == 0 {
            return "0 phiếu"
        }
        let waitingDec = PartnerFinanceFormatters.parseMinorDecimal(waitingAmountVnd) ?? 0
        if waitingDec > 0 {
            return PartnerFinanceFormatters.formatVndMinor(waitingAmountVnd)
        }
        return "\(waitingCount) phiếu"
    }

    var waitingDisplaySubtitle: String {
        if waitingCount == 0 {
            return "Không có phiếu chờ"
        }
        let waitingDec = PartnerFinanceFormatters.parseMinorDecimal(waitingAmountVnd) ?? 0
        if waitingDec > 0 {
            return "\(waitingCount) phiếu đang chờ"
        }
        return "Chờ duyệt / chờ chi"
    }

    static let zero = WorkerSalaryAdvanceDisplaySummary(
        disbursedCount: 0,
        disbursedAmountVnd: "0",
        waitingCount: 0,
        waitingAmountVnd: "0",
        rejectedOrClosedCount: 0,
        totalSlipCount: 0,
        lifetimeDisbursedAmountVnd: nil
    )
}

enum WorkerSalaryAdvanceContract {
    static let effectiveDateLabel = "Ngày ứng"
    static let disbursedCardTitle = "Đã nhận tiền"
    static let waitingCardTitle = "Đang chờ nhận"
    static let lifetimeDisbursedCardTitle = "Tổng đã nhận"
    static let totalSlipsCardTitle = "Tổng phiếu"

    private static let closedNonDisbursedStates: Set<String> = [
        "REJECTED",
        "CANCELLED",
        "CANCELED",
        "VOIDED",
        "HANDLED_EXTERNALLY"
    ]

    private static let monthRegex = try! NSRegularExpression(pattern: "^\\d{4}-(0[1-9]|1[0-2])$")
    private static let safePathIdRegex = try! NSRegularExpression(pattern: "^[A-Za-z0-9._-]{1,128}$")
    private static let integerStringRegex = try! NSRegularExpression(pattern: "^[+-]?[0-9]+$")
    private static let decimalZeroStringRegex = try! NSRegularExpression(pattern: "^([+-]?[0-9]+)\\.0+$")

    static func isValidMonth(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let range = NSRange(location: 0, length: trimmed.utf16.count)
        return monthRegex.firstMatch(in: trimmed, range: range) != nil
    }

    static func isSafePathSegment(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != ".", trimmed != ".." else { return false }
        let range = NSRange(location: 0, length: trimmed.utf16.count)
        return safePathIdRegex.firstMatch(in: trimmed, range: range) != nil
    }

    static func normalizeVndAmountString(_ value: Any?) -> String {
        guard let value, !(value is NSNull) else { return "0" }
        if let str = value as? String {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return "0" }
            let range = NSRange(location: 0, length: trimmed.utf16.count)
            if integerStringRegex.firstMatch(in: trimmed, range: range) != nil {
                return stripLeadingZeros(trimmed)
            }
            if let m = decimalZeroStringRegex.firstMatch(in: trimmed, range: range),
               let intRange = Range(m.range(at: 1), in: trimmed) {
                return stripLeadingZeros(String(trimmed[intRange]))
            }
            return "0"
        }
        if let num = value as? NSNumber {
            // Reject booleans masquerading as NSNumber on Apple platforms
            if CFGetTypeID(num) == CFBooleanGetTypeID() {
                return "0"
            }
            let doubleValue = num.doubleValue
            guard doubleValue.isFinite else { return "0" }
            let rounded = doubleValue.rounded()
            return String(format: "%.0f", rounded)
        }
        return "0"
    }

    private static func stripLeadingZeros(_ signedInt: String) -> String {
        var body = signedInt
        let isNegative = body.hasPrefix("-")
        if isNegative || body.hasPrefix("+") {
            body.removeFirst()
        }
        let stripped = body.drop(while: { $0 == "0" })
        if stripped.isEmpty {
            return "0"
        }
        return isNegative ? "-\(stripped)" : String(stripped)
    }

    private static func parseInt(_ value: Any?, defaultValue: Int) -> Int {
        guard let value, !(value is NSNull) else { return defaultValue }
        if let intVal = value as? Int {
            return intVal
        }
        if let num = value as? NSNumber {
            if CFGetTypeID(num) == CFBooleanGetTypeID() {
                return defaultValue
            }
            return num.intValue
        }
        if let str = value as? String,
           let parsed = Int(str.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return parsed
        }
        return defaultValue
    }

    static func buildSalaryAdvancesPath(
        month: String? = nil,
        page: Int = 1,
        pageSize: Int = 25
    ) throws -> String {
        let safePage = min(max(page, 1), 1000)
        let safeSize = min(max(pageSize, 1), 100)
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "page", value: "\(safePage)"),
            URLQueryItem(name: "page_size", value: "\(safeSize)")
        ]

        if let rawMonth = month?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawMonth.isEmpty,
           rawMonth.uppercased() != "ALL" {
            guard isValidMonth(rawMonth) else {
                throw PortalApiError(
                    statusCode: 400,
                    backendCode: "INVALID_MONTH",
                    field: "month",
                    message: "Tháng lọc không hợp lệ (định dạng YYYY-MM)."
                )
            }
            queryItems.insert(URLQueryItem(name: "month", value: rawMonth), at: 0)
        }

        var comps = URLComponents()
        comps.path = "/api/worker/salary-advances"
        comps.queryItems = queryItems
        return comps.string ?? "/api/worker/salary-advances?page=\(safePage)&page_size=\(safeSize)"
    }

    static func buildEvidencePreviewPath(requestId: String, version: Int) throws -> String {
        let trimmedId = requestId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isSafePathSegment(trimmedId) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "SALARY_ADVANCE_REQUEST_ID_INVALID",
                message: "Mã phiếu ứng lương không hợp lệ."
            )
        }
        guard version >= 1 else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "SALARY_ADVANCE_EVIDENCE_VERSION_INVALID",
                message: "Phiên bản ảnh chứng từ không hợp lệ."
            )
        }
        return "/api/worker/salary-advances/\(trimmedId)/evidence/\(version)/preview"
    }

    static func formatSalaryAdvanceMonthLabel(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.uppercased() != "ALL" else {
            return "Tất cả"
        }
        guard isValidMonth(trimmed) else {
            return trimmed
        }
        let parts = trimmed.split(separator: "-")
        guard parts.count == 2 else { return trimmed }
        return "Tháng \(parts[1])/\(parts[0])"
    }

    static func resolveSalaryAdvanceStatusBadge(_ item: WorkerSalaryAdvanceItem) -> WorkerSalaryAdvanceStatusBadge {
        if item.isDisbursed {
            return WorkerSalaryAdvanceStatusBadge(label: "Đã nhận tiền", tone: .success)
        }
        let state = item.requestState.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch state {
        case "APPROVED":
            return WorkerSalaryAdvanceStatusBadge(label: "Đã duyệt · Chờ chi", tone: .info)
        case "OPEN", "NEEDS_INFO":
            return WorkerSalaryAdvanceStatusBadge(label: "Đang xử lý", tone: .warning)
        case "REJECTED":
            return WorkerSalaryAdvanceStatusBadge(label: "Không được duyệt", tone: .danger)
        case "HANDLED_EXTERNALLY":
            return WorkerSalaryAdvanceStatusBadge(label: "Xử lý ngoài hệ thống", tone: .neutral)
        default:
            return WorkerSalaryAdvanceStatusBadge(label: "Đang cập nhật", tone: .neutral)
        }
    }

    static func formatPaymentMethodLabel(_ raw: String) -> String {
        let norm = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch norm {
        case "BANK_TRANSFER", "TRANSFER", "BANK":
            return "Chuyển khoản"
        case "CASH":
            return "Tiền mặt"
        default:
            return norm.nilIfEmpty ?? "Khác"
        }
    }

    static func formatEvidenceKindLabel(_ raw: String) -> String {
        let norm = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch norm {
        case "BANK_TRANSFER_RECEIPT", "TRANSFER_RECEIPT", "BANK_RECEIPT", "TRANSFER_BILL", "BANK_TRANSFER_PROOF":
            return "Bill chuyển khoản"
        case "CASH_HANDOVER_PHOTO", "CASH_RECEIPT", "CASH_HANDOVER", "CASH_PROOF":
            return "Ảnh nhận tiền mặt"
        default:
            if norm.contains("TRANSFER") || norm.contains("BANK") {
                return "Bill chuyển khoản"
            }
            if norm.contains("CASH") {
                return "Ảnh nhận tiền mặt"
            }
            return "Ảnh chứng từ"
        }
    }

    static func formatEvidenceReviewStateLabel(_ raw: String?) -> String? {
        guard let norm = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
              !norm.isEmpty else {
            return nil
        }
        switch norm {
        case "REVIEWED", "VERIFIED", "APPROVED":
            return "Đã đối chiếu chứng từ"
        case "PENDING", "UNREVIEWED":
            return "Đang đối chiếu chứng từ"
        default:
            return nil
        }
    }

    static func resolveDefaultMonth(
        availableMonths: [String],
        currentMonthVn: String = PartnerFinanceFormatters.currentYearMonthVn()
    ) -> String? {
        let valid = availableMonths.filter { isValidMonth($0) }
        guard !valid.isEmpty else { return nil }
        if valid.contains(currentMonthVn) {
            return currentMonthVn
        }
        return valid.max()
    }

    static func decimalToPlainIntegerString(_ value: Decimal) -> String {
        var rounded = Decimal()
        var mutable = value
        NSDecimalRound(&rounded, &mutable, 0, .plain)
        let str = NSDecimalNumber(decimal: rounded).stringValue
        return stripLeadingZeros(str)
    }

    static func computeDisplaySummary(
        items: [WorkerSalaryAdvanceItem],
        totalItemsInPeriod: Int,
        serverSummary: WorkerSalaryAdvanceSummary,
        selectedMonth: String?,
        lifetimeDisbursedAmountVnd: String?
    ) -> WorkerSalaryAdvanceDisplaySummary {
        let normalizedLifetime: String? = (selectedMonth != nil) ? lifetimeDisbursedAmountVnd : nil

        let allItemsLoaded = (!items.isEmpty && items.count >= totalItemsInPeriod)
            || (items.isEmpty && totalItemsInPeriod == 0)

        if allItemsLoaded {
            var disbursedCount = 0
            var disbursedAmount = Decimal(0)
            var waitingCount = 0
            var waitingAmount = Decimal(0)
            var rejectedOrClosedCount = 0

            for item in items {
                let amount = PartnerFinanceFormatters.parseMinorDecimal(item.requestedAmountVnd) ?? 0
                if item.isDisbursed {
                    disbursedCount += 1
                    disbursedAmount += amount
                } else {
                    let state = item.requestState.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                    if closedNonDisbursedStates.contains(state) {
                        rejectedOrClosedCount += 1
                    } else {
                        waitingCount += 1
                        waitingAmount += amount
                    }
                }
            }

            return WorkerSalaryAdvanceDisplaySummary(
                disbursedCount: disbursedCount,
                disbursedAmountVnd: decimalToPlainIntegerString(disbursedAmount),
                waitingCount: waitingCount,
                waitingAmountVnd: decimalToPlainIntegerString(waitingAmount),
                rejectedOrClosedCount: rejectedOrClosedCount,
                totalSlipCount: items.count,
                lifetimeDisbursedAmountVnd: normalizedLifetime
            )
        }

        // Paginated fallback: keep waiting strictly disjoint from disbursed
        let disbursedCount = max(0, serverSummary.disbursedCount)
        let disbursedDec = PartnerFinanceFormatters.parseMinorDecimal(serverSummary.disbursedAmountVnd) ?? 0
        let approvedNotDisbursedCount = max(0, serverSummary.approvedCount - disbursedCount)
        let approvedDec = PartnerFinanceFormatters.parseMinorDecimal(serverSummary.approvedAmountVnd) ?? 0
        let approvedNotDisbursedAmount = max(Decimal(0), approvedDec - disbursedDec)
        let waitingCount = max(0, serverSummary.pendingCount) + approvedNotDisbursedCount
        let totalSlipCount = max(serverSummary.totalCount, totalItemsInPeriod)
        let rejectedOrClosedCount = max(0, totalSlipCount - disbursedCount - waitingCount)

        return WorkerSalaryAdvanceDisplaySummary(
            disbursedCount: disbursedCount,
            disbursedAmountVnd: decimalToPlainIntegerString(disbursedDec),
            waitingCount: waitingCount,
            waitingAmountVnd: decimalToPlainIntegerString(approvedNotDisbursedAmount),
            rejectedOrClosedCount: rejectedOrClosedCount,
            totalSlipCount: totalSlipCount,
            lifetimeDisbursedAmountVnd: normalizedLifetime
        )
    }

    static func parsePage(_ json: [String: Any]) -> WorkerSalaryAdvancePage {
        let summaryObj = json["summary"] as? [String: Any]
        let summary = WorkerSalaryAdvanceSummary(
            totalCount: max(0, parseInt(summaryObj?["total_count"], defaultValue: 0)),
            approvedCount: max(0, parseInt(summaryObj?["approved_count"], defaultValue: 0)),
            approvedAmountVnd: normalizeVndAmountString(summaryObj?["approved_amount_vnd"]),
            disbursedCount: max(0, parseInt(summaryObj?["disbursed_count"], defaultValue: 0)),
            disbursedAmountVnd: normalizeVndAmountString(summaryObj?["disbursed_amount_vnd"]),
            pendingCount: max(0, parseInt(summaryObj?["pending_count"], defaultValue: 0)),
            thisMonthAmountVnd: normalizeVndAmountString(summaryObj?["this_month_amount_vnd"])
        )

        let rawMonths = (json["available_months"] as? [Any]) ?? []
        var seenMonths = Set<String>()
        let availableMonths = rawMonths.compactMap { entry -> String? in
            guard let s = (entry as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  isValidMonth(s),
                  seenMonths.insert(s).inserted else {
                return nil
            }
            return s
        }.sorted(by: >)

        let rawItems = (json["items"] as? [[String: Any]]) ?? []
        let items = rawItems.map { parseItem($0) }

        let parsedMonth = (json["month"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty

        return WorkerSalaryAdvancePage(
            ok: (json["ok"] as? Bool) ?? true,
            workerAccountId: (json["worker_account_id"] as? String) ?? "",
            page: max(1, parseInt(json["page"], defaultValue: 1)),
            pageSize: max(1, parseInt(json["page_size"], defaultValue: 25)),
            total: max(0, parseInt(json["total"], defaultValue: items.count)),
            month: parsedMonth,
            availableMonths: availableMonths,
            summary: summary,
            items: items
        )
    }

    static func parseItem(_ obj: [String: Any]) -> WorkerSalaryAdvanceItem {
        let rawPhotos = (obj["evidence_photos"] as? [[String: Any]]) ?? []
        let photos = rawPhotos.compactMap { p -> WorkerSalaryAdvanceEvidencePhoto? in
            let version = parseInt(p["version"], defaultValue: 0)
            guard version >= 1 else { return nil }
            return WorkerSalaryAdvanceEvidencePhoto(
                version: version,
                evidenceKind: (p["evidence_kind"] as? String) ?? "",
                mimeType: (p["mime_type"] as? String)?.nilIfEmpty ?? "image/jpeg",
                sizeBytes: max(0, parseInt(p["size_bytes"], defaultValue: 0)),
                uploadedAt: (p["uploaded_at"] as? String)?.nilIfEmpty,
                previewUrl: (p["preview_url"] as? String)?.nilIfEmpty
            )
        }.sorted { $0.version > $1.version }

        return WorkerSalaryAdvanceItem(
            requestId: (obj["request_id"] as? String) ?? "",
            voucherCode: (obj["voucher_code"] as? String)?.nilIfEmpty ?? "—",
            workerEntryId: (obj["worker_entry_id"] as? String)?.nilIfEmpty,
            employeeCode: (obj["employee_code"] as? String)?.nilIfEmpty,
            projectId: (obj["project_id"] as? String)?.nilIfEmpty,
            projectName: (obj["project_name"] as? String)?.nilIfEmpty,
            requestedAmountVnd: normalizeVndAmountString(obj["requested_amount_vnd"]),
            paymentMethod: (obj["payment_method"] as? String) ?? "",
            requestState: (obj["request_state"] as? String) ?? "UNKNOWN",
            evidenceReviewState: (obj["evidence_review_state"] as? String)?.nilIfEmpty,
            isDisbursed: (obj["is_disbursed"] as? Bool) ?? false,
            disbursedAt: (obj["disbursed_at"] as? String)?.nilIfEmpty,
            decidedAt: (obj["decided_at"] as? String)?.nilIfEmpty,
            createdAt: (obj["created_at"] as? String)?.nilIfEmpty,
            effectiveDate: (obj["effective_date"] as? String)?.nilIfEmpty,
            evidencePhotos: photos
        )
    }
}
