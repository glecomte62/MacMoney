import Foundation
import Security

/// Jeton d'accès Enable Banking : JWT signé RS256 avec la clé privée de l'application.
enum BankJWT {
    enum KeyError: Error, LocalizedError, Equatable {
        case notPEM, unsupported, rejected
        var errorDescription: String? {
            switch self {
            case .notPEM: "Ce fichier n'est pas une clé privée (.pem)."
            case .unsupported: "Format de clé non reconnu (attendu : clé privée RSA)."
            case .rejected: "La clé privée n'a pas pu être utilisée."
            }
        }
    }

    /// Clé privée RSA depuis un texte PEM (« BEGIN PRIVATE KEY » PKCS#8 ou « BEGIN RSA PRIVATE KEY » PKCS#1).
    static func privateKey(pem: String) throws -> SecKey {
        let lines = pem.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        guard let begin = lines.firstIndex(where: { $0.hasPrefix("-----BEGIN") && $0.contains("PRIVATE KEY") }),
              let end = lines[begin...].firstIndex(where: { $0.hasPrefix("-----END") }) else { throw KeyError.notPEM }
        guard let der = Data(base64Encoded: lines[(begin + 1)..<end].joined()) else { throw KeyError.notPEM }
        let pkcs1 = lines[begin].contains("RSA PRIVATE KEY") ? der : try unwrapPKCS8(der)
        let attrs: [String: Any] = [kSecAttrKeyType as String: kSecAttrKeyTypeRSA, kSecAttrKeyClass as String: kSecAttrKeyClassPrivate]
        guard let key = SecKeyCreateWithData(pkcs1 as CFData, attrs as CFDictionary, nil) else { throw KeyError.rejected }
        return key
    }

    /// PKCS#8 : SEQUENCE { INTEGER, SEQUENCE { OID rsaEncryption, … }, OCTET STRING (clé PKCS#1) }.
    static func unwrapPKCS8(_ der: Data) throws -> Data {
        var reader = DERReader(bytes: [UInt8](der))
        guard let outer = reader.read(), outer.tag == 0x30 else { throw KeyError.unsupported }
        var inner = DERReader(bytes: outer.value)
        guard let version = inner.read(), version.tag == 0x02,
              let algorithm = inner.read(), algorithm.tag == 0x30,
              let octets = inner.read(), octets.tag == 0x04 else { throw KeyError.unsupported }
        // OID 1.2.840.113549.1.1.1 (rsaEncryption)
        let rsaOID: [UInt8] = [0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x01]
        guard algorithm.value.starts(with: rsaOID) else { throw KeyError.unsupported }
        return Data(octets.value)
    }

    struct DERReader {
        var bytes: [UInt8]
        var index = 0
        mutating func read() -> (tag: UInt8, value: [UInt8])? {
            guard index + 2 <= bytes.count else { return nil }
            let tag = bytes[index]; index += 1
            var length = Int(bytes[index]); index += 1
            if length & 0x80 != 0 {
                let count = length & 0x7F
                guard count > 0, count <= 4, index + count <= bytes.count else { return nil }
                length = 0
                for _ in 0..<count { length = length << 8 | Int(bytes[index]); index += 1 }
            }
            guard index + length <= bytes.count else { return nil }
            defer { index += length }
            return (tag, Array(bytes[index..<(index + length)]))
        }
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// Jeton valable `lifetime` secondes (24 h au plus côté Enable Banking).
    static func token(applicationID: String, key: SecKey, now: Date = Date(), lifetime: Int = 3600) throws -> String {
        let header = ["typ": "JWT", "alg": "RS256", "kid": applicationID]
        let iat = Int(now.timeIntervalSince1970)
        let claims: [String: Any] = ["iss": "enablebanking.com", "aud": "api.enablebanking.com", "iat": iat, "exp": iat + min(lifetime, 86_400)]
        let h = base64URL(try JSONSerialization.data(withJSONObject: header, options: [.sortedKeys]))
        let c = base64URL(try JSONSerialization.data(withJSONObject: claims, options: [.sortedKeys]))
        let input = Data("\(h).\(c)".utf8)
        var error: Unmanaged<CFError>?
        guard let signature = SecKeyCreateSignature(key, .rsaSignatureMessagePKCS1v15SHA256, input as CFData, &error) as Data? else {
            throw KeyError.rejected
        }
        return "\(h).\(c).\(base64URL(signature))"
    }

    /// Id d'application tiré du nom du fichier téléchargé (« <uuid>.pem »).
    static func applicationID(fromFileName name: String) -> String? {
        let base = (name as NSString).deletingPathExtension
        return UUID(uuidString: base) != nil ? base.lowercased() : nil
    }
}

/// Clé privée Enable Banking dans le Trousseau de session (jamais dans la base).
enum BankKeychain {
    static let defaultService = "fr.glecomte.MacMoney.enablebanking"

    static func save(pem: String, account: String, service: String = defaultService) throws {
        delete(account: account, service: service)
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecAttrAccount as String: account, kSecValueData as String: Data(pem.utf8),
                                    kSecAttrLabel as String: "Mac Money — clé Enable Banking"]
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }

    static func load(account: String, service: String = defaultService) -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecAttrAccount as String: account, kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func delete(account: String, service: String = defaultService) -> Bool {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecAttrAccount as String: account]
        return SecItemDelete(query as CFDictionary) == errSecSuccess
    }
}
