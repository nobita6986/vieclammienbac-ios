import AVFoundation
import CoreLocation
import Foundation
import UIKit

@MainActor
final class WorkerAttendanceViewModel: ObservableObject {
    enum HistoryViewMode: String, Equatable {
        case week
        case month
    }

    enum DayAttendanceMarker: Equatable {
        case completed
        case open
        case attention
    }

    @Published var attContext: WorkerAttendanceContext? = nil
    @Published var selectedEntryId: String? = nil
    @Published var historyItems: [WorkerAttendanceHistoryItem] = []
    @Published var historyPage: Int = 1
    @Published var historyHasMore: Bool = false
    @Published var selectedHistoryDateIso: String? = nil
    @Published var historyViewMode: HistoryViewMode = .week
    @Published var selectedHistoryMonth: String
    @Published var loadingMonthHistory: Bool = false

    @Published var loadingContext: Bool = true
    @Published var loadingMoreHistory: Bool = false
    @Published var contextError: String? = nil
    @Published var historyError: String? = nil
    @Published var contextForbidden: Bool = false

    @Published var punching: Bool = false
    @Published var punchStatusLabel: String = "Đang gửi chấm công…"
    @Published var punchResult: WorkerAttendancePunchResult? = nil
    @Published var punchError: String? = nil
    @Published var pendingRetryPunch: WorkerAttendancePunchRequest? = nil
    @Published var pendingCapturedPhotoBytes: Data? = nil
    @Published var showOpenAppSettingsButton: Bool = false

    @Published var prefetchedGps: CapturedGpsFix? = nil
    @Published var prefetchedGpsFetchedAt: Date? = nil
    @Published var prefetchedGpsLoading: Bool = false
    @Published var prefetchedGpsError: String? = nil
    @Published var prefetchedNeedsAppSettings: Bool = false

    @Published var locationServicesEnabled: Bool = true
    @Published var locationAuthStatus: CLAuthorizationStatus = .notDetermined
    @Published var locationFullAccuracy: Bool = true
    @Published var cameraAuthStatus: AVAuthorizationStatus = .notDetermined

    @Published var showCameraSheet: Bool = false
    @Published var previewPhotoEventId: String? = nil
    @Published var previewPhotoData: Data? = nil
    @Published var previewPhotoImage: UIImage? = nil
    @Published var previewPhotoLoading: Bool = false
    @Published var previewPhotoError: String? = nil
    @Published var previewPhotoExpired: Bool = false

    private(set) var activePunchTask: Task<Void, Never>? = nil
    private var pendingPunchTypeForCapture: String = "CHECK_IN"
    private var pendingEntryIdForCapture: String? = nil
    private var pendingPairedCheckinIdForCapture: String? = nil
    private var hasProactivelyRequestedLocation: Bool = false
    private var hasProactivelyRequestedCamera: Bool = false
    private var awaitingLocationPromptForCamera: Bool = false
    private var isRequestingPermissions: Bool = false

    private let workerService: WorkerPortalService
    private let locationProvider: AttendanceLocationProvider
    private let cameraPermissionProvider: AttendanceCameraPermissionProvider
    private let onSessionExpired: () -> Void
    private let nowProvider: () -> Date
    private let uuidProvider: () -> String

    private static let gpsErrorCodesKeepingPhoto: Set<String> = [
        "WORKER_ATTENDANCE_OUT_OF_RADIUS",
        "WORKER_ATTENDANCE_GPS_STALE",
        "WORKER_ATTENDANCE_GPS_ACCURACY_TOO_POOR",
        "WORKER_ATTENDANCE_GPS_INVALID",
        "WORKER_ATTENDANCE_GPS_FUTURE_TIMESTAMP"
    ]

