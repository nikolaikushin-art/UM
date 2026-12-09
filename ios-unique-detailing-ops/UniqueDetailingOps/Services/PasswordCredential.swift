import CommonCrypto
import Foundation

/// A stored password, derived with PBKDF2-HMAC-SHA256 and a per-account random
/// salt. The password itself is never written anywhere — not to disk, not to
/// the journal, not to a log line.
///
/// The iteration count travels with the record, so it can be raised later
/// without invalidating passwords that already exist. When the studio's own API
/// arrives, verification moves to the server and this type becomes the offline
/// fallback only.
nonisolated struct PasswordCredential: Codable, Sendable, Hashable {
    let email: String
    let salt: Data
    let hash: Data
    let iterations: Int
    /// Set when a manager issued the password: the person must replace it with
    /// one only they know before they can work.
    var mustChangePassword: Bool
    var updatedAt: Date

    /// Deliberately expensive. A stolen device must not yield a password list.
    static let defaultIterations = 120_000
    private static let saltByteCount = 16
    private static let keyByteCount = 32

    static func make(email: String, password: String, mustChange: Bool = false) -> PasswordCredential? {
        var salt = Data(count: saltByteCount)
        let generated = salt.withUnsafeMutableBytes { buffer -> Int32 in
            guard let base = buffer.baseAddress else { return errSecParam }
            return SecRandomCopyBytes(kSecRandomDefault, saltByteCount, base)
        }
        guard generated == errSecSuccess else { return nil }

        guard let derived = derive(
            password: password,
            salt: [UInt8](salt),
            iterations: defaultIterations
        ) else { return nil }

        return PasswordCredential(
            email: email,
            salt: salt,
            hash: Data(derived),
            iterations: defaultIterations,
            mustChangePassword: mustChange,
            updatedAt: Date()
        )
    }

    /// Verifies a candidate in constant time — a wrong password never reveals
    /// how close it was by how quickly it failed.
    func verify(_ password: String) -> Bool {
        guard let derived = Self.derive(
            password: password,
            salt: [UInt8](salt),
            iterations: iterations
        ) else { return false }
        return Self.constantTimeEquals(derived, [UInt8](hash))
    }

    private static func derive(password: String, salt: [UInt8], iterations: Int) -> [UInt8]? {
        // Normalised so the same typed password matches on every keyboard.
        let passwordBytes = Array(password.precomposedStringWithCanonicalMapping.utf8)
        guard !passwordBytes.isEmpty, !salt.isEmpty, iterations > 0 else { return nil }

        var derived = [UInt8](repeating: 0, count: keyByteCount)
        let status: Int32 = derived.withUnsafeMutableBufferPointer { out in
            passwordBytes.withUnsafeBufferPointer { pw in
                salt.withUnsafeBufferPointer { saltBuffer in
                    guard let passwordBase = pw.baseAddress,
                          let saltBase = saltBuffer.baseAddress,
                          let outBase = out.baseAddress else {
                        return Int32(kCCParamError)
                    }
                    return CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        UnsafeRawPointer(passwordBase).assumingMemoryBound(to: CChar.self),
                        pw.count,
                        saltBase,
                        saltBuffer.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        UInt32(iterations),
                        outBase,
                        out.count
                    )
                }
            }
        }
        guard status == Int32(kCCSuccess) else { return nil }
        return derived
    }

    private static func constantTimeEquals(_ lhs: [UInt8], _ rhs: [UInt8]) -> Bool {
        guard lhs.count == rhs.count else { return false }
        var difference: UInt8 = 0
        for index in lhs.indices {
            difference |= lhs[index] ^ rhs[index]
        }
        return difference == 0
    }
}
