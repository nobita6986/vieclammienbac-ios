import PhotosUI
import SwiftUI
import UIKit

enum WorkerComplaintsCopy {
    static let screenTitle = "Kiến nghị - Khiếu nại"
    static let quickSelectPrompt = "Chọn vấn đề bạn cần gửi để công ty hỗ trợ:"

    static func quickCategoryIdentifier(_ category: WorkerComplaintCategory) -> String {
        "worker_complaint_quick_category_\(category.rawValue)"
    }
}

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

    @State private var createCategory: WorkerComplaintCategory? = nil
    @State private var pendingCreatedComplaintId: String? = nil
    @State private var selectedComplaintId: String? = nil

    private let pageLimit = 20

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
                    .accessibilityIdentifier("worker_complaints_back_button")
                }

                heroHeaderCard
                statusFilterBar

                if loading && items.isEmpty {
                    VStack(spacing: 10) {
                        ProgressView().tint(themeStore.palette.primary)
                        Text("Đang tải danh sách khiếu nại…")
                            .font(.subheadline)
                            .foregroundStyle(SemanticColors.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                    .hrpCardSurface()
                } else if let errorMessage, items.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.title2)
                            .foregroundStyle(SemanticColors.dangerText)
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundStyle(SemanticColors.dangerText)
                            .multilineTextAlignment(.center)
                        Button {
                            triggerLoad(reset: true)
                        } label: {
                            Text("Thử lại")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 24)
                                .frame(minHeight: 46)
                                .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
                                ? "Bạn chưa gửi khiếu nại nào."
                                : "Không có khiếu nại nào ở mục \"\(selectedStatusFilter!.displayLabel)\"."
                        )
                        .font(.subheadline)
                        .foregroundStyle(SemanticColors.textSecondary)
                        .multilineTextAlignment(.center)
                        if selectedStatusFilter == nil {
                            Text("Chọn một mục ở trên để gửi.")
                                .font(.caption)
                                .foregroundStyle(SemanticColors.textMuted)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity)
                    .hrpCardSurface()
                    .accessibilityIdentifier("worker_complaints_empty")
                } else {
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(SemanticColors.warningText)
                            .padding(12)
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
                            title: "Xem thêm (\(items.count)/\(total))",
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
        .sheet(item: $createCategory, onDismiss: {
            if let cid = pendingCreatedComplaintId {
                pendingCreatedComplaintId = nil
                selectedComplaintId = cid
            }
        }) { selected in
            WorkerComplaintCreateSheet(
                initialCategory: selected,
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

    private var heroHeaderCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(WorkerComplaintsCopy.screenTitle)
                .font(.title3.weight(.heavy))
                .foregroundStyle(SemanticColors.textPrimary)

            Text(WorkerComplaintsCopy.quickSelectPrompt)
                .font(.subheadline)
                .foregroundStyle(SemanticColors.textSecondary)

            WorkerComplaintCategoryGrid(
                selectedCategory: nil,
                showConfidentialCue: true,
                identifierFor: WorkerComplaintsCopy.quickCategoryIdentifier
            ) { cat in
                HapticsManager.lightImpact()
                createCategory = cat
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hrpCardSurface()
    }

    private var statusFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip(title: "Tất cả (\(counts.total))", selected: selectedStatusFilter == nil) {
                    selectedStatusFilter = nil
                    triggerLoad(reset: true)
                }
                filterChip(title: "Mới gửi (\(counts.open))", selected: selectedStatusFilter == .open) {
                    selectedStatusFilter = .open
                    triggerLoad(reset: true)
                }
                filterChip(title: "Đang xử lý (\(counts.inProgress))", selected: selectedStatusFilter == .inProgress) {
                    selectedStatusFilter = .inProgress
                    triggerLoad(reset: true)
                }
                filterChip(title: "Đã xong (\(counts.resolved))", selected: selectedStatusFilter == .resolved) {
                    selectedStatusFilter = .resolved
                    triggerLoad(reset: true)
                }
                filterChip(title: "Từ chối (\(counts.rejected))", selected: selectedStatusFilter == .rejected) {
                    selectedStatusFilter = .rejected
                    triggerLoad(reset: true)
                }
            }
        }
        .accessibilityIdentifier("worker_complaints_filter_bar")
    }

    private func filterChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            HapticsManager.selection()
            action()
        } label: {
            Text(title)
                .font(.footnote.weight(.bold))
                .foregroundStyle(selected ? .white : SemanticColors.textPrimary)
                .padding(.horizontal, 14)
                .frame(minHeight: 40)
                .background(
                    selected ? themeStore.palette.primary : SemanticColors.surface,
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .stroke(selected ? themeStore.palette.primary : SemanticColors.borderSubtle, lineWidth: 0.9)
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
            errorMessage = "Không tải được danh sách lúc này. Bạn thử lại nhé."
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
                    HrpStatusBadge(
                        text: WorkerComplaintCategory.displayLabel(forRaw: item.category),
                        containerColor: themeStore.palette.primaryLight,
                        contentColor: themeStore.palette.primaryDark
                    )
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

                if item.isAppealed {
                    HrpStatusBadge(
                        text: "Đã chuyển lên Ban Giám đốc",
                        icon: "lock.shield.fill",
                        containerColor: SemanticColors.dangerBg,
                        contentColor: SemanticColors.dangerText,
                        borderColor: SemanticColors.dangerBorder
                    )
                } else if item.isHrBodOnly {
                    HrpStatusBadge(
                        text: "Gửi riêng cấp trên",
                        icon: "lock.shield.fill",
                        containerColor: SemanticColors.dangerBg,
                        contentColor: SemanticColors.dangerText,
                        borderColor: SemanticColors.dangerBorder
                    )
                }

                if let handler = item.assignedHandlerName {
                    HStack(spacing: 5) {
                        Image(systemName: "person.fill")
                            .font(.caption2)
                            .foregroundStyle(themeStore.palette.primary)
                        Text("Đang xử lý: \(handler)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(SemanticColors.textPrimary)
                            .lineLimit(1)
                    }
                }

                if let projectName = item.projectName {
                    HStack(spacing: 5) {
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
                    if let code = item.complaintCode.nilIfEmpty {
                        Text(code)
                            .font(.caption2.weight(.semibold).monospaced())
                            .foregroundStyle(SemanticColors.textMuted)
                    }
                    if item.photoCount > 0 {
                        Label("\(item.photoCount)", systemImage: "photo")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(SemanticColors.textSecondary)
                    }
                    if item.messageCount > 0 {
                        Label("\(item.messageCount)", systemImage: "bubble.left")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(SemanticColors.textSecondary)
                    }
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

private struct WorkerComplaintCategoryTile: View {
    let category: WorkerComplaintCategory
    let isSelected: Bool
    var showConfidentialCue: Bool = false
    var isDisabled: Bool = false
    let accessibilityId: String
    let action: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore

    var body: some View {
        let accentColor = category.forcesConfidentialToPm ? SemanticColors.dangerText : themeStore.palette.primary
        let accentBg = category.forcesConfidentialToPm ? SemanticColors.dangerBg : themeStore.palette.primaryLight

        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: category.systemImage)
                        .font(.body.weight(.bold))
                        .foregroundStyle(isSelected ? .white : accentColor)
                        .frame(width: 34, height: 34)
                        .background(isSelected ? accentColor : accentBg, in: Circle())
                    Spacer(minLength: 4)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(accentColor)
                    } else if showConfidentialCue && category.forcesConfidentialToPm {
                        Image(systemName: "lock.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(accentColor)
                            .padding(5)
                            .background(accentBg, in: Circle())
                            .accessibilityLabel("Gửi riêng Ban Giám đốc")
                    }
                }

                Text(category.displayLabel)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SemanticColors.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Text(category.shortHint)
                    .font(.caption)
                    .foregroundStyle(category.forcesConfidentialToPm ? accentColor : SemanticColors.textSecondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 104, maxHeight: .infinity, alignment: .topLeading)
            .background(
                isSelected ? accentBg.opacity(0.55) : SemanticColors.surfaceMuted,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isSelected ? accentColor : SemanticColors.borderSubtle, lineWidth: isSelected ? 2.0 : 0.8)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(HrpPressableButtonStyle())
        .disabled(isDisabled)
        .accessibilityIdentifier(accessibilityId)
    }
}

private struct WorkerComplaintCategoryGrid: View {
    let selectedCategory: WorkerComplaintCategory?
    var showConfidentialCue: Bool = false
    var isDisabled: Bool = false
    let identifierFor: (WorkerComplaintCategory) -> String
    let onSelect: (WorkerComplaintCategory) -> Void

    private var rows: [[WorkerComplaintCategory]] {
        let all = WorkerComplaintCategory.allCases
        return stride(from: 0, to: all.count, by: 2).map { Array(all[$0..<min($0 + 2, all.count)]) }
    }

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 10) {
                    ForEach(row) { cat in
                        WorkerComplaintCategoryTile(
                            category: cat,
                            isSelected: selectedCategory == cat,
                            showConfidentialCue: showConfidentialCue,
                            isDisabled: isDisabled,
                            accessibilityId: identifierFor(cat)
                        ) {
                            onSelect(cat)
                        }
                    }
                    if row.count == 1 {
                        Color.clear
                            .frame(maxWidth: .infinity)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct WorkerComplaintCreateSheet: View {
    let initialCategory: WorkerComplaintCategory
    let workerService: WorkerPortalService
    let episodes: [WorkerComplaintEpisodeOption]
    let onSessionExpired: () -> Void
    let onCreated: (WorkerComplaintDetail) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var themeStore: ThemeStore

    @State private var category: WorkerComplaintCategory
    @State private var isChangingCategory: Bool = false
    @State private var selectedEntryId: String = ""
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

    init(
        initialCategory: WorkerComplaintCategory,
        workerService: WorkerPortalService,
        episodes: [WorkerComplaintEpisodeOption],
        onSessionExpired: @escaping () -> Void,
        onCreated: @escaping (WorkerComplaintDetail) -> Void
    ) {
        self.initialCategory = initialCategory
        self.workerService = workerService
        self.episodes = episodes
        self.onSessionExpired = onSessionExpired
        self.onCreated = onCreated
        _category = State(initialValue: initialCategory)
    }

    private let photoGridColumns: [GridItem] = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    private var remainingPhotoSlots: Int {
        max(0, WorkerComplaintContract.maxPhotos - attachedPhotos.count)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 1. Compact selected category with expandable 2x2 picker
                    selectedCategorySection

                    // 2. Optional work location picker
                    if !episodes.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Nơi bạn đang làm (không bắt buộc)")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(SemanticColors.textPrimary)

                            Picker("Nơi làm việc", selection: $selectedEntryId) {
                                Text("Không chọn").tag("")
                                ForEach(episodes) { ep in
                                    Text("\(ep.projectName) (\(AttendanceDateUtils.formatIsoDateVi(ep.firstWorkDate)))")
                                        .tag(ep.entryId)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(themeStore.palette.primary)
                            .disabled(submitting)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 46)
                            .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                            )
                        }
                        .padding(14)
                        .hrpCardSurface()
                    }

                    // 3. Single content field (NO title box)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Kể ngắn gọn việc bạn gặp phải")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(SemanticColors.textPrimary)
                            Spacer()
                            Text("\(description.trimmingCharacters(in: .whitespacesAndNewlines).count)/\(WorkerComplaintContract.maxDescriptionLength)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(SemanticColors.textMuted)
                        }

                        ZStack(alignment: .topLeading) {
                            TextEditor(text: $description)
                                .disabled(submitting)
                                .scrollContentBackground(.hidden)
                                .font(.body)
                                .frame(minHeight: 132)
                                .padding(10)
                                .accessibilityIdentifier("complaint_description_input")

                            if description.isEmpty {
                                Text("Ví dụ: Ngày 15/12 tôi có đi làm nhưng chưa thấy tính công...")
                                    .font(.subheadline)
                                    .foregroundStyle(SemanticColors.textMuted)
                                    .padding(.horizontal, 15)
                                    .padding(.vertical, 18)
                                    .allowsHitTesting(false)
                            }
                        }
                        .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(SemanticColors.borderSubtle, lineWidth: 0.9)
                        )
                    }
                    .padding(14)
                    .hrpCardSurface()

                    // 4. Evidence photos (0..10)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Thêm ảnh chụp (tối đa \(WorkerComplaintContract.maxPhotos) ảnh)")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(SemanticColors.textPrimary)
                            Spacer()
                            if processingPhotos {
                                ProgressView().tint(themeStore.palette.primary)
                            } else if !attachedPhotos.isEmpty {
                                Text("\(attachedPhotos.count)/\(WorkerComplaintContract.maxPhotos)")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(themeStore.palette.primary)
                            }
                        }

                        if !attachedPhotos.isEmpty {
                            LazyVGrid(columns: photoGridColumns, spacing: 8) {
                                ForEach(attachedPhotos) { photo in
                                    ZStack(alignment: .topTrailing) {
                                        if let img = photoThumbnailsById[photo.id] {
                                            Image(uiImage: img)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(height: 92)
                                                .frame(maxWidth: .infinity)
                                                .clipped()
                                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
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
                                                .padding(4)
                                        }
                                        .disabled(submitting)
                                        .accessibilityLabel("Xóa ảnh")
                                    }
                                }
                            }
                        }

                        if remainingPhotoSlots > 0 {
                            HStack(spacing: 10) {
                                PhotosPicker(
                                    selection: $pickedPhotoItems,
                                    maxSelectionCount: remainingPhotoSlots,
                                    matching: .images
                                ) {
                                    Label("Chọn ảnh từ máy", systemImage: "photo.on.rectangle.angled")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(themeStore.palette.primary)
                                        .frame(maxWidth: .infinity, minHeight: 48)
                                        .background(themeStore.palette.primaryLight, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }
                                .disabled(submitting || processingPhotos)
                                .accessibilityIdentifier("complaint_pick_photos_button")

                                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                                    Button {
                                        HapticsManager.lightImpact()
                                        showCameraSheet = true
                                    } label: {
                                        Label("Chụp ảnh", systemImage: "camera.fill")
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(SemanticColors.textPrimary)
                                            .padding(.horizontal, 14)
                                            .frame(minHeight: 48)
                                            .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 14, style: .continuous)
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
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(SemanticColors.dangerText)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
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
            .navigationTitle("Gửi khiếu nại")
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
                        Text(submitting ? "Đang gửi…" : "Gửi ngay")
                            .font(.body.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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

    private var selectedCategorySection: some View {
        let accentColor = category.forcesConfidentialToPm ? SemanticColors.dangerText : themeStore.palette.primary
        let accentBg = category.forcesConfidentialToPm ? SemanticColors.dangerBg : themeStore.palette.primaryLight

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: category.systemImage)
                    .font(.body.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(accentColor, in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(category.displayLabel)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(SemanticColors.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(category.shortHint)
                        .font(.caption)
                        .foregroundStyle(category.forcesConfidentialToPm ? accentColor : SemanticColors.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Button {
                    HapticsManager.selection()
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isChangingCategory.toggle()
                    }
                } label: {
                    Text(isChangingCategory ? "Đóng" : "Đổi")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 36)
                        .background(SemanticColors.surface, in: Capsule())
                        .overlay(Capsule().stroke(accentColor.opacity(0.45), lineWidth: 0.9))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(submitting)
                .layoutPriority(1)
                .accessibilityIdentifier("complaint_change_category_button")
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(accentBg.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(accentColor, lineWidth: 1.5)
            )
            .accessibilityIdentifier("complaint_selected_category_row")

            if isChangingCategory {
                WorkerComplaintCategoryGrid(
                    selectedCategory: category,
                    showConfidentialCue: true,
                    isDisabled: submitting,
                    identifierFor: { "complaint_category_\($0.rawValue)" }
                ) { cat in
                    HapticsManager.selection()
                    category = cat
                    errorMessage = nil
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isChangingCategory = false
                    }
                }
            }

            if category.forcesConfidentialToPm {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lock.shield.fill")
                        .foregroundStyle(SemanticColors.dangerText)
                    Text("Chỉ gửi riêng cho cấp trên, Quản lý dự án không xem được.")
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
                .accessibilityIdentifier("complaint_pm_confidential_note")
            }
        }
        .padding(14)
        .hrpCardSurface()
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
                    errorMessage = "Không đọc được ảnh này. Bạn chọn ảnh khác nhé."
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
                errorMessage = "Không xử lý được ảnh này. Bạn chọn ảnh khác nhỏ hơn 10 MB nhé."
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
                errorMessage = "Không lưu được ảnh vừa chụp. Bạn chụp lại nhé."
            }
        }
    }

    private func formFingerprint() -> String {
        "\(category.rawValue)|\(selectedEntryId)|\(description.trimmingCharacters(in: .whitespacesAndNewlines))|\(attachedPhotos.map(\.id).joined(separator: ","))"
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
                    description: description,
                    entryId: selectedEntryId.nilIfEmpty,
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
                errorMessage = "Chưa gửi được lúc này. Bạn thử bấm Gửi ngay lần nữa nhé."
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
    @Environment(\.openURL) private var openURL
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

    @State private var appealComposerOpen: Bool = false
    @State private var appealReason: String = ""
    @State private var submittingAppeal: Bool = false
    @State private var appealError: String? = nil
    @State private var appealIdempotencyKey: String = PublicJobsContract.newIdempotencyKey()
    @State private var lastAppealDraft: String? = nil

    var body: some View {
        NavigationStack {
            Group {
                if loading && detail == nil {
                    VStack(spacing: 12) {
                        ProgressView().tint(themeStore.palette.primary)
                        Text("Đang tải chi tiết…")
                            .font(.subheadline)
                            .foregroundStyle(SemanticColors.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(themeStore.palette.background)
                } else if let errorMessage, detail == nil {
                    VStack(spacing: 12) {
                        Text(errorMessage)
                            .font(.subheadline)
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
                        .font(.footnote)
                        .foregroundStyle(SemanticColors.warningText)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.warningBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }

                // Header card
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        HrpStatusBadge(
                            text: WorkerComplaintCategory.displayLabel(forRaw: d.category),
                            containerColor: themeStore.palette.primaryLight,
                            contentColor: themeStore.palette.primaryDark
                        )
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

                    if d.isAppealed {
                        HrpStatusBadge(
                            text: "Đã chuyển lên Ban Giám đốc (ẩn với QLDA)",
                            icon: "lock.shield.fill",
                            containerColor: SemanticColors.dangerBg,
                            contentColor: SemanticColors.dangerText,
                            borderColor: SemanticColors.dangerBorder
                        )
                    } else if d.isHrBodOnly {
                        HrpStatusBadge(
                            text: "Gửi riêng cấp trên",
                            icon: "lock.shield.fill",
                            containerColor: SemanticColors.dangerBg,
                            contentColor: SemanticColors.dangerText,
                            borderColor: SemanticColors.dangerBorder
                        )
                    }

                    if let proj = d.projectName {
                        metaRow("Nơi làm việc", value: proj)
                    }
                    metaRow("Ngày gửi", value: AttendanceDateUtils.formatTimestampVi(d.createdAt))
                    if let resolvedAt = d.resolvedAt {
                        metaRow("Xong lúc", value: AttendanceDateUtils.formatTimestampVi(resolvedAt))
                    }

                    Divider().overlay(SemanticColors.borderSubtle.opacity(0.6))

                    Text(d.description)
                        .font(.body)
                        .foregroundStyle(SemanticColors.textPrimary)
                }
                .padding(14)
                .hrpCardSurface()

                // Recipients & Assigned Handler card
                recipientsAndHandlerCard(d)

                // Resolution summary
                if let resolution = d.resolutionSummary {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundStyle(SemanticColors.successText)
                            Text("Kết quả từ công ty")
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

                // Appeal to BoD safeguard or post-appeal final notice
                if d.canAppeal {
                    appealSafeguardCard(d)
                } else if d.isClosed && d.isAppealed {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundStyle(SemanticColors.infoText)
                            Text("Đã được Ban Điều hành xem xét và chốt kết quả · Hotline \(d.hotlinePhone)")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(SemanticColors.infoText)
                        }
                        if let hotlineUrl = d.hotlineTelUrl {
                            callPillButton(title: "Gọi \(d.hotlinePhone)", url: hotlineUrl)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(SemanticColors.infoBg.opacity(0.65), in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                            .stroke(SemanticColors.infoBorder, lineWidth: 0.8)
                    )
                    .accessibilityIdentifier("complaint_post_appeal_closed_banner")
                }

                // Authenticated photo gallery
                if !d.photos.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HrpSectionHeading(title: "Ảnh đã gửi (\(d.photos.count))")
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
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .fill(SemanticColors.surfaceMuted)
                                                .frame(width: 96, height: 96)

                                            if let uiImg = photoImagesById[photo.photoId] {
                                                Image(uiImage: uiImg)
                                                    .resizable()
                                                    .scaledToFill()
                                                    .frame(width: 96, height: 96)
                                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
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
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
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
                    HrpSectionHeading(title: "Trao đổi với công ty (\(d.publicMessages.count))")

                    if d.publicMessages.isEmpty {
                        Text("Chưa có tin nhắn nào. Công ty sẽ trả lời bạn ngay tại đây.")
                            .font(.subheadline)
                            .foregroundStyle(SemanticColors.textSecondary)
                            .padding(.vertical, 4)
                    } else {
                        ForEach(d.publicMessages) { msg in
                            HStack {
                                if msg.isWorkerSender { Spacer(minLength: 32) }
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(msg.senderDisplayLabel)
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(msg.isWorkerSender ? themeStore.palette.primaryDark : SemanticColors.textPrimary)
                                        Spacer(minLength: 8)
                                        Text(AttendanceDateUtils.formatTimestampVi(msg.createdAt))
                                            .font(.system(size: 10).monospacedDigit())
                                            .foregroundStyle(SemanticColors.textMuted)
                                    }
                                    Text(msg.body)
                                        .font(.subheadline)
                                        .foregroundStyle(SemanticColors.textPrimary)
                                    if !msg.isWorkerSender,
                                       let phone = msg.senderPhone?.nilIfEmpty,
                                       let telUrl = WorkerComplaintContract.makeTelUrl(from: phone) {
                                        callPillButton(title: "Gọi \(phone)", url: telUrl, compact: true)
                                            .padding(.top, 2)
                                    }
                                }
                                .padding(12)
                                .background(
                                    msg.isWorkerSender ? themeStore.palette.primaryLight : SemanticColors.surfaceMuted,
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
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
                    .font(.footnote)
                    .foregroundStyle(SemanticColors.dangerText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
            }

            if d.isClosed {
                HStack(spacing: 8) {
                    Image(systemName: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(SemanticColors.textSecondary)
                    Text("Khiếu nại này đã đóng (\(WorkerComplaintStatus.displayLabel(forRaw: d.status))), không thể nhắn thêm.")
                        .font(.footnote)
                        .foregroundStyle(SemanticColors.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .accessibilityIdentifier("complaint_reply_closed_notice")
            } else {
                HStack(spacing: 8) {
                    TextField("Nhắn thêm cho công ty…", text: $replyText, axis: .vertical)
                        .lineLimit(1...4)
                        .disabled(sendingReply)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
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
                        .frame(width: 46, height: 46)
                        .background(
                            replyText.nilIfEmpty == nil ? SemanticColors.textMuted : themeStore.palette.primary,
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .disabled(sendingReply || replyText.nilIfEmpty == nil)
                    .accessibilityLabel("Gửi tin nhắn")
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

    private func recipientsAndHandlerCard(_ d: WorkerComplaintDetail) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HrpSectionHeading(title: "Nơi tiếp nhận & Người xử lý")

            if d.isHrBodOnly {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lock.shield.fill")
                        .foregroundStyle(SemanticColors.dangerText)
                    Text("Gửi riêng Phòng Nhân sự & Ban Điều hành (QLDA không xem được)")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(SemanticColors.dangerText)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SemanticColors.dangerBg.opacity(0.7), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                contactRow(
                    name: "Phòng Nhân sự & Ban Điều hành",
                    role: "Hotline hỗ trợ trực tiếp",
                    phoneDisplay: d.hotlinePhone,
                    telUrl: d.hotlineTelUrl
                )
            } else {
                ForEach(d.projectManagers) { pm in
                    contactRow(
                        name: pm.displayName,
                        role: pm.roleLabel.nilIfEmpty ?? "Quản lý dự án",
                        phoneDisplay: pm.phone,
                        telUrl: WorkerComplaintContract.makeTelUrl(from: pm.phone)
                    )
                }

                contactRow(
                    name: "Phòng Nhân sự & Ban Điều hành",
                    role: "Hotline hỗ trợ trực tiếp",
                    phoneDisplay: d.hotlinePhone,
                    telUrl: d.hotlineTelUrl
                )
            }

            if let assigned = d.assignedHandler {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "person.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(themeStore.palette.primary)
                        Text(
                            assigned.roleLabel.nilIfEmpty.map { "Đang xử lý: \(assigned.displayName) (\($0))" }
                                ?? "Đang xử lý: \(assigned.displayName)"
                        )
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(SemanticColors.textPrimary)
                    }
                    if let phone = assigned.phone?.nilIfEmpty,
                       let telUrl = WorkerComplaintContract.makeTelUrl(from: phone) {
                        callPillButton(title: "Gọi \(phone)", url: telUrl, compact: true)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(themeStore.palette.primaryLight.opacity(0.65), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityIdentifier("complaint_assigned_handler_box")
            }

            if d.isClosed, let resolvedBy = d.resolvedByHandler {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(SemanticColors.successText)
                    Text(
                        resolvedBy.roleLabel.nilIfEmpty.map { "Người chốt kết quả: \(resolvedBy.displayName) (\($0))" }
                            ?? "Người chốt kết quả: \(resolvedBy.displayName)"
                    )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(SemanticColors.textSecondary)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hrpCardSurface()
        .accessibilityIdentifier("complaint_recipients_card")
    }

    private func contactRow(
        name: String,
        role: String,
        phoneDisplay: String?,
        telUrl: URL?
    ) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(SemanticColors.textPrimary)
                if !role.isEmpty {
                    Text(role)
                        .font(.caption2)
                        .foregroundStyle(SemanticColors.textSecondary)
                }
            }
            Spacer(minLength: 6)
            if let phoneDisplay = phoneDisplay?.nilIfEmpty, let telUrl {
                callPillButton(title: "Gọi \(phoneDisplay)", url: telUrl, compact: true)
            }
        }
        .padding(10)
        .hrpMutedTile(cornerRadius: 12)
    }

    private func callPillButton(title: String, url: URL, compact: Bool = false) -> some View {
        Button {
            HapticsManager.lightImpact()
            openURL(url)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "phone.fill")
                    .font(compact ? .caption2.weight(.bold) : .caption.weight(.bold))
                Text(title)
                    .font(compact ? .caption2.weight(.bold).monospacedDigit() : .footnote.weight(.bold).monospacedDigit())
                    .lineLimit(1)
            }
            .foregroundStyle(SemanticColors.successText)
            .padding(.horizontal, compact ? 10 : 12)
            .frame(minHeight: compact ? 32 : 38)
            .background(SemanticColors.successBg, in: Capsule())
            .overlay(Capsule().stroke(SemanticColors.successBorder, lineWidth: 0.8))
        }
        .buttonStyle(HrpPressableButtonStyle())
    }

    private func appealSafeguardCard(_ d: WorkerComplaintDetail) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .foregroundStyle(SemanticColors.warningText)
                Text("Chưa hài lòng với kết quả?")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SemanticColors.warningText)
            }

            Text("Nếu bạn thấy cách giải quyết chưa thỏa đáng, bạn có thể gửi trực tiếp lên Ban Giám đốc xem xét lại (ẩn hoàn toàn với QLDA).")
                .font(.footnote)
                .foregroundStyle(SemanticColors.textPrimary)

            Text("Lưu ý: Mỗi khiếu nại chỉ được gửi Ban Giám đốc xem xét 1 lần, kết luận của Ban Giám đốc là kết luận cuối cùng.")
                .font(.caption.weight(.semibold))
                .foregroundStyle(SemanticColors.warningText)

            if !appealComposerOpen {
                Button {
                    HapticsManager.lightImpact()
                    appealError = nil
                    appealComposerOpen = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.up.circle.fill")
                        Text("Chưa thỏa đáng — Gửi lên Ban Giám đốc")
                            .font(.subheadline.weight(.bold))
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .padding(.horizontal, 12)
                    .background(SemanticColors.dangerText, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .accessibilityIdentifier("complaint_open_appeal_button")
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Lý do bạn chưa đồng ý (tối thiểu 10 ký tự)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SemanticColors.textSecondary)
                        Spacer()
                        Text("\(appealReason.trimmingCharacters(in: .whitespacesAndNewlines).count)/\(WorkerComplaintContract.maxAppealReasonLength)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(SemanticColors.textMuted)
                    }

                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $appealReason)
                            .disabled(submittingAppeal)
                            .scrollContentBackground(.hidden)
                            .font(.subheadline)
                            .frame(minHeight: 100)
                            .padding(8)
                            .accessibilityIdentifier("complaint_appeal_reason_input")

                        if appealReason.isEmpty {
                            Text("Ví dụ: Công ty báo đã tính đủ công nhưng bảng lương của tôi vẫn thiếu 2 ca...")
                                .font(.footnote)
                                .foregroundStyle(SemanticColors.textMuted)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 16)
                                .allowsHitTesting(false)
                        }
                    }
                    .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(SemanticColors.borderSubtle, lineWidth: 0.9)
                    )

                    if let appealError {
                        Text(appealError)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(SemanticColors.dangerText)
                            .accessibilityIdentifier("complaint_appeal_error_text")
                    }

                    HStack(spacing: 10) {
                        Button {
                            appealComposerOpen = false
                            appealError = nil
                        } label: {
                            Text("Hủy")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(SemanticColors.textPrimary)
                                .padding(.horizontal, 16)
                                .frame(minHeight: 46)
                                .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                                )
                        }
                        .disabled(submittingAppeal)

                        Button {
                            submitAppeal()
                        } label: {
                            HStack(spacing: 6) {
                                if submittingAppeal { ProgressView().tint(.white) }
                                Text(submittingAppeal ? "Đang gửi…" : "Gửi lên Ban Giám đốc")
                                    .font(.subheadline.weight(.bold))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(SemanticColors.dangerText, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                        .disabled(submittingAppeal)
                        .accessibilityIdentifier("complaint_appeal_submit_button")
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SemanticColors.warningBg.opacity(0.6), in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                .stroke(SemanticColors.warningBorder, lineWidth: 0.9)
        )
        .accessibilityIdentifier("complaint_appeal_card")
    }

    private func metaRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.footnote)
                .foregroundStyle(SemanticColors.textSecondary)
            Spacer()
            Text(value)
                .font(.footnote.weight(.semibold).monospacedDigit())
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
            appealComposerOpen = false
            appealReason = ""
            appealError = nil
            lastAppealDraft = nil
            appealIdempotencyKey = PublicJobsContract.newIdempotencyKey()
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
            errorMessage = "Không tải được chi tiết khiếu nại."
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
                photoErrorById[photoId] = "Không mở được ảnh này."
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
            photoErrorById[photoId] = "Không tải được ảnh này."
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
                        messages: updatedMsgs,
                        hotlinePhone: current.hotlinePhone,
                        hotlineTel: current.hotlineTel,
                        recipientsSummary: current.recipientsSummary,
                        projectManagers: current.projectManagers,
                        assignedHandler: current.assignedHandler,
                        resolvedByHandler: current.resolvedByHandler,
                        canAppeal: current.canAppeal,
                        appealCount: current.appealCount,
                        appealedAt: current.appealedAt,
                        appealReason: current.appealReason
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
                replyError = "Chưa gửi được tin nhắn lúc này."
                HapticsManager.error()
            }
        }
    }

    @MainActor
    private func submitAppeal() {
        guard !submittingAppeal else { return }
        appealError = nil

        let trimmed = appealReason.trimmingCharacters(in: .whitespacesAndNewlines)
        if let last = lastAppealDraft, last != trimmed {
            appealIdempotencyKey = PublicJobsContract.newIdempotencyKey()
        }
        lastAppealDraft = trimmed
        let keyForReq = appealIdempotencyKey

        submittingAppeal = true
        Task {
            defer { submittingAppeal = false }
            do {
                let res = try await workerService.appealComplaint(
                    complaintId: complaintId,
                    reason: trimmed,
                    idempotencyKey: keyForReq
                )
                detail = res.complaint
                appealComposerOpen = false
                appealReason = ""
                appealError = nil
                lastAppealDraft = nil
                appealIdempotencyKey = PublicJobsContract.newIdempotencyKey()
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
                appealError = err.message
                HapticsManager.error()
                if err.statusCode == 409 {
                    appealIdempotencyKey = PublicJobsContract.newIdempotencyKey()
                    await loadDetail()
                }
            } catch {
                appealError = "Chưa gửi được yêu cầu lên Ban Giám đốc. Bạn thử lại nhé."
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
                    Text("Đang tải ảnh…")
                        .font(.subheadline)
                        .foregroundStyle(SemanticColors.textSecondary)
                } else if let errorMessage {
                    Text(errorMessage)
                        .font(.subheadline)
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
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    Text("Không hiển thị được ảnh.")
                        .font(.subheadline)
                        .foregroundStyle(SemanticColors.textSecondary)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(themeStore.palette.background)
            .navigationTitle("Ảnh đã gửi")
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
