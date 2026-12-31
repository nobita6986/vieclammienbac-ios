import SwiftUI

struct PublicJobsView: View {
    let service: PublicJobsService
    let workerActor: PortalActor?
    var pendingDeepLinkSlug: String? = nil
    var onConsumeDeepLinkSlug: (() -> Void)? = nil
    var incomingRefCode: String? = nil
    var incomingCampaignId: String? = nil
    var workerReferralCode: String? = nil
    var workerShareBaseUrl: String? = nil
    var defaultBaseUrl: String = PortalEnvironment.defaultBaseUrl
    var onProvinceFilterChanged: ((String?) -> Void)? = nil
    let onSessionExpired: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore

    @State private var query = PublicJobsQuery()
    @State private var searchInput: String = ""
    @State private var items: [PublicJobItem] = []
    @State private var pagination: PublicJobsPagination? = nil
    @State private var facets: PublicJobsFacets? = nil
    @State private var loading: Bool = true
    @State private var loadingMore: Bool = false
    @State private var errorMessage: String? = nil

    @State private var filterSheetOpen: Bool = false
    @State private var selectedJobSlug: String? = nil
    @State private var quickApplyTarget: PublicJobItem? = nil
    @State private var loadTask: Task<Void, Never>? = nil

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                searchAndFilterBar

