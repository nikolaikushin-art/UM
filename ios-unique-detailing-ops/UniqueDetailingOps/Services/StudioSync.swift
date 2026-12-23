import CryptoKit
import Foundation
import Observation

// Studio sync — keeps every device of the studio (iPhone, iPad, Android,
// browser, desktop) on the same data. Same protocol and wire format as the
// Android and desktop apps; the server side is the Neon Function `backend/sync`.
//
//  - every shared record is a JSON document addressed by (collection, id);
//  - push: records whose fingerprint changed are upserted, records that
//    disappeared locally become tombstones (device clock = last write wins);
//  - pull: everything above the last seen server revision is applied;
//  - a device's first sync pulls before it pushes, so a new device never
//    overwrites the studio with its empty defaults.
//
// Wire format: ISO-8601 dates, lower-case UUIDs, money in cents, photos and
// signatures as data URLs. iOS-only fields travel under `_ios` so a record
// edited on another platform keeps them.

nonisolated struct SyncConfig: Codable, Hashable, Sendable {
    var url: String
    var anonKey: String
    var studioKey: String

    var isValid: Bool {
        let trimmedURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmedURL.hasPrefix("https://") || trimmedURL.hasPrefix("http://"))
            && trimmedURL.count > 10
            && anonKey.trimmingCharacters(in: .whitespacesAndNewlines).count > 20
            && studioKey.trimmingCharacters(in: .whitespacesAndNewlines).count >= 32
    }
}

nonisolated enum SyncPhase: String, Sendable {
    case off, idle, syncing, error, offline

    var title: String {
        switch self {
        case .off: return L10n.t("Neprijungta", "Not connected", "Не подключено")
        case .syncing: return L10n.t("Sinchronizuojama…", "Syncing…", "Синхронизация…")
        case .idle: return L10n.t("Sinchronizuota", "Up to date", "Синхронизировано")
        case .offline: return L10n.t("Nėra ryšio — pakeitimai išsaugoti įrenginyje", "Offline — changes are kept on this device", "Нет связи — изменения сохранены на устройстве")
        case .error: return L10n.t("Sinchronizavimo klaida", "Sync error", "Ошибка синхронизации")
        }
    }
}

/// "UMW1.<base64url json>" — the line a manager sends to a new device.
nonisolated enum Pairing {
    static func encode(_ config: SyncConfig) -> String {
        let payload: [String: String] = [
            "u": config.url.trimmingCharacters(in: .whitespacesAndNewlines),
            "k": config.anonKey.trimmingCharacters(in: .whitespacesAndNewlines),
            "s": config.studioKey.trimmingCharacters(in: .whitespacesAndNewlines),
        ]
        let data = (try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])) ?? Data()
        let base64 = data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "UMW1." + base64
    }

    static func decode(_ code: String) -> SyncConfig? {
        // Tolerates text around the code ("Susieti įrenginį: UMW1.…" pasted
        // from a message): everything from "UMW1." on is the code.
        let compact = code.filter { !$0.isWhitespace }
        guard let start = compact.range(of: "UMW1.") else { return nil }
        let trimmed = String(compact[start.lowerBound...])
        var base64 = String(trimmed.dropFirst(5))
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 { base64 += "=" }
        guard let data = Data(base64Encoded: base64),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: String] else { return nil }
        let config = SyncConfig(url: object["u"] ?? "", anonKey: object["k"] ?? "", studioKey: object["s"] ?? "")
        return config.isValid ? config : nil
    }

    /// 40 random characters from a URL-safe alphabet (~238 bits).
    static func generateStudioKey() -> String {
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789")
        var generator = SystemRandomNumberGenerator()
        return String((0..<40).map { _ in alphabet[Int.random(in: 0..<alphabet.count, using: &generator)] })
    }
}

