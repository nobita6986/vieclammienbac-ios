import AVFoundation
import CoreLocation
import XCTest
@testable import ViecLamHRPartner

// MARK: - Test Doubles

final class MockURLProtocol: URLProtocol {
    struct CapturedRequest {
        let method: String
        let url: URL
        let headers: [String: String]
        let bodyData: Data?
    }

    static var handler: ((URLRequest) throws -> (Int, [String: String], Data))?
    static var capturedRequests: [CapturedRequest] = []

    static func reset() {
        handler = nil
        capturedRequests = []
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var body = request.httpBody
        if body == nil, let stream = request.httpBodyStream {
            stream.open()
            var data = Data()
            let bufferSize = 4096
            let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
            defer { buffer.deallocate(); stream.close() }
            while stream.hasBytesAvailable {
                let read = stream.read(buffer, maxLength: bufferSize)
                if read > 0 {
                    data.append(buffer, count: read)
                } else {
                    break
                }
            }
            body = data
        }

        if let url = request.url {
            Self.capturedRequests.append(
                CapturedRequest(
                    method: request.httpMethod ?? "GET",
                    url: url,
                    headers: request.allHTTPHeaderFields ?? [:],
                    bodyData: body
                )
            )
        }

        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (status, headers, data) = try handler(request)
            let response = HTTPURLResponse(
                url: request.url ?? URL(string: "https://x-ai.click")!,
                statusCode: status,
                httpVersion: "HTTP/1.1",
                headerFields: headers
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

final class MockLocationProvider: AttendanceLocationProvider {
    var onAuthorizationChanged: (() -> Void)?
    var enabled = true
    var status: CLAuthorizationStatus = .authorizedWhenInUse
    var fullAccuracy = true
    var nextResults: [Result<CapturedGpsFix, LocationCaptureIssue>] = []
    var captureCalls = 0
    var requestAuthCalls = 0

    func isLocationEnabled() -> Bool { enabled }
    func isLocationEnabledAsync() async -> Bool { enabled }
    func authorizationStatus() -> CLAuthorizationStatus { status }
    func isFullAccuracyAuthorized() -> Bool { fullAccuracy }
    func requestWhenInUseAuthorization() { requestAuthCalls += 1 }

    func captureFreshFix(maxGpsAgeSeconds: Int, maxAccuracyMeters: Int) async -> Result<CapturedGpsFix, LocationCaptureIssue> {
        captureCalls += 1
        if !nextResults.isEmpty {
            return nextResults.removeFirst()
        }
        return .success(
            CapturedGpsFix(
                latitude: 21.314035,
                longitude: 105.680883,
                accuracyMeters: 12.0,
                capturedAtEpochMs: Int64(Date().timeIntervalSince1970 * 1000),
                capturedAtIsoUtc: "2026-12-03T08:00:00.000Z"
            )
        )
    }
}

final class MockCameraPermissionProvider: AttendanceCameraPermissionProvider {
    var status: AVAuthorizationStatus = .authorized
    var requestAccessCalls = 0
    var grantOnRequest = true

    func authorizationStatus() -> AVAuthorizationStatus { status }
    func requestAccess() async -> Bool {
        requestAccessCalls += 1
        status = grantOnRequest ? .authorized : .denied
        return grantOnRequest
    }
}

// MARK: - Tests

final class ViecLamHRPartnerTests: XCTestCase {
    private func makeMockClient(
        baseUrl: String = "https://x-ai.click",
        cookieStore: HostScopedCookieStore = HostScopedCookieStore(backing: InMemoryKeychainBacking()),
        diagnosticHandler: ((HttpCallDiagnostic) -> Void)? = nil
    ) -> PortalHttpClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        let session = URLSession(configuration: config)
        return PortalHttpClient(
            baseUrl: baseUrl,
            cookieStore: cookieStore,
            urlSession: session,
            diagnosticHandler: diagnosticHandler
        )
    }

    override func tearDown() {
        MockURLProtocol.reset()
        super.tearDown()
    }

    // 1. Host-only cookie isolation
    func testHostScopedCookieStoreIsolatesHostsEvenWithDomainAttribute() {
        let backing = InMemoryKeychainBacking()
        let store = HostScopedCookieStore(backing: backing)

        let uatUrl = URL(string: "https://x-ai.click/api/auth/login")!
        let biUrl = URL(string: "https://bi.x-ai.click/api/auth/session")!
        let prodUrl = URL(string: "https://hrpartner.vn/api/auth/session")!

        store.saveFromResponse(
            url: uatUrl,
            allHeaderFields: ["Set-Cookie": "sb-session=uat-token-123; Domain=.x-ai.click; Path=/; HttpOnly; Secure"]
        )

        XCTAssertEqual(store.cookies(for: uatUrl).count, 1)
        XCTAssertTrue(store.cookies(for: biUrl).isEmpty, "bi.x-ai.click must NEVER receive x-ai.click cookies")
        XCTAssertTrue(store.cookies(for: prodUrl).isEmpty, "hrpartner.vn must NEVER receive x-ai.click cookies")

        // Reload from persisted Keychain backing
        let reloaded = HostScopedCookieStore(backing: backing)
        XCTAssertEqual(reloaded.cookieNames(forHost: "x-ai.click"), ["sb-session"])
        XCTAssertTrue(reloaded.cookies(for: biUrl).isEmpty)
    }

    // 2. Origin header, leading-zero CCCD, and 401 vs 403
    func testLoginPreservesLeadingZeroCccdAndSendsOriginHeader() async throws {
        MockURLProtocol.handler = { req in
            let body: [String: Any] = [
                "ok": true,
                "actor": [
                    "app_user_id": "11111111-1111-4111-8111-111111111111",
                    "display_name": "Nguyễn Văn An",
                    "worker_account": [
                        "cccd_masked": "********1234",
                        "cccd_last4": "1234",
                        "account_state": "ACTIVE",
                        "must_change_password": false,
                        "verified_episode_count": 2
                    ]
                ]
            ]
            return (200, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: body))
        }

        let client = makeMockClient(baseUrl: "https://x-ai.click")
        let auth = PortalAuthService(httpClient: client)
        let actor = try await auth.loginWorker(rawIdentifier: "036198001234", password: "Password123")

        XCTAssertTrue(actor.isWorker)
        XCTAssertEqual(actor.workerAccount?.cccdDisplay, "036198001234")

        let req = try XCTUnwrap(MockURLProtocol.capturedRequests.first)
        XCTAssertEqual(req.headers["Origin"], "https://x-ai.click")
        let sentBody = try XCTUnwrap(req.bodyData.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        XCTAssertEqual(sentBody["email"] as? String, "036198001234")
        XCTAssertEqual(sentBody["login_mode"] as? String, "worker")
    }

    func testError401Vs403Differentiation() {
        let err401 = PortalApiError.mapHttpError(statusCode: 401, bodyData: Data(#"{"code":"UNAUTHENTICATED"}"#.utf8))
        XCTAssertTrue(err401.isSessionExpired)
        XCTAssertFalse(err401.isForbidden)

        let err403 = PortalApiError.mapHttpError(statusCode: 403, bodyData: Data(#"{"code":"PARTNER_FORBIDDEN"}"#.utf8))
        XCTAssertFalse(err403.isSessionExpired)
        XCTAssertTrue(err403.isForbidden)
    }

    // 3. 4 roles & bottom tab bar order + deep link guard
    func testRoleTabsAndDefaultLandingAndDeepLinks() {
        XCTAssertEqual(
            PortalRouteGuard.tabsForRole(nil),
            [.jobs, .intro, .contact, .login]
        )
        XCTAssertEqual(PortalRouteGuard.defaultLandingTab(nil), .jobs)

        let worker = PortalActor(
            appUserId: "w1",
            displayName: "NLĐ A",
            workerAccount: WorkerAccountInfo(cccdMasked: "********1234", cccdLast4: "1234", accountState: "ACTIVE", mustChangePassword: false, verifiedEpisodeCount: 1)
        )
        XCTAssertEqual(
            PortalRouteGuard.tabsForRole(worker),
            [.jobs, .workerPayroll, .workerAttendance, .workerReferrals, .workerProfile]
        )
        XCTAssertEqual(PortalRouteGuard.defaultLandingTab(worker), .jobs)

        let vendor = PortalActor(
            appUserId: "v1",
            displayName: "Vendor A",
            partnerAccount: PartnerAccountInfo(partnerKind: "VENDOR", partnerCode: "v_01", accountState: "ACTIVE", mustChangePassword: false)
        )
        XCTAssertEqual(
            PortalRouteGuard.tabsForRole(vendor),
            [.jobs, .partnerRecruitment, .partnerWorkers, .partnerFinance, .partnerProfile]
        )
        XCTAssertEqual(PortalRouteGuard.defaultLandingTab(vendor), .partnerRecruitment)
        if case .denied(let fallback, _) = PortalRouteGuard.resolveDeepLink("/worker/attendance", actor: vendor) {
            XCTAssertEqual(fallback, .partnerRecruitment)
        } else {
            XCTFail("Vendor must be denied /worker/*")
        }

        let ctv = PortalActor(
            appUserId: "c1",
            displayName: "CTV A",
            partnerAccount: PartnerAccountInfo(partnerKind: "COLLABORATOR", partnerCode: "ctv_01", accountState: "ACTIVE", mustChangePassword: false)
        )
        XCTAssertEqual(
            PortalRouteGuard.tabsForRole(ctv),
            [.jobs, .partnerFinance, .partnerProfile, .intro, .contact]
        )
        XCTAssertEqual(PortalRouteGuard.defaultLandingTab(ctv), .partnerProfile)
        if case .openTab(let tab) = PortalRouteGuard.resolveDeepLink("/partner/finance", actor: ctv) {
            XCTAssertEqual(tab, .partnerFinance)
        } else {
            XCTFail("CTV must open /partner/finance")
        }
        if case .denied(let fallback, _) = PortalRouteGuard.resolveDeepLink("/partner/recruitment", actor: ctv) {
            XCTAssertEqual(fallback, .partnerProfile)
        } else {
            XCTFail("CTV must be denied /partner/recruitment")
        }
        if case .denied(let fallback, _) = PortalRouteGuard.resolveDeepLink("/partner/workers", actor: ctv) {
            XCTAssertEqual(fallback, .partnerProfile)
        } else {
            XCTFail("CTV must be denied /partner/workers")
        }

        // Guest deep link /partner/finance -> redirects to login & preserves pendingPostLoginDeepLink for CTV/Vendor
        if case .denied(let fallback, _) = PortalRouteGuard.resolveDeepLink("/partner/finance", actor: nil) {
            XCTAssertEqual(fallback, .login)
        } else {
            XCTFail("Guest must be redirected to login on /partner/finance")
        }
        let deferredFinance = PortalRouteGuard.normalizedDeferredDeepLink("/partner/finance", actor: nil)
        XCTAssertEqual(deferredFinance, "/partner/finance")

        let ctvPostLogin = PortalRouteGuard.resolvePostLoginNavigation(actor: ctv, pendingDeepLink: deferredFinance)
        XCTAssertEqual(ctvPostLogin.tab, .partnerFinance)
        XCTAssertNil(ctvPostLogin.warningMessage)

        let vendorPostLogin = PortalRouteGuard.resolvePostLoginNavigation(actor: vendor, pendingDeepLink: deferredFinance)
        XCTAssertEqual(vendorPostLogin.tab, .partnerFinance)
        XCTAssertNil(vendorPostLogin.warningMessage)

        let workerPostLogin = PortalRouteGuard.resolvePostLoginNavigation(actor: worker, pendingDeepLink: deferredFinance)
        XCTAssertEqual(workerPostLogin.tab, .jobs)
        XCTAssertNotNil(workerPostLogin.warningMessage)
    }

    // 4. Quick Apply idempotency & worker 422 supplemental phone
    func testQuickApplyPhoneNormalizationIdempotencyAndWorker422() async throws {
        XCTAssertEqual(PublicJobsContract.normalizeVietnamPhone("+84 912-345.678"), "0912345678")
        XCTAssertEqual(PublicJobsContract.normalizeVietnamPhone("84912345678"), "0912345678")

        var callCount = 0
        MockURLProtocol.handler = { _ in
            callCount += 1
            if callCount == 1 {
                let err = ["code": "APPLICATION_VALIDATION_FAILED", "field": "applicant_phone"]
                return (422, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: err))
            }
            let ok: [String: Any] = [
                "schema_version": 1,
                "data": [
                    "status": "ACCEPTED",
                    "application_id": "22222222-2222-4222-8222-222222222222",
                    "submitted_at": "2026-12-03T08:00:00Z",
                    "idempotent_replay": true
                ]
            ]
            return (201, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: ok))
        }

        let service = PublicJobsService(httpClient: makeMockClient())
        let stableKey = "apply-key-1234567890"

        do {
            _ = try await service.submitWorkerProfileQuickApply(slug: "cong-ty-a", supplementalPhone: nil, idempotencyKey: stableKey)
            XCTFail("Expected 422 applicant_phone")
        } catch let err as PortalApiError {
            XCTAssertEqual(err.statusCode, 422)
            XCTAssertEqual(err.field, "applicant_phone")
        }

        let res = try await service.submitWorkerProfileQuickApply(slug: "cong-ty-a", supplementalPhone: "+84912345678", idempotencyKey: stableKey)
        XCTAssertTrue(res.idempotentReplay)
        XCTAssertEqual(MockURLProtocol.capturedRequests.last?.headers["Idempotency-Key"], stableKey)
    }

    // 5. Public job detail hides empty shift-rate section
    func testPublicJobHidesEmptyShiftRates() throws {
        let sampleJson: [String: Any] = [
            "id": "5e25e08d-eaca-438b-b4ca-33bf5f4e7024",
            "brief_id": "5e25e08d-eaca-438b-b4ca-33bf5f4e7024",
            "public_slug": "test-job-5e25e08d-eaca-438b-b4ca-33bf5f4e7024",
            "version": 1,
            "published_at": "2026-12-03T05:31:48Z",
            "updated_at": "2026-12-03T05:31:48Z",
            "location": [
                "province_code": "VINH_PHUC",
                "province_name": "Vĩnh Phúc",
                "industrial_park_code": "VP_BA_THIEN_1",
                "industrial_park_name": "KCN Bá Thiện 1"
            ],
            "general": [
                "customer_name": "Công Ty A",
                "job_description": "Lắp ráp linh kiện",
                "environment_types": ["NORMAL_ROOM"],
                "work_postures": ["SITTING"],
                "shift_pattern": "TWO_SHIFTS",
                "labor_types": [["labor_type_key": "TEMPORARY", "display_name": "Thời vụ"]]
            ],
            "candidate": [
                "gender_requirement": "ANY",
                "gender_label": "Nam/Nữ",
                "education_requirement": "NONE",
                "experience_required": false,
                "accept_former_customer_workers": true
            ],
            "compensation": [
                "base_salary_vnd": "5500000",
                "salary_advance_available": false,
                "weekly_salary_available": false,
                "ppe_provided": false
            ],
            "documents": [
                "require_original_cccd_and_copy": true,
                "require_certified_resume": false,
                "require_health_certificate_within_6_months": false,
                "require_photo_3x4": false,
                "require_degree_or_certificate": false,
                "require_social_insurance_book": false,
                "require_other_documents": false
            ]
        ]

        let item = try PublicJobsContract.parseJobItem(sampleJson)
        XCTAssertTrue(item.nonEmptyShiftRateRows.isEmpty)
        XCTAssertEqual(item.baseSalaryDisplay, "5.500.000 đ")
    }

    // 6. Attendance: 400 OUT_OF_RADIUS / GPS_STALE, 503 idempotent retry, 409 reload, mid-shift transfer
    @MainActor
    func testAttendancePunchRetry400And503And409() async throws {
        let contextJson: [String: Any] = [
            "worker_account_id": "w1",
            "server_now": "2026-12-03T08:00:00Z",
            "today_vn": "2026-12-03",
            "eligible_episodes": [[
                "entry_id": "e1",
                "employee_code": "NV01",
                "first_work_date": "2026-12-01",
                "project_id": "p1",
                "project_display_name": "Compal",
                "project_version": 1,
                "location": ["radius_meters": 200]
            ]],
            "selection_required": false,
            "ineligible_episodes": [],
            "h_max_hours": 16,
            "photo_required": true,
            "gps_policy": ["max_radius_meters": 200, "max_accuracy_meters": 50, "max_gps_age_seconds": 60]
        ]
        let historyJson: [String: Any] = ["items": [], "has_more": false]

        var punchCall = 0
        MockURLProtocol.handler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/worker/attendance/context" {
                return (200, [:], try JSONSerialization.data(withJSONObject: contextJson))
            }
            if path == "/api/worker/attendance/history" {
                return (200, [:], try JSONSerialization.data(withJSONObject: historyJson))
            }
            if path == "/api/worker/attendance/punch" {
                punchCall += 1
                if punchCall == 1 {
                    return (400, [:], Data(#"{"code":"WORKER_ATTENDANCE_OUT_OF_RADIUS"}"#.utf8))
                }
                if punchCall == 2 {
                    return (400, [:], Data(#"{"code":"WORKER_ATTENDANCE_GPS_STALE"}"#.utf8))
                }
                if punchCall == 3 {
                    return (503, [:], Data(#"{"code":"WORKER_ATTENDANCE_COMMIT_INDETERMINATE"}"#.utf8))
                }
                let ok: [String: Any] = [
                    "event_id": "ev1",
                    "punch_type": "CHECK_IN",
                    "recorded_at": "2026-12-03T08:01:00Z",
                    "replayed": true
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: ok))
            }
            return (404, [:], Data())
        }

        let locProvider = MockLocationProvider()
        let service = WorkerPortalService(httpClient: makeMockClient())
        var seq = 0
        let vm = WorkerAttendanceViewModel(
            workerService: service,
            locationProvider: locProvider,
            cameraPermissionProvider: MockCameraPermissionProvider(),
            uuidProvider: { seq += 1; return "req-\(seq)" }
        )

        await vm.loadAll()
        let fakePhoto = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0xFF, 0xD9])
        vm.beginPunchFlow(directPhotoForTest: fakePhoto)
        await vm.activePunchTask?.value

        // 400 OUT_OF_RADIUS: MUST NOT keep pendingRetryPunch, MUST keep photo for "Lấy lại GPS & gửi"
        XCTAssertNil(vm.pendingRetryPunch)
        XCTAssertEqual(vm.pendingCapturedPhotoBytes, fakePhoto)

        // Retry GPS & send -> hits 400 GPS_STALE -> MUST NOT keep pendingRetryPunch, MUST still keep photo
        vm.retryFreshGpsWithKeptPhoto()
        await vm.activePunchTask?.value
        XCTAssertNil(vm.pendingRetryPunch)
        XCTAssertEqual(vm.pendingCapturedPhotoBytes, fakePhoto)

        // Retry GPS & send -> hits 503 COMMIT_INDETERMINATE -> MUST keep pendingRetryPunch with req-3
        vm.retryFreshGpsWithKeptPhoto()
        await vm.activePunchTask?.value
        XCTAssertEqual(vm.pendingRetryPunch?.clientRequestId, "req-3")
        XCTAssertNil(vm.pendingCapturedPhotoBytes)

        // Retry same request -> succeeds with replayed == true
        vm.retrySameRequest()
        await vm.activePunchTask?.value
        XCTAssertEqual(vm.punchResult?.replayed, true)
        XCTAssertNil(vm.pendingRetryPunch)
    }

    @MainActor
    func testAttendance409ReloadsContextAndHandlesMidShiftTransfer() async throws {
        var contextLoads = 0
        MockURLProtocol.handler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/worker/attendance/context" {
                contextLoads += 1
                let midShiftCtx: [String: Any] = [
                    "worker_account_id": "w1",
                    "server_now": "2026-12-03T10:00:00Z",
                    "today_vn": "2026-12-03",
                    "eligible_episodes": [[
                        "entry_id": "e2",
                        "employee_code": "NV02",
                        "first_work_date": "2026-12-01",
                        "project_id": "p2",
                        "project_display_name": "New Factory",
                        "project_version": 1,
                        "location": ["radius_meters": 200]
                    ]],
                    "selection_required": false,
                    "open_shift": contextLoads == 1 ? [
                        "event_id": "ev0",
                        "entry_id": "e1",
                        "project_id": "p1",
                        "current_entry_project_id": "p2",
                        "project_changed_mid_shift": true,
                        "checkout_allowed": false,
                        "shift_business_date": "2026-12-03",
                        "recorded_at": "2026-12-03T01:00:00Z"
                    ] : NSNull(),
                    "stale_open_shift": [
                        "event_id": "ev0",
                        "entry_id": "e1",
                        "project_id": "p1",
                        "shift_business_date": "2026-12-03",
                        "recorded_at": "2026-12-03T01:00:00Z",
                        "status": "PROJECT_CHANGED_MID_SHIFT"
                    ],
                    "ineligible_episodes": [],
                    "h_max_hours": 16,
                    "photo_required": false,
                    "gps_policy": ["max_radius_meters": 200, "max_accuracy_meters": 50, "max_gps_age_seconds": 60]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: midShiftCtx))
            }
            if path == "/api/worker/attendance/history" {
                return (200, [:], Data(#"{"items":[],"has_more":false}"#.utf8))
            }
            if path == "/api/worker/attendance/punch" {
                return (409, [:], Data(#"{"code":"WORKER_ATTENDANCE_CONFLICT"}"#.utf8))
            }
            return (404, [:], Data())
        }

        let vm = WorkerAttendanceViewModel(
            workerService: WorkerPortalService(httpClient: makeMockClient()),
            locationProvider: MockLocationProvider(),
            cameraPermissionProvider: MockCameraPermissionProvider()
        )
        await vm.loadAll()
        XCTAssertEqual(vm.attContext?.openShift?.checkoutAllowed, false)
        XCTAssertEqual(vm.attContext?.staleOpenShift?.status, "PROJECT_CHANGED_MID_SHIFT")
        XCTAssertFalse(vm.canPunchOut)
        XCTAssertEqual(vm.blockedReasonLabel, "Không thể chấm công do đã đổi dự án")

        // Simulate 409 punch on a fresh open-shift context -> clears pendingRetryPunch and auto-reloads context
        await vm.loadAll()
        XCTAssertEqual(contextLoads, 2)
        XCTAssertTrue(vm.canPunchIn)
        vm.beginPunchFlow()
        await vm.activePunchTask?.value
        XCTAssertNil(vm.pendingRetryPunch)
        XCTAssertGreaterThanOrEqual(contextLoads, 3)
    }

    // 7. EXPIRED / 410 photo rule, week strip & JPEG preparation
    @MainActor
    func testExpiredPhoto410AndWeekStripAndJpegPrep() async throws {
        let historyJson: [String: Any] = [
            "items": [
                [
                    "event_id": "ev-old",
                    "checkout_event_id": NSNull(),
                    "project": "Compal",
                    "recorded_at": "2026-10-01T01:00:00Z",
                    "checkout_at": NSNull(),
                    "checkin_photo_state": "EXPIRED",
                    "checkout_photo_state": "NONE",
                    "status": "MISSING_CHECKOUT"
                ],
                [
                    "event_id": "ev-today",
                    "checkout_event_id": "ev-today-out",
                    "project": "Compal",
                    "recorded_at": "2026-12-03T01:00:00Z",
                    "checkout_at": "2026-12-03T10:00:00Z",
                    "checkin_photo_state": "AVAILABLE",
                    "checkout_photo_state": "AVAILABLE",
                    "status": "COMPLETED"
                ]
            ],
            "has_more": false
        ]
        MockURLProtocol.handler = { req in
            if req.url?.path == "/api/worker/attendance/context" {
                let ctx: [String: Any] = [
                    "worker_account_id": "w1",
                    "server_now": "2026-12-03T10:00:00Z",
                    "today_vn": "2026-12-03",
                    "eligible_episodes": [],
                    "selection_required": false,
                    "ineligible_episodes": [],
                    "h_max_hours": 16,
                    "photo_required": true,
                    "gps_policy": ["max_radius_meters": 200, "max_accuracy_meters": 50, "max_gps_age_seconds": 60]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: ctx))
            }
            if req.url?.path == "/api/worker/attendance/history" {
                return (200, [:], try JSONSerialization.data(withJSONObject: historyJson))
            }
            if req.url?.path == "/api/worker/attendance/photos/ev-410" {
                return (410, [:], Data(#"{"code":"WORKER_ATTENDANCE_PHOTO_EXPIRED"}"#.utf8))
            }
            return (200, [:], Data())
        }

        let vm = WorkerAttendanceViewModel(
            workerService: WorkerPortalService(httpClient: makeMockClient()),
            locationProvider: MockLocationProvider(),
            cameraPermissionProvider: MockCameraPermissionProvider()
        )
        await vm.loadAll(prefetchGps: false)
        // Default "Tất cả" shows all shifts; selecting a date filters to that day
        XCTAssertEqual(vm.displayedHistoryItems.count, 2)
        XCTAssertEqual(vm.displayedHistoryItems.first?.checkinPhotoState, "EXPIRED")
        XCTAssertFalse(MockURLProtocol.capturedRequests.contains { $0.url.path.contains("/photos/") })

        vm.selectedHistoryDateIso = "2026-12-03"
        XCTAssertEqual(vm.displayedHistoryItems.map(\.eventId), ["ev-today"])
        vm.selectedHistoryDateIso = nil
        XCTAssertEqual(vm.displayedHistoryItems.count, 2)

        await vm.loadPhotoPreview(eventId: "ev-410")
        XCTAssertTrue(vm.previewPhotoExpired)
        XCTAssertEqual(vm.previewPhotoError, "Ảnh chấm công chỉ hiển thị trong 60 ngày.")

        // Sliding window math
        let end = AttendanceDateUtils.resolveSlidingWindowEnd(selectedIso: "2026-11-20", currentWindowEnd: "2026-12-03", todayIso: "2026-12-03")
        XCTAssertEqual(end, "2026-11-23")

        // JPEG preparation produces valid FF D8 FF ... FF D9 <= 1.2 MB
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 2400, height: 1800))
        let img = renderer.image { ctx in
            UIColor.orange.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 2400, height: 1800))
        }
        let jpeg = try AttendancePhotoPreparer.prepareJpegData(from: img)
        XCTAssertTrue(AttendancePhotoPreparer.isStrictBackendSafeJpeg(jpeg))
        XCTAssertLessThanOrEqual(jpeg.count, AttendancePhotoPreparer.targetMaxPhotoBytes)
    }

    // 8. Worker account state VI, Non-PII logging, & zero technical copy in user-facing error strings
    func testAccountStateViAndNonPiiDiagnosticsAndNoTechnicalCopy() async {
        XCTAssertEqual(WorkerFormatters.formatAccountStateVi("ACTIVE"), "Đang hoạt động")
        XCTAssertEqual(WorkerFormatters.formatAccountStateVi("PENDING_ACTIVATION"), "Chờ kích hoạt")
        XCTAssertEqual(WorkerFormatters.formatAccountStateVi("LOCKED"), "Đang tạm khóa")
        XCTAssertEqual(WorkerFormatters.formatAccountStateVi("DISABLED"), "Ngừng hoạt động")

        var capturedDiag: HttpCallDiagnostic?
        MockURLProtocol.handler = { _ in
            (400, [:], Data(#"{"code":"WORKER_ATTENDANCE_OUT_OF_RADIUS"}"#.utf8))
        }
        let client = makeMockClient(diagnosticHandler: { capturedDiag = $0 })
        do {
            _ = try await client.postJson("/api/worker/attendance/punch", bodyJson: ["cccd": "036198001234", "latitude": 21.987654])
            XCTFail("Expected 400")
        } catch let err as PortalApiError {
            XCTAssertFalse(err.message.contains("CHECK_IN"))
            XCTAssertFalse(err.message.contains("CHECK_OUT"))
            XCTAssertFalse(err.message.contains("<="))
            XCTAssertFalse(err.message.contains("WORKER_ATTENDANCE_"))
            XCTAssertFalse(err.message.contains("Chưa cung cấp"))
        } catch {
            XCTFail("Unexpected error")
        }

        let line = capturedDiag?.toNonPiiLine() ?? ""
        XCTAssertFalse(line.contains("036198001234"))
        XCTAssertFalse(line.contains("21.987654"))
        XCTAssertTrue(line.contains("endpoint=/api/worker/attendance/punch"))
        XCTAssertTrue(line.contains("status=400"))
    }

    // 9. Mid-shift project switch (<16h): unlocks CHECK_IN on new project, hides raw project_id, maps history badge
    @MainActor
    func testWorkerAttendanceMidShiftProjectSwitchOpensNewProjectCheckInAndHidesRawProjectId() async throws {
        let entryUuid = "11111111-2222-4333-8444-555555555555"
        let alphaCheckinUuid = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee"
        let betaCheckinUuid = "ffffffff-1111-4222-8333-444444444444"
        var punchedNewProject = false

        MockURLProtocol.handler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/worker/attendance/context" {
                let ctx: [String: Any] = if !punchedNewProject {
                    [
                        "ok": true,
                        "today_vn": "2026-12-03",
                        "open_shift": NSNull(),
                        "server_now": "2026-12-03T07:59:30.987Z",
                        "stale_open_shift": [
                            "status": "PROJECT_CHANGED_MID_SHIFT",
                            "entry_id": entryUuid,
                            "event_id": alphaCheckinUuid,
                            "project_id": "prj_dot2_alpha",
                            "recorded_at": "2026-12-03T07:59:30.964Z",
                            "shift_business_date": "2026-12-03",
                            "current_entry_project_id": "prj_dot2_beta",
                            "project_changed_mid_shift": true
                        ],
                        "eligible_episodes": [[
                            "entry_id": entryUuid,
                            "location": [
                                "address": "HCMC Site",
                                "latitude": 10.776889,
                                "longitude": 106.700806,
                                "confirmed_at": "2026-12-03T07:59:25.616Z",
                                "radius_meters": 200
                            ],
                            "project_id": "prj_dot2_beta",
                            "employee_code": "hrp-2026-200901",
                            "first_work_date": "2026-12-02",
                            "project_version": 3,
                            "project_display_name": "Dự Án Beta (HCMC)"
                        ]],
                        "worker_account_id": "wa-switch-1",
                        "selection_required": false,
                        "ineligible_episodes": [],
                        "h_max_hours": 16,
                        "photo_required": true,
                        "gps_policy": ["max_radius_meters": 200, "max_accuracy_meters": 50, "max_gps_age_seconds": 60]
                    ]
                } else {
                    [
                        "ok": true,
                        "today_vn": "2026-12-03",
                        "open_shift": [
                            "entry_id": entryUuid,
                            "event_id": betaCheckinUuid,
                            "project_id": "prj_dot2_beta",
                            "recorded_at": "2026-12-03T08:01:00.000Z",
                            "checkout_allowed": true,
                            "shift_business_date": "2026-12-03",
                            "current_entry_project_id": "prj_dot2_beta",
                            "project_changed_mid_shift": false
                        ],
                        "server_now": "2026-12-03T08:01:00.100Z",
                        "stale_open_shift": NSNull(),
                        "eligible_episodes": [[
                            "entry_id": entryUuid,
                            "location": [
                                "address": "HCMC Site",
                                "latitude": 10.776889,
                                "longitude": 106.700806,
                                "confirmed_at": "2026-12-03T07:59:25.616Z",
                                "radius_meters": 200
                            ],
                            "project_id": "prj_dot2_beta",
                            "employee_code": "hrp-2026-200901",
                            "first_work_date": "2026-12-02",
                            "project_version": 3,
                            "project_display_name": "Dự Án Beta (HCMC)"
                        ]],
                        "worker_account_id": "wa-switch-1",
                        "selection_required": false,
                        "ineligible_episodes": [],
                        "h_max_hours": 16,
                        "photo_required": true,
                        "gps_policy": ["max_radius_meters": 200, "max_accuracy_meters": 50, "max_gps_age_seconds": 60]
                    ]
                }
                return (200, [:], try JSONSerialization.data(withJSONObject: ctx))
            }
            if path == "/api/worker/attendance/history" {
                let hist: [String: Any] = if !punchedNewProject {
                    [
                        "ok": true,
                        "has_more": false,
                        "items": [[
                            "event_id": alphaCheckinUuid,
                            "checkout_event_id": NSNull(),
                            "project": "Dự Án Alpha (Hanoi)",
                            "recorded_at": "2026-12-03T07:59:30.964Z",
                            "checkout_at": NSNull(),
                            "checkin_photo_state": "AVAILABLE",
                            "checkout_photo_state": "NONE",
                            "status": "PROJECT_CHANGED_MID_SHIFT"
                        ]]
                    ]
                } else {
                    [
                        "ok": true,
                        "has_more": false,
                        "items": [
                            [
                                "event_id": betaCheckinUuid,
                                "checkout_event_id": NSNull(),
                                "project": "Dự Án Beta (HCMC)",
                                "recorded_at": "2026-12-03T08:01:00.000Z",
                                "checkout_at": NSNull(),
                                "checkin_photo_state": "AVAILABLE",
                                "checkout_photo_state": "NONE",
                                "status": "OPEN"
                            ],
                            [
                                "event_id": alphaCheckinUuid,
                                "checkout_event_id": NSNull(),
                                "project": "Dự Án Alpha (Hanoi)",
                                "recorded_at": "2026-12-03T07:59:30.964Z",
                                "checkout_at": NSNull(),
                                "checkin_photo_state": "AVAILABLE",
                                "checkout_photo_state": "NONE",
                                "status": "PROJECT_CHANGED_MID_SHIFT"
                            ]
                        ]
                    ]
                }
                return (200, [:], try JSONSerialization.data(withJSONObject: hist))
            }
            if path == "/api/worker/attendance/punch" && req.httpMethod == "POST" {
                punchedNewProject = true
                let ok: [String: Any] = [
                    "ok": true,
                    "event_id": betaCheckinUuid,
                    "punch_type": "CHECK_IN",
                    "recorded_at": "2026-12-03T08:01:00.000Z",
                    "replayed": false
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: ok))
            }
            return (404, [:], Data())
        }

        let vm = WorkerAttendanceViewModel(
            workerService: WorkerPortalService(httpClient: makeMockClient()),
            locationProvider: MockLocationProvider(),
            cameraPermissionProvider: MockCameraPermissionProvider()
        )
        await vm.loadAll()

        let ctx = try XCTUnwrap(vm.attContext)
        let stale = try XCTUnwrap(ctx.staleOpenShift)
        XCTAssertNil(ctx.openShift)
        XCTAssertEqual(stale.status, "PROJECT_CHANGED_MID_SHIFT")
        XCTAssertEqual(stale.currentEntryProjectId, "prj_dot2_beta")
        XCTAssertTrue(stale.projectChangedMidShift)
        XCTAssertTrue(vm.canPunchIn)
        XCTAssertFalse(vm.canPunchOut)
        XCTAssertNil(vm.blockedReasonLabel)
        XCTAssertEqual(vm.selectedEntryId, entryUuid)
        XCTAssertEqual(ctx.eligibleEpisodes.first?.projectDisplayName, "Dự Án Beta (HCMC)")

        // Resolves Alpha name via history event_id and never exposes raw prj_dot2_alpha
        let bannerText = WorkerFormatters.formatStaleOpenShiftBannerText(
            stale: stale,
            context: ctx,
            historyItems: vm.historyItems
        )
        XCTAssertEqual(
            bannerText,
            "Ca ngày 03/12/2026 (Dự Án Alpha (Hanoi)) chưa có lượt Ra (Đã đổi dự án giữa ca)."
        )
        XCTAssertFalse(bannerText.contains("prj_dot2_alpha"))

        // If history has no matching project name, omits project parenthetical instead of leaking raw project_id
        let fallbackBanner = WorkerFormatters.formatStaleOpenShiftBannerText(
            stale: stale,
            context: ctx,
            historyItems: []
        )
        XCTAssertEqual(
            fallbackBanner,
            "Ca ngày 03/12/2026 chưa có lượt Ra (Đã đổi dự án giữa ca)."
        )
        XCTAssertFalse(fallbackBanner.contains("prj_dot2_alpha"))

        // History badge labels
        XCTAssertEqual(WorkerFormatters.formatAttendanceHistoryStatusVi("PROJECT_CHANGED_MID_SHIFT"), "Đổi dự án giữa ca")
        XCTAssertEqual(WorkerFormatters.formatAttendanceHistoryStatusVi("MISSING_CHECKOUT"), "Thiếu lượt Ra")
        XCTAssertEqual(WorkerFormatters.formatAttendanceHistoryStatusVi("OPEN"), "Đang trong ca")
        XCTAssertEqual(WorkerFormatters.formatAttendanceHistoryStatusVi("COMPLETED"), "Đủ lượt")

        // Tap CHẤM CÔNG -> sends CHECK_IN with paired_checkin_id: null at Beta, then reloads OPEN shift + switched history
        let fakePhoto = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0xFF, 0xD9])
        vm.beginPunchFlow(directPhotoForTest: fakePhoto)
        await vm.activePunchTask?.value

        XCTAssertTrue(punchedNewProject)
        let punchReq = try XCTUnwrap(
            MockURLProtocol.capturedRequests.last(where: { $0.method == "POST" && $0.url.path == "/api/worker/attendance/punch" })
        )
        let bodyData = try XCTUnwrap(punchReq.bodyData)
        let headerMarker = Data("name=\"metadata\"\r\nContent-Type: application/json; charset=utf-8\r\n\r\n".utf8)
        let endMarker = Data("\r\n--Boundary-".utf8)
        let headerRange = try XCTUnwrap(bodyData.range(of: headerMarker))
        let endRange = try XCTUnwrap(bodyData.range(of: endMarker, options: [], in: headerRange.upperBound..<bodyData.endIndex))
        let metadataSlice = bodyData.subdata(in: headerRange.upperBound..<endRange.lowerBound)
        let meta = try XCTUnwrap(try JSONSerialization.jsonObject(with: metadataSlice) as? [String: Any])
        XCTAssertEqual(meta["punch_type"] as? String, "CHECK_IN")
        XCTAssertEqual(meta["entry_id"] as? String, entryUuid)
        XCTAssertTrue(meta["paired_checkin_id"] is NSNull)

        XCTAssertEqual(vm.punchResult?.punchType, "CHECK_IN")
        XCTAssertEqual(vm.attContext?.openShift?.eventId, betaCheckinUuid)
        XCTAssertTrue(vm.canPunchOut)
        XCTAssertNil(vm.attContext?.staleOpenShift)
        XCTAssertEqual(vm.historyItems.map(\.status), ["OPEN", "PROJECT_CHANGED_MID_SHIFT"])
    }

