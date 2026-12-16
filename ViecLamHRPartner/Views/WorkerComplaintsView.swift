import PhotosUI
import SwiftUI
import UIKit

struct WorkerComplaintsView: View {
    let workerService: WorkerPortalService
    var initialComplaintId: String? = nil
    var onConsumeInitialComplaintId: (() -> Void)? = nil
    var onBack: (() -> Void)? = nil
    let onSessionExpired: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore

    @State private var selectedStatusFilter: WorkerComplaintStatus? = nil
    @State private var items: [WorkerComplaintSummary] = []
    @State private var counts: WorkerComplaintCounts = .zero
    @State private var episodes: [WorkerComplaintEpisodeOption] = []
    @State private var total: Int = 0
    @State private var loading: Bool = true
    @State private var loadingMore: Bool = false
    @State private var errorMessage: String? = nil
    @State private var loadTask: Task<Void, Never>? = nil
    @State private var loadToken: Int = 0

    @State private var createSheetOpen: Bool = false
    @State private var pendingCreatedComplaintId: String? = nil
    @State private var selectedComplaintId: String? = nil

    private let pageLimit = 20

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                headerRow
                countsSummaryBar
                statusFilterBar

                if loading && items.isEmpty {
                    VStack(spacing: 10) {
                        ProgressView().tint(themeStore.palette.primary)
                        Text("Đang tải danh sách khiếu nại…")
                            .font(.footnote)
                            .foregroundStyle(SemanticColors.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
                    .hrpCardSurface()
                } else if let errorMessage, items.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.title2)
                            .foregroundStyle(SemanticColors.dangerText)
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(SemanticColors.dangerText)
                            .multilineTextAlignment(.center)
                        Button {
                            triggerLoad(reset: true)
                        } label: {
                            Text("Thử lại")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 20)
                                .frame(minHeight: 44)
                                .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .hrpCardSurface()
                } else if items.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "exclamationmark.bubble")
                            .font(.title2)
                            .foregroundStyle(SemanticColors.textMuted)
                        Text(
                            selectedStatusFilter == nil
                                ? "Bạn chưa gửi khiếu nại hoặc phản ánh nào."
                                : "Không có khiếu nại nào ở trạng thái \"\(selectedStatusFilter!.displayLabel)\"."
                        )
                        .font(.footnote)
                        .foregroundStyle(SemanticColors.textSecondary)
                        .multilineTextAlignment(.center)

                        Button {
                            HapticsManager.lightImpact()
                            createSheetOpen = true
                        } label: {
                            Label("Gửi khiếu nại / phản ánh", systemImage: "plus.circle.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)
                                .frame(minHeight: 44)
                                .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .hrpCardSurface()
                    .accessibilityIdentifier("worker_complaints_empty")
                } else {
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(SemanticColors.warningText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.warningBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }

                    ForEach(items) { item in
                        WorkerComplaintCard(item: item) {
                            HapticsManager.lightImpact()
                            selectedComplaintId = item.complaintId
                        }
                    }

                    if items.count < total {
                        HrpLoadMoreButton(
                            title: "Tải thêm (\(items.count)/\(total))",
                            isLoading: loadingMore
                        ) {
                            triggerLoad(reset: false)
                        }
                        .accessibilityIdentifier("worker_complaints_load_more")
                    }
                }
            }
            .padding(16)
        }
        .background(themeStore.palette.background)
        .refreshable {
            loadTask?.cancel()
            loadTask = nil
            await loadComplaints(reset: true)
        }
        .task {
            consumeInitialDeepLink()
            await loadComplaints(reset: true)
        }
        .onDisappear {
            loadTask?.cancel()
        }
        .onChange(of: initialComplaintId) { _ in
            consumeInitialDeepLink()
        }
        .sheet(isPresented: $createSheetOpen, onDismiss: {
            if let cid = pendingCreatedComplaintId {
                pendingCreatedComplaintId = nil
                selectedComplaintId = cid
            }
        }) {
            WorkerComplaintCreateSheet(
                workerService: workerService,
                episodes: episodes,
                onSessionExpired: onSessionExpired,
                onCreated: { created in
                    pendingCreatedComplaintId = created.complaintId
                    triggerLoad(reset: true)
                }
            )
            .environmentObject(themeStore)
        }
        .sheet(item: Binding(
            get: { selectedComplaintId.map { ComplaintDetailSheetItem(complaintId: $0) } },
            set: { selectedComplaintId = $0?.complaintId }
        )) { sheetItem in
            WorkerComplaintDetailSheet(
                complaintId: sheetItem.complaintId,
                workerService: workerService,
                onSessionExpired: onSessionExpired,
                onUpdated: {
                    triggerLoad(reset: true)
                }
            )
            .environmentObject(themeStore)
        }
        .accessibilityIdentifier("worker_complaints_screen")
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
                .accessibilityIdentifier("worker_complaints_back_button")
            }

            HrpSectionHeading(title: "Khiếu nại / Phản ánh")
            Spacer(minLength: 4)

            Button {
                HapticsManager.lightImpact()
                createSheetOpen = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus.circle.fill")
                        .font(.subheadline)
                    Text("Gửi mới")
                        .font(.caption.weight(.bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(themeStore.palette.primary, in: Capsule())
            }
            .buttonStyle(HrpPressableButtonStyle())
            .accessibilityIdentifier("worker_complaints_create_button")
        }
    }

    private var countsSummaryBar: some View {
        HStack(spacing: 8) {
            countTile(label: "Tổng", value: counts.total, tint: SemanticColors.textPrimary)
            countTile(label: "Mới", value: counts.open, tint: SemanticColors.infoText)
            countTile(label: "Đang xử lý", value: counts.inProgress, tint: SemanticColors.warningText)
            countTile(label: "Đã xong", value: counts.resolved, tint: SemanticColors.successText)
            countTile(label: "Từ chối", value: counts.rejected, tint: SemanticColors.dangerText)
        }
        .padding(10)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusMD)
        .accessibilityIdentifier("worker_complaints_counts_bar")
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

    private var statusFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip(title: "Tất cả (\(counts.total))", selected: selectedStatusFilter == nil) {
                    selectedStatusFilter = nil
                    triggerLoad(reset: true)
                }
                filterChip(title: "Mới tiếp nhận (\(counts.open))", selected: selectedStatusFilter == .open) {
                    selectedStatusFilter = .open
                    triggerLoad(reset: true)
                }
                filterChip(title: "Đang xử lý (\(counts.inProgress))", selected: selectedStatusFilter == .inProgress) {
                    selectedStatusFilter = .inProgress
                    triggerLoad(reset: true)
                }
                filterChip(title: "Đã giải quyết (\(counts.resolved))", selected: selectedStatusFilter == .resolved) {
                    selectedStatusFilter = .resolved
                    triggerLoad(reset: true)
                }
                filterChip(title: "Từ chối (\(counts.rejected))", selected: selectedStatusFilter == .rejected) {
                    selectedStatusFilter = .rejected
                    triggerLoad(reset: true)
                }
            }
        }
    }

    private func filterChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            HapticsManager.selection()
            action()
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(selected ? .white : SemanticColors.textPrimary)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(
                    selected ? themeStore.palette.primary : SemanticColors.surface,
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .stroke(selected ? themeStore.palette.primary : SemanticColors.borderSubtle, lineWidth: 0.8)
                )
        }
        .buttonStyle(HrpPressableButtonStyle())
    }

    private func consumeInitialDeepLink() {
        if let cid = initialComplaintId?.nilIfEmpty {
            selectedComplaintId = cid
            onConsumeInitialComplaintId?()
        }
    }

    @MainActor
    private func triggerLoad(reset: Bool) {
        loadTask?.cancel()
        loadTask = Task {
            await loadComplaints(reset: reset)
        }
    }

    @MainActor
    private func loadComplaints(reset: Bool) async {
        if !reset && (loadingMore || items.count >= total) {
            return
        }
        loadToken += 1
        let token = loadToken
        if reset {
            loading = true
            loadingMore = false
            errorMessage = nil
        } else {
            loadingMore = true
        }
        defer {
            if !Task.isCancelled && token == loadToken {
                loading = false
                loadingMore = false
            }
        }

        let offset = reset ? 0 : items.count
        let statusParam = selectedStatusFilter?.rawValue
        do {
            let page = try await workerService.fetchComplaints(
                status: statusParam,
                limit: pageLimit,
                offset: offset
            )
            guard !Task.isCancelled, token == loadToken else { return }
            counts = page.counts
            total = page.total
            if !page.episodes.isEmpty || reset {
                episodes = page.episodes
            }
            if reset {
                items = page.items
            } else {
                var seen = Set(items.map(\.complaintId))
                items.append(contentsOf: page.items.filter { seen.insert($0.complaintId).inserted })
            }
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            guard !Task.isCancelled, token == loadToken else { return }
            if err.isSessionExpired {
                onSessionExpired()
                return
            }
            errorMessage = err.message
        } catch {
            guard !Task.isCancelled, token == loadToken else { return }
            errorMessage = "Không thể tải danh sách khiếu nại lúc này."
        }
    }
}

