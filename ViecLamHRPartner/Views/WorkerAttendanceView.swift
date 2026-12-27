import SwiftUI
import UIKit

struct WorkerAttendanceView: View {
    @StateObject private var viewModel: WorkerAttendanceViewModel

    @EnvironmentObject private var themeStore: ThemeStore
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var now: Date = Date()
    @State private var datePickerOpen: Bool = false
    @State private var windowEndIso: String = AttendanceDateUtils.todayIsoVietnam()

    init(workerService: WorkerPortalService, onSessionExpired: @escaping () -> Void) {
        _viewModel = StateObject(
            wrappedValue: WorkerAttendanceViewModel(
                workerService: workerService,
                onSessionExpired: onSessionExpired
            )
        )
    }

    init(viewModel: WorkerAttendanceViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var todayIso: String {
        AttendanceDateUtils.todayIsoVietnam(now: now)
    }

    private var liveClockText: String {
        AttendanceDateUtils.formatTimeHmsVietnam(now: now)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                heroPunchCard

                HStack(spacing: 8) {
                    HrpSectionHeading(title: "Lịch sử chấm công")
                    Spacer()
                    historyModeToggle
                }

                if viewModel.historyViewMode == .month {
                    AttendanceMonthCalendarView(
                        selectedMonth: viewModel.selectedHistoryMonth,
                        selectedDateIso: viewModel.selectedHistoryDateIso,
                        todayIso: todayIso,
                        dayMarkers: viewModel.historyDayMarkers,
                        distinctDaysCount: viewModel.selectedMonthDistinctDaysCount,
                        completedCount: viewModel.selectedMonthCompletedCount,
                        incompleteCount: viewModel.selectedMonthIncompleteCount,
                        loadingMonth: viewModel.loadingMonthHistory,
                        onShiftMonth: { delta in
                            Task { await viewModel.shiftHistoryMonth(delta: delta, todayIso: todayIso) }
                        },
                        onSelectDate: { picked in
                            viewModel.selectedHistoryDateIso = (viewModel.selectedHistoryDateIso == picked) ? nil : picked
                        },
                        onSelectWholeMonth: {
                            viewModel.selectedHistoryDateIso = nil
                        }
                    )
                } else {
                    AttendanceWeekStripView(
                        selectedDateIso: viewModel.selectedHistoryDateIso,
                        todayIso: todayIso,
                        windowEndIso: $windowEndIso,
                        markedDates: viewModel.historyMarkedDates,
                        onSelectDate: { picked in
                            viewModel.selectedHistoryDateIso = (viewModel.selectedHistoryDateIso == picked) ? nil : picked
                        },
                        onSelectAll: {
                            viewModel.selectedHistoryDateIso = nil
                        },
                        onOpenDatePicker: {
                            datePickerOpen = true
                        }
                    )
                }

                if let historyErr = viewModel.historyError, viewModel.contextError == nil {
                    HStack(spacing: 8) {
                        Text(historyErr)
                            .font(.caption)
                            .foregroundStyle(SemanticColors.warningText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Thử lại") {
                            Task { await viewModel.loadAll(prefetchGps: false) }
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(themeStore.palette.primary)
                    }
                    .padding(12)
                    .background(SemanticColors.warningBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                            .stroke(SemanticColors.warningBorder, lineWidth: 0.8)
                    )
                    .accessibilityIdentifier("attendance_history_error_banner")
                }

                if !viewModel.loadingContext && !viewModel.loadingMonthHistory && viewModel.displayedHistoryItems.isEmpty && viewModel.contextError == nil && viewModel.historyError == nil {
                    VStack(spacing: 8) {
                        Text(
                            viewModel.selectedHistoryDateIso.map {
                                "Chưa có nhật ký chấm công trong ngày \(AttendanceDateUtils.formatIsoDateVi($0))."
                            } ?? (viewModel.historyViewMode == .month
                                ? "Chưa có lượt chấm công nào trong \(AttendanceDateUtils.formatYearMonthHeadingVi(viewModel.selectedHistoryMonth))."
                                : "Chưa có lượt chấm công nào được ghi nhận.")
                        )
                        .font(.footnote)
                        .foregroundStyle(SemanticColors.textSecondary)
                        .multilineTextAlignment(.center)

                        if viewModel.selectedHistoryDateIso != nil {
                            Button(viewModel.historyViewMode == .month ? "Xem cả tháng" : "Xem tất cả") {
                                viewModel.selectedHistoryDateIso = nil
                            }
                            .font(.caption.weight(.bold))
                            .foregroundStyle(themeStore.palette.primary)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity)
                    .hrpCardSurface()
                    .accessibilityIdentifier("attendance_history_empty")
                }

                ForEach(viewModel.displayedHistoryItems) { shift in
                    AttendanceShiftHistoryCard(
                        shift: shift,
                        onViewPhoto: { eventId in
                            HapticsManager.lightImpact()
                            viewModel.openPhotoPreview(eventId: eventId)
                        }
                    )
                }

                if shouldShowManualLoadMore {
                    HrpLoadMoreButton(
                        title: "Tải thêm lịch sử",
                        isLoading: viewModel.loadingMoreHistory
                    ) {
                        Task { await viewModel.loadMoreHistory() }
                    }
                    .accessibilityIdentifier("attendance_history_load_more")
                }
            }
            .padding(16)
        }
        .background(themeStore.palette.background)
        .refreshable {
            await viewModel.loadAll()
        }
        .onReceive(timer) { tick in
            now = tick
        }
        .task {
            windowEndIso = AttendanceDateUtils.resolveSlidingWindowEnd(
                selectedIso: viewModel.selectedHistoryDateIso,
                currentWindowEnd: nil,
                todayIso: todayIso
            )
            await viewModel.loadAll()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                Task { await viewModel.refreshOnForeground() }
            }
        }
        .sheet(isPresented: $viewModel.showCameraSheet) {
            CameraCaptureView(
                onCaptured: { img in
                    viewModel.handleCapturedImage(img)
                },
                onCancel: {
                    viewModel.handleCameraCancelled()
                }
            )
            .ignoresSafeArea()
        }
        .sheet(isPresented: $datePickerOpen) {
            AttendanceDatePickerSheet(
                selectedDateIso: viewModel.selectedHistoryDateIso ?? todayIso,
                todayIso: todayIso,
                onSelect: { picked in
                    windowEndIso = AttendanceDateUtils.resolveSlidingWindowEnd(
                        selectedIso: picked,
                        currentWindowEnd: nil,
                        todayIso: todayIso
                    )
                    if let ym = AttendanceDateUtils.yearMonth(fromIsoDate: picked) {
                        viewModel.selectedHistoryMonth = ym
                    }
                    viewModel.selectedHistoryDateIso = picked
                }
            )
            .environmentObject(themeStore)
        }
        .fullScreenCover(item: Binding(
            get: { viewModel.previewPhotoEventId.map { PhotoPreviewItem(eventId: $0) } },
            set: { if $0 == nil { viewModel.previewPhotoEventId = nil } }
        )) { item in
            VlmbZoomableImageLightboxView(
                title: "Ảnh xác thực chấm công",
                image: viewModel.previewPhotoImage,
                loading: viewModel.previewPhotoLoading,
                errorMessage: viewModel.previewPhotoExpired
                    ? (viewModel.previewPhotoError ?? WorkerPortalService.expiredPhotoNotice)
                    : viewModel.previewPhotoError,
                isWarningState: viewModel.previewPhotoExpired,
                onRetry: viewModel.previewPhotoExpired ? nil : {
                    viewModel.openPhotoPreview(eventId: item.eventId)
                },
                onClose: { viewModel.previewPhotoEventId = nil },
                containerAccessibilityId: "attendance_photo_dialog",
                messageAccessibilityId: "attendance_photo_dialog_message"
            )
            .environmentObject(themeStore)
        }
        .accessibilityIdentifier("vlmb_attendance_screen")
    }