    // 10. Verify every bottom-tab and attendance SF Symbol resolves to a real UIImage
    func testAllPortalTabAndAttendanceSfSymbolsExist() {
        for tab in PortalAppTab.allCases {
            XCTAssertNotNil(
                UIImage(systemName: tab.systemImage),
                "Missing SF Symbol \(tab.systemImage) for tab \(tab.rawValue)"
            )
            XCTAssertNotNil(
                UIImage(systemName: tab.selectedSystemImage),
                "Missing selected SF Symbol \(tab.selectedSystemImage) for tab \(tab.rawValue)"
            )
        }
        let extraSymbols = [
            "clock.badge.checkmark",
            "clock.badge.checkmark.fill",
            "briefcase.fill",
            "key.fill",
            "paintpalette.fill",
            "rectangle.portrait.and.arrow.right",
            "doc.text.magnifyingglass"
        ]
        for name in extraSymbols {
            XCTAssertNotNil(UIImage(systemName: name), "Missing SF Symbol \(name)")
        }

        let hotlines = HrpCompanyProfileData.profile.hotlines
        XCTAssertTrue(hotlines.contains(where: { $0.display == "0366 060 116" && $0.telUri == "tel:0366060116" }))
        XCTAssertFalse(hotlines.contains(where: { $0.digits.contains("0964984866") }))

        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleDevelopmentRegion") as? String, "vi")
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleLocalizations") as? [String], ["vi"])
        XCTAssertEqual(Bundle.main.preferredLocalizations.first, "vi")
    }