private struct ComplaintDetailSheetItem: Identifiable {
    let complaintId: String
    var id: String { complaintId }
}

private func complaintStatusColors(_ rawStatus: String) -> (bg: Color, fg: Color, border: Color) {
    switch rawStatus.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
    case "OPEN":
        return (SemanticColors.infoBg, SemanticColors.infoText, SemanticColors.infoBorder)
    case "IN_PROGRESS":
        return (SemanticColors.warningBg, SemanticColors.warningText, SemanticColors.warningBorder)
    case "RESOLVED":
        return (SemanticColors.successBg, SemanticColors.successText, SemanticColors.successBorder)
    case "REJECTED":
        return (SemanticColors.dangerBg, SemanticColors.dangerText, SemanticColors.dangerBorder)
    default:
        return (SemanticColors.surfaceMuted, SemanticColors.textSecondary, SemanticColors.borderSubtle)
    }
}

private struct WorkerComplaintCard: View {
    let item: WorkerComplaintSummary
    let onTap: () -> Void
    @EnvironmentObject private var themeStore: ThemeStore

    var body: some View {
        let statusStyle = complaintStatusColors(item.status)
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(item.complaintCode.nilIfEmpty ?? "KN")
                        .font(.caption.weight(.heavy).monospaced())
                        .foregroundStyle(themeStore.palette.primaryDark)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(themeStore.palette.primaryLight, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))

                    Spacer()