    private var heroPunchCard: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Chấm công")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(SemanticColors.textPrimary)
                Spacer()
                HrpStatusBadge(
                    text: AttendanceDateUtils.formatVietnameseWeekdayAndDate(todayIso),
                    containerColor: themeStore.palette.primaryLight,
                    contentColor: themeStore.palette.primaryDark
                )
            }

            // Centered digital clock (no gray box, no GMT+7 subtitle)
            Text(liveClockText)
                .font(.system(size: 36, weight: .bold).monospacedDigit())
                .contentTransition(.numericText())
                .foregroundStyle(SemanticColors.textPrimary)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("attendance_live_digital_clock")

            if viewModel.loadingContext {
                ProgressView()
                    .tint(themeStore.palette.primary)
                    .padding(.vertical, 16)
            } else if let ctxError = viewModel.contextError {
                VStack(spacing: 8) {
                    Text(ctxError)
                        .font(.caption)
                        .foregroundStyle(SemanticColors.dangerText)
                        .multilineTextAlignment(.center)
                    if !viewModel.contextForbidden {
                        Button("Thử lại") {
                            Task { await viewModel.loadAll() }
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(themeStore.palette.primary)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity)
                .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                        .stroke(SemanticColors.dangerBorder, lineWidth: 0.8)
                )
                .accessibilityIdentifier(viewModel.contextForbidden ? "attendance_forbidden_banner" : "attendance_error_banner")
            } else if let ctx = viewModel.attContext {
                projectSection(ctx)

                // Centerpiece 164pt circular orange CHẤM CÔNG button
                VStack(spacing: 8) {
                    let actionEnabled = !viewModel.punching && (viewModel.canPunchOut || viewModel.canPunchIn)
                    Button {
                        viewModel.beginPunchFlow()
                    } label: {
                        VStack(spacing: 6) {
                            if viewModel.punching {
                                ProgressView()
                                    .tint(.white)
                                    .scaleEffect(1.2)
                            } else {
                                Image(systemName: "clock.badge.checkmark.fill")
                                    .font(.system(size: 30, weight: .bold))
                            }
                            Text("CHẤM CÔNG")
                                .font(.subheadline.weight(.heavy))
                        }
                        .foregroundStyle(.white)
                        .frame(width: 164, height: 164)
                        .background(
                            Circle()
                                .fill(actionEnabled ? themeStore.palette.primary : SemanticColors.textMuted.opacity(0.45))
                        )
                        .shadow(color: actionEnabled ? themeStore.palette.primary.opacity(0.28) : .clear, radius: 12, x: 0, y: 6)
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .disabled(!actionEnabled)
                    .accessibilityIdentifier("attendance_punch_button")

                    if viewModel.punching {
                        Text(viewModel.punchStatusLabel)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(themeStore.palette.primary)
                            .accessibilityIdentifier("attendance_punch_status_label")
                    } else if let blocked = viewModel.blockedReasonLabel {
                        Text(blocked)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(SemanticColors.textSecondary)
                            .multilineTextAlignment(.center)
                            .accessibilityIdentifier("attendance_next_action_label")
                    }
                }
                .padding(.vertical, 6)

                compactGpsIndicator

                if let permTitle = viewModel.permissionRecoveryTitle,
                   let permMessage = viewModel.permissionRecoveryMessage {
                    permissionRecoveryCard(title: permTitle, message: permMessage)
                }

                if let punchError = viewModel.punchError {
                    punchErrorCard(punchError)
                }

                if let ok = viewModel.punchResult {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(SemanticColors.successText)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Đã ghi nhận giờ chấm công")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(SemanticColors.successText)
                            Text(
                                "Thời gian: \(AttendanceDateUtils.formatTimestampVi(ok.recordedAt))"
                                    + (ok.replayed ? " (Đã đồng bộ trước đó)" : "")
                            )
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(SemanticColors.successText)
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background(SemanticColors.successBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                            .stroke(SemanticColors.successBorder, lineWidth: 0.8)
                    )
                    .accessibilityIdentifier("attendance_punch_success_box")
                }

                if let openShift = ctx.openShift {
                    openShiftSection(ctx: ctx, openShift: openShift)
                }

                if ctx.eligibleEpisodes.isEmpty && ctx.openShift == nil {
                    ineligibleOnlySection(ctx)
                } else if !ctx.eligibleEpisodes.isEmpty && !ctx.ineligibleEpisodes.isEmpty && ctx.openShift == nil {
                    ineligibleExtraSection(ctx)
                }

                if let stale = ctx.staleOpenShift {
                    staleShiftBanner(ctx: ctx, stale: stale)
                }
            }
        }
        .padding(14)
        .background(
            LinearGradient(
                colors: [themeStore.palette.primary.opacity(0.06), SemanticColors.surface],
                startPoint: .top,
                endPoint: .bottom
            ),
            in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusHero, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusHero, style: .continuous)
                .stroke(SemanticColors.borderSubtle.opacity(0.85), lineWidth: 0.65)
        )
        .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
    }

    @ViewBuilder
    private func projectSection(_ ctx: WorkerAttendanceContext) -> some View {
        if ctx.eligibleEpisodes.count > 1 && ctx.openShift == nil {
            VStack(alignment: .leading, spacing: 6) {
                Text("Chọn dự án chấm công:")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(SemanticColors.textSecondary)
                ForEach(ctx.eligibleEpisodes) { ep in
                    let selected = ep.entryId == viewModel.selectedEntryId
                    Button {
                        HapticsManager.selection()
                        viewModel.selectedEntryId = ep.entryId
                    } label: {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ep.projectDisplayName)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(SemanticColors.textPrimary)
                                if let addr = ep.location.address {
                                    Text(addr)
                                        .font(.caption2)
                                        .foregroundStyle(SemanticColors.textSecondary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                            if selected {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(themeStore.palette.primary)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .frame(minHeight: 44)
                        .background(
                            selected ? themeStore.palette.primaryLight.opacity(0.75) : SemanticColors.surfaceMuted,
                            in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                .stroke(selected ? themeStore.palette.primary : SemanticColors.borderSubtle, lineWidth: selected ? 1.2 : 0.7)
                        )
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .disabled(viewModel.punching)
                    .accessibilityIdentifier("attendance_episode_choice_\(ep.entryId)")
                }
            }
        } else if let only = ctx.eligibleEpisodes.first {
            Text(only.projectDisplayName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SemanticColors.textSecondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("attendance_active_project_card")
        }
    }

    @ViewBuilder
    private var compactGpsIndicator: some View {
        if viewModel.prefetchedGpsLoading {
            HStack(spacing: 4) {
                Image(systemName: "location.fill")
                    .font(.caption2)
                    .foregroundStyle(SemanticColors.textSecondary)
                Text("Đang lấy vị trí…")
                    .font(.caption2)
                    .foregroundStyle(SemanticColors.textSecondary)
            }
            .accessibilityIdentifier("attendance_gps_loading_badge")
        } else if viewModel.prefetchedGps != nil {
            HStack(spacing: 6) {
                Text("✓ Đã lấy được vị trí hiện tại")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(SemanticColors.successText)
                Button {
                    HapticsManager.selection()
                    Task { await viewModel.refreshPrefetchedGps() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(SemanticColors.textSecondary)
                        .frame(width: 28, height: 28)
                }
                .disabled(viewModel.punching)
                .accessibilityLabel("Làm mới vị trí")
                .accessibilityIdentifier("attendance_refresh_gps_button")
            }
            .accessibilityIdentifier("attendance_gps_ready_badge")
        } else if let gpsErr = viewModel.prefetchedGpsError, viewModel.permissionRecoveryTitle == nil {
            HStack(spacing: 8) {
                Text(gpsErr)
                    .font(.caption2)
                    .foregroundStyle(SemanticColors.warningText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if viewModel.prefetchedNeedsAppSettings {
                    Button("Mở Cài đặt") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(themeStore.palette.primary)
                    .disabled(viewModel.punching)
                } else {
                    Button("Thử lại") {
                        Task { await viewModel.refreshPrefetchedGps() }
                    }
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(themeStore.palette.primary)
                    .disabled(viewModel.punching)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(SemanticColors.warningBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                    .stroke(SemanticColors.warningBorder, lineWidth: 0.8)
            )
            .accessibilityIdentifier("attendance_gps_warning_badge")
        }
    }

    private func permissionRecoveryCard(title: String, message: String) -> some View {
        let iconName = !viewModel.locationServicesEnabled || viewModel.locationAuthStatus == .denied || viewModel.locationAuthStatus == .restricted
            ? "location.slash.fill"
            : (viewModel.cameraPermissionNeedsSettings ? "camera.fill" : "exclamationmark.shield.fill")

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: iconName)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SemanticColors.warningText)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(SemanticColors.warningText)
                    Text(message)
                        .font(.caption2)
                        .foregroundStyle(SemanticColors.textPrimary)
                }
                Spacer(minLength: 4)
            }

            HStack(spacing: 8) {
                if viewModel.showPermissionGrantButton {
                    Button {
                        HapticsManager.lightImpact()
                        Task { await viewModel.requestMissingPermissionsFromUser() }
                    } label: {
                        Text("Cấp quyền ngay")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 36)
                            .background(themeStore.palette.primary, in: Capsule())
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .disabled(viewModel.punching)
                    .accessibilityIdentifier("attendance_grant_permissions_button")
                }

                if viewModel.showPermissionSettingsButton {
                    Button {
                        HapticsManager.lightImpact()
                        if let url = URL(string: viewModel.settingsUrlString) {
                            openURL(url)
                        }
                    } label: {
                        Text("Mở Cài đặt")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(themeStore.palette.primary)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 36)
                            .background(SemanticColors.surface, in: Capsule())
                            .overlay(Capsule().stroke(themeStore.palette.primary.opacity(0.45), lineWidth: 0.9))
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .disabled(viewModel.punching)
                    .accessibilityIdentifier("attendance_permission_open_settings_button")
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SemanticColors.warningBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                .stroke(SemanticColors.warningBorder, lineWidth: 0.9)
        )
        .accessibilityIdentifier("attendance_permission_recovery_card")
    }

    private func punchErrorCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message)
                .font(.caption)
                .foregroundStyle(SemanticColors.dangerText)
            HStack(spacing: 8) {
                if viewModel.pendingRetryPunch != nil {
                    Button {
                        viewModel.retrySameRequest()
                    } label: {
                        Label("Gửi lại", systemImage: "arrow.clockwise")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(themeStore.palette.primary)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 38)
                            .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                    }
                    .disabled(viewModel.punching)
                    .accessibilityIdentifier("attendance_retry_same_request_button")
                } else if viewModel.pendingCapturedPhotoBytes != nil {
                    Button {
                        viewModel.retryFreshGpsWithKeptPhoto()
                    } label: {
                        Label("Lấy lại GPS & gửi", systemImage: "location.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(themeStore.palette.primary)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 38)
                            .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                    }
                    .disabled(viewModel.punching)
                    .accessibilityIdentifier("attendance_retry_gps_button")
                }

                if viewModel.showOpenAppSettingsButton {
                    Button("Mở Cài đặt") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(SemanticColors.dangerText)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                    .disabled(viewModel.punching)
                    .accessibilityIdentifier("attendance_open_app_settings_button")
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                .stroke(SemanticColors.dangerBorder, lineWidth: 0.8)
        )
        .accessibilityIdentifier("attendance_punch_error_box")
    }

    @ViewBuilder
    private func openShiftSection(ctx: WorkerAttendanceContext, openShift: AttendanceOpenShift) -> some View {
        let projectName = projectNameMap(ctx)[openShift.projectId]
            ?? viewModel.historyItems.first(where: { $0.eventId == openShift.eventId })?.project.nilIfEmpty
        if openShift.projectChangedMidShift || !openShift.checkoutAllowed {
            VStack(alignment: .leading, spacing: 4) {
                Text(projectName.map { "Đang có ca mở (\($0))" } ?? "Đang có ca mở")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(SemanticColors.warningText)
                Text("Ca ngày \(AttendanceDateUtils.formatIsoDateVi(openShift.shiftBusinessDate)) · Đã vào lúc: \(AttendanceDateUtils.formatTimestampVi(openShift.recordedAt))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(SemanticColors.warningText)
                Text("Hồ sơ làm việc đã chuyển dự án giữa ca nên không thể chấm công Ra cho ca mở này. Vui lòng liên hệ nhân sự HRP để được hỗ trợ.")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(SemanticColors.dangerText)
                    .accessibilityIdentifier("attendance_open_shift_blocked_warning")
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SemanticColors.warningBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                    .stroke(SemanticColors.warningBorder, lineWidth: 0.8)
            )
            .accessibilityIdentifier("attendance_open_shift_banner")
        } else {
            Text("Đã chấm lúc \(AttendanceDateUtils.formatTimestampVi(openShift.recordedAt))")
                .font(.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(SemanticColors.infoText)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(SemanticColors.infoBg, in: Capsule())
                .overlay(Capsule().stroke(SemanticColors.infoBorder, lineWidth: 0.8))
                .accessibilityIdentifier("attendance_open_shift_banner")
        }
    }

    private func ineligibleOnlySection(_ ctx: WorkerAttendanceContext) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if ctx.ineligibleEpisodes.isEmpty {
                Text("Hiện chưa có dự án nào đủ điều kiện chấm công (hoặc dự án chưa xác nhận tọa độ).")
                    .font(.caption2)
                    .foregroundStyle(SemanticColors.warningText)
            } else {
                Text("Chưa có đợt làm việc đủ điều kiện chấm công:")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(SemanticColors.warningText)
                ForEach(ctx.ineligibleEpisodes) { ep in
                    Text("• \(ep.projectDisplayName): \(WorkerFormatters.formatIneligibleReason(ep))")
                        .font(.caption2)
                        .foregroundStyle(SemanticColors.warningText)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SemanticColors.warningBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                .stroke(SemanticColors.warningBorder, lineWidth: 0.8)
        )
        .accessibilityIdentifier("attendance_no_eligible_episodes")
    }

    private func ineligibleExtraSection(_ ctx: WorkerAttendanceContext) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Đợt chưa thể chấm công:")
                .font(.caption2.weight(.bold))
                .foregroundStyle(SemanticColors.warningText)
            ForEach(ctx.ineligibleEpisodes) { ep in
                Text("• \(ep.projectDisplayName): \(WorkerFormatters.formatIneligibleReason(ep))")
                    .font(.caption2)
                    .foregroundStyle(SemanticColors.warningText)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SemanticColors.warningBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                .stroke(SemanticColors.warningBorder, lineWidth: 0.8)
        )
        .accessibilityIdentifier("attendance_ineligible_episodes")
    }

    private func staleShiftBanner(ctx: WorkerAttendanceContext, stale: AttendanceStaleOpenShift) -> some View {
        let bannerText = WorkerFormatters.formatStaleOpenShiftBannerText(
            stale: stale,
            context: ctx,
            historyItems: viewModel.historyItems
        )
        return HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(SemanticColors.warningText)
            Text(bannerText)
                .font(.caption2)
                .foregroundStyle(SemanticColors.warningText)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SemanticColors.warningBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                .stroke(SemanticColors.warningBorder, lineWidth: 0.8)
        )
        .accessibilityIdentifier("attendance_stale_open_shift_banner")
    }

    private var shouldShowManualLoadMore: Bool {
        guard !viewModel.loadingMonthHistory, viewModel.historyHasMore else { return false }
        if viewModel.historyViewMode == .week { return true }
        guard let oldestRecorded = viewModel.historyItems.last?.recordedAt,
              let oldestIso = AttendanceDateUtils.isoDateVietnam(fromTimestamp: oldestRecorded) else {
            return true
        }
        return String(oldestIso.prefix(7)) >= viewModel.selectedHistoryMonth
    }

    private var historyModeToggle: some View {
        HStack(spacing: 4) {
            historyModeChip(
                title: "Tuần",
                selected: viewModel.historyViewMode == .week,
                id: "attendance_history_mode_week"
            ) {
                Task { await viewModel.switchHistoryViewMode(.week) }
            }
            historyModeChip(
                title: "Tháng",
                selected: viewModel.historyViewMode == .month,
                id: "attendance_history_mode_month"
            ) {
                Task { await viewModel.switchHistoryViewMode(.month) }
            }
        }
        .padding(3)
        .background(SemanticColors.surfaceMuted, in: Capsule())
        .overlay(Capsule().stroke(SemanticColors.borderSubtle, lineWidth: 0.7))
    }

    private func historyModeChip(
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
                .font(.caption2.weight(.bold))
                .foregroundStyle(selected ? .white : SemanticColors.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    selected ? themeStore.palette.primary : Color.clear,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func projectNameMap(_ ctx: WorkerAttendanceContext) -> [String: String] {
        var map: [String: String] = [:]
        for ep in ctx.eligibleEpisodes { map[ep.projectId] = ep.projectDisplayName }
        for ep in ctx.ineligibleEpisodes { map[ep.projectId] = ep.projectDisplayName }
        return map
    }
}

private struct AttendanceWeekStripView: View {
    let selectedDateIso: String?
    let todayIso: String
    @Binding var windowEndIso: String
    let markedDates: Set<String>
    let onSelectDate: (String) -> Void
    let onSelectAll: () -> Void
    let onOpenDatePicker: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore

    private var weekDates: [String] {
        (0...6).reversed().map { AttendanceDateUtils.addDays(windowEndIso, deltaDays: -$0) }
    }

    private var monthHeaderLabel: String {
        let anchor = (selectedDateIso.flatMap { weekDates.contains($0) ? $0 : nil }) ?? windowEndIso
        return AttendanceDateUtils.formatMonthYearVi(anchor)
    }

    private var canAdvanceWeek: Bool {
        windowEndIso < todayIso
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Button {
                    HapticsManager.selection()
                    windowEndIso = AttendanceDateUtils.addDays(windowEndIso, deltaDays: -7)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(SemanticColors.textPrimary)
                        .frame(width: 30, height: 30)
                        .background(SemanticColors.surfaceMuted, in: Circle())
                }
                .accessibilityIdentifier("attendance_history_week_strip_prev_week")

                Button {
                    HapticsManager.selection()
                    onOpenDatePicker()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "calendar")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(themeStore.palette.primary)
                        Text(monthHeaderLabel)
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(SemanticColors.textPrimary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(SemanticColors.surfaceMuted, in: Capsule())
                    .overlay(Capsule().stroke(SemanticColors.borderSubtle.opacity(0.8), lineWidth: 0.7))
                }
                .accessibilityIdentifier("attendance_history_week_strip_month_picker")

                Spacer()

                let allSelected = selectedDateIso == nil
                Button {
                    HapticsManager.selection()
                    onSelectAll()
                } label: {
                    Text("Tất cả")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(allSelected ? .white : SemanticColors.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            allSelected ? themeStore.palette.primary : SemanticColors.surfaceMuted,
                            in: Capsule()
                        )
                        .overlay(
                            Capsule().stroke(allSelected ? themeStore.palette.primary : SemanticColors.borderSubtle, lineWidth: 0.7)
                        )
                }
                .accessibilityIdentifier("attendance_history_week_strip_all_chip")

                Button {
                    HapticsManager.selection()
                    let next = AttendanceDateUtils.addDays(windowEndIso, deltaDays: 7)
                    windowEndIso = min(next, todayIso)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(canAdvanceWeek ? SemanticColors.textPrimary : SemanticColors.textMuted)
                        .frame(width: 30, height: 30)
                        .background(SemanticColors.surfaceMuted.opacity(canAdvanceWeek ? 1.0 : 0.45), in: Circle())
                }
                .disabled(!canAdvanceWeek)
                .accessibilityIdentifier("attendance_history_week_strip_next_week")
            }

            HStack(spacing: 4) {
                ForEach(weekDates, id: \.self) { dateIso in
                    let isSelected = selectedDateIso == dateIso
                    let isToday = dateIso == todayIso
                    let hasRecords = markedDates.contains(dateIso)

                    Button {
                        HapticsManager.selection()
                        onSelectDate(dateIso)
                    } label: {
                        VStack(spacing: 2) {
                            Text(AttendanceDateUtils.weekdayShortLabelVi(dateIso))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(
                                    isSelected ? Color.white.opacity(0.88) : SemanticColors.textSecondary
                                )
                            Text("\(AttendanceDateUtils.dayOfMonth(dateIso))")
                                .font(.caption.weight(isSelected || isToday ? .bold : .medium).monospacedDigit())
                                .foregroundStyle(
                                    isSelected ? .white : (isToday ? themeStore.palette.primary : SemanticColors.textPrimary)
                                )
                            Circle()
                                .fill(
                                    hasRecords
                                        ? (isSelected ? Color.white : themeStore.palette.primary)
                                        : Color.clear
                                )
                                .frame(width: 4, height: 4)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            isSelected
                                ? themeStore.palette.primary
                                : (isToday ? themeStore.palette.primary.opacity(0.10) : SemanticColors.surfaceMuted),
                            in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                                .stroke(
                                    isSelected
                                        ? themeStore.palette.primary
                                        : (isToday ? themeStore.palette.primary.opacity(0.45) : SemanticColors.borderSubtle),
                                    lineWidth: 0.8
                                )
                        )
                    }
                    .accessibilityIdentifier("attendance_history_week_strip_day_\(dateIso)")
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .hrpCardSurface()
        .accessibilityIdentifier("attendance_history_week_strip")
    }
}

private struct AttendanceMonthCalendarView: View {
    let selectedMonth: String
    let selectedDateIso: String?
    let todayIso: String
    let dayMarkers: [String: WorkerAttendanceViewModel.DayAttendanceMarker]
    let distinctDaysCount: Int
    let completedCount: Int
    let incompleteCount: Int
    let loadingMonth: Bool
    let onShiftMonth: (Int) -> Void
    let onSelectDate: (String) -> Void
    let onSelectWholeMonth: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore

    private let weekdayHeaders = ["T2", "T3", "T4", "T5", "T6", "T7", "CN"]

    private var currentMonth: String {
        String(todayIso.prefix(7))
    }

    private var canAdvanceMonth: Bool {
        selectedMonth < currentMonth
    }

    private var cells: [String?] {
        AttendanceDateUtils.monthCalendarCells(for: selectedMonth)
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                Button {
                    HapticsManager.selection()
                    onShiftMonth(-1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(SemanticColors.textPrimary)
                        .frame(width: 30, height: 30)
                        .background(SemanticColors.surfaceMuted, in: Circle())
                }
                .accessibilityIdentifier("attendance_history_month_prev")

                Text(AttendanceDateUtils.formatYearMonthHeadingVi(selectedMonth))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(SemanticColors.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 4)

                let wholeMonthSelected = selectedDateIso == nil
                Button {
                    HapticsManager.selection()
                    onSelectWholeMonth()
                } label: {
                    Text("Cả tháng")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(wholeMonthSelected ? .white : SemanticColors.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            wholeMonthSelected ? themeStore.palette.primary : SemanticColors.surfaceMuted,
                            in: Capsule()
                        )
                        .overlay(
                            Capsule().stroke(
                                wholeMonthSelected ? themeStore.palette.primary : SemanticColors.borderSubtle,
                                lineWidth: 0.7
                            )
                        )
                }
                .accessibilityIdentifier("attendance_history_month_all_chip")

                Button {
                    HapticsManager.selection()
                    onShiftMonth(1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(canAdvanceMonth ? SemanticColors.textPrimary : SemanticColors.textMuted)
                        .frame(width: 30, height: 30)
                        .background(SemanticColors.surfaceMuted.opacity(canAdvanceMonth ? 1.0 : 0.45), in: Circle())
                }
                .disabled(!canAdvanceMonth)
                .accessibilityIdentifier("attendance_history_month_next")
            }

            HStack(spacing: 6) {
                summaryPill(
                    title: "Ngày công: \(distinctDaysCount)",
                    bg: themeStore.palette.primaryLight,
                    fg: themeStore.palette.primaryDark,
                    id: "attendance_month_summary_days"
                )
                summaryPill(
                    title: "Đủ lượt: \(completedCount)",
                    bg: SemanticColors.successBg,
                    fg: SemanticColors.successText,
                    id: "attendance_month_summary_completed"
                )
                if incompleteCount > 0 {
                    summaryPill(
                        title: "Thiếu lượt: \(incompleteCount)",
                        bg: SemanticColors.warningBg,
                        fg: SemanticColors.warningText,
                        id: "attendance_month_summary_incomplete"
                    )
                }
                Spacer(minLength: 0)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(weekdayHeaders, id: \.self) { label in
                    Text(label)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(SemanticColors.textMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 2)
                }

                ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                    if let dateIso = cell {
                        let isSelected = selectedDateIso == dateIso
                        let isToday = dateIso == todayIso
                        let isFuture = dateIso > todayIso
                        let marker = dayMarkers[dateIso]

                        Button {
                            HapticsManager.selection()
                            onSelectDate(dateIso)
                        } label: {
                            VStack(spacing: 2) {
                                Text("\(AttendanceDateUtils.dayOfMonth(dateIso))")
                                    .font(.caption2.weight(isSelected || isToday ? .bold : .medium).monospacedDigit())
                                    .foregroundStyle(
                                        isSelected
                                            ? .white
                                            : (isFuture
                                                ? SemanticColors.textMuted.opacity(0.55)
                                                : (isToday ? themeStore.palette.primary : SemanticColors.textPrimary))
                                    )
                                Circle()
                                    .fill(dotColor(for: marker, isSelected: isSelected))
                                    .frame(width: 5, height: 5)
                            }
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(
                                isSelected
                                    ? themeStore.palette.primary
                                    : (isToday ? themeStore.palette.primary.opacity(0.10) : SemanticColors.surfaceMuted.opacity(isFuture ? 0.35 : 1.0)),
                                in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                                    .stroke(
                                        isSelected
                                            ? themeStore.palette.primary
                                            : (isToday ? themeStore.palette.primary.opacity(0.45) : SemanticColors.borderSubtle.opacity(0.6)),
                                        lineWidth: 0.7
                                    )
                            )
                        }
                        .disabled(isFuture)
                        .accessibilityIdentifier("attendance_month_day_\(dateIso)")
                    } else {
                        Color.clear
                            .frame(maxWidth: .infinity, minHeight: 34)
                    }
                }
            }

            HStack(spacing: 12) {
                legendDot(color: SemanticColors.successText, text: "Đủ lượt")
                legendDot(color: SemanticColors.infoText, text: "Trong ca")
                legendDot(color: SemanticColors.warningText, text: "Cần kiểm tra")
                Spacer()
                if loadingMonth {
                    HStack(spacing: 4) {
                        ProgressView()
                            .scaleEffect(0.75)
                            .tint(themeStore.palette.primary)
                        Text("Đang tải…")
                            .font(.caption2)
                            .foregroundStyle(SemanticColors.textSecondary)
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .hrpCardSurface()
        .accessibilityIdentifier("attendance_history_month_calendar")
    }

    private func summaryPill(title: String, bg: Color, fg: Color, id: String) -> some View {
        Text(title)
            .font(.caption2.weight(.bold).monospacedDigit())
            .foregroundStyle(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(bg, in: Capsule())
            .accessibilityIdentifier(id)
    }

    private func dotColor(
        for marker: WorkerAttendanceViewModel.DayAttendanceMarker?,
        isSelected: Bool
    ) -> Color {
        guard let marker else { return .clear }
        if isSelected { return .white }
        switch marker {
        case .completed: return SemanticColors.successText
        case .open: return SemanticColors.infoText
        case .attention: return SemanticColors.warningText
        }
    }

    private func legendDot(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text)
                .font(.caption2)
                .foregroundStyle(SemanticColors.textMuted)
        }
    }
}

private struct AttendanceShiftHistoryCard: View {
    let shift: WorkerAttendanceHistoryItem
    let onViewPhoto: (String) -> Void

    @EnvironmentObject private var themeStore: ThemeStore

    private var badgeStyle: (label: String, bg: Color, fg: Color) {
        let normalized = shift.status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let label = WorkerFormatters.formatAttendanceHistoryStatusVi(normalized)
        switch normalized {
        case "COMPLETED":
            return (label, SemanticColors.successBg, SemanticColors.successText)
        case "OPEN":
            return (label, SemanticColors.infoBg, SemanticColors.infoText)
        case "PROJECT_CHANGED_MID_SHIFT":
            return (label, SemanticColors.warningBg, SemanticColors.warningText)
        default:
            return (label, SemanticColors.warningBg, SemanticColors.warningText)
        }
    }

    var body: some View {
        let shiftDateIso = AttendanceDateUtils.isoDateVietnam(fromTimestamp: shift.recordedAt)
        let dateLabel = shiftDateIso.map { AttendanceDateUtils.formatIsoDateVi($0) } ?? "—"
        let checkinTime = AttendanceDateUtils.formatShiftTimeDisplay(shift.recordedAt, shiftDateIso: shiftDateIso)
        let checkoutTime = shift.checkoutAt.map {
            AttendanceDateUtils.formatShiftTimeDisplay($0, shiftDateIso: shiftDateIso)
        } ?? "--:--"

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HrpStatusBadge(
                    text: badgeStyle.label,
                    containerColor: badgeStyle.bg,
                    contentColor: badgeStyle.fg
                )
                Spacer()
                Text(dateLabel)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(SemanticColors.textSecondary)
            }

            Text(shift.project)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SemanticColors.textPrimary)
                .lineLimit(2)

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Giờ vào")
                        .font(.caption2)
                        .foregroundStyle(SemanticColors.textSecondary)
                    Text(checkinTime)
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(SemanticColors.textPrimary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusXS)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Giờ ra")
                        .font(.caption2)
                        .foregroundStyle(SemanticColors.textSecondary)
                    Text(checkoutTime)
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(shift.checkoutAt != nil ? SemanticColors.textPrimary : SemanticColors.textMuted)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusXS)
            }

            if shift.checkinPhotoState == "EXPIRED" || shift.checkoutPhotoState == "EXPIRED" {
                Text(WorkerPortalService.expiredPhotoNotice)
                    .font(.caption2)
                    .foregroundStyle(SemanticColors.textMuted)
                    .accessibilityIdentifier("attendance_photo_expired_notice_\(shift.eventId)")
            }

            let showIn = shift.checkinPhotoState == "AVAILABLE"
            let showOut = shift.checkoutPhotoState == "AVAILABLE" && shift.checkoutEventId != nil
            if showIn || showOut {
                HStack(spacing: 8) {
                    if showIn {
                        Button {
                            onViewPhoto(shift.eventId)
                        } label: {
                            Label("Xem ảnh vào", systemImage: "camera")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(themeStore.palette.primary)
                                .padding(.horizontal, 10)
                                .frame(minHeight: 34)
                                .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                                        .stroke(themeStore.palette.primary.opacity(0.4), lineWidth: 0.8)
                                )
                        }
                        .accessibilityIdentifier("attendance_photo_in_\(shift.eventId)")
                    }
                    if showOut, let outId = shift.checkoutEventId {
                        Button {
                            onViewPhoto(outId)
                        } label: {
                            Label("Xem ảnh ra", systemImage: "camera")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(themeStore.palette.primary)
                                .padding(.horizontal, 10)
                                .frame(minHeight: 34)
                                .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous)
                                        .stroke(themeStore.palette.primary.opacity(0.4), lineWidth: 0.8)
                                )
                        }
                        .accessibilityIdentifier("attendance_photo_out_\(shift.eventId)")
                    }
                }
            }
        }
        .padding(12)
        .hrpCardSurface()
        .accessibilityIdentifier("attendance_shift_\(shift.eventId)")
    }
}