    init(
        workerService: WorkerPortalService,
        locationProvider: AttendanceLocationProvider = CoreLocationAttendanceProvider(),
        cameraPermissionProvider: AttendanceCameraPermissionProvider = SystemAttendanceCameraPermissionProvider(),
        onSessionExpired: @escaping () -> Void = {},
        nowProvider: @escaping () -> Date = { Date() },
        uuidProvider: @escaping () -> String = { UUID().uuidString.lowercased() }
    ) {
        self.workerService = workerService
        self.locationProvider = locationProvider
        self.cameraPermissionProvider = cameraPermissionProvider
        self.onSessionExpired = onSessionExpired
        self.nowProvider = nowProvider
        self.uuidProvider = uuidProvider
        self.selectedHistoryMonth = String(AttendanceDateUtils.todayIsoVietnam(now: nowProvider()).prefix(7))
        self.locationAuthStatus = locationProvider.authorizationStatus()
        self.locationFullAccuracy = locationProvider.isFullAccuracyAuthorized()
        self.cameraAuthStatus = cameraPermissionProvider.authorizationStatus()

        self.locationProvider.onAuthorizationChanged = { [weak self] in
            Task { @MainActor [weak self] in
                await self?.handleLocationAuthorizationChanged()
            }
        }
    }

    var isLocationAuthorized: Bool {
        locationAuthStatus == .authorizedWhenInUse || locationAuthStatus == .authorizedAlways
    }

    var cameraPermissionRequired: Bool {
        attContext?.photoRequired ?? true
    }

    var locationPermissionNeedsSettings: Bool {
        !locationServicesEnabled
            || locationAuthStatus == .denied
            || locationAuthStatus == .restricted
            || (isLocationAuthorized && !locationFullAccuracy)
    }

    var cameraPermissionNeedsSettings: Bool {
        cameraPermissionRequired && (cameraAuthStatus == .denied || cameraAuthStatus == .restricted)
    }

    var settingsUrlString: String {
        UIApplication.openSettingsURLString
    }

    var permissionRecoveryTitle: String? {
        if !locationServicesEnabled {
            return "Vị trí trên điện thoại đang tắt"
        }
        let locDenied = locationAuthStatus == .denied || locationAuthStatus == .restricted
        if locDenied && cameraPermissionNeedsSettings {
            return "Chưa cấp quyền Vị trí GPS và Camera"
        }
        if locDenied {
            return "Chưa cấp quyền Vị trí GPS"
        }
        if isLocationAuthorized && !locationFullAccuracy {
            return "Cần bật Vị trí chính xác"
        }
        if cameraPermissionNeedsSettings {
            return "Chưa cấp quyền Camera"
        }
        if locationAuthStatus == .notDetermined {
            return "Cần quyền Vị trí GPS"
        }
        if cameraPermissionRequired && cameraAuthStatus == .notDetermined {
            return "Cần quyền Camera"
        }
        return nil
    }

    var permissionRecoveryMessage: String? {
        if !locationServicesEnabled {
            return "Bật Dịch vụ định vị (GPS) trên iPhone rồi quay lại để chấm công đúng địa điểm."
        }
        let locDenied = locationAuthStatus == .denied || locationAuthStatus == .restricted
        if locDenied && cameraPermissionNeedsSettings {
            return "Mở Cài đặt để cho phép dùng Vị trí chính xác và Camera khi chấm công."
        }
        if locDenied {
            return "Mở Cài đặt để cho phép ứng dụng dùng Vị trí chính xác khi chấm công."
        }
        if isLocationAuthorized && !locationFullAccuracy {
            return "Mở Cài đặt > Vị trí và bật \"Vị trí chính xác\" để chấm công đúng bán kính."
        }
        if cameraPermissionNeedsSettings {
            return "Mở Cài đặt để cho phép ứng dụng dùng Camera chụp ảnh xác thực chấm công."
        }
        if locationAuthStatus == .notDetermined {
            return "Cho phép ứng dụng dùng vị trí GPS chính xác để xác thực địa điểm chấm công."
        }
        if cameraPermissionRequired && cameraAuthStatus == .notDetermined {
            return "Cho phép ứng dụng dùng Camera để chụp ảnh xác thực khi chấm công."
        }
        return nil
    }

    var showPermissionSettingsButton: Bool {
        locationPermissionNeedsSettings || cameraPermissionNeedsSettings
    }

    var showPermissionGrantButton: Bool {
        if showPermissionSettingsButton { return false }
        return (locationServicesEnabled && locationAuthStatus == .notDetermined)
            || (cameraPermissionRequired && cameraAuthStatus == .notDetermined)
    }

    var canPunchOut: Bool {
        attContext?.openShift?.checkoutAllowed == true
    }

