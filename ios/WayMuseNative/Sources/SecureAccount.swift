import Foundation
import Security

struct AccountCredentials: Codable {
    let accessToken: String
    let refreshToken: String
    var email: String?
}

enum SecureAccount {
    static let key: [String:Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "app.waymuse.student", kSecAttrAccount as String: "native-session"]
    static func read() throws -> AccountCredentials? {
        var query = key
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        return try JSONDecoder().decode(AccountCredentials.self, from: data)
    }
    static func write(_ credentials: AccountCredentials) throws {
        let data = try JSONEncoder().encode(credentials)
        var record = key
        record[kSecValueData as String] = data
        record[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        var status = SecItemAdd(record as CFDictionary, nil)
        if status == errSecDuplicateItem { status = SecItemUpdate(key as CFDictionary, [kSecValueData as String: data] as CFDictionary) }
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}

enum SessionRenewal {
    enum EmailLoginRequired: Error { case rejected }

    @MainActor
    static func renew(
        saved: AccountCredentials?,
        refresh: (String) async throws -> Data,
        guest: () async throws -> Data
    ) async throws -> (Data, String?) {
        if let saved {
            do {
                return (try await refresh(saved.refreshToken), saved.email)
            } catch ChatFailure.http(401, _) {
                if saved.email != nil { throw EmailLoginRequired.rejected }
            }
        }
        return (try await guest(), nil)
    }
}
