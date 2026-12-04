import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

enum HrpDesignTokens {
    static let radiusXS: CGFloat = 8
    static let radiusMD: CGFloat = 12
    static let radiusCard: CGFloat = 16
    static let radiusHero: CGFloat = 22
    static let cardPadding: CGFloat = 14
    static let minTapTarget: CGFloat = 44
}

enum SemanticColors {
    static let backgroundDefault = Color(hex: 0xF8F7F5)
    static let surface = Color(hex: 0xFFFFFF)
    static let surfaceMuted = Color(hex: 0xF5F4F2)
    static let borderSubtle = Color(hex: 0xE2E8F0)

    static let textPrimary = Color(hex: 0x0F172A)
    static let textSecondary = Color(hex: 0x475569)
    static let textMuted = Color(hex: 0x64748B)

    // Positive / Active / Salary / Verified
    static let successText = Color(hex: 0x166534)
    static let successBg = Color(hex: 0xDCFCE7)
    static let successBorder = Color(hex: 0x86EFAC)

    static let heroIncomeText = Color(hex: 0x065F46)
    static let heroIncomeBg = Color(hex: 0xECFDF5)
    static let heroIncomeBorder = Color(hex: 0x86EFAC)

    // Warning / Expiring / Notice
    static let warningText = Color(hex: 0x92400E)
    static let warningBg = Color(hex: 0xFEF3C7)
    static let warningBorder = Color(hex: 0xFDE68A)

    // Error / Danger
    static let dangerText = Color(hex: 0x991B1B)
    static let dangerBg = Color(hex: 0xFEE2E2)
    static let dangerBorder = Color(hex: 0xFCA5A5)

    // Info / Counters
    static let infoText = Color(hex: 0x1E40AF)
    static let infoBg = Color(hex: 0xDBEAFE)
    static let infoBorder = Color(hex: 0x93C5FD)

    // Social Channels
    static let zaloBlue = Color(hex: 0x0068FF)
    static let zaloBg = Color(hex: 0xE6F0FF)
    static let facebookBlue = Color(hex: 0x1877F2)
    static let facebookBg = Color(hex: 0xE7F0FE)
}

struct HrpPalette: Identifiable, Equatable {
    let id: String
    let name: String
    let subtitle: String
    let primary: Color
    let primaryLight: Color
    let primaryDark: Color
    let accent: Color
    let background: Color
    let surface: Color
    let topBar: Color
    let topBarBorder: Color

    static let defaultId = "hr-partner"

    static let all: [HrpPalette] = [
        HrpPalette(
            id: "hr-partner",
            name: "HRPartner",
            subtitle: "HRP Brand Orange",
            primary: Color(hex: 0xEA580C),
            primaryLight: Color(hex: 0xFFF1E6),
            primaryDark: Color(hex: 0x9A3412),
            accent: Color(hex: 0xC2410C),
            background: Color(hex: 0xF8F7F5),
            surface: Color(hex: 0xFFFFFF),
            topBar: Color(hex: 0xFFF8F3),
            topBarBorder: Color(hex: 0xF2DFD0)
        ),
        HrpPalette(
            id: "indigo-corporate",
            name: "Indigo Corporate",
            subtitle: "Indigo & Sky Corporate",
            primary: Color(hex: 0x333F99),
            primaryLight: Color(hex: 0xE5E9FA),
            primaryDark: Color(hex: 0x232C6E),
            accent: Color(hex: 0xC2410C),
            background: Color(hex: 0xF7F9FF),
            surface: Color(hex: 0xFFFFFF),
            topBar: Color(hex: 0xFFFFFF),
            topBarBorder: Color(hex: 0xE2E8F0)
        ),
        HrpPalette(
            id: "ocean-trust",
            name: "Ocean Trust",
            subtitle: "Deep Sea & Teal",
            primary: Color(hex: 0x075985),
            primaryLight: Color(hex: 0xE0F2FE),
            primaryDark: Color(hex: 0x0C4A6E),
            accent: Color(hex: 0x0F766E),
            background: Color(hex: 0xF0F9FF),
            surface: Color(hex: 0xFFFFFF),
            topBar: Color(hex: 0xF7FCFF),
            topBarBorder: Color(hex: 0xDBEAFE)
        ),
        HrpPalette(
            id: "emerald-growth",
            name: "Emerald Growth",
            subtitle: "Emerald & Royal Blue",
            primary: Color(hex: 0x047857),
            primaryLight: Color(hex: 0xD1FAE5),
            primaryDark: Color(hex: 0x065F46),
            accent: Color(hex: 0x1D4ED8),
            background: Color(hex: 0xF0FDF4),
            surface: Color(hex: 0xFFFFFF),
            topBar: Color(hex: 0xF7FEF9),
            topBarBorder: Color(hex: 0xDCFCE7)
        ),
        HrpPalette(
            id: "executive-gold",
            name: "Executive Gold",
            subtitle: "Slate Navy & Amber Gold",
            primary: Color(hex: 0x0F172A),
            primaryLight: Color(hex: 0xE2E8F0),
            primaryDark: Color(hex: 0x0F172A),
            accent: Color(hex: 0xB45309),
            background: Color(hex: 0xF8FAFC),
            surface: Color(hex: 0xFFFFFF),
            topBar: Color(hex: 0xFFFFFF),
            topBarBorder: Color(hex: 0xE2E8F0)
        )
    ]

