import Foundation

struct WorkerPortalProfile: Equatable {
    let workerAccountId: String
    let workerId: String?
    let workerCode: String?
    let appUserId: String
    let displayName: String
    let cccdMasked: String
    let cccdLast4: String
    let accountState: String
    let activatedAt: String?
    let mustChangePassword: Bool
    let passwordChangedAt: String?
    let verifiedEpisodeCount: Int
    let version: Int
    var cccdPlain: String?

    init(
        workerAccountId: String,
        workerId: String? = nil,
        workerCode: String? = nil,
        appUserId: String,
        displayName: String,
        cccdMasked: String,
        cccdLast4: String,
        accountState: String,
        activatedAt: String?,
        mustChangePassword: Bool,
        passwordChangedAt: String?,
        verifiedEpisodeCount: Int,
        version: Int,
        cccdPlain: String? = nil
    ) {
        self.workerAccountId = workerAccountId
        self.workerId = workerId
        self.workerCode = workerCode
        self.appUserId = appUserId
        self.displayName = displayName
        self.cccdMasked = cccdMasked
        self.cccdLast4 = cccdLast4
        self.accountState = accountState
        self.activatedAt = activatedAt
        self.mustChangePassword = mustChangePassword
        self.passwordChangedAt = passwordChangedAt
        self.verifiedEpisodeCount = verifiedEpisodeCount
        self.version = version
        self.cccdPlain = cccdPlain
    }

    var cccdDisplay: String {
        cccdPlain?.nilIfEmpty ?? cccdMasked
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
    let cccdMasked: String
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
