import SwiftUI

/// Shown once after sign-in, before any data is opened. Nothing is pre-ticked
/// and the two optional permissions are kept separate from the required one.
struct ConsentSheet: View {
    @Environment(AppStore.self) private var store

    @State private var accepted: Set<ConsentType> = []
    @State private var isShowingPolicy: Bool = false
    @State private var isShowingTerms: Bool = false

    private var canContinue: Bool {
        accepted.contains(.personalData)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        header

                        VStack(spacing: 0) {
                            ForEach(Array(ConsentType.allCases.enumerated()), id: \.element) { index, type in
                                consentRow(type)
                                if index < ConsentType.allCases.count - 1 {
                                    Divider().background(Theme.divider)
                                }
                            }
                        }
                        .brandCard(padding: 16)

                        documentsCard
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 16)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                }
                .safeAreaInset(edge: .bottom) {
                    VStack(spacing: 8) {
                        PrimaryActionButton(
                            title: L10n.t("Tęsti", "Continue", "Продолжить"),
                            systemImage: "checkmark",
                            isEnabled: canContinue
                        ) {
                            confirm()
                        }
                        Text(canContinue
                             ? L10n.t("Sutikimus galima keisti skiltyje Studija → Saugumas.", "Consents can be changed under Studio → Security.", "Согласия можно изменить в разделе Студия → Безопасность.")
                             : L10n.t("Be sutikimo tvarkyti duomenis dirbti sistemoje neįmanoma.", "Working in the system is impossible without consent to data processing.", "Без согласия на обработку данных работа в системе невозможна."))
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.textTertiary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 10)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                    .background(Theme.canvas.opacity(0.97))
                }
            }
            .navigationTitle(L10n.t("Prieš pradedant darbą", "Before you start", "Перед началом работы"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .brandAppearance()
        .interactiveDismissDisabled()
        .presentationContentInteraction(.scrolls)
        .sheet(isPresented: $isShowingPolicy) {
            LegalDocumentSheet(document: .privacy)
        }
        .sheet(isPresented: $isShowingTerms) {
            LegalDocumentSheet(document: .terms)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.t("Rūpestingai saugome duomenis", "We take care of your data", "Мы бережно относимся к данным"))
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
            AccentRule(width: 34)
            Text(L10n.t("Sistema saugo studijos klientų duomenis. Pažymėkite, su kuo sutinkate — privalomas tik vienas punktas.", "The system stores the studio's client data. Tick what you agree to — only one item is required.", "Система хранит данные клиентов студии. Отметьте, с чем вы согласны — обязательный пункт только один."))
                .font(.system(size: 14))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    private func consentRow(_ type: ConsentType) -> some View {
        Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                if accepted.contains(type) {
                    accepted.remove(type)
                } else {
                    accepted.insert(type)
                }
            }
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: accepted.contains(type) ? "checkmark.square.fill" : "square")
                    .font(.system(size: 21))
                    .foregroundStyle(accepted.contains(type) ? Theme.accent : Theme.textTertiary)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(type.title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .multilineTextAlignment(.leading)
                        if type.isRequired {
                            Text(L10n.t("privaloma", "required", "обязательно"))
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Theme.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Theme.accent.opacity(0.14), in: Capsule())
                        }
                    }
                    Text(type.explanation)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 12)
        }
        .buttonStyle(.pressable)
    }

    private var documentsCard: some View {
        VStack(spacing: 0) {
            documentLink(title: L10n.t("Privatumo politika", "Privacy Policy", "Политика конфиденциальности"), symbol: "hand.raised") {
                isShowingPolicy = true
            }
            Divider().background(Theme.divider)
            documentLink(title: L10n.t("Naudojimo sąlygos", "Terms of Service", "Пользовательское соглашение"), symbol: "doc.text") {
                isShowingTerms = true
            }
        }
        .brandCard(padding: 6)
    }

    private func documentLink(title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.textTertiary)
                    .frame(width: 24)
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 13)
        }
        .buttonStyle(.pressable)
    }

    private func confirm() {
        guard canContinue else { return }
        for type in accepted {
            store.grantConsent(type, source: "sign_in")
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