    var canPunchIn: Bool {
        guard let ctx = attContext, ctx.openShift == nil else { return false }
        return selectedEntryId != nil && !ctx.eligibleEpisodes.isEmpty
    }

    var blockedReasonLabel: String? {
        if canPunchOut || canPunchIn { return nil }
        if let open = attContext?.openShift, !open.checkoutAllowed {
            return "Không thể chấm công do đã đổi dự án"
        }
        return "Chưa có đợt làm việc hợp lệ"
    }

    var historyMarkedDates: Set<String> {
        Set(historyItems.compactMap { AttendanceDateUtils.isoDateVietnam(fromTimestamp: $0.recordedAt) })
    }

    var historyDayMarkers: [String: DayAttendanceMarker] {
        var result: [String: DayAttendanceMarker] = [:]
        for item in historyItems {
            guard let iso = AttendanceDateUtils.isoDateVietnam(fromTimestamp: item.recordedAt) else { continue }
            let status = item.status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let nextMarker: DayAttendanceMarker
            if status == "COMPLETED" {
                nextMarker = .completed
            } else if status == "OPEN" {
                nextMarker = .open
            } else {
                nextMarker = .attention
            }

            switch (result[iso], nextMarker) {
            case (_, .attention), (.attention, _):
                result[iso] = .attention
            case (_, .open), (.open, _):
                result[iso] = .open
            default:
                result[iso] = .completed
            }
        }
        return result
    }

    var selectedMonthItems: [WorkerAttendanceHistoryItem] {
        historyItems.filter {
            guard let iso = AttendanceDateUtils.isoDateVietnam(fromTimestamp: $0.recordedAt) else { return false }
            return iso.hasPrefix(selectedHistoryMonth)
        }
    }

    var selectedMonthDistinctDaysCount: Int {
        Set(selectedMonthItems.compactMap { AttendanceDateUtils.isoDateVietnam(fromTimestamp: $0.recordedAt) }).count
    }

    var selectedMonthCompletedCount: Int {
        selectedMonthItems.filter {
            $0.status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "COMPLETED"
        }.count
    }

    var selectedMonthIncompleteCount: Int {
        selectedMonthItems.filter {
            let status = $0.status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            return status != "COMPLETED" && status != "OPEN"
        }.count
    }

    var displayedHistoryItems: [WorkerAttendanceHistoryItem] {
        if let sel = selectedHistoryDateIso?.nilIfEmpty {
            return historyItems.filter {
                AttendanceDateUtils.isoDateVietnam(fromTimestamp: $0.recordedAt) == sel
            }
        }
        if historyViewMode == .month {
            return selectedMonthItems
        }
        return historyItems
    }

    func loadAll(prefetchGps: Bool = true) async {
        loadingContext = true
        contextError = nil
        historyError = nil
        contextForbidden = false
        do {
            async let ctxReq = workerService.fetchAttendanceContext()
            async let histOutcome: Result<WorkerAttendanceHistoryPage, Error> = {
                do {
                    return .success(try await workerService.fetchAttendanceHistory(page: 1))
                } catch {
                    return .failure(error)
                }
            }()

            let ctx = try await ctxReq
            let histResult = await histOutcome

            attContext = ctx
            if selectedEntryId == nil || !ctx.eligibleEpisodes.contains(where: { $0.entryId == selectedEntryId }) {
                selectedEntryId = ctx.openShift?.entryId ?? ctx.eligibleEpisodes.first?.entryId
            }

            switch histResult {
            case .success(let hist):
                historyItems = hist.items
                historyHasMore = hist.hasMore
                historyPage = 1
                historyError = nil
            case .failure(let err):
                if err is CancellationError {
                    break
                }
                if let apiErr = err as? PortalApiError {
                    if apiErr.isSessionExpired {
                        loadingContext = false
                        onSessionExpired()
                        return
                    }
                    historyError = apiErr.message
                } else {
                    historyError = "Không tải được lịch sử chấm công. Vui lòng thử lại."
                }
            }

            loadingContext = false
            if historyViewMode == .month, historyError == nil {
                await ensureMonthLoaded(selectedHistoryMonth)
            }
            await refreshPermissionSnapshotsAndRequestIfNeeded(proactive: prefetchGps)
            if prefetchGps {
                await refreshPrefetchedGps()
            }
        } catch is CancellationError {
            loadingContext = false
        } catch let err as PortalApiError {
            loadingContext = false
            if err.isSessionExpired {
                onSessionExpired()
                return
            }
            contextForbidden = err.isForbidden
            contextError = err.message
        } catch {
            loadingContext = false
            contextError = "Không thể tải dữ liệu chấm công. Vui lòng thử lại."
        }
    }

