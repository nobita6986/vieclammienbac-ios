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
    var enabled = true
    var status: CLAuthorizationStatus = .authorizedWhenInUse
    var fullAccuracy = true
    var nextResults: [Result<CapturedGpsFix, LocationCaptureIssue>] = []
    var captureCalls = 0

    func isLocationEnabled() -> Bool { enabled }
    func authorizationStatus() -> CLAuthorizationStatus { status }
    func isFullAccuracyAuthorized() -> Bool { fullAccuracy }
    func requestWhenInUseAuthorization() {}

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
        let actor = try await auth.loginWorker(rawCccd: "036198001234", password: "Password123")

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
            [.jobs, .workerPayroll, .workerAttendance, .workerEpisodes, .workerProfile]
        )
        XCTAssertEqual(PortalRouteGuard.defaultLandingTab(worker), .workerAttendance)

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
        XCTAssertEqual(workerPostLogin.tab, .workerAttendance)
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
            locationProvider: MockLocationProvider()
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
            locationProvider: MockLocationProvider()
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
            _ = try await client.postJson("/api/worker/attendance/punch", bodyJson: ["cccd": "036198001234", "latitude": 21.314])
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
        XCTAssertFalse(line.contains("21.314"))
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
            locationProvider: MockLocationProvider()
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
            locationProvider: MockLocationProvider()
        )
        await vm.loadAll(prefetchGps: false)
        XCTAssertNil(vm.contextError)
        XCTAssertNotNil(vm.historyError)
        XCTAssertNotNil(vm.attContext)
        XCTAssertTrue(vm.canPunchIn)
        XCTAssertEqual(vm.selectedEntryId, "e1")
    }
}
