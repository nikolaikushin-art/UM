import Foundation

/// Staff side of the client pages (backend/sync/public.ts): publish a photo
/// report or a warranty certificate for an order, sell and redeem gift cards.
/// Same calls as web (lib/publicLinks.ts) and Android (data/PublicLinks.kt).
enum PublicLinks {
    /// Where clients open the pages.
    static let site = "https://umw-web.vercel.app"

    static func reportURL(_ token: String) -> String { "\(site)/r/\(token)" }
    static func certificateURL(_ token: String) -> String { "\(site)/c/\(token)" }
    static func giftURL(_ token: String) -> String { "\(site)/g/\(token)" }
    static func packageURL(_ token: String) -> String { "\(site)/p/\(token)" }
    static var bookingURL: String { "\(site)/book" }
    static var studioURL: String { "\(site)/studio" }

    enum Product: String, CaseIterable, Identifiable {
        case ceramic, ppf, wrap, tint, polish, interior
        var id: String { rawValue }

        var title: String {
            switch self {
            case .ceramic: return L10n.t("Keraminė danga", "Ceramic coating", "Керамическое покрытие")
            case .ppf: return L10n.t("Apsauginė plėvelė (PPF)", "Paint protection film (PPF)", "Защитная плёнка (PPF)")
            case .wrap: return L10n.t("Spalvos keitimo plėvelė", "Colour change wrap", "Плёнка для смены цвета")
            case .tint: return L10n.t("Langų tamsinimas", "Window tint", "Тонировка стёкол")
            case .polish: return L10n.t("Kėbulo poliravimas", "Paint correction", "Полировка кузова")
            case .interior: return L10n.t("Salono apsauga", "Interior protection", "Защита салона")
            }
        }

        var defaultYears: Int {
            switch self {
            case .ceramic, .wrap: return 3
            case .ppf, .tint: return 5
            case .polish, .interior: return 1
            }
        }

        /// A guess from the service name, so the usual case is one tap.
        static func guess(from service: String) -> Product {
            let name = service.lowercased()
            if name.contains("ppf") { return .ppf }
            if name.contains("spalvos keitim") || name.contains("wrap") { return .wrap }
            if name.contains("tamsin") || name.contains("tint") { return .tint }
            if name.contains("kerami") || name.contains("nano") || name.contains("dang") { return .ceramic }
            if name.contains("salon") || name.contains("interjer") { return .interior }
            if name.contains("polirav") { return .polish }
            return .ceramic
        }
    }

    struct Failure: Error {
        let status: Int

        /// A message a person can act on.
        var message: String {
            switch status {
            case 0: return L10n.t("Nėra ryšio su serveriu. Patikrinkite internetą.", "No connection to the server. Check the internet.", "Нет связи с сервером. Проверьте интернет.")
            case 401: return L10n.t("Prisijunkite iš naujo ir bandykite dar kartą.", "Sign in again and retry.", "Войдите заново и повторите.")
            case 403: return L10n.t("Jūsų rolė to daryti neleidžia.", "Your role doesn't allow this.", "Ваша роль этого не позволяет.")
            case 404: return L10n.t("Užsakymas dar nesinchronizuotas. Palaukite kelias sekundes.", "The order hasn't synced yet. Wait a few seconds.", "Заказ ещё не синхронизирован. Подождите пару секунд.")
            case 409: return L10n.t("Nepakanka likučio (kupono sumos ar abonemento vizitų).", "Not enough left (gift card balance or package visits).", "Недостаточно остатка (суммы сертификата или визитов абонемента).")
            case 410: return L10n.t("Kuponas ar abonementas nebegalioja.", "The gift card or package is no longer valid.", "Сертификат или абонемент больше не действует.")
            default: return L10n.t("Nepavyko. Bandykite dar kartą.", "That didn't work. Try again.", "Не получилось. Попробуйте ещё раз.")
            }
        }
    }

    static func available(_ sync: SyncEngine) -> Bool { sync.config?.isValid == true }