/// JSON helpers shared by the codec and the engine.
nonisolated enum SyncJSON {
    /// Same date format as `LocalStore`, so an in-memory record and the same
    /// record after a relaunch fingerprint identically.
    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    /// Accepts ISO-8601 with or without fractional seconds (other platforms send milliseconds).
    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            if let date = parseDate(text) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Bad date \(text)")
        }
        return decoder
    }

    static func parseDate(_ text: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: text) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: text)
    }

    static func object<T: Encodable>(_ value: T) -> [String: Any]? {
        guard let data = try? encoder().encode(value) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func decode<T: Decodable>(_ type: T.Type, from object: [String: Any]) -> T? {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return nil }
        return try? decoder().decode(type, from: data)
    }

    static func canonical(_ object: Any) -> Data {
        (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .fragmentsAllowed])) ?? Data()
    }

    static func fingerprint(_ object: Any) -> String {
        SHA256.hash(data: canonical(object)).map { String(format: "%02x", $0) }.joined()
    }

    static func sha256Hex(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static let uuidPattern = try! NSRegularExpression(
        pattern: "^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$"
    )

    /// Swift writes UUIDs in upper case; the wire is lower case everywhere.
    static func lowercasingUUIDs(_ value: Any) -> Any {
        if let dictionary = value as? [String: Any] {
            return dictionary.mapValues { lowercasingUUIDs($0) }
        }
        if let array = value as? [Any] {
            return array.map { lowercasingUUIDs($0) }
        }
        if let text = value as? String, text.count == 36,
           uuidPattern.firstMatch(in: text, range: NSRange(location: 0, length: 36)) != nil {
            return text.lowercased()
        }
        return value
    }
}

