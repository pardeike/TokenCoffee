import TokenEspresso
import TokenEspressoProviders
import CryptoKit
import Foundation
import LocalAuthentication
import OSLog
import Security

public struct LinkedUsageValue: Codable, Equatable, Sendable {
    public let scopeID: String
    public let title: String
}

struct LinkedCredentialReference: Codable, Hashable, Sendable {
    let provider: ProbeAccount.Provider
    let id: UUID
    var service: String {
        if Bundle.main.bundleIdentifier == "com.pardeike.TokenCoffee.AccountProbe" {
            return provider == .codex ? ScopedCodexTokens.service : "com.pardeike.TokenCoffee.AccountProbe.claude-auth"
        }
        return "com.pardeike.TokenCoffee.accounts." + provider.rawValue.lowercased()
    }
}

protocol LinkedAccountSecrets: Sendable {
    func read(_ reference: LinkedCredentialReference) throws -> Data?
    func write(_ data: Data, for reference: LinkedCredentialReference) throws
    func delete(_ reference: LinkedCredentialReference) throws
}

struct LinkedAccountKeychain: LinkedAccountSecrets {
    private func query(_ reference: LinkedCredentialReference) -> [String: Any] {
        let context = LAContext()
        context.interactionNotAllowed = true
        return [kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: reference.service,
                kSecAttrAccount as String: reference.id.uuidString,
                kSecUseDataProtectionKeychain as String: true,
                kSecUseAuthenticationContext as String: context]
    }
    func read(_ reference: LinkedCredentialReference) throws -> Data? {
        var query = query(reference)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw LinkedAccountError.keychainStatus("read", status) }
        return data
    }
    func write(_ data: Data, for reference: LinkedCredentialReference) throws {
        var query = query(reference)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw LinkedAccountError.keychainStatus("update", status) }
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let added = SecItemAdd(query as CFDictionary, nil)
        guard added == errSecSuccess else { throw LinkedAccountError.keychainStatus("create", added) }
    }
    func delete(_ reference: LinkedCredentialReference) throws {
        let status = SecItemDelete(query(reference) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw LinkedAccountError.keychainStatus("delete", status) }
    }
}

/// Runs in the actual signed application, against disposable app-owned entries.
public enum AccountKeychainVerification {
    public static func run() throws {
        let store = LinkedAccountKeychain()
        for provider in [ProbeAccount.Provider.claude, .codex] {
            let reference = LinkedCredentialReference(provider: provider, id: UUID())
            defer { try? store.delete(reference) }
            let first = Data(UUID().uuidString.utf8)
            let second = Data(UUID().uuidString.utf8)
            try store.write(first, for: reference)
            guard try store.read(reference) == first else { throw LinkedAccountError.invalidResponse }
            try store.write(second, for: reference)
            guard try store.read(reference) == second else { throw LinkedAccountError.invalidResponse }
            try store.delete(reference)
            guard try store.read(reference) == nil else { throw LinkedAccountError.invalidResponse }
        }
    }
}

public enum LinkedAccountError: Error, Sendable {
    case busy, signInRequired, wrongAccount, duplicateAccount, invalidCode, expiredLogin, cancelled
    case keychain, storage, invalidResponse, http(Int)
    case keychainStatus(String, Int32)

    public static func message(for error: Error) -> String {
        if error is CancellationError { return "Sign-in cancelled. Existing accounts are unchanged." }
        if let failure = error as? NativeUsage.Failure {
            if failure.diagnostic.contains("credential_expired") || failure.diagnostic.contains("http_status=401") {
                return "Sign-in required. Select Sign In Again to reconnect this account."
            }
            if failure.diagnostic.contains("identity") { return "Account identity could not be verified. No other account was substituted." }
            if failure.diagnostic.contains("429") { return "The provider is rate-limiting requests. Wait before refreshing again." }
        }
        if let failure = error as? CodexAuthenticationError {
            switch failure {
            case .needsSignIn, .unauthorized: return "Sign-in required. Select Sign In Again to reconnect this account."
            case .loginTimedOut: return "Sign-in timed out. Start again."
            default: return "Codex sign-in failed. Try again later."
            }
        }
        if let failure = error as? CodexRateLimitClient.ClientError, case .needsSignIn = failure {
            return "Sign-in required. Select Sign In Again to reconnect this account."
        }
        guard let error = error as? Self else { return "The operation failed. Check your connection and try again. Existing data was kept." }
        switch error {
        case .busy: return "Another account operation is finishing. Try again shortly."
        case .signInRequired: return "Sign-in required. Select Sign In Again to reconnect this account."
        case .wrongAccount: return "That is a different account. Sign in with the original account, or use Add Account. Nothing was replaced."
        case .duplicateAccount: return "This account is already linked and shares the same allowance. Select it in the account list."
        case .invalidCode: return "Paste the complete code#state from the browser for this sign-in."
        case .expiredLogin: return "This sign-in has expired. Cancel and start again."
        case .cancelled: return "Sign-in cancelled. Existing accounts are unchanged."
        case .keychain: return "TokenCoffee could not access its account credential in Keychain. No other login was used."
        case let .keychainStatus(operation, status): return "TokenCoffee Keychain \(operation) failed (\(status)). No other account's login was used."
        case .storage: return "Account changes could not be saved. Existing data was kept."
        case .invalidResponse: return "The provider returned an incomplete response. Try signing in again."
        case .http(401), .http(400): return "Authorization expired or was rejected. Sign in again."
        case .http(429): return "The provider is rate-limiting requests. Wait before trying again."
        case .http: return "The provider could not complete the request. Try again later."
        }
    }
}

