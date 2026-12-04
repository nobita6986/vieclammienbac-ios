import SwiftUI

struct PublicIntroView: View {
    @EnvironmentObject private var themeStore: ThemeStore
    private let profile = HrpCompanyProfileData.profile

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                CompanyBrandHeaderCard()

                ForEach(profile.aboutSections) { section in
                    VStack(alignment: .leading, spacing: 8) {
                        HrpSectionHeading(title: section.title)
                        ForEach(section.paragraphs, id: \.self) { p in
                            Text(p)
                                .font(.footnote)
                                .foregroundStyle(SemanticColors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .hrpCardSurface()
                }

                VStack(alignment: .leading, spacing: 8) {
                    HrpSectionHeading(title: "Lĩnh vực hoạt động & Dịch vụ")
                    ForEach(Array(profile.services.enumerated()), id: \.offset) { idx, service in
                        HStack(spacing: 10) {
                            Text("\(idx + 1)")
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(themeStore.palette.primary)
                                .frame(width: 24, height: 24)
                                .background(themeStore.palette.primaryLight, in: Circle())
                            Text(service)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(SemanticColors.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusXS)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hrpCardSurface()
            }
            .padding(16)
        }
        .background(themeStore.palette.background)
        .accessibilityIdentifier("public_intro_screen")
    }
}

struct PublicContactView: View {
    @EnvironmentObject private var themeStore: ThemeStore
    @Environment(\.openURL) private var openURL
    private let profile = HrpCompanyProfileData.profile

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                CompanyBrandHeaderCard()

                VStack(alignment: .leading, spacing: 8) {
                    HrpSectionHeading(title: "Kênh liên hệ trực tiếp")

                    ForEach(profile.hotlines) { hotline in
                        contactRow(
                            icon: "phone.fill",
                            label: "Hotline",
                            value: hotline.display,
                            badgeBg: themeStore.palette.primaryLight,
                            badgeFg: themeStore.palette.primary,
                            id: "public_contact_hotline_\(hotline.digits)"
                        ) {
                            if let url = URL(string: hotline.telUri) { openURL(url) }
                        }
                    }

                    contactRow(
                        icon: "envelope.fill",
                        label: "Email",
                        value: profile.email,
                        badgeBg: themeStore.palette.primaryLight,
                        badgeFg: themeStore.palette.primary,
                        id: "public_contact_email"
                    ) {
                        if let url = URL(string: profile.emailMailtoUri) { openURL(url) }
                    }

                    contactRow(
                        icon: "globe",
                        label: "Website",
                        value: profile.website,
                        badgeBg: themeStore.palette.primaryLight,
                        badgeFg: themeStore.palette.primary,
                        id: "public_contact_website"
                    ) {
                        if let url = URL(string: profile.website) { openURL(url) }
                    }

                    contactRow(
                        icon: "message.fill",
                        label: "Zalo OA",
                        value: profile.zaloOaLabel,
                        badgeBg: SemanticColors.zaloBg,
                        badgeFg: SemanticColors.zaloBlue,
                        id: "public_contact_zalo_oa"
                    ) {
                        if let url = URL(string: profile.zaloOaUrl) { openURL(url) }
                    }

                    contactRow(
                        icon: "person.2.fill",
                        label: "Facebook",
                        value: profile.facebookFanpageLabel,
                        badgeBg: SemanticColors.facebookBg,
                        badgeFg: SemanticColors.facebookBlue,
                        id: "public_contact_facebook"
                    ) {
                        if let url = URL(string: profile.facebookFanpageUrl) { openURL(url) }
                    }

                    contactRow(
                        icon: "map.fill",
                        label: "Bản đồ Google Maps",
                        value: "Mở chỉ đường tới văn phòng HRP Việt Nam",
                        badgeBg: themeStore.palette.primaryLight,
                        badgeFg: themeStore.palette.primary,
                        id: "public_contact_map"
                    ) {
                        if let url = URL(string: profile.mapExternalUrl) { openURL(url) }
                    }
                }
                .padding(16)
                .hrpCardSurface()
                .accessibilityIdentifier("public_contact_section")
            }
            .padding(16)
        }
        .background(themeStore.palette.background)
        .accessibilityIdentifier("public_contact_screen")
    }

    private func contactRow(
        icon: String,
        label: String,
        value: String,
        badgeBg: Color,
        badgeFg: Color,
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
                    .foregroundStyle(badgeFg)
                    .frame(width: 36, height: 36)
                    .background(badgeBg, in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.caption2)
                        .foregroundStyle(SemanticColors.textMuted)
                    Text(value)
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(SemanticColors.textPrimary)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SemanticColors.textMuted)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .hrpMutedTile(cornerRadius: HrpDesignTokens.radiusMD)
        }
        .buttonStyle(HrpPressableButtonStyle())
        .accessibilityIdentifier(id)
    }
}

private struct CompanyBrandHeaderCard: View {
    @EnvironmentObject private var themeStore: ThemeStore
    private let profile = HrpCompanyProfileData.profile

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image("HRPLogoFull")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity)
                .frame(height: 100)
                .padding(10)
                .background(Color.white, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                        .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(profile.legalName)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(SemanticColors.textPrimary)
                Text(profile.englishName)
                    .font(.caption)
                    .foregroundStyle(SemanticColors.textSecondary)
            }

            HStack(spacing: 8) {
                HrpStatusBadge(
                    text: "MST: \(profile.taxCode)",
                    containerColor: themeStore.palette.primaryLight,
                    contentColor: themeStore.palette.primaryDark
                )
                Text(profile.tagline)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SemanticColors.textSecondary)
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.subheadline)
                    .foregroundStyle(SemanticColors.textMuted)
                Text(profile.address)
                    .font(.footnote)
                    .foregroundStyle(SemanticColors.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .hrpCardSurface()
    }
}
