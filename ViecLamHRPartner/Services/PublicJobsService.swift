import Foundation

final class PublicJobsService {
    private let httpClient: PortalHttpClient

    init(httpClient: PortalHttpClient) {
        self.httpClient = httpClient
    }

    func fetchPublicJobs(query: PublicJobsQuery = PublicJobsQuery()) async throws -> PublicJobsListResult {
        let path = PublicJobsContract.buildListPath(query)
        let json = try await httpClient.getJson(path, step: "public_jobs_list")
        return try PublicJobsContract.parseListEnvelope(json)
    }

    func fetchPublicJobDetail(slug: String) async throws -> PublicJobDetailResult {
        guard PublicJobsContract.isValidJobSlug(slug) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "INVALID_SLUG",
                message: "Đường dẫn tin tuyển dụng không hợp lệ."
            )
        }
        let path = PublicJobsContract.buildDetailPath(slug: slug)
        let json = try await httpClient.getJson(path, step: "public_job_detail")
        return try PublicJobsContract.parseDetailEnvelope(json)
    }

    func submitQuickApply(
        slug: String,
        applicantName: String,
        applicantPhone: String,
        idempotencyKey: String = PublicJobsContract.newIdempotencyKey(),
        refCode: String? = nil,
        campaignId: String? = nil
    ) async throws -> QuickApplySubmitResult {
        guard PublicJobsContract.isValidJobSlug(slug) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "INVALID_SLUG",
                message: "Đường dẫn tin tuyển dụng không hợp lệ."
            )
        }
        let cleanSlug = slug.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = try PublicJobsContract.buildQuickApplyPayload(
            applicantName: applicantName,
            applicantPhone: applicantPhone,
            idempotencyKey: idempotencyKey,
            refCode: refCode,
            campaignId: campaignId
        )
        let (_, json) = try await httpClient.postJson(
            "/api/public/jobs/\(cleanSlug)/apply",
            bodyJson: payload,
            extraHeaders: ["Idempotency-Key": idempotencyKey],
            allowEmptySuccess: false,
            step: "public_job_apply_guest"
        )
        return try PublicJobsContract.parseQuickApplyEnvelope(json)
    }

    func submitWorkerProfileQuickApply(
        slug: String,
        supplementalPhone: String? = nil,
        idempotencyKey: String = PublicJobsContract.newIdempotencyKey(),
        refCode: String? = nil,
        campaignId: String? = nil
    ) async throws -> QuickApplySubmitResult {
        guard PublicJobsContract.isValidJobSlug(slug) else {
            throw PortalApiError(
                statusCode: 400,
                backendCode: "INVALID_SLUG",
                message: "Đường dẫn tin tuyển dụng không hợp lệ."
            )
        }
        let cleanSlug = slug.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = try PublicJobsContract.buildWorkerProfileApplyPayload(
            supplementalPhone: supplementalPhone,
            idempotencyKey: idempotencyKey,
            refCode: refCode,
            campaignId: campaignId
        )
        let (_, json) = try await httpClient.postJson(
            "/api/public/jobs/\(cleanSlug)/apply",
            bodyJson: payload,
            extraHeaders: ["Idempotency-Key": idempotencyKey],
            allowEmptySuccess: false,
            step: "public_job_apply_worker"
        )
        return try PublicJobsContract.parseQuickApplyEnvelope(json)
    }
}
