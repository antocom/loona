import Foundation
import Security

struct RememberedSession: Codable {
    let base: URL
    let userID: String
    let token: String
}

enum SessionStore {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.antocom.loona.session",
        kSecAttrAccount as String: "emby"
    ]

    static func load() -> RememberedSession? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(RememberedSession.self, from: data)
    }

    static func save(_ session: RememberedSession) -> Bool {
        guard let data = try? JSONEncoder().encode(session) else { return false }
        let update = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var entry = query
            entry[kSecValueData as String] = data
            return SecItemAdd(entry as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }

    static func clear() { SecItemDelete(query as CFDictionary) }
}
