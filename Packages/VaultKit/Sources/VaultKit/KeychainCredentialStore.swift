import Foundation
import Security
import SideforgeCore

/// The real, production `SecureCredentialStore` — every secret goes into the iOS Keychain,
/// scoped to a service name, accessible only while the device is unlocked and never synced off
/// the device.
public struct KeychainCredentialStore: SecureCredentialStore {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    private let service: String

    public init(service: String = "com.sideforge.app.vault") {
        self.service = service
    }

    public func store(_ data: Data, forKey key: String) throws {
        // Remove any existing item first so re-storing under the same key doesn't fail with
        // errSecDuplicateItem.
        SecItemDelete(baseQuery(forKey: key) as CFDictionary)

        var query = baseQuery(forKey: key)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly

        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            Log.vault.error("Keychain store failed for key \(key, privacy: .private): status \(status)")
            throw Failure(
                userFacingMessage: "Couldn't securely store this credential.",
                technicalDetail: "SecItemAdd status \(status)"
            )
        }
    }

    public func retrieve(forKey key: String) throws -> Data? {
        var query = baseQuery(forKey: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            return result as? Data
        case errSecItemNotFound:
            return nil
        default:
            Log.vault.error("Keychain retrieve failed for key \(key, privacy: .private): status \(status)")
            throw Failure(
                userFacingMessage: "Couldn't read this credential from the Keychain.",
                technicalDetail: "SecItemCopyMatching status \(status)"
            )
        }
    }

    public func delete(forKey key: String) throws {
        let status = SecItemDelete(baseQuery(forKey: key) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            Log.vault.error("Keychain delete failed for key \(key, privacy: .private): status \(status)")
            throw Failure(
                userFacingMessage: "Couldn't remove this credential from the Keychain.",
                technicalDetail: "SecItemDelete status \(status)"
            )
        }
    }

    private func baseQuery(forKey key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
    }
}