/// Converts between this app's local JSON and the shared wire JSON.
nonisolated struct WireCodec: Sendable {
    let store: LocalStore

    // MARK: Value maps for enums that differ between platforms

    private static let auditToWire: [String: String] = [
        "orderCreated": "jobCreated", "orderUpdated": "jobUpdated", "orderStatusChanged": "jobUpdated",
        "orderDeleted": "jobDeleted", "checkIn": "jobCheckedIn", "handover": "jobHandedOver",
        "paymentReceived": "paymentTaken", "staffAdded": "staffCreated", "staffRoleChanged": "staffUpdated",
        "serviceAdded": "priceChanged", "stockChanged": "inventoryUpdated", "vehicleAdded": "clientUpdated",
        "profileUpdated": "settingsChanged", "languageChanged": "settingsChanged", "appLockChanged": "settingsChanged",
        "dataRequestOpened": "settingsChanged", "dataRequestResolved": "settingsChanged",
        "codeRequested": "settingsChanged", "codeConfirmed": "settingsChanged", "dataPurged": "settingsChanged",
        "accountDeleted": "staffDeactivated", "passwordReset": "passwordChanged",
    ]
    private static let auditFromWire: [String: String] = [
        "jobCreated": "orderCreated", "jobUpdated": "orderUpdated", "jobDeleted": "orderDeleted",
        "jobCheckedIn": "checkIn", "jobHandedOver": "handover", "jobReopened": "orderStatusChanged",
        "paymentTaken": "paymentReceived", "staffCreated": "staffAdded", "staffUpdated": "staffRoleChanged",
        "inventoryCreated": "stockChanged", "inventoryUpdated": "stockChanged", "inventoryDeleted": "stockChanged",
        "settingsChanged": "profileUpdated",
    ]
    private static let consentToWire = ["personalData": "dataProcessing", "notifications": "marketing", "analytics": "analytics"]
    private static let requestKindToWire = ["consentWithdrawal": "objection"]
    private static let requestStatusToWire = ["received": "new", "verifying": "inProgress"]

    private static func invert(_ map: [String: String]) -> [String: String] {
        var out: [String: String] = [:]
        for (key, value) in map where out[value] == nil { out[value] = key }
        return out
    }

    // MARK: Photos

    private func dataURL(fileName: String?) -> Any {
        guard let fileName, !fileName.isEmpty,
              let data = try? Data(contentsOf: store.photoURL(fileName: fileName)) else { return NSNull() }
        let isPNG = data.starts(with: [0x89, 0x50])
        return "data:\(isPNG ? "image/png" : "image/jpeg");base64," + data.base64EncodedString()
    }

    private func fileName(fromDataURL value: Any?, name: String, reuse: String?) -> String? {
        if let reuse, FileManager.default.fileExists(atPath: store.photoURL(fileName: reuse).path) { return reuse }
        guard let text = value as? String, text.hasPrefix("data:"), let comma = text.firstIndex(of: ",") else { return nil }
        if FileManager.default.fileExists(atPath: store.photoURL(fileName: name).path) { return name }
        guard let data = Data(base64Encoded: String(text[text.index(after: comma)...]), options: .ignoreUnknownCharacters),
              store.savePhoto(data: data, fileName: name) else { return nil }
        return name
    }

    private static func base64Payload(ofDataURL value: Any?) -> Any {
        guard let text = value as? String, let comma = text.firstIndex(of: ",") else { return NSNull() }
        return String(text[text.index(after: comma)...])
    }

    // MARK: Local → wire

    /// Optional fields Swift omits when nil but every other platform writes as
    /// `null` (web code tests `=== null`, e.g. "is this payment a refund?").
    private static let nullableKeys: [String: [String]] = [
        "jobs": ["completedAt", "clientID", "vehicleID", "checkIn", "handover", "invoice"],
        "leads": ["callbackAt", "convertedJobID"],
        "services": ["repeatMonths"],
        "payments": ["refundOf"],
        "shifts": ["staffID", "end"],
        "audit": ["objectID"],
        "senis": ["dueAt", "closedAt", "jobID", "customerID"],
    ]

    /// iOS bundles the vehicle pictures under longer names than Android / web.
    private static let assetToWire: [String: String] = [
        "bmw_x5_detailing_studio": "bmw", "mercedes_benz_c_class_sedan": "mercedes",
        "audi_q7_detailing_studio": "audi", "porsche_cayenne_detailing_bay": "porsche",
        "toyota_camry_detailing": "toyota",
    ]

    func toWire(collection: String, local: [String: Any]) -> [String: Any] {
        var wire = local
        if let asset = local["assetName"] as? String, let short = Self.assetToWire[asset] {
            wire["assetName"] = short
        }
        for key in Self.nullableKeys[collection] ?? [] where wire[key] == nil {
            wire[key] = NSNull()
        }
        if collection == "jobs", let steps = local["steps"] as? [[String: Any]] {
            wire["steps"] = steps.map { step -> [String: Any] in
                var item = step
                if item["startedAt"] == nil { item["startedAt"] = NSNull() }
                return item
            }
        }
        switch collection {
        case "jobs":
            if let photos = local["photos"] as? [[String: Any]] {
                wire["photos"] = photos.map { photo -> [String: Any] in
                    var item = photo
                    item["data"] = dataURL(fileName: photo["fileName"] as? String)
                    item["date"] = photo["capturedAt"]
                    item.removeValue(forKey: "fileName")
                    item.removeValue(forKey: "capturedAt")
                    return item
                }
            }
            if var checkIn = local["checkIn"] as? [String: Any] {
                if let signature = checkIn["signature"] as? String, !signature.isEmpty {
                    checkIn["signature"] = "data:image/png;base64," + signature
                } else {
                    checkIn["signature"] = NSNull()
                }
                wire["checkIn"] = checkIn
            }
        case "inventory":
            wire["photo"] = dataURL(fileName: local["photoFileName"] as? String)
            wire.removeValue(forKey: "photoFileName")
        case "audit":
            wire["actor"] = local["actorName"] ?? ""
            wire.removeValue(forKey: "actorName")
            if let action = local["action"] as? String { wire["action"] = Self.auditToWire[action] ?? action }
            wire["_ios"] = local
        case "consents":
            wire["email"] = local["accountEmail"] ?? ""
            wire.removeValue(forKey: "accountEmail")
            if let type = local["type"] as? String { wire["type"] = Self.consentToWire[type] ?? type }
            let revoked = local["revokedAt"]
            let isRevoked = revoked != nil && !(revoked is NSNull)
            wire["isGranted"] = !isRevoked
            wire["date"] = isRevoked ? revoked : local["grantedAt"]
            wire.removeValue(forKey: "grantedAt")
            wire.removeValue(forKey: "revokedAt")
            wire["_ios"] = local
        case "dataRequests":
            if let kind = local["kind"] as? String { wire["kind"] = Self.requestKindToWire[kind] ?? kind }
            if let status = local["status"] as? String { wire["status"] = Self.requestStatusToWire[status] ?? status }
            wire["details"] = local["note"] ?? ""
            wire["contact"] = ""
            wire["resolution"] = local["resolvedBy"].map { "\($0)" } ?? ""
            wire["closedAt"] = local["resolvedAt"] ?? NSNull()
            if let created = (local["createdAt"] as? String).flatMap(SyncJSON.parseDate) {
                let due = Calendar.current.date(byAdding: .day, value: DataRequest.responseWindowDays, to: created) ?? created
                wire["dueAt"] = ISO8601DateFormatter().string(from: due)
            }
            for key in ["note", "resolvedAt", "resolvedBy", "createdBy", "subjectID"] { wire.removeValue(forKey: key) }
            wire["_ios"] = local
        case "studioProfile":
            wire = [
                "name": local["displayName"] ?? "",
                "legalName": local["legalName"] ?? "",
                "inn": local["inn"] ?? "",
                "vatCode": local["ogrn"] ?? "",
                "address": local["legalAddress"] ?? "",
                "phone": local["phone"] ?? "",
                "email": local["email"] ?? "",
                "website": local["website"] ?? "",
                "operatorName": local["legalName"] ?? "",
                "_ios": local,
            ]
        default:
            break
        }
        var stamped = SyncJSON.lowercasingUUIDs(wire) as? [String: Any] ?? wire
        if stamped["_ios"] != nil {
            // Fingerprint of the shared part: if another platform edits the
            // record, `_ios` no longer matches and the shared fields win.
            var shared = stamped
            shared.removeValue(forKey: "_ios")
            stamped["_iosPrint"] = SyncJSON.fingerprint(shared)
        }
        return stamped
    }

    // MARK: Wire → local

    func fromWire(collection: String, wire: [String: Any], existing: [String: Any]?) -> [String: Any] {
        var shared = wire
        let iosBase = wire["_ios"] as? [String: Any]
        let iosPrint = wire["_iosPrint"] as? String
        shared.removeValue(forKey: "_ios")
        shared.removeValue(forKey: "_iosPrint")
        // Written by this platform and untouched since: take the exact original.
        if let iosBase, let iosPrint, iosPrint == SyncJSON.fingerprint(shared) {
            return iosBase
        }

        var local = shared
        if let asset = shared["assetName"] as? String, let long = Self.invert(Self.assetToWire)[asset] {
            local["assetName"] = long
        }
        switch collection {
        case "jobs":
            let known = Dictionary(
                ((existing?["photos"] as? [[String: Any]]) ?? []).compactMap { photo -> (String, String)? in
                    guard let id = (photo["id"] as? String)?.lowercased(), let name = photo["fileName"] as? String else { return nil }
                    return (id, name)
                },
                uniquingKeysWith: { first, _ in first }
            )
            if let photos = shared["photos"] as? [[String: Any]] {
                local["photos"] = photos.compactMap { photo -> [String: Any]? in
                    let id = (photo["id"] as? String) ?? UUID().uuidString
                    guard let name = fileName(fromDataURL: photo["data"], name: "\(id.lowercased()).jpg", reuse: known[id.lowercased()]) else { return nil }
                    var item = photo
                    item["fileName"] = name
                    item["capturedAt"] = photo["date"] ?? ISO8601DateFormatter().string(from: Date())
                    item.removeValue(forKey: "data")
                    item.removeValue(forKey: "date")
                    return item
                }
            }
            if var checkIn = shared["checkIn"] as? [String: Any] {
                if let payload = Self.base64Payload(ofDataURL: checkIn["signature"]) as? String {
                    checkIn["signature"] = payload
                } else {
                    checkIn.removeValue(forKey: "signature")
                }
                local["checkIn"] = checkIn
            }
        case "inventory":
            let id = (shared["id"] as? String ?? "item").lowercased()
            local.removeValue(forKey: "photo")
            if let name = fileName(fromDataURL: shared["photo"], name: "inv-\(id).jpg", reuse: existing?["photoFileName"] as? String) {
                local["photoFileName"] = name
            } else {
                local.removeValue(forKey: "photoFileName")
            }
        case "audit":
            local = iosBase ?? [:]
            for (key, value) in shared where key != "actor" && key != "object" { local[key] = value }
            local["actorName"] = shared["actor"] ?? ""
            local["object"] = shared["object"] ?? ""
            if let action = shared["action"] as? String {
                let original = iosBase?["action"] as? String
                local["action"] = original.flatMap { Self.auditToWire[$0] == action || $0 == action ? $0 : nil }
                    ?? Self.auditFromWire[action] ?? action
            }
        case "consents":
            local = iosBase ?? [:]
            for key in ["id", "policyVersion", "source"] { if let value = shared[key] { local[key] = value } }
            local["accountEmail"] = shared["email"] ?? ""
            if let type = shared["type"] as? String { local["type"] = Self.invert(Self.consentToWire)[type] ?? type }
            let granted = (shared["isGranted"] as? Bool) ?? true
            if granted {
                local["grantedAt"] = shared["date"] ?? local["grantedAt"]
                local.removeValue(forKey: "revokedAt")
            } else {
                if local["grantedAt"] == nil { local["grantedAt"] = shared["date"] }
                local["revokedAt"] = shared["date"]
            }
        case "dataRequests":
            local = iosBase ?? [:]
            for key in ["id", "subjectName", "createdAt"] { if let value = shared[key] { local[key] = value } }
            if let kind = shared["kind"] as? String { local["kind"] = Self.invert(Self.requestKindToWire)[kind] ?? kind }
            if let status = shared["status"] as? String {
                let original = iosBase?["status"] as? String
                local["status"] = (original.map { Self.requestStatusToWire[$0] ?? $0 } == status ? original : nil)
                    ?? Self.invert(Self.requestStatusToWire)[status] ?? status
            }
            local["note"] = shared["details"] ?? ""
            if let closed = shared["closedAt"] as? String { local["resolvedAt"] = closed } else { local.removeValue(forKey: "resolvedAt") }
            if let resolution = shared["resolution"] as? String {
                local["resolvedBy"] = resolution
            } else if local["resolvedBy"] == nil {
                local["resolvedBy"] = ""
            }
            if local["createdBy"] == nil { local["createdBy"] = "" }
        case "studioProfile":
            local = iosBase ?? [:]
            local["displayName"] = shared["name"] ?? local["displayName"]
            local["legalName"] = shared["legalName"] ?? ""
            local["inn"] = shared["inn"] ?? ""
            local["ogrn"] = shared["vatCode"] ?? ""
            local["legalAddress"] = shared["address"] ?? ""
            local["phone"] = shared["phone"] ?? ""
            local["email"] = shared["email"] ?? ""
            local["website"] = shared["website"] ?? ""
        default:
            break
        }
        return local
    }
}

