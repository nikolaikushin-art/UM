import Foundation
import Security

/// Keychain-backed storage for anything that must never sit in a plain file:
/// the session token and the signed-in account. Items are bound to this device
/// and unavailable until the device has been unlocked at least once.
nonisolated struct SecureStore: Sendable {
    static let shared = SecureStore()

    /// An isolated, in-memory store for tests and previews: it never touches the
    /// real session, and it works where the keychain is unavailable (unsigned
    /// simulator test runs in CI fail every keychain write with -34018).
    static func ephemeral() -> SecureStore {
        SecureStore(service: "ru.uniquedetailing.ops.session.test.\(UUID().uuidString)", memory: MemoryBox())
    }

    /// Thread-safe dictionary used by `ephemeral()` instead of the keychain.
    nonisolated final class MemoryBox: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [String: Data] = [:]
        func get(_ key: String) -> Data? { lock.lock(); defer { lock.unlock() }; return values[key] }
        func set(_ key: String, _ data: Data?) { lock.lock(); defer { lock.unlock() }; values[key] = data }
    }

    private let service: String
    private let memory: MemoryBox?

    init(service: String = "ru.uniquedetailing.ops.session", memory: MemoryBox? = nil) {
        self.service = service
        self.memory = memory
    }

    func saveData(_ data: Data, key: String) {
        if let memory { memory.set(key, data); return }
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
        if let memory { return memory.get(key) }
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
        if let memory { memory.set(key, nil); return }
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