                    HrpStatusBadge(
                        text: WorkerComplaintStatus.displayLabel(forRaw: item.status),
                        containerColor: statusStyle.bg,
                        contentColor: statusStyle.fg,
                        borderColor: statusStyle.border
                    )
                }

                Text(item.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SemanticColors.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                FlowWrapLayout(spacing: 6) {
                    HrpStatusBadge(
                        text: WorkerComplaintCategory.displayLabel(forRaw: item.category),
                        containerColor: SemanticColors.surfaceMuted,
                        contentColor: SemanticColors.textPrimary,
                        borderColor: SemanticColors.borderSubtle
                    )

                    if item.isHrBodOnly {
                        HrpStatusBadge(
                            text: "Bảo mật HR/BQT",
                            icon: "lock.shield.fill",
                            containerColor: SemanticColors.dangerBg,
                            contentColor: SemanticColors.dangerText,
                            borderColor: SemanticColors.dangerBorder
                        )
                    }
                }

                if let projectName = item.projectName {
                    HStack(spacing: 4) {
                        Image(systemName: "building.2")
                            .font(.caption2)
                            .foregroundStyle(SemanticColors.textMuted)
                        Text(projectName)
                            .font(.caption)
                            .foregroundStyle(SemanticColors.textSecondary)
                            .lineLimit(1)
                    }
                }

                HStack(spacing: 12) {
                    Label("\(item.photoCount)", systemImage: "photo")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(SemanticColors.textSecondary)
                    Label("\(item.messageCount)", systemImage: "bubble.left")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(SemanticColors.textSecondary)
                    Spacer()
                    Text(AttendanceDateUtils.formatTimestampVi(item.createdAt))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(SemanticColors.textMuted)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .hrpCardSurface()
        }
        .buttonStyle(HrpPressableButtonStyle())
        .accessibilityIdentifier("worker_complaint_card_\(item.complaintId)")
    }
}

private struct WorkerComplaintCreateSheet: View {
    let workerService: WorkerPortalService
    let episodes: [WorkerComplaintEpisodeOption]
    let onSessionExpired: () -> Void
    let onCreated: (WorkerComplaintDetail) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var themeStore: ThemeStore

    @State private var category: WorkerComplaintCategory = .attendance
    @State private var selectedEntryId: String = ""
    @State private var userConfidentialToggle: Bool = false
    @State private var title: String = ""
    @State private var description: String = ""
    @State private var attachedPhotos: [WorkerComplaintPhotoUpload] = []
    @State private var photoThumbnailsById: [String: UIImage] = [:]
    @State private var pickedPhotoItems: [PhotosPickerItem] = []
    @State private var showCameraSheet: Bool = false
    @State private var processingPhotos: Bool = false

    @State private var submitting: Bool = false
    @State private var errorMessage: String? = nil
    @State private var idempotencyKey: String = PublicJobsContract.newIdempotencyKey()
    @State private var lastAttemptFingerprint: String? = nil

    private var effectiveConfidentialToPm: Bool {
        WorkerComplaintCategory.resolveConfidentialToPm(
            category: category,
            userToggle: userConfidentialToggle
        )
    }

