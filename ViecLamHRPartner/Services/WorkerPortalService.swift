import Foundation
import UIKit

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
            cccdMasked: (p["cccd_masked"] as? String)?.nilIfEmpty,
            cccdLast4: (p["cccd_last4"] as? String)?.nilIfEmpty,
            accountState: (p["account_state"] as? String) ?? "ACTIVE",
            activatedAt: (p["activated_at"] as? String)?.nilIfEmpty,
            mustChangePassword: (p["must_change_password"] as? Bool) ?? false,
            passwordChangedAt: (p["password_changed_at"] as? String)?.nilIfEmpty,
            verifiedEpisodeCount: (p["verified_episode_count"] as? Int) ?? 0,
            version: (p["version"] as? Int) ?? 1,
            cccdPlain: (p["cccd"] as? String)?.nilIfEmpty,
            loginUsername: (p["login_username"] as? String)?.nilIfEmpty,
            accountOrigin: (p["account_origin"] as? String)?.nilIfEmpty,
            registrationPhone: (p["registration_phone"] as? String)?.nilIfEmpty,
            referralCode: (p["referral_code"] as? String)?.nilIfEmpty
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
            cccdMasked: (ep["cccd_masked"] as? String)?.nilIfEmpty,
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

    // MARK: - Worker Complaints

    static func prepareComplaintPhotoUpload(
        from image: UIImage,
        index: Int = 1
    ) throws -> WorkerComplaintPhotoUpload {
        let jpegData = try AttendancePhotoPreparer.prepareJpegData(from: image)
        return WorkerComplaintPhotoUpload(
            fileName: "complaint-photo-\(max(1, index)).jpg",
            mimeType: "image/jpeg",
            data: jpegData
        )
    }

    func fetchComplaints(
        status: String? = nil,
        limit: Int = 20,
        offset: Int = 0
    ) async throws -> WorkerComplaintsPage {
        let safeLimit = min(max(limit, 1), 100)
        let safeOffset = max(offset, 0)
        var comps = URLComponents()
        comps.path = "/api/worker/complaints"
        var items: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: "\(safeLimit)"),
            URLQueryItem(name: "offset", value: "\(safeOffset)")
        ]
        if let cleanStatus = status?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
            items.append(URLQueryItem(name: "status", value: cleanStatus.uppercased()))
        }
        comps.queryItems = items
        let path = comps.string ?? "/api/worker/complaints"
        let json = try await httpClient.getJson(path, step: "worker_complaints_list")
        return WorkerComplaintContract.parseComplaintsPage(json)
    }

    func createComplaint(
        category: WorkerComplaintCategory,
        description: String,
        entryId: String? = nil,
        photos: [WorkerComplaintPhotoUpload] = [],
        idempotencyKey: String = PublicJobsContract.newIdempotencyKey()
    ) async throws -> WorkerComplaintCreateResult {
        let parts = try WorkerComplaintContract.buildCreateMultipartParts(
            category: category,
            description: description,
            entryId: entryId,
            photos: photos,
            idempotencyKey: idempotencyKey
        )
        let (_, json) = try await httpClient.postMultipartForm(
            "/api/worker/complaints",
            fields: parts.fields,
            files: parts.files,
            extraHeaders: ["Idempotency-Key": idempotencyKey],
            step: "worker_complaint_create"
        )
        return try WorkerComplaintContract.parseComplaintCreateEnvelope(json)
    }

    func fetchComplaintDetail(complaintId: String) async throws -> WorkerComplaintDetail {
        let safeId = try sanitizePathId(complaintId, errorCode: "WORKER_COMPLAINT_NOT_FOUND")
        let json = try await httpClient.getJson(
            "/api/worker/complaints/\(safeId)",
            step: "worker_complaint_detail"
        )
        return try WorkerComplaintContract.parseComplaintDetailEnvelope(json)
    }

    func postComplaintMessage(
        complaintId: String,
        body: String,
        idempotencyKey: String = PublicJobsContract.newIdempotencyKey()
    ) async throws -> WorkerComplaintMessageCreateResult {
        let safeId = try sanitizePathId(complaintId, errorCode: "WORKER_COMPLAINT_NOT_FOUND")
        let payload = try WorkerComplaintContract.buildMessagePayload(
            body: body,
            idempotencyKey: idempotencyKey
        )
        let (_, json) = try await httpClient.postJson(
            "/api/worker/complaints/\(safeId)/messages",
            bodyJson: payload,
            extraHeaders: ["Idempotency-Key": idempotencyKey],
            allowEmptySuccess: false,
            step: "worker_complaint_message_create"
        )
        return try WorkerComplaintContract.parseComplaintMessageCreateEnvelope(json)
    }

    func appealComplaint(
        complaintId: String,
        reason: String,
        idempotencyKey: String = PublicJobsContract.newIdempotencyKey()
    ) async throws -> WorkerComplaintAppealResult {
        let safeId = try sanitizePathId(complaintId, errorCode: "WORKER_COMPLAINT_NOT_FOUND")
        let payload = try WorkerComplaintContract.buildAppealPayload(
            reason: reason,
            idempotencyKey: idempotencyKey
        )
        let (_, json) = try await httpClient.postJson(
            "/api/worker/complaints/\(safeId)/appeal",
            bodyJson: payload,
            extraHeaders: ["Idempotency-Key": idempotencyKey],
            allowEmptySuccess: false,
            step: "worker_complaint_appeal"
        )
        return try WorkerComplaintContract.parseComplaintAppealEnvelope(json)
    }

    func fetchComplaintPhotoData(complaintId: String, photoId: String) async throws -> Data {
        let safeComplaintId = try sanitizePathId(complaintId, errorCode: "WORKER_COMPLAINT_NOT_FOUND")
        let safePhotoId = try sanitizePathId(photoId, errorCode: "WORKER_COMPLAINT_PHOTO_INVALID")
        return try await httpClient.getBytes(
            "/api/worker/complaints/\(safeComplaintId)/photos/\(safePhotoId)",
            step: "worker_complaint_photo"
        )
    }

    // MARK: - Worker Job Referrals

    func fetchReferrals(
        limit: Int = 30,
        offset: Int = 0
    ) async throws -> WorkerReferralsPage {
        let safeLimit = min(max(limit, 1), 100)
        let safeOffset = max(offset, 0)
        let json = try await httpClient.getJson(
            "/api/worker/referrals?limit=\(safeLimit)&offset=\(safeOffset)",
            step: "worker_referrals_list"
        )
        return WorkerReferralContract.parseReferralsPage(json)
    }

    func createReferral(
        candidateName: String,
        candidatePhone: String,
        briefId: String? = nil,
        note: String? = nil,
        idempotencyKey: String = PublicJobsContract.newIdempotencyKey()
    ) async throws -> WorkerReferralCreateResult {
        let payload = try WorkerReferralContract.buildCreatePayload(
            candidateName: candidateName,
            candidatePhone: candidatePhone,
            briefId: briefId,
            note: note,
            idempotencyKey: idempotencyKey
        )
        let (_, json) = try await httpClient.postJson(
            "/api/worker/referrals",
            bodyJson: payload,
            extraHeaders: ["Idempotency-Key": idempotencyKey],
            allowEmptySuccess: false,
            step: "worker_referral_create"
        )
        return try WorkerReferralContract.parseReferralCreateEnvelope(json)
    }

    // MARK: - Worker Salary Advances

    func fetchSalaryAdvances(
        month: String? = nil,
        page: Int = 1,
        pageSize: Int = 25
    ) async throws -> WorkerSalaryAdvancePage {
        let path = try WorkerSalaryAdvanceContract.buildSalaryAdvancesPath(
            month: month,
            page: page,
            pageSize: pageSize
        )
        let json = try await httpClient.getJson(path, step: "worker_salary_advances")
        return WorkerSalaryAdvanceContract.parsePage(json)
    }

    func fetchSalaryAdvanceEvidencePhoto(
        requestId: String,
        version: Int
    ) async throws -> Data {
        let path = try WorkerSalaryAdvanceContract.buildEvidencePreviewPath(
            requestId: requestId,
            version: version
        )
        return try await httpClient.getBytes(path, step: "worker_salary_advance_evidence")
    }

    // MARK: - Worker Workday Check & Payslips

    func fetchWorkdayChecks(periodId: String? = nil) async throws -> WorkerWorkdayCheckList {
        let path = try WorkerPayrollContract.buildWorkdayCheckPath(periodId: periodId)
        let json = try await httpClient.getJson(path, step: "worker_workday_check_list")
        return try WorkerPayrollContract.decodeWorkdayCheckList(from: json)
    }

    func confirmWorkdayCheck(
        rowId: String,
        workerNote: String? = nil
    ) async throws -> WorkerConfirmWorkdayResult {
        let payload = try WorkerPayrollContract.buildConfirmWorkdayPayload(
            rowId: rowId,
            workerNote: workerNote
        )
        let (_, json) = try await httpClient.postJson(
            "/api/worker/workday-check/confirm",
            bodyJson: payload,
            allowEmptySuccess: false,
            step: "worker_workday_check_confirm"
        )
        return try WorkerPayrollContract.decodeConfirmWorkdayResult(from: json)
    }

    func createWorkdayDispute(
        entryId: String,
        periodId: String,
        reasonCode: WorkerWorkdayDisputeReasonCode,
        reasonText: String,
        expectedWorkdays: Double? = nil,
        note: String? = nil,
        idempotencyKey: String = PublicJobsContract.newIdempotencyKey()
    ) async throws -> WorkerWorkdayDisputeCreateResult {
        let payload = try WorkerPayrollContract.buildWorkdayDisputePayload(
            entryId: entryId,
            periodId: periodId,
            reasonCode: reasonCode,
            reasonText: reasonText,
            expectedWorkdays: expectedWorkdays,
            note: note,
            idempotencyKey: idempotencyKey
        )
        let (_, json) = try await httpClient.postJson(
            "/api/worker/disputes",
            bodyJson: payload,
            extraHeaders: ["Idempotency-Key": idempotencyKey],
            allowEmptySuccess: false,
            step: "worker_workday_dispute_create"
        )
        return try WorkerPayrollContract.parseWorkdayDisputeCreateEnvelope(json)
    }

    func fetchPayslips(periodId: String? = nil) async throws -> WorkerPayslipList {
        let path = try WorkerPayrollContract.buildPayslipsPath(periodId: periodId)
        let json = try await httpClient.getJson(path, step: "worker_payslips_list")
        return try WorkerPayrollContract.decodePayslipList(from: json)
    }

    func confirmPayslip(
        rowId: String,
        workerNote: String? = nil
    ) async throws -> WorkerConfirmPayslipResult {
        let safeRowId = try sanitizePathId(rowId, errorCode: "WORKDAY_PAYSLIP_ROW_NOT_FOUND")
        let payload = try WorkerPayrollContract.buildConfirmPayslipPayload(
            action: "CONFIRM",
            workerNote: workerNote
        )
        let (_, json) = try await httpClient.postJson(
            "/api/worker/payslips/\(safeRowId)/confirm",
            bodyJson: payload,
            allowEmptySuccess: false,
            step: "worker_payslip_confirm"
        )
        return try WorkerPayrollContract.decodeConfirmPayslipResult(from: json)
    }

    func disputePayslip(
        rowId: String,
        reasonText: String,
        idempotencyKey: String = PublicJobsContract.newIdempotencyKey()
    ) async throws -> WorkerConfirmPayslipResult {
        let safeRowId = try sanitizePathId(rowId, errorCode: "WORKDAY_PAYSLIP_ROW_NOT_FOUND")
        let payload = try WorkerPayrollContract.buildConfirmPayslipPayload(
            action: "DISPUTE",
            reasonText: reasonText,
            idempotencyKey: idempotencyKey
        )
        let (_, json) = try await httpClient.postJson(
            "/api/worker/payslips/\(safeRowId)/confirm",
            bodyJson: payload,
            extraHeaders: ["Idempotency-Key": idempotencyKey],
            allowEmptySuccess: false,
            step: "worker_payslip_dispute"
        )
        return try WorkerPayrollContract.decodeConfirmPayslipResult(from: json)
    }

    private func sanitizePathId(_ raw: String, errorCode: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let valid = !trimmed.isEmpty
            && trimmed != "."
            && trimmed != ".."
            && trimmed.range(of: "^[A-Za-z0-9._-]{1,128}$", options: .regularExpression) != nil
        guard valid else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: errorCode,
                message: "Mã định danh không hợp lệ."
            )
        }
        return trimmed
    }
}
