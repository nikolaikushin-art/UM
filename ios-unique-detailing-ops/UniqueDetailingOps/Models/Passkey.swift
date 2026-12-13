import Foundation

/// A passkey's public half, synced as the `passkeys` collection (same record on
/// web and iOS: a passkey made on the iPhone also signs in on the web app).
/// See web src/lib/passkeys.ts for the model.
nonisolated struct PasskeyRecord: Identifiable, Codable, Hashable, Sendable {
    /// Credential id, base64url.
    var id: String
    var email: String
    /// P-256 public key coordinates, base64url.
    var x: String
    var y: String
    /// COSE algorithm: -7 = ES256.
    var alg: Int = -7
    var deviceName: String
    var createdAt: Date = Date()
    var lastUsedAt: Date?
}

nonisolated enum Passkeys {
    static let relyingParty = "umw-web.vercel.app"

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    static func fromBase64URL(_ text: String) -> Data? {
        var base = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while base.count % 4 != 0 { base += "=" }
        return Data(base64Encoded: base)
    }

    /// The P-256 coordinates of the credential in a WebAuthn attestation object
    /// (CBOR: { fmt, attStmt, authData }; authData holds the COSE key).
    static func publicKey(fromAttestation attestation: Data) -> (x: Data, y: Data)? {
        guard case .map(let top)? = try? CBOR.decode(attestation),
              case .bytes(let authData)? = top[.text("authData")] else { return nil }
        let bytes = [UInt8](authData)
        guard bytes.count > 55, bytes[32] & 0x40 != 0 else { return nil } // AT flag: attested credential data
        let idLength = Int(bytes[53]) << 8 | Int(bytes[54])
        let start = 55 + idLength
        guard bytes.count > start, case .map(let cose)? = try? CBOR.decode(Data(bytes[start...])) else { return nil }
        // kty 2 (EC2), alg -7 (ES256), crv 1 (P-256)
        guard cose[.int(1)] == .int(2), cose[.int(3)] == .int(-7),
              case .bytes(let x)? = cose[.int(-2)], case .bytes(let y)? = cose[.int(-3)],
              x.count == 32, y.count == 32 else { return nil }
        return (x, y)
    }
}

/// The small CBOR subset WebAuthn uses (major types 0–5, definite lengths).
nonisolated enum CBOR: Hashable, Sendable {
    case int(Int)
    case bytes(Data)
    case text(String)
    indirect case array([CBOR])
    indirect case map([CBOR: CBOR])

    struct DecodeError: Error {}

    static func decode(_ data: Data) throws -> CBOR {
        var reader = Reader(bytes: [UInt8](data))
        return try reader.item()
    }

    private struct Reader {
        let bytes: [UInt8]
        var offset = 0

        mutating func byte() throws -> UInt8 {
            guard offset < bytes.count else { throw DecodeError() }
            defer { offset += 1 }
            return bytes[offset]
        }

        mutating func length(_ info: UInt8) throws -> Int {
            switch info {
            case 0..<24: return Int(info)
            case 24: return Int(try byte())
            case 25: return Int(try byte()) << 8 | Int(try byte())
            case 26: return try (0..<4).reduce(0) { value, _ in value << 8 | Int(try byte()) }
            default: throw DecodeError()
            }
        }

        mutating func take(_ count: Int) throws -> [UInt8] {
            guard count >= 0, offset + count <= bytes.count else { throw DecodeError() }
            defer { offset += count }
            return Array(bytes[offset..<(offset + count)])
        }

        mutating func item() throws -> CBOR {
            let head = try byte()
            let major = head >> 5
            let info = head & 0x1f
            switch major {
            case 0: return .int(try length(info))
            case 1: return .int(-1 - (try length(info)))
            case 2: return .bytes(Data(try take(try length(info))))
            case 3: return .text(String(decoding: try take(try length(info)), as: UTF8.self))
            case 4: return .array(try (0..<length(info)).map { _ in try item() })
            case 5:
                var map: [CBOR: CBOR] = [:]
                for _ in 0..<(try length(info)) {
                    let key = try item()
                    map[key] = try item()
                }
                return .map(map)
            default: throw DecodeError()
            }
        }
    }
}
