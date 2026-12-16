import SwiftUI
import UIKit

struct WorkerReferralsView: View {
    let workerService: WorkerPortalService
    var onReferralCodeLoaded: ((String, String) -> Void)? = nil
    var onBack: (() -> Void)? = nil
    let onSessionExpired: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore

    @State private var referralCode: String = ""
    @State private var shareBaseUrl: String = PortalEnvironment.defaultBaseUrl
    @State private var counts: WorkerReferralCounts = .zero
    @State private var items: [WorkerReferralItem] = []
    @State private var activeJobs: [WorkerReferralActiveJob] = []
    @State private var total: Int = 0
    @State private var loading: Bool = true
    @State private var loadingMore: Bool = false
    @State private var loadError: String? = nil

    @State private var copiedFeedback: Bool = false

    @State private var candidateName: String = ""
    @State private var candidatePhone: String = ""
    @State private var selectedBriefId: String = ""
    @State private var note: String = ""
    @State private var submitting: Bool = false
    @State private var formError: String? = nil
    @State private var formSuccess: String? = nil
    @State private var idempotencyKey: String = PublicJobsContract.newIdempotencyKey()
    @State private var lastAttemptFingerprint: String? = nil

    private let pageLimit = 30

    private var portalShareUrl: URL? {
        WorkerReferralContract.buildPortalShareUrl(
            baseUrl: shareBaseUrl,
            referralCode: referralCode
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                headerRow
                referralCodeCard
                countsBar
                directReferralFormCard
                referredListSection
            }
            .padding(16)
        }
        .background(themeStore.palette.background)
        .scrollDismissesKeyboard(.interactively)
        .dismissKeyboardOnTapOutside()
        .refreshable {
            await loadReferrals(reset: true)
        }
        .task {
            await loadReferrals(reset: true)
        }
        .accessibilityIdentifier("worker_referrals_screen")
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            if let onBack {
                Button {
                    HapticsManager.lightImpact()
                    onBack()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                            .font(.caption.weight(.bold))
                        Text("Hồ sơ")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(themeStore.palette.primary)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 36)
                    .background(themeStore.palette.primaryLight, in: Capsule())
                }
                .buttonStyle(HrpPressableButtonStyle())
                .accessibilityIdentifier("worker_referrals_back_button")
            }

            HrpSectionHeading(title: "Giới thiệu bạn bè")
            Spacer(minLength: 0)
        }
    }

    private var referralCodeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mã giới thiệu cá nhân")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SemanticColors.textSecondary)
                    if loading && referralCode.isEmpty {
                        ProgressView().tint(themeStore.palette.primary)
                    } else {
                        Text(referralCode.nilIfEmpty ?? "Đang tải…")
                            .font(.title3.weight(.heavy).monospaced())
                            .foregroundStyle(themeStore.palette.primary)
                            .accessibilityIdentifier("worker_referral_code_text")
                    }
                }
                Spacer()
                Image(systemName: "person.2.fill")
                    .font(.title3)
                    .foregroundStyle(themeStore.palette.primary)
                    .frame(width: 42, height: 42)
                    .background(themeStore.palette.primaryLight, in: Circle())
            }

            Text("Gửi mã hoặc chia sẻ link tin tuyển dụng cho bạn bè. Khi bạn bè đăng ký, hệ thống tự động ghi nhận và cập nhật tiến độ tại đây.")
                .font(.caption)
                .foregroundStyle(SemanticColors.textSecondary)

            if !referralCode.isEmpty {
                HStack(spacing: 8) {
                    Button {
                        UIPasteboard.general.string = referralCode
                        HapticsManager.success()
                        copiedFeedback = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                            copiedFeedback = false
                        }
                    } label: {
                        Label(
                            copiedFeedback ? "Đã sao chép" : "Sao chép mã",
                            systemImage: copiedFeedback ? "checkmark.circle.fill" : "doc.on.doc"
                        )
                        .font(.caption.weight(.bold))
                        .foregroundStyle(copiedFeedback ? SemanticColors.successText : themeStore.palette.primary)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(
                            copiedFeedback ? SemanticColors.successBg : themeStore.palette.primaryLight,
                            in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                        )
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityIdentifier("worker_referral_copy_button")

                    if let url = portalShareUrl {
                        ShareLink(
                            item: url,
                            subject: Text("Việc làm HRPartner"),
                            message: Text("Tham khảo việc làm đang tuyển tại HRPartner qua mã giới thiệu \(referralCode):")
                        ) {
                            Label("Chia sẻ link", systemImage: "square.and.arrow.up")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 42)
                                .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                        .accessibilityIdentifier("worker_referral_share_button")
                    }
                }
            }
        }
        .padding(14)
        .hrpCardSurface()
    }

    private var countsBar: some View {
        HStack(spacing: 8) {
            countTile(label: "Tổng", value: counts.total, tint: SemanticColors.textPrimary)
            countTile(label: "Tiếp nhận", value: counts.submitted, tint: SemanticColors.infoText)
            countTile(label: "Liên hệ", value: counts.contacting, tint: SemanticColors.warningText)
            countTile(label: "Đi làm", value: counts.hired, tint: SemanticColors.successText)
            countTile(label: "Chưa hợp", value: counts.notEligible, tint: SemanticColors.textMuted)
        }
        .padding(10)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusMD)
        .accessibilityIdentifier("worker_referrals_counts_bar")
    }

    private func countTile(label: String, value: Int, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(value)")
                .font(.subheadline.weight(.heavy).monospacedDigit())
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(SemanticColors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    private var directReferralFormCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HrpSectionHeading(title: "Giới thiệu nhanh người quen")

            VStack(alignment: .leading, spacing: 4) {
                Text("Họ và tên bạn bè *")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SemanticColors.textSecondary)
                TextField("VD: Trần Văn B", text: $candidateName)
                    .disabled(submitting)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                            .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                    )
                    .onChange(of: candidateName) { newVal in
                        formError = nil
                        if !newVal.isEmpty { formSuccess = nil }
                    }
                    .accessibilityIdentifier("referral_candidate_name_input")
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Số điện thoại bạn bè *")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SemanticColors.textSecondary)
                TextField("VD: 0912345678", text: $candidatePhone)
                    .keyboardType(.phonePad)
                    .disabled(submitting)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                            .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                    )
                    .onChange(of: candidatePhone) { newVal in
                        formError = nil
                        if !newVal.isEmpty { formSuccess = nil }
                    }
                    .accessibilityIdentifier("referral_candidate_phone_input")
            }

            if !activeJobs.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Tin tuyển dụng quan tâm (Tùy chọn)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SemanticColors.textSecondary)
                    Picker("Tin tuyển dụng", selection: $selectedBriefId) {
                        Text("Giới thiệu chung (chưa chọn tin)").tag("")
                        ForEach(activeJobs) { job in
                            Text("\(job.jobTitle) · \(job.projectName)")
                                .tag(job.briefId)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(themeStore.palette.primary)
                    .disabled(submitting)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                            .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                    )
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Ghi chú (Tùy chọn)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SemanticColors.textSecondary)
                TextField("VD: Có kinh nghiệm đứng máy, đi làm được ngay", text: $note, axis: .vertical)
                    .lineLimit(2...4)
                    .disabled(submitting)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                            .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                    )
                    .accessibilityIdentifier("referral_note_input")
            }

            if let formError {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(SemanticColors.dangerText)
                    Text(formError)
                        .font(.caption)
                        .foregroundStyle(SemanticColors.dangerText)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                        .stroke(SemanticColors.dangerBorder, lineWidth: 0.8)
                )
                .accessibilityIdentifier("referral_form_error_banner")
            }

            if let formSuccess {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(SemanticColors.successText)
                    Text(formSuccess)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SemanticColors.successText)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SemanticColors.successBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                        .stroke(SemanticColors.successBorder, lineWidth: 0.8)
                )
                .accessibilityIdentifier("referral_form_success_banner")
            }

            Button {
                submitReferral()
            } label: {
                HStack(spacing: 8) {
                    if submitting { ProgressView().tint(.white) }
                    Text(submitting ? "Đang gửi giới thiệu…" : "Gửi thông tin giới thiệu")
                        .font(.subheadline.weight(.bold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
            }
            .buttonStyle(HrpPressableButtonStyle())
            .disabled(submitting)
            .accessibilityIdentifier("referral_submit_button")
        }
        .padding(14)
        .hrpCardSurface()
    }

    private var referredListSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HrpSectionHeading(title: "Danh sách đã giới thiệu (\(total))")

            if loading && items.isEmpty {
                ProgressView()
                    .tint(themeStore.palette.primary)
                    .frame(maxWidth: .infinity)
                    .padding(20)
            } else if let loadError, items.isEmpty {
                VStack(spacing: 8) {
                    Text(loadError)
                        .font(.caption)
                        .foregroundStyle(SemanticColors.dangerText)
                        .multilineTextAlignment(.center)
                    Button("Thử lại") {
                        Task { await loadReferrals(reset: true) }
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(themeStore.palette.primary)
                }
                .padding(16)
                .frame(maxWidth: .infinity)
                .hrpCardSurface()
            } else if items.isEmpty {
                Text("Bạn chưa giới thiệu ứng viên nào. Hãy điền form phía trên hoặc chia sẻ link tin tuyển dụng cho bạn bè!")
                    .font(.footnote)
                    .foregroundStyle(SemanticColors.textSecondary)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .hrpCardSurface()
                    .accessibilityIdentifier("worker_referrals_empty")
            } else {
                ForEach(items) { item in
                    WorkerReferralItemCard(item: item)
                }

                if items.count < total {
                    HrpLoadMoreButton(
                        title: "Tải thêm (\(items.count)/\(total))",
                        isLoading: loadingMore
                    ) {
                        Task { await loadReferrals(reset: false) }
                    }
                    .accessibilityIdentifier("worker_referrals_load_more")
                }
            }
        }
    }

    @MainActor
    private func loadReferrals(reset: Bool) async {
        if reset {
            loading = true
            loadError = nil
        } else {
            guard !loadingMore, items.count < total else { return }
            loadingMore = true
        }
        defer {
            loading = false
            loadingMore = false
        }

        let offset = reset ? 0 : items.count
        do {
            let page = try await workerService.fetchReferrals(limit: pageLimit, offset: offset)
            referralCode = page.referralCode
            shareBaseUrl = page.shareBaseUrl
            counts = page.counts
            total = page.total
            if !page.activeJobs.isEmpty || reset {
                activeJobs = page.activeJobs
            }
            if reset {
                items = page.items
            } else {
                var seen = Set(items.map(\.referralId))
                items.append(contentsOf: page.items.filter { seen.insert($0.referralId).inserted })
            }
            if !page.referralCode.isEmpty {
                onReferralCodeLoaded?(page.referralCode, page.shareBaseUrl)
            }
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                onSessionExpired()
                return
            }
            loadError = err.message
        } catch {
            loadError = "Không thể tải danh sách giới thiệu lúc này."
        }
    }

    private func formFingerprint() -> String {
        "\(candidateName.trimmingCharacters(in: .whitespacesAndNewlines))|\(candidatePhone.trimmingCharacters(in: .whitespacesAndNewlines))|\(selectedBriefId)|\(note.trimmingCharacters(in: .whitespacesAndNewlines))"
    }

    @MainActor
    private func submitReferral() {
        guard !submitting else { return }
        formError = nil
        formSuccess = nil

        let fp = formFingerprint()
        if let last = lastAttemptFingerprint, last != fp {
            idempotencyKey = PublicJobsContract.newIdempotencyKey()
        }
        lastAttemptFingerprint = fp
        let reqKey = idempotencyKey

        submitting = true
        Task {
            defer { submitting = false }
            do {
                let res = try await workerService.createReferral(
                    candidateName: candidateName,
                    candidatePhone: candidatePhone,
                    briefId: selectedBriefId.nilIfEmpty,
                    note: note.nilIfEmpty,
                    idempotencyKey: reqKey
                )
                candidateName = ""
                candidatePhone = ""
                selectedBriefId = ""
                note = ""
                lastAttemptFingerprint = nil
                idempotencyKey = PublicJobsContract.newIdempotencyKey()
                formSuccess = res.idempotentReplay
                    ? "Thông tin giới thiệu đã được ghi nhận trước đó cho \(res.referral.candidateName)."
                    : "Đã ghi nhận giới thiệu \(res.referral.candidateName) (\(res.referral.candidatePhoneMasked)). Bộ phận tuyển dụng sẽ sớm liên hệ!"
                HapticsManager.success()
                await loadReferrals(reset: true)
            } catch is CancellationError {
                return
            } catch let err as PortalApiError {
                if err.isSessionExpired {
                    onSessionExpired()
                    return
                }
                formError = err.message
                HapticsManager.error()
            } catch {
                formError = "Không thể gửi thông tin giới thiệu lúc này."
                HapticsManager.error()
            }
        }
    }
}

