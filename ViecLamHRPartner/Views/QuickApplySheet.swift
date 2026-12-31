import SwiftUI

struct QuickApplySheet: View {
    let target: PublicJobItem
    let service: PublicJobsService
    let workerActor: PortalActor?
    var incomingRefCode: String? = nil
    var incomingCampaignId: String? = nil
    var portalBaseUrl: String = PortalEnvironment.defaultBaseUrl
    let onSessionExpired: () -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var themeStore: ThemeStore

    @State private var nameInput: String = ""
    @State private var phoneInput: String = ""
    @State private var needSupplementalPhone: Bool = false
    @State private var nameError: String? = nil
    @State private var phoneError: String? = nil
    @State private var serverError: String? = nil
    @State private var serverErrorField: String? = nil
    @State private var submitting: Bool = false
    @State private var submitResult: QuickApplySubmitResult? = nil
    @State private var idempotencyKey: String = PublicJobsContract.newIdempotencyKey()
    @State private var lastCompletedFingerprint: String? = nil

    private var isWorkerMode: Bool { workerActor?.isWorker == true }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(target.general.customerName)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(SemanticColors.textPrimary)
                        Text("\(target.location.industrialParkName) · \(target.location.provinceName)")
                            .font(.caption)
                            .foregroundStyle(SemanticColors.textSecondary)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .hrpMutedTile()

