import SwiftUI
import ImageIO

/// The studio wordmark, used as the navigation brand mark on every root screen.
/// The Unique Motorworks logo is a stacked, slanted mark (≈1.45 : 1), so it
/// needs more height than a one-line wordmark to stay legible.
struct BrandMark: View {
    var height: CGFloat = 34

    var body: some View {
        Image("BrandLogo")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(height: height)
            .accessibilityLabel("Unique Motorworks")
    }
}

/// Compact status pill used on job cards, detail headers and the schedule.
struct StatusBadge: View {
    let status: JobStatus
    var compact: Bool = false

    var body: some View {
        Text(status.title)
            .font(.app(size: compact ? 11 : 12, weight: .semibold))
            .foregroundStyle(status == .pending ? Theme.textPrimary : .white)
            .padding(.horizontal, compact ? 8 : 10)
            .padding(.vertical, compact ? 4 : 5)
            .background(
                status == .pending ? Theme.surfaceElevated : status.tint,
                in: Capsule()
            )
    }
}

/// Thin progress track in the brand accent colour.
struct BrandProgressBar: View {
    let value: Double
    var height: CGFloat = 6
    var tint: Color = Theme.accent

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Theme.surfaceElevated)
                Capsule()
                    .fill(tint)
                    .frame(width: max(proxy.size.width * min(max(value, 0), 1), value > 0 ? 6 : 0))
                    .animation(.spring(response: 0.45, dampingFraction: 0.8), value: value)
            }
        }
        .frame(height: height)
    }
}

/// Section title with the logo's underline motif.
struct SectionHeader: View {
    let title: String
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.app(size: 17, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                AccentRule()
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing)
                    .font(.app(size: 13, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
    }
}

/// Small key/value stat used in dashboard headers.
struct StatBlock: View {
    let caption: String
    let value: String
    var tint: Color = Theme.textPrimary

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(caption)
                .font(.app(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(value)
                .font(.app(size: 19, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Full-width primary action in the brand red.
struct PrimaryActionButton: View {
    let title: String
    var systemImage: String?
    var tint: Color = Theme.accent
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.app(size: 16, weight: .semibold))
                }
                Text(title)
                    .font(.app(size: 17, weight: .bold))
            }
            // Disabled: readable grey on grey in both themes (white on light grey vanished).
            .foregroundStyle(isEnabled ? Color.white : Theme.textTertiary)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(isEnabled ? tint : Theme.surfaceElevated, in: .rect(cornerRadius: 27))
        }
        .buttonStyle(.pressable)
        .disabled(!isEnabled)
    }
}

/// Press-down scale feedback used on every custom tappable surface.
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
}

