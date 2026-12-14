import Foundation

nonisolated enum Formatters {
    /// Follows the language chosen in the app, not the device, so a studio that
    /// switched to English gets English dates too.
    static var appLocale: Locale { L10n.locale }

    /// "rugsėjo 12 d." / "12 September" — day and month in the active language.
    static func longDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = appLocale
        formatter.setLocalizedDateFormatFromTemplate("dMMMM")
        return formatter.string(from: date)
    }

    static func weekdayName(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = appLocale
        formatter.dateFormat = "EEEE"
        return formatter.string(from: date).capitalized
    }

    static func shortWeekday(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = appLocale
        formatter.dateFormat = "EE"
        return formatter.string(from: date).capitalized
    }

    static func time(_ date: Date) -> String {
        Job.timeFormatter.string(from: date)
    }

    /// "3 val. 42 min." — compact duration in the active language.
    /// "Mon, 14 Dec" in the app's language, for the header chip.
    /// LT "Pr, gruodžio 14 d." · EN "Mon, 14 December" · RU "Пн, 14 декабря".
    static func headerDate(_ date: Date) -> String {
        let weekday = DateFormatter()
        weekday.locale = L10n.locale
        weekday.setLocalizedDateFormatFromTemplate("EEE")
        let day = DateFormatter()
        day.locale = L10n.locale
        day.setLocalizedDateFormatFromTemplate("MMMMd")
        let short = weekday.string(from: date).trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return short.prefix(1).uppercased() + short.dropFirst() + ", " + day.string(from: date)
    }

    /// Time on shift for people: "just started" under a minute, never "0 s".
    static func shiftLength(seconds: Int) -> String {
        seconds < 60 ? L10n.t("ką tik pradėjo", "just started", "только начал(а)") : duration(seconds: seconds)
    }

    static func duration(seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        if hours > 0 {
            return L10n.t("\(hours) val. \(minutes) min.", "\(hours)h \(minutes)m", "\(hours) ч \(minutes) мин")
        }
        if minutes > 0 {
            return L10n.t("\(minutes) min.", "\(minutes)m", "\(minutes) мин")
        }
        return L10n.t("\(max(seconds, 0)) s", "\(max(seconds, 0))s", "\(max(seconds, 0)) сек")
    }

    /// "1,5" / "2" — quantity without a trailing ",0" on whole numbers.
    static func decimal(_ value: Double) -> String {
        let rounded = value.rounded()
        if abs(value - rounded) < 0.01 {
            return "\(Int(rounded))"
        }
        let formatter = NumberFormatter()
        formatter.locale = appLocale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 1
        formatter.maximumFractionDigits = 1
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.1f", value)
    }

    /// Currency of the studio. Every amount in the app is stored as an `Int`
    /// number of **cents**, so totals never drift by floating-point error.
    static let currencySymbol = "€"

    /// "1 240 €" / "12,50 €" — cents shown only when there are any.
    /// Lithuanian style (space grouping, comma decimals, symbol after) is used
    /// for every interface language, matching invoices issued in Lithuania.
    static func money(_ cents: Int) -> String {
        "\(moneyNumber(cents))\u{00A0}\(currencySymbol)"
    }

    /// The number part of `money` without the symbol: "1 240" / "12,50".
    static func moneyNumber(_ cents: Int) -> String {
        let negative = cents < 0
        let absolute = abs(cents)
        let euros = absolute / 100
        let rest = absolute % 100
        let grouping = NumberFormatter()
        grouping.locale = Locale(identifier: "lt_LT")
        grouping.numberStyle = .decimal
        grouping.groupingSize = 3
        grouping.groupingSeparator = "\u{00A0}"
        grouping.usesGroupingSeparator = true
        let whole = grouping.string(from: NSNumber(value: euros)) ?? "\(euros)"
        let body = rest == 0 ? whole : "\(whole),\(String(format: "%02d", rest))"
        return negative ? "−\(body)" : body
    }

    /// Standard Lithuanian VAT (PVM) rate, percent. Studio prices include VAT.
    static let vatRatePercent = 21

    /// VAT contained in a VAT-inclusive amount, in cents.
    static func vatIncluded(in cents: Int) -> Int {
        Int((Double(cents) * Double(vatRatePercent) / Double(100 + vatRatePercent)).rounded())
    }

    /// Catalogue price: the amount, or "price on request" when it is agreed per car (0).
    static func servicePrice(_ cents: Int) -> String {
        cents > 0 ? money(cents) : L10n.t("Kaina derinama", "Price on request", "Цена по договорённости")
    }

    /// Hides euro amounts for roles that may not see money ("Likutis 70 €" → "Likutis •••").
    static func hideMoney(_ text: String) -> String {
        text.replacingOccurrences(of: "-?\\d[\\d\\s\u{00A0}.,]*\\s?€", with: "•••", options: .regularExpression)
    }

    /// The same price as the website shows it: "150 € + PVM" (net of 21 % VAT).
    static func netPriceLabel(_ cents: Int) -> String {
        let net = money(cents - vatIncluded(in: cents))
        return L10n.t("\(net) + PVM", "\(net) + VAT", "\(net) + НДС")
    }

    /// Plain editable value for a text field: "1240" / "12,50".
    static func moneyInput(_ cents: Int) -> String {
        guard cents != 0 else { return "" }
        let euros = abs(cents) / 100
        let rest = abs(cents) % 100
        let body = rest == 0 ? "\(euros)" : "\(euros),\(String(format: "%02d", rest))"
        return cents < 0 ? "-\(body)" : body
    }

    /// Machine-readable amount for spreadsheet exports: "1240.00".
    static func moneyExport(_ cents: Int) -> String {
        let sign = cents < 0 ? "-" : ""
        return "\(sign)\(abs(cents) / 100).\(String(format: "%02d", abs(cents) % 100))"
    }

    /// Parses what a person typed into a money field — "12,50", "12.5",
    /// "1 240 €" — into cents. Returns nil for anything that is not an amount.
    static func parseMoney(_ text: String) -> Int? {
        var cleaned = text.filter { $0.isNumber || $0 == "," || $0 == "." || $0 == "-" }
        guard !cleaned.isEmpty else { return nil }
        cleaned = cleaned.replacingOccurrences(of: ",", with: ".")
        // Keep only the last separator as the decimal point.
        if let last = cleaned.lastIndex(of: ".") {
            let head = cleaned[..<last].replacingOccurrences(of: ".", with: "")
            cleaned = head + cleaned[last...]
        }
        guard let value = Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        var cents = value * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &cents, 0, .plain)
        return NSDecimalNumber(decimal: rounded).intValue
    }

    /// "45 900 km" — odometer reading.
    static func mileage(_ value: Int) -> String {
        if value <= 0 { return "—" }
        let formatter = NumberFormatter()
        formatter.locale = appLocale
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = "\u{00A0}"
        let number = formatter.string(from: NSNumber(value: value)) ?? "\(value)"
        return L10n.t("\(number) km", "\(number) km", "\(number) км")
    }

    /// "2026 m. rugsėjo 12 d." / "12 September 2026" — invoice header date.
    static func invoiceDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = appLocale
        formatter.setLocalizedDateFormatFromTemplate("dMMMMyyyy")
        return formatter.string(from: date)
    }

    /// "12.09, 14:30" — history timeline stamp.
    static func historyDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = appLocale
        formatter.setLocalizedDateFormatFromTemplate("dMMMHHmm")
        return formatter.string(from: date)
    }
}
