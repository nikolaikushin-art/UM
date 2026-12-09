import Foundation

/// Every value that enters the system passes through here before it is stored.
///
/// On a device-local build this is the only validation boundary. When the
/// EU-hosted API arrives, the server repeats exactly these checks — client
/// validation is a convenience, never the guarantee.
nonisolated enum Validator {
    /// Hard ceilings so a pasted document can never blow up a record.
    static let maxShortText = 120
    static let maxLongText = 4_000
    static let maxPayloadBytes = 2_000_000

    nonisolated enum ValidationError: LocalizedError, Equatable {
        case emptyField(String)
        case tooLong(String)
        case invalidEmail
        case invalidPhone
        case invalidAmount
        case payloadTooLarge
        case unsafeCharacters(String)
        case weakPassword(String)
        case passwordsDoNotMatch
        case duplicateAccount

        var errorDescription: String? {
            switch self {
            case .emptyField(let field):
                return L10n.t("Užpildykite laukelį „\(field)“", "Fill in the \(field) field", "Заполните поле «\(field)»")
            case .tooLong(let field):
                return L10n.t("Per ilga reikšmė laukelyje „\(field)“", "\(field) is too long", "Слишком длинное значение в поле «\(field)»")
            case .invalidEmail:
                return L10n.t("Įveskite teisingą el. pašto adresą", "Enter a valid e-mail", "Введите корректный e-mail")
            case .invalidPhone:
                return L10n.t("Įveskite teisingą telefono numerį", "Enter a valid phone number", "Введите корректный номер телефона")
            case .invalidAmount:
                return L10n.t("Įveskite sumą, didesnę už nulį", "Enter an amount greater than zero", "Введите сумму больше нуля")
            case .payloadTooLarge:
                return L10n.t("Failas per didelis", "The file is too large", "Файл слишком большой")
            case .unsafeCharacters(let field):
                return L10n.t("Neleistini simboliai laukelyje „\(field)“", "Unsupported characters in \(field)", "Недопустимые символы в поле «\(field)»")
            case .weakPassword(let reason):
                return reason
            case .passwordsDoNotMatch:
                return L10n.t("Slaptažodžiai nesutampa", "The passwords do not match", "Пароли не совпадают")
            case .duplicateAccount:
                return L10n.t(
                    "Darbuotojas su tokiu el. paštu jau yra", "A staff member with this e-mail already exists", "Сотрудник с таким e-mail уже есть"
                )
            }
        }
    }

    // MARK: - Text

    /// Trims, checks length and rejects control characters that have no business
    /// in a client's name or a note.
    static func text(
        _ value: String,
        field: String,
        required: Bool = true,
        limit: Int = maxShortText
    ) throws -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            if required { throw ValidationError.emptyField(field) }
            return ""
        }
        guard trimmed.count <= limit else { throw ValidationError.tooLong(field) }
        guard trimmed.rangeOfCharacter(from: forbiddenControlCharacters) == nil else {
            throw ValidationError.unsafeCharacters(field)
        }
        return trimmed
    }

    private static let forbiddenControlCharacters: CharacterSet = {
        var set = CharacterSet.controlCharacters
        set.remove(charactersIn: "\n\t")
        return set
    }()

    // MARK: - Identity

    static func email(_ value: String, required: Bool = true) throws -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.isEmpty {
            if required { throw ValidationError.invalidEmail }
            return ""
        }
        let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2,
              parts[0].count >= 1,
              parts[1].contains("."),
              !parts[1].hasPrefix("."),
              !parts[1].hasSuffix("."),
              trimmed.count <= 254,
              !trimmed.contains(" ") else {
            throw ValidationError.invalidEmail
        }
        return trimmed
    }

    /// Normalises a phone number to E.164. Lithuanian numbers may be typed as
    /// `+370 612 34567`, `8 612 34567` or `612 34567`; foreign numbers are
    /// accepted with their `+` / `00` country prefix.
    static func phone(_ value: String, required: Bool = true) throws -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        var digits = trimmed.filter(\.isNumber)
        if digits.isEmpty {
            if required { throw ValidationError.invalidPhone }
            return ""
        }
        let international = trimmed.hasPrefix("+") || digits.hasPrefix("00")
        if digits.hasPrefix("00") { digits = String(digits.dropFirst(2)) }
        if digits.hasPrefix("370") {
            guard digits.count == 11 else { throw ValidationError.invalidPhone }
            return "+" + digits
        }
        if international {
            guard (8...15).contains(digits.count) else { throw ValidationError.invalidPhone }
            return "+" + digits
        }
        if digits.count == 9, digits.hasPrefix("8") {
            return "+370" + digits.dropFirst()
        }
        if digits.count == 8 {
            return "+370" + digits
        }
        throw ValidationError.invalidPhone
    }

    /// Masks a phone for display in logs and the journal: `+3706 ••• •• 67`.
    static func maskPhone(_ value: String) -> String {
        let digits = value.filter(\.isNumber)
        guard digits.count >= 4 else { return "•••" }
        let head = digits.prefix(4)
        let tail = digits.suffix(2)
        return "+\(head) ••• •• \(tail)"
    }

    /// Masks an address the same way, so an audit entry proves *which* account
    /// was used without reprinting it in full.
    static func maskEmail(_ value: String) -> String {
        let parts = value.split(separator: "@")
        guard parts.count == 2, let name = parts.first, let domain = parts.last else { return "•••" }
        let visible = name.prefix(2)
        return "\(visible)•••@\(domain)"
    }

    // MARK: - Passwords

    static let minPasswordLength = 8

    /// The studio's password policy. Deliberately short and enforceable: long
    /// enough to resist guessing, without rules that push people to a sticky
    /// note on the monitor.
    static func password(_ value: String, email: String = "") throws -> String {
        guard value.count >= minPasswordLength else {
            throw ValidationError.weakPassword(L10n.t(
                "Slaptažodis turi būti ne trumpesnis nei \(minPasswordLength) simbolių", "The password must be at least \(minPasswordLength) characters", "Пароль должен быть не короче \(minPasswordLength) символов"
            ))
        }
        guard value.count <= 128 else {
            throw ValidationError.weakPassword(L10n.t(
                "Slaptažodis per ilgas", "The password is too long", "Пароль слишком длинный"
            ))
        }
        guard value.rangeOfCharacter(from: .decimalDigits) != nil,
              value.rangeOfCharacter(from: .letters) != nil else {
            throw ValidationError.weakPassword(L10n.t(
                "Slaptažodyje turi būti raidžių ir skaitmenų", "The password must contain letters and digits", "Пароль должен содержать буквы и цифры"
            ))
        }
        guard value.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            throw ValidationError.weakPassword(L10n.t(
                "Slaptažodyje negali būti tarpų", "The password must not contain spaces", "Пароль не должен содержать пробелов"
            ))
        }
        let lowered = value.lowercased()
        if !email.isEmpty {
            let handle = email.split(separator: "@").first.map(String.init)?.lowercased() ?? ""
            if !handle.isEmpty, lowered.contains(handle) {
                throw ValidationError.weakPassword(L10n.t(
                    "Slaptažodis negali kartoti el. pašto adreso", "The password must not repeat the e-mail address", "Пароль не должен повторять адрес почты"
                ))
            }
        }
        guard !commonPasswords.contains(lowered) else {
            throw ValidationError.weakPassword(L10n.t(
                "Šis slaptažodis per daug akivaizdus — sugalvokite kitą", "This password is too common — choose another one", "Этот пароль слишком очевидный — придумайте другой"
            ))
        }
        return value
    }

    /// The handful that show up first in every real breach list.
    private static let commonPasswords: Set<String> = [
        "password", "password1", "password123", "qwerty123", "12345678", "123456789",
        "1234567890", "qwertyui", "iloveyou1", "admin123", "parol123", "slaptazodis123", "slaptazodis1", "pateikti123", "пароль123",
        "detailing", "detailing1", "unique123", "welcome1", "letmein1",
    ]

    /// A rough strength readout for the field's progress bar: 0…1.
    static func passwordStrength(_ value: String) -> Double {
        guard !value.isEmpty else { return 0 }
        var score = 0.0
        score += min(Double(value.count) / 16.0, 1.0) * 0.5
        if value.rangeOfCharacter(from: .decimalDigits) != nil { score += 0.15 }
        if value.rangeOfCharacter(from: .lowercaseLetters) != nil { score += 0.1 }
        if value.rangeOfCharacter(from: .uppercaseLetters) != nil { score += 0.1 }
        if value.rangeOfCharacter(from: .punctuationCharacters) != nil
            || value.rangeOfCharacter(from: .symbols) != nil { score += 0.15 }
        if commonPasswords.contains(value.lowercased()) { return 0.1 }
        return min(score, 1.0)
    }

    // MARK: - Money and files

    static func amount(_ value: Int) throws -> Int {
        guard value > 0 else { throw ValidationError.invalidAmount }
        return value
    }

    static func payload(_ data: Data) throws -> Data {
        guard data.count <= maxPayloadBytes else { throw ValidationError.payloadTooLarge }
        return data
    }
}