                    if let refCode = incomingRefCode?.nilIfEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "person.2.fill")
                                .font(.caption)
                                .foregroundStyle(themeStore.palette.primary)
                            Text("Áp dụng mã giới thiệu: \(refCode)")
                                .font(.caption.weight(.semibold).monospaced())
                                .foregroundStyle(themeStore.palette.primaryDark)
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(themeStore.palette.primaryLight, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        .accessibilityIdentifier("quick_apply_ref_code_badge")
                    }

                    if let worker = workerActor, isWorkerMode {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Ứng tuyển bằng hồ sơ NLĐ")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(themeStore.palette.primary)
                            Text(worker.displayName)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(SemanticColors.textPrimary)
                            if let cccd = worker.workerAccount?.cccdDisplay {
                                Text("CCCD: \(cccd)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(SemanticColors.textSecondary)
                            }
                            Text(
                                needSupplementalPhone
                                    ? "Vui lòng bổ sung số điện thoại để hệ thống tiếp nhận đơn ứng tuyển."
                                    : "Hệ thống sẽ sử dụng họ tên và số điện thoại đã lưu trong hồ sơ NLĐ của bạn."
                            )
                            .font(.caption)
                            .foregroundStyle(SemanticColors.textSecondary)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .hrpMutedTile()
                        .accessibilityIdentifier("worker_quick_apply_profile_card")
                    }

                    if !isWorkerMode {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Họ và tên")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(SemanticColors.textSecondary)
                            TextField("VD: Nguyễn Văn A", text: $nameInput)
                                .disabled(submitting)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 46)
                                .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                        .stroke(nameError != nil || serverErrorField == "applicant_name" ? SemanticColors.dangerBorder : SemanticColors.borderSubtle, lineWidth: 0.8)
                                )
                                .onChange(of: nameInput) { _ in
                                    nameError = nil
                                    if serverErrorField == "applicant_name" { serverError = nil; serverErrorField = nil }
                                    invalidateResultIfFingerprintChanged()
                                }
                                .accessibilityIdentifier("quick_apply_name_input")
                            if let nameError {
                                Text(nameError)
                                    .font(.caption)
                                    .foregroundStyle(SemanticColors.dangerText)
                            }
                        }
                    }

                    if !isWorkerMode || needSupplementalPhone {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(isWorkerMode ? "Số điện thoại bổ sung" : "Số điện thoại")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(SemanticColors.textSecondary)
                            TextField("VD: 0912345678", text: $phoneInput)
                                .keyboardType(.phonePad)
                                .disabled(submitting)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 46)
                                .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                        .stroke(phoneError != nil || serverErrorField == "applicant_phone" ? SemanticColors.dangerBorder : SemanticColors.borderSubtle, lineWidth: 0.8)
                                )
                                .onChange(of: phoneInput) { _ in
                                    phoneError = nil
                                    if serverErrorField == "applicant_phone" { serverError = nil; serverErrorField = nil }
                                    invalidateResultIfFingerprintChanged()
                                }
                                .accessibilityIdentifier("quick_apply_phone_input")
                            if let phoneError {
                                Text(phoneError)
                                    .font(.caption)
                                    .foregroundStyle(SemanticColors.dangerText)
                            }
                        }
                    }

                    if let serverError {
                        Text(serverError)
                            .font(.caption)
                            .foregroundStyle(SemanticColors.dangerText)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                    .stroke(SemanticColors.dangerBorder, lineWidth: 0.8)
                            )
                            .accessibilityIdentifier("quick_apply_error_box")
                    }

                    if let result = submitResult {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(SemanticColors.successText)
                                Text("Đã tiếp nhận hồ sơ ứng tuyển")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(SemanticColors.successText)
                            }
                            Text("Mã hồ sơ: \(result.applicationId)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(SemanticColors.successText)
                            if result.idempotentReplay {
                                Text("Đã ghi nhận trước đó (không tạo trùng đơn)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(SemanticColors.successText)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.successBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                .stroke(SemanticColors.successBorder, lineWidth: 0.8)
                        )
                        .accessibilityIdentifier("quick_apply_success_card")
                    }
                }
                .padding(16)
            }
            .background(themeStore.palette.background)
            .scrollDismissesKeyboard(.interactively)
            .dismissKeyboardOnTapOutside()
            .navigationTitle(isWorkerMode ? "Xác nhận ứng tuyển" : "Ứng tuyển nhanh")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    HStack(spacing: 10) {
                        Button {
                            dismiss()
                        } label: {
                            Text("Đóng")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(SemanticColors.textPrimary)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 48)
                                .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                        .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                                )
                        }
                        .disabled(submitting)
                        .accessibilityIdentifier("quick_apply_close_button")

                        Button {
                            submit()
                        } label: {
                            HStack(spacing: 8) {
                                if submitting { ProgressView().tint(.white) }
                                Text(submitting ? "Đang gửi…" : "Gửi đơn ứng tuyển")
                                    .font(.subheadline.weight(.bold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .disabled(submitting)
                        .accessibilityIdentifier("quick_apply_submit_button")
                    }

                    QuickApplyPrivacyConsentNotice(baseUrl: portalBaseUrl)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
                .overlay(alignment: .top) {
                    Rectangle().fill(SemanticColors.borderSubtle.opacity(0.85)).frame(height: 0.5)
                }
            }
        }
        .hrpSheetPresentation(detents: [.medium, .large])
        .accessibilityIdentifier("quick_apply_dialog")
    }

    private func currentFingerprint() -> String {
        let normName = isWorkerMode ? "worker" : (PublicJobsContract.normalizeApplicantName(nameInput) ?? "")
        let normPhone = PublicJobsContract.normalizeVietnamPhone(phoneInput) ?? ""
        let normRef = incomingRefCode?.nilIfEmpty ?? ""
        let normCampaign = PublicJobsContract.sanitizeCampaignId(incomingCampaignId) ?? ""
        return "\(target.publicSlug)|\(normName)|\(normPhone)|\(normRef)|\(normCampaign)"
    }

    private func invalidateResultIfFingerprintChanged() {
        if let last = lastCompletedFingerprint, last != currentFingerprint() {
            submitResult = nil
        }
    }

    private func submit() {
        guard !submitting else { return }
        nameError = nil
        phoneError = nil
        serverError = nil
        serverErrorField = nil

        if isWorkerMode {
            let supplemental: String?
            if needSupplementalPhone {
                guard let normalized = PublicJobsContract.normalizeVietnamPhone(phoneInput) else {
                    phoneError = "Số điện thoại Việt Nam chưa hợp lệ (VD: 0912345678 hoặc +84912345678)."
                    HapticsManager.warning()
                    return
                }
                supplemental = normalized
            } else {
                supplemental = nil
            }
            let fp = currentFingerprint()
            if let last = lastCompletedFingerprint, last != fp {
                idempotencyKey = PublicJobsContract.newIdempotencyKey()
            }
            let keyForReq = idempotencyKey
            submitting = true
            Task {
                defer { submitting = false }
                do {
                    let result = try await service.submitWorkerProfileQuickApply(
                        slug: target.publicSlug,
                        supplementalPhone: supplemental,
                        idempotencyKey: keyForReq,
                        refCode: incomingRefCode,
                        campaignId: incomingCampaignId
                    )
                    submitResult = result
                    lastCompletedFingerprint = fp
                    HapticsManager.success()
                } catch let err as PortalApiError {
                    if err.isSessionExpired {
                        dismiss()
                        onSessionExpired()
                        return
                    }
                    if err.statusCode == 422 && err.field == "applicant_phone" {
                        needSupplementalPhone = true
                        serverError = "Hồ sơ của bạn chưa có số điện thoại. Vui lòng bổ sung số điện thoại để hoàn tất."
                    } else {
                        serverError = err.message
                    }
                    serverErrorField = err.field
                    HapticsManager.error()
                } catch {
                    serverError = PublicJobsContract.errorPublicJobsUnavailable
                    HapticsManager.error()
                }
            }
            return
        }

        let normName = PublicJobsContract.normalizeApplicantName(nameInput)
        let normPhone = PublicJobsContract.normalizeVietnamPhone(phoneInput)
        if normName == nil {
            nameError = "Họ và tên phải từ 2 đến 120 ký tự và không chứa ký tự điều khiển."
        }
        if normPhone == nil {
            phoneError = "Số điện thoại Việt Nam chưa hợp lệ (VD: 0912345678 hoặc +84912345678)."
        }
        guard let validName = normName, let validPhone = normPhone else {
            HapticsManager.warning()
            return
        }

        let fp = currentFingerprint()
        if let last = lastCompletedFingerprint, last != fp {
            idempotencyKey = PublicJobsContract.newIdempotencyKey()
        }
        let keyForReq = idempotencyKey
        submitting = true
        Task {
            defer { submitting = false }
            do {
                let result = try await service.submitQuickApply(
                    slug: target.publicSlug,
                    applicantName: validName,
                    applicantPhone: validPhone,
                    idempotencyKey: keyForReq,
                    refCode: incomingRefCode,
                    campaignId: incomingCampaignId
                )
                submitResult = result
                lastCompletedFingerprint = fp
                HapticsManager.success()
            } catch let err as PortalApiError {
                serverError = err.message
                serverErrorField = err.field
                HapticsManager.error()
            } catch {
                serverError = PublicJobsContract.errorPublicJobsUnavailable
                HapticsManager.error()
            }
        }
    }
}
