import Foundation

// MARK: - Push Notification Models & Forward-Compatible Codable DTOs

enum NotificationCampaignCategory: String, Equatable {
    case hotJob = "HOT_JOB"
    case benefitPromo = "BENEFIT_PROMO"
    case eventNews = "EVENT_NEWS"
    case referralBonus = "REFERRAL_BONUS"
    case other = "OTHER"

    static func fromRaw(_ raw: String?) -> NotificationCampaignCategory {
        guard let norm = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
              !norm.isEmpty else {
            return .other
        }
        return NotificationCampaignCategory(rawValue: norm) ?? .other
    }

    var label: String {
        switch self {
        case .hotJob: return "Việc hot"
        case .benefitPromo: return "Ưu đãi & Thưởng"
        case .eventNews: return "Tin mới"
        case .referralBonus: return "Thưởng giới thiệu"
        case .other: return "Thông báo"
        }
    }

    var systemImage: String {
        switch self {
        case .hotJob: return "flame.fill"
        case .benefitPromo: return "gift.fill"
        case .eventNews: return "megaphone.fill"
        case .referralBonus: return "person.2.fill"
        case .other: return "bell.fill"
        }
    }
}

struct PublicJobNotificationItem: Codable, Equatable, Identifiable {
    let campaignId: String
    let title: String
    let body: String
    let category: String
    let imageUrl: String?
    let ctaLabel: String?
    let deepLinkPath: String?
    let linkedPostId: String?
    let sentAt: String?
    let createdAt: String?
    let expiresAt: String?

    var id: String { campaignId }

    var resolvedCategory: NotificationCampaignCategory {
        NotificationCampaignCategory.fromRaw(category)
    }

    var effectiveTimestamp: String? {
        sentAt?.nilIfEmpty ?? createdAt?.nilIfEmpty
    }

    enum CodingKeys: String, CodingKey {
        case campaignId = "campaign_id"
        case id
        case title
        case body
        case category
        case imageUrl = "image_url"
        case ctaLabel = "cta_label"
        case deepLinkPath = "deep_link_path"
        case linkedPostId = "linked_post_id"
        case sentAt = "sent_at"
        case createdAt = "created_at"
        case expiresAt = "expires_at"
    }

    init(
        campaignId: String,
        title: String,
        body: String,
        category: String = "HOT_JOB",
        imageUrl: String? = nil,
        ctaLabel: String? = nil,
        deepLinkPath: String? = nil,
        linkedPostId: String? = nil,
        sentAt: String? = nil,
        createdAt: String? = nil,
        expiresAt: String? = nil
    ) {
        self.campaignId = campaignId
        self.title = title
        self.body = body
        self.category = category
        self.imageUrl = imageUrl
        self.ctaLabel = ctaLabel
        self.deepLinkPath = deepLinkPath
        self.linkedPostId = linkedPostId
        self.sentAt = sentAt
        self.createdAt = createdAt
        self.expiresAt = expiresAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let primaryId = (try? c.decodeIfPresent(String.self, forKey: .campaignId))?.nilIfEmpty
        let fallbackId = (try? c.decodeIfPresent(String.self, forKey: .id))?.nilIfEmpty
        campaignId = primaryId ?? fallbackId ?? UUID().uuidString.lowercased()
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        body = (try? c.decodeIfPresent(String.self, forKey: .body)) ?? ""
        category = ((try? c.decodeIfPresent(String.self, forKey: .category)) ?? "HOT_JOB").uppercased()
        imageUrl = (try? c.decodeIfPresent(String.self, forKey: .imageUrl))?.nilIfEmpty
        ctaLabel = (try? c.decodeIfPresent(String.self, forKey: .ctaLabel))?.nilIfEmpty
        deepLinkPath = (try? c.decodeIfPresent(String.self, forKey: .deepLinkPath))?.nilIfEmpty
        linkedPostId = (try? c.decodeIfPresent(String.self, forKey: .linkedPostId))?.nilIfEmpty
        sentAt = (try? c.decodeIfPresent(String.self, forKey: .sentAt))?.nilIfEmpty
        createdAt = (try? c.decodeIfPresent(String.self, forKey: .createdAt))?.nilIfEmpty
        expiresAt = (try? c.decodeIfPresent(String.self, forKey: .expiresAt))?.nilIfEmpty
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(campaignId, forKey: .campaignId)
        try c.encode(title, forKey: .title)
        try c.encode(body, forKey: .body)
        try c.encode(category, forKey: .category)
        try c.encodeIfPresent(imageUrl, forKey: .imageUrl)
        try c.encodeIfPresent(ctaLabel, forKey: .ctaLabel)
        try c.encodeIfPresent(deepLinkPath, forKey: .deepLinkPath)
        try c.encodeIfPresent(linkedPostId, forKey: .linkedPostId)
        try c.encodeIfPresent(sentAt, forKey: .sentAt)
        try c.encodeIfPresent(createdAt, forKey: .createdAt)
        try c.encodeIfPresent(expiresAt, forKey: .expiresAt)
    }
}

