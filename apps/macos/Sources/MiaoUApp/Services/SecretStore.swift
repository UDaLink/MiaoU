import Foundation
import Security

/// Stores small secrets such as the model API key.
/// The key never enters the app bundle, the source tree, or any log.
protocol SecretStoring: AnyObject {
    func read(service: String, account: String) -> String?
    @discardableResult
    func save(_ value: String, service: String, account: String) -> Bool
    func remove(service: String, account: String)
}

final class KeychainSecretStore: SecretStoring {
    func read(service: String, account: String) -> String? {
        var query = baseQuery(service: service, account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else {
            return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    @discardableResult
    func save(_ value: String, service: String, account: String) -> Bool {
        guard let data = value.trimmingCharacters(in: .whitespacesAndNewlines).data(using: .utf8) else {
            return false
        }
        let query = baseQuery(service: service, account: account)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess { return true }
        guard updateStatus == errSecItemNotFound else { return false }

        var insert = query
        insert.merge(attributes) { _, new in new }
        return SecItemAdd(insert as CFDictionary, nil) == errSecSuccess
    }

    func remove(service: String, account: String) {
        SecItemDelete(baseQuery(service: service, account: account) as CFDictionary)
    }

    private func baseQuery(service: String, account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}

final class InMemorySecretStore: SecretStoring {
    private var values: [String: String] = [:]

    func read(service: String, account: String) -> String? {
        values["\(service)|\(account)"]
    }

    @discardableResult
    func save(_ value: String, service: String, account: String) -> Bool {
        values["\(service)|\(account)"] = value
        return true
    }

    func remove(service: String, account: String) {
        values["\(service)|\(account)"] = nil
    }
}