    private var remainingPhotoSlots: Int {
        max(0, WorkerComplaintContract.maxPhotos - attachedPhotos.count)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // 1. Category selector
                    VStack(alignment: .leading, spacing: 8) {
                        HrpSectionHeading(title: "Loại khiếu nại / phản ánh")
                        FlowWrapLayout(spacing: 8) {
                            ForEach(WorkerComplaintCategory.allCases) { cat in
                                let selected = cat == category
                                Button {
                                    HapticsManager.selection()
                                    category = cat
                                    errorMessage = nil
                                } label: {
                                    Text(cat.displayLabel)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(selected ? .white : SemanticColors.textPrimary)
                                        .padding(.horizontal, 12)
                                        .frame(minHeight: 38)
                                        .background(
                                            selected ? themeStore.palette.primary : SemanticColors.surfaceMuted,
                                            in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                                                .stroke(selected ? themeStore.palette.primary : SemanticColors.borderSubtle, lineWidth: 0.8)
                                        )
                                }
                                .buttonStyle(HrpPressableButtonStyle())
                                .disabled(submitting)
                                .accessibilityIdentifier("complaint_category_\(cat.rawValue)")
                            }
                        }
                    }
                    .padding(14)
                    .hrpCardSurface()

                    // 2. Confidential to PM toggle (auto-locked ON for PROJECT_MANAGER)
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(
                            isOn: Binding(
                                get: { effectiveConfidentialToPm },
                                set: { newVal in
                                    if !category.forcesConfidentialToPm {
                                        userConfidentialToggle = newVal
                                    }
                                }
                            )
                        ) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Bảo mật — ẩn với Quản lý dự án")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(SemanticColors.textPrimary)
                                Text("Chỉ Nhân sự (HR) và Ban Quản trị được xem và xử lý")
                                    .font(.caption)
                                    .foregroundStyle(SemanticColors.textSecondary)
                            }
                        }
                        .tint(SemanticColors.dangerText)
                        .disabled(category.forcesConfidentialToPm || submitting)
                        .accessibilityIdentifier("complaint_confidential_toggle")

                        if category.forcesConfidentialToPm {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "lock.shield.fill")
                                    .foregroundStyle(SemanticColors.dangerText)
                                Text("Khiếu nại liên quan Quản lý dự án luôn tự động bật chế độ bảo mật và chuyển thẳng HR / Ban Quản trị. Quản lý dự án hoàn toàn không thể xem nội dung hay hình ảnh này.")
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
                            .accessibilityIdentifier("complaint_pm_locked_notice")
                        } else if effectiveConfidentialToPm {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "lock.shield.fill")
                                    .foregroundStyle(SemanticColors.warningText)
                                Text("Chế độ bảo mật đang bật: Quản lý dự án sẽ không thấy khiếu nại này.")
                                    .font(.caption)
                                    .foregroundStyle(SemanticColors.warningText)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.warningBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                    }
                    .padding(14)
                    .hrpCardSurface()

                    // 3. Optional verified episode picker
                    if !episodes.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HrpSectionHeading(title: "Đợt làm việc liên quan (Tùy chọn)")
                            Picker("Đợt làm việc", selection: $selectedEntryId) {
                                Text("Không gắn đợt làm việc cụ thể").tag("")
                                ForEach(episodes) { ep in
                                    Text("\(ep.projectName) · \(ep.employeeCode) (\(AttendanceDateUtils.formatIsoDateVi(ep.firstWorkDate)))")
                                        .tag(ep.entryId)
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
                        .padding(14)
                        .hrpCardSurface()
                    }

                    // 4. Title & Description
                    VStack(alignment: .leading, spacing: 10) {
                        HrpSectionHeading(title: "Nội dung khiếu nại")

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Tiêu đề *")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(SemanticColors.textSecondary)
                                Spacer()
                                Text("\(title.trimmingCharacters(in: .whitespacesAndNewlines).count)/\(WorkerComplaintContract.maxTitleLength)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(SemanticColors.textMuted)
                            }
                            TextField("VD: Thiếu công ca đêm ngày 14/12", text: $title)
                                .disabled(submitting)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 46)
                                .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                        .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                                )
                                .accessibilityIdentifier("complaint_title_input")
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Mô tả chi tiết * (tối thiểu 10 ký tự)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(SemanticColors.textSecondary)
                                Spacer()
                                Text("\(description.trimmingCharacters(in: .whitespacesAndNewlines).count)/\(WorkerComplaintContract.maxDescriptionLength)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(SemanticColors.textMuted)
                            }
                            TextEditor(text: $description)
                                .disabled(submitting)
                                .scrollContentBackground(.hidden)
                                .font(.subheadline)
                                .frame(minHeight: 110)
                                .padding(8)
                                .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                        .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                                )
                                .accessibilityIdentifier("complaint_description_input")
                        }
                    }
                    .padding(14)
                    .hrpCardSurface()

                    // 5. Evidence photos (0..3)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            HrpSectionHeading(title: "Ảnh bằng chứng (\(attachedPhotos.count)/\(WorkerComplaintContract.maxPhotos))")
                            Spacer()
                            if processingPhotos {
                                ProgressView().tint(themeStore.palette.primary)
                            }
                        }

                        Text("Đính kèm tối đa 3 ảnh (JPG/PNG/WebP, tự động nén gọn trước khi tải lên).")
                            .font(.caption)
                            .foregroundStyle(SemanticColors.textSecondary)

                        if !attachedPhotos.isEmpty {
                            HStack(spacing: 10) {
                                ForEach(attachedPhotos) { photo in
                                    ZStack(alignment: .topTrailing) {
                                        if let img = photoThumbnailsById[photo.id] {
                                            Image(uiImage: img)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 88, height: 88)
                                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                                        .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                                                )
                                        }
                                        Button {
                                            HapticsManager.selection()
                                            attachedPhotos.removeAll { $0.id == photo.id }
                                            photoThumbnailsById.removeValue(forKey: photo.id)
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.title3)
                                                .foregroundStyle(.white, SemanticColors.dangerText)
                                                .padding(2)
                                        }
                                        .disabled(submitting)
                                        .accessibilityLabel("Xóa ảnh")
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                        }

                        if remainingPhotoSlots > 0 {
                            HStack(spacing: 10) {
                                PhotosPicker(
                                    selection: $pickedPhotoItems,
                                    maxSelectionCount: remainingPhotoSlots,
                                    matching: .images
                                ) {
                                    Label("Chọn từ thư viện", systemImage: "photo.on.rectangle.angled")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(themeStore.palette.primary)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(themeStore.palette.primaryLight, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                                }
                                .disabled(submitting || processingPhotos)
                                .accessibilityIdentifier("complaint_pick_photos_button")

                                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                                    Button {
                                        HapticsManager.lightImpact()
                                        showCameraSheet = true
                                    } label: {
                                        Label("Chụp ảnh", systemImage: "camera.fill")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(SemanticColors.textPrimary)
                                            .padding(.horizontal, 14)
                                            .frame(minHeight: 44)
                                            .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                                    .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                                            )
                                    }
                                    .buttonStyle(HrpPressableButtonStyle())
                                    .disabled(submitting || processingPhotos)
                                    .accessibilityIdentifier("complaint_capture_photo_button")
                                }
                            }
                        }
                    }
                    .padding(14)
                    .hrpCardSurface()

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(SemanticColors.dangerText)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                    .stroke(SemanticColors.dangerBorder, lineWidth: 0.8)
                            )
                            .accessibilityIdentifier("complaint_create_error_box")
                    }
                }
                .padding(16)
            }
            .background(themeStore.palette.background)
            .scrollDismissesKeyboard(.interactively)
            .dismissKeyboardOnTapOutside()
            .navigationTitle("Gửi khiếu nại / phản ánh")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                        .disabled(submitting)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    submit()
                } label: {
                    HStack(spacing: 8) {
                        if submitting { ProgressView().tint(.white) }
                        Text(submitting ? "Đang gửi khiếu nại…" : "Gửi khiếu nại")
                            .font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(submitting || processingPhotos)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
                .overlay(alignment: .top) {
                    Rectangle().fill(SemanticColors.borderSubtle.opacity(0.85)).frame(height: 0.5)
                }
                .accessibilityIdentifier("complaint_submit_button")
            }
        }
        .onChange(of: pickedPhotoItems) { newItems in
            guard !newItems.isEmpty else { return }
            Task { await ingestPickedPhotos(newItems) }
        }
        .sheet(isPresented: $showCameraSheet) {
            CameraCaptureView(
                onCaptured: { image in
                    showCameraSheet = false
                    appendCapturedImage(image)
                },
                onCancel: {
                    showCameraSheet = false
                }
            )
            .ignoresSafeArea()
        }
        .hrpSheetPresentation(detents: [.large])
        .accessibilityIdentifier("worker_complaint_create_sheet")
    }

    @MainActor
    private func ingestPickedPhotos(_ items: [PhotosPickerItem]) async {
        processingPhotos = true
        errorMessage = nil
        defer {
            pickedPhotoItems = []
            processingPhotos = false
        }
        for item in items {
            if attachedPhotos.count >= WorkerComplaintContract.maxPhotos { break }
            let nextIndex = attachedPhotos.count + 1
            do {
                guard let rawData = try await item.loadTransferable(type: Data.self) else {
                    errorMessage = "Không thể đọc ảnh đã chọn. Vui lòng thử ảnh khác."
                    continue
                }
                let result: (upload: WorkerComplaintPhotoUpload, preview: UIImage) = try await Task.detached(priority: .userInitiated) {
                    guard let uiImage = UIImage(data: rawData) else {
                        throw AttendancePhotoPreparer.PhotoError.invalidImage
                    }
                    let prepared = try WorkerPortalService.prepareComplaintPhotoUpload(
                        from: uiImage,
                        index: nextIndex
                    )
                    let decodedPreview = UIImage(data: prepared.data) ?? uiImage
                    return (prepared, decodedPreview)
                }.value
                if attachedPhotos.count < WorkerComplaintContract.maxPhotos {
                    attachedPhotos.append(result.upload)
                    photoThumbnailsById[result.upload.id] = result.preview
                }
            } catch {
                errorMessage = "Không thể xử lý ảnh đã chọn. Vui lòng chọn ảnh khác nhỏ hơn 10 MB."
            }
        }
    }

    @MainActor
    private func appendCapturedImage(_ image: UIImage) {
        guard attachedPhotos.count < WorkerComplaintContract.maxPhotos else { return }
        let nextIndex = attachedPhotos.count + 1
        processingPhotos = true
        errorMessage = nil
        Task {
            defer { processingPhotos = false }
            do {
                let result: (upload: WorkerComplaintPhotoUpload, preview: UIImage) = try await Task.detached(priority: .userInitiated) {
                    let prepared = try WorkerPortalService.prepareComplaintPhotoUpload(
                        from: image,
                        index: nextIndex
                    )
                    let decodedPreview = UIImage(data: prepared.data) ?? image
                    return (prepared, decodedPreview)
                }.value
                if attachedPhotos.count < WorkerComplaintContract.maxPhotos {
                    attachedPhotos.append(result.upload)
                    photoThumbnailsById[result.upload.id] = result.preview
                }
            } catch {
                errorMessage = "Không thể nén ảnh vừa chụp. Vui lòng chụp lại."
            }
        }
    }

    private func formFingerprint() -> String {
        "\(category.rawValue)|\(selectedEntryId)|\(effectiveConfidentialToPm)|\(title.trimmingCharacters(in: .whitespacesAndNewlines))|\(description.trimmingCharacters(in: .whitespacesAndNewlines))|\(attachedPhotos.map(\.id).joined(separator: ","))"
    }

    @MainActor
    private func submit() {
        guard !submitting else { return }
        errorMessage = nil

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
                let res = try await workerService.createComplaint(
                    category: category,
                    title: title,
                    description: description,
                    entryId: selectedEntryId.nilIfEmpty,
                    isConfidentialToPm: effectiveConfidentialToPm,
                    photos: attachedPhotos,
                    idempotencyKey: reqKey
                )
                HapticsManager.success()
                dismiss()
                onCreated(res.complaint)
            } catch is CancellationError {
                return
            } catch let err as PortalApiError {
                if err.isSessionExpired {
                    dismiss()
                    onSessionExpired()
                    return
                }
                errorMessage = err.message
                HapticsManager.error()
            } catch {
                errorMessage = "Không thể gửi khiếu nại lúc này. Vui lòng thử lại."
                HapticsManager.error()
            }
        }
    }
}

