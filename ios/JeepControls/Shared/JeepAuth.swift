import Foundation
import WidgetKit

/// On-device login for the Uconnect cloud, mirroring the official app:
/// Gigya account login -> JWT -> Uconnect token exchange -> Cognito credentials.
///
/// Doing this in the app (rather than on a server) means the user's password is
/// never stored anywhere but their own device, and per-user MFA is possible.
struct JeepSession: Codable, Sendable {
    let uid: String
    let credentials: AWSCredentials
    let savedAt: Date
    /// Cognito identity id + OpenID token, kept so credentials can be refreshed
    /// without asking the user to sign in again.
    let identityId: String?
    let identityToken: String?
    /// Gigya login token. Lets the app mint a fresh identity token without the
    /// user's password, so a session survives past the one-hour AWS credential
    /// window. Stored in the Keychain with the rest of the session.
    let loginToken: String?
    /// Server-granted session lifetime in seconds, when it reported one.
    let sessionLifetime: Double?

    var isExpired: Bool { credentials.expiration <= Date().addingTimeInterval(60) }
}

enum JeepAuthError: LocalizedError {
    case badResponse(String)
    case gigya(String, Int)
    case login(String)
    case tokenExchange(String)
    case cognito(String)

    var errorDescription: String? {
        switch self {
        case .badResponse(let w): return "Unexpected response from \(w)."
        case .gigya(let m, let code): return "\(m) (code \(code))"
        case .login(let m): return m
        case .tokenExchange(let m): return "Sign-in exchange failed: \(m)"
        case .cognito(let m): return "Could not obtain vehicle access: \(m)"
        }
    }
}

/// Brand configuration for the US Jeep account.
///
/// SECURITY NOTE: The API keys below are public app identifiers, not secrets.
/// They identify this app to Stellantis/Gigya services (like an OAuth client_id).
/// Actual user authentication requires the owner's email/password + PIN.
/// These keys are shipped in the official Jeep app binary too.
///
/// For defense-in-depth, consider:
///   1. Server-side proxy (keys never touch device)
///   2. Build-time injection via Xcode environment variables
///   3. Obfuscation in release builds
enum JeepBrand {
    static let loginBase = "https://login-us.jeep.com"
    /// Public Gigya API key shipped inside the official Jeep app and website.
    /// Not a secret: it identifies the app to Gigya, it does not authorize
    /// anything on its own. Login still needs the user's own credentials.
    static let gigyaKey = "3_5qxvrevRPG7--nEXe6huWdVvF5kV7bmmJcyLdaTJ8A45XUYpaR398QNeHkd7EB1X"
    static let tokenURL = "https://authz.sdpr-02.fcagcv.com/v2/cognito/identity/token"
    static let apiKey = "OgNqp2eAv84oZvMrXPIzP8mR8a6d9bVm1aaH9LqU"
    static let region = "us-east-1"
    static let locale = "en_us"
    static let userAgent = "okhttp/4.12.0"
}

