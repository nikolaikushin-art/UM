import AuthenticationServices
import CryptoKit
import Foundation
import UIKit

/// Face ID / Touch ID passkeys through the system (iCloud Keychain). The relying
/// party is the web app's domain, so the same passkey signs in on the web too;
/// the app is tied to it by the associated domain `webcredentials:umw-web.vercel.app`.
@MainActor
final class PasskeyService: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    enum PasskeyError: Error { case cancelled, failed, unsupportedKey, notVerified }

    private var continuation: CheckedContinuation<ASAuthorization, Error>?

    /// Creates a passkey; returns the record to store (public key only).
    func register(email: String, displayName: String, userID: String, deviceName: String) async throws -> PasskeyRecord {
        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: Passkeys.relyingParty)
        let request = provider.createCredentialRegistrationRequest(
            challenge: Self.challenge(),
            name: email,
            userID: Data(userID.utf8)
        )
        request.displayName = displayName
        request.userVerificationPreference = .required
        let authorization = try await perform(request)
        guard let credential = authorization.credential as? ASAuthorizationPlatformPublicKeyCredentialRegistration,
              let attestation = credential.rawAttestationObject,
              let key = Passkeys.publicKey(fromAttestation: attestation) else { throw PasskeyError.unsupportedKey }
        return PasskeyRecord(
            id: Passkeys.base64URL(credential.credentialID),
            email: email.lowercased(),
            x: Passkeys.base64URL(key.x),
            y: Passkeys.base64URL(key.y),
            deviceName: deviceName
        )
    }

    /// Asks for any passkey of the studio and verifies it against `records`.
    func signIn(records: [PasskeyRecord]) async throws -> PasskeyRecord {
        let challenge = Self.challenge()
        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: Passkeys.relyingParty)
        let request = provider.createCredentialAssertionRequest(challenge: challenge)
        request.userVerificationPreference = .required
        let authorization = try await perform(request)
        guard let assertion = authorization.credential as? ASAuthorizationPlatformPublicKeyCredentialAssertion,
              let record = records.first(where: { $0.id == Passkeys.base64URL(assertion.credentialID) }) else {
            throw PasskeyError.failed
        }
        guard Self.verify(record: record, challenge: challenge,
                          authenticatorData: assertion.rawAuthenticatorData,
                          clientDataJSON: assertion.rawClientDataJSON,
                          signature: assertion.signature) else { throw PasskeyError.notVerified }
        return record
    }

    /// WebAuthn assertion check: challenge, type, relying party, user present
    /// and verified, and the ES256 signature over authenticatorData ‖ SHA-256(clientDataJSON).
    nonisolated static func verify(record: PasskeyRecord, challenge: Data, authenticatorData: Data, clientDataJSON: Data, signature: Data) -> Bool {
        guard let client = try? JSONSerialization.jsonObject(with: clientDataJSON) as? [String: Any],
              client["type"] as? String == "webauthn.get",
              client["challenge"] as? String == Passkeys.base64URL(challenge) else { return false }
        let data = [UInt8](authenticatorData)
        guard data.count >= 37,
              Data(data[0..<32]) == Data(SHA256.hash(data: Data(Passkeys.relyingParty.utf8))),
              data[32] & 0x01 != 0, data[32] & 0x04 != 0,
              let x = Passkeys.fromBase64URL(record.x), let y = Passkeys.fromBase64URL(record.y),
              let key = try? P256.Signing.PublicKey(x963Representation: Data([0x04]) + x + y),
              let ecdsa = try? P256.Signing.ECDSASignature(derRepresentation: signature) else { return false }
        let signed = authenticatorData + Data(SHA256.hash(data: clientDataJSON))
        return key.isValidSignature(ecdsa, for: signed)
    }

    private static func challenge() -> Data {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes)
    }

    private func perform(_ request: ASAuthorizationRequest) async throws -> ASAuthorization {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        MainActor.assumeIsolated {
            continuation?.resume(returning: authorization)
            continuation = nil
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        MainActor.assumeIsolated {
            let cancelled = (error as? ASAuthorizationError)?.code == .canceled
            continuation?.resume(throwing: cancelled ? PasskeyError.cancelled : PasskeyError.failed)
            continuation = nil
        }
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first { $0.isKeyWindow } ?? ASPresentationAnchor()
        }
    }
}