/// Inline failure message. The person sees what to do next — never an error
/// code, an endpoint or anything technical.
struct InlineErrorBanner: View {
    let message: String
    var systemImage: String = "exclamationmark.triangle.fill"

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage)
                .font(.app(size: 14))
            Text(message)
                .font(.app(size: 13, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.accent)
        .padding(12)
        .background(Theme.accent.opacity(0.1), in: .rect(cornerRadius: Theme.controlRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.controlRadius)
                .strokeBorder(Theme.accent.opacity(0.35), lineWidth: 1)
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

/// Links to the two legal documents, shown on every screen that can create or
/// open an account. App Review expects the policy to be reachable *before* an
/// account exists, not only from inside the signed-in app — and a person has a
/// right to read what they are agreeing to before they type a password.
struct LegalFooter: View {
    @State private var document: LegalDocument?

    var body: some View {
        VStack(spacing: 10) {
            Text(L10n.t(
                "Tęsdami sutinkate su studijos sąlygomis ir duomenų tvarkymo politika.", "By continuing you accept the studio's terms and data processing policy.", "Продолжая, вы принимаете условия и политику обработки данных студии."
            ))
            .font(.app(size: 11))
            .foregroundStyle(Theme.textTertiary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 16) {
                ForEach(LegalDocument.allCases) { item in
                    Button {
                        document = item
                    } label: {
                        Text(item.title)
                            .font(.app(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.textSecondary)
                            .underline()
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
        .sheet(item: $document) { item in
            LegalDocumentSheet(document: item)
        }
    }
}

/// Inline confirmation that something finished. The mirror of
/// `InlineErrorBanner`, so success and failure read the same way.
struct SuccessBanner: View {
    let message: String
    var systemImage: String = "checkmark.circle.fill"

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage)
                .font(.app(size: 14))
            Text(message)
                .font(.app(size: 13, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.success)
        .padding(12)
        .background(Theme.success.opacity(0.1), in: .rect(cornerRadius: Theme.controlRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.controlRadius)
                .strokeBorder(Theme.success.opacity(0.35), lineWidth: 1)
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

/// A single labelled row inside a card: caption on the left, value on the right.
struct InfoRow: View {
    let symbol: String
    let title: String
    var value: String = ""
    var tint: Color = Theme.textPrimary

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.app(size: 13))
                .foregroundStyle(Theme.textTertiary)
                .frame(width: 22)
            Text(title)
                .font(.app(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
            Spacer(minLength: 8)
            if !value.isEmpty {
                // Wraps under itself instead of widening the card.
                Text(value)
                    .font(.app(size: 13, weight: .medium))
                    .foregroundStyle(tint)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 5)
    }
}

/// Shared empty-state block.
struct EmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.app(size: 34, weight: .light))
                .foregroundStyle(Theme.textTertiary)
            Text(title)
                .font(.app(size: 16, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Text(message)
                .font(.app(size: 14))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .padding(.horizontal, 24)
    }
}

/// Circular progress dial used for the daily target on the profile screen.
struct RingGauge: View {
    let progress: Double
    let caption: String
    let value: String

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.surfaceElevated, lineWidth: 10)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.6, dampingFraction: 0.8), value: progress)
            VStack(spacing: 2) {
                Text(value)
                    .font(.app(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                Text(caption)
                    .font(.app(size: 11))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(width: 108, height: 108)
    }
}

/// Vehicle thumbnail that never overflows its layout frame.
struct VehicleThumbnail: View {
    let assetName: String
    var width: CGFloat = 96
    var height: CGFloat = 96
    var cornerRadius: CGFloat = 12
    /// The order's own photo, when one was taken (newest "after", else newest).
    var photoURL: URL? = nil

    var body: some View {
        Color(Theme.surfaceElevated)
            .frame(width: width, height: height)
            .overlay {
                if let photo = photoURL.flatMap({ ThumbnailCache.image(at: $0, maxPixel: max(width, height) * 3) }) {
                    Image(uiImage: photo)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .allowsHitTesting(false)
                } else if UIImage(named: assetName) != nil {
                    Image(assetName)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .allowsHitTesting(false)
                } else {
                    Image(systemName: "car.fill")
                        .font(.app(size: 24))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .clipShape(.rect(cornerRadius: cornerRadius))
    }
}

/// Small downsampled copies of order photos for lists, decoded once.
enum ThumbnailCache {
    nonisolated(unsafe) private static let cache = NSCache<NSURL, UIImage>()

    static func image(at url: URL, maxPixel: CGFloat) -> UIImage? {
        if let cached = cache.object(forKey: url as NSURL) { return cached }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let image = UIImage(cgImage: cgImage)
        cache.setObject(image, forKey: url as NSURL)
        return image
    }
}

/// Shared navigation chrome: the studio wordmark plus alerts and quick add.
struct BrandToolbar: ToolbarContent {
    @Environment(AppStore.self) private var store
    @Binding var isShowingNotifications: Bool
    var onAdd: (() -> Void)?

    var body: some ToolbarContent {
        // No wordmark inside the app: the screen's own title says where you are.
        ToolbarItem(placement: .topBarTrailing) {
            HStack(spacing: 10) {
                Button {
                    isShowingNotifications = true
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "bell")
                            .font(.app(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: 34, height: 34)
                            .toolbarDisc()
                        if store.unreadNotificationCount > 0 {
                            Text("\(min(store.unreadNotificationCount, 9))")
                                .font(.app(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 17, height: 17)
                                .background(Theme.accent, in: Circle())
                                .offset(x: 3, y: -3)
                        }
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
                }
                .accessibilityLabel(L10n.t("Pranešimai", "Notifications", "Уведомления"))

                if let onAdd {
                    Button(action: onAdd) {
                        Image(systemName: "plus")
                            .font(.app(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: 34, height: 34)
                            .toolbarDisc()
                            // Disc stays 34pt; the tap area meets the 44pt minimum.
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel(L10n.t("Pridėti", "Add", "Добавить"))
                }
            }
        }
    }
}

extension View {
    /// The round backdrop behind a toolbar icon. iOS 26 draws its own Liquid Glass
    /// group behind toolbar buttons, so a second disc there doubled the chrome.
    @ViewBuilder
    func toolbarDisc() -> some View {
        if #available(iOS 26.0, *) {
            self
        } else {
            self.background(Theme.surface, in: Circle())
        }
    }
}

/// LT · EN · RU pill switcher. Shown before sign-in, so a new staff member can
/// read the app from the very first screen; the same choice lives in
/// Studio → Appearance afterwards.
struct LanguageSwitcher: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        HStack(spacing: 6) {
            ForEach(AppLanguage.allCases, id: \.self) { language in
                let isSelected = store.settings.language == language
                Button {
                    store.setLanguage(language)
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    Text(language.code)
                        .font(.app(size: 13, weight: .bold))
                        .foregroundStyle(isSelected ? .white : Theme.textSecondary)
                        .frame(minWidth: 44, minHeight: 32)
                        .background(isSelected ? Theme.accent : Theme.surfaceElevated, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(language.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

/// Top line of a main tab: the section's own switcher (or a compact status
/// chip) on the left, alerts and quick add on the right — one aligned row,
/// no wordmark and no repeated title, so the content starts high.
struct TabHeader<Leading: View>: View {
    @Environment(AppStore.self) private var store
    @Binding var isShowingNotifications: Bool
    var onAdd: (() -> Void)?
    @ViewBuilder var leading: () -> Leading

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            leading()
                .frame(maxWidth: .infinity, alignment: .leading)
            HeaderActions(isShowingNotifications: $isShowingNotifications, onAdd: onAdd)
        }
        .frame(minHeight: 44)
    }
}

/// A small capsule for the header's left side: an icon and a short status.
struct HeaderChip: View {
    let systemImage: String
    let text: String
    var tint: Color = Theme.textSecondary

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.app(size: 12, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.app(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(Theme.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.divider, lineWidth: 1))
    }
}


/// The header's right side: one capsule holding Senis (✦), alerts and quick
/// add — three actions, one calm shape, the same on every tab.
struct HeaderActions: View {
    @Environment(AppStore.self) private var store
    @Environment(TabRouter.self) private var router
    @Binding var isShowingNotifications: Bool
    var onAdd: (() -> Void)?

    var body: some View {
        HStack(spacing: 0) {
            button(label: router.assistantAttention > 0
                   ? L10n.t("Senis, dėmesio reikia: \(router.assistantAttention)", "Senis, needs attention: \(router.assistantAttention)", "Сенис, требует внимания: \(router.assistantAttention)")
                   : "Senis",
                   badge: router.assistantAttention, id: "assistant.open") {
                router.isAssistantOpen = true
            } icon: {
                Image("UMAssistant")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 18, height: 18)
            }
            divider
            button(label: L10n.t("Pranešimai", "Notifications", "Уведомления"),
                   badge: store.unreadNotificationCount, id: "header.notifications") {
                isShowingNotifications = true
            } icon: {
                Image(systemName: "bell").font(.app(size: 16, weight: .semibold))
            }
            if let onAdd {
                divider
                button(label: L10n.t("Pridėti", "Add", "Добавить"), badge: 0, id: "header.add", action: onAdd) {
                    Image(systemName: "plus").font(.app(size: 17, weight: .semibold))
                }
            }
        }
        .padding(.horizontal, 3)
        .frame(height: 44)
        .background(Theme.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
    }

    private var divider: some View {
        Rectangle().fill(Theme.divider).frame(width: 1, height: 18)
    }

    private func button<Icon: View>(label: String, badge: Int, id: String, action: @escaping () -> Void, @ViewBuilder icon: () -> Icon) -> some View {
        Button(action: action) {
            icon()
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 38, height: 40)
                .overlay(alignment: .topTrailing) {
                    if badge > 0 {
                        Text(badge > 9 ? "9+" : "\(badge)")
                            .font(.app(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(Theme.accent, in: Capsule())
                            .offset(x: -2, y: 2)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}