private func referralStatusColors(_ rawStatus: String) -> (bg: Color, fg: Color, border: Color) {
    switch rawStatus.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
    case "SUBMITTED":
        return (SemanticColors.infoBg, SemanticColors.infoText, SemanticColors.infoBorder)
    case "CONTACTING":
        return (SemanticColors.warningBg, SemanticColors.warningText, SemanticColors.warningBorder)
    case "HIRED":
        return (SemanticColors.successBg, SemanticColors.successText, SemanticColors.successBorder)
    case "NOT_ELIGIBLE":
        return (SemanticColors.surfaceMuted, SemanticColors.textSecondary, SemanticColors.borderSubtle)
    default:
        return (SemanticColors.surfaceMuted, SemanticColors.textSecondary, SemanticColors.borderSubtle)
    }
}

private struct WorkerReferralItemCard: View {
    let item: WorkerReferralItem
    @EnvironmentObject private var themeStore: ThemeStore

    var body: some View {
        let style = referralStatusColors(item.progressStatus)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.candidateName)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(SemanticColors.textPrimary)
                    Text(item.candidatePhoneMasked)
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(SemanticColors.textSecondary)
                }
                Spacer()
                HrpStatusBadge(
                    text: WorkerReferralProgressStatus.displayLabel(forRaw: item.progressStatus),
                    containerColor: style.bg,
                    contentColor: style.fg,
                    borderColor: style.border
                )
            }

            HStack(spacing: 6) {
                HrpStatusBadge(
                    text: WorkerReferralContract.formatSourceModeVi(item.sourceMode),
                    containerColor: themeStore.palette.primaryLight,
                    contentColor: themeStore.palette.primaryDark
                )
                Spacer()
                Text(AttendanceDateUtils.formatTimestampVi(item.createdAt))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(SemanticColors.textMuted)
            }

            if let jobOrProject = [item.jobTitle, item.projectName].compactMap({ $0?.nilIfEmpty }).joined(separator: " · ").nilIfEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "briefcase")
                        .font(.caption2)
                        .foregroundStyle(SemanticColors.textMuted)
                    Text(jobOrProject)
                        .font(.caption)
                        .foregroundStyle(SemanticColors.textSecondary)
                        .lineLimit(2)
                }
            }

            if let note = item.note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(SemanticColors.textMuted)
                    .lineLimit(2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hrpCardSurface()
        .accessibilityIdentifier("worker_referral_card_\(item.referralId)")
    }
}