    func refreshPermissionSnapshotsAndRequestIfNeeded(proactive: Bool) async {
        locationServicesEnabled = await locationProvider.isLocationEnabledAsync()
        locationAuthStatus = locationProvider.authorizationStatus()
        locationFullAccuracy = locationProvider.isFullAccuracyAuthorized()
        cameraAuthStatus = cameraPermissionProvider.authorizationStatus()

        guard proactive, !isRequestingPermissions else { return }

        if locationServicesEnabled && locationAuthStatus == .notDetermined && !hasProactivelyRequestedLocation {
            hasProactivelyRequestedLocation = true
            awaitingLocationPromptForCamera = cameraPermissionRequired
            locationProvider.requestWhenInUseAuthorization()
            return
        }

        if cameraPermissionRequired && cameraAuthStatus == .notDetermined && !hasProactivelyRequestedCamera {
            hasProactivelyRequestedCamera = true
            isRequestingPermissions = true
            let _ = await cameraPermissionProvider.requestAccess()
            cameraAuthStatus = cameraPermissionProvider.authorizationStatus()
            isRequestingPermissions = false
        }
    }

    func requestMissingPermissionsFromUser() async {
        locationServicesEnabled = await locationProvider.isLocationEnabledAsync()
        locationAuthStatus = locationProvider.authorizationStatus()
        locationFullAccuracy = locationProvider.isFullAccuracyAuthorized()
        cameraAuthStatus = cameraPermissionProvider.authorizationStatus()

        if locationServicesEnabled && locationAuthStatus == .notDetermined {
            hasProactivelyRequestedLocation = true
            awaitingLocationPromptForCamera = cameraPermissionRequired
            locationProvider.requestWhenInUseAuthorization()
            return
        }

        if cameraPermissionRequired && cameraAuthStatus == .notDetermined {
            hasProactivelyRequestedCamera = true
            isRequestingPermissions = true
            let _ = await cameraPermissionProvider.requestAccess()
            cameraAuthStatus = cameraPermissionProvider.authorizationStatus()
            isRequestingPermissions = false
        }
    }

    func handleLocationAuthorizationChanged() async {
        locationServicesEnabled = await locationProvider.isLocationEnabledAsync()
        locationAuthStatus = locationProvider.authorizationStatus()
        locationFullAccuracy = locationProvider.isFullAccuracyAuthorized()
        cameraAuthStatus = cameraPermissionProvider.authorizationStatus()

        guard locationAuthStatus != .notDetermined else { return }

        if awaitingLocationPromptForCamera {
            awaitingLocationPromptForCamera = false
            if cameraPermissionRequired && cameraAuthStatus == .notDetermined && !hasProactivelyRequestedCamera {
                hasProactivelyRequestedCamera = true
                isRequestingPermissions = true
                let _ = await cameraPermissionProvider.requestAccess()
                cameraAuthStatus = cameraPermissionProvider.authorizationStatus()
                isRequestingPermissions = false
            }
        }

        if locationServicesEnabled && isLocationAuthorized && locationFullAccuracy {
            prefetchedNeedsAppSettings = false
            if attContext != nil && !prefetchedGpsLoading {
                await refreshPrefetchedGps()
            }
        }
    }

    func refreshOnForeground() async {
        await refreshPermissionSnapshotsAndRequestIfNeeded(proactive: false)
        if locationServicesEnabled && isLocationAuthorized && locationFullAccuracy && !cameraPermissionNeedsSettings {
            showOpenAppSettingsButton = false
            prefetchedNeedsAppSettings = false
        }
        if !loadingContext && (contextError != nil || historyError != nil) {
            await loadAll()
            return
        }
        if locationServicesEnabled && isLocationAuthorized && locationFullAccuracy && attContext != nil && !prefetchedGpsLoading {
            await refreshPrefetchedGps()
        }
    }

