import AVFoundation
import CoreLocation
import Foundation
import SwiftUI
import UIKit

struct CapturedGpsFix: Equatable {
    let latitude: Double
    let longitude: Double
    let accuracyMeters: Double
    let capturedAtEpochMs: Int64
    let capturedAtIsoUtc: String
}

enum LocationCaptureIssue: Error, Equatable {
    case servicesDisabled
    case permissionNotGranted
    case fullAccuracyRequired
    case poorAccuracy(Int)
    case unavailable
}

protocol AttendanceLocationProvider: AnyObject {
    var onAuthorizationChanged: (() -> Void)? { get set }
    func isLocationEnabled() -> Bool
    func isLocationEnabledAsync() async -> Bool
    func authorizationStatus() -> CLAuthorizationStatus
    func isFullAccuracyAuthorized() -> Bool
    func requestWhenInUseAuthorization()
    func captureFreshFix(maxGpsAgeSeconds: Int, maxAccuracyMeters: Int) async -> Result<CapturedGpsFix, LocationCaptureIssue>
}

protocol AttendanceCameraPermissionProvider {
    func authorizationStatus() -> AVAuthorizationStatus
    func requestAccess() async -> Bool
}

final class SystemAttendanceCameraPermissionProvider: AttendanceCameraPermissionProvider {
    func authorizationStatus() -> AVAuthorizationStatus {
        AVCaptureDevice.authorizationStatus(for: .video)
    }

    func requestAccess() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .video)
    }
}

final class CoreLocationAttendanceProvider: NSObject, AttendanceLocationProvider, CLLocationManagerDelegate {
    var onAuthorizationChanged: (() -> Void)?
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<Result<CapturedGpsFix, LocationCaptureIssue>, Never>?
    private var timeoutTask: Task<Void, Never>?
    private var maxGpsAgeSeconds: Int = 60
    private var maxAccuracyMeters: Int = 50
    private var bestCandidate: CLLocation?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
    }

    func isLocationEnabled() -> Bool {
        CLLocationManager.locationServicesEnabled()
    }

    func isLocationEnabledAsync() async -> Bool {
        await Task.detached(priority: .userInitiated) {
            CLLocationManager.locationServicesEnabled()
        }.value
    }

    func authorizationStatus() -> CLAuthorizationStatus {
        manager.authorizationStatus
    }

    func isFullAccuracyAuthorized() -> Bool {
        if #available(iOS 14.0, *) {
            return manager.accuracyAuthorization == .fullAccuracy
        }
        return true
    }

    func requestWhenInUseAuthorization() {
        DispatchQueue.main.async { [weak self] in
            self?.manager.requestWhenInUseAuthorization()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        DispatchQueue.main.async { [weak self] in
            self?.onAuthorizationChanged?()
        }
    }

    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        DispatchQueue.main.async { [weak self] in
            self?.onAuthorizationChanged?()
        }
    }

    @MainActor
    func captureFreshFix(maxGpsAgeSeconds: Int, maxAccuracyMeters: Int) async -> Result<CapturedGpsFix, LocationCaptureIssue> {
        let servicesEnabled = await isLocationEnabledAsync()
        guard servicesEnabled else {
            return .failure(.servicesDisabled)
        }
        let status = manager.authorizationStatus
        guard status == .authorizedWhenInUse || status == .authorizedAlways else {
            return .failure(.permissionNotGranted)
        }
        guard isFullAccuracyAuthorized() else {
            return .failure(.fullAccuracyRequired)
        }

        // Cancel any lingering attempt
        finish(with: .failure(.unavailable))

        self.maxGpsAgeSeconds = maxGpsAgeSeconds
        self.maxAccuracyMeters = maxAccuracyMeters
        self.bestCandidate = nil

        return await withCheckedContinuation { cont in
            self.continuation = cont
            self.manager.desiredAccuracy = kCLLocationAccuracyBest
            self.manager.startUpdatingLocation()

            self.timeoutTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                guard let self else { return }
                await MainActor.run {
                    if let best = self.bestCandidate {
                        self.evaluateAndFinish(location: best, isFinalTimeout: true)
                    } else {
                        self.finish(with: .failure(.unavailable))
                    }
                }
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.continuation != nil else { return }
            if let existing = self.bestCandidate {
                if latest.horizontalAccuracy >= 0 && (existing.horizontalAccuracy < 0 || latest.horizontalAccuracy <= existing.horizontalAccuracy) {
                    self.bestCandidate = latest
                }
            } else {
                self.bestCandidate = latest
            }
            self.evaluateAndFinish(location: latest, isFinalTimeout: false)
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.continuation != nil else { return }
            if let clErr = error as? CLError, clErr.code == .denied {
                self.finish(with: .failure(.permissionNotGranted))
                return
            }
            if let best = self.bestCandidate {
                self.evaluateAndFinish(location: best, isFinalTimeout: true)
            }
        }
    }

    private func evaluateAndFinish(location: CLLocation, isFinalTimeout: Bool) {
        let maxFreshSec = TimeInterval(min(maxGpsAgeSeconds, max(15, maxGpsAgeSeconds - 15)))
        let ageSec = Date().timeIntervalSince(location.timestamp)
        guard ageSec >= -5 && ageSec <= maxFreshSec else {
            if isFinalTimeout {
                finish(with: .failure(.unavailable))
            }
            return
        }
        guard location.horizontalAccuracy >= 0 else {
            if isFinalTimeout {
                finish(with: .failure(.unavailable))
            }
            return
        }
        if location.horizontalAccuracy <= Double(maxAccuracyMeters) {
            let fix = Self.makeFix(from: location)
            finish(with: .success(fix))
        } else if isFinalTimeout {
            finish(with: .failure(.poorAccuracy(Int(ceil(location.horizontalAccuracy)))))
        }
    }

    private func finish(with result: Result<CapturedGpsFix, LocationCaptureIssue>) {
        timeoutTask?.cancel()
        timeoutTask = nil
        manager.stopUpdatingLocation()
        guard let cont = continuation else { return }
        continuation = nil
        bestCandidate = nil
        cont.resume(returning: result)
    }

    static func makeFix(from location: CLLocation) -> CapturedGpsFix {
        let fmt = ISO8601DateFormatter()
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let ts = location.timestamp
        return CapturedGpsFix(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            accuracyMeters: location.horizontalAccuracy,
            capturedAtEpochMs: Int64(ts.timeIntervalSince1970 * 1000.0),
            capturedAtIsoUtc: fmt.string(from: ts)
        )
    }
}

