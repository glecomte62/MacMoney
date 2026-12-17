import Security
import XCTest
@testable import MacMoney

final class BankJWTTests: XCTestCase {
    /// Clé RSA générée pour le test (jamais une vraie clé).
    static func testKey() throws -> (pem1: String, pem8: String, publicKey: SecKey) {
        let attrs: [String: Any] = [kSecAttrKeyType as String: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits as String: 2048]
        let key = try XCTUnwrap(SecKeyCreateRandomKey(attrs as CFDictionary, nil))
        let pkcs1 = try XCTUnwrap(SecKeyCopyExternalRepresentation(key, nil) as Data?)
        func der(_ tag: UInt8, _ value: [UInt8]) -> [UInt8] {
            var len: [UInt8]
            if value.count < 0x80 { len = [UInt8(value.count)] } else {
                var n = value.count; var b: [UInt8] = []
                while n > 0 { b.insert(UInt8(n & 0xFF), at: 0); n >>= 8 }
                len = [0x80 | UInt8(b.count)] + b
            }
            return [tag] + len + value
        }
        let alg = der(0x30, [0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x01, 0x05, 0x00])
        let pkcs8 = der(0x30, der(0x02, [0]) + alg + der(0x04, [UInt8](pkcs1)))
        func pem(_ label: String, _ d: Data) -> String {
            let b64 = d.base64EncodedString(options: [.lineLength64Characters, .endLineWithLineFeed])
            return "-----BEGIN \(label)-----\n\(b64)\n-----END \(label)-----\n"
        }
        return (pem("RSA PRIVATE KEY", pkcs1), pem("PRIVATE KEY", Data(pkcs8)), try XCTUnwrap(SecKeyCopyPublicKey(key)))
    }

    func decode(_ s: Substring) throws -> [String: Any] {
        var b = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        return try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(Data(base64Encoded: b))) as? [String: Any])
    }

    func testTokenSignedWithPKCS8AndPKCS1() throws {
        let k = try Self.testKey()
        for pem in [k.pem8, k.pem1] {
            let key = try BankJWT.privateKey(pem: pem)
            let now = Date(timeIntervalSince1970: 1_800_000_000)
            let token = try BankJWT.token(applicationID: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee", key: key, now: now)
            let parts = token.split(separator: ".")
            XCTAssertEqual(parts.count, 3)
            XCTAssertFalse(token.contains("="))
            let header = try decode(parts[0]), claims = try decode(parts[1])
            XCTAssertEqual(header["alg"] as? String, "RS256")
            XCTAssertEqual(header["kid"] as? String, "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee")
            XCTAssertEqual(claims["iss"] as? String, "enablebanking.com")
            XCTAssertEqual(claims["aud"] as? String, "api.enablebanking.com")
            XCTAssertEqual(claims["exp"] as? Int, 1_800_003_600)
            var sig = String(parts[2]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            while sig.count % 4 != 0 { sig += "=" }
            let ok = SecKeyVerifySignature(k.publicKey, .rsaSignatureMessagePKCS1v15SHA256,
                                           Data("\(parts[0]).\(parts[1])".utf8) as CFData, Data(base64Encoded: sig)! as CFData, nil)
            XCTAssertTrue(ok)
        }
    }

    func testRejectsNonKeys() {
        XCTAssertThrowsError(try BankJWT.privateKey(pem: "bonjour")) { XCTAssertEqual($0 as? BankJWT.KeyError, .notPEM) }
        XCTAssertThrowsError(try BankJWT.privateKey(pem: "-----BEGIN PRIVATE KEY-----\nAAAA\n-----END PRIVATE KEY-----"))
    }

    func testApplicationIDFromFileName() {
        XCTAssertEqual(BankJWT.applicationID(fromFileName: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE.pem"), "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee")
        XCTAssertNil(BankJWT.applicationID(fromFileName: "cle.pem"))
    }

    func testKeychainRoundTrip() throws {
        let service = "fr.glecomte.MacMoney.tests.\(UUID().uuidString)"
        defer { BankKeychain.delete(account: "app", service: service) }
        try BankKeychain.save(pem: "texte fictif", account: "app", service: service)
        XCTAssertEqual(BankKeychain.load(account: "app", service: service), "texte fictif")
        try BankKeychain.save(pem: "autre", account: "app", service: service)
        XCTAssertEqual(BankKeychain.load(account: "app", service: service), "autre")
        XCTAssertTrue(BankKeychain.delete(account: "app", service: service))
        XCTAssertNil(BankKeychain.load(account: "app", service: service))
    }

    /// Un PEM (plusieurs lignes) passe par l'outil security en hexadécimal et revient identique.
    func testKeychainRoundTripMultiline() throws {
        let service = "fr.glecomte.MacMoney.tests.\(UUID().uuidString)"
        defer { BankKeychain.delete(account: "app", service: service) }
        let pem = "-----BEGIN PRIVATE KEY-----\nFICTIF\n-----END PRIVATE KEY-----\n"
        try BankKeychain.save(pem: pem, account: "app", service: service)
        XCTAssertEqual(BankKeychain.load(account: "app", service: service), pem)
    }

    func testKeychainDecode() {
        XCTAssertEqual(BankKeychain.decode("6c69676e65310a6c69676e6532\n"), "ligne1\nligne2")
        XCTAssertEqual(BankKeychain.decode("texte fictif\n"), "texte fictif")
        XCTAssertNil(BankKeychain.decode("\n"))
    }
}