    // 11. Finance v2 (#74) decode, filters.month == null handling, period_id vs month mutual exclusion & legacy fallback
    func testPartnerFinanceV2ContractDecodeMutualExclusionAndLegacyFallback() async throws {
        let periodId = "aaaaaaaa-1111-4222-8333-bbbbbbbbbbbb"
        MockURLProtocol.handler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/partner/finance" {
                let v2Overview: [String: Any] = [
                    "ok": true,
                    "overview": [
                        "authorization_date": "2026-12-04",
                        "vendor": ["vendor_id": "ctv-1", "display_name": "CTV Cũ"],
                        "partner": [
                            "partner_kind": "COLLABORATOR",
                            "partner_id": "ctv-1",
                            "display_name": "Nguyễn Thị Minh (CTV)",
                            "tax_type": "TNCN"
                        ],
                        "summary": [
                            "payable_minor": "12500000",
                            "sub_ledger_advance_minor": "1000000",
                            "shared_advance_balance_minor": "500000",
                            "shared_advance_movement_count": 1,
                            "overdue_payable_minor": "4500000",
                            "overdue_entry_count": 2,
                            "sub_ledger_count": 1,
                            "has_any_ledger": true
                        ],
                        "sub_ledgers": [[
                            "book_key": "bk-1",
                            "ledger_scope": "PROJECT_ACCOUNTANT",
                            "project_id": "prj_01",
                            "project_display_name": "Dự Án Bắc Ninh",
                            "contract_type": "SEASONAL",
                            "current_balance_minor": "-1000000",
                            "balance_direction": "ADVANCE",
                            "payable_minor": "0",
                            "advance_minor": "1000000",
                            "overdue_payable_minor": "4500000",
                            "overdue_entry_count": 2,
                            "entry_count": 5,
                            "latest_effective_date": "2026-12-03"
                        ]],
                        "available_projects": [],
                        "periods": [[
                            "period_id": periodId,
                            "period_code": "2026-12",
                            "label": "Kỳ 12/2026",
                            "start_date": "2026-12-01",
                            "end_date": "2026-12-31",
                            "status": "OPEN"
                        ]]
                    ]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: v2Overview))
            }
            if path == "/api/partner/finance/transactions" {
                let tx: [String: Any] = [
                    "ok": true,
                    "transactions": [
                        "filters": [
                            "project_id": NSNull(),
                            "contract_type": "all",
                            "month": NSNull(),
                            "period_id": periodId,
                            "category": "all",
                            "due_status": "OVERDUE"
                        ],
                        "pagination": ["page": 1, "page_size": 25, "total_count": 1, "total_pages": 1],
                        "items": [[
                            "transaction_id": "tx-1",
                            "source_kind": "SUB_LEDGER",
                            "ledger_scope": "PROJECT_ACCOUNTANT",
                            "effective_date": "2026-11-15",
                            "due_date": "2026-11-30",
                            "reference_document_no": "REF-99",
                            "tax_type": "TNCN",
                            "remaining_payable_minor": "4500000",
                            "due_status": "OVERDUE",
                            "overdue_days": 4,
                            "document_no": "CN-001",
                            "project_display_name": "Dự Án Bắc Ninh",
                            "contract_type": "SEASONAL",
                            "transaction_type": "DEBT_RECORDED",
                            "transaction_category": "OBLIGATION",
                            "amount_minor": "5000000",
                            "balance_delta_minor": "5000000",
                            "balance_after_minor": "5000000",
                            "is_reversed": true,
                            "reversed_document_no": "RV-001"
                        ]]
                    ]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: tx))
            }
            if path == "/api/partner/finance/monthly" {
                let rep: [String: Any] = [
                    "ok": true,
                    "report": [
                        "partner": [
                            "partner_kind": "COLLABORATOR",
                            "partner_id": "ctv-1",
                            "display_name": "Nguyễn Thị Minh (CTV)",
                            "tax_type": "VAT"
                        ],
                        "period": [
                            "period_id": periodId,
                            "period_code": "2026-12",
                            "label": "Kỳ 12/2026",
                            "start_date": "2026-12-01",
                            "end_date": "2026-12-31",
                            "status": "CLOSED",
                            "month": NSNull()
                        ],
                        "filters": [
                            "month": NSNull(),
                            "period_id": periodId,
                            "project_id": NSNull(),
                            "contract_type": "all"
                        ],
                        "totals": [
                            "sub_ledger_count": 1,
                            "obligations_in_month_minor": "5000000",
                            "paid_in_month_minor": "500000",
                            "advanced_in_month_minor": "0",
                            "closing_payable_minor": "4500000",
                            "closing_advance_minor": "0",
                            "overdue_payable_minor": "4500000",
                            "overdue_entry_count": 1
                        ],
                        "rows": [[
                            "book_key": "bk-1",
                            "project_id": "prj_01",
                            "project_display_name": "Dự Án Bắc Ninh",
                            "contract_type": "SEASONAL",
                            "balance_before_month_minor": "0",
                            "obligations_in_month_minor": "5000000",
                            "paid_and_advanced_in_month_minor": "500000",
                            "closing_balance_minor": "4500000",
                            "closing_direction": "PAYABLE",
                            "overdue_payable_minor": "4500000",
                            "overdue_entry_count": 1,
                            "in_month_entry_count": 1
                        ]]
                    ]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: rep))
            }
            return (404, [:], Data())
        }

        let service = PartnerPortalService(httpClient: makeMockClient())
        let ov = try await service.fetchFinanceOverview()
        XCTAssertEqual(ov.partner?.partnerKind, "COLLABORATOR")
        XCTAssertEqual(ov.partner?.taxType, "TNCN")
        XCTAssertEqual(ov.partnerDisplayName, "Nguyễn Thị Minh (CTV)")
        XCTAssertEqual(ov.summary.overduePayableMinor, "4500000")
        XCTAssertEqual(ov.summary.overdueEntryCount, 2)
        XCTAssertEqual(ov.periods.first?.label, "Kỳ 12/2026")
        XCTAssertEqual(ov.subLedgers.first?.overduePayableMinor, "4500000")

        // Even if caller passes both periodId and month, service sends period_id ONLY (never month)
        let tx = try await service.fetchFinanceTransactions(
            periodId: periodId,
            month: "2026-12",
            dueStatus: "OVERDUE",
            page: 1,
            pageSize: 25
        )
        let txReqUrl = try XCTUnwrap(MockURLProtocol.capturedRequests.last?.url)
        let txQuery = URLComponents(url: txReqUrl, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertTrue(txQuery.contains(where: { $0.name == "period_id" && $0.value == periodId }))
        XCTAssertFalse(txQuery.contains(where: { $0.name == "month" }))
        XCTAssertTrue(txQuery.contains(where: { $0.name == "due_status" && $0.value == "OVERDUE" }))
        for forbidden in ["vendor_id", "collaborator_id", "partner_id", "partner_kind", "app_user_id"] {
            XCTAssertFalse(txQuery.contains(where: { $0.name == forbidden }))
        }
        XCTAssertNil(tx.filterMonth)
        XCTAssertEqual(tx.items.first?.isReversed, true)
        XCTAssertEqual(tx.items.first?.reversedDocumentNo, "RV-001")
        XCTAssertEqual(tx.items.first?.referenceDocumentNo, "REF-99")
        XCTAssertEqual(tx.items.first?.taxType, "TNCN")
        XCTAssertEqual(tx.items.first?.dueStatus, "OVERDUE")
        XCTAssertEqual(tx.items.first?.overdueDays, 4)
        XCTAssertEqual(tx.items.first?.remainingPayableMinor, "4500000")

        // "all" due_status must omit due_status query parameter
        _ = try await service.fetchFinanceTransactions(dueStatus: "all")
        let txAllQuery = URLComponents(url: try XCTUnwrap(MockURLProtocol.capturedRequests.last?.url), resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertFalse(txAllQuery.contains(where: { $0.name == "due_status" }))

        // Monthly report by period_id omits month query param and preserves filters.month == nil (never "null")
        let rep = try await service.fetchFinanceMonthlyReport(month: "2026-12", periodId: periodId)
        let repQuery = URLComponents(url: try XCTUnwrap(MockURLProtocol.capturedRequests.last?.url), resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertTrue(repQuery.contains(where: { $0.name == "period_id" && $0.value == periodId }))
        XCTAssertFalse(repQuery.contains(where: { $0.name == "month" }))
        XCTAssertNil(rep.month)
        let heading = PartnerFinanceFormatters.formatMonthlyReportHeading(rep)
        XCTAssertEqual(heading, "Tổng hợp Kỳ 12/2026")
        XCTAssertFalse(heading.lowercased().contains("null"))
        XCTAssertEqual(rep.totals.overduePayableMinor, "4500000")
        XCTAssertEqual(rep.rows.first?.overdueEntryCount, 1)

        // Legacy backend payload (without partner, periods, overdue, or due_* fields) still decodes safely
        MockURLProtocol.handler = { req in
            if req.url?.path == "/api/partner/finance" {
                let legacyOverview: [String: Any] = [
                    "ok": true,
                    "overview": [
                        "vendor": ["vendor_id": "v-old", "display_name": "Vendor Legacy"],
                        "summary": [
                            "payable_minor": "2000000",
                            "sub_ledger_advance_minor": "0",
                            "shared_advance_balance_minor": "0",
                            "shared_advance_movement_count": 0,
                            "sub_ledger_count": 1,
                            "has_any_ledger": true
                        ],
                        "sub_ledgers": []
                    ]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: legacyOverview))
            }
            return (404, [:], Data())
        }
        let legacyOv = try await service.fetchFinanceOverview()
        XCTAssertNil(legacyOv.partner)
        XCTAssertTrue(legacyOv.periods.isEmpty)
        XCTAssertEqual(legacyOv.partnerDisplayName, "Vendor Legacy")
        XCTAssertNil(legacyOv.summary.overduePayableMinor)
    }

    // 12. Finance ViewModel pagination (>25 items), empty state, filter reset & Vietnamese copy
    @MainActor
    func testPartnerFinanceViewModelPaginationEmptyFiltersAndVietnameseLabels() async throws {
        XCTAssertEqual(PartnerFinanceFormatters.directionLabel("PAYABLE"), "HRP còn phải trả")
        XCTAssertEqual(PartnerFinanceFormatters.directionLabel("ADVANCE"), "Đối tác đang dư ứng")
        XCTAssertEqual(PartnerFinanceFormatters.directionLabel("BALANCED"), "Cân bằng")
        XCTAssertEqual(PartnerFinanceFormatters.taxTypeLabel("VAT"), "Thuế GTGT (VAT)")
        XCTAssertEqual(PartnerFinanceFormatters.taxTypeLabel("TNCN"), "Thuế TNCN")
        XCTAssertEqual(PartnerFinanceFormatters.taxTypeLabel(nil), "Chưa phân loại")
        XCTAssertEqual(PartnerFinanceFormatters.dueStatusLabel("OVERDUE", overdueDays: 5), "Quá hạn 5 ngày")
        XCTAssertEqual(PartnerFinanceFormatters.dueStatusLabel("DUE_TODAY"), "Đến hạn hôm nay")
        XCTAssertEqual(PartnerFinanceFormatters.dueStatusLabel("UPCOMING"), "Sắp đến hạn")
        XCTAssertEqual(PartnerFinanceFormatters.dueStatusLabel("PAID"), "Đã thanh toán")
        XCTAssertEqual(PartnerFinanceFormatters.dueStatusLabel("NO_DUE_DATE"), "Không có hạn")
        XCTAssertEqual(PartnerFinanceFormatters.periodStatusLabel("OPEN"), "Đang mở")
        XCTAssertEqual(PartnerFinanceFormatters.periodStatusLabel("CLOSED"), "Đã khóa")

        let periodId = "cccccccc-1111-4222-8333-dddddddddddd"
        var returnEmpty = true

        func makeTx(index: Int) -> [String: Any] {
            [
                "transaction_id": "tx-\(index)",
                "source_kind": "SUB_LEDGER",
                "ledger_scope": "PROJECT_ACCOUNTANT",
                "effective_date": "2026-12-03",
                "due_date": "2026-12-10",
                "tax_type": "VAT",
                "remaining_payable_minor": "100000",
                "due_status": index == 1 ? "OVERDUE" : "UPCOMING",
                "overdue_days": index == 1 ? 2 : 0,
                "document_no": String(format: "CN-%03d", index),
                "project_display_name": "Nhà máy Alpha",
                "contract_type": "OFFICIAL",
                "transaction_type": "DEBT_RECORDED",
                "transaction_category": "OBLIGATION",
                "amount_minor": "100000",
                "balance_delta_minor": "100000",
                "balance_after_minor": "100000",
                "is_reversed": index == 2,
                "reversed_document_no": index == 2 ? "RV-002" : NSNull()
            ]
        }

        MockURLProtocol.handler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/partner/finance" {
                let ov: [String: Any] = [
                    "ok": true,
                    "overview": [
                        "vendor": ["vendor_id": "v1", "display_name": "CTV Test"],
                        "partner": ["partner_kind": "COLLABORATOR", "partner_id": "v1", "display_name": "CTV Test", "tax_type": "VAT"],
                        "summary": [
                            "payable_minor": "3000000",
                            "sub_ledger_advance_minor": "0",
                            "shared_advance_balance_minor": "0",
                            "shared_advance_movement_count": 0,
                            "overdue_payable_minor": "100000",
                            "overdue_entry_count": 1,
                            "sub_ledger_count": 1,
                            "has_any_ledger": true
                        ],
                        "sub_ledgers": [],
                        "periods": [[
                            "period_id": periodId,
                            "period_code": "2026-12",
                            "label": "Kỳ 12/2026",
                            "start_date": "2026-12-01",
                            "end_date": "2026-12-31",
                            "status": "OPEN"
                        ]]
                    ]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: ov))
            }
            if path == "/api/partner/finance/transactions" {
                let query = req.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
                let page = Int(query.first(where: { $0.name == "page" })?.value ?? "1") ?? 1
                let dueStatus = query.first(where: { $0.name == "due_status" })?.value
                if returnEmpty {
                    let empty: [String: Any] = [
                        "ok": true,
                        "transactions": [
                            "filters": ["month": NSNull()],
                            "pagination": ["page": 1, "page_size": 25, "total_count": 0, "total_pages": 1],
                            "items": []
                        ]
                    ]
                    return (200, [:], try JSONSerialization.data(withJSONObject: empty))
                }
                if dueStatus == "OVERDUE" {
                    let filtered: [String: Any] = [
                        "ok": true,
                        "transactions": [
                            "filters": ["month": NSNull(), "due_status": "OVERDUE"],
                            "pagination": ["page": 1, "page_size": 25, "total_count": 1, "total_pages": 1],
                            "items": [makeTx(index: 1)]
                        ]
                    ]
                    return (200, [:], try JSONSerialization.data(withJSONObject: filtered))
                }
                let slice = page == 1 ? (1...25).map(makeTx) : (26...30).map(makeTx)
                let paged: [String: Any] = [
                    "ok": true,
                    "transactions": [
                        "filters": ["month": NSNull()],
                        "pagination": ["page": page, "page_size": 25, "total_count": 30, "total_pages": 2],
                        "items": slice
                    ]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: paged))
            }
            return (404, [:], Data())
        }

        let vm = PartnerFinanceViewModel(partnerService: PartnerPortalService(httpClient: makeMockClient()))
        await vm.selectTab(1)
        XCTAssertTrue(vm.transactionItems.isEmpty)
        XCTAssertFalse(vm.canLoadMoreTransactions)
        XCTAssertEqual(vm.periods.count, 1)

        returnEmpty = false
        await vm.selectTxPeriod(periodId)
        XCTAssertEqual(vm.transactionItems.count, 25)
        XCTAssertEqual(vm.transactionsTotalCount, 30)
        XCTAssertTrue(vm.canLoadMoreTransactions)
        XCTAssertTrue(vm.transactionItems[1].isReversed)
        XCTAssertEqual(vm.transactionItems[1].reversedDocumentNo, "RV-002")

        await vm.loadMoreTransactions()
        XCTAssertEqual(vm.transactionItems.count, 30)
        XCTAssertFalse(vm.canLoadMoreTransactions)

        // Changing filter resets back to page 1 and applies due_status
        await vm.selectDueStatus("OVERDUE")
        XCTAssertEqual(vm.transactionsPage, 1)
        XCTAssertEqual(vm.transactionItems.map(\.transactionId), ["tx-1"])
        let lastQuery = URLComponents(url: try XCTUnwrap(MockURLProtocol.capturedRequests.last?.url), resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertTrue(lastQuery.contains(where: { $0.name == "period_id" && $0.value == periodId }))
        XCTAssertFalse(lastQuery.contains(where: { $0.name == "month" }))
        XCTAssertTrue(lastQuery.contains(where: { $0.name == "due_status" && $0.value == "OVERDUE" }))
    }

    // 13. Network resilience: URLError.cancelled -> CancellationError, GET transient auto-retry (not POST), & history error isolation
    @MainActor
    func testHttpClientCancellationAndGetTransientRetryAndAttendanceHistoryIsolation() async throws {
        let client = makeMockClient()

        // 1. URLError(.cancelled) propagates as CancellationError (never surfaced as "Mất kết nối mạng")
        MockURLProtocol.handler = { _ in
            throw URLError(.cancelled)
        }
        do {
            _ = try await client.getJson("/api/public/jobs")
            XCTFail("Expected CancellationError")
        } catch is CancellationError {
            // Expected
        } catch {
            XCTFail("Expected CancellationError, got \(error)")
        }

        // 2. Idempotent GET retries transient URLError(.networkConnectionLost) twice and succeeds on attempt 3
        MockURLProtocol.capturedRequests = []
        var getAttempts = 0
        MockURLProtocol.handler = { _ in
            getAttempts += 1
            if getAttempts < 3 {
                throw URLError(.networkConnectionLost)
            }
            return (200, [:], Data(#"{"ok":true}"#.utf8))
        }
        let getRes = try await client.getJson("/api/public/jobs")
        XCTAssertEqual(getRes["ok"] as? Bool, true)
        XCTAssertEqual(getAttempts, 3)

        // 3. Non-idempotent POST does NOT auto-retry transient URLError (single attempt)
        var postAttempts = 0
        MockURLProtocol.handler = { _ in
            postAttempts += 1
            throw URLError(.networkConnectionLost)
        }
        do {
            _ = try await client.postJson("/api/worker/attendance/punch", bodyJson: ["x": 1])
            XCTFail("Expected network error on POST")
        } catch let err as PortalApiError {
            XCTAssertEqual(err.backendCode, "NETWORK_ERROR")
            XCTAssertEqual(postAttempts, 1)
        }

        // 4. WorkerAttendanceViewModel keeps punch card ready if /history fails transiently
        MockURLProtocol.handler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/worker/attendance/context" {
                let ctx: [String: Any] = [
                    "worker_account_id": "w1",
                    "server_now": "2026-12-04T03:00:00Z",
                    "today_vn": "2026-12-04",
                    "eligible_episodes": [[
                        "entry_id": "e1",
                        "employee_code": "NV01",
                        "first_work_date": "2026-12-01",
                        "project_id": "p1",
                        "project_display_name": "Công ty A",
                        "project_version": 1,
                        "location": ["radius_meters": 200]
                    ]],
                    "selection_required": false,
                    "ineligible_episodes": [],
                    "h_max_hours": 16,
                    "photo_required": true,
                    "gps_policy": ["max_radius_meters": 200, "max_accuracy_meters": 50, "max_gps_age_seconds": 60]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: ctx))
            }
            if path == "/api/worker/attendance/history" {
                throw URLError(.networkConnectionLost)
            }
            return (404, [:], Data())
        }

        let vm = WorkerAttendanceViewModel(
            workerService: WorkerPortalService(httpClient: client),
            locationProvider: MockLocationProvider(),
            cameraPermissionProvider: MockCameraPermissionProvider()
        )
        await vm.loadAll(prefetchGps: false)
        XCTAssertNil(vm.contextError)
        XCTAssertNotNil(vm.historyError)
        XCTAssertNotNil(vm.attContext)
        XCTAssertTrue(vm.canPunchIn)
        XCTAssertEqual(vm.selectedEntryId, "e1")
    }

    // 14. PR #87 Worker Identity: worker_id/worker_code, 0-episode & 404 fallback, multi-project ON+OFF pagination, null DOB, 401 & change-password
    @MainActor
    func testWorkerIdentityPr87ProfileZeroAndMultiProjectEpisodesPaginationAndNullDob() async throws {
        var scenario = "pr87_multi"
        MockURLProtocol.handler = { req in
            let path = req.url?.path ?? ""
            let query = req.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
            if path == "/api/worker/profile" {
                if scenario == "legacy_zero" {
                    let profile: [String: Any] = [
                        "ok": true,
                        "profile": [
                            "worker_account_id": "20000000-0000-4000-8000-000000000201",
                            "app_user_id": "30000000-0000-4000-8000-000000000301",
                            "display_name": "Nguyễn Văn Mới",
                            "cccd_masked": "********0101",
                            "cccd_last4": "0101",
                            "account_state": "ACTIVE",
                            "activated_at": "2026-12-08T01:00:00Z",
                            "must_change_password": true,
                            "password_changed_at": NSNull(),
                            "verified_episode_count": 0,
                            "version": 1
                        ]
                    ]
                    return (200, [:], try JSONSerialization.data(withJSONObject: profile))
                }
                let profile: [String: Any] = [
                    "ok": true,
                    "profile": [
                        "worker_account_id": "20000000-0000-4000-8000-000000000202",
                        "worker_id": "50000000-0000-4000-8000-000000000502",
                        "worker_code": "NLD-000502",
                        "app_user_id": "30000000-0000-4000-8000-000000000302",
                        "display_name": "Trần Thị Nhiều Đợt",
                        "cccd_masked": "********0456",
                        "cccd_last4": "0456",
                        "account_state": "ACTIVE",
                        "activated_at": "2026-12-01T08:00:00Z",
                        "must_change_password": false,
                        "password_changed_at": "2026-12-02T09:00:00Z",
                        "verified_episode_count": 28,
                        "version": 3
                    ]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: profile))
            }
            if path == "/api/worker/episodes" {
                if scenario == "empty_zero" {
                    let emptyPage: [String: Any] = [
                        "ok": true,
                        "worker_account_id": "20000000-0000-4000-8000-000000000201",
                        "page": 1,
                        "page_size": 25,
                        "total": 0,
                        "episodes": []
                    ]
                    return (200, [:], try JSONSerialization.data(withJSONObject: emptyPage))
                }
                if scenario == "empty_404" {
                    return (404, [:], Data(#"{"code":"WORKER_EPISODE_NOT_FOUND"}"#.utf8))
                }
                if scenario == "expired_401" {
                    return (401, [:], Data(#"{"code":"UNAUTHENTICATED"}"#.utf8))
                }
                let page = Int(query.first(where: { $0.name == "page" })?.value ?? "1") ?? 1
                let range = page == 1 ? (1...25) : (26...28)
                let items: [[String: Any]] = range.map { idx in
                    let isOff = idx % 2 == 0
                    let projectName = idx == 26 ? "Dự Án Hợp Nhất Gamma" : (idx % 3 == 0 ? "Nhà máy Beta" : "Nhà máy Alpha")
                    return [
                        "entry_id": "10000000-0000-4000-8000-\(String(format: "%012d", idx))",
                        "link_id": "40000000-0000-4000-8000-\(String(format: "%012d", idx))",
                        "employee_code": String(format: "hrp-2026-%04d", idx),
                        "project_id": idx % 3 == 0 ? "PRJ_BETA" : "PRJ_ALPHA",
                        "project_name": projectName,
                        "first_work_date": "2026-10-\(String(format: "%02d", min(idx, 28)))",
                        "labor_type": "TEMPORARY",
                        "labor_type_display": "Thời vụ",
                        "provider_type": "DIRECT",
                        "employment_status": isOff ? "OFF" : "ON",
                        "employment_status_effective_date": "2026-11-01",
                        "leave_date": isOff ? "2026-11-15" : NSNull(),
                        "verified_at": "2026-12-01T08:00:00Z",
                        "entry_version": 2
                    ]
                }
                let paged: [String: Any] = [
                    "ok": true,
                    "worker_account_id": "20000000-0000-4000-8000-000000000202",
                    "page": page,
                    "page_size": 25,
                    "total": 28,
                    "episodes": items
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: paged))
            }
            if path.hasPrefix("/api/worker/episodes/") {
                let detail: [String: Any] = [
                    "ok": true,
                    "episode": [
                        "worker_account_id": "20000000-0000-4000-8000-000000000202",
                        "entry_id": "10000000-0000-4000-8000-000000000026",
                        "link_id": "40000000-0000-4000-8000-000000000026",
                        "verified_at": "2026-12-01T08:00:00Z",
                        "employee_code": "hrp-2026-0026",
                        "project_id": "PRJ_GAMMA",
                        "project_name": "Dự Án Hợp Nhất Gamma",
                        "first_work_date": "2026-10-26",
                        "labor_type": "OFFICIAL",
                        "labor_type_display": "Chính thức",
                        "provider_type": "DIRECT",
                        "team_name": NSNull(),
                        "recruiter_name": "Nguyễn Tuyển Dụng",
                        "employment_status": "OFF",
                        "employment_status_effective_date": "2026-11-15",
                        "leave_date": "2026-11-15",
                        "display_name": "Trần Thị Nhiều Đợt",
                        "gender": "FEMALE",
                        "date_of_birth": NSNull(),
                        "cccd_masked": "********0456",
                        "cccd_last4": "0456",
                        "address_masked": NSNull(),
                        "phone_masked": "******6789",
                        "entry_version": 2,
                        "employment_status_history": [[
                            "event_id": "60000000-0000-4000-8000-000000000001",
                            "status": "OFF",
                            "effective_date": "2026-11-15",
                            "leave_date": "2026-11-15",
                            "version": 2,
                            "applied_at": "2026-11-15T10:00:00Z"
                        ]]
                    ]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: detail))
            }
            if path == "/api/auth/change-password" && req.httpMethod == "POST" {
                return (200, [:], Data(#"{"ok":true}"#.utf8))
            }
            return (404, [:], Data())
        }

        let client = makeMockClient()
        let workerService = WorkerPortalService(httpClient: client)
        let authService = PortalAuthService(httpClient: client)

        // 1. Profile with PR #87 worker_id & worker_code
        let pr87Profile = try await workerService.fetchProfile()
        XCTAssertEqual(pr87Profile.workerId, "50000000-0000-4000-8000-000000000502")
        XCTAssertEqual(pr87Profile.workerCode, "NLD-000502")
        XCTAssertEqual(pr87Profile.verifiedEpisodeCount, 28)

        // 2. Multi-project ON + OFF + merged history with pagination (25 -> 28) & session-scoped URL
        let episodesVm = WorkerEpisodesViewModel(workerService: workerService)
        await episodesVm.loadInitial()
        XCTAssertEqual(episodesVm.episodes.count, 25)
        XCTAssertEqual(episodesVm.total, 28)
        XCTAssertTrue(episodesVm.canLoadMore)
        XCTAssertTrue(episodesVm.episodes.contains(where: { $0.employmentStatus == "ON" }))
        XCTAssertTrue(episodesVm.episodes.contains(where: { $0.employmentStatus == "OFF" && $0.leaveDate == "2026-11-15" }))

        let epQuery = URLComponents(url: try XCTUnwrap(MockURLProtocol.capturedRequests.last?.url), resolvingAgainstBaseURL: false)?.queryItems ?? []
        for forbidden in ["worker_account_id", "worker_id", "app_user_id"] {
            XCTAssertFalse(epQuery.contains(where: { $0.name == forbidden }))
        }

        await episodesVm.loadMore()
        XCTAssertEqual(episodesVm.episodes.count, 28)
        XCTAssertFalse(episodesVm.canLoadMore)
        XCTAssertTrue(episodesVm.episodes.contains(where: { $0.projectName == "Dự Án Hợp Nhất Gamma" }))

        // 3. Episode detail with nullable date_of_birth decodes cleanly
        let detail = try await workerService.fetchEpisodeDetail(entryId: "10000000-0000-4000-8000-000000000026")
        XCTAssertNil(detail.dateOfBirth)
        XCTAssertEqual(detail.leaveDate, "2026-11-15")
        XCTAssertEqual(detail.employmentStatusHistory.count, 1)

        // 4. Legacy 0-episode profile & 0-episode list & 404 WORKER_EPISODE_NOT_FOUND
        scenario = "legacy_zero"
        let zeroProfile = try await workerService.fetchProfile()
        XCTAssertNil(zeroProfile.workerId)
        XCTAssertNil(zeroProfile.workerCode)
        XCTAssertTrue(zeroProfile.mustChangePassword)
        XCTAssertEqual(zeroProfile.verifiedEpisodeCount, 0)

        scenario = "empty_zero"
        await episodesVm.loadInitial()
        XCTAssertTrue(episodesVm.episodes.isEmpty)
        XCTAssertNil(episodesVm.errorMessage)
        XCTAssertFalse(episodesVm.canLoadMore)

        scenario = "empty_404"
        await episodesVm.loadInitial()
        XCTAssertTrue(episodesVm.episodes.isEmpty)
        XCTAssertNil(episodesVm.errorMessage)

        // 5. 401 session expiry triggers sessionExpired flag
        scenario = "expired_401"
        await episodesVm.loadInitial()
        XCTAssertTrue(episodesVm.sessionExpired)

        // 6. Password change validation & success
        try await authService.changePassword(
            currentPassword: "OldPassword123",
            newPassword: "NewPassword123",
            confirmPassword: "NewPassword123"
        )
    }

    // 15. Vendor empty ledger, large >2^53 *_minor precision, & nullable due_date / tax_type
    @MainActor
    func testVendorEmptyLedgerAndLargeMinorPrecisionAndOptionalDueFields() async throws {
        var mode = "empty_vendor"
        MockURLProtocol.handler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/partner/finance" {
                if mode == "empty_vendor" {
                    let emptyOv: [String: Any] = [
                        "ok": true,
                        "overview": [
                            "partner": [
                                "partner_kind": "VENDOR",
                                "partner_id": "v-empty-1",
                                "display_name": "Vendor Sổ Rỗng",
                                "tax_type": NSNull()
                            ],
                            "summary": [
                                "payable_minor": "0",
                                "sub_ledger_advance_minor": "0",
                                "shared_advance_balance_minor": "0",
                                "shared_advance_movement_count": 0,
                                "overdue_payable_minor": "0",
                                "overdue_entry_count": 0,
                                "sub_ledger_count": 0,
                                "has_any_ledger": false
                            ],
                            "sub_ledgers": [],
                            "available_projects": [],
                            "periods": []
                        ]
                    ]
                    return (200, [:], try JSONSerialization.data(withJSONObject: emptyOv))
                }
                let bigOv: [String: Any] = [
                    "ok": true,
                    "overview": [
                        "partner": [
                            "partner_kind": "VENDOR",
                            "partner_id": "v-big-1",
                            "display_name": "Vendor Lớn",
                            "tax_type": "VAT"
                        ],
                        "summary": [
                            "payable_minor": "9007199254740993",
                            "sub_ledger_advance_minor": "0",
                            "shared_advance_balance_minor": "0",
                            "shared_advance_movement_count": 0,
                            "sub_ledger_count": 1,
                            "has_any_ledger": true
                        ],
                        "sub_ledgers": [[
                            "book_key": "bk-big",
                            "ledger_scope": "PROJECT_ACCOUNTANT",
                            "project_id": "prj_big",
                            "project_display_name": "Dự Án Lớn",
                            "contract_type": "OFFICIAL",
                            "current_balance_minor": "9007199254740993",
                            "balance_direction": "PAYABLE",
                            "payable_minor": "9007199254740993",
                            "advance_minor": "0",
                            "entry_count": 1
                        ]],
                        "periods": []
                    ]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: bigOv))
            }
            if path == "/api/partner/finance/transactions" {
                if mode == "empty_vendor" {
                    let emptyTx: [String: Any] = [
                        "ok": true,
                        "transactions": [
                            "filters": ["month": NSNull(), "due_status": "all"],
                            "pagination": ["page": 1, "page_size": 25, "total_count": 0, "total_pages": 1],
                            "items": []
                        ]
                    ]
                    return (200, [:], try JSONSerialization.data(withJSONObject: emptyTx))
                }
                let bigTx: [String: Any] = [
                    "ok": true,
                    "transactions": [
                        "filters": ["month": NSNull()],
                        "pagination": ["page": 1, "page_size": 25, "total_count": 1, "total_pages": 1],
                        "items": [[
                            "transaction_id": "tx-big-1",
                            "source_kind": "SUB_LEDGER",
                            "ledger_scope": "PROJECT_ACCOUNTANT",
                            "effective_date": "2026-12-05",
                            "due_date": NSNull(),
                            "tax_type": NSNull(),
                            "due_status": "NO_DUE_DATE",
                            "overdue_days": NSNull(),
                            "document_no": "CN-9007",
                            "project_display_name": "Dự Án Lớn",
                            "contract_type": "OFFICIAL",
                            "transaction_type": "DEBT_RECORDED",
                            "transaction_category": "OBLIGATION",
                            "amount_minor": "9007199254740993",
                            "balance_delta_minor": "9007199254740993",
                            "balance_after_minor": "9007199254740993",
                            "is_reversed": false
                        ]]
                    ]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: bigTx))
            }
            if path == "/api/partner/finance/monthly" {
                let emptyMonthly: [String: Any] = [
                    "ok": true,
                    "report": [
                        "filters": ["month": NSNull(), "period_id": NSNull()],
                        "totals": [
                            "sub_ledger_count": 0,
                            "obligations_in_month_minor": "0",
                            "paid_in_month_minor": "0",
                            "advanced_in_month_minor": "0",
                            "closing_payable_minor": "0",
                            "closing_advance_minor": "0"
                        ],
                        "rows": []
                    ]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: emptyMonthly))
            }
            return (404, [:], Data())
        }

        let service = PartnerPortalService(httpClient: makeMockClient())

        // 1. Vendor empty ledger across overview, transactions, monthly
        let emptyOv = try await service.fetchFinanceOverview()
        XCTAssertEqual(emptyOv.partner?.partnerKind, "VENDOR")
        XCTAssertNil(emptyOv.partner?.taxType)
        XCTAssertFalse(emptyOv.summary.hasAnyLedger)
        XCTAssertTrue(emptyOv.subLedgers.isEmpty)

        let emptyTx = try await service.fetchFinanceTransactions()
        XCTAssertTrue(emptyTx.items.isEmpty)
        XCTAssertNil(emptyTx.filterMonth)

        let emptyMonthly = try await service.fetchFinanceMonthlyReport(month: "2026-12")
        XCTAssertNil(emptyMonthly.month)
        XCTAssertTrue(emptyMonthly.rows.isEmpty)

        // 2. Large >2^53 *_minor integer string precision + optional due fields
        mode = "big_vendor"
        let bigOv = try await service.fetchFinanceOverview()
        XCTAssertEqual(bigOv.summary.payableMinor, "9007199254740993")
        XCTAssertEqual(
            PartnerFinanceFormatters.formatVndMinor(bigOv.summary.payableMinor),
            "9.007.199.254.740.993 ₫"
        )

        let bigTx = try await service.fetchFinanceTransactions()
        let firstTx = try XCTUnwrap(bigTx.items.first)
        XCTAssertEqual(firstTx.amountMinor, "9007199254740993")
        XCTAssertNil(firstTx.dueDate)
        XCTAssertNil(firstTx.taxType)
        XCTAssertEqual(firstTx.dueStatus, "NO_DUE_DATE")
    }

    // 16. Deep link host scoping per build host (x-ai.click vs hrpartner.vn) + vlmb:// custom scheme
    func testDeepLinkHostScopingPerBuildEnvironmentAndCustomScheme() {
        XCTAssertEqual(
            PortalRouteGuard.extractDeepLinkPath(
                from: URL(string: "https://x-ai.click/partner/finance")!,
                allowedHost: "x-ai.click"
            ),
            "/partner/finance"
        )
        XCTAssertNil(
            PortalRouteGuard.extractDeepLinkPath(
                from: URL(string: "https://x-ai.click/partner/finance")!,
                allowedHost: "hrpartner.vn"
            )
        )
        XCTAssertEqual(
            PortalRouteGuard.extractDeepLinkPath(
                from: URL(string: "https://hrpartner.vn/viec-lam/cong-ty-a")!,
                allowedHost: "hrpartner.vn"
            ),
            "/viec-lam/cong-ty-a"
        )
        XCTAssertNil(
            PortalRouteGuard.extractDeepLinkPath(
                from: URL(string: "https://hrpartner.vn/viec-lam/cong-ty-a")!,
                allowedHost: "x-ai.click"
            )
        )
        XCTAssertEqual(
            PortalRouteGuard.extractDeepLinkPath(
                from: URL(string: "vlmb://partner/finance")!,
                allowedHost: "hrpartner.vn"
            ),
            "/partner/finance"
        )
        XCTAssertEqual(
            PortalRouteGuard.extractDeepLinkPath(
                from: URL(string: "vlmb://worker/history")!,
                allowedHost: "x-ai.click"
            ),
            "/worker/history"
        )
        XCTAssertEqual(
            PortalRouteGuard.extractDeepLinkPath(
                from: URL(string: "vlmb:///viec-lam")!,
                allowedHost: "hrpartner.vn"
            ),
            "/viec-lam"
        )
    }

    // 17. Monthly attendance calendar cells, auto-pagination across month boundaries, markers & summary counts
    @MainActor
    func testAttendanceMonthlyHistoryCalendarAndAutoPagination() async throws {
        // 2026-12-01 is Tuesday -> 1 leading nil (Mon), 31 dates, padded to multiple of 7 (35 cells)
        let decCells = AttendanceDateUtils.monthCalendarCells(for: "2026-12")
        XCTAssertEqual(decCells.count, 35)
        XCTAssertNil(decCells[0])
        XCTAssertEqual(decCells[1], "2026-12-01")
        XCTAssertEqual(decCells.compactMap { $0 }.count, 31)
        XCTAssertEqual(AttendanceDateUtils.formatYearMonthHeadingVi("2026-12"), "Tháng 12, 2026")

        var fetchedHistoryPages: [Int] = []
        MockURLProtocol.handler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/worker/attendance/context" {
                let ctx: [String: Any] = [
                    "worker_account_id": "w1",
                    "server_now": "2026-12-08T04:00:00Z",
                    "today_vn": "2026-12-08",
                    "eligible_episodes": [],
                    "selection_required": false,
                    "ineligible_episodes": [],
                    "h_max_hours": 16,
                    "photo_required": true,
                    "gps_policy": ["max_radius_meters": 200, "max_accuracy_meters": 50, "max_gps_age_seconds": 60]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: ctx))
            }
            if path == "/api/worker/attendance/history" {
                let query = req.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
                let page = Int(query.first(where: { $0.name == "page" })?.value ?? "1") ?? 1
                fetchedHistoryPages.append(page)
                if page == 1 {
                    let p1: [String: Any] = [
                        "items": [
                            [
                                "event_id": "ev-dec-8",
                                "checkout_event_id": "ev-dec-8-out",
                                "project": "Compal",
                                "recorded_at": "2026-12-08T01:00:00Z",
                                "checkout_at": "2026-12-08T10:00:00Z",
                                "checkin_photo_state": "AVAILABLE",
                                "checkout_photo_state": "AVAILABLE",
                                "status": "COMPLETED"
                            ],
                            [
                                "event_id": "ev-dec-7",
                                "checkout_event_id": NSNull(),
                                "project": "Compal",
                                "recorded_at": "2026-12-07T01:00:00Z",
                                "checkout_at": NSNull(),
                                "checkin_photo_state": "AVAILABLE",
                                "checkout_photo_state": "NONE",
                                "status": "OPEN"
                            ]
                        ],
                        "has_more": true
                    ]
                    return (200, [:], try JSONSerialization.data(withJSONObject: p1))
                }
                if page == 2 {
                    let p2: [String: Any] = [
                        "items": [
                            [
                                "event_id": "ev-dec-2",
                                "checkout_event_id": NSNull(),
                                "project": "Compal",
                                "recorded_at": "2026-12-02T01:00:00Z",
                                "checkout_at": NSNull(),
                                "checkin_photo_state": "AVAILABLE",
                                "checkout_photo_state": "NONE",
                                "status": "MISSING_CHECKOUT"
                            ],
                            [
                                "event_id": "ev-nov-29",
                                "checkout_event_id": "ev-nov-29-out",
                                "project": "Alpha",
                                "recorded_at": "2026-11-29T01:00:00Z",
                                "checkout_at": "2026-11-29T10:00:00Z",
                                "checkin_photo_state": "AVAILABLE",
                                "checkout_photo_state": "AVAILABLE",
                                "status": "COMPLETED"
                            ]
                        ],
                        "has_more": true
                    ]
                    return (200, [:], try JSONSerialization.data(withJSONObject: p2))
                }
                let p3: [String: Any] = [
                    "items": [[
                        "event_id": "ev-nov-15",
                        "checkout_event_id": "ev-nov-15-out",
                        "project": "Alpha",
                        "recorded_at": "2026-11-15T01:00:00Z",
                        "checkout_at": "2026-11-15T10:00:00Z",
                        "checkin_photo_state": "AVAILABLE",
                        "checkout_photo_state": "AVAILABLE",
                        "status": "COMPLETED"
                    ]],
                    "has_more": false
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: p3))
            }
            return (404, [:], Data())
        }

        let fixedNow = AttendanceDateUtils.parseUtcNoonDate("2026-12-08")!
        let vm = WorkerAttendanceViewModel(
            workerService: WorkerPortalService(httpClient: makeMockClient()),
            locationProvider: MockLocationProvider(),
            cameraPermissionProvider: MockCameraPermissionProvider(),
            nowProvider: { fixedNow }
        )

        await vm.loadAll(prefetchGps: false)
        XCTAssertEqual(fetchedHistoryPages, [1])
        XCTAssertEqual(vm.selectedHistoryMonth, "2026-12")
        XCTAssertEqual(vm.displayedHistoryItems.count, 2)

        // Switching to month mode auto-fetches page 2 (Dec 2 & Nov 29) and STOPS before page 3
        await vm.switchHistoryViewMode(.month)
        XCTAssertEqual(fetchedHistoryPages, [1, 2])
        XCTAssertEqual(vm.displayedHistoryItems.map(\.eventId), ["ev-dec-8", "ev-dec-7", "ev-dec-2"])
        XCTAssertEqual(vm.selectedMonthDistinctDaysCount, 3)
        XCTAssertEqual(vm.selectedMonthCompletedCount, 1)
        XCTAssertEqual(vm.selectedMonthIncompleteCount, 1)
        XCTAssertEqual(vm.historyDayMarkers["2026-12-08"], .completed)
        XCTAssertEqual(vm.historyDayMarkers["2026-12-07"], .open)
        XCTAssertEqual(vm.historyDayMarkers["2026-12-02"], .attention)

        // Filtering single day inside month mode & clearing back to whole month
        vm.selectedHistoryDateIso = "2026-12-07"
        XCTAssertEqual(vm.displayedHistoryItems.map(\.eventId), ["ev-dec-7"])
        vm.selectedHistoryDateIso = nil
        XCTAssertEqual(vm.displayedHistoryItems.count, 3)

        // Shifting to previous month ("2026-11") fetches page 3 and displays both Nov items
        await vm.shiftHistoryMonth(delta: -1, todayIso: "2026-12-08")
        XCTAssertEqual(vm.selectedHistoryMonth, "2026-11")
        XCTAssertEqual(fetchedHistoryPages, [1, 2, 3])
        XCTAssertEqual(vm.displayedHistoryItems.map(\.eventId), ["ev-nov-29", "ev-nov-15"])
        XCTAssertEqual(vm.selectedMonthDistinctDaysCount, 2)
        XCTAssertEqual(vm.selectedMonthCompletedCount, 2)
    }

    // 18. 401 AUTH_INVALID_CURRENT_PASSWORD / AUTH_INVALID_CREDENTIALS do NOT trigger isSessionExpired or wipe cookies
    func testChangePassword401InvalidCurrentPasswordPreservesSessionAndCookies() async throws {
        let backing = InMemoryKeychainBacking()
        let cookieStore = HostScopedCookieStore(backing: backing)
        let uatUrl = URL(string: "https://x-ai.click/api/auth/login")!
        cookieStore.saveFromResponse(
            url: uatUrl,
            allHeaderFields: ["Set-Cookie": "sb-session=active-token; Path=/; HttpOnly; Secure"]
        )
        XCTAssertTrue(cookieStore.hasCookies(forBaseUrl: "https://x-ai.click"))

        MockURLProtocol.handler = { req in
            if req.url?.path == "/api/auth/change-password" {
                return (401, ["Content-Type": "application/json"], Data(#"{"ok":false,"code":"AUTH_INVALID_CURRENT_PASSWORD"}"#.utf8))
            }
            return (404, [:], Data())
        }

        let client = makeMockClient(baseUrl: "https://x-ai.click", cookieStore: cookieStore)
        let authService = PortalAuthService(httpClient: client)

        do {
            try await authService.changePassword(
                currentPassword: "WrongCurrent123",
                newPassword: "NewStrongPassword123",
                confirmPassword: "NewStrongPassword123"
            )
            XCTFail("Expected 401 AUTH_INVALID_CURRENT_PASSWORD")
        } catch let err as PortalApiError {
            XCTAssertEqual(err.statusCode, 401)
            XCTAssertEqual(err.backendCode, "AUTH_INVALID_CURRENT_PASSWORD")
            XCTAssertFalse(err.isSessionExpired, "401 AUTH_INVALID_CURRENT_PASSWORD must NOT mark session expired")
            XCTAssertEqual(err.message, "Mật khẩu hiện tại không chính xác.")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        // Session cookies MUST still exist after wrong current password on /api/auth/change-password
        XCTAssertTrue(cookieStore.hasCookies(forBaseUrl: "https://x-ai.click"))

        // 401 AUTH_INVALID_CREDENTIALS must also NOT mark isSessionExpired
        let badCredsErr = PortalApiError.mapHttpError(
            statusCode: 401,
            bodyData: Data(#"{"ok":false,"code":"AUTH_INVALID_CREDENTIALS"}"#.utf8)
        )
        XCTAssertFalse(badCredsErr.isSessionExpired)
        XCTAssertEqual(badCredsErr.message, "Thông tin đăng nhập không chính xác.")

        // Genuine 401 UNAUTHENTICATED still marks session expired and triggers logout/cookie wipe on fetchSession
        MockURLProtocol.handler = { _ in
            (401, ["Content-Type": "application/json"], Data(#"{"ok":false,"code":"UNAUTHENTICATED"}"#.utf8))
        }
        let session = try await authService.fetchSession()
        XCTAssertNil(session)
        XCTAssertFalse(cookieStore.hasCookies(forBaseUrl: "https://x-ai.click"))
    }

    // 19. PublicJobs ignores unknown future public keys while recursively rejecting all 16 forbidden internal keys
    func testPublicJobsIgnoresUnknownPublicFieldsAndRecursivelyRejectsForbiddenKeys() throws {
        let baseItem: [String: Any] = [
            "id": "5e25e08d-eaca-438b-b4ca-33bf5f4e7024",
            "brief_id": "5e25e08d-eaca-438b-b4ca-33bf5f4e7024",
            "public_slug": "test-job-5e25e08d",
            "version": 2,
            "published_at": "2026-12-03T05:31:48Z",
            "updated_at": "2026-12-03T05:31:48Z",
            "new_future_item_tag": "HOT",
            "location": [
                "province_code": "VINH_PHUC",
                "province_name": "Vĩnh Phúc",
                "industrial_park_code": "VP_BA_THIEN_1",
                "industrial_park_name": "KCN Bá Thiện 1",
                "geo_zone_v2": "NORTH"
            ],
            "general": [
                "customer_name": "Công Ty A",
                "job_description": "Lắp ráp linh kiện",
                "environment_types": ["NORMAL_ROOM"],
                "work_postures": ["SITTING"],
                "shift_pattern": "TWO_SHIFTS",
                "labor_types": [["labor_type_key": "TEMPORARY", "display_name": "Thời vụ", "priority_badge": 1]],
                "future_summary": "Chấp nhận sinh viên"
            ],
            "candidate": [
                "gender_requirement": "ANY",
                "gender_label": "Nam/Nữ",
                "education_requirement": "NONE",
                "experience_required": false,
                "accept_former_customer_workers": true
            ],
            "compensation": [
                "base_salary_vnd": "6000000",
                "salary_advance_available": true,
                "weekly_salary_available": false,
                "ppe_provided": true,
                "tet_bonus_note": "Thưởng lễ Tết"
            ],
            "documents": [
                "require_original_cccd_and_copy": true,
                "require_certified_resume": false,
                "require_health_certificate_within_6_months": false,
                "require_photo_3x4": false,
                "require_degree_or_certificate": false,
                "require_social_insurance_book": false,
                "require_other_documents": false
            ]
        ]

        let validListEnvelope: [String: Any] = [
            "schema_version": 1,
            "future_meta": ["cache": "miss"],
            "data": [
                "new_banner_title": "Tuyển gấp cuối năm",
                "items": [baseItem],
                "pagination": ["page": 1, "page_size": 12, "total_count": 1, "total_pages": 1, "has_next": false],
                "facets": [
                    "total_published_count": 1,
                    "provinces": [["province_code": "VINH_PHUC", "display_name": "Vĩnh Phúc", "job_count": 1, "region": "NORTH"]],
                    "industrial_parks": [],
                    "labor_types": []
                ]
            ]
        ]

        let parsedList = try PublicJobsContract.parseListEnvelope(validListEnvelope)
        XCTAssertEqual(parsedList.items.count, 1)
        XCTAssertEqual(parsedList.items.first?.baseSalaryDisplay, "6.000.000 đ")

        // Every one of the 16 forbidden keys must fail even when nested inside item.general
        for forbiddenKey in PublicJobsContract.forbiddenInternalKeys {
            var badItem = baseItem
            var badGeneral = (badItem["general"] as? [String: Any]) ?? [:]
            badGeneral[forbiddenKey] = "leak"
            badItem["general"] = badGeneral
            let badEnvelope: [String: Any] = [
                "schema_version": 1,
                "data": [
                    "items": [badItem],
                    "pagination": ["page": 1, "page_size": 12, "total_count": 1, "total_pages": 1],
                    "facets": ["total_published_count": 1, "provinces": [], "industrial_parks": [], "labor_types": []]
                ]
            ]
            XCTAssertThrowsError(try PublicJobsContract.parseListEnvelope(badEnvelope), "Must reject nested forbidden key \(forbiddenKey)") { err in
                XCTAssertEqual((err as? PortalApiError)?.backendCode, "PUBLIC_JOBS_FORBIDDEN_FIELD")
            }
        }

        // Wrong schema_version must still be rejected
        let wrongSchema: [String: Any] = ["schema_version": 99, "data": [:]]
        XCTAssertThrowsError(try PublicJobsContract.parseListEnvelope(wrongSchema)) { err in
            XCTAssertEqual((err as? PortalApiError)?.backendCode, "PUBLIC_JOBS_CONTRACT_INVALID")
        }
    }

    // 20. P2 error messages, partner_code->code fallback, unblocked reversed_document_no, & monthly legacy_rows
    func testP2ErrorMappingsPartnerCodeFallbackReversedDocAndMonthlyLegacyRows() async throws {
        XCTAssertEqual(
            PortalApiError.mapHttpError(statusCode: 400, bodyData: Data(#"{"code":"PARTNER_INVALID"}"#.utf8)).message,
            "Thông tin hồ sơ đối tác chưa hợp lệ. Vui lòng kiểm tra lại."
        )
        XCTAssertEqual(
            PortalApiError.mapHttpError(statusCode: 409, bodyData: Data(#"{"code":"PARTNER_CONFLICT"}"#.utf8)).message,
            "Hồ sơ đã được cập nhật ở nơi khác. Vui lòng tải lại và thử lại."
        )
        XCTAssertEqual(
            PortalApiError.mapHttpError(
                statusCode: 503,
                bodyData: Data(#"{"code":"MAINTENANCE_MODE","message":"Hệ thống đang nâng cấp dữ liệu tới 15:00."}"#.utf8)
            ).message,
            "Hệ thống đang nâng cấp dữ liệu tới 15:00."
        )
        XCTAssertEqual(
            PortalApiError.mapHttpError(statusCode: 503, bodyData: Data(#"{"code":"MAINTENANCE_MODE"}"#.utf8)).message,
            "Hệ thống đang bảo trì. Vui lòng thử lại sau."
        )
        XCTAssertEqual(
            PortalApiError.mapHttpError(statusCode: 400, bodyData: Data(#"{"code":"AUTH_PASSWORD_TOO_WEAK"}"#.utf8)).message,
            "Mật khẩu mới chưa đủ mạnh. Vui lòng chọn mật khẩu tối thiểu 8 ký tự và không dùng mật khẩu mặc định."
        )
        XCTAssertEqual(
            PortalApiError.mapHttpError(statusCode: 409, bodyData: Data(#"{"code":"OPEN_SHIFT_PROJECT_MISMATCH"}"#.utf8)).message,
            "Dự án hiện tại không khớp với ca đang mở. Hệ thống sẽ tải lại trạng thái ca."
        )

        MockURLProtocol.handler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/partner/profile" {
                let json: [String: Any] = [
                    "ok": true,
                    "profile": [
                        "display_name": "Đối tác Fallback",
                        "address": "Hà Nội",
                        "phone": "0912345678",
                        "code": "vnd_legacy_009",
                        "partner_kind": "VENDOR",
                        "version": 4
                    ]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: json))
            }
            if path == "/api/partner/finance/transactions" {
                let json: [String: Any] = [
                    "ok": true,
                    "transactions": [
                        "filters": ["month": NSNull()],
                        "pagination": ["page": 1, "page_size": 25, "total_count": 1, "total_pages": 1],
                        "items": [[
                            "transaction_id": "tx-rev-side-2",
                            "source_kind": "SUB_LEDGER",
                            "ledger_scope": "PROJECT_ACCOUNTANT",
                            "effective_date": "2026-12-10",
                            "document_no": "RV-1002",
                            "transaction_type": "REVERSAL",
                            "transaction_category": "REVERSAL",
                            "amount_minor": "250000",
                            "balance_delta_minor": "-250000",
                            "balance_after_minor": "0",
                            "is_reversed": false,
                            "reversed_document_no": "CN-1001"
                        ]]
                    ]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: json))
            }
            if path == "/api/partner/finance/monthly" {
                let json: [String: Any] = [
                    "ok": true,
                    "report": [
                        "filters": ["month": "2026-12"],
                        "totals": [
                            "sub_ledger_count": 0,
                            "obligations_in_month_minor": "1200000",
                            "paid_in_month_minor": "200000",
                            "advanced_in_month_minor": "0",
                            "closing_payable_minor": "1000000",
                            "closing_advance_minor": "0"
                        ],
                        "rows": [],
                        "legacy_rows": [[
                            "balance_before_month_minor": "500000",
                            "obligations_in_month_minor": "1200000",
                            "paid_and_advanced_in_month_minor": "200000",
                            "closing_balance_minor": "1500000",
                            "closing_direction": "PAYABLE",
                            "overdue_payable_minor": "300000",
                            "overdue_entry_count": 1,
                            "in_month_entry_count": 2
                        ]]
                    ]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: json))
            }
            return (404, [:], Data())
        }

        let partnerService = PartnerPortalService(httpClient: makeMockClient())
        let profile = try await partnerService.fetchProfile()
        XCTAssertEqual(profile.partnerCode, "vnd_legacy_009")

        let txPage = try await partnerService.fetchFinanceTransactions()
        let tx = try XCTUnwrap(txPage.items.first)
        XCTAssertFalse(tx.isReversed)
        XCTAssertEqual(tx.reversedDocumentNo, "CN-1001")

        let report = try await partnerService.fetchFinanceMonthlyReport(month: "2026-12")
        XCTAssertTrue(report.rows.isEmpty)
        XCTAssertEqual(report.legacyRows.count, 1)
        let lrow = try XCTUnwrap(report.legacyRows.first)
        XCTAssertEqual(lrow.balanceBeforeMonthMinor, "500000")
        XCTAssertEqual(lrow.obligationsInMonthMinor, "1200000")
        XCTAssertEqual(lrow.paidAndAdvancedInMonthMinor, "200000")
        XCTAssertEqual(lrow.closingBalanceMinor, "1500000")
        XCTAssertEqual(lrow.closingDirection, "PAYABLE")
        XCTAssertEqual(lrow.overduePayableMinor, "300000")
        XCTAssertEqual(lrow.overdueEntryCount, 1)
        XCTAssertEqual(lrow.inMonthEntryCount, 2)
    }

    // 21. First-party requests attach X-App-Version / X-App-Build / X-App-Id; external presigned R2/S3 URLs do NOT
    func testFirstPartyRequestsAttachAppVersionHeadersAndExcludeExternalPresignedHosts() async throws {
        MockURLProtocol.handler = { _ in
            (200, ["Content-Type": "application/json"], Data(#"{"ok":true}"#.utf8))
        }
        let client = makeMockClient(baseUrl: "https://hrpartner.vn")
        _ = try await client.getJson("/api/public/jobs")

        let req = try XCTUnwrap(MockURLProtocol.capturedRequests.first)
        XCTAssertEqual(req.headers["X-App-Version"], PortalEnvironment.appVersionHeaderValue)
        XCTAssertEqual(req.headers["X-App-Build"], PortalEnvironment.appBuildHeaderValue)
        XCTAssertEqual(req.headers["X-App-Id"], PortalEnvironment.appIdHeaderValue)

        XCTAssertTrue(client.isFirstPartyApiUrl(URL(string: "https://hrpartner.vn/api/worker/profile")))
        XCTAssertFalse(client.isFirstPartyApiUrl(URL(string: "https://bucket.r2.cloudflarestorage.com/upload.jpg?X-Amz-Signature=123")))

        var presignedReq = URLRequest(url: URL(string: "https://bucket.r2.cloudflarestorage.com/upload.jpg?X-Amz-Signature=123")!)
        presignedReq.httpMethod = "PUT"
        client.applyFirstPartyHeaders(to: &presignedReq)
        XCTAssertNil(presignedReq.value(forHTTPHeaderField: "X-App-Version"))
        XCTAssertNil(presignedReq.value(forHTTPHeaderField: "X-App-Build"))
        XCTAssertNil(presignedReq.value(forHTTPHeaderField: "X-App-Id"))
    }

    // 22. Worker Complaints: 4 active creation categories (OTHER read-only fallback), no title/is_confidential_to_pm sent, max 10 photos
    func testWorkerComplaintsForwardCompatDecodingPmLockMultipartAndValidation() async throws {
        // 1) Strictly 4 active creation categories (2x2 order, no OTHER), OTHER still displays as "Khác" for existing records
        XCTAssertEqual(
            WorkerComplaintCategory.allCases.map(\.rawValue),
            ["ATTENDANCE", "PAYROLL_ADVANCE", "WORKPLACE_ENVIRONMENT", "PROJECT_MANAGER"]
        )
        XCTAssertFalse(WorkerComplaintCategory.allCases.map(\.rawValue).contains("OTHER"))
        XCTAssertEqual(WorkerComplaintCategory.displayLabel(forRaw: "OTHER"), "Khác")
        for cat in WorkerComplaintCategory.allCases {
            XCTAssertNotNil(UIImage(systemName: cat.systemImage), "Missing SF Symbol \(cat.systemImage) for \(cat.rawValue)")
            XCTAssertFalse(cat.shortHint.isEmpty)
        }
        XCTAssertTrue(WorkerComplaintCategory.projectManager.forcesConfidentialToPm)
        XCTAssertFalse(WorkerComplaintCategory.attendance.forcesConfidentialToPm)
        XCTAssertFalse(WorkerComplaintCategory.payrollAdvance.forcesConfidentialToPm)
        XCTAssertFalse(WorkerComplaintCategory.workplaceEnvironment.forcesConfidentialToPm)
        XCTAssertEqual(WorkerComplaintStatus.displayLabel(forRaw: "OPEN"), "Mới gửi")
        XCTAssertEqual(WorkerComplaintStatus.displayLabel(forRaw: "IN_PROGRESS"), "Đang xử lý")
        XCTAssertEqual(WorkerComplaintStatus.displayLabel(forRaw: "RESOLVED"), "Đã xong")
        XCTAssertEqual(WorkerComplaintStatus.displayLabel(forRaw: "REJECTED"), "Từ chối")
        XCTAssertEqual(WorkerReferralProgressStatus.displayLabel(forRaw: "SUBMITTED"), "Đã gửi")
        XCTAssertEqual(WorkerReferralProgressStatus.displayLabel(forRaw: "CONTACTING"), "Đã liên hệ")
        XCTAssertEqual(WorkerReferralProgressStatus.displayLabel(forRaw: "HIRED"), "Đã đi làm")
        XCTAssertEqual(WorkerReferralProgressStatus.displayLabel(forRaw: "NOT_ELIGIBLE"), "Chưa phù hợp")
        XCTAssertTrue(WorkerComplaintStatus.isClosed(rawStatus: "RESOLVED"))
        XCTAssertTrue(WorkerComplaintStatus.isClosed(rawStatus: "REJECTED"))
        XCTAssertFalse(WorkerComplaintStatus.isClosed(rawStatus: "OPEN"))
        XCTAssertFalse(WorkerComplaintStatus.isClosed(rawStatus: "IN_PROGRESS"))

        // 2) Forward-compat decoding with unknown keys & unknown enum strings
        let listJson: [String: Any] = [
            "worker_account_id": "wa-100",
            "total": 2,
            "limit": 20,
            "offset": 0,
            "future_banner_flag": true,
            "counts": [
                "total": 2,
                "open": 1,
                "in_progress": 0,
                "resolved": 1,
                "rejected": 0,
                "archived_future": 9
            ],
            "items": [
                [
                    "complaint_id": "c-001",
                    "complaint_code": "KN-202612-0001",
                    "category": "PROJECT_MANAGER",
                    "is_confidential_to_pm": true,
                    "routing_tier": "HR_BOD_ONLY",
                    "title": "Phản ánh điều phối ca",
                    "status": "OPEN",
                    "entry_id": "e-001",
                    "project_id": "chflex",
                    "project_name": "Cty TNHH CH FLEX VINA",
                    "photo_count": 2,
                    "message_count": 1,
                    "resolution_summary": NSNull(),
                    "version": 1,
                    "created_at": "2026-12-16T05:30:00.123Z",
                    "updated_at": "2026-12-16T05:30:00.123Z",
                    "resolved_at": NSNull(),
                    "extra_server_priority": "HIGH"
                ],
                [
                    "complaint_id": "c-002",
                    "complaint_code": "KN-202612-0002",
                    "category": "FUTURE_NEW_CATEGORY",
                    "is_confidential_to_pm": false,
                    "routing_tier": "FUTURE_TIER",
                    "title": "Góp ý bếp ăn",
                    "status": "FUTURE_ESCALATED",
                    "photo_count": 0,
                    "message_count": 0,
                    "version": 3,
                    "created_at": "2026-12-15T01:00:00.000Z",
                    "updated_at": "2026-12-15T02:00:00.000Z"
                ]
            ],
            "episodes": [
                [
                    "entry_id": "e-001",
                    "employee_code": "HRP-001",
                    "project_id": "chflex",
                    "project_name": "Cty TNHH CH FLEX VINA",
                    "first_work_date": "2026-12-01",
                    "employment_status": "WORKING",
                    "future_shift_group": "A"
                ]
            ]
        ]

        let page = WorkerComplaintContract.parseComplaintsPage(listJson)
        XCTAssertEqual(page.workerAccountId, "wa-100")
        XCTAssertEqual(page.counts.open, 1)
        XCTAssertEqual(page.counts.resolved, 1)
        XCTAssertEqual(page.items.count, 2)
        XCTAssertTrue(page.items[0].isHrBodOnly)
        XCTAssertEqual(page.items[0].photoCount, 2)
        XCTAssertEqual(page.items[1].category, "FUTURE_NEW_CATEGORY")
        XCTAssertEqual(WorkerComplaintCategory.displayLabel(forRaw: page.items[1].category), "FUTURE_NEW_CATEGORY")
        XCTAssertEqual(WorkerComplaintStatus.displayLabel(forRaw: page.items[1].status), "FUTURE_ESCALATED")
        XCTAssertEqual(page.episodes.count, 1)

        // 3) Detail decoding with unknown keys & defensive INTERNAL_ONLY filtering
        let detailJson: [String: Any] = [
            "complaint": [
                "complaint_id": "c-001",
                "complaint_code": "KN-202612-0001",
                "category": "PROJECT_MANAGER",
                "is_confidential_to_pm": true,
                "routing_tier": "HR_BOD_ONLY",
                "title": "Phản ánh điều phối ca",
                "description": "Chi tiết sự việc ca đêm ngày 15/12 tại xưởng A.",
                "status": "IN_PROGRESS",
                "project_name": "Cty TNHH CH FLEX VINA",
                "version": 2,
                "created_at": "2026-12-16T05:30:00.123Z",
                "updated_at": "2026-12-16T06:00:00.000Z",
                "future_audit_tag": "x1",
                "photos": [
                    [
                        "photo_id": "p-2",
                        "sort_order": 2,
                        "mime_type": "image/webp",
                        "size_bytes": 54321,
                        "url": "/api/worker/complaints/c-001/photos/p-2",
                        "created_at": "2026-12-16T05:30:00.123Z"
                    ],
                    [
                        "photo_id": "p-1",
                        "sort_order": 1,
                        "mime_type": "image/jpeg",
                        "size_bytes": 12345,
                        "url": "/api/worker/complaints/c-001/photos/p-1",
                        "created_at": "2026-12-16T05:30:00.123Z",
                        "extra_thumb": "ignored"
                    ]
                ],
                "messages": [
                    [
                        "message_id": "m-1",
                        "sender_kind": "STAFF",
                        "sender_display_label": "Nhân sự / Ban Quản trị",
                        "visibility": "PUBLIC",
                        "body": "Chúng tôi đã tiếp nhận.",
                        "created_at": "2026-12-16T05:45:00.000Z",
                        "extra_meta": 123
                    ],
                    [
                        "message_id": "m-internal-leaked",
                        "sender_kind": "STAFF",
                        "sender_display_label": "Internal",
                        "visibility": "INTERNAL_ONLY",
                        "body": "Should never show",
                        "created_at": "2026-12-16T05:46:00.000Z"
                    ]
                ]
            ]
        ]
        let detail = try WorkerComplaintContract.parseComplaintDetailEnvelope(detailJson)
        XCTAssertEqual(detail.photos.map(\.photoId), ["p-1", "p-2"])
        XCTAssertEqual(detail.publicMessages.map(\.messageId), ["m-1"])
        XCTAssertTrue(detail.isHrBodOnly)
        XCTAssertFalse(detail.isClosed)

        // 4) Max 10 photos validation (10 allowed, >10 rejected) + photo size/MIME validation + UIImage compression
        XCTAssertEqual(WorkerComplaintContract.maxPhotos, 10)
        let sampleJpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0xFF, 0xD9])
        let tenPhotos = (1...10).map {
            WorkerComplaintPhotoUpload(fileName: "p\($0).jpg", mimeType: "image/jpeg", data: sampleJpeg)
        }
        let tenPhotoParts = try WorkerComplaintContract.buildCreateMultipartParts(
            category: .attendance,
            description: "Tôi đã chấm công đầy đủ nhưng bảng công chưa ghi nhận.",
            entryId: nil,
            photos: tenPhotos,
            idempotencyKey: "complaint-key-12345678"
        )
        XCTAssertEqual(tenPhotoParts.files.count, 10)
        XCTAssertFalse(tenPhotoParts.fields.contains(where: { $0.name == "title" }))
        XCTAssertFalse(tenPhotoParts.fields.contains(where: { $0.name == "is_confidential_to_pm" }))

        let elevenPhotos = (1...11).map {
            WorkerComplaintPhotoUpload(fileName: "p\($0).jpg", mimeType: "image/jpeg", data: sampleJpeg)
        }
        XCTAssertThrowsError(
            try WorkerComplaintContract.buildCreateMultipartParts(
                category: .attendance,
                description: "Tôi đã chấm công đầy đủ nhưng bảng công chưa ghi nhận.",
                entryId: nil,
                photos: elevenPhotos,
                idempotencyKey: "complaint-key-12345678"
            )
        ) { err in
            XCTAssertEqual((err as? PortalApiError)?.backendCode, "WORKER_COMPLAINT_TOO_MANY_PHOTOS")
        }

        let badMimePhoto = WorkerComplaintPhotoUpload(fileName: "doc.pdf", mimeType: "application/pdf", data: Data([0x25, 0x50]))
        XCTAssertThrowsError(
            try WorkerComplaintContract.buildCreateMultipartParts(
                category: .workplaceEnvironment,
                description: "Nội dung chi tiết tối thiểu 10 ký tự hợp lệ.",
                entryId: nil,
                photos: [badMimePhoto],
                idempotencyKey: "complaint-key-12345678"
            )
        ) { err in
            XCTAssertEqual((err as? PortalApiError)?.backendCode, "WORKER_COMPLAINT_PHOTO_INVALID")
        }

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 2200, height: 1400))
        let largeImg = renderer.image { ctx in
            UIColor.systemBlue.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 2200, height: 1400))
        }
        let preparedUpload = try WorkerPortalService.prepareComplaintPhotoUpload(from: largeImg, index: 1)
        XCTAssertEqual(preparedUpload.mimeType, "image/jpeg")
        XCTAssertLessThanOrEqual(preparedUpload.data.count, WorkerComplaintContract.maxPhotoBytes)
        XCTAssertTrue(AttendancePhotoPreparer.isStrictBackendSafeJpeg(preparedUpload.data))

        // 5) Multipart upload wire check (PM category forces is_confidential_to_pm=true + sends Idempotency-Key & Origin)
        MockURLProtocol.handler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/worker/complaints" && req.httpMethod == "POST" {
                let resp: [String: Any] = [
                    "idempotent_replay": false,
                    "complaint": detailJson["complaint"] as! [String: Any]
                ]
                return (201, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: resp))
            }
            if path == "/api/worker/complaints/c-001/messages" && req.httpMethod == "POST" {
                let resp: [String: Any] = [
                    "idempotent_replay": false,
                    "message": [
                        "message_id": "m-worker-2",
                        "sender_kind": "WORKER",
                        "sender_display_label": "Bạn",
                        "visibility": "PUBLIC",
                        "body": "Bổ sung thông tin ca làm.",
                        "created_at": "2026-12-16T06:10:00.000Z"
                    ]
                ]
                return (201, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: resp))
            }
            if path == "/api/worker/complaints/c-001/photos/p-1" && req.httpMethod == "GET" {
                return (200, ["Content-Type": "image/jpeg"], sampleJpeg)
            }
            return (404, [:], Data())
        }

        let cookieStore = HostScopedCookieStore(backing: InMemoryKeychainBacking())
        cookieStore.saveFromResponse(
            url: URL(string: "https://hrpartner.vn/api/auth/login")!,
            allHeaderFields: ["Set-Cookie": "sb-session=worker-cookie; Path=/; HttpOnly; Secure"]
        )
        let service = WorkerPortalService(
            httpClient: makeMockClient(baseUrl: "https://hrpartner.vn", cookieStore: cookieStore)
        )

        let createRes = try await service.createComplaint(
            category: .projectManager,
            description: "Chi tiết sự việc ca đêm ngày 15/12 tại xưởng A.",
            entryId: "e-001",
            photos: [preparedUpload],
            idempotencyKey: "complaint-key-abcdef123456"
        )
        XCTAssertFalse(createRes.idempotentReplay)
        XCTAssertEqual(createRes.complaint.complaintCode, "KN-202612-0001")

        let createReq = try XCTUnwrap(MockURLProtocol.capturedRequests.first)
        XCTAssertEqual(createReq.headers["Idempotency-Key"], "complaint-key-abcdef123456")
        XCTAssertEqual(createReq.headers["Origin"], "https://hrpartner.vn")
        XCTAssertTrue((createReq.headers["Content-Type"] ?? "").hasPrefix("multipart/form-data; boundary="))
        let multipartUtf8 = String(decoding: createReq.bodyData ?? Data(), as: UTF8.self)
        XCTAssertTrue(multipartUtf8.contains("name=\"category\"\r\n\r\nPROJECT_MANAGER"))
        XCTAssertTrue(multipartUtf8.contains("name=\"description\"\r\n\r\nChi tiết sự việc ca đêm ngày 15/12 tại xưởng A."))
        XCTAssertFalse(multipartUtf8.contains("name=\"title\""))
        XCTAssertFalse(multipartUtf8.contains("name=\"is_confidential_to_pm\""))
        XCTAssertTrue(multipartUtf8.contains("name=\"entry_id\"\r\n\r\ne-001"))
        XCTAssertTrue(multipartUtf8.contains("name=\"idempotency_key\"\r\n\r\ncomplaint-key-abcdef123456"))
        XCTAssertTrue(multipartUtf8.contains("name=\"photos\"; filename=\"complaint-photo-1.jpg\""))

        let msgRes = try await service.postComplaintMessage(
            complaintId: "c-001",
            body: "Bổ sung thông tin ca làm.",
            idempotencyKey: "msg-key-abcdef123456"
        )
        XCTAssertEqual(msgRes.message.messageId, "m-worker-2")
        XCTAssertTrue(msgRes.message.isWorkerSender)

        let photoBytes = try await service.fetchComplaintPhotoData(complaintId: "c-001", photoId: "p-1")
        XCTAssertEqual(photoBytes, sampleJpeg)
        let photoReq = try XCTUnwrap(MockURLProtocol.capturedRequests.last)
        XCTAssertTrue((photoReq.headers["Cookie"] ?? "").contains("sb-session=worker-cookie"))
        XCTAssertEqual(photoReq.headers["X-App-Version"], PortalEnvironment.appVersionHeaderValue)
    }

    // 23. Worker Referrals: forward-compat decoding, error mappings, share URL & Quick Apply ref_code
    func testWorkerReferralsContractQuickApplyRefCodeAndErrorMappings() async throws {
        // Error code mappings
        let errCodes: [(Int, String, String)] = [
            (409, "WORKER_COMPLAINT_CLOSED", "Khiếu nại này đã được đóng"),
            (400, "WORKER_COMPLAINT_TOO_MANY_PHOTOS", "tối đa 10 ảnh"),
            (422, "WORKER_COMPLAINT_ENTRY_INVALID", "Đợt làm việc đã chọn không hợp lệ"),
            (422, "WORKER_REFERRAL_SELF_FORBIDDEN", "không thể tự giới thiệu"),
            (409, "WORKER_REFERRAL_DUPLICATE_ACTIVE", "30 ngày"),
            (422, "WORKER_REFERRAL_INVALID_INPUT", "chưa hợp lệ"),
            (413, "HTTP_413", "Ảnh tải lên vượt quá dung lượng cho phép")
        ]
        for (status, code, expectedSubstring) in errCodes {
            let mapped = PortalApiError.mapHttpError(statusCode: status, bodyData: Data("{\"code\":\"\(code)\"}".utf8))
            XCTAssertEqual(mapped.backendCode, code)
            XCTAssertTrue(mapped.message.contains(expectedSubstring), "Unexpected message for \(code): \(mapped.message)")
        }

        // Canonical referral code regex & share URL builder
        XCTAssertTrue(WorkerReferralContract.isValidReferralCode("GT-7K9M2P4Q"))
        XCTAssertFalse(WorkerReferralContract.isValidReferralCode("GT-0O1ILUAB"))
        let shareUrl = WorkerReferralContract.buildJobShareUrl(
            baseUrl: "https://hrpartner.vn/",
            publicSlug: "tuyen-cong-nhan-chflex",
            referralCode: "gt-7k9m2p4q"
        )
        XCTAssertEqual(shareUrl?.absoluteString, "https://hrpartner.vn/viec-lam/tuyen-cong-nhan-chflex?ref=GT-7K9M2P4Q")

        // Referrals GET & POST with unknown future fields & unknown progress_status enum
        MockURLProtocol.handler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/worker/referrals" && req.httpMethod == "GET" {
                let json: [String: Any] = [
                    "worker_account_id": "wa-ref-1",
                    "referral_code": "GT-7K9M2P4Q",
                    "share_base_url": "https://hrpartner.vn",
                    "counts": [
                        "total": 2,
                        "submitted": 1,
                        "contacting": 0,
                        "hired": 1,
                        "not_eligible": 0,
                        "bonus_tier_future": 5
                    ],
                    "total": 2,
                    "limit": 30,
                    "offset": 0,
                    "items": [
                        [
                            "referral_id": "r-1",
                            "source_mode": "DIRECT_FORM",
                            "candidate_name": "Trần Văn B",
                            "candidate_phone_masked": "09****1234",
                            "brief_id": "b-1",
                            "job_title": "Công nhân lắp ráp",
                            "project_id": "chflex",
                            "project_name": "CH FLEX VINA",
                            "progress_status": "HIRED",
                            "note": "Đi làm ngay",
                            "created_at": "2026-12-16T05:30:00.000Z",
                            "updated_at": "2026-12-16T06:00:00.000Z",
                            "future_reward_flag": false
                        ],
                        [
                            "referral_id": "r-2",
                            "source_mode": "FUTURE_QR",
                            "candidate_name": "Lê Thị C",
                            "candidate_phone_masked": "03****8888",
                            "progress_status": "INTERVIEW_SCHEDULED_V2",
                            "created_at": "2026-12-16T05:00:00.000Z",
                            "updated_at": "2026-12-16T05:00:00.000Z"
                        ]
                    ],
                    "active_jobs": [
                        [
                            "brief_id": "b-1",
                            "public_slug": "tuyen-cong-nhan-chflex",
                            "job_title": "Công nhân lắp ráp",
                            "project_id": "chflex",
                            "project_name": "CH FLEX VINA",
                            "extra_badge": "HOT"
                        ]
                    ]
                ]
                return (200, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: json))
            }
            if path == "/api/worker/referrals" && req.httpMethod == "POST" {
                let json: [String: Any] = [
                    "idempotent_replay": false,
                    "referral": [
                        "referral_id": "r-3",
                        "source_mode": "DIRECT_FORM",
                        "candidate_name": "Nguyễn Văn D",
                        "candidate_phone_masked": "09****5678",
                        "brief_id": "b-1",
                        "job_title": "Công nhân lắp ráp",
                        "project_id": "chflex",
                        "project_name": "CH FLEX VINA",
                        "progress_status": "SUBMITTED",
                        "note": "Kinh nghiệm 2 năm",
                        "created_at": "2026-12-16T07:00:00.000Z",
                        "updated_at": "2026-12-16T07:00:00.000Z"
                    ]
                ]
                return (201, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: json))
            }
            if path == "/api/public/jobs/tuyen-cong-nhan-chflex/apply" && req.httpMethod == "POST" {
                let ok: [String: Any] = [
                    "schema_version": 1,
                    "data": [
                        "status": "ACCEPTED",
                        "application_id": "33333333-3333-4333-8333-333333333333",
                        "submitted_at": "2026-12-16T07:05:00.000Z",
                        "idempotent_replay": false
                    ]
                ]
                return (201, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: ok))
            }
            return (404, [:], Data())
        }

        let client = makeMockClient(baseUrl: "https://hrpartner.vn")
        let workerService = WorkerPortalService(httpClient: client)
        let refPage = try await workerService.fetchReferrals(limit: 30, offset: 0)
        XCTAssertEqual(refPage.referralCode, "GT-7K9M2P4Q")
        XCTAssertEqual(refPage.counts.hired, 1)
        XCTAssertEqual(refPage.items.count, 2)
        XCTAssertEqual(refPage.items[0].candidatePhoneMasked, "09****1234")
        XCTAssertEqual(WorkerReferralProgressStatus.displayLabel(forRaw: refPage.items[1].progressStatus), "INTERVIEW_SCHEDULED_V2")
        XCTAssertEqual(refPage.activeJobs.count, 1)

        let created = try await workerService.createReferral(
            candidateName: "  Nguyễn   Văn D ",
            candidatePhone: "+84 912-345.678",
            briefId: "b-1",
            note: "Kinh nghiệm 2 năm",
            idempotencyKey: "ref-key-abcdef123456"
        )
        XCTAssertEqual(created.referral.referralId, "r-3")
        let refPostReq = try XCTUnwrap(MockURLProtocol.capturedRequests.last)
        XCTAssertEqual(refPostReq.headers["Idempotency-Key"], "ref-key-abcdef123456")
        let refPostBody = try XCTUnwrap(refPostReq.bodyData.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        XCTAssertEqual(refPostBody["candidate_name"] as? String, "Nguyễn Văn D")
        XCTAssertEqual(refPostBody["candidate_phone"] as? String, "0912345678")
        XCTAssertEqual(refPostBody["brief_id"] as? String, "b-1")

        // Quick Apply ref_code encoding (omitted when nil, included when non-empty; 4-key response intact)
        let payloadNoRef = try PublicJobsContract.buildQuickApplyPayload(
            applicantName: "Phạm Văn E",
            applicantPhone: "0988111222",
            idempotencyKey: "apply-no-ref-123456"
        )
        XCTAssertNil(payloadNoRef["ref_code"])

        let publicJobsService = PublicJobsService(httpClient: client)
        let applyRes = try await publicJobsService.submitQuickApply(
            slug: "tuyen-cong-nhan-chflex",
            applicantName: "Phạm Văn E",
            applicantPhone: "0988111222",
            idempotencyKey: "apply-with-ref-123456",
            refCode: "gt-7k9m2p4q"
        )
        XCTAssertEqual(applyRes.status, "ACCEPTED")
        XCTAssertEqual(applyRes.applicationId, "33333333-3333-4333-8333-333333333333")
        let applyReq = try XCTUnwrap(MockURLProtocol.capturedRequests.last)
        let applyBody = try XCTUnwrap(applyReq.bodyData.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        XCTAssertEqual(applyBody["ref_code"] as? String, "GT-7K9M2P4Q")

        let workerApplyPayload = try PublicJobsContract.buildWorkerProfileApplyPayload(
            supplementalPhone: nil,
            idempotencyKey: "apply-worker-ref-123456",
            refCode: "GT-7K9M2P4Q"
        )
        XCTAssertEqual(workerApplyPayload["ref_code"] as? String, "GT-7K9M2P4Q")
    }

    // 24. Universal Links & Deep Link routing for /worker/complaints/{id}, /worker/referrals, and /viec-lam/{slug}?ref=GT-...
    func testComplaintsReferralsAndJobReferralUniversalLinkRouting() {
        let worker = PortalActor(
            appUserId: "w-dl-1",
            displayName: "NLĐ Test",
            workerAccount: WorkerAccountInfo(
                cccdMasked: "********1234",
                cccdLast4: "1234",
                accountState: "ACTIVE",
                mustChangePassword: false,
                verifiedEpisodeCount: 1
            )
        )
        let vendor = PortalActor(
            appUserId: "v-dl-1",
            displayName: "Vendor Test",
            partnerAccount: PartnerAccountInfo(
                partnerKind: "VENDOR",
                partnerCode: "vnd01",
                accountState: "ACTIVE",
                mustChangePassword: false
            )
        )

        // Bottom bar stays compact (<= 5 tabs) while worker can still access Complaints & Referrals
        XCTAssertLessThanOrEqual(PortalRouteGuard.tabsForRole(worker).count, 5)
        XCTAssertTrue(PortalRouteGuard.isTabAccessible(.workerComplaints, for: worker))
        XCTAssertTrue(PortalRouteGuard.isTabAccessible(.workerReferrals, for: worker))
        XCTAssertFalse(PortalRouteGuard.isTabAccessible(.workerComplaints, for: vendor))
        XCTAssertFalse(PortalRouteGuard.isTabAccessible(.workerReferrals, for: nil))

        // /worker/complaints and /worker/complaints/{id}
        let complaintUrl = URL(string: "https://hrpartner.vn/worker/complaints/11111111-2222-4333-8444-555555555555")!
        let extractedComplaint = PortalRouteGuard.extractDeepLinkPath(from: complaintUrl, allowedHost: "hrpartner.vn")
        XCTAssertEqual(extractedComplaint, "/worker/complaints/11111111-2222-4333-8444-555555555555")
        XCTAssertEqual(
            PortalRouteGuard.resolveDeepLink(extractedComplaint, actor: worker),
            .openTab(.workerComplaints)
        )
        XCTAssertEqual(
            PortalRouteGuard.parseDeepLinkExtras(extractedComplaint).complaintId,
            "11111111-2222-4333-8444-555555555555"
        )
        if case .denied(let fallback, _) = PortalRouteGuard.resolveDeepLink(extractedComplaint, actor: nil) {
            XCTAssertEqual(fallback, .login)
        } else {
            XCTFail("Guest must be sent to login on /worker/complaints/{id}")
        }
        let deferredComplaint = PortalRouteGuard.normalizedDeferredDeepLink(extractedComplaint, actor: nil)
        XCTAssertEqual(deferredComplaint, extractedComplaint)
        let postLoginNav = PortalRouteGuard.resolvePostLoginNavigation(actor: worker, pendingDeepLink: deferredComplaint)
        XCTAssertEqual(postLoginNav.tab, .workerComplaints)
        XCTAssertNil(postLoginNav.warningMessage)

        // /worker/referrals
        let referralUrl = URL(string: "https://x-ai.click/worker/referrals")!
        let extractedRef = PortalRouteGuard.extractDeepLinkPath(from: referralUrl, allowedHost: "x-ai.click")
        XCTAssertEqual(extractedRef, "/worker/referrals")
        XCTAssertEqual(
            PortalRouteGuard.resolveDeepLink(extractedRef, actor: worker),
            .openTab(.workerReferrals)
        )
        if case .denied(let fallback, _) = PortalRouteGuard.resolveDeepLink(extractedRef, actor: vendor) {
            XCTAssertEqual(fallback, .partnerRecruitment)
        } else {
            XCTFail("Vendor must be denied /worker/referrals")
        }

        // /viec-lam/{slug}?ref=GT-...
        let jobRefUrl = URL(string: "https://hrpartner.vn/viec-lam/tuyen-cong-nhan-chflex?ref=gt-7k9m2p4q&utm=zalo")!
        let extractedJobRef = PortalRouteGuard.extractDeepLinkPath(from: jobRefUrl, allowedHost: "hrpartner.vn")
        XCTAssertEqual(extractedJobRef, "/viec-lam/tuyen-cong-nhan-chflex?ref=gt-7k9m2p4q&utm=zalo")
        XCTAssertEqual(
            PortalRouteGuard.resolveDeepLink(extractedJobRef, actor: nil),
            .openTab(.jobs)
        )
        let extras = PortalRouteGuard.parseDeepLinkExtras(extractedJobRef)
        XCTAssertEqual(extras.jobSlug, "tuyen-cong-nhan-chflex")
        XCTAssertEqual(extras.referralCode, "GT-7K9M2P4Q")
        XCTAssertNil(extras.complaintId)

        // Custom scheme vlmb:// with ?ref=
        let customJobRef = PortalRouteGuard.extractDeepLinkPath(
            from: URL(string: "vlmb://viec-lam/cong-ty-a?ref=GT-ABCDEF23")!,
            allowedHost: "hrpartner.vn"
        )
        XCTAssertEqual(customJobRef, "/viec-lam/cong-ty-a?ref=GT-ABCDEF23")
        XCTAssertEqual(PortalRouteGuard.parseDeepLinkExtras(customJobRef).referralCode, "GT-ABCDEF23")

        // Reject hostile ref query values gracefully
        XCTAssertNil(PortalRouteGuard.parseDeepLinkExtras("/viec-lam/cong-ty-a?ref=%3Cscript%3E").referralCode)

        // Verify newly used SF Symbols exist on iOS 16+
        for symbol in ["exclamationmark.bubble", "exclamationmark.bubble.fill", "person.2", "person.2.fill", "lock.shield.fill", "photo.on.rectangle.angled", "paperplane.fill", "doc.on.doc", "square.and.arrow.up", "checkmark.seal.fill", "phone.fill", "arrow.up.circle.fill"] {
            XCTAssertNotNil(UIImage(systemName: symbol), "Missing SF Symbol \(symbol)")
        }
    }

    // 25. Worker Complaints V2 Governance: official BoD hotline 0366 060 116, recipients/handler/phone decoding & BoD appeal
    func testWorkerComplaintsV2TransparencyHotlineAndBodAppeal() async throws {
        // 1) Official hotlines & fallback constants
        XCTAssertEqual(HrpCompanyProfileData.bodHotlineDisplay, "0366 060 116")
        XCTAssertEqual(HrpCompanyProfileData.bodHotlineTel, "tel:0366060116")
        let hotlines = HrpCompanyProfileData.profile.hotlines
        XCTAssertTrue(hotlines.contains(where: { $0.digits == "02112216999" && $0.telUri == "tel:02112216999" }))
        XCTAssertTrue(hotlines.contains(where: { $0.display == "0366 060 116" && $0.digits == "0366060116" && $0.telUri == "tel:0366060116" }))
        XCTAssertFalse(hotlines.contains(where: { $0.digits.contains("0964984866") }))
        XCTAssertEqual(WorkerComplaintContract.makeTelUrl(from: "0366 060 116")?.absoluteString, "tel:0366060116")
        XCTAssertEqual(WorkerComplaintContract.makeTelUrl(from: "tel:0912-345.678")?.absoluteString, "tel:0912345678")

        // 2) List & Detail V2 decoding (PROJECT_AND_HR with PM phones, assigned_handler, sender_phone, can_appeal)
        let v2ListJson: [String: Any] = [
            "worker_account_id": "wa-v2",
            "total": 1,
            "limit": 20,
            "offset": 0,
            "counts": ["total": 1, "open": 0, "in_progress": 0, "resolved": 1, "rejected": 0],
            "items": [[
                "complaint_id": "c-v2-1",
                "complaint_code": "KN-202612-0010",
                "category": "ATTENDANCE",
                "is_confidential_to_pm": false,
                "routing_tier": "PROJECT_AND_HR",
                "title": "Nguyễn Văn A - Khiếu nại Chấm công",
                "status": "RESOLVED",
                "project_name": "CH FLEX VINA",
                "photo_count": 1,
                "message_count": 2,
                "version": 3,
                "created_at": "2026-12-16T05:00:00.000Z",
                "updated_at": "2026-12-16T08:00:00.000Z",
                "resolved_at": "2026-12-16T08:00:00.000Z",
                "assigned_handler_name": "Nguyễn Văn B",
                "appealed_at": NSNull(),
                "appeal_count": 0,
                "can_appeal": true
            ]],
            "episodes": []
        ]
        let listPage = WorkerComplaintContract.parseComplaintsPage(v2ListJson)
        let listItem = try XCTUnwrap(listPage.items.first)
        XCTAssertEqual(listItem.assignedHandlerName, "Nguyễn Văn B")
        XCTAssertNil(listItem.appealedAt)
        XCTAssertEqual(listItem.appealCount, 0)
        XCTAssertTrue(listItem.canAppeal)
        XCTAssertFalse(listItem.isAppealed)

        let v2DetailJson: [String: Any] = [
            "complaint": [
                "complaint_id": "c-v2-1",
                "complaint_code": "KN-202612-0010",
                "category": "ATTENDANCE",
                "is_confidential_to_pm": false,
                "routing_tier": "PROJECT_AND_HR",
                "title": "Nguyễn Văn A - Khiếu nại Chấm công",
                "description": "Thiếu 1 ca đêm ngày 14/12 dù đã chấm công đủ.",
                "status": "RESOLVED",
                "project_name": "CH FLEX VINA",
                "resolution_summary": "Đã rà soát máy chấm công.",
                "version": 3,
                "created_at": "2026-12-16T05:00:00.000Z",
                "updated_at": "2026-12-16T08:00:00.000Z",
                "resolved_at": "2026-12-16T08:00:00.000Z",
                "hotline_phone": "0366 060 116",
                "hotline_tel": "0366060116",
                "recipients_summary": "Quản lý dự án & Phòng Nhân sự / Ban Điều hành",
                "project_managers": [[
                    "display_name": "Nguyễn Văn B",
                    "role_label": "Quản lý dự án",
                    "phone": "0912345678"
                ]],
                "assigned_handler": [
                    "display_name": "Nguyễn Văn B",
                    "role_label": "Quản lý dự án",
                    "phone": "0912345678"
                ],
                "resolved_by_handler": [
                    "display_name": "Nguyễn Văn B",
                    "role_label": "Quản lý dự án",
                    "phone": "0912345678"
                ],
                "can_appeal": true,
                "appeal_count": 0,
                "appealed_at": NSNull(),
                "appeal_reason": NSNull(),
                "photos": [],
                "messages": [[
                    "message_id": "m-staff-1",
                    "sender_kind": "STAFF",
                    "sender_display_label": "Nguyễn Văn B · Quản lý dự án",
                    "sender_role_label": "Quản lý dự án",
                    "sender_phone": "0912345678",
                    "visibility": "PUBLIC",
                    "body": "Anh đã kiểm tra bảng công cho em rồi nhé.",
                    "created_at": "2026-12-16T07:00:00.000Z"
                ]]
            ]
        ]
        let parsedDetail = try WorkerComplaintContract.parseComplaintDetailEnvelope(v2DetailJson)
        XCTAssertEqual(parsedDetail.hotlinePhone, "0366 060 116")
        XCTAssertEqual(parsedDetail.hotlineTelUrl?.absoluteString, "tel:0366060116")
        XCTAssertEqual(parsedDetail.projectManagers.count, 1)
        XCTAssertEqual(parsedDetail.projectManagers.first?.displayName, "Nguyễn Văn B")
        XCTAssertEqual(parsedDetail.projectManagers.first?.phone, "0912345678")
        XCTAssertEqual(parsedDetail.assignedHandler?.displayName, "Nguyễn Văn B")
        XCTAssertEqual(parsedDetail.resolvedByHandler?.displayName, "Nguyễn Văn B")
        XCTAssertTrue(parsedDetail.canAppeal)
        XCTAssertEqual(parsedDetail.messages.first?.senderRoleLabel, "Quản lý dự án")
        XCTAssertEqual(parsedDetail.messages.first?.senderPhone, "0912345678")

        // 3) Appeal validation (<10 chars fails locally) + error mapping for WORKER_COMPLAINT_APPEAL_NOT_ALLOWED
        XCTAssertThrowsError(
            try WorkerComplaintContract.buildAppealPayload(reason: "Ngắn quá", idempotencyKey: "appeal-key-12345678")
        ) { err in
            XCTAssertEqual((err as? PortalApiError)?.backendCode, "WORKER_COMPLAINT_INVALID_INPUT")
        }
        let notAllowedErr = PortalApiError.mapHttpError(
            statusCode: 409,
            bodyData: Data(#"{"ok":false,"code":"WORKER_COMPLAINT_APPEAL_NOT_ALLOWED"}"#.utf8)
        )
        XCTAssertEqual(notAllowedErr.backendCode, "WORKER_COMPLAINT_APPEAL_NOT_ALLOWED")
        XCTAssertTrue(notAllowedErr.message.contains("Ban Giám đốc"))

        // 4) POST /api/worker/complaints/{id}/appeal sends reason + Idempotency-Key & parses wrapped { ok, data: { idempotent_replay, complaint } }
        MockURLProtocol.handler = { req in
            if req.url?.path == "/api/worker/complaints/c-v2-1/appeal" && req.httpMethod == "POST" {
                let appealedResp: [String: Any] = [
                    "ok": true,
                    "data": [
                        "idempotent_replay": false,
                        "complaint": [
                            "complaint_id": "c-v2-1",
                            "complaint_code": "KN-202612-0010",
                            "category": "ATTENDANCE",
                            "is_confidential_to_pm": true,
                            "routing_tier": "HR_BOD_ONLY",
                            "title": "Nguyễn Văn A - Khiếu nại Chấm công",
                            "description": "Thiếu 1 ca đêm ngày 14/12 dù đã chấm công đủ.",
                            "status": "IN_PROGRESS",
                            "version": 4,
                            "created_at": "2026-12-16T05:00:00.000Z",
                            "updated_at": "2026-12-16T09:00:00.000Z",
                            "hotline_phone": "0366 060 116",
                            "hotline_tel": "0366060116",
                            "project_managers": [[
                                "display_name": "Leaked PM Should Be Hidden",
                                "role_label": "Quản lý dự án",
                                "phone": "0999999999"
                            ]],
                            "can_appeal": false,
                            "appeal_count": 1,
                            "appealed_at": "2026-12-16T09:00:00.000Z",
                            "appeal_reason": "Bảng công tháng 12 vẫn thiếu 1 ca đêm của tôi.",
                            "photos": [],
                            "messages": []
                        ]
                    ]
                ]
                return (201, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: appealedResp))
            }
            return (404, [:], Data())
        }

        let service = WorkerPortalService(httpClient: makeMockClient(baseUrl: "https://hrpartner.vn"))
        let appealRes = try await service.appealComplaint(
            complaintId: "c-v2-1",
            reason: "Bảng công tháng 12 vẫn thiếu 1 ca đêm của tôi.",
            idempotencyKey: "appeal-key-abcdef123456"
        )
        XCTAssertFalse(appealRes.idempotentReplay)
        XCTAssertEqual(appealRes.complaint.status, "IN_PROGRESS")
        XCTAssertTrue(appealRes.complaint.isAppealed)
        XCTAssertTrue(appealRes.complaint.isHrBodOnly)
        XCTAssertFalse(appealRes.complaint.canAppeal)
        XCTAssertEqual(appealRes.complaint.appealCount, 1)
        XCTAssertTrue(appealRes.complaint.projectManagers.isEmpty, "Appealed HR_BOD_ONLY complaint must never expose PMs to worker")

        let appealReq = try XCTUnwrap(MockURLProtocol.capturedRequests.first)
        XCTAssertEqual(appealReq.headers["Idempotency-Key"], "appeal-key-abcdef123456")
        XCTAssertEqual(appealReq.headers["Origin"], "https://hrpartner.vn")
        let appealBody = try XCTUnwrap(appealReq.bodyData.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        XCTAssertEqual(appealBody["reason"] as? String, "Bảng công tháng 12 vẫn thiếu 1 ca đêm của tôi.")
        XCTAssertEqual(appealBody["idempotency_key"] as? String, "appeal-key-abcdef123456")
    }

    // 25. Public jobs include_contact=true URL building, contact parsing (present/absent) & forbidden keys intact
    func testPublicJobsIncludeContactUrlBuildingAndParsingAndForbiddenKeys() async throws {
        let listPath = PublicJobsContract.buildListPath(PublicJobsQuery(q: "compal", page: 2, pageSize: 10))
        let listComps = try XCTUnwrap(URLComponents(string: listPath))
        XCTAssertEqual(listComps.path, "/api/public/jobs")
        XCTAssertTrue(listComps.queryItems?.contains(where: { $0.name == "include_contact" && $0.value == "true" }) == true)

        let detailPath = PublicJobsContract.buildDetailPath(slug: "  cong-ty-a  ")
        XCTAssertEqual(detailPath, "/api/public/jobs/cong-ty-a?include_contact=true")

        XCTAssertEqual(PublicJobsContract.dialableDigits("+84 912-345.678"), "+84912345678")
        XCTAssertEqual(PublicJobsContract.dialableDigits("(024) 3825\u{00A0}1234"), "02438251234")
        XCTAssertEqual(PublicJobsContract.dialableDigits("0912 345 678"), "0912345678")
        XCTAssertEqual(PublicJobsContract.dialableDigits("abc+12+34"), "")
        XCTAssertEqual(PublicJobsContract.dialableDigits("++84912345678"), "")
        XCTAssertEqual(PublicJobsContract.dialableDigits("0912\n345678"), "")
        XCTAssertEqual(PublicJobsContract.dialableDigits("---"), "")

        let baseItem: [String: Any] = [
            "id": "job-1",
            "brief_id": "brief-1",
            "public_slug": "cong-ty-a",
            "version": 1,
            "published_at": "2026-12-10T00:00:00Z",
            "updated_at": "2026-12-10T00:00:00Z",
            "location": [
                "province_code": "VP",
                "province_name": "Vĩnh Phúc",
                "industrial_park_code": "BT1",
                "industrial_park_name": "KCN Bá Thiện 1"
            ],
            "general": [
                "customer_name": "Công Ty A",
                "job_description": "Lắp ráp",
                "shift_pattern": "TWO_SHIFTS",
                "labor_types": []
            ],
            "candidate": [:],
            "compensation": [:],
            "documents": [:]
        ]

        // Absent contact fields -> nil (older server compatibility)
        let absent = try PublicJobsContract.parseJobItem(baseItem)
        XCTAssertNil(absent.contactPhone)
        XCTAssertNil(absent.contactName)
        XCTAssertNil(absent.contactRole)
        XCTAssertNil(absent.contactTelUrl)
        XCTAssertEqual(absent.contactDisplayLabel, "Liên hệ")

        // Explicit null / whitespace contact fields -> nil
        var nullItem = baseItem
        nullItem["contact_phone"] = NSNull()
        nullItem["contact_name"] = "   "
        nullItem["contact_role"] = NSNull()
        let parsedNull = try PublicJobsContract.parseJobItem(nullItem)
        XCTAssertNil(parsedNull.contactPhone)
        XCTAssertNil(parsedNull.contactName)
        XCTAssertNil(parsedNull.contactRole)

        // Role labels & tel: URL
        var pmItem = baseItem
        pmItem["contact_phone"] = "0912 345 678"
        pmItem["contact_name"] = "Nguyễn Văn A"
        pmItem["contact_role"] = "project_manager"
        let parsedPm = try PublicJobsContract.parseJobItem(pmItem)
        XCTAssertEqual(parsedPm.contactPhone, "0912 345 678")
        XCTAssertEqual(parsedPm.contactName, "Nguyễn Văn A")
        XCTAssertEqual(parsedPm.contactRole, "PROJECT_MANAGER")
        XCTAssertEqual(parsedPm.contactDisplayLabel, "QLDA · Nguyễn Văn A")
        XCTAssertEqual(parsedPm.contactTelUrl?.absoluteString, "tel:0912345678")

        pmItem["contact_name"] = NSNull()
        XCTAssertEqual(try PublicJobsContract.parseJobItem(pmItem).contactDisplayLabel, "QLDA")

        var posterItem = baseItem
        posterItem["contact_phone"] = "+84 988.111.222"
        posterItem["contact_name"] = "Trần Thị B"
        posterItem["contact_role"] = "POSTER"
        let parsedPoster = try PublicJobsContract.parseJobItem(posterItem)
        XCTAssertEqual(parsedPoster.contactDisplayLabel, "Trần Thị B")
        XCTAssertEqual(parsedPoster.contactTelUrl?.absoluteString, "tel:+84988111222")

        posterItem["contact_name"] = NSNull()
        XCTAssertEqual(try PublicJobsContract.parseJobItem(posterItem).contactDisplayLabel, "Người đăng tin")

        var otherRoleItem = baseItem
        otherRoleItem["contact_phone"] = "0901234567"
        otherRoleItem["contact_role"] = "FUTURE_ROLE"
        XCTAssertEqual(try PublicJobsContract.parseJobItem(otherRoleItem).contactDisplayLabel, "Liên hệ")

        // Masked, malformed, or too-short (<6 digits) phones must never produce a tel: URL
        for invalidPhone in ["0912***678", "09****1234", "+84 912***678", "0912xxx678", "0912•••678", "113***", "12345"] {
            var maskedItem = baseItem
            maskedItem["contact_phone"] = invalidPhone
            XCTAssertNil(try PublicJobsContract.parseJobItem(maskedItem).contactTelUrl, "Expected nil tel URL for \(invalidPhone)")
        }

        // Forbidden internal keys stay intact and rejected even alongside valid contact_phone
        XCTAssertTrue(PublicJobsContract.forbiddenInternalKeys.contains("manager_phone"))
        XCTAssertTrue(PublicJobsContract.forbiddenInternalKeys.contains("manager_name"))
        var leaked = otherRoleItem
        leaked["manager_phone"] = "0999999999"
        XCTAssertThrowsError(try PublicJobsContract.parseJobItem(leaked)) { err in
            XCTAssertEqual((err as? PortalApiError)?.backendCode, "PUBLIC_JOBS_FORBIDDEN_FIELD")
        }

        // Service sends include_contact=true on both list and detail endpoints
        var wireItem = baseItem
        wireItem["contact_phone"] = "0912345678"
        wireItem["contact_name"] = "Lê C"
        wireItem["contact_role"] = "CONTACT"
        MockURLProtocol.handler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/public/jobs" {
                let body: [String: Any] = [
                    "schema_version": 1,
                    "data": [
                        "items": [wireItem],
                        "pagination": ["page": 1, "page_size": 12, "total_count": 1, "total_pages": 1],
                        "facets": ["total_published_count": 1, "provinces": [], "industrial_parks": [], "labor_types": []]
                    ]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: body))
            }
            if path == "/api/public/jobs/cong-ty-a" {
                let body: [String: Any] = [
                    "schema_version": 1,
                    "data": [
                        "match_status": "EXACT",
                        "canonical_slug": "cong-ty-a",
                        "item": wireItem,
                        "related_items": []
                    ]
                ]
                return (200, [:], try JSONSerialization.data(withJSONObject: body))
            }
            return (404, [:], Data())
        }

        let service = PublicJobsService(httpClient: makeMockClient())
        let listRes = try await service.fetchPublicJobs()
        XCTAssertEqual(listRes.items.first?.contactPhone, "0912345678")
        XCTAssertEqual(listRes.items.first?.contactDisplayLabel, "Lê C")

        let detailRes = try await service.fetchPublicJobDetail(slug: "cong-ty-a")
        XCTAssertEqual(detailRes.item.contactPhone, "0912345678")

        let captured = MockURLProtocol.capturedRequests
        XCTAssertEqual(captured.count, 2)
        for req in captured {
            let items = URLComponents(url: req.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            XCTAssertTrue(items.contains(where: { $0.name == "include_contact" && $0.value == "true" }))
        }
    }

    // 26. PartnerWorkersPagination totalPages and displayRange math
    func testPartnerWorkersPaginationMath() {
        XCTAssertEqual(PartnerWorkersPagination.totalPages(total: 0, pageSize: 20), 1)
        XCTAssertEqual(PartnerWorkersPagination.totalPages(total: -5, pageSize: 20), 1)
        XCTAssertEqual(PartnerWorkersPagination.totalPages(total: 10, pageSize: 0), 1)
        XCTAssertEqual(PartnerWorkersPagination.totalPages(total: 1, pageSize: 20), 1)
        XCTAssertEqual(PartnerWorkersPagination.totalPages(total: 20, pageSize: 20), 1)
        XCTAssertEqual(PartnerWorkersPagination.totalPages(total: 21, pageSize: 20), 2)
        XCTAssertEqual(PartnerWorkersPagination.totalPages(total: 40, pageSize: 20), 2)
        XCTAssertEqual(PartnerWorkersPagination.totalPages(total: 41, pageSize: 20), 3)

        let r1 = PartnerWorkersPagination.displayRange(page: 1, pageSize: 20, total: 45, itemCount: 20)
        XCTAssertEqual(r1?.start, 1)
        XCTAssertEqual(r1?.end, 20)

        let r2 = PartnerWorkersPagination.displayRange(page: 2, pageSize: 20, total: 45, itemCount: 20)
        XCTAssertEqual(r2?.start, 21)
        XCTAssertEqual(r2?.end, 40)

        let r3 = PartnerWorkersPagination.displayRange(page: 3, pageSize: 20, total: 45, itemCount: 5)
        XCTAssertEqual(r3?.start, 41)
        XCTAssertEqual(r3?.end, 45)

        XCTAssertNil(PartnerWorkersPagination.displayRange(page: 1, pageSize: 20, total: 0, itemCount: 0))
        XCTAssertNil(PartnerWorkersPagination.displayRange(page: 4, pageSize: 20, total: 45, itemCount: 0))
        XCTAssertNil(PartnerWorkersPagination.displayRange(page: 4, pageSize: 20, total: 45, itemCount: 1))
    }

    // 27. Partner finance overview query params, additive parsing, filter/sort & filtered summary recomputation
    @MainActor
    func testPartnerFinanceOverviewPeriodParamsAdditiveParsingFilterSortAndSummary() async throws {
        let periodId = "11111111-2222-4333-8444-555555555555"
        var windowPlacement = "overview"

        MockURLProtocol.handler = { req in
            guard req.url?.path == "/api/partner/finance" else {
                return (404, [:], Data())
            }
            let query = req.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
            let mode = query.first(where: { $0.name == "period_mode" })?.value
            let isAll = mode == "all"
            let periodWindow: [String: Any] = [
                "mode": isAll ? "all" : "current",
                "period_id": isAll ? NSNull() : periodId,
                "period_code": isAll ? NSNull() : "2026-12",
                "label": isAll ? "Tất cả kỳ" : "Kỳ 12/2026",
                "start_date": isAll ? NSNull() : "2026-12-01",
                "end_date": isAll ? NSNull() : "2026-12-31",
                "status": isAll ? NSNull() : "OPEN",
                "month": NSNull()
            ]
            var overview: [String: Any] = [
                "vendor": ["vendor_id": "v1", "display_name": "Vendor A"],
                "summary": [
                    "payable_minor": "15000000",
                    "sub_ledger_advance_minor": "9000000",
                    "shared_advance_balance_minor": "500000",
                    "shared_advance_movement_count": 1,
                    "overdue_payable_minor": "2000000",
                    "overdue_entry_count": 1,
                    "sub_ledger_count": 1,
                    "has_any_ledger": true,
                    "total_opening_balance_minor": "1000000",
                    "total_period_payable_minor": "6000000",
                    "total_period_paid_minor": "4000000"
                ],
                "sub_ledgers": [[
                    "book_key": "bk-1",
                    "ledger_scope": "PROJECT_ACCOUNTANT",
                    "project_id": "p1",
                    "project_display_name": "Dự Án A",
                    "contract_type": "SEASONAL",
                    "current_balance_minor": "3000000",
                    "balance_direction": "PAYABLE",
                    "payable_minor": "3000000",
                    "advance_minor": "0",
                    "overdue_payable_minor": "2000000",
                    "overdue_entry_count": 1,
                    "entry_count": 4,
                    "opening_balance_minor": "1000000",
                    "period_payable_minor": "6000000",
                    "period_paid_minor": "4000000",
                    "period_payment_minor": "3500000",
                    "period_advance_offset_minor": "500000",
                    "period_entry_count": 3
                ]],
                "periods": [[
                    "period_id": periodId,
                    "period_code": "2026-12",
                    "label": "Kỳ 12/2026",
                    "start_date": "2026-12-01",
                    "end_date": "2026-12-31",
                    "status": "OPEN"
                ]]
            ]
            var root: [String: Any] = ["ok": true]
            if windowPlacement == "overview" {
                overview["period_window"] = periodWindow
            } else if windowPlacement == "root" {
                overview["period_window"] = NSNull()
                root["period_window"] = periodWindow
            }
            root["overview"] = overview
            return (200, [:], try JSONSerialization.data(withJSONObject: root))
        }

        let service = PartnerPortalService(httpClient: makeMockClient())

        // 1. ViewModel defaults to period_mode=current, then switches to all and specific period_id
        let vm = PartnerFinanceViewModel(partnerService: service)
        await vm.loadCurrentTab()
        let qCurrent = URLComponents(url: try XCTUnwrap(MockURLProtocol.capturedRequests.last?.url), resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertTrue(qCurrent.contains(where: { $0.name == "period_mode" && $0.value == "current" }))
        XCTAssertFalse(qCurrent.contains(where: { $0.name == "period_id" }))
        XCTAssertEqual(vm.overview?.periodWindow?.mode, "current")
        XCTAssertEqual(vm.overview?.periodWindow?.label, "Kỳ 12/2026")
        XCTAssertEqual(vm.overview?.summary.totalOpeningBalanceMinor, "1000000")
        XCTAssertEqual(vm.overview?.summary.totalPeriodPayableMinor, "6000000")
        XCTAssertEqual(vm.overview?.summary.totalPeriodPaidMinor, "4000000")
        let firstLedger = try XCTUnwrap(vm.overview?.subLedgers.first)
        XCTAssertTrue(firstLedger.hasPeriodMetrics)
        XCTAssertEqual(firstLedger.openingBalanceMinor, "1000000")
        XCTAssertEqual(firstLedger.periodPayableMinor, "6000000")
        XCTAssertEqual(firstLedger.periodPaidMinor, "4000000")
        XCTAssertEqual(firstLedger.periodPaymentMinor, "3500000")
        XCTAssertEqual(firstLedger.periodAdvanceOffsetMinor, "500000")
        XCTAssertEqual(firstLedger.periodEntryCount, 3)
        XCTAssertFalse(vm.isAllTimeOverview)

        await vm.selectOverviewPeriod(.all)
        let qAll = URLComponents(url: try XCTUnwrap(MockURLProtocol.capturedRequests.last?.url), resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertTrue(qAll.contains(where: { $0.name == "period_mode" && $0.value == "all" }))
        XCTAssertTrue(vm.isAllTimeOverview)

        await vm.selectOverviewPeriod(.period(periodId))
        let qPeriod = URLComponents(url: try XCTUnwrap(MockURLProtocol.capturedRequests.last?.url), resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertTrue(qPeriod.contains(where: { $0.name == "period_id" && $0.value == periodId }))
        XCTAssertFalse(qPeriod.contains(where: { $0.name == "period_mode" }))
        XCTAssertFalse(vm.isAllTimeOverview)

        // 2. Service handles period_id precedence, month, from_date/to_date, and root-level period_window
        windowPlacement = "root"
        let rootOv = try await service.fetchFinanceOverview(periodMode: "current", periodId: periodId)
        XCTAssertEqual(rootOv.periodWindow?.periodId, periodId)
        let qPrecedence = URLComponents(url: try XCTUnwrap(MockURLProtocol.capturedRequests.last?.url), resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertTrue(qPrecedence.contains(where: { $0.name == "period_id" && $0.value == periodId }))
        XCTAssertFalse(qPrecedence.contains(where: { $0.name == "period_mode" }))

        _ = try await service.fetchFinanceOverview(month: "2026-11")
        let qMonth = URLComponents(url: try XCTUnwrap(MockURLProtocol.capturedRequests.last?.url), resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertTrue(qMonth.contains(where: { $0.name == "month" && $0.value == "2026-11" }))

        _ = try await service.fetchFinanceOverview(fromDate: "2026-11-01", toDate: "2026-11-30")
        let qRange = URLComponents(url: try XCTUnwrap(MockURLProtocol.capturedRequests.last?.url), resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertTrue(qRange.contains(where: { $0.name == "from_date" && $0.value == "2026-11-01" }))
        XCTAssertTrue(qRange.contains(where: { $0.name == "to_date" && $0.value == "2026-11-30" }))

        windowPlacement = "none"
        let noWindowOv = try await service.fetchFinanceOverview()
        XCTAssertNil(noWindowOv.periodWindow)

        // 3. Filter, sort & filtered summary recomputation (including >2^53 Decimal precision)
        let lZeroB = PartnerFinanceSubLedger(
            bookKey: "zero-b", ledgerScope: "PROJECT_ACCOUNTANT", projectId: "zb",
            projectDisplayName: "Beta Zero", contractType: "SEASONAL",
            currentBalanceMinor: "0", balanceDirection: "BALANCED",
            payableMinor: "0", advanceMinor: "0", entryCount: 1, latestEffectiveDate: nil
        )
        let lZeroA = PartnerFinanceSubLedger(
            bookKey: "zero-a", ledgerScope: "PROJECT_ACCOUNTANT", projectId: "za",
            projectDisplayName: "Alpha Zero", contractType: "SEASONAL",
            currentBalanceMinor: "0", balanceDirection: "BALANCED",
            payableMinor: "0", advanceMinor: "0", entryCount: 1, latestEffectiveDate: nil
        )
        let lPaySmall = PartnerFinanceSubLedger(
            bookKey: "pay-small", ledgerScope: "PROJECT_ACCOUNTANT", projectId: "ps",
            projectDisplayName: "Beta Pay", contractType: "OFFICIAL",
            currentBalanceMinor: "5000000", balanceDirection: "PAYABLE",
            payableMinor: "5000000", advanceMinor: "0", entryCount: 1, latestEffectiveDate: nil,
            openingBalanceMinor: "100", periodPayableMinor: "9007199254740993", periodPaidMinor: "50"
        )
        let lPayTie = PartnerFinanceSubLedger(
            bookKey: "pay-tie", ledgerScope: "PROJECT_ACCOUNTANT", projectId: "pt",
            projectDisplayName: "Alpha Pay", contractType: "OFFICIAL",
            currentBalanceMinor: "5000000", balanceDirection: "PAYABLE",
            payableMinor: "5000000", advanceMinor: "0", entryCount: 1, latestEffectiveDate: nil,
            openingBalanceMinor: "200", periodPayableMinor: "1", periodPaidMinor: "25"
        )
        let lAdvance = PartnerFinanceSubLedger(
            bookKey: "adv", ledgerScope: "PROJECT_ACCOUNTANT", projectId: "ad",
            projectDisplayName: "Gamma Adv", contractType: "SEASONAL",
            currentBalanceMinor: "-9000000", balanceDirection: "ADVANCE",
            payableMinor: "0", advanceMinor: "9000000", entryCount: 1, latestEffectiveDate: nil,
            openingBalanceMinor: "-500", periodPayableMinor: "0", periodPaidMinor: "0"
        )
        let lOverdue = PartnerFinanceSubLedger(
            bookKey: "od", ledgerScope: "PROJECT_ACCOUNTANT", projectId: "od",
            projectDisplayName: "Zeta Overdue", contractType: "SEASONAL",
            currentBalanceMinor: "1000000", balanceDirection: "PAYABLE",
            payableMinor: "1000000", advanceMinor: "0",
            overduePayableMinor: "1000000", overdueEntryCount: 2,
            entryCount: 2, latestEffectiveDate: nil,
            openingBalanceMinor: "0", periodPayableMinor: "1000000", periodPaidMinor: "0"
        )
        let allLedgers = [lZeroB, lPaySmall, lZeroA, lAdvance, lPayTie, lOverdue]
        XCTAssertFalse(lZeroA.hasPeriodMetrics)

        let sortedAll = PartnerFinanceOverviewHelper.filterAndSort(allLedgers, filter: .all)
        XCTAssertEqual(sortedAll.map(\.bookKey), ["od", "adv", "pay-tie", "pay-small", "zero-a", "zero-b"])

        let sortedNonZero = PartnerFinanceOverviewHelper.filterAndSort(allLedgers, filter: .nonzero)
        XCTAssertEqual(sortedNonZero.map(\.bookKey), ["od", "adv", "pay-tie", "pay-small"])

        let sortedPayable = PartnerFinanceOverviewHelper.filterAndSort(allLedgers, filter: .payable)
        XCTAssertEqual(sortedPayable.map(\.bookKey), ["od", "pay-tie", "pay-small"])

        let sortedOverdue = PartnerFinanceOverviewHelper.filterAndSort(allLedgers, filter: .overdue)
        XCTAssertEqual(sortedOverdue.map(\.bookKey), ["od"])

        let sampleOverview = PartnerFinanceOverview(
            vendorDisplayName: "Vendor A",
            summary: PartnerFinanceSummary(
                payableMinor: "11000000",
                subLedgerAdvanceMinor: "9000000",
                sharedAdvanceBalanceMinor: "500000",
                sharedAdvanceMovementCount: 1,
                overduePayableMinor: "1000000",
                overdueEntryCount: 2,
                subLedgerCount: allLedgers.count,
                hasAnyLedger: true,
                totalOpeningBalanceMinor: "-200",
                totalPeriodPayableMinor: "9007199255740994",
                totalPeriodPaidMinor: "75"
            ),
            subLedgers: allLedgers,
            availableProjects: []
        )

        let sumAll = PartnerFinanceOverviewHelper.displaySummary(
            overview: sampleOverview, filteredLedgers: sortedAll, filter: .all
        )
        XCTAssertEqual(sumAll.payableMinor, "11000000")
        XCTAssertEqual(sumAll.subLedgerAdvanceMinor, "9000000")
        XCTAssertEqual(sumAll.sharedAdvanceBalanceMinor, "500000")

        let sumPayable = PartnerFinanceOverviewHelper.displaySummary(
            overview: sampleOverview, filteredLedgers: [lPaySmall, lPayTie], filter: .payable
        )
        XCTAssertEqual(sumPayable.payableMinor, "10000000")
        XCTAssertEqual(sumPayable.subLedgerAdvanceMinor, "0")
        XCTAssertEqual(sumPayable.sharedAdvanceBalanceMinor, "500000")
        XCTAssertEqual(sumPayable.totalOpeningBalanceMinor, "300")
        XCTAssertEqual(sumPayable.totalPeriodPayableMinor, "9007199254740994")
        XCTAssertEqual(sumPayable.totalPeriodPaidMinor, "75")
        XCTAssertEqual(sumPayable.overdueEntryCount, 0)
        XCTAssertEqual(sumPayable.overduePayableMinor, "0")

        let sumOverdue = PartnerFinanceOverviewHelper.displaySummary(
            overview: sampleOverview, filteredLedgers: sortedOverdue, filter: .overdue
        )
        XCTAssertEqual(sumOverdue.payableMinor, "1000000")
        XCTAssertEqual(sumOverdue.overduePayableMinor, "1000000")
        XCTAssertEqual(sumOverdue.overdueEntryCount, 2)
    }

    // 28. Worker complaints rename, quick-select 4 categories & create sheet initialCategory wiring
    @MainActor
    func testWorkerComplaintsQuickSelectCopyCategoriesAndCreateSheetInit() {
        XCTAssertEqual(WorkerComplaintsCopy.screenTitle, "Kiến nghị - Khiếu nại")
        XCTAssertFalse(WorkerComplaintsCopy.quickSelectPrompt.isEmpty)

        let categories = WorkerComplaintCategory.allCases
        XCTAssertEqual(
            categories.map(\.rawValue),
            ["ATTENDANCE", "PAYROLL_ADVANCE", "WORKPLACE_ENVIRONMENT", "PROJECT_MANAGER"]
        )
        XCTAssertEqual(Set(categories.map(\.id)).count, 4)

        let service = WorkerPortalService(httpClient: makeMockClient())
        for cat in categories {
            XCTAssertEqual(cat.forcesConfidentialToPm, cat == .projectManager)
            XCTAssertEqual(
                WorkerComplaintsCopy.quickCategoryIdentifier(cat),
                "worker_complaint_quick_category_\(cat.rawValue)"
            )
            XCTAssertNotNil(UIImage(systemName: cat.systemImage))

            let sheet = WorkerComplaintCreateSheet(
                initialCategory: cat,
                workerService: service,
                episodes: [],
                onSessionExpired: {},
                onCreated: { _ in }
            )
            XCTAssertEqual(sheet.initialCategory, cat)
            XCTAssertEqual(sheet.initialCategory.id, cat.rawValue)
        }

        XCTAssertNotNil(UIImage(systemName: "lock.fill"))
        XCTAssertNotNil(UIImage(systemName: "checkmark.circle.fill"))
    }

    // 29. Worker salary advance decoding (full payload, empty, string/numeric VND, unknown future fields/states)
    func testWorkerSalaryAdvancePageParsingVariants() {
        let fullPayload: [String: Any] = [
            "ok": true,
            "worker_account_id": "wa-123",
            "page": 1,
            "page_size": 25,
            "total": 4,
            "month": NSNull(),
            "available_months": ["2026-12", "2026-11", "2026-12", "bad-month"],
            "future_root_field": "ignored",
            "summary": [
                "total_count": 4,
                "approved_count": 3,
                "approved_amount_vnd": "4500000",
                "disbursed_count": 2,
                "disbursed_amount_vnd": 3000000,
                "pending_count": "1",
                "this_month_amount_vnd": 3000000.0,
                "future_summary_metric": 99
            ],
            "items": [
                [
                    "request_id": "req-1",
                    "voucher_code": "UL-1A2B3C4D",
                    "worker_entry_id": "ent-1",
                    "employee_code": "NV001",
                    "project_id": "PROJ_A",
                    "project_name": "Dự án A",
                    "requested_amount_vnd": "1500000",
                    "payment_method": "CASH",
                    "request_state": "APPROVED",
                    "evidence_review_state": "REVIEWED",
                    "is_disbursed": true,
                    "disbursed_at": "2026-12-20T09:30:00.000000Z",
                    "decided_at": "2026-12-20T08:00:00.000000Z",
                    "created_at": "2026-12-20T07:15:00.000000Z",
                    "effective_date": "2026-12-20",
                    "future_item_flag": true,
                    "evidence_photos": [
                        [
                            "version": 1,
                            "evidence_kind": "CASH_HANDOVER_PHOTO",
                            "mime_type": "image/jpeg",
                            "size_bytes": 120000,
                            "uploaded_at": "2026-12-20T09:00:00.000000Z",
                            "preview_url": "/api/worker/salary-advances/req-1/evidence/1/preview"
                        ],
                        [
                            "version": 2,
                            "evidence_kind": "CASH_HANDOVER_PHOTO",
                            "mime_type": "image/jpeg",
                            "size_bytes": 245120,
                            "uploaded_at": "2026-12-20T09:20:00.000000Z",
                            "preview_url": "/api/worker/salary-advances/req-1/evidence/2/preview",
                            "future_photo_field": "x"
                        ]
                    ]
                ],
                [
                    "request_id": "req-2",
                    "voucher_code": "UL-9Z8Y7X6W",
                    "requested_amount_vnd": 2250000,
                    "payment_method": "BANK_TRANSFER",
                    "request_state": "FUTURE_NEW_STATE",
                    "is_disbursed": false,
                    "evidence_photos": [
                        [
                            "version": 0,
                            "evidence_kind": "BANK_TRANSFER_RECEIPT"
                        ]
                    ]
                ]
            ]
        ]

        let page = WorkerSalaryAdvanceContract.parsePage(fullPayload)
        XCTAssertTrue(page.ok)
        XCTAssertEqual(page.workerAccountId, "wa-123")
        XCTAssertEqual(page.page, 1)
        XCTAssertEqual(page.pageSize, 25)
        XCTAssertEqual(page.total, 4)
        XCTAssertNil(page.month)
        XCTAssertEqual(page.availableMonths, ["2026-12", "2026-11"])
        XCTAssertEqual(page.summary.totalCount, 4)
        XCTAssertEqual(page.summary.approvedCount, 3)
        XCTAssertEqual(page.summary.approvedAmountVnd, "4500000")
        XCTAssertEqual(page.summary.disbursedCount, 2)
        XCTAssertEqual(page.summary.disbursedAmountVnd, "3000000")
        XCTAssertEqual(page.summary.pendingCount, 1)
        XCTAssertEqual(page.summary.thisMonthAmountVnd, "3000000")

        XCTAssertEqual(page.items.count, 2)
        let first = page.items[0]
        XCTAssertEqual(first.voucherCode, "UL-1A2B3C4D")
        XCTAssertEqual(first.requestedAmountVnd, "1500000")
        XCTAssertEqual(first.paymentMethod, "CASH")
        XCTAssertTrue(first.isDisbursed)
        XCTAssertEqual(first.evidencePhotos.map(\.version), [2, 1])

        let second = page.items[1]
        XCTAssertEqual(second.requestedAmountVnd, "2250000")
        XCTAssertEqual(second.requestState, "FUTURE_NEW_STATE")
        XCTAssertEqual(WorkerSalaryAdvanceContract.resolveSalaryAdvanceStatusBadge(second).label, "Đang cập nhật")
        XCTAssertEqual(WorkerSalaryAdvanceContract.resolveSalaryAdvanceStatusBadge(second).tone, .neutral)
        XCTAssertTrue(second.evidencePhotos.isEmpty)

        // Empty list & malformed VND values
        let emptyPage = WorkerSalaryAdvanceContract.parsePage(["ok": true, "items": []])
        XCTAssertTrue(emptyPage.items.isEmpty)
        XCTAssertEqual(emptyPage.total, 0)
        XCTAssertEqual(emptyPage.summary, .zero)
        XCTAssertEqual(WorkerSalaryAdvanceContract.normalizeVndAmountString("0001500000"), "1500000")
        XCTAssertEqual(WorkerSalaryAdvanceContract.normalizeVndAmountString("1500000.00"), "1500000")
        XCTAssertEqual(WorkerSalaryAdvanceContract.normalizeVndAmountString(true), "0")
        XCTAssertEqual(WorkerSalaryAdvanceContract.normalizeVndAmountString("abc"), "0")
        XCTAssertEqual(WorkerSalaryAdvanceContract.normalizeVndAmountString(NSNull()), "0")
    }

    // 30. Worker salary advance query path & evidence preview path validation
    func testWorkerSalaryAdvancePathsAndValidation() throws {
        XCTAssertEqual(
            try WorkerSalaryAdvanceContract.buildSalaryAdvancesPath(month: nil, page: 1, pageSize: 25),
            "/api/worker/salary-advances?page=1&page_size=25"
        )
        XCTAssertEqual(
            try WorkerSalaryAdvanceContract.buildSalaryAdvancesPath(month: "ALL", page: 0, pageSize: 500),
            "/api/worker/salary-advances?page=1&page_size=100"
        )
        XCTAssertEqual(
            try WorkerSalaryAdvanceContract.buildSalaryAdvancesPath(month: "2026-12", page: 9999, pageSize: 0),
            "/api/worker/salary-advances?month=2026-12&page=1000&page_size=1"
        )

        for invalidMonth in ["2026-13", "2026-00", "12-2026", "2026-1", "abc"] {
            XCTAssertThrowsError(
                try WorkerSalaryAdvanceContract.buildSalaryAdvancesPath(month: invalidMonth)
            ) { error in
                let apiErr = error as? PortalApiError
                XCTAssertEqual(apiErr?.backendCode, "INVALID_MONTH")
            }
        }

        XCTAssertEqual(
            try WorkerSalaryAdvanceContract.buildEvidencePreviewPath(
                requestId: "a1b2c3d4-e5f6-4789-8012-abcdef012345",
                version: 2
            ),
            "/api/worker/salary-advances/a1b2c3d4-e5f6-4789-8012-abcdef012345/evidence/2/preview"
        )

        for unsafeId in ["../admin", "..", ".", "", "req/1", "req?x=1", "   "] {
            XCTAssertThrowsError(
                try WorkerSalaryAdvanceContract.buildEvidencePreviewPath(requestId: unsafeId, version: 1)
            )
        }
        XCTAssertThrowsError(
            try WorkerSalaryAdvanceContract.buildEvidencePreviewPath(requestId: "req-1", version: 0)
        )
        XCTAssertThrowsError(
            try WorkerSalaryAdvanceContract.buildEvidencePreviewPath(requestId: "req-1", version: -2)
        )
    }

    // 31. Worker salary advance labels, badges, month formatting & deep links
    func testWorkerSalaryAdvanceLabelsBadgesAndDeepLinks() {
        XCTAssertEqual(WorkerSalaryAdvanceContract.formatSalaryAdvanceMonthLabel("2026-12"), "Tháng 12/2026")
        XCTAssertEqual(WorkerSalaryAdvanceContract.formatSalaryAdvanceMonthLabel("ALL"), "Tất cả")
        XCTAssertEqual(WorkerSalaryAdvanceContract.formatSalaryAdvanceMonthLabel("2025-01"), "Tháng 01/2025")

        func makeItem(state: String, disbursed: Bool) -> WorkerSalaryAdvanceItem {
            WorkerSalaryAdvanceItem(
                requestId: "r-\(state)-\(disbursed)",
                voucherCode: "UL-TEST",
                workerEntryId: nil,
                employeeCode: nil,
                projectId: nil,
                projectName: nil,
                requestedAmountVnd: "1000000",
                paymentMethod: "CASH",
                requestState: state,
                evidenceReviewState: nil,
                isDisbursed: disbursed,
                disbursedAt: nil,
                decidedAt: nil,
                createdAt: nil,
                effectiveDate: nil,
                evidencePhotos: []
            )
        }

        XCTAssertEqual(
            WorkerSalaryAdvanceContract.resolveSalaryAdvanceStatusBadge(makeItem(state: "APPROVED", disbursed: true)),
            WorkerSalaryAdvanceStatusBadge(label: "Đã nhận tiền", tone: .success)
        )
        XCTAssertEqual(
            WorkerSalaryAdvanceContract.resolveSalaryAdvanceStatusBadge(makeItem(state: "APPROVED", disbursed: false)),
            WorkerSalaryAdvanceStatusBadge(label: "Đã duyệt · Chờ chi", tone: .info)
        )
        XCTAssertEqual(
            WorkerSalaryAdvanceContract.resolveSalaryAdvanceStatusBadge(makeItem(state: "OPEN", disbursed: false)),
            WorkerSalaryAdvanceStatusBadge(label: "Đang xử lý", tone: .warning)
        )
        XCTAssertEqual(
            WorkerSalaryAdvanceContract.resolveSalaryAdvanceStatusBadge(makeItem(state: "NEEDS_INFO", disbursed: false)),
            WorkerSalaryAdvanceStatusBadge(label: "Đang xử lý", tone: .warning)
        )
        XCTAssertEqual(
            WorkerSalaryAdvanceContract.resolveSalaryAdvanceStatusBadge(makeItem(state: "REJECTED", disbursed: false)),
            WorkerSalaryAdvanceStatusBadge(label: "Không được duyệt", tone: .danger)
        )
        XCTAssertEqual(
            WorkerSalaryAdvanceContract.resolveSalaryAdvanceStatusBadge(makeItem(state: "HANDLED_EXTERNALLY", disbursed: false)),
            WorkerSalaryAdvanceStatusBadge(label: "Xử lý ngoài hệ thống", tone: .neutral)
        )

        XCTAssertEqual(WorkerSalaryAdvanceContract.formatPaymentMethodLabel("BANK_TRANSFER"), "Chuyển khoản")
        XCTAssertEqual(WorkerSalaryAdvanceContract.formatPaymentMethodLabel("TRANSFER"), "Chuyển khoản")
        XCTAssertEqual(WorkerSalaryAdvanceContract.formatPaymentMethodLabel("CASH"), "Tiền mặt")

        XCTAssertEqual(WorkerSalaryAdvanceContract.formatEvidenceKindLabel("BANK_TRANSFER_RECEIPT"), "Bill chuyển khoản")
        XCTAssertEqual(WorkerSalaryAdvanceContract.formatEvidenceKindLabel("CASH_HANDOVER_PHOTO"), "Ảnh nhận tiền mặt")
        XCTAssertEqual(WorkerSalaryAdvanceContract.formatEvidenceKindLabel("UNKNOWN_KIND"), "Ảnh chứng từ")

        XCTAssertEqual(PortalAppTab.workerPayroll.label, "Bảng lương")

        let workerActor = PortalActor(
            appUserId: "u-w1",
            displayName: "Nguyễn Văn A",
            workerAccount: WorkerAccountInfo(
                cccdMasked: "********1234",
                cccdLast4: "1234",
                accountState: "ACTIVE",
                mustChangePassword: false,
                verifiedEpisodeCount: 1,
                cccdPlain: nil
            ),
            partnerAccount: nil
        )
        XCTAssertEqual(PortalRouteGuard.resolveDeepLink("/worker/salary-advances", actor: workerActor), .openTab(.workerPayroll))
        if case .denied(let fallback, _) = PortalRouteGuard.resolveDeepLink("/worker/salary-advances", actor: nil) {
            XCTAssertEqual(fallback, .login)
        } else {
            XCTFail("Expected guest deep link to /worker/salary-advances to redirect to .login")
        }
    }

    // 32. WorkerSalaryAdvancesViewModel handles HTTP 404 pre-deployment gracefully
    @MainActor
    func testWorkerSalaryAdvancesViewModelHandles404Gracefully() async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in
            (404, ["Content-Type": "application/json"], Data(#"{"code":"NOT_FOUND"}"#.utf8))
        }
        let service = WorkerPortalService(httpClient: makeMockClient())
        let vm = WorkerSalaryAdvancesViewModel(workerService: service)
        vm.summary = WorkerSalaryAdvanceSummary(
            totalCount: 2,
            approvedCount: 2,
            approvedAmountVnd: "2000000",
            disbursedCount: 1,
            disbursedAmountVnd: "1000000",
            pendingCount: 0,
            thisMonthAmountVnd: "1000000"
        )
        vm.availableMonths = ["2026-12"]
        vm.page = 3
        vm.total = 10
        await vm.loadInitial()
        XCTAssertTrue(vm.featureNotEnabled)
        XCTAssertNil(vm.errorMessage)
        XCTAssertTrue(vm.items.isEmpty)
        XCTAssertEqual(vm.summary, .zero)
        XCTAssertTrue(vm.availableMonths.isEmpty)
        XCTAssertEqual(vm.page, 1)
        XCTAssertEqual(vm.total, 0)
        XCTAssertFalse(vm.loading)
    }

    // 33. WorkerSalaryAdvancesService evidence preview uses authenticated binary endpoint
    func testWorkerSalaryAdvancesServiceFetchesEvidenceBytes() async throws {
        MockURLProtocol.reset()
        let fakeJpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10])
        MockURLProtocol.handler = { req in
            XCTAssertEqual(req.url?.path, "/api/worker/salary-advances/req-42/evidence/2/preview")
            return (200, ["Content-Type": "image/jpeg"], fakeJpeg)
        }
        let service = WorkerPortalService(httpClient: makeMockClient())
        let bytes = try await service.fetchSalaryAdvanceEvidencePhoto(requestId: "req-42", version: 2)
        XCTAssertEqual(bytes, fakeJpeg)
    }

    // 34. VlmbImageLightboxTransform pure math tests (clampZoom, rotate90, reset, offset auto-reset)
    func testVlmbImageLightboxTransformMath() {
        XCTAssertEqual(VlmbImageLightboxTransform.clampZoom(0.1), 1.0)
        XCTAssertEqual(VlmbImageLightboxTransform.clampZoom(1.0), 1.0)
        XCTAssertEqual(VlmbImageLightboxTransform.clampZoom(2.5), 2.5)
        XCTAssertEqual(VlmbImageLightboxTransform.clampZoom(4.0), 4.0)
        XCTAssertEqual(VlmbImageLightboxTransform.clampZoom(9.5), 4.0)
        XCTAssertEqual(VlmbImageLightboxTransform.clampZoom(.nan), 1.0)
        XCTAssertEqual(VlmbImageLightboxTransform.clampZoom(.infinity), 1.0)

        XCTAssertEqual(VlmbImageLightboxTransform.rotate90(0), 90)
        XCTAssertEqual(VlmbImageLightboxTransform.rotate90(90), 180)
        XCTAssertEqual(VlmbImageLightboxTransform.rotate90(180), 270)
        XCTAssertEqual(VlmbImageLightboxTransform.rotate90(270), 0)
        XCTAssertEqual(VlmbImageLightboxTransform.rotate90(-90), 0)

        var tf = VlmbImageLightboxTransform.reset()
        XCTAssertTrue(tf.isDefault)
        XCTAssertEqual(tf.zoomPercentage, 100)

        tf.toggleDoubleTapZoom()
        XCTAssertEqual(tf.scale, 2.0)
        XCTAssertEqual(tf.zoomPercentage, 200)
        tf.offset = CGSize(width: 40, height: -25)
        tf.rotateClockwise90()
        XCTAssertEqual(tf.rotationDegrees, 90)
        XCTAssertFalse(tf.isDefault)

        // Setting scale back to 1.0 must auto-reset offset
        tf.setScale(1.0)
        XCTAssertEqual(tf.offset, .zero)
        XCTAssertEqual(tf.rotationDegrees, 90)

        // Reset clears scale, offset, and rotation
        tf.zoomIn()
        tf.offset = CGSize(width: 12, height: 12)
        tf.applyReset()
        XCTAssertEqual(tf, .reset())
        XCTAssertTrue(tf.isDefault)

        // clampOffset re-clamps offset whenever scale decreases
        tf.setScale(4.0, maxPanExtent: 400)
        tf.offset = CGSize(width: 700, height: -700)
        tf.setScale(1.5, maxPanExtent: 400)
        let expectedBound: CGFloat = 400 * (1.5 - 1.0) * 0.65
        XCTAssertEqual(tf.offset.width, expectedBound, accuracy: 0.001)
        XCTAssertEqual(tf.offset.height, -expectedBound, accuracy: 0.001)
        XCTAssertEqual(VlmbImageLightboxTransform.clampOffset(CGSize(width: 90, height: 90), scale: 1.0, maxPanExtent: 400), .zero)
    }

    // 35. selectMonth clears stale items & loadToken protects against out-of-order responses
    @MainActor
    func testWorkerSalaryAdvancesSelectMonthClearsStaleAndGuardsRace() async {
        MockURLProtocol.reset()
        let decJson = #"{"ok":true,"page":1,"page_size":25,"total":1,"available_months":["2026-12","2026-11"],"summary":{"total_count":1,"approved_count":1,"approved_amount_vnd":"1000000","disbursed_count":1,"disbursed_amount_vnd":"1000000","pending_count":0,"this_month_amount_vnd":"1000000"},"items":[{"request_id":"dec-1","voucher_code":"UL-DEC1","requested_amount_vnd":"1000000","payment_method":"CASH","request_state":"APPROVED","is_disbursed":true}]}"#
        let novJson = #"{"ok":true,"page":1,"page_size":25,"total":1,"available_months":["2026-12","2026-11"],"summary":{"total_count":1,"approved_count":1,"approved_amount_vnd":"2000000","disbursed_count":0,"disbursed_amount_vnd":"0","pending_count":0,"this_month_amount_vnd":"0"},"items":[{"request_id":"nov-1","voucher_code":"UL-NOV1","requested_amount_vnd":"2000000","payment_method":"BANK_TRANSFER","request_state":"APPROVED","is_disbursed":false}]}"#

        let service = WorkerPortalService(httpClient: makeMockClient())
        let vm = WorkerSalaryAdvancesViewModel(workerService: service)

        // Seed initial state for 2026-12
        MockURLProtocol.handler = { _ in
            (200, ["Content-Type": "application/json"], Data(decJson.utf8))
        }
        await vm.loadInitial()
        XCTAssertEqual(vm.items.map(\.requestId), ["dec-1"])
        XCTAssertEqual(vm.total, 1)

        // Out-of-order: first switch (2026-11) sleeps longer than second switch (ALL / 2026-12)
        MockURLProtocol.handler = { req in
            let query = req.url?.query ?? ""
            if query.contains("month=2026-11") {
                Thread.sleep(forTimeInterval: 0.2)
                return (200, ["Content-Type": "application/json"], Data(novJson.utf8))
            }
            return (200, ["Content-Type": "application/json"], Data(decJson.utf8))
        }

        // First confirm synchronous-looking stale clear happens before switching response arrives
        let slowNovTask = Task {
            await vm.selectMonth("2026-11")
        }
        try? await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertTrue(vm.items.isEmpty)
        XCTAssertEqual(vm.page, 1)
        XCTAssertEqual(vm.total, 0)

        let fastDecTask = Task {
            await vm.selectMonth(nil)
        }
        await fastDecTask.value
        await slowNovTask.value

        XCTAssertNil(vm.selectedMonth)
        XCTAssertEqual(vm.items.map(\.requestId), ["dec-1"])
        XCTAssertFalse(vm.loading)
    }

    // 36. loadMore deduplicates items and stops on empty / duplicate-only page
    @MainActor
    func testWorkerSalaryAdvancesLoadMoreDeduplicatesAndStops() async {
        MockURLProtocol.reset()
        let service = WorkerPortalService(httpClient: makeMockClient())
        let vm = WorkerSalaryAdvancesViewModel(workerService: service)

        let page1Json = #"{"ok":true,"page":1,"page_size":2,"total":5,"available_months":["2026-12"],"summary":{"total_count":5},"items":[{"request_id":"r1","voucher_code":"UL-1","requested_amount_vnd":"1000000","payment_method":"CASH","request_state":"OPEN","is_disbursed":false},{"request_id":"r2","voucher_code":"UL-2","requested_amount_vnd":"2000000","payment_method":"CASH","request_state":"OPEN","is_disbursed":false}]}"#
        let page2DupAndNew = #"{"ok":true,"page":2,"page_size":2,"total":5,"available_months":["2026-12"],"summary":{"total_count":5},"items":[{"request_id":"r2","voucher_code":"UL-2","requested_amount_vnd":"2000000","payment_method":"CASH","request_state":"OPEN","is_disbursed":false},{"request_id":"r3","voucher_code":"UL-3","requested_amount_vnd":"3000000","payment_method":"CASH","request_state":"OPEN","is_disbursed":false}]}"#
        let page3DupOnly = #"{"ok":true,"page":3,"page_size":2,"total":5,"available_months":["2026-12"],"summary":{"total_count":5},"items":[{"request_id":"r1","voucher_code":"UL-1","requested_amount_vnd":"1000000","payment_method":"CASH","request_state":"OPEN","is_disbursed":false}]}"#

        MockURLProtocol.handler = { req in
            let q = req.url?.query ?? ""
            if q.contains("page=2") {
                return (200, ["Content-Type": "application/json"], Data(page2DupAndNew.utf8))
            }
            if q.contains("page=3") {
                return (200, ["Content-Type": "application/json"], Data(page3DupOnly.utf8))
            }
            return (200, ["Content-Type": "application/json"], Data(page1Json.utf8))
        }

        await vm.loadInitial()
        XCTAssertEqual(vm.items.map(\.requestId), ["r1", "r2"])
        XCTAssertTrue(vm.canLoadMore)

        await vm.loadMore()
        XCTAssertEqual(vm.items.map(\.requestId), ["r1", "r2", "r3"])
        XCTAssertEqual(vm.total, 5)
        XCTAssertTrue(vm.canLoadMore)

        await vm.loadMore()
        XCTAssertEqual(vm.items.map(\.requestId), ["r1", "r2", "r3"])
        XCTAssertEqual(vm.total, 3)
        XCTAssertFalse(vm.canLoadMore)

        // Empty page also terminates pagination
        let pageEmpty = #"{"ok":true,"page":2,"page_size":2,"total":10,"available_months":["2026-12"],"summary":{"total_count":10},"items":[]}"#
        MockURLProtocol.handler = { req in
            let q = req.url?.query ?? ""
            if q.contains("page=2") {
                return (200, ["Content-Type": "application/json"], Data(pageEmpty.utf8))
            }
            return (200, ["Content-Type": "application/json"], Data(page1Json.utf8))
        }
        await vm.loadInitial()
        XCTAssertTrue(vm.canLoadMore)
        await vm.loadMore()
        XCTAssertEqual(vm.total, 2)
        XCTAssertFalse(vm.canLoadMore)
    }

    // 37. HTTP 401 sets sessionExpired across loadInitial, loadMore, and loadEvidencePhoto
    @MainActor
    func testWorkerSalaryAdvancesSessionExpiredOn401() async {
        MockURLProtocol.reset()
        let service = WorkerPortalService(httpClient: makeMockClient())

        // loadInitial 401
        MockURLProtocol.handler = { _ in
            (401, ["Content-Type": "application/json"], Data(#"{"code":"UNAUTHENTICATED"}"#.utf8))
        }
        let vm1 = WorkerSalaryAdvancesViewModel(workerService: service)
        await vm1.loadInitial()
        XCTAssertTrue(vm1.sessionExpired)

        // loadMore 401
        let page1Json = #"{"ok":true,"page":1,"page_size":1,"total":3,"available_months":["2026-12"],"summary":{"total_count":3},"items":[{"request_id":"r1","voucher_code":"UL-1","requested_amount_vnd":"1000000","payment_method":"CASH","request_state":"OPEN","is_disbursed":false}]}"#
        MockURLProtocol.handler = { req in
            if (req.url?.query ?? "").contains("page=2") {
                return (401, ["Content-Type": "application/json"], Data(#"{"code":"UNAUTHENTICATED"}"#.utf8))
            }
            return (200, ["Content-Type": "application/json"], Data(page1Json.utf8))
        }
        let vm2 = WorkerSalaryAdvancesViewModel(workerService: service)
        await vm2.loadInitial()
        XCTAssertFalse(vm2.sessionExpired)
        await vm2.loadMore()
        XCTAssertTrue(vm2.sessionExpired)

        // loadEvidencePhoto 401
        MockURLProtocol.handler = { _ in
            (401, ["Content-Type": "application/json"], Data(#"{"code":"UNAUTHENTICATED"}"#.utf8))
        }
        let vm3 = WorkerSalaryAdvancesViewModel(workerService: service)
        await vm3.loadEvidencePhoto(requestId: "r1", version: 1, force: true)
        XCTAssertTrue(vm3.sessionExpired)
    }

    // 38. formatEvidenceReviewStateLabel & Vendor/CTV denied /worker/salary-advances
    func testWorkerSalaryAdvanceReviewLabelAndPartnerDeepLinkDenied() {
        XCTAssertEqual(WorkerSalaryAdvanceContract.formatEvidenceReviewStateLabel("REVIEWED"), "Đã đối chiếu chứng từ")
        XCTAssertEqual(WorkerSalaryAdvanceContract.formatEvidenceReviewStateLabel("PENDING"), "Đang đối chiếu chứng từ")
        XCTAssertNil(WorkerSalaryAdvanceContract.formatEvidenceReviewStateLabel("UNKNOWN_STATE"))
        XCTAssertNil(WorkerSalaryAdvanceContract.formatEvidenceReviewStateLabel(nil))

        let vendorActor = PortalActor(
            appUserId: "u-v1",
            displayName: "Vendor A",
            workerAccount: nil,
            partnerAccount: PartnerAccountInfo(
                partnerKind: "VENDOR",
                partnerCode: "va",
                accountState: "ACTIVE",
                mustChangePassword: false
            )
        )
        let ctvActor = PortalActor(
            appUserId: "u-c1",
            displayName: "CTV B",
            workerAccount: nil,
            partnerAccount: PartnerAccountInfo(
                partnerKind: "COLLABORATOR",
                partnerCode: "cb",
                accountState: "ACTIVE",
                mustChangePassword: false
            )
        )

        if case .denied(let fallback, _) = PortalRouteGuard.resolveDeepLink("/worker/salary-advances", actor: vendorActor) {
            XCTAssertEqual(fallback, .partnerRecruitment)
        } else {
            XCTFail("Expected vendor deep link to /worker/salary-advances to be denied")
        }

        if case .denied(let fallback, _) = PortalRouteGuard.resolveDeepLink("/worker/salary-advances", actor: ctvActor) {
            XCTAssertEqual(fallback, .partnerProfile)
        } else {
            XCTFail("Expected collaborator deep link to /worker/salary-advances to be denied")
        }
    }

    // 39. UAT Hotfix 1 & 4: Default tab = Jobs, 4 clean worker tabs, History in Profile, no back arrow on Referrals tab
    @MainActor
    func testUatHotfix1And4DefaultTabJobsFourTabsProfileHistoryAndNoReferralsBack() {
        let worker = PortalActor(
            appUserId: "w-hotfix-1",
            displayName: "NLĐ Hotfix",
            workerAccount: WorkerAccountInfo(
                cccdMasked: "********5678",
                cccdLast4: "5678",
                accountState: "ACTIVE",
                mustChangePassword: false,
                verifiedEpisodeCount: 2
            )
        )

        let workerTabs = PortalRouteGuard.tabsForRole(worker)
        XCTAssertEqual(workerTabs, [.jobs, .workerPayroll, .workerAttendance, .workerReferrals, .workerProfile])
        XCTAssertEqual(workerTabs.map(\.label), ["Việc làm", "Bảng lương", "Chấm công", "Giới thiệu", "Hồ sơ"])
        XCTAssertEqual(PortalRouteGuard.defaultLandingTab(worker), .jobs)
        XCTAssertEqual(PortalRouteGuard.defaultLandingTab(nil), .jobs)
        XCTAssertEqual(PortalRouteGuard.resolvePostLoginNavigation(actor: worker, pendingDeepLink: nil).tab, .jobs)

        // Attendance, Episodes, and Complaints remain accessible via Menu/Profile/Deep Links
        XCTAssertTrue(PortalRouteGuard.isTabAccessible(.workerAttendance, for: worker))
        XCTAssertTrue(PortalRouteGuard.isTabAccessible(.workerEpisodes, for: worker))
        XCTAssertTrue(PortalRouteGuard.isTabAccessible(.workerComplaints, for: worker))
        XCTAssertTrue(PortalRouteGuard.isTabAccessible(.workerReferrals, for: worker))

        // History moved inside Profile segmented control
        XCTAssertEqual(WorkerProfileSection.allCases, [.info, .history])
        XCTAssertEqual(WorkerProfileSection.allCases.map(\.label), ["Thông tin", "Lịch sử"])

        // Referrals main tab has no back arrow by default
        let service = WorkerPortalService(httpClient: makeMockClient())
        let referralsView = WorkerReferralsView(workerService: service, onSessionExpired: {})
        XCTAssertNil(referralsView.onBack)
    }

    // 40. UAT Hotfix 2: Month-first default, disjoint summary cards (zero duplication), and "Ngày ứng" copy
    @MainActor
    func testUatHotfix2SalaryAdvanceDefaultMonthDisjointSummaryAndCopy() async {
        // Labels
        XCTAssertEqual(WorkerSalaryAdvanceContract.effectiveDateLabel, "Ngày ứng")
        XCTAssertEqual(WorkerSalaryAdvanceContract.disbursedCardTitle, "Đã nhận tiền")
        XCTAssertEqual(WorkerSalaryAdvanceContract.waitingCardTitle, "Đang chờ nhận")

        // Default month resolution
        XCTAssertEqual(
            WorkerSalaryAdvanceContract.resolveDefaultMonth(
                availableMonths: ["2026-10", "2026-12", "2026-11"],
                currentMonthVn: "2026-12"
            ),
            "2026-12"
        )
        XCTAssertEqual(
            WorkerSalaryAdvanceContract.resolveDefaultMonth(
                availableMonths: ["2026-09", "2026-11", "2026-10"],
                currentMonthVn: "2026-12"
            ),
            "2026-11"
        )
        XCTAssertNil(
            WorkerSalaryAdvanceContract.resolveDefaultMonth(
                availableMonths: [],
                currentMonthVn: "2026-12"
            )
        )

        // Parsing sorts available_months descending (newest first)
        let unsorted = WorkerSalaryAdvanceContract.parsePage([
            "ok": true,
            "available_months": ["2026-10", "2026-12", "2026-11"],
            "items": []
        ])
        XCTAssertEqual(unsorted.availableMonths, ["2026-12", "2026-11", "2026-10"])

        // Single 500k disbursed slip -> ZERO duplicate 500k cards!
        let singleSlip = WorkerSalaryAdvanceItem(
            requestId: "r-500k",
            voucherCode: "UL-500K",
            workerEntryId: nil,
            employeeCode: nil,
            projectId: nil,
            projectName: nil,
            requestedAmountVnd: "500000",
            paymentMethod: "BANK_TRANSFER",
            requestState: "APPROVED",
            evidenceReviewState: nil,
            isDisbursed: true,
            disbursedAt: "2026-12-26T08:00:00Z",
            decidedAt: nil,
            createdAt: nil,
            effectiveDate: "2026-12-26",
            evidencePhotos: []
        )
        let singleSummary = WorkerSalaryAdvanceContract.computeDisplaySummary(
            items: [singleSlip],
            totalItemsInPeriod: 1,
            serverSummary: WorkerSalaryAdvanceSummary(
                totalCount: 1,
                approvedCount: 1,
                approvedAmountVnd: "500000",
                disbursedCount: 1,
                disbursedAmountVnd: "500000",
                pendingCount: 0,
                thisMonthAmountVnd: "500000"
            ),
            selectedMonth: "2026-12",
            lifetimeDisbursedAmountVnd: "500000"
        )
        XCTAssertEqual(singleSummary.disbursedCount, 1)
        XCTAssertEqual(singleSummary.disbursedAmountVnd, "500000")
        XCTAssertEqual(singleSummary.waitingCount, 0)
        XCTAssertEqual(singleSummary.waitingAmountVnd, "0")
        XCTAssertFalse(singleSummary.shouldShowLifetimeDisbursedCard)
        XCTAssertEqual(singleSummary.secondaryRightTitle, "Tổng phiếu")
        XCTAssertEqual(singleSummary.secondaryRightValue, "1 phiếu")

        // Multi-month filtered view shows "Tổng đã nhận" (lifetime > period)
        let multiMonthSummary = WorkerSalaryAdvanceContract.computeDisplaySummary(
            items: [singleSlip],
            totalItemsInPeriod: 1,
            serverSummary: .zero,
            selectedMonth: "2026-12",
            lifetimeDisbursedAmountVnd: "1500000"
        )
        XCTAssertTrue(multiMonthSummary.shouldShowLifetimeDisbursedCard)
        XCTAssertEqual(multiMonthSummary.secondaryRightTitle, "Tổng đã nhận")
        XCTAssertEqual(multiMonthSummary.secondaryRightValue, "1.500.000 ₫")

        // Full item list partition: disbursed, waiting (OPEN + APPROVED-not-disbursed), rejected strictly disjoint
        let approvedWaiting = WorkerSalaryAdvanceItem(
            requestId: "r-wait-1", voucherCode: "UL-W1", workerEntryId: nil, employeeCode: nil,
            projectId: nil, projectName: nil, requestedAmountVnd: "300000", paymentMethod: "CASH",
            requestState: "APPROVED", evidenceReviewState: nil, isDisbursed: false,
            disbursedAt: nil, decidedAt: nil, createdAt: nil, effectiveDate: "2026-12-27", evidencePhotos: []
        )
        let openWaiting = WorkerSalaryAdvanceItem(
            requestId: "r-wait-2", voucherCode: "UL-W2", workerEntryId: nil, employeeCode: nil,
            projectId: nil, projectName: nil, requestedAmountVnd: "200000", paymentMethod: "CASH",
            requestState: "OPEN", evidenceReviewState: nil, isDisbursed: false,
            disbursedAt: nil, decidedAt: nil, createdAt: nil, effectiveDate: "2026-12-27", evidencePhotos: []
        )
        let rejectedSlip = WorkerSalaryAdvanceItem(
            requestId: "r-rej", voucherCode: "UL-RJ", workerEntryId: nil, employeeCode: nil,
            projectId: nil, projectName: nil, requestedAmountVnd: "400000", paymentMethod: "CASH",
            requestState: "REJECTED", evidenceReviewState: nil, isDisbursed: false,
            disbursedAt: nil, decidedAt: nil, createdAt: nil, effectiveDate: "2026-12-25", evidencePhotos: []
        )
        let partitioned = WorkerSalaryAdvanceContract.computeDisplaySummary(
            items: [singleSlip, approvedWaiting, openWaiting, rejectedSlip],
            totalItemsInPeriod: 4,
            serverSummary: .zero,
            selectedMonth: nil,
            lifetimeDisbursedAmountVnd: nil
        )
        XCTAssertEqual(partitioned.disbursedCount, 1)
        XCTAssertEqual(partitioned.disbursedAmountVnd, "500000")
        XCTAssertEqual(partitioned.waitingCount, 2)
        XCTAssertEqual(partitioned.waitingAmountVnd, "500000")
        XCTAssertEqual(partitioned.rejectedOrClosedCount, 1)
        XCTAssertEqual(partitioned.totalSlipCount, 4)
        XCTAssertEqual(partitioned.secondaryRightSubtitle, "1 không duyệt/khác")

        // Paginated fallback keeps waiting strictly disjoint from disbursed
        let paginatedFallback = WorkerSalaryAdvanceContract.computeDisplaySummary(
            items: [singleSlip],
            totalItemsInPeriod: 4,
            serverSummary: WorkerSalaryAdvanceSummary(
                totalCount: 4,
                approvedCount: 3,
                approvedAmountVnd: "4500000",
                disbursedCount: 2,
                disbursedAmountVnd: "3000000",
                pendingCount: 1,
                thisMonthAmountVnd: "3000000"
            ),
            selectedMonth: "2026-12",
            lifetimeDisbursedAmountVnd: "3000000"
        )
        XCTAssertEqual(paginatedFallback.disbursedCount, 2)
        XCTAssertEqual(paginatedFallback.disbursedAmountVnd, "3000000")
        XCTAssertEqual(paginatedFallback.waitingCount, 2)
        XCTAssertEqual(paginatedFallback.waitingAmountVnd, "1500000")

        // ViewModel auto-selects latest month when current VN month has no data, and keeps manual "Tất cả"
        MockURLProtocol.reset()
        let allJson = #"{"ok":true,"page":1,"page_size":25,"total":2,"available_months":["2026-10","2026-11"],"summary":{"total_count":2,"approved_count":2,"approved_amount_vnd":"1500000","disbursed_count":2,"disbursed_amount_vnd":"1500000","pending_count":0,"this_month_amount_vnd":"0"},"items":[{"request_id":"nov-1","voucher_code":"UL-N1","requested_amount_vnd":"500000","payment_method":"CASH","request_state":"APPROVED","is_disbursed":true},{"request_id":"oct-1","voucher_code":"UL-O1","requested_amount_vnd":"1000000","payment_method":"CASH","request_state":"APPROVED","is_disbursed":true}]}"#
        let novOnlyJson = #"{"ok":true,"page":1,"page_size":25,"total":1,"available_months":["2026-10","2026-11"],"summary":{"total_count":1,"approved_count":1,"approved_amount_vnd":"500000","disbursed_count":1,"disbursed_amount_vnd":"500000","pending_count":0,"this_month_amount_vnd":"500000"},"items":[{"request_id":"nov-1","voucher_code":"UL-N1","requested_amount_vnd":"500000","payment_method":"CASH","request_state":"APPROVED","is_disbursed":true}]}"#
        MockURLProtocol.handler = { req in
            if (req.url?.query ?? "").contains("month=2026-11") {
                return (200, ["Content-Type": "application/json"], Data(novOnlyJson.utf8))
            }
            return (200, ["Content-Type": "application/json"], Data(allJson.utf8))
        }
        let vm = WorkerSalaryAdvancesViewModel(
            workerService: WorkerPortalService(httpClient: makeMockClient()),
            currentMonthProvider: { "2026-12" }
        )
        await vm.loadInitial()
        XCTAssertEqual(vm.selectedMonth, "2026-11")
        XCTAssertEqual(vm.availableMonths, ["2026-11", "2026-10"])
        XCTAssertEqual(vm.displaySummary.disbursedAmountVnd, "500000")
        XCTAssertEqual(vm.displaySummary.secondaryRightTitle, "Tổng đã nhận")
        XCTAssertEqual(vm.displaySummary.secondaryRightValue, "1.500.000 ₫")

        await vm.selectMonth(nil)
        XCTAssertNil(vm.selectedMonth)
        XCTAssertEqual(vm.displaySummary.disbursedAmountVnd, "1500000")
        XCTAssertEqual(vm.displaySummary.secondaryRightTitle, "Tổng phiếu")
        XCTAssertEqual(vm.displaySummary.secondaryRightValue, "2 phiếu")
    }

    // 41. UAT Hotfix 5: Referral form drops job dropdown (passes nil briefId) & adds worker-friendly note hint
    func testUatHotfix5ReferralFormSimplificationAndNilBriefPayload() throws {
        XCTAssertFalse(WorkerReferralFormCopy.showJobDropdown)
        XCTAssertEqual(WorkerReferralFormCopy.noteLabel, "Ghi chú thêm (không bắt buộc)")
        XCTAssertEqual(
            WorkerReferralFormCopy.notePlaceholder,
            "VD: Công việc muốn làm, khu vực, ca ngày/đêm..."
        )

        let payload = try WorkerReferralContract.buildCreatePayload(
            candidateName: "Nguyễn Văn F",
            candidatePhone: "0912345678",
            briefId: nil,
            note: "Khu vực Bắc Ninh, muốn làm ca ngày",
            idempotencyKey: "ref-hotfix-key-123456"
        )
        XCTAssertNil(payload["brief_id"])
        XCTAssertEqual(payload["candidate_name"] as? String, "Nguyễn Văn F")
        XCTAssertEqual(payload["candidate_phone"] as? String, "0912345678")
        XCTAssertEqual(payload["note"] as? String, "Khu vực Bắc Ninh, muốn làm ca ngày")
    }

    // 42. UAT Hotfix 6: Proactive Attendance permissions (Location + Camera), recovery states, Settings URL & foreground refresh
    @MainActor
    func testUatHotfix6AttendancePermissionsProactiveSequenceRecoveryAndForegroundRefresh() async {
        // Info.plist usage descriptions present in Vietnamese
        let locUsage = Bundle.main.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription") as? String
        let camUsage = Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") as? String
        XCTAssertFalse((locUsage ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        XCTAssertFalse((camUsage ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        MockURLProtocol.reset()
        MockURLProtocol.handler = { req in
            let path = req.url?.path ?? ""
            if path == "/api/worker/attendance/context" {
                let ctx: [String: Any] = [
                    "worker_account_id": "w-perm-1",
                    "server_now": "2026-12-27T08:00:00Z",
                    "today_vn": "2026-12-27",
                    "eligible_episodes": [[
                        "entry_id": "ep-perm-1",
                        "employee_code": "NV01",
                        "first_work_date": "2026-12-01",
                        "project_id": "p1",
                        "project_display_name": "Nhà máy Alpha",
                        "project_version": 1,
                        "location": ["radius_meters": 200]
                    ]],
                    "selection_required": false,
                    "ineligible_episodes": [],
                    "h_max_hours": 16,
                    "photo_required": true,
                    "gps_policy": ["max_radius_meters": 200, "max_accuracy_meters": 50, "max_gps_age_seconds": 60]
                ]
                return (200, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: ctx))
            }
            if path == "/api/worker/attendance/history" {
                return (200, ["Content-Type": "application/json"], Data(#"{"items":[],"has_more":false}"#.utf8))
            }
            return (404, [:], Data())
        }

        // 1. Entering Chấm công proactively requests Location FIRST (loop-guarded), then Camera once Location resolves
        let loc = MockLocationProvider()
        loc.enabled = true
        loc.status = .notDetermined
        loc.fullAccuracy = true

        let cam = MockCameraPermissionProvider()
        cam.status = .notDetermined
        cam.grantOnRequest = true

        let vm = WorkerAttendanceViewModel(
            workerService: WorkerPortalService(httpClient: makeMockClient()),
            locationProvider: loc,
            cameraPermissionProvider: cam
        )
        await vm.loadAll(prefetchGps: true)
        XCTAssertEqual(loc.requestAuthCalls, 1)
        XCTAssertEqual(cam.requestAccessCalls, 0, "Camera prompt must wait until Location prompt settles")
        XCTAssertTrue(vm.showPermissionGrantButton)
        XCTAssertFalse(vm.showPermissionSettingsButton)

        // Loop guard: reloading while still .notDetermined does NOT spam requestWhenInUseAuthorization
        await vm.loadAll(prefetchGps: true)
        XCTAssertEqual(loc.requestAuthCalls, 1)

        // User grants Location -> automatically triggers Camera prompt and acquires GPS fix
        loc.status = .authorizedWhenInUse
        await vm.handleLocationAuthorizationChanged()
        XCTAssertEqual(cam.requestAccessCalls, 1)
        XCTAssertEqual(vm.cameraAuthStatus, .authorized)
        XCTAssertNotNil(vm.prefetchedGps)
        XCTAssertNil(vm.permissionRecoveryTitle)
        XCTAssertEqual(vm.settingsUrlString, UIApplication.openSettingsURLString)

        // 2. Device Location Services OFF -> Settings recovery state
        loc.enabled = false
        await vm.refreshOnForeground()
        XCTAssertEqual(vm.permissionRecoveryTitle, "Vị trí trên điện thoại đang tắt")
        XCTAssertTrue(vm.showPermissionSettingsButton)
        XCTAssertFalse(vm.showPermissionGrantButton)

        // 3. Location denied + Camera denied -> combined recovery banner
        loc.enabled = true
        loc.status = .denied
        cam.status = .denied
        await vm.refreshOnForeground()
        XCTAssertEqual(vm.permissionRecoveryTitle, "Chưa cấp quyền Vị trí GPS và Camera")
        XCTAssertTrue(vm.showPermissionSettingsButton)

        // 4. Location reduced accuracy -> precise location recovery banner
        loc.status = .authorizedWhenInUse
        loc.fullAccuracy = false
        cam.status = .authorized
        await vm.refreshOnForeground()
        XCTAssertEqual(vm.permissionRecoveryTitle, "Cần bật Vị trí chính xác")
        XCTAssertTrue(vm.showPermissionSettingsButton)

        // 5. Camera denied blocks camera sheet and shows Settings recovery on punch tap
        loc.fullAccuracy = true
        cam.status = .denied
        await vm.refreshOnForeground()
        XCTAssertEqual(vm.permissionRecoveryTitle, "Chưa cấp quyền Camera")
        vm.beginPunchFlow()
        XCTAssertFalse(vm.showCameraSheet)
        XCTAssertTrue(vm.showOpenAppSettingsButton)
        XCTAssertEqual(vm.punchError, "Cho phép dùng Camera trong Cài đặt ứng dụng để chụp ảnh chấm công.")

        // 6. Returning from Settings with all permissions granted clears error flags & acquires GPS automatically
        loc.captureCalls = 0
        cam.status = .authorized
        await vm.refreshOnForeground()
        XCTAssertNil(vm.permissionRecoveryTitle)
        XCTAssertFalse(vm.showOpenAppSettingsButton)
        XCTAssertEqual(loc.captureCalls, 1)
        XCTAssertNotNil(vm.prefetchedGps)
    }

    // 43. Gói A1: Workday check & payslips forward-compatible Codable decoding, countdown, confirm & dispute actions
    @MainActor
    func testWorkdayCheckAndPayslipsDecodingConfirmDisputeAndAdvanceJump() async throws {
        let periodId = "aaaaaaaa-1111-4222-8333-bbbbbbbbbbbb"
        let rowId = "11111111-2222-4333-8444-555555555555"
        let payslipRowId = "22222222-3333-4444-8555-666666666666"
        let entryId = "33333333-4444-4555-8666-777777777777"
        let batchId = "44444444-5555-4666-8777-888888888888"

        // Countdown formatter cases
        let baseDate = ISO8601DateFormatter().date(from: "2026-12-30T10:00:00Z")!
        let cDays = WorkerPayrollContract.formatCountdown(deadlineIso: "2027-01-01T15:00:00Z", now: baseDate)
        XCTAssertFalse(cDays.expired)
        XCTAssertEqual(cDays.label, "Còn 2 ngày 5 giờ")

        let cHours = WorkerPayrollContract.formatCountdown(deadlineIso: "2026-12-30T13:30:00Z", now: baseDate)
        XCTAssertFalse(cHours.expired)
        XCTAssertEqual(cHours.label, "Còn 3 giờ 30 phút")

        let cExpired = WorkerPayrollContract.formatCountdown(deadlineIso: "2026-12-30T09:00:00Z", now: baseDate)
        XCTAssertTrue(cExpired.expired)
        XCTAssertEqual(cExpired.label, "Đã hết thời gian check công")

        XCTAssertEqual(WorkerPayrollContract.validAdvanceMonth(fromPeriodCode: "2026-12"), "2026-12")
        XCTAssertNil(WorkerPayrollContract.validAdvanceMonth(fromPeriodCode: "invalid"))

        MockURLProtocol.reset()
        MockURLProtocol.handler = { req in
            let path = req.url?.path ?? ""
            if req.httpMethod == "GET" && path == "/api/worker/workday-check" {
                let body: [String: Any] = [
                    "ok": true,
                    "future_extra_root_key": "ignored",
                    "worker": [
                        "worker_account_id": "w-acc-1",
                        "worker_id": "w-1",
                        "worker_code": "NLD-001",
                        "display_name": "Nguyễn Văn An"
                    ],
                    "periods": [[
                        "period_id": periodId,
                        "period_code": "2026-12",
                        "label": "Tháng 12/2026",
                        "default_start_date": "2026-12-01",
                        "default_end_date": "2026-12-31",
                        "status": "OPEN",
                        "unknown_period_flag": true
                    ]],
                    "items": [[
                        "row_id": rowId,
                        "batch_id": batchId,
                        "period_id": periodId,
                        "period_code": "2026-12",
                        "period_label": "Tháng 12/2026",
                        "project_id": "PRJ_A",
                        "project_name": "Nhà máy Linh kiện Alpha",
                        "entry_id": entryId,
                        "employee_code": "NV-001",
                        "total_workdays": "25.5",
                        "hc_workdays": 22,
                        "cn_workdays": 3.5,
                        "holiday_workdays": 0,
                        "prev_month_workdays": NSNull(),
                        "total_hours": 212,
                        "match_tier": "AUTO_DETERMINISTIC",
                        "check_deadline_at": "2027-01-02T17:00:00Z",
                        "check_window_days": 3,
                        "check_window_status": "OPEN",
                        "confirmation_state": NSNull(),
                        "can_confirm": true,
                        "can_dispute": true,
                        "unknown_future_metric": 999
                    ]]
                ]
                return (200, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: body))
            }
            if req.httpMethod == "POST" && path == "/api/worker/workday-check/confirm" {
                let resp: [String: Any] = [
                    "ok": true,
                    "already_confirmed": false,
                    "confirmation": [
                        "confirmation_id": "c-1",
                        "row_id": rowId,
                        "period_id": periodId,
                        "project_id": "PRJ_A",
                        "confirmation_state": "CONFIRMED_BY_WORKER",
                        "confirmed_at": "2026-12-30T11:00:00Z",
                        "worker_note": NSNull()
                    ]
                ]
                return (200, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: resp))
            }
            if req.httpMethod == "POST" && path == "/api/worker/disputes" {
                let resp: [String: Any] = [
                    "ok": true,
                    "data": [
                        "dispute": [
                            "request_id": "d-1",
                            "request_code": "WDR-2026-0001",
                            "status": "IN_PROGRESS"
                        ]
                    ]
                ]
                return (200, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: resp))
            }
            if req.httpMethod == "GET" && path == "/api/worker/payslips" {
                let body: [String: Any] = [
                    "ok": true,
                    "worker": [
                        "worker_account_id": "w-acc-1",
                        "display_name": "Nguyễn Văn An"
                    ],
                    "periods": [[
                        "period_id": periodId,
                        "period_code": "2026-12",
                        "label": "Tháng 12/2026",
                        "status": "OPEN"
                    ]],
                    "items": [[
                        "payslip_row_id": payslipRowId,
                        "payslip_batch_id": batchId,
                        "period_id": periodId,
                        "period_code": "2026-12",
                        "period_label": "Tháng 12/2026",
                        "project_id": "PRJ_A",
                        "project_name": "Nhà máy Linh kiện Alpha",
                        "entry_id": entryId,
                        "employee_code": "NV-001",
                        "total_workdays": 25.5,
                        "base_salary_vnd": "6500000",
                        "overtime_salary_vnd": "2100000",
                        "allowance_bonus_vnd": "1400000",
                        "gross_income_vnd": "10000000",
                        "advance_deduction_vnd": "2000000",
                        "system_advance_deduction_vnd": "2000000",
                        "other_deduction_vnd": "150000",
                        "net_pay_vnd": "7850000",
                        "payment_status": "PAID",
                        "paid_at": "2026-12-30T08:00:00Z",
                        "confirmation_state": NSNull(),
                        "can_confirm": true,
                        "can_dispute": true,
                        "extra_server_field": "ignored"
                    ]]
                ]
                return (200, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: body))
            }
            if req.httpMethod == "POST" && path == "/api/worker/payslips/\(payslipRowId)/confirm" {
                let rawBody = MockURLProtocol.capturedRequests.last?.bodyData ?? req.httpBody ?? Data()
                let parsed = (try? JSONSerialization.jsonObject(with: rawBody)) as? [String: Any]
                let action = (parsed?["action"] as? String) ?? "CONFIRM"
                let isDispute = action == "DISPUTE"
                let resp: [String: Any] = [
                    "ok": true,
                    "already_confirmed": false,
                    "confirmation": [
                        "confirmation_id": "pc-1",
                        "payslip_row_id": payslipRowId,
                        "period_id": periodId,
                        "project_id": "PRJ_A",
                        "confirmation_state": isDispute ? "DISPUTED" : "CONFIRMED_BY_WORKER",
                        "confirmed_at": "2026-12-30T11:05:00Z",
                        "dispute_request_id": isDispute ? "pd-1" : NSNull(),
                        "worker_note": NSNull()
                    ],
                    "dispute": isDispute ? [
                        "request_id": "pd-1",
                        "request_code": "PSD-2026-0009",
                        "status": "IN_PROGRESS",
                        "project_id": "PRJ_A",
                        "period_id": periodId
                    ] : NSNull()
                ]
                return (200, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: resp))
            }
            return (404, [:], Data())
        }

        let service = WorkerPortalService(httpClient: makeMockClient())

        // Workday check list & confirm
        let checks = try await service.fetchWorkdayChecks()
        XCTAssertEqual(checks.items.count, 1)
        XCTAssertEqual(checks.items[0].totalWorkdays, 25.5)
        XCTAssertEqual(checks.items[0].hcWorkdays, 22)
        XCTAssertTrue(checks.items[0].canConfirm)

        let confirmRes = try await service.confirmWorkdayCheck(rowId: rowId)
        XCTAssertEqual(confirmRes.confirmation.confirmationState, "CONFIRMED_BY_WORKER")
        XCTAssertFalse(confirmRes.alreadyConfirmed)

        // Workday dispute inline
        let disputeRes = try await service.createWorkdayDispute(
            entryId: entryId,
            periodId: periodId,
            reasonCode: .missingWorkdays,
            reasonText: "Em đi làm đủ 26 công nhưng chỉ ghi 25.5",
            expectedWorkdays: 26,
            idempotencyKey: "idem-workday-dispute-001"
        )
        XCTAssertEqual(disputeRes.requestCode, "WDR-2026-0001")
        let disputeReq = MockURLProtocol.capturedRequests.first(where: { $0.url.path == "/api/worker/disputes" })
        XCTAssertEqual(disputeReq?.headers["Idempotency-Key"], "idem-workday-dispute-001")

        // Payslips list, confirm & dispute
        let payslips = try await service.fetchPayslips()
        XCTAssertEqual(payslips.items.count, 1)
        XCTAssertEqual(payslips.items[0].netPayVnd, "7850000")
        XCTAssertEqual(payslips.items[0].advanceDeductionVnd, "2000000")
        XCTAssertTrue(payslips.items[0].isPaid)

        let confirmPayslipRes = try await service.confirmPayslip(rowId: payslipRowId)
        XCTAssertEqual(confirmPayslipRes.confirmation.confirmationState, "CONFIRMED_BY_WORKER")
        XCTAssertNil(confirmPayslipRes.dispute)

        let disputePayslipRes = try await service.disputePayslip(
            rowId: payslipRowId,
            reasonText: "Khoản trừ ứng lương đang lệch 500k",
            idempotencyKey: "idem-payslip-dispute-001"
        )
        XCTAssertEqual(disputePayslipRes.confirmation.confirmationState, "DISPUTED")
        XCTAssertEqual(disputePayslipRes.dispute?.requestCode, "PSD-2026-0009")

        // Canonical salary advance evidence preview path
        let evidencePath = try WorkerSalaryAdvanceContract.buildEvidencePreviewPath(
            requestId: "55555555-6666-4777-8888-999999999999",
            version: 2
        )
        XCTAssertEqual(
            evidencePath,
            "/api/worker/salary-advances/55555555-6666-4777-8888-999999999999/evidence/2/preview"
        )
    }

    // 44. Gói A2: Privacy & Data Deletion URLs per portal host + QuickApply optional campaign_id payload
    func testPrivacyLinksAndQuickApplyCampaignIdPayload() async throws {
        XCTAssertEqual(
            PortalLegalLinks.privacyPolicyUrl(baseUrl: "https://hrpartner.vn").absoluteString,
            "https://hrpartner.vn/chinh-sach-bao-mat"
        )
        XCTAssertEqual(
            PortalLegalLinks.dataDeletionUrl(baseUrl: "https://hrpartner.vn").absoluteString,
            "https://hrpartner.vn/xoa-du-lieu"
        )
        XCTAssertEqual(
            PortalLegalLinks.privacyPolicyUrl(baseUrl: "https://x-ai.click/").absoluteString,
            "https://x-ai.click/chinh-sach-bao-mat"
        )
        XCTAssertEqual(
            PortalLegalLinks.dataDeletionUrl(baseUrl: "x-ai.click").absoluteString,
            "https://x-ai.click/xoa-du-lieu"
        )

        let campaignId = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee"
        let guestPayload = try PublicJobsContract.buildQuickApplyPayload(
            applicantName: "Trần Thị Mai",
            applicantPhone: "0912345678",
            idempotencyKey: "1234567890abcdef1234",
            refCode: "GT-1234",
            campaignId: campaignId
        )
        XCTAssertEqual(guestPayload["campaign_id"] as? String, campaignId)
        XCTAssertEqual(guestPayload["ref_code"] as? String, "GT-1234")

        let invalidCampaignPayload = try PublicJobsContract.buildQuickApplyPayload(
            applicantName: "Trần Thị Mai",
            applicantPhone: "0912345678",
            idempotencyKey: "1234567890abcdef1234",
            campaignId: "not-a-uuid"
        )
        XCTAssertNil(invalidCampaignPayload["campaign_id"])

        let workerPayload = try PublicJobsContract.buildWorkerProfileApplyPayload(
            supplementalPhone: nil,
            idempotencyKey: "1234567890abcdef1234",
            campaignId: campaignId.uppercased()
        )
        XCTAssertEqual(workerPayload["campaign_id"] as? String, campaignId)

        // End-to-end HTTP assertion for campaign_id in quick-apply request body
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in
            let resp: [String: Any] = [
                "schema_version": 1,
                "data": [
                    "status": "ACCEPTED",
                    "application_id": "app-99",
                    "submitted_at": "2026-12-30T12:00:00Z",
                    "idempotent_replay": false
                ]
            ]
            return (200, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: resp))
        }
        let service = PublicJobsService(httpClient: makeMockClient())
        let res = try await service.submitQuickApply(
            slug: "cong-ty-hot",
            applicantName: "Lê Văn Bình",
            applicantPhone: "0988777666",
            idempotencyKey: "1234567890abcdef5678",
            campaignId: campaignId
        )
        XCTAssertEqual(res.applicationId, "app-99")
        let req = try XCTUnwrap(MockURLProtocol.capturedRequests.first)
        let sentBody = try XCTUnwrap(req.bodyData.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        XCTAssertEqual(sentBody["campaign_id"] as? String, campaignId)
    }

    // 45. Gói A3: Standardized Deep Link Router (all Plan Section A3 routes including sub-tabs & aliases)
    func testStandardizedSectionA3DeepLinkRoutingAndSubTabs() {
        let worker = PortalActor(
            appUserId: "w-a3",
            displayName: "NLĐ A3",
            workerAccount: WorkerAccountInfo(
                cccdMasked: "********9999",
                cccdLast4: "9999",
                accountState: "ACTIVE",
                mustChangePassword: false,
                verifiedEpisodeCount: 1
            )
        )
        let campaignId = "12345678-1234-4123-8123-123456789abc"

        // 1. Job Hot: /viec-lam/{slug}, vlmb://viec-lam/{slug}, vlmb://jobs/{slug}
        let webJobPath = PortalRouteGuard.extractDeepLinkPath(
            from: URL(string: "https://hrpartner.vn/viec-lam/nha-may-foxconn?campaign_id=\(campaignId)")!,
            allowedHost: "hrpartner.vn"
        )
        XCTAssertEqual(PortalRouteGuard.resolveDeepLink(webJobPath, actor: nil), .openTab(.jobs))
        let webJobExtras = PortalRouteGuard.parseDeepLinkExtras(webJobPath)
        XCTAssertEqual(webJobExtras.jobSlug, "nha-may-foxconn")
        XCTAssertEqual(webJobExtras.campaignId, campaignId)

        let customJobAlias = PortalRouteGuard.extractDeepLinkPath(
            from: URL(string: "vlmb://jobs/nha-may-samsung?ref=GT-1001")!,
            allowedHost: "hrpartner.vn"
        )
        XCTAssertEqual(PortalRouteGuard.resolveDeepLink(customJobAlias, actor: nil), .openTab(.jobs))
        let aliasExtras = PortalRouteGuard.parseDeepLinkExtras(customJobAlias)
        XCTAssertEqual(aliasExtras.jobSlug, "nha-may-samsung")
        XCTAssertEqual(aliasExtras.referralCode, "GT-1001")

        // 2. Check công: /worker/payroll?tab=check
        let checkPath = PortalRouteGuard.extractDeepLinkPath(
            from: URL(string: "vlmb://worker/payroll?tab=check")!,
            allowedHost: "hrpartner.vn"
        )
        XCTAssertEqual(PortalRouteGuard.resolveDeepLink(checkPath, actor: worker), .openTab(.workerPayroll))
        XCTAssertEqual(PortalRouteGuard.parseDeepLinkExtras(checkPath).payrollSubTab, .check)

        // 3. Phiếu lương: /worker/payroll?tab=payslips
        let payslipsPath = PortalRouteGuard.extractDeepLinkPath(
            from: URL(string: "https://hrpartner.vn/worker/payroll?tab=payslips")!,
            allowedHost: "hrpartner.vn"
        )
        XCTAssertEqual(PortalRouteGuard.resolveDeepLink(payslipsPath, actor: worker), .openTab(.workerPayroll))
        XCTAssertEqual(PortalRouteGuard.parseDeepLinkExtras(payslipsPath).payrollSubTab, .payslips)

        // 4. Lịch sử ứng lương: /worker/salary-advances?month=2026-12
        let advancesPath = PortalRouteGuard.extractDeepLinkPath(
            from: URL(string: "vlmb://worker/salary-advances?month=2026-12")!,
            allowedHost: "hrpartner.vn"
        )
        XCTAssertEqual(PortalRouteGuard.resolveDeepLink(advancesPath, actor: worker), .openTab(.workerPayroll))
        let advExtras = PortalRouteGuard.parseDeepLinkExtras(advancesPath)
        XCTAssertEqual(advExtras.payrollSubTab, .advances)
        XCTAssertEqual(advExtras.salaryAdvanceMonth, "2026-12")

        // 5. Khiếu nại: /worker/complaints/{id}
        let complaintPath = PortalRouteGuard.extractDeepLinkPath(
            from: URL(string: "vlmb://worker/complaints/cmp-42")!,
            allowedHost: "hrpartner.vn"
        )
        XCTAssertEqual(PortalRouteGuard.resolveDeepLink(complaintPath, actor: worker), .openTab(.workerComplaints))
        XCTAssertEqual(PortalRouteGuard.parseDeepLinkExtras(complaintPath).complaintId, "cmp-42")

        // 6. Giới thiệu bạn bè: /worker/referrals
        XCTAssertEqual(PortalRouteGuard.resolveDeepLink("/worker/referrals", actor: worker), .openTab(.workerReferrals))

        // 7. Hộp thư thông báo: vlmb://notifications (guest & worker) and /worker/notifications (worker / deferred for guest)
        let guestNotifPath = PortalRouteGuard.extractDeepLinkPath(
            from: URL(string: "vlmb://notifications")!,
            allowedHost: "hrpartner.vn"
        )
        XCTAssertEqual(PortalRouteGuard.resolveDeepLink(guestNotifPath, actor: nil), .openTab(.jobs))
        let guestNotifExtras = PortalRouteGuard.parseDeepLinkExtras(guestNotifPath)
        XCTAssertTrue(guestNotifExtras.openNotificationsInbox)
        XCTAssertEqual(guestNotifExtras.notificationsTab, .promo)

        XCTAssertEqual(PortalRouteGuard.resolveDeepLink("/worker/notifications", actor: worker), .openTab(.jobs))
        let workerNotifExtras = PortalRouteGuard.parseDeepLinkExtras("/worker/notifications")
        XCTAssertTrue(workerNotifExtras.openNotificationsInbox)
        XCTAssertEqual(workerNotifExtras.notificationsTab, .personal)

        if case .denied(let fallback, _) = PortalRouteGuard.resolveDeepLink("/worker/notifications", actor: nil) {
            XCTAssertEqual(fallback, .login)
        } else {
            XCTFail("Expected guest /worker/notifications to redirect to login")
        }
    }

    // 46. Gói B: Push device sync (launch, token, toggle, province, guest-preserving logout), 2-tab inbox, track-open, read/read-all & cold-start routing
    @MainActor
    func testPushDeviceSyncInboxTwoTabsTrackOpenReadAllAndColdStartRouting() async throws {
        let suiteName = "vlmb_push_test_\(UUID().uuidString)"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        defer { testDefaults.removePersistentDomain(forName: suiteName) }

        let campaignId = "aaaaaaaa-0000-4000-8000-111111111111"
        let notifId1 = "bbbbbbbb-0000-4000-8000-222222222222"
        let notifId2 = "cccccccc-0000-4000-8000-333333333333"

        MockURLProtocol.reset()
        MockURLProtocol.handler = { req in
            let path = req.url?.path ?? ""
            if req.httpMethod == "PUT" && path == "/api/public/jobs/push-devices" {
                return (200, ["Content-Type": "application/json"], Data(#"{"ok":true}"#.utf8))
            }
            if req.httpMethod == "DELETE" && path == "/api/public/jobs/push-devices" {
                return (200, ["Content-Type": "application/json"], Data(#"{"ok":true,"device":{"updated":true,"keep_guest":true}}"#.utf8))
            }
            if req.httpMethod == "GET" && path == "/api/public/jobs/notifications" {
                let body: [String: Any] = [
                    "ok": true,
                    "items": [[
                        "campaign_id": campaignId,
                        "title": "Tuyển gấp 200 công nhân Bắc Ninh",
                        "body": "Thu nhập 12-15 triệu, hỗ trợ ứng lương tuần.",
                        "category": "HOT_JOB",
                        "cta_label": "Xem việc ngay",
                        "deep_link_path": "/viec-lam/cong-ty-bac-ninh",
                        "sent_at": "2026-12-30T10:00:00Z",
                        "unknown_campaign_metric": 123
                    ]],
                    "total": 1,
                    "has_more": false
                ]
                return (200, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: body))
            }
            if req.httpMethod == "POST" && path == "/api/public/jobs/notifications/\(campaignId)/track-open" {
                return (200, ["Content-Type": "application/json"], Data(#"{"ok":true}"#.utf8))
            }
            if req.httpMethod == "GET" && path == "/api/worker/notifications" {
                let body: [String: Any] = [
                    "ok": true,
                    "unread_count": 2,
                    "total": 2,
                    "has_more": false,
                    "items": [
                        [
                            "notification_id": notifId1,
                            "event_type": "WORKDAY_CHECK_OPENED",
                            "title": "Mở check công Tháng 12/2026",
                            "body": "Vui lòng kiểm tra và xác nhận công trước ngày 02/01.",
                            "deep_link_path": "/worker/payroll?tab=check",
                            "read_at": NSNull(),
                            "created_at": "2026-12-30T09:00:00Z",
                            "extra_field": "ignored"
                        ],
                        [
                            "notification_id": notifId2,
                            "event_type": "PAYSLIP_PUBLISHED",
                            "title": "Đã phát hành phiếu lương Tháng 12",
                            "body": "Xem chi tiết thu nhập và thực lĩnh của bạn.",
                            "deep_link_path": "/worker/payroll?tab=payslips",
                            "read_at": NSNull(),
                            "created_at": "2026-12-30T09:30:00Z"
                        ]
                    ]
                ]
                return (200, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: body))
            }
            if req.httpMethod == "POST" && path == "/api/worker/notifications/\(notifId1)/read" {
                return (200, ["Content-Type": "application/json"], Data(#"{"ok":true,"notification_id":"\#(notifId1)","read_at":"2026-12-30T10:00:00Z","unread_count":1}"#.utf8))
            }
            if req.httpMethod == "POST" && path == "/api/worker/notifications/read-all" {
                return (200, ["Content-Type": "application/json"], Data(#"{"ok":true,"marked_count":1,"unread_count":0}"#.utf8))
            }
            return (404, [:], Data())
        }

        let client = makeMockClient(baseUrl: "https://x-ai.click")
        let notifService = NotificationService(httpClient: client)
        let bridge = NoopVlmbPushBridge()
        let deviceStore = InMemoryPushDeviceIdStore(initial: "vlmb-device-test-001")
        let manager = VlmbPushNotificationManager(
            notificationService: notifService,
            defaults: testDefaults,
            deviceIdStore: deviceStore,
            systemBridge: bridge,
            apnsEnvironmentProvider: { "sandbox" }
        )

        // 1. Smart rationale triggers once when .notDetermined
        await manager.refreshAuthorizationStatusAndPromptIfNeeded(triggerRationale: true)
        XCTAssertTrue(manager.shouldShowPermissionRationale)
        await manager.confirmPermissionRationaleAndRequestAuthorization()
        XCTAssertFalse(manager.shouldShowPermissionRationale)
        XCTAssertEqual(bridge.requestAuthCallCount, 1)
        XCTAssertEqual(bridge.registerRemoteCallCount, 1)

        // 2. APNs token registration -> PUT /api/public/jobs/push-devices (32-byte / 64-char hex APNs token)
        let fakeToken = Data((0..<32).map { UInt8($0) })
        let expectedTokenHex = NotificationContract.encodeDeviceTokenHex(fakeToken)
        XCTAssertEqual(expectedTokenHex.count, 64)
        manager.didRegisterForRemoteNotifications(deviceToken: fakeToken)
        try await Task.sleep(nanoseconds: 120_000_000)

        let putReqs1 = MockURLProtocol.capturedRequests.filter {
            $0.method == "PUT" && $0.url.path == "/api/public/jobs/push-devices"
        }
        XCTAssertGreaterThanOrEqual(putReqs1.count, 1)
        let firstPutBody = try XCTUnwrap(putReqs1.first?.bodyData.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        XCTAssertEqual(firstPutBody["platform"] as? String, "ios_apns")
        XCTAssertEqual(firstPutBody["device_id"] as? String, "vlmb-device-test-001")
        XCTAssertEqual(firstPutBody["push_token"] as? String, expectedTokenHex)
        XCTAssertEqual(firstPutBody["apns_environment"] as? String, "sandbox")
        XCTAssertEqual(firstPutBody["opt_in_promo"] as? Bool, true)
        XCTAssertEqual(firstPutBody["opt_in_personal"] as? Bool, true)

        // 3. Toggle & province filter sync (uppercased province_code)
        await manager.updatePreferences(optInPromo: false, optInPersonal: true)
        await manager.updatePreferredProvince(code: "bac_ninh")
        let latestPut = try XCTUnwrap(
            MockURLProtocol.capturedRequests.last(where: { $0.method == "PUT" && $0.url.path == "/api/public/jobs/push-devices" })
        )
        let latestPutBody = try XCTUnwrap(latestPut.bodyData.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        XCTAssertEqual(latestPutBody["opt_in_promo"] as? Bool, false)
        XCTAssertEqual(latestPutBody["opt_in_personal"] as? Bool, true)
        XCTAssertEqual(latestPutBody["preferred_province_code"] as? String, "BAC_NINH")

        // 4. 2-tab Inbox load, badge update, mark-read, mark-all-read
        let inboxVm = NotificationInboxViewModel(notificationService: notifService, pushManager: manager)
        await inboxVm.loadPublicNotifications()
        XCTAssertEqual(inboxVm.publicItems.count, 1)
        XCTAssertEqual(inboxVm.publicItems[0].campaignId, campaignId)

        await inboxVm.loadPersonalNotifications(isWorker: true)
        XCTAssertEqual(inboxVm.personalItems.count, 2)
        XCTAssertEqual(inboxVm.unreadCount, 2)
        XCTAssertEqual(bridge.lastBadgeCount, 2)

        await inboxVm.markRead(item: inboxVm.personalItems[0])
        XCTAssertEqual(inboxVm.unreadCount, 1)
        XCTAssertEqual(bridge.lastBadgeCount, 1)
        XCTAssertTrue(MockURLProtocol.capturedRequests.contains(where: {
            $0.method == "POST" && $0.url.path == "/api/worker/notifications/\(notifId1)/read"
        }))

        await inboxVm.markAllRead()
        XCTAssertEqual(inboxVm.unreadCount, 0)
        XCTAssertEqual(bridge.lastBadgeCount, 0)
        XCTAssertTrue(MockURLProtocol.capturedRequests.contains(where: {
            $0.method == "POST" && $0.url.path == "/api/worker/notifications/read-all"
        }))

        // 5. Cold-start / warm-start push tap routing + track-open
        manager.handleNotificationTap(userInfo: [
            "aps": ["alert": ["title": "Việc hot Bắc Ninh", "body": "Lương 15 triệu"]],
            "deep_link_path": "/viec-lam/cong-ty-bac-ninh",
            "campaign_id": campaignId
        ])
        let pendingAction = manager.consumePendingRouteAction()
        XCTAssertEqual(pendingAction?.deepLinkPath, "/viec-lam/cong-ty-bac-ninh")
        XCTAssertEqual(pendingAction?.campaignId, campaignId)
        try await Task.sleep(nanoseconds: 120_000_000)
        let trackOpenReq = try XCTUnwrap(MockURLProtocol.capturedRequests.first(where: {
            $0.method == "POST" && $0.url.path == "/api/public/jobs/notifications/\(campaignId)/track-open"
        }))
        let trackOpenBody = try XCTUnwrap(trackOpenReq.bodyData.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        XCTAssertEqual(trackOpenBody["device_id"] as? String, "vlmb-device-test-001")

        // 6. Logout clears badge/unread to 0, calls DELETE keep_guest=true, and refreshes guest registration via PUT
        let putCountBeforeLogout = MockURLProtocol.capturedRequests.filter {
            $0.method == "PUT" && $0.url.path == "/api/public/jobs/push-devices"
        }.count
        await manager.handleLogoutKeepingGuestRegistration()
        XCTAssertEqual(manager.unreadCount, 0)
        XCTAssertEqual(bridge.lastBadgeCount, 0)
        let deleteReq = try XCTUnwrap(MockURLProtocol.capturedRequests.last(where: {
            $0.method == "DELETE" && $0.url.path == "/api/public/jobs/push-devices"
        }))
        let deleteQuery = URLComponents(url: deleteReq.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(deleteQuery.first(where: { $0.name == "keep_guest" })?.value, "true")
        let putCountAfterLogout = MockURLProtocol.capturedRequests.filter {
            $0.method == "PUT" && $0.url.path == "/api/public/jobs/push-devices"
        }.count
        XCTAssertEqual(putCountAfterLogout, putCountBeforeLogout + 1)
    }

    // 47. Worker login supports 12-digit CCCD, Mã NLĐ (lowercased), and custom UID username while rejecting spaces/diacritics
    func testWorkerLoginSupportsCccdEmployeeCodeAndCustomUidUsername() async throws {
        // Contract validation unit checks
        XCTAssertEqual(PortalAuthContract.normalizeWorkerIdentifier("  036198001234  "), "036198001234")
        XCTAssertEqual(PortalAuthContract.normalizeWorkerIdentifier("  HRP-2026-005362  "), "hrp-2026-005362")
        XCTAssertEqual(PortalAuthContract.normalizeWorkerIdentifier("an.nguyen"), "an.nguyen")
        XCTAssertEqual(PortalAuthContract.normalizeWorkerIdentifier("An.Nguyen_01"), "an.nguyen_01")

        XCTAssertNil(PortalAuthContract.normalizeWorkerIdentifier(""))
        XCTAssertNil(PortalAuthContract.normalizeWorkerIdentifier("   "))
        XCTAssertNil(PortalAuthContract.normalizeWorkerIdentifier("an nguyen"))
        XCTAssertNil(PortalAuthContract.normalizeWorkerIdentifier("0361 9800 1234"))
        XCTAssertNil(PortalAuthContract.normalizeWorkerIdentifier("nguyễn.an"))
        XCTAssertNil(PortalAuthContract.normalizeWorkerIdentifier("đức.trần"))
        XCTAssertNil(PortalAuthContract.normalizeWorkerIdentifier("an@nguyen"))
        XCTAssertNil(PortalAuthContract.normalizeWorkerIdentifier(".an.nguyen"))
        XCTAssertNil(PortalAuthContract.normalizeWorkerIdentifier("ab"))
        XCTAssertNil(PortalAuthContract.normalizeWorkerIdentifier(String(repeating: "a", count: 49)))

        MockURLProtocol.handler = { _ in
            let body: [String: Any] = [
                "ok": true,
                "actor": [
                    "app_user_id": "22222222-2222-4222-8222-222222222222",
                    "display_name": "Nguyễn Văn An",
                    "worker_account": [
                        "cccd_masked": "********1234",
                        "cccd_last4": "1234",
                        "account_state": "ACTIVE",
                        "must_change_password": false,
                        "verified_episode_count": 1
                    ]
                ]
            ]
            return (200, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: body))
        }

        // 1. Mã NLĐ (uppercase input normalized to lowercase before POST /api/auth/login)
        let client1 = makeMockClient(baseUrl: "https://x-ai.click")
        let auth1 = PortalAuthService(httpClient: client1)
        let empActor = try await auth1.loginWorker(rawIdentifier: "  HRP-2026-005362  ", password: "Password123")
        XCTAssertTrue(empActor.isWorker)
        XCTAssertEqual(empActor.workerAccount?.cccdDisplay, "********1234", "Employee code login must not overwrite cccdPlain")
        let empReq = try XCTUnwrap(MockURLProtocol.capturedRequests.last)
        let empBody = try XCTUnwrap(empReq.bodyData.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        XCTAssertEqual(empBody["email"] as? String, "hrp-2026-005362")
        XCTAssertEqual(empBody["login_mode"] as? String, "worker")

        // 2. Custom UID username (an.nguyen)
        let client2 = makeMockClient(baseUrl: "https://x-ai.click")
        let auth2 = PortalAuthService(httpClient: client2)
        let uidActor = try await auth2.loginWorker(rawIdentifier: "an.nguyen", password: "Password123")
        XCTAssertTrue(uidActor.isWorker)
        XCTAssertEqual(uidActor.workerAccount?.cccdDisplay, "********1234", "Username login must not overwrite cccdPlain")
        let uidReq = try XCTUnwrap(MockURLProtocol.capturedRequests.last)
        let uidBody = try XCTUnwrap(uidReq.bodyData.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        XCTAssertEqual(uidBody["email"] as? String, "an.nguyen")
        XCTAssertEqual(uidBody["login_mode"] as? String, "worker")

        // 3. Reject spaces and Vietnamese diacritics client-side without hitting network
        let requestCountBeforeInvalid = MockURLProtocol.capturedRequests.count
        for invalidInput in ["an nguyen", "nguyễn.an", "0361 9800 1234", "ăn_nguyễn"] {
            do {
                _ = try await auth2.loginWorker(rawIdentifier: invalidInput, password: "Password123")
                XCTFail("Expected invalid worker identifier error for '\(invalidInput)'")
            } catch let err as PortalApiError {
                XCTAssertEqual(err.statusCode, 400)
                XCTAssertEqual(err.message, PortalAuthContract.workerIdentifierErrorMessage)
            }
        }
        XCTAssertEqual(MockURLProtocol.capturedRequests.count, requestCountBeforeInvalid)
    }

    // 48. Worker self-registration: with & without CCCD, omits blank cccd, sets session cookie, nullable cccdMasked/cccdLast4
    func testWorkerSelfRegistrationWithAndWithoutCccd() async throws {
        var callIndex = 0
        MockURLProtocol.handler = { _ in
            callIndex += 1
            if callIndex == 1 {
                let body: [String: Any] = [
                    "ok": true,
                    "worker_account_id": "wa-self-001",
                    "worker_code": "NLD-2027-0001",
                    "login_username": "an.self01",
                    "registration_phone": "0912345678",
                    "referral_code": "GT-ABCD1234",
                    "account_origin": "SELF_REGISTERED",
                    "cccd_masked": NSNull(),
                    "cccd_last4": NSNull(),
                    "actor": [
                        "app_user_id": "u-self-001",
                        "display_name": "Nguyễn Văn An",
                        "worker_account": [
                            "cccd_masked": NSNull(),
                            "cccd_last4": NSNull(),
                            "account_state": "ACTIVE",
                            "must_change_password": false,
                            "verified_episode_count": 0,
                            "login_username": "an.self01",
                            "account_origin": "SELF_REGISTERED",
                            "registration_phone": "0912345678",
                            "referral_code": "GT-ABCD1234"
                        ]
                    ]
                ]
                return (
                    201,
                    [
                        "Content-Type": "application/json",
                        "Set-Cookie": "sb-session=self-reg-tok; Path=/; HttpOnly; Secure"
                    ],
                    try JSONSerialization.data(withJSONObject: body)
                )
            }
            let body: [String: Any] = [
                "ok": true,
                "worker_account_id": "wa-self-002",
                "worker_code": "NLD-2027-0002",
                "login_username": "binh.self02",
                "registration_phone": "0987654321",
                "referral_code": "GT-EFGH5678",
                "account_origin": "SELF_REGISTERED",
                "cccd_masked": "********2345",
                "cccd_last4": "2345",
                "actor": [
                    "app_user_id": "u-self-002",
                    "display_name": "Trần Văn Bình",
                    "worker_account": [
                        "cccd_masked": "********2345",
                        "cccd_last4": "2345",
                        "account_state": "ACTIVE",
                        "must_change_password": false,
                        "verified_episode_count": 0
                    ]
                ]
            ]
            return (201, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: body))
        }

        let cookieStore = HostScopedCookieStore(backing: InMemoryKeychainBacking())
        let client = makeMockClient(baseUrl: "https://x-ai.click", cookieStore: cookieStore)
        let auth = PortalAuthService(httpClient: client)

        // 1. Without CCCD (blank whitespace must be omitted from JSON body)
        let regNoCccd = try await auth.registerWorker(
            displayName: "  Nguyễn Văn An  ",
            phone: "+84 912-345-678",
            username: "An.Self01",
            password: "Password123!",
            cccd: "   "
        )
        let req1 = try XCTUnwrap(MockURLProtocol.capturedRequests.first)
        XCTAssertEqual(req1.method, "POST")
        XCTAssertEqual(req1.url.path, "/api/public/worker-register")
        let body1 = try XCTUnwrap(req1.bodyData.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        XCTAssertEqual(body1["display_name"] as? String, "Nguyễn Văn An")
        XCTAssertEqual(body1["phone"] as? String, "0912345678")
        XCTAssertEqual(body1["username"] as? String, "an.self01")
        XCTAssertEqual(body1["password"] as? String, "Password123!")
        XCTAssertNil(body1["cccd"], "Blank CCCD must be omitted from registration JSON payload")

        XCTAssertEqual(regNoCccd.workerAccountId, "wa-self-001")
        XCTAssertEqual(regNoCccd.workerCode, "NLD-2027-0001")
        XCTAssertEqual(regNoCccd.loginUsername, "an.self01")
        XCTAssertEqual(regNoCccd.registrationPhone, "0912345678")
        XCTAssertEqual(regNoCccd.referralCode, "GT-ABCD1234")
        XCTAssertEqual(regNoCccd.accountOrigin, "SELF_REGISTERED")
        XCTAssertNil(regNoCccd.cccdMasked)
        XCTAssertNil(regNoCccd.cccdLast4)
        XCTAssertNil(regNoCccd.actor.workerAccount?.cccdMasked)
        XCTAssertNil(regNoCccd.actor.workerAccount?.cccdLast4)
        XCTAssertEqual(regNoCccd.actor.workerAccount?.cccdDisplay, "Chưa cập nhật")
        XCTAssertEqual(regNoCccd.actor.workerAccount?.loginUsername, "an.self01")
        XCTAssertEqual(regNoCccd.actor.workerAccount?.accountOrigin, "SELF_REGISTERED")
        XCTAssertEqual(regNoCccd.actor.workerAccount?.registrationPhone, "0912345678")
        XCTAssertEqual(regNoCccd.actor.workerAccount?.referralCode, "GT-ABCD1234")
        XCTAssertTrue(cookieStore.cookieNames(forHost: "x-ai.click").contains("sb-session"))

        // 2. With CCCD
        let regWithCccd = try await auth.registerWorker(
            displayName: "Trần Văn Bình",
            phone: "0987654321",
            username: "binh.self02",
            password: "Password123!",
            cccd: "0012-0001-2345"
        )
        let req2 = try XCTUnwrap(MockURLProtocol.capturedRequests.last)
        let body2 = try XCTUnwrap(req2.bodyData.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        XCTAssertEqual(body2["cccd"] as? String, "001200012345")
        XCTAssertEqual(regWithCccd.cccdMasked, "********2345")
        XCTAssertEqual(regWithCccd.cccdLast4, "2345")
        XCTAssertEqual(regWithCccd.actor.workerAccount?.cccdPlain, "001200012345")
        XCTAssertEqual(regWithCccd.actor.workerAccount?.cccdDisplay, "001200012345")
        XCTAssertEqual(regWithCccd.actor.workerAccount?.loginUsername, "binh.self02")
        XCTAssertEqual(regWithCccd.actor.workerAccount?.referralCode, "GT-EFGH5678")
        XCTAssertEqual(regWithCccd.actor.workerAccount?.accountOrigin, "SELF_REGISTERED")
    }

    // 49. Nullable cccdMasked/cccdLast4 decoding via JSONDecoder (decodeIfPresent) and WorkerPortalService.fetchProfile
    func testNullableCccdDecodingViaJSONDecoderAndProfileService() async throws {
        let accountNullJson = Data(#"""
        {
          "cccd_masked": null,
          "cccd_last4": null,
          "account_state": "ACTIVE",
          "must_change_password": false,
          "verified_episode_count": 0,
          "login_username": "khach.tu.dang.ky",
          "account_origin": "SELF_REGISTERED",
          "registration_phone": "0911222333",
          "referral_code": "GT-12345678"
        }
        """#.utf8)
        let decodedAccount = try JSONDecoder().decode(WorkerAccountInfo.self, from: accountNullJson)
        XCTAssertNil(decodedAccount.cccdMasked)
        XCTAssertNil(decodedAccount.cccdLast4)
        XCTAssertEqual(decodedAccount.cccdDisplay, "Chưa cập nhật")
        XCTAssertEqual(decodedAccount.loginUsername, "khach.tu.dang.ky")
        XCTAssertEqual(decodedAccount.accountOrigin, "SELF_REGISTERED")
        XCTAssertEqual(decodedAccount.registrationPhone, "0911222333")
        XCTAssertEqual(decodedAccount.referralCode, "GT-12345678")

        let accountOmittedJson = Data(#"{"account_state":"ACTIVE","must_change_password":false,"verified_episode_count":0}"#.utf8)
        let decodedOmitted = try JSONDecoder().decode(WorkerAccountInfo.self, from: accountOmittedJson)
        XCTAssertNil(decodedOmitted.cccdMasked)
        XCTAssertNil(decodedOmitted.cccdLast4)
        XCTAssertEqual(decodedOmitted.cccdDisplay, "Chưa cập nhật")

        let profileNullJson = Data(#"""
        {
          "worker_account_id": "wa-1",
          "app_user_id": "u-1",
          "display_name": "Lê Thị C",
          "cccd_masked": null,
          "cccd_last4": null,
          "account_state": "ACTIVE",
          "must_change_password": false,
          "verified_episode_count": 0,
          "version": 1,
          "login_username": "le.thi.c",
          "account_origin": "SELF_REGISTERED",
          "registration_phone": "0909888777",
          "referral_code": "GT-99887766"
        }
        """#.utf8)
        let decodedProfile = try JSONDecoder().decode(WorkerPortalProfile.self, from: profileNullJson)
        XCTAssertNil(decodedProfile.cccdMasked)
        XCTAssertNil(decodedProfile.cccdLast4)
        XCTAssertEqual(decodedProfile.cccdDisplay, "Chưa cập nhật")
        XCTAssertEqual(decodedProfile.loginUsername, "le.thi.c")
        XCTAssertEqual(decodedProfile.accountOrigin, "SELF_REGISTERED")
        XCTAssertEqual(decodedProfile.registrationPhone, "0909888777")
        XCTAssertEqual(decodedProfile.referralCode, "GT-99887766")

        MockURLProtocol.handler = { _ in
            let body: [String: Any] = [
                "ok": true,
                "profile": [
                    "worker_account_id": "wa-1",
                    "app_user_id": "u-1",
                    "display_name": "Lê Thị C",
                    "cccd_masked": NSNull(),
                    "cccd_last4": NSNull(),
                    "account_state": "ACTIVE",
                    "must_change_password": false,
                    "verified_episode_count": 0,
                    "version": 1,
                    "login_username": "le.thi.c",
                    "account_origin": "SELF_REGISTERED",
                    "registration_phone": "0909888777",
                    "referral_code": "GT-99887766"
                ]
            ]
            return (200, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: body))
        }
        let service = WorkerPortalService(httpClient: makeMockClient())
        let fetched = try await service.fetchProfile()
        XCTAssertNil(fetched.cccdMasked)
        XCTAssertNil(fetched.cccdLast4)
        XCTAssertEqual(fetched.cccdDisplay, "Chưa cập nhật")
        XCTAssertEqual(fetched.loginUsername, "le.thi.c")
        XCTAssertEqual(fetched.accountOrigin, "SELF_REGISTERED")
        XCTAssertEqual(fetched.registrationPhone, "0909888777")
        XCTAssertEqual(fetched.referralCode, "GT-99887766")
    }

    // 50. Worker login accepts 10-digit VN phone and preserves nil CCCD for self-registered workers
    func testWorkerLoginSupportsTenDigitVietnamPhone() async throws {
        XCTAssertTrue(PortalAuthContract.isWorkerPhone("0912345678"))
        XCTAssertFalse(PortalAuthContract.isWorkerPhone("036198001234"))
        XCTAssertEqual(PortalAuthContract.normalizeWorkerIdentifier("  0912345678  "), "0912345678")
        XCTAssertEqual(PortalAuthContract.normalizeWorkerIdentifier("0351234567"), "0351234567")

        MockURLProtocol.handler = { _ in
            let body: [String: Any] = [
                "ok": true,
                "actor": [
                    "app_user_id": "u-phone-login",
                    "display_name": "Phạm Minh D",
                    "worker_account": [
                        "cccd_masked": NSNull(),
                        "cccd_last4": NSNull(),
                        "account_state": "ACTIVE",
                        "must_change_password": false,
                        "verified_episode_count": 0,
                        "login_username": "minh.d",
                        "account_origin": "SELF_REGISTERED",
                        "registration_phone": "0912345678"
                    ]
                ]
            ]
            return (200, ["Content-Type": "application/json"], try JSONSerialization.data(withJSONObject: body))
        }

        let client = makeMockClient(baseUrl: "https://x-ai.click")
        let auth = PortalAuthService(httpClient: client)
        let actor = try await auth.loginWorker(rawIdentifier: "0912345678", password: "Password123!")

        XCTAssertTrue(actor.isWorker)
        XCTAssertNil(actor.workerAccount?.cccdPlain)
        XCTAssertNil(actor.workerAccount?.cccdMasked)
        XCTAssertEqual(actor.workerAccount?.cccdDisplay, "Chưa cập nhật")
        XCTAssertEqual(actor.workerAccount?.registrationPhone, "0912345678")

        let req = try XCTUnwrap(MockURLProtocol.capturedRequests.first)
        let sentBody = try XCTUnwrap(req.bodyData.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        XCTAssertEqual(sentBody["email"] as? String, "0912345678")
        XCTAssertEqual(sentBody["login_mode"] as? String, "worker")
    }

    // 51. Registration error code mapping & client-side validation
    func testWorkerRegistrationErrorCodeMappingAndClientValidation() async {
        let cases: [(Int, String, String?)] = [
            (409, "WORKER_PHONE_TAKEN", "Số điện thoại"),
            (409, "WORKER_USERNAME_TAKEN", "Username"),
            (409, "WORKER_CCCD_TAKEN", "CCCD"),
            (400, "WORKER_DISPLAY_NAME_INVALID", "Họ và tên"),
            (400, "WORKER_PHONE_INVALID", "Số điện thoại"),
            (400, "WORKER_USERNAME_INVALID", "Username"),
            (400, "WORKER_PASSWORD_WEAK", "Mật khẩu"),
            (400, "WORKER_CCCD_INVALID", "CCCD"),
            (429, "RATE_LIMITED", "60 giây"),
            (503, "REGISTRATION_UNAVAILABLE", "tạm thời gián đoạn")
        ]

        for (status, code, expectedSubstring) in cases {
            let err = PortalApiError.mapHttpError(
                statusCode: status,
                bodyData: Data("{\"code\":\"\(code)\"}".utf8),
                retryAfterHeader: code == "RATE_LIMITED" ? "60" : nil
            )
            XCTAssertEqual(err.statusCode, status)
            XCTAssertEqual(err.backendCode, code)
            XCTAssertFalse(err.message.contains(code), "Error message must not leak raw code \(code)")
            if let expectedSubstring {
                XCTAssertTrue(
                    err.message.localizedCaseInsensitiveContains(expectedSubstring),
                    "Expected '\(expectedSubstring)' in '\(err.message)' for \(code)"
                )
            }
        }

        let rateLimitedNoHeader = PortalApiError.mapHttpError(
            statusCode: 429,
            bodyData: Data(#"{"code":"RATE_LIMITED"}"#.utf8)
        )
        XCTAssertTrue(rateLimitedNoHeader.message.contains("quá nhanh"))

        let auth = PortalAuthService(httpClient: makeMockClient())
        let requestsBefore = MockURLProtocol.capturedRequests.count
        let invalidCalls: [(String, String, String, String, String?, String)] = [
            ("A", "0912345678", "valid.user", "Password123", nil, "WORKER_DISPLAY_NAME_INVALID"),
            ("Nguyễn Văn An", "09123456", "valid.user", "Password123", nil, "WORKER_PHONE_INVALID"),
            ("Nguyễn Văn An", "0912345678", "nguyễn an", "Password123", nil, "WORKER_USERNAME_INVALID"),
            ("Nguyễn Văn An", "0912345678", "valid.user", "12345", nil, "WORKER_PASSWORD_WEAK"),
            ("Nguyễn Văn An", "0912345678", "valid.user", "Password123", "12345", "WORKER_CCCD_INVALID")
        ]

        for (name, phone, user, pass, cccd, expectedCode) in invalidCalls {
            do {
                _ = try await auth.registerWorker(displayName: name, phone: phone, username: user, password: pass, cccd: cccd)
                XCTFail("Expected \(expectedCode)")
            } catch let err as PortalApiError {
                XCTAssertEqual(err.backendCode, expectedCode)
            } catch {
                XCTFail("Unexpected error for \(expectedCode)")
            }
        }
        XCTAssertEqual(MockURLProtocol.capturedRequests.count, requestsBefore, "Invalid registration inputs must fail client-side")
    }
}
