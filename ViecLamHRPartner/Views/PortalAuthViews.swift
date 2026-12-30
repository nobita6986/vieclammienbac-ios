import SwiftUI

enum PortalLoginMode: String, CaseIterable, Identifiable {
    case worker
    case partner

    var id: String { rawValue }

    var label: String {
        switch self {
        case .worker: return "Người lao động"
        case .partner: return "Vendor / CTV"
        }
    }
}

struct PortalLoginView: View {
    let authService: PortalAuthService
    let sessionExpiredNotice: String?
    let onLoginSuccess: (PortalActor) -> Void
    let onBrowseJobs: () -> Void

    @EnvironmentObject private var themeStore: ThemeStore
    @State private var loginMode: PortalLoginMode = .worker
    @State private var identifier: String = ""
    @State private var password: String = ""
    @State private var showPassword: Bool = false
    @State private var identifierError: String? = nil
    @State private var serverError: String? = nil
    @State private var busy: Bool = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Image("HRPLogoIcon")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 40, height: 40)
                            .padding(6)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                    .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                            )

                        VStack(alignment: .leading, spacing: 3) {
                            Text("Đăng nhập Việc làm HRPartner")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(SemanticColors.textPrimary)
                            Text("Dành cho Người lao động (CCCD) và Đối tác Vendor / CTV")
                                .font(.caption)
                                .foregroundStyle(SemanticColors.textSecondary)
                        }
                    }

                    // Strictly 2 tabs: Người lao động & Vendor / CTV (never HRP)
                    HStack(spacing: 4) {
                        ForEach(PortalLoginMode.allCases) { mode in
                            let selected = loginMode == mode
                            Button {
                                guard loginMode != mode else { return }
                                UIApplication.shared.sendAction(
                                    #selector(UIResponder.resignFirstResponder),
                                    to: nil,
                                    from: nil,
                                    for: nil
                                )
                                HapticsManager.selection()
                                loginMode = mode
                                identifier = ""
                                password = ""
                                identifierError = nil
                                serverError = nil
                            } label: {
                                Text(mode.label)
                                    .font(.subheadline.weight(selected ? .bold : .medium))
                                    .foregroundStyle(selected ? SemanticColors.textPrimary : SemanticColors.textSecondary)
                                    .frame(maxWidth: .infinity, minHeight: 40)
                                    .contentShape(Rectangle())
                                    .background(
                                        selected
                                            ? SemanticColors.surface
                                            : SemanticColors.surfaceMuted.opacity(0.01),
                                        in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS + 2, style: .continuous)
                                    )
                                    .shadow(color: selected ? Color.black.opacity(0.06) : .clear, radius: 3, x: 0, y: 1)
                            }
                            .buttonStyle(.plain)
                            .disabled(busy)
                            .accessibilityIdentifier("login_mode_\(mode.rawValue)")
                        }
                    }
                    .padding(3)
                    .background(
                        SemanticColors.surfaceMuted,
                        in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                            .stroke(SemanticColors.borderSubtle, lineWidth: 0.7)
                    )
                    .accessibilityIdentifier("login_mode_toggle")

                    VStack(alignment: .leading, spacing: 6) {
                        Text(loginMode == .worker ? "Số CCCD (12 chữ số)" : "Mã Vendor / CTV")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SemanticColors.textSecondary)

                        TextField(
                            loginMode == .worker ? "VD: 036198001234" : "VD: dhr.vd hoặc ctv_01",
                            text: $identifier
                        )
                        .keyboardType(loginMode == .worker ? .numberPad : .asciiCapable)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .disabled(busy)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 46)
                        .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                .stroke(identifierError != nil ? SemanticColors.dangerBorder : SemanticColors.borderSubtle, lineWidth: 0.8)
                        )
                        .onChange(of: identifier) { newValue in
                            if loginMode == .worker {
                                let filtered = String(newValue.filter { $0.isNumber || $0 == "." || $0 == "-" || $0 == " " }.prefix(16))
                                if filtered != newValue {
                                    identifier = filtered
                                }
                            }
                            identifierError = nil
                        }
                        .accessibilityIdentifier("login_identifier_input")

                        if let identifierError {
                            Text(identifierError)
                                .font(.caption)
                                .foregroundStyle(SemanticColors.dangerText)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Mật khẩu")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SemanticColors.textSecondary)

                        HStack(spacing: 8) {
                            Group {
                                if showPassword {
                                    TextField("Nhập mật khẩu", text: $password)
                                } else {
                                    SecureField("Nhập mật khẩu", text: $password)
                                }
                            }
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .disabled(busy)
                            .submitLabel(.go)
                            .onSubmit { submit() }
                            .accessibilityIdentifier("login_password_input")

                            Button {
                                showPassword.toggle()
                            } label: {
                                Image(systemName: showPassword ? "eye.slash" : "eye")
                                    .foregroundStyle(SemanticColors.textMuted)
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityLabel(showPassword ? "Ẩn mật khẩu" : "Hiện mật khẩu")
                        }
                        .padding(.leading, 12)
                        .padding(.trailing, 2)
                        .frame(minHeight: 46)
                        .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                        )
                    }

                    if let bannerText = serverError ?? sessionExpiredNotice {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(SemanticColors.dangerText)
                            Text(bannerText)
                                .font(.caption)
                                .foregroundStyle(SemanticColors.dangerText)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                .stroke(SemanticColors.dangerBorder, lineWidth: 0.8)
                        )
                        .accessibilityIdentifier("login_error_box")
                    }

                    Button {
                        submit()
                    } label: {
                        HStack(spacing: 8) {
                            if busy {
                                ProgressView()
                                    .tint(.white)
                            }
                            Text(busy ? "Đang đăng nhập…" : "Đăng nhập")
                                .font(.subheadline.weight(.bold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .disabled(busy)
                    .accessibilityIdentifier("login_submit_button")

                    Button {
                        HapticsManager.lightImpact()
                        onBrowseJobs()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "briefcase")
                            Text("Xem việc làm đang tuyển")
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(themeStore.palette.primary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .disabled(busy)
                }
                .padding(16)
                .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusHero)

                PortalLegalLinksCard(
                    title: "Pháp lý & Bảo mật",
                    baseUrl: PortalEnvironment.defaultBaseUrl,
                    idPrefix: "login_legal"
                )
            }
            .padding(16)
        }
        .background(themeStore.palette.background)
        .scrollDismissesKeyboard(.interactively)
        .dismissKeyboardOnTapOutside()
        .accessibilityIdentifier("portal_login_screen")
    }

    private func submit() {
        guard !busy else { return }
        identifierError = nil
        serverError = nil

        if loginMode == .worker {
            guard let cccd = PortalAuthContract.normalizeWorkerCccd(identifier) else {
                identifierError = "Số CCCD phải gồm đúng 12 chữ số (giữ nguyên số 0 ở đầu)."
                HapticsManager.warning()
                return
            }
            guard !password.isEmpty else {
                serverError = "Vui lòng nhập mật khẩu."
                HapticsManager.warning()
                return
            }
            busy = true
            Task {
                defer { busy = false }
                do {
                    let actor = try await authService.loginWorker(rawCccd: cccd, password: password)
                    HapticsManager.success()
                    onLoginSuccess(actor)
                } catch let err as PortalApiError {
                    HapticsManager.error()
                    serverError = err.message
                } catch {
                    HapticsManager.error()
                    serverError = "Không thể kết nối máy chủ đăng nhập."
                }
            }
        } else {
            let code = identifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard PortalAuthContract.isValidPartnerCode(code) else {
                identifierError = "Mã Vendor / CTV chưa đúng định dạng."
                HapticsManager.warning()
                return
            }
            guard !password.isEmpty else {
                serverError = "Vui lòng nhập mật khẩu."
                HapticsManager.warning()
                return
            }
            busy = true
            Task {
                defer { busy = false }
                do {
                    let actor = try await authService.loginPartner(rawPartnerCode: code, password: password)
                    HapticsManager.success()
                    onLoginSuccess(actor)
                } catch let err as PortalApiError {
                    HapticsManager.error()
                    serverError = err.message
                } catch {
                    HapticsManager.error()
                    serverError = "Không thể kết nối máy chủ đăng nhập."
                }
            }
        }
    }
}