public struct LinkedAccountLogin: Identifiable, Sendable {
    public let id: UUID
    public let provider: String
    public let url: URL
    public let deviceCode: String?
    public let expiresAt: Date
}

struct ClaudeAccountCredential: Codable, Sendable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
    var needsRefresh: Bool { expiresAt.timeIntervalSinceNow <= 60 }
}

/// The app owns the provider preset, stored representation, and credential transaction.
struct ClaudeAccountOAuth: Sendable {
    typealias Pending = ClaudeAuthorization
    let http: any UsageHTTPClient

    static let configuration = ClaudeOAuthConfiguration(clientID: "9d1c250a-e61b-44d9-88ed-5944d1962f5e", userAgent: "TokenCoffee")
    private var client: ClaudeOAuthClient { ClaudeOAuthClient(configuration: Self.configuration, http: http) }

    func complete(_ pending: Pending, input: String) async throws -> ClaudeAccountCredential {
        try await translated { ClaudeAccountCredential(try await client.complete(pending, input: input)) }
    }
    func refresh(_ credential: ClaudeAccountCredential) async throws -> ClaudeAccountCredential {
        try await translated { ClaudeAccountCredential(try await client.refresh(credential.espresso)) }
    }
    func profile(_ credential: ClaudeAccountCredential) async throws -> NativeUsage.Profile {
        try await translated {
            let profile = try await client.profile(accessToken: credential.accessToken)
            guard let email = profile.email, !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw LinkedAccountError.invalidResponse
            }
            return NativeUsage.Profile(identity: profile.identity, email: email)
        }
    }
    func usage(_ credential: ClaudeAccountCredential) async throws -> ClaudeUsageReading {
        try await translated { try await client.usage(accessToken: credential.accessToken) }
    }
    static func failureCode(in data: Data) -> String? { ClaudeOAuthClient.failureCode(in: data) }

    private func translated<T: Sendable>(_ operation: @Sendable () async throws -> T) async throws -> T {
        do { return try await operation() }
        catch ClaudeOAuthError.invalidCode { throw LinkedAccountError.invalidCode }
        catch ClaudeOAuthError.expiredAuthorization { throw LinkedAccountError.expiredLogin }
        catch ClaudeOAuthError.invalidResponse { throw LinkedAccountError.invalidResponse }
        catch let failure as ClaudeHTTPFailure { throw LinkedAccountError.http(failure.statusCode) }
    }
}

extension ClaudeAuthorization {
    var url: URL { ClaudeOAuthClient(configuration: ClaudeAccountOAuth.configuration).authorizationURL(for: self) }
}

private extension ClaudeAccountCredential {
    init(_ value: ClaudeCredentials) {
        self.init(accessToken: value.accessToken, refreshToken: value.refreshToken, expiresAt: value.expiresAt)
    }
    var espresso: ClaudeCredentials { ClaudeCredentials(accessToken: accessToken, refreshToken: refreshToken, expiresAt: expiresAt) }
}

/// Preserve app diagnostics while the package owns transport policy.
struct LinkedAccountHTTP: UsageHTTPClient {
    private static let logger = Logger(subsystem: "com.pardeike.TokenCoffee", category: "ClaudeAuth")
    private let transport = EphemeralUsageHTTPClient()

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await transport.data(for: request)
        let operation: String?
        switch (request.url?.host, request.url?.path) {
        case ("platform.claude.com", "/v1/oauth/token"): operation = "token"
        case ("api.anthropic.com", "/api/oauth/profile"): operation = "profile"
        case ("api.anthropic.com", "/api/oauth/usage"): operation = "usage"
        default: operation = nil
        }
        if response.statusCode != 200, let operation {
            Self.logger.error("Claude \(operation, privacy: .public) request failed; HTTP \(response.statusCode, privacy: .public); code \(ClaudeOAuthClient.failureCode(in: data) ?? "unknown", privacy: .public)")
        }
        return (data, response)
    }
}

struct ManagedCodexTokens: CodexCredentialStore {
    let reference: LinkedCredentialReference
    let identity: String
    let secrets: any LinkedAccountSecrets
    func load() throws -> CodexCredentials? {
        guard let data = try secrets.read(reference) else { return nil }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let tokens = try decoder.decode(CodexCredentials.self, from: data)
        guard try ScopedCodexTokens.identity(tokens) == identity else { throw LinkedAccountError.wrongAccount }
        return tokens
    }
    func save(_ tokens: CodexCredentials) throws {
        guard try ScopedCodexTokens.identity(tokens) == identity else { throw LinkedAccountError.wrongAccount }
        try secrets.write(Self.encode(tokens), for: reference)
    }
    func delete() throws { try secrets.delete(reference) }
    static func encode(_ tokens: CodexCredentials) throws -> Data {
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(tokens)
    }
}