/// One synced collection: list local records (local JSON) and apply remote ones (wire JSON).
struct SyncAdapter {
    let collection: String
    let list: () -> [String: [String: Any]]
    let apply: ([(id: String, data: [String: Any]?)]) -> Void
    var toWire: ([String: Any]) -> [String: Any] = { $0 }
}

nonisolated private struct SyncState: Codable {
    var cursor: Int64 = 0
    var initialised = false
    /// Fingerprint of each record's local JSON as last agreed with the server.
    var local: [String: String] = [:]
    /// Fingerprint of each record's wire JSON as last sent / received.
    var wire: [String: String] = [:]
}

extension Notification.Name {
    /// Posted by `LocalStore` / `CredentialStore` whenever shared data is saved.
    nonisolated static let studioDataSaved = Notification.Name("studioDataSaved")
}

@Observable
final class SyncEngine {
    private(set) var phase: SyncPhase = .off
    private(set) var lastSyncAt: Date?
    private(set) var lastError: String?
    private(set) var config: SyncConfig?

    private let secureStore: SecureStore
    private let store: LocalStore
    private var adapters: [SyncAdapter] = []
    private var state = SyncState()
    private var isRunning = false
    private var runAgain = false
    private var loop: Task<Void, Never>?
    private var pushTask: Task<Void, Never>?
    private var observer: NSObjectProtocol?

