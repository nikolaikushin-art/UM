import SwiftUI
import UIKit

/// Phone numbers as the messengers need them. Lithuanian local forms
/// ("8 612 34567", "612 34567") become +370…; "00…" becomes "+…".
enum PhoneNumber {
    /// "+37061234567", or nil when there are too few digits to dial.
    static func international(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var digits = trimmed.filter(\.isNumber)
        let hadPlus = trimmed.hasPrefix("+")
        if !hadPlus {
            if digits.hasPrefix("00") {
                digits.removeFirst(2)
            } else if digits.hasPrefix("8"), digits.count == 9 {
                digits = "370" + digits.dropFirst()
            } else if digits.hasPrefix("6"), digits.count == 8 {
                digits = "370" + digits
            }
        }
        guard digits.count >= 8 else { return nil }
        return "+" + digits
    }
}

/// Ready-made texts to clients, in the app's language. The person can still
/// edit them in the messenger before sending.
enum ClientMessage: String, CaseIterable, Identifiable {
    case blank, bookingConfirmed, carReady, reminder

    var id: String { rawValue }

    var title: String {
        switch self {
        case .blank: L10n.t("Tuščia žinutė", "Empty message", "Пустое сообщение")
        case .bookingConfirmed: L10n.t("Rezervacija patvirtinta", "Booking confirmed", "Запись подтверждена")
        case .carReady: L10n.t("Automobilis paruoštas", "Car is ready", "Машина готова")
        case .reminder: L10n.t("Priminimas apie paslaugą", "Service reminder", "Напоминание об услуге")
        }
    }

    var symbol: String {
        switch self {
        case .blank: "text.bubble"
        case .bookingConfirmed: "calendar.badge.checkmark"
        case .carReady: "checkmark.seal"
        case .reminder: "bell"
        }
    }

    func text(name: String, vehicle: String, start: Date?, studio: String) -> String {
        let first = name.split(separator: " ").first.map(String.init) ?? name
        let car = vehicle.isEmpty ? L10n.t("automobilis", "car", "автомобиль") : vehicle
        switch self {
        case .blank:
            return ""
        case .bookingConfirmed:
            let when = start.map { "\(Formatters.historyDate($0)), \(Formatters.time($0))" } ?? ""
            return L10n.t(
                "Sveiki, \(first)! Jūsų \(car) rezervacija \(when) patvirtinta. Iki pasimatymo! \(studio)",
                "Hello \(first)! Your booking for the \(car) on \(when) is confirmed. See you soon! \(studio)",
                "Здравствуйте, \(first)! Ваша запись на \(car) \(when) подтверждена. До встречи! \(studio)"
            )
        case .carReady:
            return L10n.t(
                "Sveiki, \(first)! Jūsų \(car) paruoštas — galite atsiimti. Ačiū! \(studio)",
                "Hello \(first)! Your \(car) is ready for collection. Thank you! \(studio)",
                "Здравствуйте, \(first)! Ваш \(car) готов, можно забирать. Спасибо! \(studio)"
            )
        case .reminder:
            return L10n.t(
                "Sveiki, \(first)! Atėjo laikas pakartotinei \(car) priežiūrai. Parašykite, kada jums patogu. \(studio)",
                "Hello \(first)! It's time for your \(car)'s next service. Let us know when suits you. \(studio)",
                "Здравствуйте, \(first)! Пора на повторное обслуживание \(car). Напишите, когда вам удобно. \(studio)"
            )
        }
    }
}

enum ContactChannel: String, CaseIterable, Identifiable {
    case call, sms, whatsapp, viber, telegram

    var id: String { rawValue }

    var title: String {
        switch self {
        case .call: L10n.t("Skambinti", "Call", "Звонок")
        case .sms: "SMS"
        case .whatsapp: "WhatsApp"
        case .viber: "Viber"
        case .telegram: "Telegram"
        }
    }

    var symbol: String {
        switch self {
        case .call: "phone.fill"
        case .sms: "message.fill"
        case .whatsapp: "bubble.left.and.text.bubble.right.fill"
        case .viber: "phone.bubble.fill"
        case .telegram: "paperplane.fill"
        }
    }

