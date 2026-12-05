import Foundation
import Security

/// Petites entrées secrètes ou d'identité, jamais synchronisées (docs/architecture.md §5).
enum Keychain {
    private static let service = "fr.openeye.m2.macos"

    enum Failure: Error {
        case status(OSStatus)
    }

    /// Remplacement atomique : l'ancienne valeur n'est jamais supprimée avant que la nouvelle soit écrite.
    /// (Supprimer puis ajouter perdait la clé d'identité ou celle du parent si l'ajout échouait.)
    static func save(_ data: Data, account: String) throws {
        var dataProtection = true
        var status = write(data, account: account, dataProtection: true)
        // Sans équipe de signature, le trousseau « data protection » est refusé (-34018) :
        // on se replie sur le trousseau de session, toujours local à ce Mac.
        if status == errSecMissingEntitlement {
            dataProtection = false
            status = write(data, account: account, dataProtection: false)
        }
        guard status == errSecSuccess else { throw Failure.status(status) }
        // La nouvelle valeur est écrite : une copie périmée dans l'autre trousseau ne doit pas la masquer.
        SecItemDelete(query(account: account, dataProtection: !dataProtection) as CFDictionary)
    }

    /// Met à jour l'élément s'il existe, sinon l'ajoute.
    private static func write(_ data: Data, account: String, dataProtection: Bool) -> OSStatus {
        var attributes: [CFString: Any] = [kSecValueData: data]
        if dataProtection { attributes[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly }
        let search = query(account: account, dataProtection: dataProtection)
        let status = SecItemUpdate(search as CFDictionary, attributes as CFDictionary)
        guard status == errSecItemNotFound else { return status }
        return SecItemAdd(search.merging(attributes) { $1 } as CFDictionary, nil)
    }

    static func load(account: String) -> Data? {
        for dataProtection in [true, false] {
            var search = query(account: account, dataProtection: dataProtection)
            search[kSecReturnData] = true
            var found: CFTypeRef?
            if SecItemCopyMatching(search as CFDictionary, &found) == errSecSuccess, let data = found as? Data {
                return data
            }
        }
        return nil
    }

    static func delete(account: String) {
        for dataProtection in [true, false] {
            SecItemDelete(query(account: account, dataProtection: dataProtection) as CFDictionary)
        }
    }

    private static func query(account: String, dataProtection: Bool) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecUseDataProtectionKeychain: dataProtection,
        ]
    }
}