    static func resolve(_ id: String?) -> HrpPalette {
        all.first { $0.id == id } ?? all[0]
    }
}

final class ThemeStore: ObservableObject {
    private static let storageKey = "vlmb_selected_theme_id"
    private let defaults: UserDefaults

    @Published var selectedThemeId: String {
        didSet {
            let canonical = HrpPalette.resolve(selectedThemeId).id
            if canonical != selectedThemeId {
                selectedThemeId = canonical
                return
            }
            defaults.set(canonical, forKey: Self.storageKey)
        }
    }

    var palette: HrpPalette {
        HrpPalette.resolve(selectedThemeId)
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.string(forKey: Self.storageKey)
        self.selectedThemeId = HrpPalette.resolve(saved).id
    }

    func selectTheme(_ id: String) {
        selectedThemeId = HrpPalette.resolve(id).id
    }
}

enum HapticsManager {
    static func selection() {
        let gen = UISelectionFeedbackGenerator()
        gen.prepare()
        gen.selectionChanged()
    }

    static func lightImpact() {
        let gen = UIImpactFeedbackGenerator(style: .light)
        gen.prepare()
        gen.impactOccurred()
    }

    static func success() {
        let gen = UINotificationFeedbackGenerator()
        gen.prepare()
        gen.notificationOccurred(.success)
    }

    static func warning() {
        let gen = UINotificationFeedbackGenerator()
        gen.prepare()
        gen.notificationOccurred(.warning)
    }

    static func error() {
        let gen = UINotificationFeedbackGenerator()
        gen.prepare()
        gen.notificationOccurred(.error)
    }
}

struct HrpPressableButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .animation(
                reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.78),
                value: configuration.isPressed
            )
    }
}

struct HrpCardSurfaceModifier: ViewModifier {
    var cornerRadius: CGFloat = HrpDesignTokens.radiusCard
    var fillColor: Color = SemanticColors.surface

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(fillColor, in: shape)
            .overlay(
                shape.stroke(SemanticColors.borderSubtle.opacity(0.85), lineWidth: 0.65)
            )
            .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
    }
}

struct HrpMutedTileModifier: ViewModifier {
    var cornerRadius: CGFloat = HrpDesignTokens.radiusMD

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(SemanticColors.surfaceMuted, in: shape)
            .overlay(
                shape.stroke(SemanticColors.borderSubtle.opacity(0.7), lineWidth: 0.6)
            )
    }
}

struct HrpSheetPresentationModifier: ViewModifier {
    var detents: Set<PresentationDetent> = [.medium, .large]

    func body(content: Content) -> some View {
        let base = content
            .presentationDetents(detents)
            .presentationDragIndicator(.visible)
        if #available(iOS 16.4, *) {
            base.presentationCornerRadius(HrpDesignTokens.radiusHero)
        } else {
            base
        }
    }
}

extension View {
    func hrpCardSurface(
        cornerRadius: CGFloat = HrpDesignTokens.radiusCard,
        fillColor: Color = SemanticColors.surface
    ) -> some View {
        modifier(HrpCardSurfaceModifier(cornerRadius: cornerRadius, fillColor: fillColor))
    }

    func hrpMutedTile(cornerRadius: CGFloat = HrpDesignTokens.radiusMD) -> some View {
        modifier(HrpMutedTileModifier(cornerRadius: cornerRadius))
    }

    func hrpSheetPresentation(detents: Set<PresentationDetent> = [.medium, .large]) -> some View {
        modifier(HrpSheetPresentationModifier(detents: detents))
    }

