import SwiftUI
import UIKit

@MainActor
final class WorkerSalaryAdvancesViewModel: ObservableObject {
    @Published var items: [WorkerSalaryAdvanceItem] = []
    @Published var summary: WorkerSalaryAdvanceSummary = .zero
    @Published var availableMonths: [String] = []
    @Published var selectedMonth: String? = nil
    @Published var lifetimeDisbursedAmountVnd: String? = nil
    @Published var page: Int = 1
    @Published var pageSize: Int = 25
    @Published var total: Int = 0

    @Published var loading: Bool = true
    @Published var isLoadingMore: Bool = false
    @Published var errorMessage: String? = nil
    @Published var featureNotEnabled: Bool = false
    @Published var sessionExpired: Bool = false

    @Published var evidenceImagesByKey: [String: UIImage] = [:]
    @Published var evidenceErrorsByKey: [String: String] = [:]
    @Published var loadingEvidenceKeys: Set<String> = []

    static let maxCachedEvidencePhotos = 30

    private let workerService: WorkerPortalService
    private let currentMonthProvider: () -> String
    private var hasResolvedInitialMonth: Bool = false
    private var loadToken: Int = 0
    private var evidenceLoadTokens: [String: Int] = [:]
    private var evidenceImageOrder: [String] = []

    init(
        workerService: WorkerPortalService,
        currentMonthProvider: @escaping () -> String = { PartnerFinanceFormatters.currentYearMonthVn() }
    ) {
        self.workerService = workerService
        self.currentMonthProvider = currentMonthProvider
    }

    var displaySummary: WorkerSalaryAdvanceDisplaySummary {
        WorkerSalaryAdvanceContract.computeDisplaySummary(
            items: items,
            totalItemsInPeriod: total,
            serverSummary: summary,
            selectedMonth: selectedMonth,
            lifetimeDisbursedAmountVnd: lifetimeDisbursedAmountVnd
        )
    }

    var canLoadMore: Bool {
        !loading && !isLoadingMore && !featureNotEnabled && items.count < total
    }

    static func evidenceCacheKey(requestId: String, version: Int) -> String {
        "\(requestId):\(version)"
    }

    func selectMonth(_ month: String?) async {
        let normalized = month?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        let next = (normalized?.uppercased() == "ALL") ? nil : normalized
        let monthChanged = (next != selectedMonth)
        hasResolvedInitialMonth = true
        guard monthChanged || featureNotEnabled || errorMessage != nil else { return }
        selectedMonth = next
        if monthChanged {
            items = []
            page = 1
            total = 0
            errorMessage = nil
        }
        await loadInitial()
    }

    func loadInitial() async {
        loadToken += 1
        let token = loadToken
        let shouldResolveDefaultMonth = !hasResolvedInitialMonth && selectedMonth == nil
        let targetMonth = shouldResolveDefaultMonth ? nil : selectedMonth

        loading = true
        isLoadingMore = false
        errorMessage = nil
        featureNotEnabled = false
        evidenceErrorsByKey = [:]

        defer {
            if token == loadToken {
                loading = false
            }
        }

        do {
            let res = try await workerService.fetchSalaryAdvances(
                month: targetMonth,
                page: 1,
                pageSize: pageSize
            )
            guard token == loadToken && !Task.isCancelled else { return }

            let sortedMonths = res.availableMonths.sorted(by: >)
            if !sortedMonths.isEmpty || targetMonth == nil {
                availableMonths = sortedMonths
            }

            if targetMonth == nil {
                let lifetime = WorkerSalaryAdvanceContract.computeDisplaySummary(
                    items: res.items,
                    totalItemsInPeriod: res.total,
                    serverSummary: res.summary,
                    selectedMonth: nil,
                    lifetimeDisbursedAmountVnd: nil
                )
                lifetimeDisbursedAmountVnd = lifetime.disbursedAmountVnd
            }

            if shouldResolveDefaultMonth {
                hasResolvedInitialMonth = true
                if let defaultMonth = WorkerSalaryAdvanceContract.resolveDefaultMonth(
                    availableMonths: sortedMonths,
                    currentMonthVn: currentMonthProvider()
                ) {
                    selectedMonth = defaultMonth
                    let monthRes = try await workerService.fetchSalaryAdvances(
                        month: defaultMonth,
                        page: 1,
                        pageSize: pageSize
                    )
                    guard token == loadToken && !Task.isCancelled else { return }
                    let monthSorted = monthRes.availableMonths.sorted(by: >)
                    if !monthSorted.isEmpty {
                        availableMonths = monthSorted
                    }
                    items = monthRes.items
                    summary = monthRes.summary
                    page = monthRes.page
                    pageSize = monthRes.pageSize
                    total = monthRes.total
                    return
                }
            }

            items = res.items
            summary = res.summary
            page = res.page
            pageSize = res.pageSize
            total = res.total
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            guard token == loadToken && !Task.isCancelled else { return }
            if err.isSessionExpired {
                sessionExpired = true
                return
            }
            if err.statusCode == 404 {
                featureNotEnabled = true
                hasResolvedInitialMonth = false
                items = []
                summary = .zero
                availableMonths = []
                lifetimeDisbursedAmountVnd = nil
                page = 1
                total = 0
                errorMessage = nil
                return
            }
            errorMessage = err.message
        } catch {
            guard token == loadToken && !Task.isCancelled else { return }
            errorMessage = "Không thể tải lịch sử ứng lương."
        }
    }

