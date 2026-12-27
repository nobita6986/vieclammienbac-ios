import SwiftUI
import UIKit

struct VlmbImageLightboxTransform: Equatable {
    static let minZoom: CGFloat = 1.0
    static let maxZoom: CGFloat = 4.0
    static let doubleTapZoom: CGFloat = 2.0
    static let zoomStep: CGFloat = 0.5

    var scale: CGFloat = 1.0
    var offset: CGSize = .zero
    var rotationDegrees: Int = 0

    var isDefault: Bool {
        abs(scale - Self.minZoom) < 0.001 && offset == .zero && normalizedRotation == 0
    }

    var normalizedRotation: Int {
        ((rotationDegrees % 360) + 360) % 360
    }

    var zoomPercentage: Int {
        Int((Self.clampZoom(scale) * 100.0).rounded())
    }

    static func clampZoom(_ raw: CGFloat) -> CGFloat {
        guard raw.isFinite else { return minZoom }
        return min(max(raw, minZoom), maxZoom)
    }

    static func rotate90(_ currentDegrees: Int) -> Int {
        let normalized = ((currentDegrees % 360) + 360) % 360
        return (normalized + 90) % 360
    }

    static func reset() -> VlmbImageLightboxTransform {
        VlmbImageLightboxTransform(scale: minZoom, offset: .zero, rotationDegrees: 0)
    }

    static func clampOffset(_ offset: CGSize, scale: CGFloat, maxPanExtent: CGFloat) -> CGSize {
        let clampedScale = clampZoom(scale)
        guard clampedScale > minZoom + 0.001,
              maxPanExtent.isFinite,
              maxPanExtent > 0,
              offset.width.isFinite,
              offset.height.isFinite else {
            return .zero
        }
        let bound = maxPanExtent * (clampedScale - minZoom) * 0.65
        return CGSize(
            width: min(max(offset.width, -bound), bound),
            height: min(max(offset.height, -bound), bound)
        )
    }

    mutating func setScale(_ raw: CGFloat, maxPanExtent: CGFloat? = nil) {
        let clamped = Self.clampZoom(raw)
        scale = clamped
        if clamped <= Self.minZoom + 0.001 {
            offset = .zero
        } else if let maxPanExtent {
            offset = Self.clampOffset(offset, scale: clamped, maxPanExtent: maxPanExtent)
        }
    }

    mutating func zoomIn(maxPanExtent: CGFloat? = nil) {
        setScale(scale + Self.zoomStep, maxPanExtent: maxPanExtent)
    }

    mutating func zoomOut(maxPanExtent: CGFloat? = nil) {
        setScale(scale - Self.zoomStep, maxPanExtent: maxPanExtent)
    }

    mutating func toggleDoubleTapZoom(maxPanExtent: CGFloat? = nil) {
        if scale > Self.minZoom + 0.05 {
            setScale(Self.minZoom, maxPanExtent: maxPanExtent)
        } else {
            setScale(Self.doubleTapZoom, maxPanExtent: maxPanExtent)
        }
    }

    mutating func rotateClockwise90() {
        rotationDegrees = Self.rotate90(rotationDegrees)
    }

    mutating func applyReset() {
        self = Self.reset()
    }
}

struct VlmbZoomableImageLightboxView: View {
    let title: String
    let subtitle: String?
    let image: UIImage?
    let loading: Bool
    let errorMessage: String?
    let isWarningState: Bool
    let onRetry: (() -> Void)?
    let onClose: () -> Void
    let containerAccessibilityId: String
    let messageAccessibilityId: String

    @EnvironmentObject private var themeStore: ThemeStore

    @State private var transform: VlmbImageLightboxTransform = .reset()
    @State private var gestureBaseScale: CGFloat = VlmbImageLightboxTransform.minZoom
    @State private var gestureBaseOffset: CGSize = .zero
    @State private var isPinching: Bool = false
    @State private var lastMaxPanExtent: CGFloat = 0

