import Foundation
import os

struct HttpCallDiagnostic: Equatable {
    let timestampUtc: String
    let step: String
    let endpoint: String
    let durationMs: Int
    let httpStatus: Int
    let backendErrorCode: String?
    let errorClass: String?
    let payloadBytes: Int?

    /// Strictly non-PII diagnostic line: never contains images, GPS coordinates, CCCD, cookies, or tokens.
    func toNonPiiLine() -> String {
        "ts=\(timestampUtc) step=\(step) endpoint=\(endpoint) status=\(httpStatus) code=\(backendErrorCode ?? "-") ex=\(errorClass ?? "-") bytes=\(payloadBytes.map(String.init) ?? "-") dur=\(durationMs)ms"
    }
}

struct PortalApiError: Error, Equatable {
    let statusCode: Int
    let backendCode: String
    let field: String?
    let retryAfterSeconds: Int?
    let message: String
    let diagnostic: HttpCallDiagnostic?

    init(
        statusCode: Int,
        backendCode: String,
        field: String? = nil,
        retryAfterSeconds: Int? = nil,
        message: String,
        diagnostic: HttpCallDiagnostic? = nil
    ) {
        self.statusCode = statusCode
        self.backendCode = backendCode
        self.field = field
        self.retryAfterSeconds = retryAfterSeconds
        self.message = message
        self.diagnostic = diagnostic
    }

    private static let nonSessionExpired401Codes: Set<String> = [
        "AUTH_INVALID_CURRENT_PASSWORD",
        "CURRENT_PASSWORD_INVALID",
        "AUTH_INVALID_CREDENTIALS"
    ]

    var isSessionExpired: Bool {
        let normalized = backendCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if Self.nonSessionExpired401Codes.contains(normalized) {
            return false
        }
        return statusCode == 401 || normalized == "UNAUTHENTICATED" || normalized == "AUTH_UNAUTHENTICATED"
    }

    var isForbidden: Bool {
        statusCode == 403
    }

    var isExpiredPhoto: Bool {
        statusCode == 410 || backendCode == "WORKER_ATTENDANCE_PHOTO_EXPIRED"
    }

    var isNetworkError: Bool {
        statusCode == 0
    }

    var isRetryableSamePunch: Bool {
        statusCode == 0 || statusCode >= 500 || backendCode == "WORKER_ATTENDANCE_COMMIT_INDETERMINATE"
    }

    var isConflictReloadNeeded: Bool {
        statusCode == 409
    }

    func withDiagnostic(_ diag: HttpCallDiagnostic) -> PortalApiError {
        if diagnostic != nil { return self }
        return PortalApiError(
            statusCode: statusCode,
            backendCode: backendCode,
            field: field,
            retryAfterSeconds: retryAfterSeconds,
            message: message,
            diagnostic: diag
        )
    }

