import Foundation

/// Kept for the data format; the app never shows stock or generated car
/// pictures — only the customer's own check-in photos.
nonisolated func vehicleAsset(for model: String) -> String { "" }

/// The studio's own identity and legal requisites.
///
/// These are facts only the studio owner knows, so they are entered in the app
/// rather than compiled into it: the invoice header, the act and the privacy
/// documents all read from here. Nothing in this type is a secret — provider
/// API keys deliberately have no home in the app at all.
nonisolated struct StudioProfile: Codable, Hashable, Sendable {
    /// Trading name shown on documents and in the app.
    var displayName: String = "Unique Motorworks"
    /// One line under the name on printed documents.
    var tagline: String = "Tavo automobilio estetikos centras · Klaipėda"
    /// Legal entity, e.g. «UAB „Unique Motorworks“» or «IV Vardenis Pavardenis».
    var legalName: String = "UAB „Estetika automobiliui“"
    /// Lithuanian company code (įmonės kodas). Key name kept for stored data.
    var inn: String = "305094323"
    /// VAT payer code (PVM mokėtojo kodas, e.g. LT100012345678).
    var ogrn: String = ""
    var legalAddress: String = "Priestočio g. 9, LT-92228 Klaipėda"
    /// Studio phone printed on invoices.
    var phone: String = "+370 616 72999"
    /// Support address — also the contact for data-subject requests.
    var email: String = "labas@uniquemotorworks.lt"
    var website: String = "uniquemotorworks.lt"

    /// Tolerant decoding: profiles written by older builds lack the new keys.
    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName) ?? "Unique Motorworks"
        tagline = try container.decodeIfPresent(String.self, forKey: .tagline)
            ?? "Tavo automobilio estetikos centras · Klaipėda"
        legalName = try container.decodeIfPresent(String.self, forKey: .legalName) ?? "UAB „Estetika automobiliui“"
        inn = try container.decodeIfPresent(String.self, forKey: .inn) ?? "305094323"
        ogrn = try container.decodeIfPresent(String.self, forKey: .ogrn) ?? ""
        legalAddress = try container.decodeIfPresent(String.self, forKey: .legalAddress) ?? "Priestočio g. 9, LT-92228 Klaipėda"
        phone = try container.decodeIfPresent(String.self, forKey: .phone) ?? "+370 616 72999"
        email = try container.decodeIfPresent(String.self, forKey: .email) ?? "labas@uniquemotorworks.lt"
        website = try container.decodeIfPresent(String.self, forKey: .website) ?? "uniquemotorworks.lt"
    }

    nonisolated init(
        displayName: String = "Unique Motorworks",
        tagline: String = "Tavo automobilio estetikos centras · Klaipėda",
        legalName: String = "UAB „Estetika automobiliui“",
        inn: String = "305094323",
        ogrn: String = "",
        legalAddress: String = "Priestočio g. 9, LT-92228 Klaipėda",
        phone: String = "+370 616 72999",
        email: String = "labas@uniquemotorworks.lt",
        website: String = "uniquemotorworks.lt"
    ) {
        self.displayName = displayName
        self.tagline = tagline
        self.legalName = legalName
        self.inn = inn
        self.ogrn = ogrn
        self.legalAddress = legalAddress
        self.phone = phone
        self.email = email
        self.website = website
    }

    /// Requisites block for the bottom of a document, built from whatever is
    /// actually filled in. An empty profile produces an empty line rather than
    /// a row of dashes — a document never prints a placeholder.
    var documentRequisites: String {
        var parts: [String] = []
        if !legalName.isEmpty { parts.append(legalName) }
        if !inn.isEmpty { parts.append(L10n.t("Įmonės kodas \(inn)", "Company code \(inn)", "Код предприятия \(inn)")) }
        if !ogrn.isEmpty { parts.append(L10n.t("PVM kodas \(ogrn)", "VAT code \(ogrn)", "Код НДС \(ogrn)")) }
        if !legalAddress.isEmpty { parts.append(legalAddress) }
        return parts.joined(separator: " · ")
    }

    /// Contact line for a document: phone, mail, site — whatever exists.
    var documentContacts: String {
        var parts: [String] = []
        if !phone.isEmpty { parts.append(phone) }
        if !email.isEmpty { parts.append(email) }
        if !website.isEmpty { parts.append(website) }
        return parts.joined(separator: " · ")
    }

    /// What the App Store submission and the data-protection documents still
    /// need. Drives an honest checklist instead of a green tick by default.
    var missingForRelease: [String] {
        var missing: [String] = []
        if legalName.isEmpty { missing.append(L10n.t("Juridinis asmuo", "Legal entity or sole trader", "Юридическое лицо")) }
        if inn.isEmpty { missing.append(L10n.t("Įmonės kodas", "Company code", "Код предприятия")) }
        if legalAddress.isEmpty { missing.append(L10n.t("Juridinis adresas", "Legal address", "Юридический адрес")) }
        if email.isEmpty { missing.append(L10n.t("Pagalbos el. paštas", "Support email", "Почта поддержки")) }
        if phone.isEmpty { missing.append(L10n.t("Studijos telefonas", "Studio phone", "Телефон студии")) }
        return missing
    }

    var isReleaseReady: Bool { missingForRelease.isEmpty }
}
