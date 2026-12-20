import Foundation
import CryptoKit

/// AWS Signature Version 4 for the Uconnect API gateway.
///
/// The gateway authenticates with temporary Cognito credentials; only the
/// subset used by that API is implemented (host + all x-amz-* headers signed).
struct AWSCredentials: Codable, Sendable {
    let accessKeyId: String
    let secretAccessKey: String
    let sessionToken: String
    let expiration: Date
}

enum SigV4 {
    static func headers(
        method: String,
        url: URL,
        body: Data?,
        region: String,
        service: String,
        credentials: AWSCredentials,
        extra: [String: String] = [:],
        signToken: Bool = false,
        alsoSign: [String: String] = [:],
        signatureHeaderName: String? = nil
    ) -> [String: String] {
        let amzDate = timestamp(Date())
        let dateStamp = String(amzDate.prefix(8))

        // The Uconnect gateway verifies exactly `host` + every `x-amz-*` header
        // (same rule as py-uconnect). Signing other headers changes the
        // signature it recomputes and the request is rejected with 403.
        // py-uconnect, which has been exercised against this gateway, signs only
        // `host` and `x-amz-date`. The security token is still sent, but signing
        // it makes the gateway recompute a different canonical request and the
        // call comes back 403 INVALID_SIGNATURE.
        var signed: [String: String] = [
            "host": url.host ?? "",
            "x-amz-date": amzDate,
        ]
        if signToken { signed["x-amz-security-token"] = credentials.sessionToken }
        for (k, v) in alsoSign {
            signed[k.lowercased()] = v.split(separator: " ").joined(separator: " ")
        }

        let canonicalHeaders = signed.keys.sorted()
            .map { key in
                let value = (signed[key] ?? "").split(separator: " ").joined(separator: " ")
                return "\(key):\(value)\n"
            }
            .joined()
        let signedHeaders = signed.keys.sorted().joined(separator: ";")

        let payloadHash = sha256Hex(body ?? Data())
        // `URL.path` drops a trailing slash in current Foundation builds, while
        // the request is actually sent with it (see absoluteString). Signing the
        // stripped form made every call fail 403 INVALID_SIGNATURE after the
        // gateway's canonical-path check, so the encoded path is read from
        // URLComponents instead.
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let encodedPath = components?.percentEncodedPath ?? url.path
        let canonicalRequest = [
            method.uppercased(),
            encodedPath.isEmpty ? "/" : encodedPath,
            url.query ?? "",
            canonicalHeaders,
            signedHeaders,
            payloadHash,
        ].joined(separator: "\n")

        let scope = "\(dateStamp)/\(region)/\(service)/aws4_request"
        let stringToSign = [
            "AWS4-HMAC-SHA256",
            amzDate,
            scope,
            sha256Hex(Data(canonicalRequest.utf8)),
        ].joined(separator: "\n")

        let kDate = hmac(key: Data("AWS4\(credentials.secretAccessKey)".utf8), data: Data(dateStamp.utf8))
        let kRegion = hmac(key: kDate, data: Data(region.utf8))
        let kService = hmac(key: kRegion, data: Data(service.utf8))
        let kSigning = hmac(key: kService, data: Data("aws4_request".utf8))
        let signature = hmac(key: kSigning, data: Data(stringToSign.utf8)).map { String(format: "%02x", $0) }.joined()

        var out = extra
        for (k, v) in alsoSign { out[k] = v }
        out["x-amz-date"] = amzDate
        out["x-amz-security-token"] = credentials.sessionToken
        if let name = signatureHeaderName { out[name] = signature }
        out["Authorization"] = "AWS4-HMAC-SHA256 Credential=\(credentials.accessKeyId)/\(scope), "
            + "SignedHeaders=\(signedHeaders), Signature=\(signature)"
        return out
    }

    // MARK: - Primitives

    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func hmac(key: Data, data: Data) -> Data {
        let k = SymmetricKey(data: key)
        return Data(HMAC<SHA256>.authenticationCode(for: data, using: k))
    }

    static func timestamp(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return f.string(from: date)
    }
}