struct PublicJobNotificationsPage: Equatable {
    let items: [PublicJobNotificationItem]
    let total: Int
    let hasMore: Bool
}

struct WorkerPersonalNotificationItem: Codable, Equatable, Identifiable {
    let notificationId: String
    let eventType: String
    let title: String
    let body: String
    let deepLinkPath: String?
    let readAt: String?
    let isRead: Bool
    let createdAt: String?

    var id: String { notificationId }

    enum CodingKeys: String, CodingKey {
        case notificationId = "notification_id"
        case id
        case eventType = "event_type"
        case title
        case body
        case deepLinkPath = "deep_link_path"
        case readAt = "read_at"
        case isRead = "is_read"
        case createdAt = "created_at"
    }

    init(
        notificationId: String,
        eventType: String = "GENERAL",
        title: String,
        body: String,
        deepLinkPath: String? = nil,
        readAt: String? = nil,
        isRead: Bool? = nil,
        createdAt: String? = nil
    ) {
        self.notificationId = notificationId
        self.eventType = eventType
        self.title = title
        self.body = body
        self.deepLinkPath = deepLinkPath
        self.readAt = readAt
        self.isRead = isRead ?? (readAt?.nilIfEmpty != nil)
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let primaryId = (try? c.decodeIfPresent(String.self, forKey: .notificationId))?.nilIfEmpty
        let fallbackId = (try? c.decodeIfPresent(String.self, forKey: .id))?.nilIfEmpty
        notificationId = primaryId ?? fallbackId ?? UUID().uuidString.lowercased()
        eventType = ((try? c.decodeIfPresent(String.self, forKey: .eventType)) ?? "GENERAL").uppercased()
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        body = (try? c.decodeIfPresent(String.self, forKey: .body)) ?? ""
        deepLinkPath = (try? c.decodeIfPresent(String.self, forKey: .deepLinkPath))?.nilIfEmpty
        readAt = (try? c.decodeIfPresent(String.self, forKey: .readAt))?.nilIfEmpty
        isRead = (try? c.decodeIfPresent(Bool.self, forKey: .isRead)) ?? (readAt?.nilIfEmpty != nil)
        createdAt = (try? c.decodeIfPresent(String.self, forKey: .createdAt))?.nilIfEmpty
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(notificationId, forKey: .notificationId)
        try c.encode(eventType, forKey: .eventType)
        try c.encode(title, forKey: .title)
        try c.encode(body, forKey: .body)
        try c.encodeIfPresent(deepLinkPath, forKey: .deepLinkPath)
        try c.encodeIfPresent(readAt, forKey: .readAt)
        try c.encode(isRead, forKey: .isRead)
        try c.encodeIfPresent(createdAt, forKey: .createdAt)
    }
}

struct WorkerPersonalNotificationsPage: Equatable {
    let items: [WorkerPersonalNotificationItem]
    let unreadCount: Int
    let total: Int
    let hasMore: Bool
}

struct VlmbPushPayload: Equatable {
    let eventType: String?
    let deepLinkPath: String?
    let campaignId: String?
    let notificationId: String?
    let badge: Int?
    let serverHost: String?
    let alertTitle: String?
    let alertBody: String?

    static func parse(userInfo: [AnyHashable: Any]) -> VlmbPushPayload? {
        let aps = userInfo["aps"] as? [AnyHashable: Any]
        let eventType = trimmedString(userInfo["event_type"])
        let deepLinkPath = trimmedString(userInfo["deep_link_path"])
        let campaignId = PublicJobsContract.sanitizeCampaignId(trimmedString(userInfo["campaign_id"]))
        let notificationId = trimmedString(userInfo["notification_id"])
        let serverHost = trimmedString(userInfo["server_host"])
        let badge = parseInt(userInfo["unread_count"]) ?? parseInt(aps?["badge"])

        var alertTitle: String?
        var alertBody: String?
        if let alertDict = aps?["alert"] as? [AnyHashable: Any] {
            alertTitle = trimmedString(alertDict["title"])
            alertBody = trimmedString(alertDict["body"])
        } else if let alertStr = trimmedString(aps?["alert"]) {
            alertBody = alertStr
        }

        if eventType == nil && deepLinkPath == nil && campaignId == nil && notificationId == nil && alertTitle == nil && alertBody == nil {
            return nil
        }

        return VlmbPushPayload(
            eventType: eventType,
            deepLinkPath: deepLinkPath,
            campaignId: campaignId,
            notificationId: notificationId,
            badge: badge,
            serverHost: serverHost,
            alertTitle: alertTitle,
            alertBody: alertBody
        )
    }

