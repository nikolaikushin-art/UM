import SwiftUI

/// The single frame every screen before the app uses: one centred card with the
/// logo, one quiet line, the form, and one footer row (language · terms ·
/// privacy). A soft brand-red glow sits at the top. Same on web and Android.
struct AuthCard<Content: View>: View {
    let subtitle: String
    let content: () -> Content

    init(
        subtitle: String = L10n.t(
            "Vidinė studijos sistema · tik darbuotojams",
            "Internal studio system · staff only",
            "Внутренняя система студии · только для сотрудников"
        ),
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.subtitle = subtitle
        self.content = content
    }

    var body: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()
            RadialGradient(
                colors: [Theme.accent.opacity(0.16), .clear],
                center: .top,
                startRadius: 0,
                endRadius: 420
            )
            .ignoresSafeArea()

            GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 16) {
                    BrandMark(height: 96)
                        .frame(maxWidth: .infinity)
                    Text(subtitle)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 4)

                    content()

                    AuthFooter()
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 28)
                .background(Theme.surface.opacity(0.85), in: .rect(cornerRadius: 28))
                .overlay {
                    RoundedRectangle(cornerRadius: 28).strokeBorder(Theme.divider, lineWidth: 1)
                }
                .frame(maxWidth: 440)
                .padding(.horizontal, 18)
                .padding(.vertical, 40)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            }
        }
        .brandAppearance()
    }
}

/// One input in the auth card: small caps label, tall rounded field, and an
/// optional text action on the right (“Show”).
struct AuthField: View {
    let title: String
    @Binding var text: String
    let placeholder: String
    let isSecure: Bool
    let contentType: UITextContentType?
    let keyboard: UIKeyboardType
    let trailing: (title: String, action: () -> Void)?
    let onSubmit: () -> Void

    @FocusState private var isFocused: Bool

    init(
        title: String,
        text: Binding<String>,
        placeholder: String = "",
        isSecure: Bool = false,
        contentType: UITextContentType? = nil,
        keyboard: UIKeyboardType = .default,
        trailing: (title: String, action: () -> Void)? = nil,
        onSubmit: @escaping () -> Void = {}
    ) {
        self.title = title
        self._text = text
        self.placeholder = placeholder
        self.isSecure = isSecure
        self.contentType = contentType
        self.keyboard = keyboard
        self.trailing = trailing
        self.onSubmit = onSubmit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title.uppercased())
                .font(.system(size: 12, weight: .semibold))
                .kerning(0.5)
                .foregroundStyle(Theme.textSecondary)
            HStack(spacing: 8) {
                Group {
                    if isSecure {
                        SecureField("", text: $text, prompt: Text(placeholder).foregroundStyle(Theme.textTertiary))
                    } else {
                        TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Theme.textTertiary))
                            .keyboardType(keyboard)
                            .textInputAutocapitalization(keyboard == .emailAddress ? .never : .words)
                            .autocorrectionDisabled(keyboard == .emailAddress)
                    }
                }
                .textContentType(contentType)
                .font(.system(size: 16))
                .foregroundStyle(Theme.textPrimary)
                .focused($isFocused)
                .submitLabel(.go)
                .onSubmit(onSubmit)

                if let trailing {
                    AuthLink(title: trailing.title, action: trailing.action)
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, trailing == nil ? 16 : 6)
            .frame(minHeight: 52)
            .background(Theme.canvas, in: .rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(isFocused ? Theme.accent.opacity(0.8) : Theme.divider, lineWidth: 1)
            }
        }
    }
}

/// Quiet text action (“Change”, “Show”, “Sign out”).
struct AuthLink: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .padding(.horizontal, 8)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }
}

/// Footer row: compact language switch on the left, legal links on the right.
struct AuthFooter: View {
    @Environment(AppStore.self) private var store
    @State private var document: LegalDocument?

    var body: some View {
        VStack(spacing: 10) {
            Rectangle().fill(Theme.divider).frame(height: 1)
            HStack(spacing: 2) {
                ForEach(AppLanguage.allCases, id: \.self) { language in
                    let isSelected = store.settings.language == language
                    Button {
                        store.setLanguage(language)
                        UISelectionFeedbackGenerator().selectionChanged()
                    } label: {
                        Text(language.code)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textTertiary)
                            .frame(minWidth: 40, minHeight: 32)
                            .background(isSelected ? Theme.surfaceElevated : .clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(language.title)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
                Spacer(minLength: 8)
                Button(L10n.t("Sąlygos", "Terms", "Условия")) { document = .terms }
                    .buttonStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 4)
                Button(L10n.t("Privatumas", "Privacy", "Конфиденциальность")) { document = .privacy }
                    .buttonStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 4)
            }
        }
        .sheet(item: $document) { item in
            LegalDocumentSheet(document: item)
        }
    }
}