    func dismissKeyboardOnTapOutside() -> some View {
        background {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    UIApplication.shared.sendAction(
                        #selector(UIResponder.resignFirstResponder),
                        to: nil,
                        from: nil,
                        for: nil
                    )
                }
        }
    }
}

struct HrpStatusBadge: View {
    let text: String
    var icon: String? = nil
    var containerColor: Color
    var contentColor: Color
    var borderColor: Color? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.caption2.weight(.bold))
            }
            Text(text)
                .font(.caption2.weight(.bold))
                .lineLimit(1)
        }
        .foregroundStyle(contentColor)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(containerColor, in: Capsule())
        .overlay(
            Capsule()
                .stroke(borderColor ?? containerColor, lineWidth: borderColor != nil ? 0.8 : 0)
        )
    }
}

struct HrpSectionHeading: View {
    let title: String
    @EnvironmentObject private var themeStore: ThemeStore

    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(themeStore.palette.primary)
                .frame(width: 3, height: 16)
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(SemanticColors.textPrimary)
        }
    }
}

struct HrpLoadMoreButton: View {
    let title: String
    let isLoading: Bool
    let action: () -> Void
    @EnvironmentObject private var themeStore: ThemeStore

    var body: some View {
        Button {
            HapticsManager.lightImpact()
            action()
        } label: {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .tint(themeStore.palette.primary)
                }
                Text(isLoading ? "Đang tải thêm…" : title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(themeStore.palette.primary)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                    .fill(SemanticColors.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                    .stroke(themeStore.palette.primary.opacity(0.38), lineWidth: 1)
            )
        }
        .buttonStyle(HrpPressableButtonStyle())
        .disabled(isLoading)
    }
}

struct HrpToastBanner: View {
    enum Style {
        case success
        case error
        case warning
    }

    let message: String
    let style: Style
    let onDismiss: () -> Void

    private var colors: (fg: Color, bg: Color, border: Color, icon: String) {
        switch style {
        case .success:
            return (SemanticColors.successText, SemanticColors.successBg, SemanticColors.successBorder, "checkmark.circle.fill")
        case .error:
            return (SemanticColors.dangerText, SemanticColors.dangerBg, SemanticColors.dangerBorder, "exclamationmark.triangle.fill")
        case .warning:
            return (SemanticColors.warningText, SemanticColors.warningBg, SemanticColors.warningBorder, "exclamationmark.circle.fill")
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HrpDesignTokens.radiusCard, style: .continuous)
        HStack(spacing: 10) {
            Image(systemName: colors.icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(colors.fg)
            Text(message)
                .font(.footnote.weight(.medium))
                .foregroundStyle(colors.fg)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(colors.fg)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Đóng thông báo")
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: shape)
        .background(colors.bg.opacity(0.88), in: shape)
        .overlay(shape.stroke(colors.border, lineWidth: 0.8))
        .shadow(color: Color.black.opacity(0.08), radius: 12, x: 0, y: 4)
        .gesture(
            DragGesture(minimumDistance: 12)
                .onEnded { value in
                    if value.translation.height < -16 {
                        onDismiss()
                    }
                }
        )
    }
}

struct HrpThemeDotsRow: View {
    let selectedThemeId: String
    let onSelectTheme: (String) -> Void
    var dotSize: CGFloat = 32
    var accessibilityPrefix: String = "account_theme_"

    var body: some View {
        HStack(spacing: 12) {
            ForEach(HrpPalette.all) { palette in
                let selected = palette.id == selectedThemeId
                Button {
                    HapticsManager.selection()
                    onSelectTheme(palette.id)
                } label: {
                    ZStack {
                        Circle()
                            .fill(palette.primary)
                            .frame(width: dotSize, height: dotSize)
                            .overlay(
                                Circle()
                                    .stroke(Color.white, lineWidth: selected ? 2.5 : 1.5)
                            )
                            .overlay(
                                Circle()
                                    .stroke(
                                        selected ? palette.primary : SemanticColors.borderSubtle,
                                        lineWidth: selected ? 2 : 0.8
                                    )
                                    .padding(-3)
                            )
                        if selected {
                            Image(systemName: "checkmark")
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(minWidth: HrpDesignTokens.minTapTarget, minHeight: HrpDesignTokens.minTapTarget)
                }
                .buttonStyle(HrpPressableButtonStyle())
                .accessibilityLabel(palette.name)
                .accessibilityIdentifier("\(accessibilityPrefix)\(palette.id)")
            }
            Spacer(minLength: 0)
        }
    }
}