    func refreshPrefetchedGps() async {
        guard let ctx = attContext else { return }
        prefetchedNeedsAppSettings = false
        let servicesEnabled = await locationProvider.isLocationEnabledAsync()
        locationServicesEnabled = servicesEnabled
        locationAuthStatus = locationProvider.authorizationStatus()
        locationFullAccuracy = locationProvider.isFullAccuracyAuthorized()

        guard servicesEnabled else {
            prefetchedGps = nil
            prefetchedGpsError = "Bật vị trí trên điện thoại rồi thử lại."
            prefetchedNeedsAppSettings = true
            return
        }

        let auth = locationAuthStatus
        if auth == .notDetermined {
            prefetchedGps = nil
            prefetchedGpsError = "Cho phép dùng vị trí chính xác để chấm công."
            return
        }
        if auth == .denied || auth == .restricted {
            prefetchedGps = nil
            prefetchedGpsError = "Cho phép dùng vị trí chính xác để chấm công."
            prefetchedNeedsAppSettings = true
            return
        }
        if !locationFullAccuracy {
            prefetchedGps = nil
            prefetchedGpsError = "Cho phép dùng vị trí chính xác để chấm công."
            prefetchedNeedsAppSettings = true
            return
        }

        prefetchedGpsLoading = true
        prefetchedGpsError = nil
        let result = await locationProvider.captureFreshFix(
            maxGpsAgeSeconds: ctx.gpsPolicy.maxGpsAgeSeconds,
            maxAccuracyMeters: ctx.gpsPolicy.maxAccuracyMeters
        )
        prefetchedGpsLoading = false

        switch result {
        case .success(let fix):
            if fix.accuracyMeters > Double(ctx.gpsPolicy.maxAccuracyMeters) {
                prefetchedGps = nil
                prefetchedGpsError = "Vị trí chưa đủ rõ. Ra chỗ thoáng rồi thử lại."
            } else {
                prefetchedGps = fix
                prefetchedGpsFetchedAt = nowProvider()
                prefetchedGpsError = nil
            }
        case .failure(let issue):
            prefetchedGps = nil
            switch issue {
            case .servicesDisabled:
                prefetchedGpsError = "Bật vị trí trên điện thoại rồi thử lại."
                prefetchedNeedsAppSettings = true
            case .permissionNotGranted, .fullAccuracyRequired:
                prefetchedGpsError = "Cho phép dùng vị trí chính xác để chấm công."
                prefetchedNeedsAppSettings = true
            case .poorAccuracy, .unavailable:
                prefetchedGpsError = "Chưa lấy được vị trí. Ra chỗ thoáng rồi thử lại."
            }
        }
    }

    func requestLocationPermission() {
        locationProvider.requestWhenInUseAuthorization()
    }