struct ChangePasswordSheet: View {
    let authService: PortalAuthService
    let isWorkerVoluntaryNotice: Bool
    let onSessionExpired: () -> Void
    let onSuccess: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var themeStore: ThemeStore

    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var busy = false
    @State private var errorMessage: String? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if isWorkerVoluntaryNotice {
                        HStack(spacing: 8) {
                            Image(systemName: "info.circle.fill")
                                .foregroundStyle(SemanticColors.infoText)
                            Text("Bạn có thể tự nguyện đổi mật khẩu bất cứ lúc nào để bảo mật tài khoản.")
                                .font(.caption)
                                .foregroundStyle(SemanticColors.infoText)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SemanticColors.infoBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                .stroke(SemanticColors.infoBorder, lineWidth: 0.8)
                        )
                    }

                    passwordField("Mật khẩu hiện tại", text: $currentPassword, id: "cp_current_input")
                    passwordField("Mật khẩu mới (tối thiểu 8 ký tự)", text: $newPassword, id: "cp_new_input")
                    passwordField("Xác nhận mật khẩu mới", text: $confirmPassword, id: "cp_confirm_input")

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(SemanticColors.dangerText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SemanticColors.dangerBg, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                }
                .padding(16)
            }
            .background(themeStore.palette.background)
            .scrollDismissesKeyboard(.interactively)
            .dismissKeyboardOnTapOutside()
            .navigationTitle("Đổi mật khẩu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                        .disabled(busy)
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Hủy")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(SemanticColors.textPrimary)
                            .frame(minWidth: 84, minHeight: 48)
                            .background(SemanticColors.surfaceMuted, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                    .disabled(busy)

                    Button {
                        submit()
                    } label: {
                        HStack(spacing: 8) {
                            if busy { ProgressView().tint(.white) }
                            Text(busy ? "Đang lưu…" : "Cập nhật mật khẩu")
                                .font(.subheadline.weight(.bold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(themeStore.palette.primary, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                    .disabled(busy)
                    .accessibilityIdentifier("cp_submit_button")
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

    private func passwordField(_ label: String, text: Binding<String>, id: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(SemanticColors.textSecondary)
            SecureField(label, text: text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .disabled(busy)
                .padding(.horizontal, 12)
                .frame(minHeight: 46)
                .background(SemanticColors.surface, in: RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                        .stroke(SemanticColors.borderSubtle, lineWidth: 0.8)
                )
                .accessibilityIdentifier(id)
        }
    }

    private func submit() {
        guard !busy else { return }
        errorMessage = nil
        busy = true
        Task {
            defer { busy = false }
            do {
                try await authService.changePassword(
                    currentPassword: currentPassword,
                    newPassword: newPassword,
                    confirmPassword: confirmPassword
                )
                HapticsManager.success()
                onSuccess("Đã cập nhật mật khẩu thành công.")
                dismiss()
            } catch let err as PortalApiError {
                if err.isSessionExpired {
                    dismiss()
                    onSessionExpired()
                    return
                }
                HapticsManager.error()
                errorMessage = err.message
            } catch {
                HapticsManager.error()
                errorMessage = "Không thể đổi mật khẩu lúc này. Vui lòng thử lại."
            }
        }
    }
}