    func loadMore() async {
        guard canLoadMore else { return }
        let token = loadToken
        let targetMonth = selectedMonth
        let nextPage = page + 1

        isLoadingMore = true
        errorMessage = nil

        defer {
            if token == loadToken {
                isLoadingMore = false
            }
        }

        do {
            let res = try await workerService.fetchSalaryAdvances(
                month: targetMonth,
                page: nextPage,
                pageSize: pageSize
            )
            guard token == loadToken && !Task.isCancelled else { return }
            var seen = Set(items.map(\.requestId))
            let newItems = res.items.filter { seen.insert($0.requestId).inserted }
            let merged = items + newItems
            items = merged
            summary = res.summary
            if !res.availableMonths.isEmpty {
                availableMonths = res.availableMonths.sorted(by: >)
            }
            page = res.page
            pageSize = res.pageSize
            if res.items.isEmpty || newItems.isEmpty {
                total = merged.count
            } else {
                total = max(res.total, merged.count)
            }
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            guard token == loadToken && !Task.isCancelled else { return }
            if err.isSessionExpired {
                sessionExpired = true
                return
            }
            errorMessage = err.message
        } catch {
            guard token == loadToken && !Task.isCancelled else { return }
            errorMessage = "Không thể tải thêm phiếu ứng lương."
        }
    }

    func loadEvidencePhoto(requestId: String, version: Int, force: Bool = false) async {
        let key = Self.evidenceCacheKey(requestId: requestId, version: version)
        if !force && (evidenceImagesByKey[key] != nil || loadingEvidenceKeys.contains(key)) {
            return
        }
        let nextToken = (evidenceLoadTokens[key] ?? 0) + 1
        evidenceLoadTokens[key] = nextToken
        loadingEvidenceKeys.insert(key)
        evidenceErrorsByKey[key] = nil
        defer {
            if evidenceLoadTokens[key] == nextToken {
                loadingEvidenceKeys.remove(key)
            }
        }

        do {
            let data = try await workerService.fetchSalaryAdvanceEvidencePhoto(
                requestId: requestId,
                version: version
            )
            guard evidenceLoadTokens[key] == nextToken, !Task.isCancelled else { return }
            let decoded = await Task.detached(priority: .utility) {
                UIImage(data: data)
            }.value
            guard evidenceLoadTokens[key] == nextToken, !Task.isCancelled else { return }
            if let decoded {
                storeCachedEvidenceImage(decoded, forKey: key)
            } else {
                evidenceErrorsByKey[key] = "Không mở được ảnh."
            }
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            guard evidenceLoadTokens[key] == nextToken else { return }
            if err.isSessionExpired {
                sessionExpired = true
                return
            }
            evidenceErrorsByKey[key] = err.message
        } catch {
            guard evidenceLoadTokens[key] == nextToken else { return }
            evidenceErrorsByKey[key] = "Lỗi tải ảnh."
        }
    }

    private func storeCachedEvidenceImage(_ image: UIImage, forKey key: String) {
        evidenceImagesByKey[key] = image
        evidenceImageOrder.removeAll { $0 == key }
        evidenceImageOrder.append(key)
        while evidenceImageOrder.count > Self.maxCachedEvidencePhotos {
            let evicted = evidenceImageOrder.removeFirst()
            evidenceImagesByKey.removeValue(forKey: evicted)
        }
    }
}

