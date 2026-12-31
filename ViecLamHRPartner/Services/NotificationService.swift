import Foundation

final class NotificationService {
    private let httpClient: PortalHttpClient

    init(httpClient: PortalHttpClient) {
        self.httpClient = httpClient
    }

    func upsertPushDevice(
        deviceId: String,
        pushTokenHex: String,
        apnsEnvironment: String = NotificationContract.defaultApnsEnvironment,
        appBundleId: String = PortalEnvironment.appIdHeaderValue,
        appVersion: String = PortalEnvironment.appVersionHeaderValue,
        optInPromo: Bool,
        optInPersonal: Bool,
        preferredProvinceCode: String? = nil,
        preferredProvinceId: String? = nil
    ) async throws {
        let payload = NotificationContract.buildPushDeviceUpsertPayload(
            deviceId: deviceId,
            pushTokenHex: pushTokenHex,
            apnsEnvironment: apnsEnvironment,
            appBundleId: appBundleId,
            appVersion: appVersion,
            optInPromo: optInPromo,
            optInPersonal: optInPersonal,
            preferredProvinceCode: preferredProvinceCode,
            preferredProvinceId: preferredProvinceId
        )
        _ = try await httpClient.putJson(
            NotificationContract.pushDevicesPath,
            bodyJson: payload,
            allowEmptySuccess: true,
            step: "push_device_upsert"
        )
    }

    func deletePushDevice(deviceId: String, keepGuest: Bool = true) async throws {
        var comps = URLComponents()
        comps.path = NotificationContract.pushDevicesPath
        comps.queryItems = [
            URLQueryItem(name: "platform", value: NotificationContract.platformIosApns),
            URLQueryItem(name: "device_id", value: deviceId),
            URLQueryItem(name: "keep_guest", value: keepGuest ? "true" : "false")
        ]
        let path = comps.string ?? NotificationContract.pushDevicesPath
        _ = try await httpClient.deleteJson(
            path,
            allowEmptySuccess: true,
            step: "push_device_delete"
        )
    }

    func fetchPublicNotifications(
        provinceCode: String? = nil,
        provinceId: String? = nil,
        limit: Int = 20,
        offset: Int = 0
    ) async throws -> PublicJobNotificationsPage {
        let path = NotificationContract.buildPublicNotificationsPath(
            provinceCode: provinceCode,
            provinceId: provinceId,
            limit: limit,
            offset: offset
        )
        let json = try await httpClient.getJson(path, step: "public_notifications_list")
        return NotificationContract.parsePublicNotificationsEnvelope(json)
    }

    func trackCampaignOpen(campaignId: String, deviceId: String) async throws {
        let path = try NotificationContract.buildTrackOpenPath(campaignId: campaignId)
        let payload: [String: Any] = [
            "device_id": deviceId.trimmingCharacters(in: .whitespacesAndNewlines)
        ]
        _ = try await httpClient.postJson(
            path,
            bodyJson: payload,
            allowEmptySuccess: true,
            step: "public_notification_track_open"
        )
    }

    func fetchWorkerNotifications(
        limit: Int = 20,
        offset: Int = 0
    ) async throws -> WorkerPersonalNotificationsPage {
        let path = NotificationContract.buildWorkerNotificationsPath(limit: limit, offset: offset)
        let json = try await httpClient.getJson(path, step: "worker_notifications_list")
        return NotificationContract.parseWorkerNotificationsEnvelope(json)
    }

    @discardableResult
    func markWorkerNotificationRead(notificationId: String) async throws -> Int? {
        let path = try NotificationContract.buildWorkerNotificationReadPath(notificationId: notificationId)
        let (_, json) = try await httpClient.postJson(
            path,
            bodyJson: [:],
            allowEmptySuccess: true,
            step: "worker_notification_mark_read"
        )
        if let num = json["unread_count"] as? Int {
            return max(0, num)
        }
        return nil
    }

    func markAllWorkerNotificationsRead() async throws {
        _ = try await httpClient.postJson(
            NotificationContract.workerNotificationsReadAllPath,
            bodyJson: [:],
            allowEmptySuccess: true,
            step: "worker_notification_mark_all_read"
        )
    }
}
