import Foundation
import Security

/// Keychain-backed storage for anything that must never sit in a plain file:
/// the session token and the signed-in account. Items are bound to this device
/// and unavailable until the device has been unlocked at least once.
nonisolated struct SecureStore: Sendable {
    static let shared = SecureStore()

    /// An isolated keychain scope, so tests never read or overwrite the real session.
    static func ephemeral() -> SecureStore {
        SecureStore(service: "ru.uniquedetailing.ops.session.test.\(UUID().uuidString)")
    }

    private let service: String

    init(service: String = "ru.uniquedetailing.ops.session") {
        self.service = service
    }

    func saveData(_ data: Data, key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
        SecItemDelete(query as CFDictionary)

        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let status = SecItemAdd(attributes as CFDictionary, nil)
        if status != errSecSuccess {
            print("SecureStore save failed for \(key): OSStatus \(status)")
        }
    }

    func loadData(key: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess else { return nil }
        return item as? Data
    }

    func delete(key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
        SecItemDelete(query as CFDictionary)
    }

    func save<T: Encodable>(_ value: T, key: String) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(value) else { return }
        saveData(data, key: key)
    }

    func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = loadData(key: key) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(T.self, from: data)
    }
}