    func beginPunchFlow(directPhotoForTest: Data? = nil) {
        guard !punching else { return }
        guard let ctx = attContext else { return }

        let punchType: String
        let entryId: String?
        let pairedId: String?

        if let openShift = ctx.openShift, openShift.checkoutAllowed {
            punchType = "CHECK_OUT"
            entryId = openShift.entryId
            pairedId = openShift.eventId
        } else if canPunchIn {
            punchType = "CHECK_IN"
            entryId = selectedEntryId
            pairedId = nil
        } else {
            return
        }

        HapticsManager.lightImpact()
        pendingPunchTypeForCapture = punchType
        pendingEntryIdForCapture = entryId
        pendingPairedCheckinIdForCapture = pairedId
        pendingRetryPunch = nil
        pendingCapturedPhotoBytes = nil
        showOpenAppSettingsButton = false
        punchError = nil
        punchResult = nil

        guard locationServicesEnabled else {
            showOpenAppSettingsButton = true
            punchError = "Bật vị trí trên điện thoại rồi thử lại."
            HapticsManager.warning()
            return
        }

        let auth = locationProvider.authorizationStatus()
        if auth == .notDetermined {
            locationProvider.requestWhenInUseAuthorization()
            punchError = "Cho phép dùng vị trí chính xác để chấm công."
            return
        }
        if auth == .denied || auth == .restricted || !locationProvider.isFullAccuracyAuthorized() {
            showOpenAppSettingsButton = true
            punchError = "Cho phép dùng vị trí chính xác trong Cài đặt ứng dụng rồi thử lại."
            HapticsManager.warning()
            return
        }

        if !ctx.photoRequired {
            activePunchTask = Task {
                await executePunch(
                    punchType: punchType,
                    entryId: entryId,
                    pairedCheckinId: pairedId,
                    photoBytes: nil,
                    forceFreshGps: false
                )
            }
        } else if let directPhotoForTest {
            activePunchTask = Task {
                await executePunch(
                    punchType: punchType,
                    entryId: entryId,
                    pairedCheckinId: pairedId,
                    photoBytes: directPhotoForTest,
                    forceFreshGps: false
                )
            }
        } else {
            let camStatus = cameraPermissionProvider.authorizationStatus()
            cameraAuthStatus = camStatus
            switch camStatus {
            case .authorized:
                showCameraSheet = true
            case .notDetermined:
                activePunchTask = Task {
                    let granted = await cameraPermissionProvider.requestAccess()
                    cameraAuthStatus = cameraPermissionProvider.authorizationStatus()
                    if granted {
                        showCameraSheet = true
                    } else {
                        showOpenAppSettingsButton = true
                        punchError = "Cho phép dùng Camera trong Cài đặt ứng dụng để chụp ảnh chấm công."
                        HapticsManager.warning()
                    }
                }
            case .denied, .restricted:
                showOpenAppSettingsButton = true
                punchError = "Cho phép dùng Camera trong Cài đặt ứng dụng để chụp ảnh chấm công."
                HapticsManager.warning()
            @unknown default:
                showOpenAppSettingsButton = true
                punchError = "Không thể mở Camera. Vui lòng kiểm tra Cài đặt ứng dụng."
                HapticsManager.warning()
            }
        }
    }

    func handleCapturedImage(_ image: UIImage) {
        showCameraSheet = false
        punching = true
        punchStatusLabel = "Đang chuẩn bị ảnh…"
        punchError = nil
        punchResult = nil

        Task {
            do {
                let bytes = try AttendancePhotoPreparer.prepareJpegData(from: image)
                await executePunch(
                    punchType: pendingPunchTypeForCapture,
                    entryId: pendingEntryIdForCapture,
                    pairedCheckinId: pendingPairedCheckinIdForCapture,
                    photoBytes: bytes,
                    forceFreshGps: false
                )
            } catch {
                punching = false
                punchError = error.localizedDescription
                HapticsManager.error()
            }
        }
    }

    func handleCameraCancelled() {
        showCameraSheet = false
        punchError = "Đã hủy chụp ảnh chấm công."
        HapticsManager.warning()
    }

    func retrySameRequest() {
        guard !punching, let pending = pendingRetryPunch else { return }
        punching = true
        punchStatusLabel = "Đang gửi chấm công…"
        punchError = nil
        showOpenAppSettingsButton = false
        activePunchTask = Task {
            defer { punching = false }
            await submitPunchRequest(pending, preservedPhotoBytes: pending.photoJpegBytes)
        }
    }

    func retryFreshGpsWithKeptPhoto() {
        guard !punching, let keptPhoto = pendingCapturedPhotoBytes else { return }
        activePunchTask = Task {
            await executePunch(
                punchType: pendingPunchTypeForCapture,
                entryId: pendingEntryIdForCapture,
                pairedCheckinId: pendingPairedCheckinIdForCapture,
                photoBytes: keptPhoto,
                forceFreshGps: true
            )
        }
    }

    func loadMoreHistory() async {
        guard !loadingMoreHistory, historyHasMore else { return }
        loadingMoreHistory = true
        defer { loadingMoreHistory = false }
        do {
            let next = try await workerService.fetchAttendanceHistory(page: historyPage + 1)
            var merged = historyItems
            let existing = Set(merged.map(\.eventId))
            for item in next.items where !existing.contains(item.eventId) {
                merged.append(item)
            }
            historyItems = merged
            historyHasMore = next.hasMore
            historyPage += 1
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            if err.isSessionExpired { onSessionExpired() }
        } catch {
            // Keep existing items on transient failure
        }
    }

    func switchHistoryViewMode(_ mode: HistoryViewMode) async {
        historyViewMode = mode
        guard mode == .month else { return }
        if let sel = selectedHistoryDateIso, !sel.hasPrefix(selectedHistoryMonth) {
            selectedHistoryDateIso = nil
        }
        await ensureMonthLoaded(selectedHistoryMonth)
    }

