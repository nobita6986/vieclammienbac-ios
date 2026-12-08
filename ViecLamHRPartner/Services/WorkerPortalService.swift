import Foundation

final class WorkerPortalService {
    static let expiredPhotoNotice = "Ảnh chấm công chỉ hiển thị trong 60 ngày."

    private let httpClient: PortalHttpClient

    init(httpClient: PortalHttpClient) {
        self.httpClient = httpClient
    }

    func fetchProfile() async throws -> WorkerPortalProfile {
        let json = try await httpClient.getJson("/api/worker/profile", step: "worker_profile")
        guard let p = json["profile"] as? [String: Any] else {
            throw PortalApiError(statusCode: 200, backendCode: "CONTRACT_INVALID", message: "Thiếu thông tin hồ sơ NLĐ.")
        }
        return WorkerPortalProfile(
            workerAccountId: (p["worker_account_id"] as? String) ?? "",
            workerId: (p["worker_id"] as? String)?.nilIfEmpty,
            workerCode: (p["worker_code"] as? String)?.nilIfEmpty,
            appUserId: (p["app_user_id"] as? String) ?? "",
            displayName: ((p["display_name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            cccdMasked: (p["cccd_masked"] as? String) ?? "************",
            cccdLast4: (p["cccd_last4"] as? String) ?? "",
            accountState: (p["account_state"] as? String) ?? "ACTIVE",
            activatedAt: (p["activated_at"] as? String)?.nilIfEmpty,
            mustChangePassword: (p["must_change_password"] as? Bool) ?? false,
            passwordChangedAt: (p["password_changed_at"] as? String)?.nilIfEmpty,
            verifiedEpisodeCount: (p["verified_episode_count"] as? Int) ?? 0,
            version: (p["version"] as? Int) ?? 1,
            cccdPlain: (p["cccd"] as? String)?.nilIfEmpty
        )
    }

    func fetchEpisodes(page: Int = 1, pageSize: Int = 25) async throws -> WorkerEpisodesPage {
        let safePage = min(max(page, 1), 1000)
        let safeSize = min(max(pageSize, 1), 100)
        let json = try await httpClient.getJson("/api/worker/episodes?page=\(safePage)&page_size=\(safeSize)", step: "worker_episodes")
        let arr = (json["episodes"] as? [[String: Any]]) ?? []
        let episodes = arr.map { obj in
            WorkerEpisodeSummary(
                entryId: (obj["entry_id"] as? String) ?? "",
                linkId: (obj["link_id"] as? String) ?? "",
                employeeCode: (obj["employee_code"] as? String) ?? "",
                projectId: (obj["project_id"] as? String) ?? "",
                projectName: (obj["project_name"] as? String) ?? "",
                firstWorkDate: (obj["first_work_date"] as? String) ?? "",
                laborType: (obj["labor_type"] as? String) ?? "",
                laborTypeDisplay: (obj["labor_type_display"] as? String) ?? "",
                providerType: (obj["provider_type"] as? String) ?? "",
                employmentStatus: (obj["employment_status"] as? String) ?? "UNCONFIRMED",
                employmentStatusEffectiveDate: (obj["employment_status_effective_date"] as? String)?.nilIfEmpty,
                leaveDate: (obj["leave_date"] as? String)?.nilIfEmpty,
                verifiedAt: (obj["verified_at"] as? String) ?? "",
                entryVersion: (obj["entry_version"] as? Int) ?? 1
            )
        }
        return WorkerEpisodesPage(
            workerAccountId: (json["worker_account_id"] as? String) ?? "",
            page: max(1, (json["page"] as? Int) ?? safePage),
            pageSize: max(1, (json["page_size"] as? Int) ?? safeSize),
            total: (json["total"] as? Int) ?? episodes.count,
            episodes: episodes
        )
    }

    func fetchEpisodeDetail(entryId: String) async throws -> WorkerEpisodeDetail {
        let json = try await httpClient.getJson("/api/worker/episodes/\(entryId)", step: "worker_episode_detail")
        guard let ep = json["episode"] as? [String: Any] else {
            throw PortalApiError(statusCode: 200, backendCode: "CONTRACT_INVALID", message: "Thiếu chi tiết hồ sơ làm việc.")
        }
        let historyArr = (ep["employment_status_history"] as? [[String: Any]]) ?? []
        let history = historyArr.map { ev in
            WorkerEpisodeStatusEvent(
                eventId: (ev["event_id"] as? String) ?? "",
                status: (ev["status"] as? String) ?? "",
                effectiveDate: (ev["effective_date"] as? String)?.nilIfEmpty,
                leaveDate: (ev["leave_date"] as? String)?.nilIfEmpty,
                version: (ev["version"] as? Int) ?? 1,
                appliedAt: (ev["applied_at"] as? String) ?? ""
            )
        }
        return WorkerEpisodeDetail(
            workerAccountId: (ep["worker_account_id"] as? String) ?? "",
            entryId: (ep["entry_id"] as? String) ?? "",
            employeeCode: (ep["employee_code"] as? String) ?? "",
            projectId: (ep["project_id"] as? String) ?? "",
            projectName: (ep["project_name"] as? String) ?? "",
            firstWorkDate: (ep["first_work_date"] as? String) ?? "",
            laborTypeDisplay: (ep["labor_type_display"] as? String) ?? "",
            providerType: (ep["provider_type"] as? String) ?? "",
            recruiterName: (ep["recruiter_name"] as? String)?.nilIfEmpty,
            employmentStatus: (ep["employment_status"] as? String) ?? "UNCONFIRMED",
            employmentStatusEffectiveDate: (ep["employment_status_effective_date"] as? String)?.nilIfEmpty,
            leaveDate: (ep["leave_date"] as? String)?.nilIfEmpty,
            displayName: (ep["display_name"] as? String) ?? "",
            gender: (ep["gender"] as? String)?.nilIfEmpty,
            dateOfBirth: (ep["date_of_birth"] as? String)?.nilIfEmpty,
            cccdMasked: (ep["cccd_masked"] as? String) ?? "************",
            addressMasked: (ep["address_masked"] as? String)?.nilIfEmpty,
            phoneMasked: (ep["phone_masked"] as? String)?.nilIfEmpty,
            employmentStatusHistory: history
        )
    }

    func fetchAttendanceContext() async throws -> WorkerAttendanceContext {
        let json = try await httpClient.getJson("/api/worker/attendance/context", step: "attendance_context")
        let eligibleArr = (json["eligible_episodes"] as? [[String: Any]]) ?? []
        let eligible = eligibleArr.map { obj -> AttendanceEligibleEpisode in
            let loc = obj["location"] as? [String: Any]
            return AttendanceEligibleEpisode(
                entryId: (obj["entry_id"] as? String) ?? "",
                employeeCode: (obj["employee_code"] as? String) ?? "",
                firstWorkDate: (obj["first_work_date"] as? String) ?? "",
                projectId: (obj["project_id"] as? String) ?? "",
                projectDisplayName: (obj["project_display_name"] as? String) ?? "",
                projectVersion: (obj["project_version"] as? Int) ?? 1,
                location: AttendanceProjectLocation(
                    address: (loc?["address"] as? String)?.nilIfEmpty,
                    latitude: loc?["latitude"] as? Double,
                    longitude: loc?["longitude"] as? Double,
                    radiusMeters: (loc?["radius_meters"] as? Int) ?? 200,
                    confirmedAt: (loc?["confirmed_at"] as? String)?.nilIfEmpty
                )
            )
        }

        let ineligibleArr = (json["ineligible_episodes"] as? [[String: Any]]) ?? []
        let ineligible = ineligibleArr.map { obj in
            AttendanceIneligibleEpisode(
                entryId: (obj["entry_id"] as? String) ?? "",
                employeeCode: (obj["employee_code"] as? String) ?? "",
                projectId: (obj["project_id"] as? String) ?? "",
                projectDisplayName: (obj["project_display_name"] as? String) ?? "",
                firstWorkDate: (obj["first_work_date"] as? String) ?? "",
                latestStatus: (obj["latest_status"] as? String)?.nilIfEmpty,
                reason: (obj["reason"] as? String) ?? ""
            )
        }

        let openShift = (json["open_shift"] as? [String: Any]).map { o in
            AttendanceOpenShift(
                eventId: (o["event_id"] as? String) ?? "",
                entryId: (o["entry_id"] as? String) ?? "",
                projectId: (o["project_id"] as? String) ?? "",
                currentEntryProjectId: (o["current_entry_project_id"] as? String)?.nilIfEmpty,
                projectChangedMidShift: (o["project_changed_mid_shift"] as? Bool) ?? false,
                checkoutAllowed: (o["checkout_allowed"] as? Bool) ?? true,
                shiftBusinessDate: (o["shift_business_date"] as? String) ?? "",
                recordedAt: (o["recorded_at"] as? String) ?? ""
            )
        }

        let staleOpenShift = (json["stale_open_shift"] as? [String: Any]).map { s in
            AttendanceStaleOpenShift(
                eventId: (s["event_id"] as? String) ?? "",
                entryId: (s["entry_id"] as? String) ?? "",
                projectId: (s["project_id"] as? String) ?? "",
                shiftBusinessDate: (s["shift_business_date"] as? String) ?? "",
                recordedAt: (s["recorded_at"] as? String) ?? "",
                status: (s["status"] as? String) ?? "MISSING_CHECKOUT",
                currentEntryProjectId: (s["current_entry_project_id"] as? String)?.nilIfEmpty,
                projectChangedMidShift: (s["project_changed_mid_shift"] as? Bool) ?? false
            )
        }

        let policyObj = json["gps_policy"] as? [String: Any]
        return WorkerAttendanceContext(
            workerAccountId: (json["worker_account_id"] as? String) ?? "",
            serverNow: (json["server_now"] as? String) ?? "",
            todayVn: (json["today_vn"] as? String) ?? "",
            eligibleEpisodes: eligible,
            selectionRequired: (json["selection_required"] as? Bool) ?? false,
            openShift: openShift,
            staleOpenShift: staleOpenShift,
            ineligibleEpisodes: ineligible,
            hMaxHours: (json["h_max_hours"] as? Int) ?? 16,
            photoRequired: (json["photo_required"] as? Bool) ?? true,
            gpsPolicy: AttendanceGpsPolicy(
                maxRadiusMeters: (policyObj?["max_radius_meters"] as? Int) ?? 200,
                maxAccuracyMeters: (policyObj?["max_accuracy_meters"] as? Int) ?? 50,
                maxGpsAgeSeconds: (policyObj?["max_gps_age_seconds"] as? Int) ?? 60
            )
        )
    }

    func recordAttendancePunch(_ request: WorkerAttendancePunchRequest) async throws -> WorkerAttendancePunchResult {
        let metadata: [String: Any] = [
            "client_request_id": request.clientRequestId,
            "punch_type": request.punchType,
            "latitude": request.latitude,
            "longitude": request.longitude,
            "accuracy_meters": request.accuracyMeters,
            "gps_captured_at": request.gpsCapturedAtUtc,
            "entry_id": request.entryId ?? NSNull(),
            "paired_checkin_id": request.pairedCheckinId ?? NSNull()
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let json = try await httpClient.postMultipart(
            "/api/worker/attendance/punch",
            metadataJsonData: metadataData,
            photoJpegData: request.photoJpegBytes,
            step: "punch_upload"
        )
        return WorkerAttendancePunchResult(
            eventId: (json["event_id"] as? String) ?? "",
            punchType: (json["punch_type"] as? String) ?? request.punchType,
            recordedAt: (json["recorded_at"] as? String) ?? "",
            replayed: (json["replayed"] as? Bool) ?? false
        )
    }

    func fetchAttendanceHistory(page: Int = 1) async throws -> WorkerAttendanceHistoryPage {
        let safePage = min(max(page, 1), 10000)
        let json = try await httpClient.getJson("/api/worker/attendance/history?page=\(safePage)", step: "attendance_history")
        let arr = (json["items"] as? [[String: Any]]) ?? []
        let items = arr.map { obj in
            WorkerAttendanceHistoryItem(
                eventId: (obj["event_id"] as? String) ?? "",
                checkoutEventId: (obj["checkout_event_id"] as? String)?.nilIfEmpty,
                project: (obj["project"] as? String) ?? "",
                recordedAt: (obj["recorded_at"] as? String) ?? "",
                checkoutAt: (obj["checkout_at"] as? String)?.nilIfEmpty,
                checkinPhotoState: ((obj["checkin_photo_state"] as? String) ?? "NONE").uppercased(),
                checkoutPhotoState: ((obj["checkout_photo_state"] as? String) ?? "NONE").uppercased(),
                status: ((obj["status"] as? String) ?? "OPEN").uppercased()
            )
        }
        return WorkerAttendanceHistoryPage(
            items: items,
            hasMore: (json["has_more"] as? Bool) ?? false
        )
    }

    func fetchAttendancePhoto(eventId: String) async throws -> Data {
        try await httpClient.getBytes("/api/worker/attendance/photos/\(eventId)", step: "attendance_photo")
    }
}
