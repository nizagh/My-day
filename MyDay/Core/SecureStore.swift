import Foundation
import Security

/// Petit coffre (trousseau iOS / Keychain) pour les valeurs sensibles, comme le lien ICS du calendrier :
/// quiconque possède ce lien peut lire tout le calendrier. Il reste sur cet iPhone uniquement
/// (pas de sauvegarde iCloud, pas de transfert vers un autre appareil), lisible après le premier déverrouillage.
enum SecureStore {
    private static let service = "fr.nizar.myday"

    static func string(for key: String) -> String? {
        var query = baseQuery(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Enregistre (ou efface si la valeur est vide). Renvoie `false` si le trousseau a refusé.
    @discardableResult
    static func set(_ value: String, for key: String) -> Bool {
        guard !value.isEmpty else { return remove(key) }
        let data = Data(value.utf8)
        let update: [String: Any] = [kSecValueData as String: data,
                                     kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(baseQuery(key) as CFDictionary, update as CFDictionary)
        if status == errSecSuccess { return true }
        guard status == errSecItemNotFound else { return false }
        var add = baseQuery(key)
        add.merge(update) { _, new in new }
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    @discardableResult
    static func remove(_ key: String) -> Bool {
        let status = SecItemDelete(baseQuery(key) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    private static func baseQuery(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: key]
    }
}
