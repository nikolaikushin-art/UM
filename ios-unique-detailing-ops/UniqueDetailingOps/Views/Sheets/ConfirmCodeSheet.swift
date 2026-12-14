import SwiftUI

/// Step-up confirmation for irreversible actions: a six-digit code, five
/// attempts, five minutes. The code is never stored in the clear and never
/// reaches the journal — only the fact that one was requested and confirmed.
struct ConfirmCodeSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let purpose: String
    let explanation: String
    let onConfirmed: () -> Void

    @State private var code: String = ""
    @State private var errorMessage: String?
    @State private var hasRequested: Bool = false
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        headerCard

                        if hasRequested {
                            codeCard
                        } else {
                            requestCard
                        }

                        if let errorMessage {
                            InlineErrorBanner(message: errorMessage)
                        }
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 16)
                    .readablePageWidth(480)
                }
                .safeAreaInset(edge: .bottom) {
                    if hasRequested {
                        PrimaryActionButton(
                            title: L10n.t("Patvirtinti", "Confirm", "Подтвердить"),
                            systemImage: "checkmark.shield",
                            isEnabled: code.filter(\.isNumber).count == 6
                        ) {
                            confirm()
                        }
                        .padding(.horizontal, Theme.gutter)
                        .padding(.bottom, 8)
                        .padding(.top, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
                    }
                }
            }
            .navigationTitle(L10n.t("Patvirtinimas", "Confirmation", "Подтверждение"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.t("Atšaukti", "Cancel", "Отмена")) {
                        store.cancelConfirmationCode()
                        dismiss()
                    }
                    .foregroundStyle(Theme.textSecondary)
                }
            }
            .toolbarBackground(Theme.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .brandAppearance()
        .interactiveDismissDisabled()
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 26))
                .foregroundStyle(Theme.accent)

            Text(purpose)
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(Theme.textPrimary)

            AccentRule(width: 30)

            Text(explanation)
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard(padding: 18)
    }

    private var requestCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.t(
                "Šešiaženklį kodą išsiųsime į jūsų darbo adresą. Kodas galioja 5 minutes.", "We will send a six-digit code to your work address. It is valid for 5 minutes.", "Мы отправим шестизначный код на ваш рабочий адрес. Код действует 5 минут."
            ))
            .font(.system(size: 13))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)

            PrimaryActionButton(
                title: L10n.t("Gauti kodą", "Send code", "Получить код"),
                systemImage: "paperplane.fill"
            ) {
                request()
            }
        }
        .brandCard(padding: 16)
    }

    private var codeCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.t("Įveskite kodą", "Enter the code", "Введите код"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)

            TextField("", text: $code, prompt: Text("000000").foregroundStyle(Theme.textTertiary))
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .monospacedDigit()
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.textPrimary)
                .focused($isFieldFocused)
                .frame(height: 64)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
                .onChange(of: code) { _, newValue in
                    // Keep it six digits, whatever the keyboard offers.
                    let digits = String(newValue.filter(\.isNumber).prefix(6))
                    if digits != newValue { code = digits }
                }

            if let visible = store.visibleTestCode {
                // Outside production there is no gateway to receive an SMS, so
                // the code is shown instead of a form that silently never works.
                HStack(spacing: 8) {
                    Image(systemName: "hammer.fill")
                        .font(.system(size: 12))
                    Text(L10n.t("Testinė aplinka · kodas: \(visible)", "Test environment · code: \(visible)", "Тестовая среда · код: \(visible)"))
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(Theme.warning)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.warning.opacity(0.12), in: .rect(cornerRadius: Theme.controlRadius))
            }

            if let pending = store.pendingCode {
                Text(L10n.t(
                    "Kodas galioja dar \(pending.secondsRemaining) s", "The code is valid for \(pending.secondsRemaining) more seconds", "Код действует ещё \(pending.secondsRemaining) сек"
                ))
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
            }

            Button {
                request()
            } label: {
                Text(store.codeResendCooldown > 0
                     ? L10n.t("Naujas kodas po \(store.codeResendCooldown) s", "New code in \(store.codeResendCooldown) s", "Новый код через \(store.codeResendCooldown) сек")
                     : L10n.t("Siųsti kodą iš naujo", "Resend the code", "Отправить код заново"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(store.codeResendCooldown > 0 ? Theme.textTertiary : Theme.accent)
            }
            .buttonStyle(.pressable)
            .disabled(store.codeResendCooldown > 0)
        }
        .brandCard(padding: 16)
    }

    private func request() {
        do {
            try store.requestConfirmationCode(purpose: purpose)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                hasRequested = true
                errorMessage = nil
            }
            isFieldFocused = true
        } catch {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func confirm() {
        do {
            try store.confirmCode(code)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onConfirmed()
            dismiss()
        } catch {
            code = ""
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                errorMessage = error.localizedDescription
            }
            // The code died (expired or out of attempts) — go back to step one.
            if store.pendingCode == nil {
                withAnimation { hasRequested = false }
            }
        }
    }
}