                if let refCode = incomingRefCode?.nilIfEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "person.2.fill")
                            .font(.caption)
                            .foregroundStyle(themeStore.palette.primary)
                        Text("Mã giới thiệu \(refCode) đang được áp dụng cho đơn ứng tuyển.")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(themeStore.palette.primaryDark)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(themeStore.palette.primaryLight, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    .accessibilityIdentifier("public_jobs_incoming_ref_banner")
                }

                if let facets {
                    HStack(spacing: 8) {
                        HrpSectionHeading(title: "Việc làm đang tuyển")
                        Spacer()
                        HrpStatusBadge(
                            text: "\(pagination?.totalCount ?? facets.totalPublishedCount) tin",
                            containerColor: SemanticColors.infoBg,
                            contentColor: SemanticColors.infoText,
                            borderColor: SemanticColors.infoBorder
                        )
                    }
                    .padding(.top, 2)
                }

                if loading && items.isEmpty {
                    loadingState
                } else if let errorMessage, items.isEmpty {
                    errorState(errorMessage)
                } else if items.isEmpty {
                    emptyState
                } else {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        PublicJobSummaryCard(
                            indexNumber: index + 1,
                            item: item,
                            referralShareUrl: referralShareUrl(forSlug: item.publicSlug),
                            onTapDetail: {
                                HapticsManager.lightImpact()
                                selectedJobSlug = item.publicSlug
                            },
                            onTapApply: {
                                HapticsManager.lightImpact()
                                quickApplyTarget = item
                            }
                        )
                    }

                    if let pg = pagination, pg.page < pg.totalPages {
                        HrpLoadMoreButton(
                            title: "Tải thêm việc làm (\(items.count)/\(pg.totalCount))",
                            isLoading: loadingMore
                        ) {
                            loadMore()
                        }
                        .accessibilityIdentifier("public_jobs_load_more")
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .background(themeStore.palette.background)
        .refreshable {
            await fetchPage(page: 1, append: false)
        }
        .scrollDismissesKeyboard(.interactively)
        .dismissKeyboardOnTapOutside()
        .task {
            consumePendingSlugIfNeeded()
            if items.isEmpty {
                await fetchPage(page: 1, append: false)
            }
        }
        .onChange(of: pendingDeepLinkSlug) { _ in
            consumePendingSlugIfNeeded()
        }
        .sheet(isPresented: $filterSheetOpen) {
            PublicJobsFilterSheet(
                initialQuery: query,
                facets: facets,
                onApply: { updated in
                    let previousProvince = query.provinceCode
                    query = updated
                    query.page = 1
                    if previousProvince != updated.provinceCode {
                        onProvinceFilterChanged?(updated.provinceCode)
                    }
                    triggerReload()
                }
            )
            .environmentObject(themeStore)
        }
        .sheet(item: Binding(
            get: { selectedJobSlug.map { JobSlugSheetItem(slug: $0) } },
            set: { selectedJobSlug = $0?.slug }
        )) { sheetItem in
            PublicJobDetailSheet(
                slug: sheetItem.slug,
                service: service,
                referralShareUrl: referralShareUrl(forSlug: sheetItem.slug),
                referralCode: workerActor?.isWorker == true ? workerReferralCode : nil,
                incomingRefCode: incomingRefCode,
                onSelectRelatedSlug: { nextSlug in
                    selectedJobSlug = nextSlug
                },
                onQuickApply: { item in
                    selectedJobSlug = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        quickApplyTarget = item
                    }
                }
            )
            .environmentObject(themeStore)
        }
        .sheet(item: $quickApplyTarget) { target in
            QuickApplySheet(
                target: target,
                service: service,
                workerActor: workerActor,
                incomingRefCode: incomingRefCode,
                incomingCampaignId: incomingCampaignId,
                portalBaseUrl: defaultBaseUrl,
                onSessionExpired: onSessionExpired
            )
            .environmentObject(themeStore)
        }
        .accessibilityIdentifier("public_jobs_screen")
    }

    private var searchAndFilterBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline)
                    .foregroundStyle(SemanticColors.textMuted)
                TextField("Tìm nhà máy, KCN, công việc…", text: $searchInput)
                    .font(.subheadline)
                    .submitLabel(.search)
                    .onSubmit {
                        query.q = searchInput.nilIfEmpty
                        query.page = 1
                        triggerReload()
                    }
                    .accessibilityIdentifier("public_jobs_search_input")

                if !searchInput.isEmpty {
                    Button {
                        searchInput = ""
                        query.q = nil
                        query.page = 1
                        triggerReload()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(SemanticColors.textMuted)
                            .frame(width: 32, height: 32)
                    }
                    .accessibilityLabel("Xóa từ khóa")
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, 6)
            .frame(minHeight: 44)
            .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                    .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
            )

            Button {
                HapticsManager.lightImpact()
                filterSheetOpen = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.subheadline.weight(.semibold))
                    Text("Lọc")
                        .font(.subheadline.weight(.bold))
                    if query.activeDialogFilterCount > 0 {
                        Text("\(query.activeDialogFilterCount)")
                            .font(.caption2.weight(.heavy).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(themeStore.palette.primary, in: Capsule())
                    }
                }
                .foregroundStyle(query.activeDialogFilterCount > 0 ? themeStore.palette.primaryDark : SemanticColors.textPrimary)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(
                    query.activeDialogFilterCount > 0 ? themeStore.palette.primaryLight : SemanticColors.surface,
                    in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                        .stroke(
                            query.activeDialogFilterCount > 0 ? themeStore.palette.primary.opacity(0.4) : SemanticColors.borderSubtle,
                            lineWidth: 0.8
                        )
                )
            }
            .buttonStyle(HrpPressableButtonStyle())
            .accessibilityIdentifier("public_jobs_filter_button")
        }
    }

    private var loadingState: some View {
        VStack(spacing: 10) {
            ProgressView()
                .tint(themeStore.palette.primary)
            Text("Đang tải danh sách việc làm…")
                .font(.footnote)
                .foregroundStyle(SemanticColors.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .hrpCardSurface()
    }

    private func errorState(_ message: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title2)
                .foregroundStyle(SemanticColors.dangerText)
            Text(message)
                .font(.footnote)
                .foregroundStyle(SemanticColors.dangerText)
                .multilineTextAlignment(.center)
            Button {
                triggerReload()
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
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "briefcase")
                .font(.title2)
                .foregroundStyle(SemanticColors.textMuted)
            Text(query.hasActiveFilters ? "Không có việc làm nào phù hợp bộ lọc hiện tại." : "Hiện chưa có tin tuyển dụng nào được đăng.")
                .font(.footnote)
                .foregroundStyle(SemanticColors.textSecondary)
                .multilineTextAlignment(.center)
            if query.hasActiveFilters {
                Button {
                    searchInput = ""
                    query = PublicJobsQuery()
                    triggerReload()
                } label: {
                    Text("Xóa bộ lọc")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(themeStore.palette.primary)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(themeStore.palette.primaryLight, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .hrpCardSurface()
    }

    private func consumePendingSlugIfNeeded() {
        if let slug = pendingDeepLinkSlug?.nilIfEmpty {
            selectedJobSlug = slug
            onConsumeDeepLinkSlug?()
        }
    }

    private func referralShareUrl(forSlug slug: String) -> URL? {
        guard workerActor?.isWorker == true,
              let code = workerReferralCode?.nilIfEmpty else {
            return nil
        }
        let base = workerShareBaseUrl?.nilIfEmpty ?? defaultBaseUrl
        return WorkerReferralContract.buildJobShareUrl(
            baseUrl: base,
            publicSlug: slug,
            referralCode: code
        )
    }

    private func triggerReload() {
        loadTask?.cancel()
        loadTask = Task {
            await fetchPage(page: 1, append: false)
        }
    }

    private func loadMore() {
        guard !loadingMore, let pg = pagination, pg.page < pg.totalPages else { return }
        loadTask?.cancel()
        loadTask = Task {
            await fetchPage(page: pg.page + 1, append: true)
        }
    }

    @MainActor
    private func fetchPage(page: Int, append: Bool) async {
        if append {
            loadingMore = true
        } else {
            loading = true
            errorMessage = nil
        }
        defer {
            loading = false
            loadingMore = false
        }
        var targetQuery = query
        targetQuery.page = page
        do {
            let result = try await service.fetchPublicJobs(query: targetQuery)
            if append {
                var merged = items
                let existingIds = Set(merged.map(\.id))
                for item in result.items where !existingIds.contains(item.id) {
                    merged.append(item)
                }
                items = merged
            } else {
                items = result.items
            }
            pagination = result.pagination
            facets = result.facets
            query.page = result.pagination.page
        } catch is CancellationError {
            return
        } catch let err as PortalApiError {
            if !append { errorMessage = err.message }
        } catch {
            if !append { errorMessage = PublicJobsContract.errorPublicJobsUnavailable }
        }
    }
}

private struct JobSlugSheetItem: Identifiable {
    let slug: String
    var id: String { slug }
}

private struct PublicJobSummaryCard: View {
    let indexNumber: Int
    let item: PublicJobItem
    var referralShareUrl: URL? = nil
    let onTapDetail: () -> Void
    let onTapApply: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // (2) Tên nhà máy / KCN / Tỉnh + thứ tự #1, #2...
            HStack(alignment: .top, spacing: 8) {
                Text("#\(indexNumber)")
                    .font(.caption.weight(.heavy).monospacedDigit())
                    .foregroundStyle(themeStore.palette.primaryDark)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(themeStore.palette.primaryLight, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.general.customerName)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(SemanticColors.textPrimary)
                        .lineLimit(2)

                    HStack(spacing: 4) {
                        Image(systemName: "mappin.and.ellipse")
                            .font(.caption2)
                            .foregroundStyle(themeStore.palette.primary)
                        Text("\(item.location.industrialParkName) · \(item.location.provinceName)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(SemanticColors.textSecondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            // (1) Mức thu nhập / Lương cơ bản (VND)
            if item.incomeRangeDisplay != nil || item.baseSalaryDisplay != nil {
                VStack(alignment: .leading, spacing: 2) {
                    if let income = item.incomeRangeDisplay {
                        Text("Thu nhập: \(income)")
                            .font(.subheadline.weight(.heavy).monospacedDigit())
                            .foregroundStyle(SemanticColors.heroIncomeText)
                    }
                    if let base = item.baseSalaryDisplay {
                        Text("Lương cơ bản: \(base)")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(SemanticColors.successText)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SemanticColors.heroIncomeBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                        .stroke(SemanticColors.heroIncomeBorder, lineWidth: 0.7)
                )
            }

            // (3) Ca làm việc & Hình thức (Thời vụ / Chính thức)
            HStack(spacing: 6) {
                HrpStatusBadge(
                    text: item.shiftPatternDisplay,
                    icon: "clock",
                    containerColor: SemanticColors.surfaceMuted,
                    contentColor: SemanticColors.textPrimary,
                    borderColor: SemanticColors.borderSubtle
                )
                if !item.laborTypesDisplay.isEmpty {
                    HrpStatusBadge(
                        text: item.laborTypesDisplay,
                        containerColor: themeStore.palette.primaryLight,
                        contentColor: themeStore.palette.primaryDark
                    )
                }
                if item.compensation.salaryAdvanceAvailable {
                    HrpStatusBadge(
                        text: "Có ứng lương",
                        containerColor: SemanticColors.infoBg,
                        contentColor: SemanticColors.infoText,
                        borderColor: SemanticColors.infoBorder
                    )
                }
                Spacer(minLength: 0)
            }

            Text(item.general.jobDescription)
                .font(.caption)
                .foregroundStyle(SemanticColors.textSecondary)
                .lineLimit(2)

            if let phone = item.contactPhone?.nilIfEmpty {
                PublicJobContactRow(
                    label: item.contactDisplayLabel,
                    phoneDisplay: phone,
                    telUrl: item.contactTelUrl,
                    compact: true,
                    callButtonId: "job_contact_call_\(item.id)"
                )
            }

            HStack(spacing: 8) {
                Button {
                    onTapDetail()
                } label: {
                    Text("Xem chi tiết")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(SemanticColors.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                .stroke(SemanticColors.borderSubtle, lineWidth: 0.7)
                        )
                }
                .buttonStyle(HrpPressableButtonStyle())
                .accessibilityIdentifier("job_detail_button_\(item.id)")

                Button {
                    onTapApply()
                } label: {
                    Text("Ứng tuyển")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .accessibilityIdentifier("job_apply_button_\(item.id)")
            }

            if let shareUrl = referralShareUrl {
                ShareLink(
                    item: shareUrl,
                    subject: Text(item.general.customerName),
                    message: Text("Tham khảo việc làm \(item.general.customerName) tại HRPartner:")
                ) {
                    Label("Giới thiệu bạn bè", systemImage: "square.and.arrow.up")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(themeStore.palette.primary)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(themeStore.palette.primaryLight.opacity(0.7), in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                .stroke(themeStore.palette.primary.opacity(0.32), lineWidth: 0.8)
                        )
                }
                .accessibilityIdentifier("job_refer_share_button_\(item.id)")
            }
        }
        .padding(14)
        .hrpCardSurface()
        .contentShape(Rectangle())
        .onTapGesture {
            onTapDetail()
        }
        .accessibilityIdentifier("job_card_\(item.id)")
    }
}

struct PublicJobContactRow: View {
    let label: String
    let phoneDisplay: String
    let telUrl: URL?
    var compact: Bool = true
    var callButtonId: String

    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                if !compact {
                    Text("Liên hệ tuyển dụng")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(SemanticColors.textSecondary)
                }
                HStack(spacing: 5) {
                    if compact {
                        Image(systemName: "person.fill")
                            .font(.caption2)
                            .foregroundStyle(SemanticColors.textMuted)
                    }
                    Text(label)
                        .font(compact ? .caption.weight(.semibold) : .footnote.weight(.bold))
                        .foregroundStyle(compact ? SemanticColors.textSecondary : SemanticColors.textPrimary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 6)
            if let telUrl {
                Button {
                    HapticsManager.lightImpact()
                    openURL(telUrl)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "phone.fill")
                            .font(compact ? .caption2.weight(.bold) : .caption.weight(.bold))
                        Text(compact ? phoneDisplay : "Gọi \(phoneDisplay)")
                            .font((compact ? Font.caption2 : Font.footnote).weight(.bold).monospacedDigit())
                            .lineLimit(1)
                    }
                    .foregroundStyle(SemanticColors.successText)
                    .padding(.horizontal, compact ? 10 : 12)
                    .frame(minHeight: compact ? 40 : 44)
                    .background(SemanticColors.successBg, in: Capsule())
                    .overlay(Capsule().stroke(SemanticColors.successBorder, lineWidth: 0.8))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .layoutPriority(1)
                .accessibilityIdentifier(callButtonId)
            } else {
                Text(phoneDisplay)
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(SemanticColors.textPrimary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, compact ? 6 : 8)
        .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)
    }
}

private struct PublicJobsFilterSheet: View {
    let initialQuery: PublicJobsQuery
    let facets: PublicJobsFacets?
    let onApply: (PublicJobsQuery) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var themeStore: ThemeStore

    @State private var draft: PublicJobsQuery

    init(initialQuery: PublicJobsQuery, facets: PublicJobsFacets?, onApply: @escaping (PublicJobsQuery) -> Void) {
        self.initialQuery = initialQuery
        self.facets = facets
        self.onApply = onApply
        _draft = State(initialValue: initialQuery)
    }

    private var availableParks: [PublicJobIndustrialParkFacet] {
        let allParks = facets?.industrialParks ?? []
        if let prov = draft.provinceCode?.nilIfEmpty {
            return allParks.filter { $0.provinceCode == prov }
        }
        return allParks
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let provinces = facets?.provinces, !provinces.isEmpty {
                        filterSection("Tỉnh / Thành phố") {
                            FlowWrapLayout(spacing: 8) {
                                filterChip(title: "Tất cả", selected: draft.provinceCode == nil) {
                                    draft.provinceCode = nil
                                    draft.industrialParkCode = nil
                                }
                                ForEach(provinces) { p in
                                    filterChip(
                                        title: "\(p.displayName) (\(p.jobCount))",
                                        selected: draft.provinceCode == p.provinceCode
                                    ) {
                                        if draft.provinceCode == p.provinceCode {
                                            draft.provinceCode = nil
                                            draft.industrialParkCode = nil
                                        } else {
                                            draft.provinceCode = p.provinceCode
                                            draft.industrialParkCode = nil
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if !availableParks.isEmpty {
                        filterSection("Khu công nghiệp") {
                            FlowWrapLayout(spacing: 8) {
                                filterChip(title: "Tất cả KCN", selected: draft.industrialParkCode == nil) {
                                    draft.industrialParkCode = nil
                                }
                                ForEach(availableParks) { park in
                                    filterChip(
                                        title: "\(park.displayName) (\(park.jobCount))",
                                        selected: draft.industrialParkCode == park.industrialParkCode
                                    ) {
                                        draft.industrialParkCode = draft.industrialParkCode == park.industrialParkCode ? nil : park.industrialParkCode
                                    }
                                }
                            }
                        }
                    }

                    if let laborTypes = facets?.laborTypes, !laborTypes.isEmpty {
                        filterSection("Hình thức lao động") {
                            FlowWrapLayout(spacing: 8) {
                                filterChip(title: "Tất cả", selected: draft.laborTypeKey == nil) {
                                    draft.laborTypeKey = nil
                                }
                                ForEach(laborTypes) { lt in
                                    filterChip(
                                        title: "\(lt.displayName) (\(lt.jobCount))",
                                        selected: draft.laborTypeKey == lt.laborTypeKey
                                    ) {
                                        draft.laborTypeKey = draft.laborTypeKey == lt.laborTypeKey ? nil : lt.laborTypeKey
                                    }
                                }
                            }
                        }
                    }

                    filterSection("Ca làm việc") {
                        FlowWrapLayout(spacing: 8) {
                            filterChip(title: "Tất cả", selected: draft.shiftPattern == nil) {
                                draft.shiftPattern = nil
                            }
                            ForEach(["DAY_ONLY", "TWO_SHIFTS", "THREE_SHIFTS", "OTHER"], id: \.self) { code in
                                filterChip(
                                    title: PublicJobsContract.shiftPatternLabels[code] ?? code,
                                    selected: draft.shiftPattern == code
                                ) {
                                    draft.shiftPattern = draft.shiftPattern == code ? nil : code
                                }
                            }
                        }
                    }

                    filterSection("Giới tính") {
                        FlowWrapLayout(spacing: 8) {
                            filterChip(title: "Tất cả", selected: draft.genderRequirement == nil) {
                                draft.genderRequirement = nil
                            }
                            ForEach(["ANY", "FEMALE", "MALE"], id: \.self) { code in
                                filterChip(
                                    title: PublicJobsContract.genderRequirementLabels[code] ?? code,
                                    selected: draft.genderRequirement == code
                                ) {
                                    draft.genderRequirement = draft.genderRequirement == code ? nil : code
                                }
                            }
                        }
                    }

                    Toggle(isOn: $draft.salaryAdvanceAvailable) {
                        Text("Chỉ xem việc có hỗ trợ ứng lương")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(SemanticColors.textPrimary)
                    }
                    .tint(themeStore.palette.primary)
                    .padding(12)
                    .hrpCardSurface()
                }
                .padding(16)
            }
            .background(themeStore.palette.background)
            .navigationTitle("Bộ lọc việc làm")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 8) {
                    Button {
                        HapticsManager.selection()
                        draft = PublicJobsQuery(q: draft.q)
                    } label: {
                        Text("Đặt lại")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(SemanticColors.textPrimary)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }

                    Button {
                        dismiss()
                    } label: {
                        Text("Đóng")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(SemanticColors.textSecondary)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                            )
                    }

                    Button {
                        HapticsManager.lightImpact()
                        onApply(draft)
                        dismiss()
                    } label: {
                        Text("Áp dụng")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .accessibilityIdentifier("filter_apply_button")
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
    }

    private func filterSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HrpSectionHeading(title: title)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hrpCardSurface()
    }

    private func filterChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            HapticsManager.selection()
            action()
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(selected ? themeStore.palette.primaryDark : SemanticColors.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(minHeight: 36)
                .background(
                    selected ? themeStore.palette.primaryLight : SemanticColors.surfaceMuted,
                    in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                        .stroke(selected ? themeStore.palette.primary : SemanticColors.borderSubtle, lineWidth: selected ? 1.2 : 0.7)
                )
        }
        .buttonStyle(HrpPressableButtonStyle())
    }
}

struct FlowWrapLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0
        var maxUsedWidth: CGFloat = 0

        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if rowWidth > 0 && rowWidth + spacing + size.width > maxWidth {
                totalHeight += rowHeight + spacing
                maxUsedWidth = max(maxUsedWidth, rowWidth)
                rowWidth = size.width
                rowHeight = size.height
            } else {
                rowWidth = rowWidth == 0 ? size.width : rowWidth + spacing + size.width
                rowHeight = max(rowHeight, size.height)
            }
        }
        totalHeight += rowHeight
        maxUsedWidth = max(maxUsedWidth, rowWidth)
        return CGSize(width: maxWidth.isFinite ? maxWidth : maxUsedWidth, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