private struct WorkerComplaintDetailSheet: View {
    let complaintId: String
    let workerService: WorkerPortalService
    let onSessionExpired: () -> Void
    let onUpdated: () -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var themeStore: ThemeStore

    @State private var detail: WorkerComplaintDetail? = nil
    @State private var loading: Bool = true
    @State private var errorMessage: String? = nil

    @State private var photoImagesById: [String: UIImage] = [:]
    @State private var photoErrorById: [String: String] = [:]
    @State private var loadingPhotoIds: Set<String> = []
    @State private var fullscreenPhotoId: String? = nil

    @State private var replyText: String = ""
    @State private var sendingReply: Bool = false
    @State private var replyError: String? = nil
    @State private var replyIdempotencyKey: String = PublicJobsContract.newIdempotencyKey()
    @State private var lastReplyDraft: String? = nil

    var body: some View {
        NavigationStack {
            Group {
                if loading && detail == nil {
                    VStack(spacing: 12) {
                        ProgressView().tint(themeStore.palette.primary)
                        Text("Đang tải chi tiết khiếu nại…")
                            .font(.footnote)
                            .foregroundStyle(SemanticColors.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(themeStore.palette.background)
                } else if let errorMessage, detail == nil {
                    VStack(spacing: 12) {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(SemanticColors.dangerText)
                            .multilineTextAlignment(.center)
                        Button("Thử lại") {
                            Task { await loadDetail() }
                        }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(themeStore.palette.primary)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(themeStore.palette.background)
                } else if let d = detail {
                    detailScroll(d)
                }
            }
            .navigationTitle(detail?.complaintCode.nilIfEmpty ?? "Chi tiết khiếu nại")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let d = detail {
                    replyBar(for: d)
                }
            }
        }
        .task(id: complaintId) {
            await loadDetail()
        }
        .sheet(item: Binding(
            get: { fullscreenPhotoId.map { ComplaintPhotoPreviewItem(photoId: $0) } },
            set: { fullscreenPhotoId = $0?.photoId }
        )) { item in
            ComplaintPhotoFullscreenSheet(
                image: photoImagesById[item.photoId],
                loading: loadingPhotoIds.contains(item.photoId),
                errorMessage: photoErrorById[item.photoId],
                onRetry: {
                    Task { await loadPhoto(photoId: item.photoId, force: true) }
                }
            )
            .environmentObject(themeStore)
        }
        .hrpSheetPresentation(detents: [.large])
        .accessibilityIdentifier("worker_complaint_detail_sheet")
    }

    private func detailScroll(_ d: WorkerComplaintDetail) -> some View {
        let statusStyle = complaintStatusColors(d.status)
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(SemanticColors.warningText)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.warningBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }

                // Header card
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(d.complaintCode)
                            .font(.caption.weight(.heavy).monospaced())
                            .foregroundStyle(themeStore.palette.primaryDark)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(themeStore.palette.primaryLight, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                        Spacer()
                        HrpStatusBadge(
                            text: WorkerComplaintStatus.displayLabel(forRaw: d.status),
                            containerColor: statusStyle.bg,
                            contentColor: statusStyle.fg,
                            borderColor: statusStyle.border
                        )
                    }

                    Text(d.title)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(SemanticColors.textPrimary)

                    FlowWrapLayout(spacing: 6) {
                        HrpStatusBadge(
                            text: WorkerComplaintCategory.displayLabel(forRaw: d.category),
                            containerColor: SemanticColors.surfaceMuted,
                            contentColor: SemanticColors.textPrimary,
                            borderColor: SemanticColors.borderSubtle
                        )
                        HrpStatusBadge(
                            text: WorkerComplaintContract.formatRoutingTierVi(d.routingTier, isConfidentialToPm: d.isConfidentialToPm),
                            icon: d.isHrBodOnly ? "lock.shield.fill" : nil,
                            containerColor: d.isHrBodOnly ? SemanticColors.dangerBg : SemanticColors.infoBg,
                            contentColor: d.isHrBodOnly ? SemanticColors.dangerText : SemanticColors.infoText,
                            borderColor: d.isHrBodOnly ? SemanticColors.dangerBorder : SemanticColors.infoBorder
                        )
                    }

                    if let proj = d.projectName {
                        metaRow("Dự án", value: proj)
                    }
                    metaRow("Ngày gửi", value: AttendanceDateUtils.formatTimestampVi(d.createdAt))
                    if let resolvedAt = d.resolvedAt {
                        metaRow("Hoàn tất lúc", value: AttendanceDateUtils.formatTimestampVi(resolvedAt))
                    }

                    Divider().overlay(SemanticColors.borderSubtle.opacity(0.6))

                    Text(d.description)
                        .font(.subheadline)
                        .foregroundStyle(SemanticColors.textPrimary)
                }
                .padding(14)
                .hrpCardSurface()

                // Resolution summary
                if let resolution = d.resolutionSummary {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundStyle(SemanticColors.successText)
                            Text("Kết quả xử lý")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(SemanticColors.successText)
                        }
                        Text(resolution)
                            .font(.subheadline)
                            .foregroundStyle(SemanticColors.textPrimary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(SemanticColors.successBg.opacity(0.6), in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                            .stroke(SemanticColors.successBorder, lineWidth: 0.8)
                    )
                }

                // Authenticated photo gallery
                if !d.photos.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HrpSectionHeading(title: "Ảnh bằng chứng (\(d.photos.count))")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(d.photos) { photo in
                                    Button {
                                        HapticsManager.lightImpact()
                                        fullscreenPhotoId = photo.photoId
                                        if photoImagesById[photo.photoId] == nil && !loadingPhotoIds.contains(photo.photoId) {
                                            Task { await loadPhoto(photoId: photo.photoId, force: true) }
                                        }
                                    } label: {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                                .fill(SemanticColors.surfaceMuted)
                                                .frame(width: 96, height: 96)

                                            if let uiImg = photoImagesById[photo.photoId] {
                                                Image(uiImage: uiImg)
                                                    .resizable()
                                                    .scaledToFill()
                                                    .frame(width: 96, height: 96)
                                                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                                            } else if loadingPhotoIds.contains(photo.photoId) {
                                                ProgressView().tint(themeStore.palette.primary)
                                            } else {
                                                VStack(spacing: 4) {
                                                    Image(systemName: "photo")
                                                        .foregroundStyle(SemanticColors.textMuted)
                                                    Text("Xem ảnh")
                                                        .font(.caption2)
                                                        .foregroundStyle(SemanticColors.textSecondary)
                                                }
                                            }
                                        }
                                        .overlay(
                                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                                .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                                        )
                                    }
                                    .buttonStyle(HrpPressableButtonStyle())
                                    .accessibilityIdentifier("complaint_photo_thumb_\(photo.photoId)")
                                }
                            }
                        }
                    }
                    .padding(14)
                    .hrpCardSurface()
                }

                // 2-way PUBLIC messages
                VStack(alignment: .leading, spacing: 10) {
                    HrpSectionHeading(title: "Trao đổi phản hồi (\(d.publicMessages.count))")

                    if d.publicMessages.isEmpty {
                        Text("Chưa có phản hồi nào. Bộ phận phụ trách sẽ phản hồi trực tiếp tại đây.")
                            .font(.caption)
                            .foregroundStyle(SemanticColors.textSecondary)
                            .padding(.vertical, 6)
                    } else {
                        ForEach(d.publicMessages) { msg in
                            HStack {
                                if msg.isWorkerSender { Spacer(minLength: 32) }
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(msg.senderDisplayLabel)
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(msg.isWorkerSender ? themeStore.palette.primaryDark : SemanticColors.textPrimary)
                                        Spacer(minLength: 8)
                                        Text(AttendanceDateUtils.formatTimestampVi(msg.createdAt))
                                            .font(.system(size: 10).monospacedDigit())
                                            .foregroundStyle(SemanticColors.textMuted)
                                    }
                                    Text(msg.body)
                                        .font(.footnote)
                                        .foregroundStyle(SemanticColors.textPrimary)
                                }
                                .padding(10)
                                .background(
                                    msg.isWorkerSender ? themeStore.palette.primaryLight : SemanticColors.surfaceMuted,
                                    in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                        .stroke(msg.isWorkerSender ? themeStore.palette.primary.opacity(0.3) : SemanticColors.borderSubtle, lineWidth: 0.7)
                                )
                                if !msg.isWorkerSender { Spacer(minLength: 32) }
                            }
                        }
                    }
                }
                .padding(14)
                .hrpCardSurface()
            }
            .padding(16)
        }
        .background(themeStore.palette.background)
        .scrollDismissesKeyboard(.interactively)
        .dismissKeyboardOnTapOutside()
        .refreshable {
            await loadDetail()
        }
    }

    @ViewBuilder
    private func replyBar(for d: WorkerComplaintDetail) -> some View {
        VStack(spacing: 6) {
            if let replyError {
                Text(replyError)
                    .font(.caption)
                    .foregroundStyle(SemanticColors.dangerText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
            }

            if d.isClosed {
                HStack(spacing: 8) {
                    Image(systemName: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(SemanticColors.textSecondary)
                    Text("Khiếu nại đã đóng (\(WorkerComplaintStatus.displayLabel(forRaw: d.status))) — không thể gửi thêm phản hồi.")
                        .font(.caption)
                        .foregroundStyle(SemanticColors.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .accessibilityIdentifier("complaint_reply_closed_notice")
            } else {
                HStack(spacing: 8) {
                    TextField("Nhập phản hồi bổ sung…", text: $replyText, axis: .vertical)
                        .lineLimit(1...4)
                        .disabled(sendingReply)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                        )
                        .accessibilityIdentifier("complaint_reply_input")

                    Button {
                        sendReply()
                    } label: {
                        Group {
                            if sendingReply {
                                ProgressView().tint(.white)
                            } else {
                                Image(systemName: "paperplane.fill")
                                    .font(.subheadline.weight(.bold))
                            }
                        }
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(
                            replyText.nilIfEmpty == nil ? SemanticColors.textMuted : themeStore.palette.primary,
                            in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                        )
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .disabled(sendingReply || replyText.nilIfEmpty == nil)
                    .accessibilityLabel("Gửi phản hồi")
                    .accessibilityIdentifier("complaint_reply_send_button")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
        }
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Rectangle().fill(SemanticColors.borderSubtle.opacity(0.85)).frame(height: 0.5)
        }
    }

    private func metaRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(SemanticColors.textSecondary)
            Spacer()
            Text(value)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(SemanticColors.textPrimary)
        }
    }

    @MainActor
    private func loadDetail() async {
        if detail?.complaintId != complaintId {
            detail = nil
            photoImagesById = [:]
            photoErrorById = [:]
            loadingPhotoIds = []
            fullscreenPhotoId = nil
            replyText = ""
            replyError = nil
            lastReplyDraft = nil
            replyIdempotencyKey = PublicJobsContract.newIdempotencyKey()
        }
        loading = true
        errorMessage = nil
        let targetId = complaintId
        do {
            let loaded = try await workerService.fetchComplaintDetail(complaintId: targetId)
            guard !Task.isCancelled, targetId == complaintId else {
                loading = false
                return
            }
            detail = loaded
            loading = false

            let unloadedPhotoIds = loaded.photos.map(\.photoId).filter { photoImagesById[$0] == nil }
            if !unloadedPhotoIds.isEmpty {
                await withTaskGroup(of: Void.self) { group in
                    for photoId in unloadedPhotoIds {
                        group.addTask {
                            await loadPhoto(photoId: photoId, force: false)
                        }
                    }
                }
            }
        } catch is CancellationError {
            loading = false
            return
        } catch let err as PortalApiError {
            loading = false
            if err.isSessionExpired {
                dismiss()
                onSessionExpired()
                return
            }
            errorMessage = err.message
        } catch {
            loading = false
            errorMessage = "Không thể tải chi tiết khiếu nại."
        }
    }

    @MainActor
    private func loadPhoto(photoId: String, force: Bool) async {
        if !force && (photoImagesById[photoId] != nil || loadingPhotoIds.contains(photoId)) {
            return
        }
        let targetId = complaintId
        loadingPhotoIds.insert(photoId)
        photoErrorById[photoId] = nil
        defer { loadingPhotoIds.remove(photoId) }
        do {
            let data = try await workerService.fetchComplaintPhotoData(
                complaintId: targetId,
                photoId: photoId
            )
            let decoded = await Task.detached(priority: .utility) {
                UIImage(data: data)
            }.value
            guard !Task.isCancelled, targetId == complaintId else { return }
            if let decoded {
                photoImagesById[photoId] = decoded
            } else {
                photoErrorById[photoId] = "Không hiển thị được ảnh bằng chứng."
            }
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            if err.isSessionExpired {
                dismiss()
                onSessionExpired()
                return
            }
            photoErrorById[photoId] = err.message
        } catch {
            photoErrorById[photoId] = "Không tải được ảnh bằng chứng."
        }
    }

    @MainActor
    private func sendReply() {
        guard !sendingReply, let body = replyText.nilIfEmpty else { return }
        replyError = nil

        if let last = lastReplyDraft, last != body {
            replyIdempotencyKey = PublicJobsContract.newIdempotencyKey()
        }
        lastReplyDraft = body
        let keyForReq = replyIdempotencyKey

        sendingReply = true
        Task {
            defer { sendingReply = false }
            do {
                let res = try await workerService.postComplaintMessage(
                    complaintId: complaintId,
                    body: body,
                    idempotencyKey: keyForReq
                )
                replyText = ""
                lastReplyDraft = nil
                replyIdempotencyKey = PublicJobsContract.newIdempotencyKey()
                if let current = detail {
                    var updatedMsgs = current.messages
                    if !updatedMsgs.contains(where: { $0.messageId == res.message.messageId }) {
                        updatedMsgs.append(res.message)
                    }
                    detail = WorkerComplaintDetail(
                        complaintId: current.complaintId,
                        complaintCode: current.complaintCode,
                        category: current.category,
                        isConfidentialToPm: current.isConfidentialToPm,
                        routingTier: current.routingTier,
                        title: current.title,
                        description: current.description,
                        status: current.status,
                        entryId: current.entryId,
                        projectId: current.projectId,
                        projectName: current.projectName,
                        resolutionSummary: current.resolutionSummary,
                        version: current.version,
                        createdAt: current.createdAt,
                        updatedAt: current.updatedAt,
                        resolvedAt: current.resolvedAt,
                        photos: current.photos,
                        messages: updatedMsgs
                    )
                }
                HapticsManager.success()
                onUpdated()
            } catch is CancellationError {
                return
            } catch let err as PortalApiError {
                if err.isSessionExpired {
                    dismiss()
                    onSessionExpired()
                    return
                }
                replyError = err.message
                HapticsManager.error()
                if err.backendCode == "WORKER_COMPLAINT_CLOSED" || err.statusCode == 409 {
                    await loadDetail()
                }
            } catch {
                replyError = "Không thể gửi phản hồi lúc này."
                HapticsManager.error()
            }
        }
    }
}

private struct ComplaintPhotoPreviewItem: Identifiable {
    let photoId: String
    var id: String { photoId }
}

private struct ComplaintPhotoFullscreenSheet: View {
    let image: UIImage?
    let loading: Bool
    let errorMessage: String?
    let onRetry: () -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var themeStore: ThemeStore

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if loading {
                    ProgressView().tint(themeStore.palette.primary)
                    Text("Đang tải ảnh bằng chứng…")
                        .font(.footnote)
                        .foregroundStyle(SemanticColors.textSecondary)
                } else if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(SemanticColors.dangerText)
                        .multilineTextAlignment(.center)
                    Button("Thử lại", action: onRetry)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(themeStore.palette.primary)
                } else if let uiImg = image {
                    Image(uiImage: uiImg)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                } else {
                    Text("Không hiển thị được ảnh.")
                        .font(.footnote)
                        .foregroundStyle(SemanticColors.textSecondary)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(themeStore.palette.background)
            .navigationTitle("Ảnh bằng chứng")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
        .hrpSheetPresentation(detents: [.large])
    }
}