    init(
        title: String,
        subtitle: String? = nil,
        image: UIImage?,
        loading: Bool = false,
        errorMessage: String? = nil,
        isWarningState: Bool = false,
        onRetry: (() -> Void)? = nil,
        onClose: @escaping () -> Void,
        containerAccessibilityId: String = "vlmb_image_lightbox",
        messageAccessibilityId: String = "vlmb_lightbox_message"
    ) {
        self.title = title
        self.subtitle = subtitle
        self.image = image
        self.loading = loading
        self.errorMessage = errorMessage
        self.isWarningState = isWarningState
        self.onRetry = onRetry
        self.onClose = onClose
        self.containerAccessibilityId = containerAccessibilityId
        self.messageAccessibilityId = messageAccessibilityId
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            ZStack {
                if loading {
                    VStack(spacing: 12) {
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(1.2)
                        Text("Đang tải ảnh…")
                            .font(.subheadline)
                            .foregroundStyle(Color.white.opacity(0.85))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage {
                    errorStateView(message: errorMessage)
                } else if let image {
                    imageCanvas(image: image)
                } else {
                    errorStateView(message: "Không hiển thị được ảnh.")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .safeAreaInset(edge: .top, spacing: 0) {
                topBar
                    .background(Color.black.opacity(0.62))
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if image != nil && !loading && errorMessage == nil {
                    controlsBar
                        .frame(maxWidth: .infinity)
                        .background(Color.black.opacity(0.62))
                }
            }
        }
        .accessibilityIdentifier(containerAccessibilityId)
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if let subtitle = subtitle?.nilIfEmpty {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(Color.white.opacity(0.75))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if image != nil && !loading && errorMessage == nil {
                Text("\(transform.zoomPercentage)%")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.16), in: Capsule())
                    .accessibilityIdentifier("vlmb_lightbox_zoom_label")
            }

            Button {
                HapticsManager.lightImpact()
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Color.white.opacity(0.18), in: Circle())
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Đóng")
            .accessibilityIdentifier("vlmb_lightbox_close_button")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func errorStateView(message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: isWarningState ? "clock.badge.exclamationmark" : "exclamationmark.triangle")
                .font(.title)
                .foregroundStyle(isWarningState ? Color(hex: 0xFCD34D) : Color(hex: 0xFCA5A5))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier(messageAccessibilityId)

            if let onRetry {
                Button {
                    HapticsManager.lightImpact()
                    onRetry()
                } label: {
                    Label("Thử lại", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 44)
                        .background(themeStore.palette.primary, in: Capsule())
                }
                .buttonStyle(HrpPressableButtonStyle())
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func imageCanvas(image: UIImage) -> some View {
        GeometryReader { geo in
            let maxPanExtent = max(geo.size.width, geo.size.height)

            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: geo.size.width, height: geo.size.height)
                .rotationEffect(.degrees(Double(transform.rotationDegrees)))
                .scaleEffect(transform.scale)
                .offset(transform.offset)
                .frame(width: geo.size.width, height: geo.size.height)
                .contentShape(Rectangle())
                .onAppear {
                    lastMaxPanExtent = maxPanExtent
                }
                .onChange(of: geo.size) { newSize in
                    let nextExtent = max(newSize.width, newSize.height)
                    lastMaxPanExtent = nextExtent
                    transform.offset = VlmbImageLightboxTransform.clampOffset(
                        transform.offset,
                        scale: transform.scale,
                        maxPanExtent: nextExtent
                    )
                    gestureBaseOffset = transform.offset
                }
                .onTapGesture(count: 2) {
                    HapticsManager.selection()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        transform.toggleDoubleTapZoom(maxPanExtent: maxPanExtent)
                        syncGestureBaselines()
                    }
                }
                .simultaneousGesture(
                    MagnificationGesture()
                        .onChanged { value in
                            if !isPinching {
                                isPinching = true
                                gestureBaseScale = transform.scale
                            }
                            let nextScale = VlmbImageLightboxTransform.clampZoom(gestureBaseScale * value)
                            transform.setScale(nextScale, maxPanExtent: maxPanExtent)
                        }
                        .onEnded { _ in
                            isPinching = false
                            withAnimation(.easeOut(duration: 0.18)) {
                                transform.setScale(transform.scale, maxPanExtent: maxPanExtent)
                                syncGestureBaselines()
                            }
                        }
                )
                .simultaneousGesture(
                    DragGesture(minimumDistance: 4)
                        .onChanged { value in
                            guard !isPinching, transform.scale > VlmbImageLightboxTransform.minZoom + 0.01 else {
                                return
                            }
                            let rawOffset = CGSize(
                                width: gestureBaseOffset.width + value.translation.width,
                                height: gestureBaseOffset.height + value.translation.height
                            )
                            transform.offset = VlmbImageLightboxTransform.clampOffset(
                                rawOffset,
                                scale: transform.scale,
                                maxPanExtent: maxPanExtent
                            )
                        }
                        .onEnded { _ in
                            if transform.scale <= VlmbImageLightboxTransform.minZoom + 0.01 {
                                withAnimation(.easeOut(duration: 0.16)) {
                                    transform.offset = .zero
                                }
                            } else {
                                transform.offset = VlmbImageLightboxTransform.clampOffset(
                                    transform.offset,
                                    scale: transform.scale,
                                    maxPanExtent: maxPanExtent
                                )
                            }
                            gestureBaseOffset = transform.offset
                        }
                )
        }
    }

    private var controlsBar: some View {
        let canZoomOut = transform.scale > VlmbImageLightboxTransform.minZoom + 0.001
        let canZoomIn = transform.scale < VlmbImageLightboxTransform.maxZoom - 0.001
        let canReset = !transform.isDefault

        return HStack(spacing: 4) {
            controlButton(
                icon: "minus.magnifyingglass",
                label: "Thu nhỏ",
                enabled: canZoomOut,
                id: "vlmb_lightbox_zoom_out_button"
            ) {
                withAnimation(.easeOut(duration: 0.2)) {
                    transform.zoomOut(maxPanExtent: lastMaxPanExtent)
                    syncGestureBaselines()
                }
            }

            controlButton(
                icon: "plus.magnifyingglass",
                label: "Phóng to",
                enabled: canZoomIn,
                id: "vlmb_lightbox_zoom_in_button"
            ) {
                withAnimation(.easeOut(duration: 0.2)) {
                    transform.zoomIn(maxPanExtent: lastMaxPanExtent)
                    syncGestureBaselines()
                }
            }

            controlButton(
                icon: "rotate.right",
                label: "Xoay 90°",
                title: "Xoay 90°",
                enabled: true,
                id: "vlmb_lightbox_rotate_button"
            ) {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    transform.rotateClockwise90()
                }
            }

            controlButton(
                icon: "arrow.counterclockwise",
                label: "Đặt lại",
                title: "Đặt lại",
                enabled: canReset,
                id: "vlmb_lightbox_reset_button"
            ) {
                withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
                    transform.applyReset()
                    syncGestureBaselines()
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.16), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.24), lineWidth: 0.7))
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .accessibilityIdentifier("vlmb_lightbox_controls_bar")
    }

    private func controlButton(
        icon: String,
        label: String,
        title: String? = nil,
        enabled: Bool,
        id: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            HapticsManager.selection()
            action()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                if let title {
                    Text(title)
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            .foregroundStyle(enabled ? Color.white : Color.white.opacity(0.38))
            .padding(.horizontal, title != nil ? 8 : 0)
            .frame(minWidth: 40, minHeight: 40)
            .contentShape(Rectangle())
        }
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private func syncGestureBaselines() {
        gestureBaseScale = transform.scale
        gestureBaseOffset = transform.offset
    }
}