    private static func trimmedString(_ raw: Any?) -> String? {
        guard let str = raw as? String else { return nil }
        let clean = str.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? nil : clean
    }

    private static func parseInt(_ raw: Any?) -> Int? {
        if let num = raw as? NSNumber {
            if CFGetTypeID(num) == CFBooleanGetTypeID() { return nil }
            return num.intValue
        }
        if let intVal = raw as? Int { return intVal }
        if let str = raw as? String { return Int(str.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }
}

struct VlmbPushRouteAction: Equatable, Identifiable {
    let id: String
    let deepLinkPath: String
    let campaignId: String?
    let notificationId: String?

    init(
        id: String = UUID().uuidString,
        deepLinkPath: String,
        campaignId: String? = nil,
        notificationId: String? = nil
    ) {
        self.id = id
        self.deepLinkPath = deepLinkPath
        self.campaignId = PublicJobsContract.sanitizeCampaignId(campaignId)
        self.notificationId = notificationId?.nilIfEmpty
    }
}

enum NotificationContract {
    static let platformIosApns = "ios_apns"
    static let pushDevicesPath = "/api/public/jobs/push-devices"
    static let publicNotificationsPath = "/api/public/jobs/notifications"
    static let workerNotificationsPath = "/api/worker/notifications"
    static let workerNotificationsReadAllPath = "/api/worker/notifications/read-all"

    static var defaultApnsEnvironment: String {
        #if DEBUG
        return "sandbox"
        #else
        return "production"
        #endif
    }

    static func encodeDeviceTokenHex(_ tokenData: Data) -> String {
        guard !tokenData.isEmpty else { return "" }
        return tokenData.map { String(format: "%02x", $0) }.joined()
    }

    private static let provinceCodeRegex = try! NSRegularExpression(pattern: "^[A-Z0-9_-]{1,32}$")

    static func sanitizeProvinceCode(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        let upper = trimmed.uppercased()
        let range = NSRange(location: 0, length: upper.utf16.count)
        guard provinceCodeRegex.firstMatch(in: upper, range: range) != nil else { return nil }
        return upper
    }

    static func buildPushDeviceUpsertPayload(
        deviceId: String,
        pushTokenHex: String,
        apnsEnvironment: String = defaultApnsEnvironment,
        appBundleId: String = PortalEnvironment.appIdHeaderValue,
        appVersion: String = PortalEnvironment.appVersionHeaderValue,
        optInPromo: Bool,
        optInPersonal: Bool,
        preferredProvinceCode: String? = nil,
        preferredProvinceId: String? = nil
    ) -> [String: Any] {
        var payload: [String: Any] = [
            "platform": platformIosApns,
            "device_id": deviceId.trimmingCharacters(in: .whitespacesAndNewlines),
            "push_token": pushTokenHex.trimmingCharacters(in: .whitespacesAndNewlines),
            "apns_environment": apnsEnvironment,
            "app_bundle_id": appBundleId,
            "app_version": appVersion,
            "opt_in_promo": optInPromo,
            "opt_in_personal": optInPersonal
        ]
        if let provinceId = preferredProvinceId?.nilIfEmpty {
            payload["preferred_province_id"] = provinceId
        }
        if let provinceCode = sanitizeProvinceCode(preferredProvinceCode) {
            payload["preferred_province_code"] = provinceCode
        }
        return payload
    }

    static func buildPublicNotificationsPath(
        provinceCode: String? = nil,
        provinceId: String? = nil,
        limit: Int = 20,
        offset: Int = 0
    ) -> String {
        let safeLimit = min(max(limit, 1), 50)
        let safeOffset = max(offset, 0)
        var comps = URLComponents()
        comps.path = publicNotificationsPath
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: "\(safeLimit)"),
            URLQueryItem(name: "offset", value: "\(safeOffset)")
        ]
        if let pId = provinceId?.nilIfEmpty {
            queryItems.append(URLQueryItem(name: "province_id", value: pId))
        }
        if let pCode = sanitizeProvinceCode(provinceCode) {
            queryItems.append(URLQueryItem(name: "province_code", value: pCode))
        }
        comps.queryItems = queryItems
        return comps.string ?? publicNotificationsPath
    }