    var tint: Color {
        switch self {
        case .call: Theme.accent
        case .sms: Color(hex: 0x34C759)
        case .whatsapp: Color(hex: 0x25D366)
        case .viber: Color(hex: 0x7360F2)
        case .telegram: Color(hex: 0x2AABEE)
        }
    }

    /// Viber and Telegram cannot take a ready-made text when opened by phone
    /// number, so the text is copied and the person pastes it.
    var takesText: Bool { self == .sms || self == .whatsapp }

    func url(phone: String, text: String) -> URL? {
        let digits = phone.filter(\.isNumber)
        let encoded = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+=?"))) ?? ""
        switch self {
        case .call: return URL(string: "tel:\(phone)")
        case .sms: return URL(string: text.isEmpty ? "sms:\(phone)" : "sms:\(phone)&body=\(encoded)")
        case .whatsapp: return URL(string: text.isEmpty ? "https://wa.me/\(digits)" : "https://wa.me/\(digits)?text=\(encoded)")
        case .viber: return URL(string: "viber://chat?number=%2B\(digits)")
        case .telegram: return URL(string: "https://t.me/+\(digits)")
        }
    }
}

/// Call, SMS, WhatsApp, Viber and Telegram for one client, each message
/// channel offering the ready-made texts. Messages go from the staff member's
/// own phone and apps — no SMS provider or server involved.
struct ContactActions: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL

    let name: String
    let phone: String
    var vehicle: String = ""
    var start: Date? = nil
    /// Templates worth offering first in this context.
    var suggested: [ClientMessage] = ClientMessage.allCases

    @State private var notice: String?

    private var number: String? { PhoneNumber.international(phone) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ForEach(ContactChannel.allCases) { channel in
                    if channel == .call {
                        Button { open(channel, message: .blank) } label: { tile(channel) }
                            .buttonStyle(.pressable)
                            .accessibilityLabel(L10n.t("Skambinti \(name)", "Call \(name)", "Позвонить: \(name)"))
                    } else {
                        Menu {
                            ForEach(suggested) { message in
                                Button { open(channel, message: message) } label: {
                                    Label(message.title, systemImage: message.symbol)
                                }
                            }
                        } label: {
                            tile(channel)
                        }
                        .accessibilityLabel(L10n.t("Rašyti per \(channel.title)", "Message via \(channel.title)", "Написать в \(channel.title)"))
                    }
                }
            }
            .disabled(number == nil)
            .opacity(number == nil ? 0.4 : 1)

            if let notice {
                Text(notice)
                    .font(.app(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            } else if number == nil {
                Text(L10n.t("Telefono numeris neteisingas", "The phone number is not valid", "Неверный номер телефона"))
                    .font(.app(size: 12))
                    .foregroundStyle(Theme.warning)
            }
        }
    }

    private func tile(_ channel: ContactChannel) -> some View {
        VStack(spacing: 5) {
            Image(systemName: channel.symbol)
                .font(.app(size: 16, weight: .semibold))
                .foregroundStyle(channel.tint)
                .frame(height: 20)
            Text(channel.title)
                .font(.app(size: 11, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 58)
        .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
        .contentShape(.rect)
    }

    private func open(_ channel: ContactChannel, message: ClientMessage) {
        guard let number else { return }
        let text = message.text(name: name, vehicle: vehicle, start: start, studio: store.studioProfile.displayName)
        if !text.isEmpty, !channel.takesText {
            UIPasteboard.general.string = text
        }
        guard let url = channel.url(phone: number, text: text) else { return }
        openURL(url) { accepted in
            withAnimation {
                if !accepted {
                    notice = L10n.t(
                        "\(channel.title) šiame įrenginyje neįdiegtas.",
                        "\(channel.title) is not installed on this device.",
                        "\(channel.title) не установлен на этом устройстве."
                    )
                } else if !text.isEmpty, !channel.takesText {
                    notice = L10n.t(
                        "Tekstas nukopijuotas — įklijuokite jį pokalbyje.",
                        "Text copied — paste it into the chat.",
                        "Текст скопирован — вставьте его в чат."
                    )
                } else {
                    notice = nil
                }
            }
        }
    }
}
