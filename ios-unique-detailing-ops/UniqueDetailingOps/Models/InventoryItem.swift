import Foundation

nonisolated enum InventoryCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case chemicals
    case polish
    case consumables
    case equipment

    nonisolated var id: String { rawValue }

    nonisolated var title: String {
        switch self {
        case .chemicals: return L10n.t("Chemija", "Chemicals", "Химия")
        case .polish: return L10n.t("Poliravimo pastos", "Polishes", "Полироли")
        case .consumables: return L10n.t("Eksploatacinės medžiagos", "Consumables", "Расходники")
        case .equipment: return L10n.t("Įranga", "Equipment", "Инвентарь")
        }
    }
}

/// A stock position in the studio warehouse.
nonisolated struct InventoryItem: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var subtitle: String
    var category: InventoryCategory
    var unit: String
    var quantity: Double
    var capacity: Double
    /// Below this level the item is flagged as running out.
    var lowThreshold: Double
    var pricePerUnit: Int
    /// Product photo, stored as a file name inside the protected photos folder.
    /// Optional so warehouses saved before photos existed still decode.
    var photoFileName: String? = nil
    /// Who the studio buys it from, and where the order e-mail goes.
    /// Optional so warehouses saved before suppliers existed still decode.
    var supplier: String? = nil
    var supplierEmail: String? = nil

    var hasPhoto: Bool { photoFileName != nil }

    var fillRatio: Double {
        guard capacity > 0 else { return 0 }
        return min(1, max(0, quantity / capacity))
    }

    var isLow: Bool { quantity <= lowThreshold }

    var quantityText: String {
        let rounded = quantity.rounded()
        if abs(quantity - rounded) < 0.01 {
            return "\(Int(rounded)) \(unit)"
        }
        return String(format: "%.1f %@", quantity, unit)
    }
}

/// A single movement of stock, kept as an auditable warehouse history.
nonisolated struct StockMovement: Identifiable, Codable, Hashable, Sendable {
    nonisolated enum Kind: String, Codable, Sendable {
        case issued
        case received

        nonisolated var title: String {
            switch self {
            case .issued: return L10n.t("Nurašymas", "Write-off", "Списание")
            case .received: return L10n.t("Gavimas", "Receipt", "Поступление")
            }
        }
    }

    var id: UUID = UUID()
    var itemName: String
    var kind: Kind
    var quantity: Double
    var unit: String
    var reason: String
    var date: Date = Date()
}


/// One prepared order per supplier for everything running low. Nothing is sent
/// behind the user's back: the manager reviews and sends it from their mail app.
nonisolated struct SupplierOrder: Identifiable, Sendable {
    struct Line: Sendable, Hashable {
        let name: String
        let amount: Double
        let unit: String
    }

    let supplier: String
    let email: String
    let lines: [Line]
    let subject: String
    let body: String
    var id: String { supplier + "\u{0}" + email }

    /// nil when the supplier has no valid e-mail — the text can still be copied.
    var mailtoURL: URL? {
        guard email.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, options: .regularExpression) != nil else { return nil }
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = email
        components.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: body)]
        return components.url
    }

    static func prepare(for items: [InventoryItem], studioName: String, phone: String) -> [SupplierOrder] {
        var order: [String] = []
        var groups: [String: [InventoryItem]] = [:]
        for item in items {
            let key = (item.supplier ?? "").trimmingCharacters(in: .whitespaces) + "\u{0}" + (item.supplierEmail ?? "").trimmingCharacters(in: .whitespaces).lowercased()
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(item)
        }
        return order.map { key in
            let parts = key.components(separatedBy: "\u{0}")
            let supplier = parts.first ?? ""
            let email = parts.count > 1 ? parts[1] : ""
            let lines = (groups[key] ?? []).map { item in
                let amount = (max(item.capacity - item.quantity, 0) * 100).rounded() / 100
                return Line(name: item.name, amount: amount > 0 ? amount : 1, unit: item.unit)
            }
            let subject = "Užsakymas — \(studioName)"
            var body = "Laba diena,\n\nnorėtume užsakyti:\n"
            for line in lines {
                body += "• \(line.name) — \(Formatters.decimal(line.amount)) \(line.unit)\n"
            }
            body += "\nAčiū,\n\(studioName)\n\(phone)"
            return SupplierOrder(
                supplier: supplier.isEmpty ? L10n.t("Tiekėjas nenurodytas", "No supplier set", "Поставщик не указан") : supplier,
                email: email,
                lines: lines,
                subject: subject,
                body: body
            )
        }
    }
}