actor JeepAuth {
    static let shared = JeepAuth()
    private var generation = 0

    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 30
        c.httpShouldSetCookies = true
        c.httpCookieAcceptPolicy = .always
        return URLSession(configuration: c)
    }()

    // MARK: - Public

    /// Full login. Returns a session and stores it in the Keychain.
    func login(email: String, password: String) async throws -> JeepSession {
        generation += 1
        let requestGeneration = generation
        let s = try await gigyaLogin(email: email, password: password)
        let jwt = try await gigyaJWT(loginToken: s.loginToken)
        let (identityId, token) = try await exchange(jwt: jwt)
        let creds = try await cognitoCredentials(identityId: identityId, token: token)

        let out = JeepSession(uid: s.uid, credentials: creds, savedAt: Date(),
                              identityId: identityId, identityToken: token,
                              loginToken: s.loginToken,
                              sessionLifetime: s.expiresIn)
        guard requestGeneration == generation else { throw JeepCloudError.notSignedIn }
        JeepWidgetSnapshot.clear()
        try Keychain.save(out)
        return out
    }

    /// Stored session even when its temporary credentials have expired, so the
    /// identity token can be used to renew them without another sign-in.
    nonisolated static func storedAnySession() -> JeepSession? {
        Keychain.load()
    }

    /// Stored session if still valid (safe to call from view initialisers).
    nonisolated static func storedSession() -> JeepSession? {
        guard let s = Keychain.load(), !s.isExpired else { return nil }
        return s
    }

    /// Stored session if still valid.
    func currentSession() -> JeepSession? {
        guard let s = Keychain.load(), !s.isExpired else { return nil }
        return s
    }

    /// Refreshes expired Cognito credentials using the stored identity token.
    /// Returns nil when the identity is too old and a fresh sign-in is required.
    func refreshIfPossible(_ session: JeepSession) async -> JeepSession? {
        let requestGeneration = generation
        guard Keychain.load()?.uid == session.uid else { return nil }
        // Fast path: the Cognito identity token is still valid.
        if let identityId = session.identityId, let token = session.identityToken,
           let creds = try? await cognitoCredentials(identityId: identityId, token: token) {
            let renewed = JeepSession(uid: session.uid, credentials: creds, savedAt: Date(),
                                      identityId: identityId, identityToken: token,
                                      loginToken: session.loginToken,
                                      sessionLifetime: session.sessionLifetime)
            guard requestGeneration == generation, Keychain.load()?.uid == session.uid else { return nil }
            try? Keychain.save(renewed)
            return renewed
        }
        // Slow path: mint a new identity token from the stored Gigya login token.
        guard let loginToken = session.loginToken,
              let jwt = try? await gigyaJWT(loginToken: loginToken),
              let (identityId, token) = try? await exchange(jwt: jwt),
              let creds = try? await cognitoCredentials(identityId: identityId, token: token) else {
            return nil
        }
        let renewed = JeepSession(uid: session.uid, credentials: creds, savedAt: Date(),
                                  identityId: identityId, identityToken: token,
                                  loginToken: loginToken,
                                  sessionLifetime: session.sessionLifetime)
        guard requestGeneration == generation, Keychain.load()?.uid == session.uid else { return nil }
        try? Keychain.save(renewed)
        return renewed
    }

    /// Keep snapshot writes ordered with logout. An old in-flight refresh
    /// cannot repopulate a previous account's widget after logout.
    func publishSnapshot(_ dashboard: JeepDashboard, accountUID: String?) {
        if LoginGate.required {
            guard let accountUID, Keychain.load()?.uid == accountUID, !DemoMode.isActive else { return }
        }
        JeepWidgetSnapshot.storeRangeMiles(dashboard.range.totalMiles)
        JeepWidgetSnapshot.store(JeepWidgetSnapshot.payload(from: dashboard, address: nil, date: Date()))
        WidgetCenter.shared.reloadAllTimelines()
    }

    func signOut() async {
        generation += 1
        Keychain.clear()
        PinStore.clear()
        LastKnownLock.clear()
        JeepWidgetSnapshot.clear()
        WidgetCenter.shared.reloadAllTimelines()
        await JeepAPI.shared.clearCache()
        await JeepCloud.shared.clearCache()
        await JeepAPILogger.shared.purge()
    }

    // MARK: - Gigya

    private struct GigyaLogin {
        let uid: String
        let loginToken: String
        /// Seconds the server actually granted, when it reports one.
        let expiresIn: Double?
    }

    /// Sets the Gigya session cookies (gmid/ucid). Without this, accounts.login
    /// fails with errorCode 400006 "Invalid parameter value".
    private func bootstrap() async throws {
        guard let url = URL(string: "\(JeepBrand.loginBase)/accounts.webSdkBootstrap"
            + "?apiKey=\(JeepBrand.gigyaKey)&sdk=js_latest&sdkBuild=12234&format=json") else {
            throw JeepAuthError.badResponse("accounts.webSdkBootstrap")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue(JeepBrand.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, _) = try await session.data(for: req)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (json["statusCode"] as? Int) == 200 else {
            throw JeepAuthError.badResponse("accounts.webSdkBootstrap")
        }
    }

    private func gigyaLogin(email: String, password: String) async throws -> GigyaLogin {
        try await bootstrap()
        // Preferred 30-day session, then progressively shorter ones the API key
        // is known to accept.
        for lifetime in ["2592000", "604800", "86400"] {
            do {
                return try await gigyaLogin(email: email, password: password, lifetime: lifetime)
            } catch let error as JeepAuthError {
                if case .gigya = error { continue }
                throw error
            }
        }
        return try await gigyaLogin(email: email, password: password, lifetime: "3600")
    }

    private func gigyaLogin(email: String, password: String, lifetime: String) async throws -> GigyaLogin {
        var params = gigyaBase()
        params["loginID"] = email
        params["password"] = password
        // 30 days. The previous 300 (seconds) is why a session died almost
        // immediately and every launch demanded a fresh sign-in. Gigya caps this
        // per API key, so a rejection falls back to shorter lifetimes instead of
        // failing the sign-in outright.
        params["sessionExpiration"] = lifetime
        params["include"] = "profile,data,emails,subscriptions,preferences"
        let json = try await gigya(call: "accounts.login", params: params)

        guard let uid = json["UID"] as? String,
              let info = json["sessionInfo"] as? [String: Any],
              let token = info["login_token"] as? String else {
            throw JeepAuthError.login("Uconnect did not return a session. Check your email and password.")
        }
        // Gigya reports expires_in inconsistently: sometimes a number,
        // sometimes a numeric string, and some sites omit it entirely. Reading
        // only Double/Int made a granted 30-day session look like "no lifetime".
        let granted = Self.seconds(info["expires_in"])
            ?? Self.seconds(info["sessionExpiration"])
            ?? Self.jwtRemainingSeconds(info["sessionToken"] as? String)
            ?? Self.jwtRemainingSeconds(token)
        // Log key names only — never token values.
        await JeepAPILogger.shared.probe("Session diagnostic")
        if granted != nil {
            // Append-only channel: the main log is cleared on every refresh,
            // which used to erase this line seconds after sign-in.
            await JeepAPILogger.shared.probe("Session diagnostic")
        } else {
            await JeepAPILogger.shared.probe("SESSION_GRANTED unknown (server stated no lifetime)")
        }
        return GigyaLogin(uid: uid, loginToken: token, expiresIn: granted)
    }

    private func gigyaJWT(loginToken: String) async throws -> String {
        var params = gigyaBase()
        params["login_token"] = loginToken
        params["fields"] = "profile.firstName,profile.lastName,profile.email,country,locale,data.disclaimerCodeGSDP"
        let json = try await gigya(call: "accounts.getJWT", params: params)
        guard let jwt = json["id_token"] as? String else {
            throw JeepAuthError.login("Sign-in succeeded but no identity token was issued.")
        }
        return jwt
    }

    /// Digits arrive as Int, Double, NSNumber or String depending on the call.
    private static func seconds(_ any: Any?) -> Double? {
        switch any {
        case let d as Double: return d > 0 ? d : nil
        case let i as Int: return i > 0 ? Double(i) : nil
        case let n as NSNumber: return n.doubleValue > 0 ? n.doubleValue : nil
        case let s as String: return Double(s).flatMap { $0 > 0 ? $0 : nil }
        default: return nil
        }
    }

    /// Seconds left in a JWT, when the token is a JWT. Opaque tokens return nil.
    private static func jwtRemainingSeconds(_ token: String?) -> Double? {
        guard let token else { return nil }
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var body = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while body.count % 4 != 0 { body += "=" }
        guard let data = Data(base64Encoded: body),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let exp = seconds(obj["exp"]) else { return nil }
        let left = exp - Date().timeIntervalSince1970
        return left > 0 ? left : nil
    }

    private func gigyaBase() -> [String: String] {
        [
            "targetEnv": "jssdk",
            "loginMode": "standard",
            "sdk": "js_latest",
            "authMode": "cookie",
            "sdkBuild": "12234",
            "format": "json",
            "APIKey": JeepBrand.gigyaKey,
        ]
    }

    private func gigya(call: String, params: [String: String]) async throws -> [String: Any] {
        guard let url = URL(string: "\(JeepBrand.loginBase)/\(call)") else {
            throw JeepAuthError.badResponse(call)
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue(JeepBrand.userAgent, forHTTPHeaderField: "User-Agent")
        func enc(_ v: String) -> String {
            v.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? v
        }
        req.httpBody = params.map { "\(enc($0.key))=\(enc($0.value))" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, _) = try await session.data(for: req)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw JeepAuthError.badResponse(call)
        }
        let status = json["statusCode"] as? Int ?? 0
        let code = json["errorCode"] as? Int ?? 0
        if status != 200 || code != 0 {
            let message = json["errorMessage"] as? String ?? "Sign-in failed"
            throw JeepAuthError.gigya(message, code)
        }
        return json
    }

    // MARK: - Token exchange + Cognito

    private func exchange(jwt: String) async throws -> (String, String) {
        guard let url = URL(string: JeepBrand.tokenURL) else {
            throw JeepAuthError.badResponse("token")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        for (k, v) in apiHeaders() { req.setValue(v, forHTTPHeaderField: k) }
        req.httpBody = try JSONSerialization.data(withJSONObject: ["gigya_token": jwt])

        let (data, resp) = try await session.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let identity = json["IdentityId"] as? String,
              let token = json["Token"] as? String else {
            throw JeepAuthError.tokenExchange("HTTP \(code)")
        }
        return (identity, token)
    }

    private func cognitoCredentials(identityId: String, token: String) async throws -> AWSCredentials {
        guard let url = URL(string: "https://cognito-identity.\(JeepBrand.region).amazonaws.com/") else {
            throw JeepAuthError.badResponse("cognito")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-amz-json-1.1", forHTTPHeaderField: "Content-Type")
        req.setValue("AWSCognitoIdentityService.GetCredentialsForIdentity", forHTTPHeaderField: "X-Amz-Target")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "IdentityId": identityId,
            "Logins": ["cognito-identity.amazonaws.com": token],
        ])

        let (data, resp) = try await session.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let c = json["Credentials"] as? [String: Any],
              let ak = c["AccessKeyId"] as? String,
              let sk = c["SecretKey"] as? String,
              let st = c["SessionToken"] as? String else {
            throw JeepAuthError.cognito("HTTP \(code)")
        }
        let exp = (c["Expiration"] as? TimeInterval) ?? (Date().timeIntervalSince1970 + 3600)
        return AWSCredentials(
            accessKeyId: ak,
            secretAccessKey: sk,
            sessionToken: st,
            expiration: Date(timeIntervalSince1970: exp))
    }

    private func apiHeaders() -> [String: String] {
        [
            "User-Agent": JeepBrand.userAgent,
            "Content-Type": "application/json",
            "x-clientapp-name": "CWP",
            "x-clientapp-version": "1.0",
            "x-originator-type": "web",
            "clientrequestid": String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(16)).uppercased(),
            "x-api-key": JeepBrand.apiKey,
            "locale": JeepBrand.locale,
        ]
    }
}

// MARK: - Keychain

enum Keychain {
    private static let service = "ai.patelbot.jeepcontrols.auth"
    private static let account = "jeep.session"

    static func save(_ session: JeepSession) throws {
        let data = try JSONEncoder().encode(session)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        // Device-bound: excluded from iTunes/iCloud backups and unreadable while locked.
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw JeepAuthError.login("Keychain save failed (status: \(status))")
        }
    }

    static func load() -> JeepSession? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(JeepSession.self, from: data)
    }

    static func clear() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