private struct AttendanceDatePickerSheet: View {
    let selectedDateIso: String
    let todayIso: String
    let onSelect: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var themeStore: ThemeStore
    @State private var pickedDate: Date

    init(selectedDateIso: String, todayIso: String, onSelect: @escaping (String) -> Void) {
        self.selectedDateIso = selectedDateIso
        self.todayIso = todayIso
        self.onSelect = onSelect
        let d = AttendanceDateUtils.parseUtcNoonDate(selectedDateIso) ?? Date()
        _pickedDate = State(initialValue: d)
    }

    var body: some View {
        NavigationStack {
            VStack {
                DatePicker(
                    "Chọn ngày",
                    selection: $pickedDate,
                    in: ...Date(),
                    displayedComponents: [.date]
                )
                .datePickerStyle(.graphical)
                .tint(themeStore.palette.primary)
                .padding()
                Spacer()
            }
            .navigationTitle("Chọn ngày chấm công")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Chọn") {
                        let iso = AttendanceDateUtils.todayIsoVietnam(now: pickedDate)
                        onSelect(min(iso, todayIso))
                        dismiss()
                    }
                }
            }
        }
        .hrpSheetPresentation(detents: [.medium])
    }
}

private struct PhotoPreviewItem: Identifiable {
    let eventId: String
    var id: String { eventId }
}