    func shiftHistoryMonth(delta: Int, todayIso: String? = nil) async {
        let currentMonth = String((todayIso ?? AttendanceDateUtils.todayIsoVietnam(now: nowProvider())).prefix(7))
        let shifted = AttendanceDateUtils.shiftYearMonth(selectedHistoryMonth, delta: delta)
        let target = min(shifted, currentMonth)
        guard target != selectedHistoryMonth else { return }
        selectedHistoryMonth = target
        selectedHistoryDateIso = nil
        await ensureMonthLoaded(target)
    }

    func ensureMonthLoaded(_ yearMonth: String, maxPages: Int = 8) async {
        guard !loadingMonthHistory else { return }
        loadingMonthHistory = true
        defer { loadingMonthHistory = false }

        var pagesFetched = 0
        while historyHasMore && pagesFetched < maxPages {
            if let oldestRecorded = historyItems.last?.recordedAt,
               let oldestIso = AttendanceDateUtils.isoDateVietnam(fromTimestamp: oldestRecorded),
               String(oldestIso.prefix(7)) < yearMonth {
                break
            }
            do {
                let next = try await workerService.fetchAttendanceHistory(page: historyPage + 1)
                var merged = historyItems
                let existing = Set(merged.map(\.eventId))
                for item in next.items where !existing.contains(item.eventId) {
                    merged.append(item)
                }
                historyItems = merged
                historyHasMore = next.hasMore && !next.items.isEmpty
                historyPage += 1
                pagesFetched += 1
            } catch is CancellationError {
                return
            } catch let err as PortalApiError {
                if err.isSessionExpired { onSessionExpired() }
                return
            } catch {
                return
            }
        }
    }

    func openPhotoPreview(eventId: String) {
        Task {
            await loadPhotoPreview(eventId: eventId)
        }
    }

    func loadPhotoPreview(eventId: String) async {
        previewPhotoEventId = eventId
        previewPhotoData = nil
        previewPhotoImage = nil
        previewPhotoError = nil
        previewPhotoExpired = false
        previewPhotoLoading = true
        defer {
            if previewPhotoEventId == eventId {
                previewPhotoLoading = false
            }
        }
        do {
            let bytes = try await workerService.fetchAttendancePhoto(eventId: eventId)
            guard previewPhotoEventId == eventId, !Task.isCancelled else { return }
            previewPhotoData = bytes
            let decoded = await Task.detached(priority: .utility) {
                UIImage(data: bytes)
            }.value
            guard previewPhotoEventId == eventId, !Task.isCancelled else { return }
            previewPhotoImage = decoded
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            guard previewPhotoEventId == eventId else { return }
            if err.isSessionExpired {
                previewPhotoEventId = nil
                onSessionExpired()
                return
            }
            if err.isExpiredPhoto {
                previewPhotoExpired = true
                previewPhotoError = WorkerPortalService.expiredPhotoNotice
            } else {
                previewPhotoError = err.message
            }
        } catch {
            guard previewPhotoEventId == eventId else { return }
            previewPhotoError = "Không tải được ảnh chấm công."
        }
    }

    func resolveReusablePrefetchedGps() -> CapturedGpsFix? {
        guard let fix = prefetchedGps else { return nil }
        let policy = attContext?.gpsPolicy
        let maxAcc = Double(policy?.maxAccuracyMeters ?? 50)
        guard fix.accuracyMeters <= maxAcc else { return nil }

        let maxAgeSec = policy?.maxGpsAgeSeconds ?? 60
        let maxReusableSec = TimeInterval(min(maxAgeSec, max(15, maxAgeSec - 15)))
        let capturedDate = fix.capturedAtEpochMs > 0
            ? Date(timeIntervalSince1970: Double(fix.capturedAtEpochMs) / 1000.0)
            : (prefetchedGpsFetchedAt ?? Date.distantPast)
        let age = nowProvider().timeIntervalSince(capturedDate)
        return (age >= 0 && age <= maxReusableSec) ? fix : nil
    }