    private static let deviceKey = "syncDevice"
    private static let ignoredKeys: Set<String> = ["notifications", "sessions", "settings", "syncState", "account", "currentSession"]

    init(store: LocalStore, secureStore: SecureStore) {
        self.store = store
        self.secureStore = secureStore
        config = secureStore.load(SyncConfig.self, key: "syncConfig").flatMap { $0.isValid ? $0 : nil }
        state = store.load(SyncState.self, key: "syncState") ?? SyncState()
    }

    var deviceID: String {
        if let id = store.load(String.self, key: Self.deviceKey) { return id }
        let id = UUID().uuidString.lowercased()
        store.save(id, key: Self.deviceKey)
        return id
    }

    func register(_ list: [SyncAdapter]) {
        adapters = list
    }

    func configure(_ next: SyncConfig?) {
        config = next
        if let next {
            secureStore.save(next, key: "syncConfig")
        } else {
            secureStore.delete(key: "syncConfig")
        }
        state = SyncState()
        saveState()
    }

    /// Starts the background loop: pull every few seconds, push soon after edits.
    func start(interval: Duration = .seconds(5)) {
        loop?.cancel()
        if observer == nil {
            observer = NotificationCenter.default.addObserver(forName: .studioDataSaved, object: nil, queue: .main) { [weak self] note in
                let key = note.object as? String ?? ""
                MainActor.assumeIsolated {
                    guard let self, !Self.ignoredKeys.contains(key) else { return }
                    self.schedulePush()
                }
            }
        }
        guard config != nil else {
            phase = .off
            return
        }
        phase = .idle
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.sync()
                try? await Task.sleep(for: interval)
            }
        }
    }

    func stop() {
        loop?.cancel()
        pushTask?.cancel()
        loop = nil
    }

    /// Called after any local edit: syncs shortly, coalescing bursts of edits.
    func schedulePush() {
        guard config != nil else { return }
        pushTask?.cancel()
        pushTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            await self?.sync()
        }
    }

    private func saveState() {
        store.save(state, key: "syncState")
    }

    // MARK: - Server session (role checks on the server)

    /// The signed-in person's server token (POST /auth/session). With it the
    /// server applies that person's role to what this device may read and
    /// write. Without it (offline sign-in, older server) sync works as before.
    nonisolated struct UserSession: Codable, Sendable {
        let token: String
        let staffId: String
        let expiresAt: String
    }

    nonisolated static let userSessionKey = "syncUserSession"

    var userToken: String? {
        guard let session = secureStore.load(UserSession.self, key: Self.userSessionKey),
              let expiry = Self.parseDate(session.expiresAt),
              expiry > Date() else { return nil }
        return session.token
    }

    nonisolated private static func parseDate(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }

    func clearUserSession() {
        secureStore.delete(key: Self.userSessionKey)
    }

    /// The server needs this person to sign in again (strict mode, token
    /// expired or revoked). The app asks for the password once; nothing local
    /// is lost meanwhile.
    var needsServerSignIn = false

    /// Renews the token when fewer than 10 days are left, so a person using
    /// the app every week never has to sign in again.
    private func renewSessionIfNeeded(_ config: SyncConfig) async {
        guard let session = secureStore.load(UserSession.self, key: Self.userSessionKey),
              let expiry = Self.parseDate(session.expiresAt),
              expiry > Date(),
              expiry.timeIntervalSinceNow < 10 * 86_400 else { return }
        let base = config.url.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: base + "/auth/refresh") else { return }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue(config.anonKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "apikey")
        request.setValue(config.studioKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "x-studio-key")
        request.setValue(session.token, forHTTPHeaderField: "x-user-token")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let fresh = try? JSONDecoder().decode(UserSession.self, from: data) else { return }
        secureStore.save(fresh, key: Self.userSessionKey)
    }

    /// Signs the person in on the server in the background; never throws.
    func signInOnServer(email: String, password: String) async {
        guard let config, config.isValid else { return }
        let base = config.url.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: base + "/auth/session"),
              let body = try? JSONSerialization.data(withJSONObject: ["email": email, "password": password]) else { return }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue(config.anonKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "apikey")
        request.setValue(config.studioKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "x-studio-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let session = try? JSONDecoder().decode(UserSession.self, from: data) else { return }
        let previous = secureStore.load(UserSession.self, key: Self.userSessionKey)
        secureStore.save(session, key: Self.userSessionKey)
        needsServerSignIn = false
        // Another person on this device (a shared zone iPad): read everything
        // again with their rights, so nothing their role may see is missing.
        if let previous, previous.staffId != session.staffId {
            state.cursor = 0
            saveState()
        }
        await sync()
    }

    /// One full round. Safe to call any time; concurrent calls are merged.
    func sync() async {
        guard let config else {
            phase = .off
            return
        }
        guard !adapters.isEmpty else { return }
        if isRunning {
            runAgain = true
            return
        }
        isRunning = true
        phase = .syncing
        await renewSessionIfNeeded(config)
        defer {
            isRunning = false
            if runAgain {
                runAgain = false
                schedulePush()
            }
        }
        do {
            let studio = SyncJSON.sha256Hex(config.studioKey.trimmingCharacters(in: .whitespacesAndNewlines))
            if !state.initialised {
                try await pull(config, studio: studio)
                state.initialised = true
                saveState()
                try await push(config, studio: studio)
            } else {
                try await push(config, studio: studio)
                try await pull(config, studio: studio)
            }
            phase = .idle
            lastSyncAt = Date()
            lastError = nil
        } catch let error as URLError {
            phase = .offline
            lastError = error.localizedDescription
        } catch {
            phase = .error
            lastError = error.localizedDescription
        }
    }

    private struct SyncFailure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private func request(_ config: SyncConfig, method: String, query: String, body: Data?) async throws -> Data {
        let base = config.url.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: base + "/rest/v1/sync_records" + query) else {
            throw SyncFailure(message: "Bad server URL")
        }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = method
        let key = config.anonKey.trimmingCharacters(in: .whitespacesAndNewlines)
        request.setValue(key, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue(config.studioKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "x-studio-key")
        if let token = userToken { request.setValue(token, forHTTPHeaderField: "x-user-token") }
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
            request.httpBody = body
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        // The person's token no longer works (left, deactivated, expired).
        if (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "x-user-session") == "invalid" { clearUserSession() }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let text = String(data: data.prefix(200), encoding: .utf8) ?? ""
            if status == 401, text.contains("sign in again") { needsServerSignIn = true }
            throw SyncFailure(message: "Sync \(method) \(status): \(text)")
        }
        return data
    }

    private func push(_ config: SyncConfig, studio: String) async throws {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let device = deviceID
        var rows: [[String: Any]] = []
        var accepted: [(SyncState) -> SyncState] = []

        for adapter in adapters {
            let records = adapter.list()
            let prefix = "\(adapter.collection)/"
            for (id, record) in records {
                let key = prefix + id
                let print = SyncJSON.fingerprint(record)
                if state.local[key] == print { continue }
                let data = adapter.toWire(record)
                let wirePrint = SyncJSON.fingerprint(data)
                rows.append(["studio": studio, "collection": adapter.collection, "id": id, "data": data,
                             "deleted": false, "client_ts": now, "device": device])
                accepted.append { state in
                    var next = state
                    next.local[key] = print
                    next.wire[key] = wirePrint
                    return next
                }
            }
            for key in state.local.keys where key.hasPrefix(prefix) {
                let id = String(key.dropFirst(prefix.count))
                if records[id] != nil { continue }
                rows.append(["studio": studio, "collection": adapter.collection, "id": id, "data": NSNull(),
                             "deleted": true, "client_ts": now, "device": device])
                accepted.append { state in
                    var next = state
                    next.local.removeValue(forKey: key)
                    next.wire.removeValue(forKey: key)
                    return next
                }
            }
        }
        guard !rows.isEmpty else { return }

        var batch: [[String: Any]] = []
        var batchDone: [(SyncState) -> SyncState] = []
        var size = 0
        func flush() async throws {
            guard !batch.isEmpty else { return }
            let body = try JSONSerialization.data(withJSONObject: batch)
            _ = try await request(config, method: "POST", query: "?on_conflict=studio,collection,id", body: body)
            for done in batchDone { state = done(state) }
            saveState()
            batch = []
            batchDone = []
            size = 0
        }
        for (index, row) in rows.enumerated() {
            let length = (try? JSONSerialization.data(withJSONObject: row).count) ?? 0
            if !batch.isEmpty && size + length > 900_000 { try await flush() }
            batch.append(row)
            batchDone.append(accepted[index])
            size += length
        }
        try await flush()
    }

    private func pull(_ config: SyncConfig, studio: String) async throws {
        var from = max(0, state.cursor - 200)
        let byCollection = Dictionary(adapters.map { ($0.collection, $0) }, uniquingKeysWith: { first, _ in first })
        while true {
            let query = "?select=collection,id,data,deleted,client_ts,rev&studio=eq.\(studio)&rev=gt.\(from)&order=rev.asc&limit=500"
            let data = try await request(config, method: "GET", query: query, body: nil)
            guard let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]], !rows.isEmpty else { break }

            var grouped: [String: [(id: String, data: [String: Any]?)]] = [:]
            var order: [String] = []
            for row in rows {
                guard let collection = row["collection"] as? String, let id = row["id"] as? String,
                      byCollection[collection] != nil else { continue }
                let deleted = row["deleted"] as? Bool ?? false
                let payload = deleted ? nil : row["data"] as? [String: Any]
                let key = "\(collection)/\(id)"
                // Our own echo, or a version we already hold: skip.
                if let payload, state.wire[key] == SyncJSON.fingerprint(payload) { continue }
                if grouped[collection] == nil { order.append(collection) }
                grouped[collection, default: []].append((id: id, data: payload))
            }
            for collection in order {
                guard let adapter = byCollection[collection], let changes = grouped[collection] else { continue }
                adapter.apply(changes)
                let current = adapter.list()
                for change in changes {
                    let key = "\(collection)/\(change.id)"
                    if let payload = change.data, let record = current[change.id] {
                        state.local[key] = SyncJSON.fingerprint(record)
                        state.wire[key] = SyncJSON.fingerprint(payload)
                    } else {
                        state.local.removeValue(forKey: key)
                        state.wire.removeValue(forKey: key)
                    }
                }
            }
            let last = (rows.last?["rev"] as? NSNumber)?.int64Value ?? from
            state.cursor = max(state.cursor, last)
            from = last
            saveState()
            if rows.count < 500 { break }
        }
    }
}

