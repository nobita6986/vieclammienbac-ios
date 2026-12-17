import SwiftUI

struct PublicJobDetailSheet: View {
    let slug: String
    let service: PublicJobsService
    var referralShareUrl: URL? = nil
    var referralCode: String? = nil
    var incomingRefCode: String? = nil
    let onSelectRelatedSlug: (String) -> Void
    let onQuickApply: (PublicJobItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var themeStore: ThemeStore

    @State private var detail: PublicJobDetailResult? = nil
    @State private var loading: Bool = true
    @State private var errorMessage: String? = nil

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    VStack(spacing: 12) {
                        ProgressView().tint(themeStore.palette.primary)
                        Text("Đang tải chi tiết công việc…")
                            .font(.footnote)
                            .foregroundStyle(SemanticColors.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(themeStore.palette.background)
                } else if let errorMessage {
                    VStack(spacing: 12) {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(SemanticColors.dangerText)
                            .multilineTextAlignment(.center)
                        Button {
                            Task { await load() }
                        } label: {
                            Text("Thử lại")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 20)
                                .frame(minHeight: 44)
                                .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(themeStore.palette.background)
                } else if let item = detail?.item {
                    detailScroll(item: item, related: detail?.relatedItems ?? [])
                }
            }
            .navigationTitle(detail?.item.general.customerName ?? "Chi tiết công việc")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
                if let shareUrl = effectiveShareUrl(for: detail?.item) {
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(
                            item: shareUrl,
                            subject: Text(detail?.item.general.customerName ?? "Việc làm HRPartner"),
                            message: Text("Tham khảo tin tuyển dụng tại HRPartner:")
                        ) {
                            Label("Giới thiệu bạn bè", systemImage: "square.and.arrow.up")
                                .font(.caption.weight(.bold))
                        }
                        .accessibilityIdentifier("public_job_detail_refer_toolbar_button")
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Đóng")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(SemanticColors.textPrimary)
                            .frame(minWidth: 92, minHeight: 48)
                            .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                            )
                    }
                    .accessibilityIdentifier("public_job_detail_bottom_close_button")

                    Button {
                        if let item = detail?.item {
                            HapticsManager.lightImpact()
                            onQuickApply(item)
                        }
                    } label: {
                        Text("Ứng tuyển ngay")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .disabled(detail?.item == nil || loading)
                    .accessibilityIdentifier("public_job_detail_quick_apply_button")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
                .overlay(alignment: .top) {
                    Rectangle().fill(SemanticColors.borderSubtle.opacity(0.85)).frame(height: 0.5)
                }
            }
        }
        .task(id: slug) {
            await load()
        }
        .hrpSheetPresentation(detents: [.medium, .large])
        .accessibilityIdentifier("public_job_detail_dialog")
    }

    @ViewBuilder
    private func detailScroll(item: PublicJobItem, related: [PublicJobItem]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let refCode = incomingRefCode?.nilIfEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "person.2.fill")
                            .font(.caption)
                            .foregroundStyle(themeStore.palette.primary)
                        Text("Mã giới thiệu \(refCode) sẽ tự động áp dụng khi bạn ứng tuyển.")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(themeStore.palette.primaryDark)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(themeStore.palette.primaryLight, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    .accessibilityIdentifier("public_job_detail_incoming_ref_banner")
                }

                if let shareUrl = effectiveShareUrl(for: item) {
                    ShareLink(
                        item: shareUrl,
                        subject: Text(item.general.customerName),
                        message: Text("Tham khảo việc làm \(item.general.customerName) tại HRPartner:")
                    ) {
                        HStack(spacing: 8) {
                            Image(systemName: "person.2.fill")
                                .foregroundStyle(themeStore.palette.primary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Giới thiệu bạn bè tin này")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(themeStore.palette.primaryDark)
                                Text("Chia sẻ link gắn mã giới thiệu cá nhân của bạn")
                                    .font(.caption)
                                    .foregroundStyle(SemanticColors.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "square.and.arrow.up")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(themeStore.palette.primary)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(themeStore.palette.primaryLight.opacity(0.75), in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                                .stroke(themeStore.palette.primary.opacity(0.35), lineWidth: 0.9)
                        )
                    }
                    .accessibilityIdentifier("public_job_detail_refer_share_card")
                }

                // Khối 1: Thông tin chung & Mức lương nổi bật
                VStack(alignment: .leading, spacing: 10) {
                    Text(item.general.customerName)
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(themeStore.palette.primary)

                    HStack(spacing: 6) {
                        Image(systemName: "mappin.and.ellipse")
                            .foregroundStyle(themeStore.palette.primary)
                        Text("\(item.location.industrialParkName) · \(item.location.provinceName)")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(SemanticColors.textSecondary)
                    }

                    if item.incomeRangeDisplay != nil || item.baseSalaryDisplay != nil || item.compensation.salaryAdvanceAvailable {
                        VStack(alignment: .leading, spacing: 4) {
                            if let income = item.incomeRangeDisplay {
                                Text("Thu nhập TB: \(income)")
                                    .font(.headline.weight(.heavy).monospacedDigit())
                                    .foregroundStyle(SemanticColors.heroIncomeText)
                            }
                            if let base = item.baseSalaryDisplay {
                                Text("Lương cơ bản: \(base)")
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(SemanticColors.successText)
                            }
                            if item.compensation.salaryAdvanceAvailable {
                                let advText = PublicJobsContract.formatVnd(item.compensation.salaryAdvanceAmountVnd)
                                    .map { "Hỗ trợ ứng lương đến \($0)" } ?? "Có hỗ trợ ứng lương"
                                HrpStatusBadge(
                                    text: advText,
                                    icon: "banknote",
                                    containerColor: SemanticColors.infoBg,
                                    contentColor: SemanticColors.infoText,
                                    borderColor: SemanticColors.infoBorder
                                )
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.heroIncomeBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                .stroke(SemanticColors.heroIncomeBorder, lineWidth: 0.8)
                        )
                    }

                    if let phone = item.contactPhone?.nilIfEmpty {
                        PublicJobContactRow(
                            label: item.contactDisplayLabel,
                            phoneDisplay: phone,
                            telUrl: item.contactTelUrl,
                            compact: false,
                            callButtonId: "public_job_detail_contact_call"
                        )
                    }

                    FlowWrapLayout(spacing: 6) {
                        if let headcount = PublicJobsContract.formatHeadcount(item.general.expectedHeadcount) {
                            HrpStatusBadge(
                                text: "SL: \(headcount)",
                                containerColor: themeStore.palette.primaryLight,
                                contentColor: themeStore.palette.primaryDark
                            )
                        }
                        HrpStatusBadge(
                            text: item.shiftPatternDisplay,
                            containerColor: SemanticColors.surfaceMuted,
                            contentColor: SemanticColors.textPrimary,
                            borderColor: SemanticColors.borderSubtle
                        )
                        if let age = item.ageRangeDisplay {
                            HrpStatusBadge(
                                text: "Tuổi \(age)",
                                containerColor: SemanticColors.surfaceMuted,
                                contentColor: SemanticColors.textSecondary,
                                borderColor: SemanticColors.borderSubtle
                            )
                        }
                        HrpStatusBadge(
                            text: item.genderDisplay,
                            containerColor: SemanticColors.surfaceMuted,
                            contentColor: SemanticColors.textSecondary,
                            borderColor: SemanticColors.borderSubtle
                        )
                        ForEach(item.general.laborTypes) { lt in
                            HrpStatusBadge(
                                text: lt.displayName,
                                containerColor: SemanticColors.surfaceMuted,
                                contentColor: SemanticColors.textPrimary,
                                borderColor: SemanticColors.borderSubtle
                            )
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Mô tả công việc")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(SemanticColors.textSecondary)
                        Text(item.general.jobDescription)
                            .font(.subheadline)
                            .foregroundStyle(SemanticColors.textPrimary)
                    }

                    if let shiftDetails = item.general.shiftDetails {
                        detailRow("Chi tiết ca làm", value: shiftDetails)
                    }
                    if let env = item.environmentDisplay {
                        detailRow("Môi trường", value: env)
                    }
                    if let posture = item.workPosturesDisplay {
                        detailRow("Tư thế làm việc", value: posture)
                    }
                    if let industry = item.general.manufacturingIndustry {
                        detailRow("Ngành nghề", value: industry)
                    }
                    if let origin = item.general.investmentOrigin {
                        detailRow("Vốn đầu tư", value: origin)
                    }
                    if let schedule = item.general.supplyScheduleText {
                        detailRow("Lịch tuyển / đi làm", value: schedule)
                    }
                }
                .padding(14)
                .hrpCardSurface()

                // Khối 2: Yêu cầu ứng viên
                VStack(alignment: .leading, spacing: 8) {
                    HrpSectionHeading(title: "Yêu cầu ứng viên")
                    if let age = item.ageRangeDisplay {
                        detailRow("Độ tuổi", value: age)
                    }
                    detailRow("Giới tính", value: item.genderDisplay)
                    detailRow("Học vấn tối thiểu", value: item.educationDisplay)
                    detailRow(
                        "Kinh nghiệm",
                        value: item.candidate.experienceRequired ? (item.candidate.experienceDetails ?? "Có yêu cầu") : "Không yêu cầu kinh nghiệm"
                    )
                    detailRow("Nhận người từng làm", value: item.candidate.acceptFormerCustomerWorkers ? "Có tiếp nhận" : "Không tiếp nhận")
                    if let test = item.candidate.entryAssessmentText {
                        detailRow("Đánh giá đầu vào", value: test)
                    }
                    if let other = item.candidate.otherRequirementsText {
                        detailRow("Yêu cầu khác", value: other)
                    }
                }
                .padding(14)
                .hrpCardSurface()

                // Khối 3: Phụ cấp & Chế độ lương (chỉ hiện các dòng có dữ liệu thật)
                let allowanceRows = buildAllowanceRows(item)
                if !allowanceRows.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HrpSectionHeading(title: "Phụ cấp & Chế độ lương")
                        ForEach(Array(allowanceRows.enumerated()), id: \.offset) { idx, row in
                            detailRow(row.label, value: row.value, subNote: row.note)
                            if idx < allowanceRows.count - 1 {
                                Divider().overlay(SemanticColors.borderSubtle.opacity(0.6))
                            }
                        }
                    }
                    .padding(14)
                    .hrpCardSurface()
                }

                // Khối 4: Đơn giá theo ca / Tăng ca — ẨN HOÀN TOÀN nếu tất cả các trường đều null
                let shiftRateRows = item.nonEmptyShiftRateRows
                if !shiftRateRows.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HrpSectionHeading(title: "Đơn giá theo ca / Tăng ca")
                        ForEach(Array(shiftRateRows.enumerated()), id: \.offset) { idx, row in
                            detailRow(row.label, value: row.value)
                            if idx < shiftRateRows.count - 1 {
                                Divider().overlay(SemanticColors.borderSubtle.opacity(0.6))
                            }
                        }
                    }
                    .padding(14)
                    .hrpCardSurface()
                    .accessibilityIdentifier("public_job_detail_shift_rates_card")
                }

                // Khối 5: Hồ sơ cần chuẩn bị
                let docItems = buildRequiredDocumentRows(item.documents)
                if !docItems.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HrpSectionHeading(title: "Hồ sơ cần chuẩn bị")
                        ForEach(docItems, id: \.self) { docLabel in
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(SemanticColors.successText)
                                Text(docLabel)
                                    .font(.footnote)
                                    .foregroundStyle(SemanticColors.textPrimary)
                            }
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .hrpCardSurface()
                }

                if !related.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HrpSectionHeading(title: "Việc làm liên quan")
                        ForEach(related) { rel in
                            Button {
                                HapticsManager.lightImpact()
                                onSelectRelatedSlug(rel.publicSlug)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(rel.general.customerName)
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(SemanticColors.textPrimary)
                                        Text("\(rel.location.industrialParkName) · \(rel.location.provinceName)")
                                            .font(.caption2)
                                            .foregroundStyle(SemanticColors.textSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundStyle(SemanticColors.textMuted)
                                }
                                .padding(10)
                                .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)
                            }
                            .buttonStyle(HrpPressableButtonStyle())
                        }
                    }
                    .padding(14)
                    .hrpCardSurface()
                }
            }
            .padding(16)
        }
        .background(themeStore.palette.background)
    }

    private func detailRow(_ label: String, value: String, subNote: String? = nil) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(SemanticColors.textSecondary)
                if let subNote {
                    Text(subNote)
                        .font(.caption2)
                        .foregroundStyle(SemanticColors.textMuted)
                }
            }
            Spacer(minLength: 8)
            Text(value)
                .font(.footnote.weight(.bold).monospacedDigit())
                .foregroundStyle(SemanticColors.textPrimary)
                .multilineTextAlignment(.trailing)
        }
    }

    private func buildAllowanceRows(_ item: PublicJobItem) -> [(label: String, value: String, note: String?)] {
        let comp = item.compensation
        var rows: [(String, String, String?)] = []
        if let v = PublicJobsContract.formatVnd(comp.baseSalaryVnd) {
            rows.append(("Lương cơ bản", v, comp.baseSalaryConditions))
        }
        if let v = PublicJobsContract.formatVnd(comp.attendanceBonusVnd) {
            rows.append(("Thưởng chuyên cần", v, comp.attendanceBonusConditions))
        }
        if let v = PublicJobsContract.formatVnd(comp.livingAllowanceVnd) {
            rows.append(("Phụ cấp đời sống", v, comp.livingAllowanceConditions))
        }
        if let v = PublicJobsContract.formatVnd(comp.seniorityAllowanceVnd) {
            rows.append(("Phụ cấp thâm niên", v, comp.seniorityAllowanceConditions))
        }
        if let v = PublicJobsContract.formatVnd(comp.eyesightAllowanceVnd) {
            rows.append(("Phụ cấp độc hại / KHV", v, comp.eyesightAllowanceConditions))
        }
        if let v = comp.otherAllowanceText {
            rows.append(("Phụ cấp khác", v, nil))
        }
        if let v = comp.salaryPaymentSchedule {
            rows.append(("Ngày trả lương", v, nil))
        }
        if comp.salaryAdvanceAvailable {
            let v = PublicJobsContract.formatVnd(comp.salaryAdvanceAmountVnd) ?? "Có hỗ trợ"
            rows.append(("Hỗ trợ ứng lương", v, comp.salaryAdvanceSchedule))
        }
        if comp.weeklySalaryAvailable {
            rows.append(("Trả lương tuần", "Có hỗ trợ", comp.weeklySalaryPaymentSchedule))
        }
        if comp.ppeProvided {
            rows.append(("Bảo hộ lao động", comp.ppeDetails ?? "Công ty cấp phát", nil))
        }
        if let v = comp.otherBenefits {
            rows.append(("Phúc lợi khác", v, nil))
        }
        return rows
    }

    private func buildRequiredDocumentRows(_ docs: PublicJobDocuments) -> [String] {
        var list: [String] = []
        if docs.requireOriginalCccdAndCopy { list.append("CCCD gốc và bản photo") }
        if docs.requireCertifiedResume { list.append("Sơ yếu lý lịch có xác nhận") }
        if docs.requireHealthCertificateWithin6Months { list.append("Giấy khám sức khỏe (trong 6 tháng)") }
        if docs.requirePhoto3x4 { list.append("Ảnh thẻ 3x4") }
        if docs.requireDegreeOrCertificate { list.append("Bằng cấp / Chứng chỉ liên quan") }
        if docs.requireSocialInsuranceBook { list.append("Sổ bảo hiểm xã hội (nếu có)") }
        if docs.requireOtherDocuments, let other = docs.otherDocumentsText {
            list.append(other)
        }
        return list
    }

    @MainActor
    private func load() async {
        loading = true
        errorMessage = nil
        defer { loading = false }
        do {
            detail = try await service.fetchPublicJobDetail(slug: slug)
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            errorMessage = err.message
        } catch {
            errorMessage = PublicJobsContract.errorPublicJobsUnavailable
        }
    }

    private func effectiveShareUrl(for item: PublicJobItem?) -> URL? {
        if let item, let code = referralCode?.nilIfEmpty {
            let base = referralShareUrl.flatMap { url -> String? in
                guard let scheme = url.scheme, let host = url.host else { return nil }
                return "\(scheme)://\(host)"
            } ?? PortalEnvironment.defaultBaseUrl
            if let canonical = WorkerReferralContract.buildJobShareUrl(
                baseUrl: base,
                publicSlug: item.publicSlug,
                referralCode: code
            ) {
                return canonical
            }
        }
        return referralShareUrl
    }
}
