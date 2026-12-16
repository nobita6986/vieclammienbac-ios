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
                if let onBack {
                    Button {
                        HapticsManager.lightImpact()
                        onBack()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                                .font(.caption.weight(.bold))
                            Text("Quay lại Hồ sơ")
                                .font(.caption.weight(.bold))
                        }
                        .foregroundStyle(themeStore.palette.primary)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 36)
                        .background(themeStore.palette.primaryLight, in: Capsule())
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityIdentifier("worker_referrals_back_button")
                }

                referralHeroCard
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

    private var referralHeroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Giới thiệu bạn bè")
                .font(.title3.weight(.heavy))
                .foregroundStyle(SemanticColors.textPrimary)

            Text("Gửi mã hoặc link việc làm cho người quen. Công ty sẽ liên hệ và báo kết quả ngay tại đây.")
                .font(.subheadline)
                .foregroundStyle(SemanticColors.textSecondary)

            VStack(spacing: 4) {
                Text("Mã giới thiệu của bạn")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SemanticColors.textSecondary)
                if loading && referralCode.isEmpty {
                    ProgressView().tint(themeStore.palette.primary)
                        .padding(.vertical, 6)
                } else {
                    Text(referralCode.nilIfEmpty ?? "Đang tải…")
                        .font(.system(size: 28, weight: .heavy, design: .monospaced))
                        .foregroundStyle(themeStore.palette.primary)
                        .minimumScaleFactor(0.8)
                        .lineLimit(1)
                        .accessibilityIdentifier("worker_referral_code_text")
                }
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .background(themeStore.palette.primaryLight.opacity(0.65), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(themeStore.palette.primary.opacity(0.3), lineWidth: 1)
            )

            if !referralCode.isEmpty {
                HStack(spacing: 10) {
                    Button {
                        UIPasteboard.general.string = referralCode
                        HapticsManager.success()
                        copiedFeedback = true
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 2_000_000_000)
                            copiedFeedback = false
                        }
                    } label: {
                        Label(
                            copiedFeedback ? "Đã sao chép" : "Sao chép mã",
                            systemImage: copiedFeedback ? "checkmark.circle.fill" : "doc.on.doc"
                        )
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(copiedFeedback ? SemanticColors.successText : themeStore.palette.primary)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(
                            copiedFeedback ? SemanticColors.successBg : themeStore.palette.primaryLight,
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityIdentifier("worker_referral_copy_button")

                    if let url = portalShareUrl {
                        ShareLink(
                            item: url,
                            subject: Text("Việc làm HRPartner"),
                            message: Text("Xem việc làm đang tuyển tại HRPartner qua mã giới thiệu \(referralCode):")
                        ) {
                            Label("Chia sẻ link", systemImage: "square.and.arrow.up")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .accessibilityIdentifier("worker_referral_share_button")
                    }
                }
            }
        }
        .padding(16)
        .hrpCardSurface()
    }

    private var directReferralFormCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Gửi thông tin bạn bè")
                .font(.headline.weight(.bold))
                .foregroundStyle(SemanticColors.textPrimary)

            VStack(alignment: .leading, spacing: 5) {
                Text("Tên bạn bè")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SemanticColors.textPrimary)
                TextField("Ví dụ: Trần Văn B", text: $candidateName)
                    .disabled(submitting)
                    .font(.body)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 48)
                    .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(SemanticColors.borderSubtle, lineWidth: 0.9)
                    )
                    .onChange(of: candidateName) { newVal in
                        formError = nil
                        if !newVal.isEmpty { formSuccess = nil }
                    }
                    .accessibilityIdentifier("referral_candidate_name_input")
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("Số điện thoại")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SemanticColors.textPrimary)
                TextField("Ví dụ: 0912345678", text: $candidatePhone)
                    .keyboardType(.phonePad)
                    .disabled(submitting)
                    .font(.body)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 48)
                    .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(SemanticColors.borderSubtle, lineWidth: 0.9)
                    )
                    .onChange(of: candidatePhone) { newVal in
                        formError = nil
                        if !newVal.isEmpty { formSuccess = nil }
                    }
                    .accessibilityIdentifier("referral_candidate_phone_input")
            }

            if !activeJobs.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Việc làm (không bắt buộc)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SemanticColors.textPrimary)
                    Picker("Việc làm", selection: $selectedBriefId) {
                        Text("Để công ty tư vấn việc phù hợp").tag("")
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
                    .frame(minHeight: 48)
                    .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(SemanticColors.borderSubtle, lineWidth: 0.9)
                    )
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("Ghi chú (không bắt buộc)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SemanticColors.textPrimary)
                TextField("Ví dụ: Đi làm được ngay, muốn làm ca ngày", text: $note, axis: .vertical)
                    .lineLimit(2...4)
                    .disabled(submitting)
                    .font(.subheadline)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
                    .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(SemanticColors.borderSubtle, lineWidth: 0.9)
                    )
                    .accessibilityIdentifier("referral_note_input")
            }

            if let formError {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(SemanticColors.dangerText)
                    Text(formError)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(SemanticColors.dangerText)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(SemanticColors.dangerBorder, lineWidth: 0.8)
                )
                .accessibilityIdentifier("referral_form_error_banner")
            }

            if let formSuccess {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(SemanticColors.successText)
                    Text(formSuccess)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(SemanticColors.successText)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SemanticColors.successBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(SemanticColors.successBorder, lineWidth: 0.8)
                )
                .accessibilityIdentifier("referral_form_success_banner")
            }

            Button {
                submitReferral()
            } label: {
                HStack(spacing: 8) {
                    if submitting { ProgressView().tint(.white) }
                    Text(submitting ? "Đang gửi…" : "Gửi giới thiệu")
                        .font(.body.weight(.bold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(HrpPressableButtonStyle())
            .disabled(submitting)
            .accessibilityIdentifier("referral_submit_button")
        }
        .padding(16)
        .hrpCardSurface()
    }

    private var referredListSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HrpSectionHeading(title: "Bạn bè đã giới thiệu (\(total))")

            if counts.total > 0 {
                HStack(spacing: 8) {
                    countTile(label: "Đã gửi", value: counts.submitted, tint: SemanticColors.infoText)
                    countTile(label: "Đã liên hệ", value: counts.contacting, tint: SemanticColors.warningText)
                    countTile(label: "Đã đi làm", value: counts.hired, tint: SemanticColors.successText)
                    countTile(label: "Chưa phù hợp", value: counts.notEligible, tint: SemanticColors.textMuted)
                }
                .padding(12)
                .hrpCardSurface(cornerRadius: 14)
                .accessibilityIdentifier("worker_referrals_counts_bar")
            }

            if loading && items.isEmpty {
                ProgressView()
                    .tint(themeStore.palette.primary)
                    .frame(maxWidth: .infinity)
                    .padding(20)
            } else if let loadError, items.isEmpty {
                VStack(spacing: 8) {
                    Text(loadError)
                        .font(.subheadline)
                        .foregroundStyle(SemanticColors.dangerText)
                        .multilineTextAlignment(.center)
                    Button("Thử lại") {
                        Task { await loadReferrals(reset: true) }
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(themeStore.palette.primary)
                }
                .padding(16)
                .frame(maxWidth: .infinity)
                .hrpCardSurface()
            } else if items.isEmpty {
                Text("Chưa có ai được giới thiệu. Hãy nhập tên & số điện thoại bạn bè ở trên hoặc chia sẻ link cho người quen nhé.")
                    .font(.subheadline)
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
                        title: "Xem thêm (\(items.count)/\(total))",
                        isLoading: loadingMore
                    ) {
                        Task { await loadReferrals(reset: false) }
                    }
                    .accessibilityIdentifier("worker_referrals_load_more")
                }
            }
        }
    }

    private func countTile(label: String, value: Int, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(value)")
                .font(.subheadline.weight(.heavy).monospacedDigit())
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(SemanticColors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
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
            loadError = "Không tải được danh sách giới thiệu lúc này."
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
                    ? "Bạn đã gửi thông tin của \(res.referral.candidateName) trước đó rồi."
                    : "Đã gửi thành công cho \(res.referral.candidateName) (\(res.referral.candidatePhoneMasked)). Công ty sẽ liên hệ sớm!"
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
                formError = "Chưa gửi được lúc này. Bạn thử lại nhé."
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
                        .font(.footnote.weight(.semibold).monospacedDigit())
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

            if let jobOrProject = [item.jobTitle, item.projectName].compactMap({ $0?.nilIfEmpty }).joined(separator: " · ").nilIfEmpty {
                HStack(spacing: 5) {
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

            HStack(spacing: 6) {
                Text(WorkerReferralContract.formatSourceModeVi(item.sourceMode))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(themeStore.palette.primaryDark)
                Spacer()
                Text(AttendanceDateUtils.formatTimestampVi(item.createdAt))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(SemanticColors.textMuted)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hrpCardSurface()
        .accessibilityIdentifier("worker_referral_card_\(item.referralId)")
    }
}