    static func buildTrackOpenPath(campaignId: String) throws -> String {
        guard let cleanId = PublicJobsContract.sanitizeCampaignId(campaignId) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "INVALID_CAMPAIGN_ID",
                message: "Mã chiến dịch thông báo không hợp lệ."
            )
        }
        return "\(publicNotificationsPath)/\(cleanId)/track-open"
    }

    static func buildWorkerNotificationsPath(limit: Int = 20, offset: Int = 0) -> String {
        let safeLimit = min(max(limit, 1), 50)
        let safeOffset = max(offset, 0)
        return "\(workerNotificationsPath)?limit=\(safeLimit)&offset=\(safeOffset)"
    }

    static func buildWorkerNotificationReadPath(notificationId: String) throws -> String {
        let trimmed = notificationId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed != ".",
              trimmed != "..",
              trimmed.range(of: "^[A-Za-z0-9._-]{1,128}$", options: .regularExpression) != nil else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "INVALID_NOTIFICATION_ID",
                message: "Mã thông báo không hợp lệ."
            )
        }
        return "\(workerNotificationsPath)/\(trimmed)/read"
    }

    static func parsePublicNotificationsEnvelope(_ json: [String: Any]) -> PublicJobNotificationsPage {
        let container = (json["data"] as? [String: Any]) ?? json
        let rawItems = (container["items"] as? [[String: Any]])
            ?? (container["campaigns"] as? [[String: Any]])
            ?? []
        let items: [PublicJobNotificationItem] = rawItems.compactMap { obj in
            guard let data = try? JSONSerialization.data(withJSONObject: obj) else { return nil }
            return try? JSONDecoder().decode(PublicJobNotificationItem.self, from: data)
        }
        let total = parseInt(container["total"]) ?? items.count
        let hasMore = (container["has_more"] as? Bool) ?? (items.count < total)
        return PublicJobNotificationsPage(items: items, total: max(total, items.count), hasMore: hasMore)
    }

    static func parseWorkerNotificationsEnvelope(_ json: [String: Any]) -> WorkerPersonalNotificationsPage {
        let container = (json["data"] as? [String: Any]) ?? json
        let rawItems = (container["items"] as? [[String: Any]])
            ?? (container["notifications"] as? [[String: Any]])
            ?? []
        let items: [WorkerPersonalNotificationItem] = rawItems.compactMap { obj in
            guard let data = try? JSONSerialization.data(withJSONObject: obj) else { return nil }
            return try? JSONDecoder().decode(WorkerPersonalNotificationItem.self, from: data)
        }
        let computedUnread = items.filter { !$0.isRead }.count
        let unreadCount = parseInt(container["unread_count"]) ?? parseInt(json["unread_count"]) ?? computedUnread
        let total = parseInt(container["total"]) ?? items.count
        let hasMore = (container["has_more"] as? Bool) ?? (items.count < total)
        return WorkerPersonalNotificationsPage(
            items: items,
            unreadCount: max(0, unreadCount),
            total: max(total, items.count),
            hasMore: hasMore
        )
    }

    static func eventIcon(for eventType: String) -> String {
        let norm = eventType.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if norm.contains("WORKDAY") || norm.contains("CHECK") { return "checkmark.circle.fill" }
        if norm.contains("PAYSLIP") || norm.contains("SALARY_PAID") { return "doc.text.fill" }
        if norm.contains("ADVANCE") { return "wallet.pass.fill" }
        if norm.contains("COMPLAINT") || norm.contains("DISPUTE") { return "exclamationmark.bubble.fill" }
        if norm.contains("REFERRAL") { return "person.2.fill" }
        if norm.contains("APPLY") || norm.contains("APPLICATION") { return "briefcase.fill" }
        return "bell.badge.fill"
    }

    private static func parseInt(_ raw: Any?) -> Int? {
        if let num = raw as? NSNumber {
            if CFGetTypeID(num) == CFBooleanGetTypeID() { return nil }
            return num.intValue
        }
        if let i = raw as? Int { return i }
        if let s = raw as? String { return Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }
}