    private func executePunch(
        punchType: String,
        entryId: String?,
        pairedCheckinId: String?,
        photoBytes: Data?,
        forceFreshGps: Bool
    ) async {
        punching = true
        defer { punching = false }
        punchError = nil
        punchResult = nil
        pendingRetryPunch = nil
        showOpenAppSettingsButton = false

        let maxGpsAge = attContext?.gpsPolicy.maxGpsAgeSeconds ?? 60
        let maxAcc = attContext?.gpsPolicy.maxAccuracyMeters ?? 50

        let gps: CapturedGpsFix
        if !forceFreshGps, let reusable = resolveReusablePrefetchedGps() {
            gps = reusable
        } else {
            punchStatusLabel = "Đang lấy vị trí…"
            let res = await locationProvider.captureFreshFix(maxGpsAgeSeconds: maxGpsAge, maxAccuracyMeters: maxAcc)
            switch res {
            case .success(let fix):
                if fix.accuracyMeters > Double(maxAcc) {
                    prefetchedGps = nil
                    pendingCapturedPhotoBytes = photoBytes
                    let rounded = Int(ceil(fix.accuracyMeters))
                    punchError = "Vị trí chưa đủ rõ (\(rounded) m). Ra chỗ thoáng rồi thử lại."
                    HapticsManager.warning()
                    return
                }
                prefetchedGps = fix
                prefetchedGpsFetchedAt = nowProvider()
                prefetchedGpsError = nil
                gps = fix
            case .failure(let issue):
                prefetchedGps = nil
                pendingCapturedPhotoBytes = photoBytes
                switch issue {
                case .servicesDisabled:
                    showOpenAppSettingsButton = true
                    punchError = "Bật vị trí trên điện thoại rồi thử lại."
                case .permissionNotGranted, .fullAccuracyRequired:
                    showOpenAppSettingsButton = true
                    punchError = "Cho phép dùng vị trí chính xác trong Cài đặt ứng dụng rồi thử lại."
                case .poorAccuracy(let m):
                    punchError = "Vị trí chưa đủ rõ (\(m) m). Ra chỗ thoáng rồi thử lại."
                case .unavailable:
                    punchError = "Chưa lấy được vị trí. Ra chỗ thoáng rồi thử lại."
                }
                HapticsManager.warning()
                return
            }
        }

        punchStatusLabel = "Đang gửi chấm công…"
        let req = WorkerAttendancePunchRequest(
            clientRequestId: uuidProvider(),
            punchType: punchType,
            latitude: gps.latitude,
            longitude: gps.longitude,
            accuracyMeters: gps.accuracyMeters,
            gpsCapturedAtUtc: gps.capturedAtIsoUtc,
            entryId: entryId,
            pairedCheckinId: pairedCheckinId,
            photoJpegBytes: photoBytes
        )
        await submitPunchRequest(req, preservedPhotoBytes: photoBytes)
    }

    private func submitPunchRequest(_ req: WorkerAttendancePunchRequest, preservedPhotoBytes: Data?) async {
        do {
            let res = try await workerService.recordAttendancePunch(req)
            punchResult = res
            pendingRetryPunch = nil
            pendingCapturedPhotoBytes = nil
            showOpenAppSettingsButton = false
            HapticsManager.success()
            await loadAll(prefetchGps: false)
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                pendingRetryPunch = nil
                pendingCapturedPhotoBytes = nil
                onSessionExpired()
                return
            }
            punchError = err.message
            HapticsManager.error()
            if err.isRetryableSamePunch {
                pendingRetryPunch = req
                pendingCapturedPhotoBytes = nil
            } else {
                pendingRetryPunch = nil
                if err.isConflictReloadNeeded {
                    pendingCapturedPhotoBytes = nil
                    await loadAll(prefetchGps: false)
                } else if Self.gpsErrorCodesKeepingPhoto.contains(err.backendCode), let preservedPhotoBytes {
                    prefetchedGps = nil
                    pendingCapturedPhotoBytes = preservedPhotoBytes
                } else {
                    pendingCapturedPhotoBytes = nil
                }
            }
        } catch {
            pendingRetryPunch = req
            pendingCapturedPhotoBytes = nil
            punchError = "Mất kết nối mạng. Vui lòng kiểm tra Internet và bấm Gửi lại."
            HapticsManager.error()
        }
    }
}