enum AttendancePhotoPreparer {
    static let maxDimPx: CGFloat = 1600
    static let fallbackDimPx: CGFloat = 1280
    static let targetMaxPhotoBytes = 1_200_000
    static let hardMaxPhotoBytes = 1_500_000
    static let jpegQualities: [CGFloat] = [0.85, 0.75, 0.65, 0.55]
    static let fallbackQualities: [CGFloat] = [0.60, 0.50]

    enum PhotoError: LocalizedError {
        case invalidImage
        case exceedsLimitOrInvalidJpeg

        var errorDescription: String? {
            switch self {
            case .invalidImage:
                return "Ảnh chụp không hợp lệ. Vui lòng chụp lại."
            case .exceedsLimitOrInvalidJpeg:
                return "Định dạng ảnh JPEG không hợp lệ hoặc vượt quá giới hạn dung lượng."
            }
        }
    }

    /// Normalizes image orientation, resizes long edge <= 1600px (fallback 1280px),
    /// compresses JPEG stepping down until <= 1.2 MB, and checks FF D8 FF ... FF D9 bytes.
    static func prepareJpegData(from image: UIImage, targetMaxBytes: Int = targetMaxPhotoBytes) throws -> Data {
        guard image.size.width > 0, image.size.height > 0 else {
            throw PhotoError.invalidImage
        }
        let upright = normalizeOrientation(image)
        let primaryScaled = scaleToMaxDim(upright, maxDim: maxDimPx)
        var best = compressStepping(primaryScaled, qualities: jpegQualities, targetMaxBytes: targetMaxBytes)

        if (best == nil || best!.count > targetMaxBytes),
           max(primaryScaled.size.width, primaryScaled.size.height) > fallbackDimPx {
            let fallbackScaled = scaleToMaxDim(primaryScaled, maxDim: fallbackDimPx)
            best = compressStepping(fallbackScaled, qualities: fallbackQualities, targetMaxBytes: targetMaxBytes)
        }

        guard let bytes = best,
              bytes.count <= hardMaxPhotoBytes,
              isStrictBackendSafeJpeg(bytes) else {
            throw PhotoError.exceedsLimitOrInvalidJpeg
        }
        return bytes
    }

    static func prepareJpegData(fromFileAt url: URL, targetMaxBytes: Int = targetMaxPhotoBytes) throws -> Data {
        defer { try? FileManager.default.removeItem(at: url) }
        let rawData = try Data(contentsOf: url)
        guard let image = UIImage(data: rawData) else {
            throw PhotoError.invalidImage
        }
        return try prepareJpegData(from: image, targetMaxBytes: targetMaxBytes)
    }

    static func isStrictBackendSafeJpeg(_ data: Data) -> Bool {
        guard data.count >= 5 else { return false }
        return data[0] == 0xFF
            && data[1] == 0xD8
            && data[2] == 0xFF
            && data[data.count - 2] == 0xFF
            && data[data.count - 1] == 0xD9
    }

    static func normalizeOrientation(_ image: UIImage) -> UIImage {
        if image.imageOrientation == .up { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }

    private static func scaleToMaxDim(_ image: UIImage, maxDim: CGFloat) -> UIImage {
        let curMax = max(image.size.width, image.size.height)
        guard curMax > maxDim, curMax > 0 else { return image }
        let ratio = maxDim / curMax
        let targetSize = CGSize(
            width: max(1, floor(image.size.width * ratio)),
            height: max(1, floor(image.size.height * ratio))
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    private static func compressStepping(_ image: UIImage, qualities: [CGFloat], targetMaxBytes: Int) -> Data? {
        var last: Data?
        for q in qualities {
            guard let candidate = image.jpegData(compressionQuality: q) else { continue }
            last = candidate
            if candidate.count <= targetMaxBytes && isStrictBackendSafeJpeg(candidate) {
                return candidate
            }
        }
        return last
    }
}

/// Camera-only capture sheet (`UIImagePickerController` `.camera`). Photo library is never permitted.
struct CameraCaptureView: UIViewControllerRepresentable {
    let onCaptured: (UIImage) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCaptured: onCaptured, onCancel: onCancel)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onCaptured: (UIImage) -> Void
        let onCancel: () -> Void

        init(onCaptured: @escaping (UIImage) -> Void, onCancel: @escaping () -> Void) {
            self.onCaptured = onCaptured
            self.onCancel = onCancel
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                onCaptured(image)
            } else {
                onCancel()
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onCancel()
        }
    }
}