    private static func call(_ sync: SyncEngine, path: String, method: String = "GET", body: [String: Any]? = nil) async throws -> Any {
        guard let config = sync.config, config.isValid else { throw Failure(status: 0) }
        let base = config.url.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: base + path) else { throw Failure(status: 0) }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = method
        request.setValue(config.anonKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "apikey")
        request.setValue(config.studioKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "x-studio-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = sync.userToken { request.setValue(token, forHTTPHeaderField: "x-user-token") }
        if let body { request.httpBody = try? JSONSerialization.data(withJSONObject: body) }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw Failure(status: 0)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw Failure(status: status) }
        return (try? JSONSerialization.jsonObject(with: data)) ?? [:]
    }

    static func publishReport(_ sync: SyncEngine, jobID: UUID) async throws -> String {
        let answer = try await call(sync, path: "/public/publish", method: "POST", body: ["kind": "report", "jobId": jobID.uuidString.lowercased()])
        guard let token = (answer as? [String: Any])?["token"] as? String else { throw Failure(status: 500) }
        return reportURL(token)
    }

    static func publishCertificate(_ sync: SyncEngine, jobID: UUID, product: Product, years: Int) async throws -> (url: String, number: String) {
        let answer = try await call(sync, path: "/public/publish", method: "POST", body: [
            "kind": "certificate", "jobId": jobID.uuidString.lowercased(), "product": product.rawValue, "years": years,
        ])
        guard let object = answer as? [String: Any], let token = object["token"] as? String else { throw Failure(status: 500) }
        return (certificateURL(token), object["number"] as? String ?? "")
    }

    struct Gift: Identifiable, Hashable {
        let token: String
        let code: String
        let amount: Int
        let balance: Int
        let recipient: String
        let validUntil: Date?
        var id: String { token }
        var isExpired: Bool { (validUntil ?? .distantFuture) < Date() }
    }

    static func createGift(_ sync: SyncEngine, amount: Int, recipient: String, buyer: String, message: String, months: Int) async throws -> (url: String, code: String) {
        let answer = try await call(sync, path: "/public/gift", method: "POST", body: [
            "amount": amount, "recipient": recipient, "buyer": buyer, "message": message, "months": months,
        ])
        guard let object = answer as? [String: Any], let token = object["token"] as? String else { throw Failure(status: 500) }
        return (giftURL(token), object["code"] as? String ?? "")
    }

    static func redeemGift(_ sync: SyncEngine, code: String, amount: Int) async throws -> Int {
        let answer = try await call(sync, path: "/public/redeem", method: "POST", body: ["code": code.uppercased(), "amount": amount])
        return (answer as? [String: Any])?["balance"] as? Int ?? 0
    }

    struct Package: Identifiable, Hashable {
        let token: String
        let code: String
        let title: String
        let visits: Int
        let remaining: Int
        let client: String
        let validUntil: Date?
        var id: String { token }
        var isExpired: Bool { (validUntil ?? .distantFuture) < Date() }
    }

    static func createPackage(_ sync: SyncEngine, title: String, visits: Int, amount: Int, client: String, months: Int) async throws -> (url: String, code: String) {
        let answer = try await call(sync, path: "/public/package", method: "POST", body: [
            "title": title, "visits": visits, "amount": amount, "client": client, "months": months,
        ])
        guard let object = answer as? [String: Any], let token = object["token"] as? String else { throw Failure(status: 500) }
        return (packageURL(token), object["code"] as? String ?? "")
    }

    /// One visit off a package; returns (title, remaining, visits).
    static func markVisit(_ sync: SyncEngine, code: String) async throws -> (title: String, remaining: Int, visits: Int) {
        let answer = try await call(sync, path: "/public/visit", method: "POST", body: ["code": code.uppercased()])
        let object = answer as? [String: Any] ?? [:]
        return (object["title"] as? String ?? "", object["remaining"] as? Int ?? 0, object["visits"] as? Int ?? 0)
    }

    static func packages(_ sync: SyncEngine) async throws -> [Package] {
        let answer = try await call(sync, path: "/public/links?kind=package")
        return ((answer as? [[String: Any]]) ?? []).compactMap { row in
            guard let token = row["token"] as? String, (row["revoked"] as? Bool) != true,
                  let data = row["data"] as? [String: Any] else { return nil }
            return Package(
                token: token,
                code: data["code"] as? String ?? "",
                title: data["title"] as? String ?? "",
                visits: data["visits"] as? Int ?? 0,
                remaining: data["remaining"] as? Int ?? 0,
                client: data["client"] as? String ?? "",
                validUntil: parseDate(data["validUntil"])
            )
        }
    }

    static func packageMessage(url: String) -> String {
        L10n.t("Jūsų Unique Motorworks abonementas: \(url)", "Your Unique Motorworks package: \(url)", "Ваш абонемент Unique Motorworks: \(url)")
    }

    static func revoke(_ sync: SyncEngine, token: String) async throws {
        _ = try await call(sync, path: "/public/revoke", method: "POST", body: ["token": token])
    }

    private static func parseDate(_ value: Any?) -> Date? {
        guard let text = value as? String else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }

    static func gifts(_ sync: SyncEngine) async throws -> [Gift] {
        let answer = try await call(sync, path: "/public/links?kind=gift")
        return ((answer as? [[String: Any]]) ?? []).compactMap { row in
            guard let token = row["token"] as? String, (row["revoked"] as? Bool) != true,
                  let data = row["data"] as? [String: Any] else { return nil }
            return Gift(
                token: token,
                code: data["code"] as? String ?? "",
                amount: data["amount"] as? Int ?? 0,
                balance: data["balance"] as? Int ?? 0,
                recipient: data["recipient"] as? String ?? "",
                validUntil: parseDate(data["validUntil"])
            )
        }
    }

    /// Links already made for an order (on any device).
    static func existing(_ sync: SyncEngine, jobID: UUID) async -> (report: String?, certificate: (url: String, number: String)?) {
        guard let answer = try? await call(sync, path: "/public/links?ref=\(jobID.uuidString.lowercased())"),
              let rows = answer as? [[String: Any]] else { return (nil, nil) }
        let live = rows.filter { ($0["revoked"] as? Bool) != true }
        let report = live.first { $0["kind"] as? String == "report" }.flatMap { $0["token"] as? String }.map(reportURL)
        let certificate = live.first { $0["kind"] as? String == "certificate" }.flatMap { row -> (String, String)? in
            guard let token = row["token"] as? String else { return nil }
            return (certificateURL(token), (row["data"] as? [String: Any])?["number"] as? String ?? "")
        }
        return (report, certificate.map { (url: $0.0, number: $0.1) })
    }

    /// Online booking settings (opening hours, review link, note, on/off).
    struct BookingSettings: Equatable {
        var enabled = true
        /// Weekday (0 = Sunday) → opening and closing "HH:mm"; no entry = closed.
        var hours: [Int: (String, String)] = [:]
        var reviewUrl = ""
        var bookingNote = ""

        static func == (a: BookingSettings, b: BookingSettings) -> Bool {
            a.enabled == b.enabled && a.reviewUrl == b.reviewUrl && a.bookingNote == b.bookingNote
                && (0...6).allSatisfy { day in
                    a.hours[day]?.0 == b.hours[day]?.0 && a.hours[day]?.1 == b.hours[day]?.1
                }
        }
    }

    static func bookingSettings(_ sync: SyncEngine) async throws -> BookingSettings {
        let object = (try await call(sync, path: "/public/settings")) as? [String: Any] ?? [:]
        var settings = BookingSettings()
        settings.enabled = object["enabled"] as? Bool ?? true
        let hours = object["hours"] as? [String: Any] ?? [:]
        for day in 0...6 {
            if let pair = hours[String(day)] as? [String], pair.count == 2 { settings.hours[day] = (pair[0], pair[1]) }
        }
        let review = object["reviewUrl"] as? String ?? ""
        settings.reviewUrl = review == (object["defaultReviewUrl"] as? String) ? "" : review
        settings.bookingNote = object["bookingNote"] as? String ?? ""
        return settings
    }

    static func saveBookingSettings(_ sync: SyncEngine, _ settings: BookingSettings) async throws {
        var hours: [String: Any] = [:]
        for day in 0...6 {
            if let pair = settings.hours[day] { hours[String(day)] = [pair.0, pair.1] } else { hours[String(day)] = NSNull() }
        }
        _ = try await call(sync, path: "/public/settings", method: "POST", body: [
            "enabled": settings.enabled,
            "hours": hours,
            "reviewUrl": settings.reviewUrl.trimmingCharacters(in: .whitespacesAndNewlines),
            "bookingNote": settings.bookingNote.trimmingCharacters(in: .whitespacesAndNewlines),
        ])
    }

    static func reportMessage(firstName: String, vehicle: String, url: String) -> String {
        L10n.t(
            "Sveiki\(firstName.isEmpty ? "" : ", \(firstName)")! Jūsų \(vehicle) paruoštas. Darbų nuotraukos ir ataskaita: \(url)\nAčiū, kad renkatės Unique Motorworks!",
            "Hello\(firstName.isEmpty ? "" : " \(firstName)")! Your \(vehicle) is ready. Photos and the work report: \(url)\nThank you for choosing Unique Motorworks!",
            "Здравствуйте\(firstName.isEmpty ? "" : ", \(firstName)")! Ваш \(vehicle) готов. Фото и отчёт о работе: \(url)\nСпасибо, что выбрали Unique Motorworks!"
        )
    }

    static func certificateMessage(firstName: String, vehicle: String, url: String) -> String {
        L10n.t(
            "Sveiki\(firstName.isEmpty ? "" : ", \(firstName)")! Jūsų \(vehicle) garantijos sertifikatas: \(url)\nJį galite atsisiųsti PDF formatu.",
            "Hello\(firstName.isEmpty ? "" : " \(firstName)")! The warranty certificate for your \(vehicle): \(url)\nYou can download it as a PDF.",
            "Здравствуйте\(firstName.isEmpty ? "" : ", \(firstName)")! Гарантийный сертификат на ваш \(vehicle): \(url)\nЕго можно скачать в PDF."
        )
    }

    static func giftMessage(url: String) -> String {
        L10n.t("Jūsų Unique Motorworks dovanų kuponas: \(url)", "Your Unique Motorworks gift card: \(url)", "Ваш подарочный сертификат Unique Motorworks: \(url)")
    }

    /// WhatsApp with the text ready; nil when the number can't be dialled.
    static func whatsApp(phone: String, text: String) -> URL? {
        guard let number = PhoneNumber.international(phone) else { return nil }
        let digits = number.filter(\.isNumber)
        let encoded = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+=?"))) ?? ""
        return URL(string: "https://wa.me/\(digits)?text=\(encoded)")
    }
}
