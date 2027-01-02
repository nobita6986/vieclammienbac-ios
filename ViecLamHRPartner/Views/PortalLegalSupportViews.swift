import SafariServices
import SwiftUI

enum PortalLegalLinks {
    static let privacyPolicyPath = "/chinh-sach-bao-mat"
    static let dataDeletionPath = "/xoa-du-lieu"

    static func privacyPolicyUrl(baseUrl: String = PortalEnvironment.defaultBaseUrl) -> URL {
        let normalized = PortalHttpClient.normalizeBaseUrl(baseUrl)
        return URL(string: "\(normalized)\(privacyPolicyPath)")
            ?? URL(string: "https://hrpartner.vn\(privacyPolicyPath)")!
    }

    static func dataDeletionUrl(baseUrl: String = PortalEnvironment.defaultBaseUrl) -> URL {
        let normalized = PortalHttpClient.normalizeBaseUrl(baseUrl)
        return URL(string: "\(normalized)\(dataDeletionPath)")
            ?? URL(string: "https://hrpartner.vn\(dataDeletionPath)")!
    }
}

struct SafariSheetUrlItem: Identifiable, Equatable {
    let url: URL
    var id: String { url.absoluteString }
}

struct SafariWebSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let config = SFSafariViewController.Configuration()
        config.entersReaderIfAvailable = false
        let vc = SFSafariViewController(url: url, configuration: config)
        vc.dismissButtonStyle = .close
        return vc
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}

struct PortalLegalLinksCard: View {
    var title: String = "Pháp lý & Bảo mật"
    var baseUrl: String = PortalEnvironment.defaultBaseUrl
    var idPrefix: String = "legal"

    @EnvironmentObject private var themeStore: ThemeStore
    @State private var activeSafariItem: SafariSheetUrlItem? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HrpSectionHeading(title: title)

            legalRow(
                icon: "hand.raised.fill",
                title: "Chính sách bảo mật",
                subtitle: "Quy định thu thập, sử dụng và bảo vệ dữ liệu cá nhân",
                iconFg: themeStore.palette.primary,
                iconBg: themeStore.palette.primaryLight,
                id: "\(idPrefix)_privacy_policy_button"
            ) {
                activeSafariItem = SafariSheetUrlItem(
                    url: PortalLegalLinks.privacyPolicyUrl(baseUrl: baseUrl)
                )
            }

            legalRow(
                icon: "trash.circle.fill",
                title: "Yêu cầu xóa tài khoản & dữ liệu",
                subtitle: "Gửi yêu cầu xóa tài khoản hoặc dữ liệu cá nhân theo quy định",
                iconFg: SemanticColors.dangerText,
                iconBg: SemanticColors.dangerBg,
                id: "\(idPrefix)_data_deletion_button"
            ) {
                activeSafariItem = SafariSheetUrlItem(
                    url: PortalLegalLinks.dataDeletionUrl(baseUrl: baseUrl)
                )
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hrpCardSurface()
        .sheet(item: $activeSafariItem) { item in
            SafariWebSheet(url: item.url)
                .ignoresSafeArea()
        }
        .accessibilityIdentifier("\(idPrefix)_links_section")
    }

    private func legalRow(
        icon: String,
        title: String,
        subtitle: String,
        iconFg: Color,
        iconBg: Color,
        id: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            HapticsManager.lightImpact()
            action()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(iconFg)
                    .frame(width: 34, height: 34)
                    .background(iconBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(SemanticColors.textPrimary)
                        .multilineTextAlignment(.leading)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(SemanticColors.textSecondary)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "arrow.up.right.square")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SemanticColors.textMuted)
            }
            .padding(12)
            .frame(minHeight: 54)
            .hrpMutedTile()
        }
        .buttonStyle(HrpPressableButtonStyle())
        .accessibilityIdentifier(id)
    }
}

/// Passive consent notice displayed below the QuickApply submit CTA (no checkbox).
struct QuickApplyPrivacyConsentNotice: View {
    var baseUrl: String = PortalEnvironment.defaultBaseUrl
    @EnvironmentObject private var themeStore: ThemeStore
    @State private var activeSafariItem: SafariSheetUrlItem? = nil

    var body: some View {
        Button {
            HapticsManager.lightImpact()
            activeSafariItem = SafariSheetUrlItem(
                url: PortalLegalLinks.privacyPolicyUrl(baseUrl: baseUrl)
            )
        } label: {
            (
                Text("Bằng việc bấm Gửi đơn, bạn đồng ý với ")
                    .foregroundColor(SemanticColors.textSecondary)
                + Text("Chính sách bảo mật")
                    .foregroundColor(themeStore.palette.primary)
                    .fontWeight(.semibold)
                    .underline()
                + Text(" của chúng tôi.")
                    .foregroundColor(SemanticColors.textSecondary)
            )
            .font(.caption2)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
        .sheet(item: $activeSafariItem) { item in
            SafariWebSheet(url: item.url)
                .ignoresSafeArea()
        }
        .accessibilityIdentifier("quick_apply_privacy_consent_notice")
    }
}

/// Passive consent notice displayed below the Worker self-registration submit CTA (no checkbox).
struct WorkerRegisterPrivacyConsentNotice: View {
    var baseUrl: String = PortalEnvironment.defaultBaseUrl
    @EnvironmentObject private var themeStore: ThemeStore
    @State private var activeSafariItem: SafariSheetUrlItem? = nil

    var body: some View {
        Button {
            HapticsManager.lightImpact()
            activeSafariItem = SafariSheetUrlItem(
                url: PortalLegalLinks.privacyPolicyUrl(baseUrl: baseUrl)
            )
        } label: {
            (
                Text("Bằng việc bấm Đăng ký, bạn đồng ý với ")
                    .foregroundColor(SemanticColors.textSecondary)
                + Text("Chính sách bảo mật")
                    .foregroundColor(themeStore.palette.primary)
                    .fontWeight(.semibold)
                    .underline()
                + Text(".")
                    .foregroundColor(SemanticColors.textSecondary)
            )
            .font(.caption2)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
        .sheet(item: $activeSafariItem) { item in
            SafariWebSheet(url: item.url)
                .ignoresSafeArea()
        }
        .accessibilityIdentifier("worker_register_privacy_consent_notice")
    }
}