    static func mapHttpError(
        statusCode: Int,
        bodyData: Data,
        retryAfterHeader: String? = nil
    ) -> PortalApiError {
        let json = (try? JSONSerialization.jsonObject(with: bodyData)) as? [String: Any]
        let nested = json?["error"] as? [String: Any]

        let rawCode = (json?["code"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? (nested?["code"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? "HTTP_\(statusCode)"
        let code = rawCode.uppercased()

        let backendMessage = (json?["message"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? (nested?["message"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty

        let field = (json?["field"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? (nested?["field"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty

        let retryFromHeader = retryAfterHeader
            .flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .flatMap { $0 > 0 ? $0 : nil }
        let retryFromBody = (json?["retry_after_seconds"] as? Int).flatMap { $0 > 0 ? $0 : nil }
        let retryAfter = retryFromHeader ?? retryFromBody

        let message: String
        switch true {
        case code == "AUTH_INVALID_CURRENT_PASSWORD" || code == "CURRENT_PASSWORD_INVALID":
            message = "Mật khẩu hiện tại không chính xác."
        case code == "AUTH_INVALID_CREDENTIALS":
            message = "Thông tin đăng nhập không chính xác."
        case statusCode == 401 || code == "UNAUTHENTICATED" || code == "AUTH_UNAUTHENTICATED":
            message = "Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại."
        case code == "MAINTENANCE_MODE":
            message = backendMessage ?? "Hệ thống đang bảo trì. Vui lòng thử lại sau."
        case code == "WORKER_ATTENDANCE_PHOTO_EXPIRED" || statusCode == 410:
            message = "Ảnh chấm công chỉ hiển thị trong 60 ngày."
        case code == "AUTH_LOGIN_MODE_MISMATCH":
            message = "Loại tài khoản không đúng với tab đăng nhập đang chọn hoặc không được phép trên cổng Việc làm."
        case code == "ACCOUNT_PENDING_ACTIVATION":
            message = "Tài khoản đang chờ kích hoạt. Vui lòng liên hệ bộ phận HRP."
        case code == "ACCOUNT_NOT_AVAILABLE" || code == "ACTOR_DISABLED":
            message = "Tài khoản hiện không khả dụng trên cổng Việc làm."
        case code == "WORKER_ACCOUNT_LOCKED":
            message = "Tài khoản NLĐ đang tạm khóa. Vui lòng liên hệ nhân sự HRP."
        case code == "WORKER_PORTAL_DISABLED" || code == "WORKER_PORTAL_FORBIDDEN":
            message = "Tài khoản không có quyền truy cập cổng Người lao động."
        case code == "PARTNER_FORBIDDEN":
            message = "Tài khoản không có quyền truy cập chức năng này."
        case code == "PARTNER_INVALID":
            message = "Thông tin hồ sơ đối tác chưa hợp lệ. Vui lòng kiểm tra lại."
        case code == "CSRF_REJECTED":
            message = "Yêu cầu không hợp lệ về nguồn gốc truy cập. Vui lòng cập nhật app hoặc thử lại."
        case code == "AUTH_PASSWORD_TOO_WEAK" || code == "PASSWORD_CHANGE_INVALID" || code == "PASSWORD_POLICY_REJECTED":
            message = "Mật khẩu mới chưa đủ mạnh. Vui lòng chọn mật khẩu tối thiểu 8 ký tự và không dùng mật khẩu mặc định."
        case code == "PARTNER_CONFLICT" || code == "VERSION_CONFLICT":
            message = "Hồ sơ đã được cập nhật ở nơi khác. Vui lòng tải lại và thử lại."
        case code == "WORKER_ATTENDANCE_OUT_OF_RADIUS":
            message = "Bạn đang ở ngoài phạm vi 200 m của dự án nên chưa thể chấm công."
        case code == "WORKER_ATTENDANCE_GPS_ACCURACY_TOO_POOR":
            message = "Tín hiệu GPS chưa đủ chính xác. Vui lòng ra khu vực thoáng và lấy lại vị trí."
        case code == "WORKER_ATTENDANCE_GPS_STALE" || code == "WORKER_ATTENDANCE_GPS_FUTURE_TIMESTAMP":
            message = "Dữ liệu vị trí GPS đã cũ hoặc lệch giờ. Vui lòng lấy lại vị trí mới."
        case code == "WORKER_ATTENDANCE_GPS_INVALID":
            message = "Dữ liệu tọa độ GPS không hợp lệ. Vui lòng lấy lại vị trí mới."
        case code == "WORKER_ATTENDANCE_PROJECT_LOCATION_UNCONFIRMED":
            message = "Dự án chưa được xác nhận tọa độ chấm công."
        case code == "WORKER_ATTENDANCE_EPISODE_SELECTION_REQUIRED":
            message = "Bạn đang làm nhiều dự án, vui lòng chọn đúng dự án cần chấm công."
        case code == "WORKER_ATTENDANCE_EPISODE_NOT_STARTED" || code == "WORKER_ATTENDANCE_EPISODE_NOT_ACTIVE":
            message = "Hồ sơ làm việc tại dự án này chưa đến ngày bắt đầu hoặc không còn hoạt động."
        case code == "WORKER_ATTENDANCE_OPEN_SHIFT_EXISTS":
            message = "Bạn đang có ca mở chưa chấm công Ra. Vui lòng chấm công Ra trước."
        case code == "WORKER_ATTENDANCE_NO_OPEN_SHIFT" || code == "WORKER_ATTENDANCE_SHIFT_ALREADY_CLOSED":
            message = "Không tìm thấy ca đang mở hợp lệ để chấm công Ra."
        case code == "WORKER_ATTENDANCE_SHIFT_PAIR_WINDOW_EXCEEDED" || code == "WORKER_ATTENDANCE_SHIFT_ALREADY_AUTO_CLOSED":
            message = "Ca mở trước đó đã quá giới hạn thời gian ghép cặp."
        case code == "OPEN_SHIFT_PROJECT_MISMATCH" || code == "WORKER_ATTENDANCE_SHIFT_PROJECT_MISMATCH":
            message = "Dự án hiện tại không khớp với ca đang mở. Hệ thống sẽ tải lại trạng thái ca."
        case code == "WORKER_ATTENDANCE_PROJECT_CHANGED":
            message = "Dự án chấm công đã thay đổi. Vui lòng kiểm tra lại dự án trước khi chấm công."
        case code == "WORKER_ATTENDANCE_EPISODE_MISMATCH":
            message = "Đợt làm việc đã chọn không khớp với trạng thái hiện tại. Vui lòng kiểm tra lại."
        case code == "WORKER_ATTENDANCE_IDEMPOTENCY_CONFLICT":
            message = "Lượt chấm công này đã được ghi nhận trước đó với dữ liệu khác. Hệ thống sẽ tải lại trạng thái mới nhất."
        case code == "WORKER_ATTENDANCE_CONFLICT" || code == "WORKER_ATTENDANCE_IMMUTABLE":
            message = "Trạng thái ca làm việc vừa thay đổi. Vui lòng kiểm tra lại trước khi thao tác."
        case code == "WORKER_ATTENDANCE_PHOTO_SIZE_MISMATCH":
            message = "Kích thước ảnh chấm công không khớp hoặc vượt quá giới hạn. Vui lòng chụp lại ảnh."
        case code == "WORKER_ATTENDANCE_PHOTO_SHA256_MISMATCH":
            message = "Dữ liệu ảnh chấm công bị lỗi khi truyền tải. Vui lòng chụp lại ảnh."
        case code == "WORKER_COMPLAINT_CLOSED":
            message = "Khiếu nại này đã được đóng nên không thể gửi thêm phản hồi."
        case code == "WORKER_COMPLAINT_APPEAL_NOT_ALLOWED":
            message = "Khiếu nại này hiện không thể gửi lên Ban Giám đốc (chỉ áp dụng 1 lần sau khi đã có kết quả xử lý)."
        case code == "WORKER_COMPLAINT_IDEMPOTENCY_CONFLICT":
            message = "Yêu cầu đã được gửi trước đó với nội dung khác. Hệ thống sẽ tải lại trạng thái mới nhất."
        case code == "WORKER_COMPLAINT_TOO_MANY_PHOTOS":
            message = "Chỉ được đính kèm tối đa 10 ảnh bằng chứng cho mỗi khiếu nại."
        case code == "WORKER_COMPLAINT_ENTRY_INVALID":
            message = "Đợt làm việc đã chọn không hợp lệ hoặc không thuộc hồ sơ của bạn."
        case code == "WORKER_COMPLAINT_NOT_FOUND":
            message = "Không tìm thấy khiếu nại hoặc bạn không có quyền xem."
        case code == "WORKER_COMPLAINT_FORBIDDEN":
            message = "Bạn không có quyền truy cập khiếu nại này."
        case code == "WORKER_COMPLAINT_PHOTO_TOO_LARGE":
            message = "Ảnh bằng chứng vượt quá dung lượng tối đa 10 MB."
        case code == "WORKER_COMPLAINT_PHOTO_INVALID":
            message = "Ảnh đính kèm không hợp lệ (chỉ hỗ trợ JPG, PNG hoặc WebP)."
        case code == "WORKER_COMPLAINT_INVALID_INPUT":
            message = backendMessage ?? "Thông tin khiếu nại chưa đầy đủ hoặc không hợp lệ. Vui lòng kiểm tra lại."
        case code == "WORKER_REFERRAL_SELF_FORBIDDEN":
            message = "Bạn không thể tự giới thiệu số điện thoại của chính mình."
        case code == "WORKER_REFERRAL_DUPLICATE_ACTIVE":
            message = "Bạn đã giới thiệu số điện thoại này trong vòng 30 ngày gần đây."
        case code == "WORKER_REFERRAL_INVALID_INPUT":
            message = backendMessage ?? "Thông tin giới thiệu chưa hợp lệ. Vui lòng kiểm tra lại họ tên và số điện thoại."
        case code == "WORKDAY_ROW_NOT_FOUND":
            message = "Không tìm thấy dòng bảng công tương ứng."
        case code == "WORKDAY_ROW_DISPUTED":
            message = "Dòng bảng công này đang có phiếu báo sai công nên chưa thể xác nhận."
        case code == "WORKDAY_CHECK_FINALIZED":
            message = "Bảng công kỳ này đã được kế toán chốt nên không thể thao tác thêm."
        case code == "WORKDAY_PAYSLIP_ROW_NOT_FOUND":
            message = "Không tìm thấy phiếu lương tương ứng."
        case code == "WORKDAY_PAYSLIP_ROW_DISPUTED":
            message = "Phiếu lương này đang được báo sai lương nên chưa thể xác nhận."
        case code == "WORKER_ATTENDANCE_PHOTO_METADATA_INVALID" || code == "WORKER_ATTENDANCE_PHOTO_CONTENT_INVALID":
            message = "Ảnh chụp chấm công không hợp lệ. Vui lòng chụp lại ảnh."
        case statusCode == 413:
            message = "Ảnh tải lên vượt quá dung lượng cho phép. Vui lòng chọn hoặc chụp lại ảnh nhỏ hơn."
        case code == "WORKER_ATTENDANCE_INVALID":
            message = "Dữ liệu chấm công chưa hợp lệ. Vui lòng thử lại."
        case code == "WORKER_ATTENDANCE_COMMIT_INDETERMINATE":
            message = "Máy chủ chưa xác nhận được kết quả ghi nhận. Vui lòng bấm Gửi lại để tránh trùng ca."
        case code == "WORKER_ATTENDANCE_STORAGE_UNAVAILABLE" || code == "WORKER_ATTENDANCE_UNAVAILABLE":
            message = "Hệ thống chấm công đang tạm thời gián đoạn. Vui lòng bấm Gửi lại."
        case code == "WORKER_DISPLAY_NAME_INVALID":
            message = "Họ và tên không hợp lệ. Vui lòng nhập từ 2 đến 120 ký tự."
        case code == "WORKER_PHONE_INVALID":
            message = "Số điện thoại không hợp lệ. Vui lòng nhập đúng 10 số bắt đầu bằng 0."
        case code == "WORKER_PHONE_TAKEN":
            message = "Số điện thoại này đã được đăng ký tài khoản. Vui lòng đăng nhập."
        case code == "WORKER_USERNAME_INVALID":
            message = "Username không hợp lệ (3–48 ký tự gồm chữ thường không dấu, số, . _ -)."
        case code == "WORKER_USERNAME_TAKEN":
            message = "Username này đã được sử dụng. Vui lòng chọn username khác."
        case code == "WORKER_PASSWORD_WEAK":
            message = "Mật khẩu chưa đủ mạnh. Vui lòng chọn mật khẩu tối thiểu 8 ký tự."
        case code == "WORKER_CCCD_INVALID":
            message = "Số CCCD không hợp lệ. Vui lòng nhập đúng 12 chữ số hoặc để trống."
        case code == "WORKER_CCCD_TAKEN":
            message = "Số CCCD này đã gắn với một tài khoản khác. Vui lòng đăng nhập."
        case code == "REGISTRATION_UNAVAILABLE":
            message = "Chức năng đăng ký tạm thời gián đoạn. Vui lòng thử lại sau."
        case code == "RATE_LIMITED" || statusCode == 429:
            if let retryAfter {
                message = "Bạn thao tác quá nhanh. Vui lòng thử lại sau \(retryAfter) giây."
            } else {
                message = "Bạn thao tác quá nhanh. Vui lòng thử lại sau ít phút."
            }
        case statusCode == 403:
            message = "Bạn không có quyền thực hiện thao tác này."
        case statusCode == 404:
            message = "Không tìm thấy dữ liệu hoặc chức năng chưa được bật."
        default:
            message = "Không thể thực hiện yêu cầu lúc này. Vui lòng thử lại sau."
        }

        return PortalApiError(
            statusCode: statusCode,
            backendCode: code,
            field: field,
            retryAfterSeconds: retryAfter,
            message: message
        )
    }
}

struct MultipartFilePart: Equatable {
    let fieldName: String
    let fileName: String
    let mimeType: String
    let data: Data
}

final class PortalHttpClient {
    private static let logger = Logger(subsystem: "vn.hrp.jobs", category: "PortalHttp")

    let normalizedBaseUrl: String
    let origin: String
    let cookieStore: HostScopedCookieStore
    private let firstPartyHost: String
    private let session: URLSession
    private let diagnosticHandler: ((HttpCallDiagnostic) -> Void)?

    init(
        baseUrl: String = PortalEnvironment.defaultBaseUrl,
        cookieStore: HostScopedCookieStore = HostScopedCookieStore(),
        urlSession: URLSession? = nil,
        diagnosticHandler: ((HttpCallDiagnostic) -> Void)? = nil
    ) {
        let normalized = Self.normalizeBaseUrl(baseUrl)
        self.normalizedBaseUrl = normalized
        self.origin = Self.resolveOrigin(normalized)
        self.firstPartyHost = URL(string: normalized)?.host?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        self.cookieStore = cookieStore
        self.diagnosticHandler = diagnosticHandler

        if let urlSession {
            self.session = urlSession
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.httpShouldSetCookies = false
            config.httpCookieAcceptPolicy = .never
            config.urlCache = nil
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            config.timeoutIntervalForRequest = 30
            config.timeoutIntervalForResource = 90
            config.waitsForConnectivity = true
            config.httpMaximumConnectionsPerHost = 4
            self.session = URLSession(configuration: config)
        }
    }

    static func normalizeBaseUrl(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let withScheme: String
        if trimmed.hasPrefix("https://") || trimmed.hasPrefix("http://") {
            withScheme = trimmed
        } else {
            withScheme = "https://\(trimmed)"
        }
        return withScheme.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    static func resolveOrigin(_ normalizedBaseUrl: String) -> String {
        guard let url = URL(string: normalizedBaseUrl),
              let scheme = url.scheme,
              let host = url.host else {
            return normalizedBaseUrl
        }
        if let port = url.port {
            let isDefault = (scheme == "https" && port == 443) || (scheme == "http" && port == 80)
            return isDefault ? "\(scheme)://\(host)" : "\(scheme)://\(host):\(port)"
        }
        return "\(scheme)://\(host)"
    }

    func getJson(_ pathWithQuery: String, step: String = "http_get") async throws -> [String: Any] {
        let url = try resolveUrl(pathWithQuery)
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        req.httpMethod = "GET"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        let (_, data) = try await executeData(request: req, step: step, allowIdempotentRetry: true)
        return try parseJsonObject(data: data, statusCode: 200)
    }

    func postJson(
        _ path: String,
        bodyJson: [String: Any]? = nil,
        extraHeaders: [String: String] = [:],
        allowEmptySuccess: Bool = true,
        step: String = "http_post"
    ) async throws -> (Int, [String: Any]) {
        let url = try resolveUrl(path)
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(origin, forHTTPHeaderField: "Origin")
        for (k, v) in extraHeaders {
            req.setValue(v, forHTTPHeaderField: k)
        }
        if let bodyJson {
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: bodyJson)
        }
        let (status, data) = try await executeData(request: req, step: step)
        if data.isEmpty && allowEmptySuccess {
            return (status, ["ok": true])
        }
        let parsed = try parseJsonObject(data: data, statusCode: status)
        return (status, parsed)
    }

    func patchJson(
        _ path: String,
        bodyJson: [String: Any],
        extraHeaders: [String: String] = [:],
        step: String = "http_patch"
    ) async throws -> [String: Any] {
        let url = try resolveUrl(path)
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        req.httpMethod = "PATCH"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.setValue(origin, forHTTPHeaderField: "Origin")
        for (k, v) in extraHeaders {
            req.setValue(v, forHTTPHeaderField: k)
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: bodyJson)
        let (status, data) = try await executeData(request: req, step: step)
        return try parseJsonObject(data: data, statusCode: status)
    }

    func putJson(
        _ path: String,
        bodyJson: [String: Any],
        extraHeaders: [String: String] = [:],
        allowEmptySuccess: Bool = true,
        step: String = "http_put"
    ) async throws -> (Int, [String: Any]) {
        let url = try resolveUrl(path)
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        req.httpMethod = "PUT"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.setValue(origin, forHTTPHeaderField: "Origin")
        for (k, v) in extraHeaders {
            req.setValue(v, forHTTPHeaderField: k)
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: bodyJson)
        let (status, data) = try await executeData(request: req, step: step)
        if data.isEmpty && allowEmptySuccess {
            return (status, ["ok": true])
        }
        let parsed = try parseJsonObject(data: data, statusCode: status)
        return (status, parsed)
    }

    func deleteJson(
        _ pathWithQuery: String,
        bodyJson: [String: Any]? = nil,
        extraHeaders: [String: String] = [:],
        allowEmptySuccess: Bool = true,
        step: String = "http_delete"
    ) async throws -> (Int, [String: Any]) {
        let url = try resolveUrl(pathWithQuery)
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        req.httpMethod = "DELETE"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(origin, forHTTPHeaderField: "Origin")
        for (k, v) in extraHeaders {
            req.setValue(v, forHTTPHeaderField: k)
        }
        if let bodyJson {
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: bodyJson)
        }
        let (status, data) = try await executeData(request: req, step: step)
        if data.isEmpty && allowEmptySuccess {
            return (status, ["ok": true])
        }
        let parsed = try parseJsonObject(data: data, statusCode: status)
        return (status, parsed)
    }

    func postMultipart(
        _ path: String,
        metadataJsonData: Data,
        photoJpegData: Data?,
        step: String = "punch_upload"
    ) async throws -> [String: Any] {
        let url = try resolveUrl(path)
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"metadata\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: application/json; charset=utf-8\r\n\r\n".data(using: .utf8)!)
        body.append(metadataJsonData)
        body.append("\r\n".data(using: .utf8)!)

        if let photoJpegData {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"photo\"; filename=\"attendance.jpg\"\r\n".data(using: .utf8)!)
            body.append("Content-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
            body.append(photoJpegData)
            body.append("\r\n".data(using: .utf8)!)
        }
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)

        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 90)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(origin, forHTTPHeaderField: "Origin")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body

        let (status, data) = try await executeData(request: req, step: step)
        return try parseJsonObject(data: data, statusCode: status)
    }

    static func buildMultipartFormBody(
        boundary: String,
        fields: [(name: String, value: String)],
        files: [MultipartFilePart]
    ) -> Data {
        func sanitizeHeaderToken(_ raw: String) -> String {
            raw.replacingOccurrences(of: "\"", with: "_")
                .replacingOccurrences(of: "\r", with: "")
                .replacingOccurrences(of: "\n", with: "")
        }

        var body = Data()
        for field in fields {
            let safeName = sanitizeHeaderToken(field.name)
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(safeName)\"\r\n\r\n".data(using: .utf8)!)
            body.append(field.value.data(using: .utf8)!)
            body.append("\r\n".data(using: .utf8)!)
        }
        for file in files {
            let safeField = sanitizeHeaderToken(file.fieldName)
            let safeFile = sanitizeHeaderToken(file.fileName)
            let safeMime = sanitizeHeaderToken(file.mimeType)
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(safeField)\"; filename=\"\(safeFile)\"\r\n".data(using: .utf8)!)
            body.append("Content-Type: \(safeMime)\r\n\r\n".data(using: .utf8)!)
            body.append(file.data)
            body.append("\r\n".data(using: .utf8)!)
        }
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        return body
    }

    func postMultipartForm(
        _ path: String,
        fields: [(name: String, value: String)],
        files: [MultipartFilePart],
        extraHeaders: [String: String] = [:],
        step: String = "http_multipart"
    ) async throws -> (Int, [String: Any]) {
        let url = try resolveUrl(path)
        let boundary = "Boundary-\(UUID().uuidString)"
        let body = Self.buildMultipartFormBody(boundary: boundary, fields: fields, files: files)

        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 90)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(origin, forHTTPHeaderField: "Origin")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        for (k, v) in extraHeaders {
            req.setValue(v, forHTTPHeaderField: k)
        }
        req.httpBody = body

        let (status, data) = try await executeData(request: req, step: step)
        let parsed = try parseJsonObject(data: data, statusCode: status)
        return (status, parsed)
    }

    func getBytes(_ pathWithQuery: String, step: String = "http_bytes") async throws -> Data {
        let url = try resolveUrl(pathWithQuery)
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        req.httpMethod = "GET"
        req.setValue("image/jpeg,image/png,image/webp,*/*", forHTTPHeaderField: "Accept")
        let (_, data) = try await executeData(request: req, step: step, allowIdempotentRetry: true)
        if data.isEmpty {
            throw PortalApiError(
                statusCode: 200,
                backendCode: "EMPTY_BODY",
                message: "Không đọc được dữ liệu từ máy chủ."
            )
        }
        return data
    }

    private func resolveUrl(_ relativePathAndQuery: String) throws -> URL {
        let path = relativePathAndQuery.hasPrefix("/") ? relativePathAndQuery : "/\(relativePathAndQuery)"
        guard let url = URL(string: "\(normalizedBaseUrl)\(path)") else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "URL_INVALID",
                message: "Đường dẫn API không hợp lệ."
            )
        }
        return url
    }

    private func parseJsonObject(data: Data, statusCode: Int) throws -> [String: Any] {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw PortalApiError(
                statusCode: statusCode,
                backendCode: "CONTRACT_INVALID",
                message: "Phản hồi từ máy chủ không đúng định dạng JSON hợp lệ."
            )
        }
        return obj
    }

    private static let transientTransportErrorCodes: Set<URLError.Code> = [
        .networkConnectionLost,
        .cannotConnectToHost,
        .cannotFindHost,
        .dnsLookupFailed,
        .timedOut,
        .secureConnectionFailed,
        .notConnectedToInternet,
        .dataNotAllowed,
        .callIsActive
    ]

    private static let getRetryBackoffNanos: [UInt64] = [
        200_000_000,
        500_000_000
    ]

    func isFirstPartyApiUrl(_ url: URL?) -> Bool {
        guard let host = url?.host?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !host.isEmpty,
              !firstPartyHost.isEmpty else {
            return false
        }
        return host == firstPartyHost
    }

    func applyFirstPartyHeaders(to request: inout URLRequest) {
        // Never leak custom app headers onto external presigned storage URLs (R2/S3).
        guard isFirstPartyApiUrl(request.url) else { return }
        request.setValue(PortalEnvironment.appVersionHeaderValue, forHTTPHeaderField: "X-App-Version")
        request.setValue(PortalEnvironment.appBuildHeaderValue, forHTTPHeaderField: "X-App-Build")
        request.setValue(PortalEnvironment.appIdHeaderValue, forHTTPHeaderField: "X-App-Id")
    }

    private func executeData(
        request: URLRequest,
        step: String,
        allowIdempotentRetry: Bool = false
    ) async throws -> (Int, Data) {
        let maxAttempts = allowIdempotentRetry ? 3 : 1
        let start = Date()
        let endpoint = request.url?.path ?? "-"
        let payloadBytes = request.httpBody?.count
        let retryButtonVerb = allowIdempotentRetry ? "Thử lại" : "Gửi lại"

        for attempt in 1...maxAttempts {
            try Task.checkCancellation()
            var req = request
            // Disable HTTP/3 (QUIC) to prevent Cloudflare alt-svc UDP/QUIC socket drops on mobile networks
            req.assumesHTTP3Capable = false
            applyFirstPartyHeaders(to: &req)
            if attempt > 1 {
                req.setValue("close", forHTTPHeaderField: "Connection")
            }
            if let url = req.url, let cookieHeader = cookieStore.cookieHeaderValue(for: url) {
                req.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
            }

            do {
                let (data, response) = try await session.data(for: req)
                guard let httpResp = response as? HTTPURLResponse else {
                    throw PortalApiError(
                        statusCode: 0,
                        backendCode: "NETWORK_ERROR",
                        message: "Mất kết nối mạng. Vui lòng kiểm tra Internet và bấm \(retryButtonVerb)."
                    )
                }
                if let respUrl = httpResp.url ?? req.url {
                    cookieStore.saveFromResponse(url: respUrl, allHeaderFields: httpResp.allHeaderFields)
                }
                if !(200...299).contains(httpResp.statusCode) {
                    let retryAfter = httpResp.value(forHTTPHeaderField: "Retry-After")
                    let mapped = PortalApiError.mapHttpError(
                        statusCode: httpResp.statusCode,
                        bodyData: data,
                        retryAfterHeader: retryAfter
                    )
                    let diag = makeDiagnostic(
                        step: step,
                        endpoint: endpoint,
                        start: start,
                        status: mapped.statusCode,
                        code: mapped.backendCode,
                        errorClass: nil,
                        payloadBytes: payloadBytes
                    )
                    emitDiagnostic(diag)
                    throw mapped.withDiagnostic(diag)
                }
                return (httpResp.statusCode, data)
            } catch is CancellationError {
                throw CancellationError()
            } catch let apiErr as PortalApiError {
                if apiErr.diagnostic == nil {
                    let diag = makeDiagnostic(
                        step: step,
                        endpoint: endpoint,
                        start: start,
                        status: apiErr.statusCode,
                        code: apiErr.backendCode,
                        errorClass: nil,
                        payloadBytes: payloadBytes
                    )
                    emitDiagnostic(diag)
                    throw apiErr.withDiagnostic(diag)
                }
                throw apiErr
            } catch let urlErr as URLError {
                if urlErr.code == .cancelled || Task.isCancelled {
                    throw CancellationError()
                }
                let canRetry = allowIdempotentRetry
                    && attempt < maxAttempts
                    && Self.transientTransportErrorCodes.contains(urlErr.code)
                if canRetry {
                    let delay = Self.getRetryBackoffNanos[min(attempt - 1, Self.getRetryBackoffNanos.count - 1)]
                    try await Task.sleep(nanoseconds: delay)
                    continue
                }
                let isTimeout = urlErr.code == .timedOut
                let code = isTimeout ? "NETWORK_TIMEOUT" : "NETWORK_ERROR"
                let msg = isTimeout
                    ? "Kết nối tới máy chủ quá thời gian chờ. Vui lòng bấm \(retryButtonVerb)."
                    : (allowIdempotentRetry
                        ? "Không thể kết nối máy chủ. Vui lòng kiểm tra mạng và bấm \(retryButtonVerb)."
                        : "Mất kết nối mạng. Vui lòng kiểm tra Internet và bấm \(retryButtonVerb).")
                let diag = makeDiagnostic(
                    step: step,
                    endpoint: endpoint,
                    start: start,
                    status: 0,
                    code: code,
                    errorClass: "URLError.\(urlErr.code.rawValue)",
                    payloadBytes: payloadBytes
                )
                emitDiagnostic(diag)
                throw PortalApiError(
                    statusCode: 0,
                    backendCode: code,
                    message: msg,
                    diagnostic: diag
                )
            } catch {
                let diag = makeDiagnostic(
                    step: step,
                    endpoint: endpoint,
                    start: start,
                    status: 0,
                    code: "NETWORK_ERROR",
                    errorClass: String(describing: type(of: error)),
                    payloadBytes: payloadBytes
                )
                emitDiagnostic(diag)
                throw PortalApiError(
                    statusCode: 0,
                    backendCode: "NETWORK_ERROR",
                    message: allowIdempotentRetry
                        ? "Không thể kết nối máy chủ. Vui lòng kiểm tra mạng và bấm \(retryButtonVerb)."
                        : "Mất kết nối mạng. Vui lòng kiểm tra Internet và bấm \(retryButtonVerb).",
                    diagnostic: diag
                )
            }
        }

        throw PortalApiError(
            statusCode: 0,
            backendCode: "NETWORK_ERROR",
            message: "Không thể kết nối máy chủ. Vui lòng kiểm tra mạng và bấm \(retryButtonVerb)."
        )
    }

    private func makeDiagnostic(
        step: String,
        endpoint: String,
        start: Date,
        status: Int,
        code: String?,
        errorClass: String?,
        payloadBytes: Int?
    ) -> HttpCallDiagnostic {
        let elapsedMs = max(0, Int(Date().timeIntervalSince(start) * 1000.0))
        return HttpCallDiagnostic(
            timestampUtc: Self.formatUtcIso8601(Date()),
            step: step,
            endpoint: endpoint,
            durationMs: elapsedMs,
            httpStatus: status,
            backendErrorCode: code,
            errorClass: errorClass,
            payloadBytes: payloadBytes
        )
    }

    private func emitDiagnostic(_ diag: HttpCallDiagnostic) {
        let line = diag.toNonPiiLine()
        Self.logger.warning("\(line, privacy: .public)")
        diagnosticHandler?(diag)
    }

    private static func formatUtcIso8601(_ date: Date) -> String {
        let fmt = ISO8601DateFormatter()
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fmt.string(from: date)
    }
}

enum PortalEnvironment {
    static var defaultServerHost: String {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "DEFAULT_SERVER_HOST") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let raw, !raw.isEmpty {
            return raw
        }
        #if DEBUG || UAT_DIAGNOSTICS
        return "x-ai.click"
        #else
        return "hrpartner.vn"
        #endif
    }

    static var defaultBaseUrl: String {
        PortalHttpClient.normalizeBaseUrl(defaultServerHost)
    }

    static var appDisplayName: String {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "APP_DISPLAY_NAME") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (raw?.isEmpty == false ? raw! : "Việc làm HRPartner")
    }

    static var appDisplayVersion: String {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "APP_DISPLAY_VERSION") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (raw?.isEmpty == false ? raw! : "1.0.15.16122026")
    }

    static var appVersionHeaderValue: String {
        if let raw = (Bundle.main.object(forInfoDictionaryKey: "APP_DISPLAY_VERSION") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            return raw
        }
        if let short = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines), !short.isEmpty {
            return short
        }
        return "1.0.15.16122026"
    }

    static var appBuildHeaderValue: String {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (raw?.isEmpty == false ? raw! : "26")
    }

    static var appIdHeaderValue: String {
        let raw = Bundle.main.bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (raw?.isEmpty == false ? raw! : "vn.hrp.jobs")
    }
}

extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