struct WorkerSalaryAdvancesView: View {
    let workerService: WorkerPortalService
    @Binding var requestedMonth: String?
    var embeddedInPayrollHub: Bool = false
    let onSessionExpired: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore
    @StateObject private var viewModel: WorkerSalaryAdvancesViewModel
    @State private var activeLightbox: SalaryAdvanceLightboxItem? = nil

    init(
        workerService: WorkerPortalService,
        requestedMonth: Binding<String?> = .constant(nil),
        embeddedInPayrollHub: Bool = false,
        onSessionExpired: @escaping () -> Void
    ) {
        self.workerService = workerService
        self._requestedMonth = requestedMonth
        self.embeddedInPayrollHub = embeddedInPayrollHub
        self.onSessionExpired = onSessionExpired
        _viewModel = StateObject(wrappedValue: WorkerSalaryAdvancesViewModel(workerService: workerService))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    HrpSectionHeading(title: "Lịch sử ứng lương")
                    Spacer()
                    if !viewModel.featureNotEnabled && viewModel.total > 0 {
                        Text("\(viewModel.items.count)/\(viewModel.total) phiếu")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(SemanticColors.textSecondary)
                    }
                }

                if viewModel.featureNotEnabled {
                    featureNotEnabledCard
                } else {
                    kpiSummaryCard

                    if !viewModel.availableMonths.isEmpty {
                        monthFilterBar
                    }

                    if viewModel.loading && viewModel.items.isEmpty {
                        VStack(spacing: 10) {
                            ProgressView().tint(themeStore.palette.primary)
                            Text("Đang tải lịch sử ứng lương…")
                                .font(.footnote)
                                .foregroundStyle(SemanticColors.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                        .hrpCardSurface()
                    } else if let errorMessage = viewModel.errorMessage, viewModel.items.isEmpty {
                        errorCard(errorMessage)
                    } else if viewModel.items.isEmpty {
                        emptyStateCard
                    } else {
                        if let errorMessage = viewModel.errorMessage {
                            Text(errorMessage)
                                .font(.caption)
                                .foregroundStyle(SemanticColors.warningText)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(SemanticColors.warningBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                        .stroke(SemanticColors.warningBorder, lineWidth: 0.8)
                                )
                        }

                        LazyVStack(alignment: .leading, spacing: 14) {
                            ForEach(viewModel.items) { item in
                                salaryAdvanceCard(item)
                            }
                        }

                        if viewModel.canLoadMore {
                            HrpLoadMoreButton(
                                title: "Xem thêm (\(viewModel.items.count)/\(viewModel.total))",
                                isLoading: viewModel.isLoadingMore
                            ) {
                                Task { await viewModel.loadMore() }
                            }
                            .accessibilityIdentifier("salary_advance_load_more")
                        }
                    }
                }

                if !embeddedInPayrollHub {
                    payslipComingSoonNote
                }
            }
            .padding(16)
        }
        .background(themeStore.palette.background)
        .refreshable {
            await viewModel.loadInitial()
        }
        .task {
            if let reqMonth = requestedMonth?.nilIfEmpty {
                requestedMonth = nil
                await viewModel.selectMonth(reqMonth)
            } else {
                await viewModel.loadInitial()
            }
        }
        .onChange(of: requestedMonth) { next in
            guard let reqMonth = next?.nilIfEmpty else { return }
            requestedMonth = nil
            Task { await viewModel.selectMonth(reqMonth) }
        }
        .onChange(of: viewModel.sessionExpired) { expired in
            if expired { onSessionExpired() }
        }
        .fullScreenCover(item: $activeLightbox) { lightboxItem in
            let key = WorkerSalaryAdvancesViewModel.evidenceCacheKey(
                requestId: lightboxItem.requestId,
                version: lightboxItem.version
            )
            VlmbZoomableImageLightboxView(
                title: lightboxItem.voucherCode,
                subtitle: WorkerSalaryAdvanceContract.formatEvidenceKindLabel(lightboxItem.evidenceKind),
                image: viewModel.evidenceImagesByKey[key],
                loading: viewModel.loadingEvidenceKeys.contains(key),
                errorMessage: viewModel.evidenceErrorsByKey[key],
                onRetry: {
                    Task {
                        await viewModel.loadEvidencePhoto(
                            requestId: lightboxItem.requestId,
                            version: lightboxItem.version,
                            force: true
                        )
                    }
                },
                onClose: { activeLightbox = nil },
                containerAccessibilityId: "salary_advance_lightbox"
            )
            .environmentObject(themeStore)
        }
        .accessibilityIdentifier("vlmb_payroll_screen")
    }

    private var kpiSummaryCard: some View {
        let ds = viewModel.displaySummary
        let periodLabel = viewModel.selectedMonth.map {
            WorkerSalaryAdvanceContract.formatSalaryAdvanceMonthLabel($0)
        } ?? "Tất cả"

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(WorkerSalaryAdvanceContract.disbursedCardTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SemanticColors.heroIncomeText.opacity(0.9))
                    Text(PartnerFinanceFormatters.formatVndMinor(ds.disbursedAmountVnd))
                        .font(.title2.weight(.heavy).monospacedDigit())
                        .foregroundStyle(SemanticColors.heroIncomeText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text("\(ds.disbursedCount) phiếu đã nhận · \(periodLabel)")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(SemanticColors.heroIncomeText.opacity(0.85))
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(SemanticColors.successText)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                SemanticColors.heroIncomeBg,
                in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                    .stroke(SemanticColors.heroIncomeBorder, lineWidth: 0.8)
            )

            HStack(spacing: 8) {
                kpiMiniTile(
                    title: WorkerSalaryAdvanceContract.waitingCardTitle,
                    value: ds.waitingDisplayValue,
                    subtitle: ds.waitingDisplaySubtitle,
                    valueColor: SemanticColors.warningText
                )
                kpiMiniTile(
                    title: ds.secondaryRightTitle,
                    value: ds.secondaryRightValue,
                    subtitle: ds.secondaryRightSubtitle,
                    valueColor: ds.shouldShowLifetimeDisbursedCard
                        ? themeStore.palette.primaryDark
                        : SemanticColors.infoText
                )
            }
        }
        .padding(12)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusHero)
        .accessibilityIdentifier("salary_advance_kpi_card")
    }

    private func kpiMiniTile(
        title: String,
        value: String,
        subtitle: String?,
        valueColor: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(SemanticColors.textSecondary)
                .lineLimit(1)
            Text(value)
                .font(.footnote.weight(.heavy).monospacedDigit())
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(SemanticColors.textMuted)
                    .lineLimit(1)
            } else {
                Text(" ")
                    .font(.system(size: 10))
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)
    }

    private var monthFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(viewModel.availableMonths, id: \.self) { ym in
                    monthChip(
                        title: WorkerSalaryAdvanceContract.formatSalaryAdvanceMonthLabel(ym),
                        selected: viewModel.selectedMonth == ym,
                        id: "salary_advance_month_chip_\(ym)"
                    ) {
                        Task { await viewModel.selectMonth(ym) }
                    }
                }
                monthChip(
                    title: "Tất cả",
                    selected: viewModel.selectedMonth == nil,
                    id: "salary_advance_month_chip_ALL"
                ) {
                    Task { await viewModel.selectMonth(nil) }
                }
            }
        }
        .accessibilityIdentifier("salary_advance_month_filter_bar")
    }

    private func monthChip(
        title: String,
        selected: Bool,
        id: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            HapticsManager.selection()
            action()
        } label: {
            Text(title)
                .font(.footnote.weight(.bold))
                .foregroundStyle(selected ? .white : SemanticColors.textPrimary)
                .padding(.horizontal, 14)
                .frame(minHeight: 38)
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
        .accessibilityIdentifier(id)
    }

    private func salaryAdvanceCard(_ item: WorkerSalaryAdvanceItem) -> some View {
        let badge = WorkerSalaryAdvanceContract.resolveSalaryAdvanceStatusBadge(item)
        let style = badgeStyle(for: badge.tone)
        let paymentLabel = WorkerSalaryAdvanceContract.formatPaymentMethodLabel(item.paymentMethod)
        let isBankTransfer = item.paymentMethod.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().contains("TRANSFER")
            || item.paymentMethod.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().contains("BANK")

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(item.voucherCode)
                    .font(.caption.weight(.bold).monospaced())
                    .foregroundStyle(SemanticColors.textSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))

                Spacer(minLength: 6)

                HrpStatusBadge(
                    text: badge.label,
                    icon: style.icon,
                    containerColor: style.bg,
                    contentColor: style.fg,
                    borderColor: style.border
                )
            }

            HStack(alignment: .center, spacing: 10) {
                Text(PartnerFinanceFormatters.formatVndMinor(item.requestedAmountVnd))
                    .font(.title3.weight(.heavy).monospacedDigit())
                    .foregroundStyle(SemanticColors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Spacer(minLength: 8)

                HrpStatusBadge(
                    text: paymentLabel,
                    icon: isBankTransfer ? "building.columns.fill" : "banknote.fill",
                    containerColor: themeStore.palette.primaryLight,
                    contentColor: themeStore.palette.primaryDark
                )
            }

            if item.projectName != nil || item.employeeCode != nil {
                HStack(spacing: 6) {
                    Image(systemName: "building.2")
                        .font(.caption2)
                        .foregroundStyle(SemanticColors.textMuted)
                    let parts = [item.projectName, item.employeeCode.map { "Mã NV: \($0)" }].compactMap { $0 }
                    Text(parts.joined(separator: " · "))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(SemanticColors.textSecondary)
                        .lineLimit(2)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                if let eff = item.effectiveDate?.nilIfEmpty {
                    metaDateRow(WorkerSalaryAdvanceContract.effectiveDateLabel, value: AttendanceDateUtils.formatIsoDateVi(eff))
                }
                if let disbursedAt = item.disbursedAt?.nilIfEmpty {
                    metaDateRow("Đã chi lúc", value: AttendanceDateUtils.formatTimestampVi(disbursedAt))
                } else if let decidedAt = item.decidedAt?.nilIfEmpty {
                    metaDateRow("Duyệt lúc", value: AttendanceDateUtils.formatTimestampVi(decidedAt))
                } else if let createdAt = item.createdAt?.nilIfEmpty {
                    metaDateRow("Tạo lúc", value: AttendanceDateUtils.formatTimestampVi(createdAt))
                }
                if let reviewLabel = WorkerSalaryAdvanceContract.formatEvidenceReviewStateLabel(item.evidenceReviewState) {
                    metaDateRow("Đối chiếu", value: reviewLabel)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusXS)

            if !item.evidencePhotos.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Chứng từ (\(item.evidencePhotos.count))")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(SemanticColors.textPrimary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(item.evidencePhotos) { photo in
                                evidenceThumbnail(item: item, photo: photo)
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hrpCardSurface()
        .accessibilityIdentifier("salary_advance_card_\(item.requestId)")
    }

    private func evidenceThumbnail(
        item: WorkerSalaryAdvanceItem,
        photo: WorkerSalaryAdvanceEvidencePhoto
    ) -> some View {
        let key = WorkerSalaryAdvancesViewModel.evidenceCacheKey(
            requestId: item.requestId,
            version: photo.version
        )
        let image = viewModel.evidenceImagesByKey[key]
        let isLoading = viewModel.loadingEvidenceKeys.contains(key)
        let errorText = viewModel.evidenceErrorsByKey[key]
        let kindLabel = WorkerSalaryAdvanceContract.formatEvidenceKindLabel(photo.evidenceKind)

        return Button {
            HapticsManager.lightImpact()
            activeLightbox = SalaryAdvanceLightboxItem(
                requestId: item.requestId,
                voucherCode: item.voucherCode,
                version: photo.version,
                evidenceKind: photo.evidenceKind
            )
            if image == nil && !isLoading {
                Task {
                    await viewModel.loadEvidencePhoto(
                        requestId: item.requestId,
                        version: photo.version,
                        force: true
                    )
                }
            }
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                        .fill(SemanticColors.surfaceMuted)
                        .frame(width: 96, height: 96)

                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 96, height: 96)
                            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    } else if isLoading {
                        ProgressView()
                            .tint(themeStore.palette.primary)
                    } else if errorText != nil {
                        VStack(spacing: 4) {
                            Image(systemName: "arrow.clockwise.circle")
                                .font(.title3)
                                .foregroundStyle(SemanticColors.dangerText)
                            Text("Tải lại")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(SemanticColors.dangerText)
                        }
                    } else {
                        ProgressView()
                            .tint(SemanticColors.textMuted)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                        .stroke(
                            errorText != nil ? SemanticColors.dangerBorder : SemanticColors.borderSubtle,
                            lineWidth: 0.8
                        )
                )

                Text(kindLabel)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(SemanticColors.textSecondary)
                    .lineLimit(1)
                    .frame(width: 96)
            }
        }
        .buttonStyle(HrpPressableButtonStyle())
        .task(id: key) {
            await viewModel.loadEvidencePhoto(
                requestId: item.requestId,
                version: photo.version,
                force: false
            )
        }
        .accessibilityIdentifier("salary_advance_evidence_\(item.requestId)_\(photo.version)")
    }

    private func metaDateRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.caption2)
                .foregroundStyle(SemanticColors.textSecondary)
            Spacer()
            Text(value)
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(SemanticColors.textPrimary)
        }
    }

    private func badgeStyle(for tone: WorkerSalaryAdvanceStatusTone) -> (bg: Color, fg: Color, border: Color, icon: String?) {
        switch tone {
        case .success:
            return (SemanticColors.successBg, SemanticColors.successText, SemanticColors.successBorder, "checkmark.circle.fill")
        case .info:
            return (SemanticColors.infoBg, SemanticColors.infoText, SemanticColors.infoBorder, "clock.fill")
        case .warning:
            return (SemanticColors.warningBg, SemanticColors.warningText, SemanticColors.warningBorder, "hourglass")
        case .danger:
            return (SemanticColors.dangerBg, SemanticColors.dangerText, SemanticColors.dangerBorder, "xmark.circle.fill")
        case .neutral:
            return (SemanticColors.surfaceMuted, SemanticColors.textSecondary, SemanticColors.borderSubtle, nil)
        }
    }

    private var featureNotEnabledCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "clock.badge.questionmark")
                    .font(.title3)
                    .foregroundStyle(SemanticColors.infoText)
                    .frame(width: 40, height: 40)
                    .background(SemanticColors.infoBg, in: Circle())
                Text("Tính năng đang được kích hoạt trên hệ thống")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SemanticColors.infoText)
            }
            Text("Lịch sử ứng lương và chứng từ sẽ hiển thị ngay khi hệ thống hoàn tất kích hoạt. Bảng lương theo kỳ cũng sẽ xuất hiện tại đây khi công ty phát hành.")
                .font(.footnote)
                .foregroundStyle(SemanticColors.textSecondary)
            Button {
                HapticsManager.lightImpact()
                Task { await viewModel.loadInitial() }
            } label: {
                Label("Thử lại", systemImage: "arrow.clockwise")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(themeStore.palette.primary)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 38)
                    .background(SemanticColors.surface, in: Capsule())
                    .overlay(Capsule().stroke(themeStore.palette.primary.opacity(0.4), lineWidth: 0.9))
            }
            .buttonStyle(HrpPressableButtonStyle())
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SemanticColors.infoBg.opacity(0.55), in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
                .stroke(SemanticColors.infoBorder, lineWidth: 0.9)
        )
        .accessibilityIdentifier("salary_advance_not_enabled_card")
    }

    private func errorCard(_ message: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title2)
                .foregroundStyle(SemanticColors.dangerText)
            Text(message)
                .font(.footnote)
                .foregroundStyle(SemanticColors.dangerText)
                .multilineTextAlignment(.center)
            Button {
                Task { await viewModel.loadInitial() }
            } label: {
                Text("Thử lại")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 40)
                    .background(themeStore.palette.primary, in: Capsule())
            }
            .buttonStyle(HrpPressableButtonStyle())
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .hrpCardSurface()
    }

    private var emptyStateCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "wallet.pass")
                .font(.title2)
                .foregroundStyle(SemanticColors.textMuted)
            Text(
                viewModel.selectedMonth.map {
                    "Chưa có phiếu ứng lương trong \(WorkerSalaryAdvanceContract.formatSalaryAdvanceMonthLabel($0))."
                } ?? "Chưa có phiếu ứng lương nào."
            )
            .font(.footnote)
            .foregroundStyle(SemanticColors.textSecondary)
            .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .hrpCardSurface()
        .accessibilityIdentifier("salary_advance_empty")
    }

    private var payslipComingSoonNote: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "doc.text")
                .font(.caption)
                .foregroundStyle(SemanticColors.textMuted)
                .padding(.top, 1)
            Text("Bảng lương theo kỳ sẽ được hiển thị tại đây cùng lịch sử ứng lương khi công ty phát hành.")
                .font(.caption)
                .foregroundStyle(SemanticColors.textSecondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)
        .accessibilityIdentifier("salary_advance_payslip_note")
    }
}

private struct SalaryAdvanceLightboxItem: Identifiable {
    let requestId: String
    let voucherCode: String
    let version: Int
    let evidenceKind: String

    var id: String { "\(requestId):\(version)" }
}
