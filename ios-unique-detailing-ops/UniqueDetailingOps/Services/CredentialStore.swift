import Foundation

/// Keychain-backed directory of password credentials, keyed by e-mail.
///
/// Credentials never touch the JSON store: they live in the Keychain, bound to
/// this device, unavailable until it has been unlocked once. Nothing here ever
/// returns or logs a password — only a yes or a no.
nonisolated struct CredentialStore: Sendable {
    private static let key = "credentials"

    private let secureStore: SecureStore

    init(secureStore: SecureStore) {
        self.secureStore = secureStore
    }

    private var all: [PasswordCredential] {
        secureStore.load([PasswordCredential].self, key: Self.key) ?? []
    }

    private func persist(_ credentials: [PasswordCredential]) {
        secureStore.save(credentials, key: Self.key)
        NotificationCenter.default.post(name: .studioDataSaved, object: Self.key)
    }

    // MARK: Studio sync
    //
    // Only salted PBKDF2 hashes travel — never a password. Same record shape on
    // every platform, so a person signs in with one password on any device.

    /// Wire records keyed by e-mail.
    func exportWire() -> [String: [String: Any]] {
        var out: [String: [String: Any]] = [:]
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        for credential in all {
            out[credential.email] = [
                "email": credential.email,
                "algorithm": "pbkdf2-sha256",
                "iterations": credential.iterations,
                "salt": credential.salt.base64EncodedString(),
                "hash": credential.hash.base64EncodedString(),
                "mustChangePassword": credential.mustChangePassword,
                "updatedAt": formatter.string(from: credential.updatedAt),
            ]
        }
        return out
    }

    /// Applies records from other devices; nil data removes the address.
    func importWire(_ changes: [(id: String, data: [String: Any]?)]) {
        var credentials = all
        for change in changes {
            let address = change.id.lowercased()
            credentials.removeAll { $0.email == address }
            guard let data = change.data,
                  (data["algorithm"] as? String ?? "pbkdf2-sha256") == "pbkdf2-sha256",
                  let salt = (data["salt"] as? String).flatMap({ Data(base64Encoded: $0) }),
                  let hash = (data["hash"] as? String).flatMap({ Data(base64Encoded: $0) }),
                  let iterations = (data["iterations"] as? NSNumber)?.intValue, iterations > 0 else { continue }
            credentials.append(PasswordCredential(
                email: address,
                salt: salt,
                hash: hash,
                iterations: iterations,
                mustChangePassword: data["mustChangePassword"] as? Bool ?? false,
                updatedAt: (data["updatedAt"] as? String).flatMap(SyncJSON.parseDate) ?? Date()
            ))
        }
        persist(credentials)
    }

    var isEmpty: Bool { all.isEmpty }

    func credential(for email: String) -> PasswordCredential? {
        all.first { $0.email == email.lowercased() }
    }

    /// Creates or replaces the credential for an address.
    @discardableResult
    func set(email: String, password: String, mustChange: Bool = false) -> Bool {
        let address = email.lowercased()
        guard let credential = PasswordCredential.make(
            email: address,
            password: password,
            mustChange: mustChange
        ) else { return false }

        var credentials = all
        credentials.removeAll { $0.email == address }
        credentials.append(credential)
        persist(credentials)
        return true
    }

    /// Verifies a password. Returns nil when the address is unknown, so the
    /// caller can answer with one indistinguishable error either way.
    func verify(email: String, password: String) -> PasswordCredential? {
        guard let credential = credential(for: email) else { return nil }
        return credential.verify(password) ? credential : nil
    }

    func clearMustChange(email: String) {
        let address = email.lowercased()
        var credentials = all
        guard let index = credentials.firstIndex(where: { $0.email == address }) else { return }
        credentials[index].mustChangePassword = false
        credentials[index].updatedAt = Date()
        persist(credentials)
    }

    func remove(email: String) {
        let address = email.lowercased()
        var credentials = all
        credentials.removeAll { $0.email == address }
        persist(credentials)
    }

    func removeAll() {
        secureStore.delete(key: Self.key)
    }
}
