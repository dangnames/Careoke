//
//  SpotifyAuthService.swift
//  Careoke
//
//  Handles Spotify OAuth 2.0 PKCE flow and token management.

import AuthenticationServices
import CryptoKit
import Foundation

@Observable
final class SpotifyAuthService {
    private(set) var isAuthenticated = false
    private(set) var accessToken: String?
    private(set) var isLoading = false

    private var refreshToken: String?
    private var tokenExpiry: Date?
    private var codeVerifier: String?
    private var contextProvider: AuthPresentationContext?
    /// Single-flight refresh: the poll loop and background refresh can both
    /// request a token at the same moment — they must share one refresh call,
    /// or the second one submits an already-rotated (invalid) refresh token.
    private var refreshTask: Task<Void, Error>?

    init() {
        loadTokens()
    }

    // MARK: - Public API

    /// Start the OAuth PKCE login flow
    func login() async throws {
        isLoading = true
        defer { isLoading = false }

        let verifier = generateCodeVerifier()
        codeVerifier = verifier
        let challenge = generateCodeChallenge(from: verifier)

        var components = URLComponents(string: AppConstants.spotifyAuthURL)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: AppConstants.spotifyClientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: AppConstants.spotifyRedirectURI),
            URLQueryItem(name: "scope", value: AppConstants.spotifyScopes),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: challenge),
        ]

        guard let authURL = components.url else {
            throw SpotifyAuthError.invalidURL
        }

        let callbackURL = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            let session = ASWebAuthenticationSession(
                url: authURL,
                callback: .customScheme("careoke")
            ) { url, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let url {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(throwing: SpotifyAuthError.noCallback)
                }
            }
            session.prefersEphemeralWebBrowserSession = false

            // Provide a presentation anchor so the auth sheet has a window
            let contextProvider = AuthPresentationContext()
            session.presentationContextProvider = contextProvider
            // Keep a strong reference until the session completes
            self.contextProvider = contextProvider
            session.start()
        }

        guard let code = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "code" })?.value else {
            throw SpotifyAuthError.noAuthCode
        }

        try await exchangeCodeForToken(code: code, verifier: verifier)
    }

    /// Handle the callback URL from Spotify (alternative to ASWebAuthenticationSession callback)
    func handleCallback(url: URL) {
        guard url.scheme == "careoke",
              let code = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                  .queryItems?.first(where: { $0.name == "code" })?.value,
              let verifier = codeVerifier else { return }

        Task {
            try? await exchangeCodeForToken(code: code, verifier: verifier)
        }
    }

    /// Get a valid access token, refreshing if needed
    func validAccessToken() async throws -> String {
        if let expiry = tokenExpiry, Date.now > expiry.addingTimeInterval(-60) {
            if let inFlight = refreshTask {
                try await inFlight.value
            } else {
                let task = Task { try await refreshAccessToken() }
                refreshTask = task
                defer { refreshTask = nil }
                try await task.value
            }
        }
        guard let token = accessToken else {
            throw SpotifyAuthError.notAuthenticated
        }
        return token
    }

    /// Refresh regardless of the stored expiry — used when Spotify returns
    /// 401 for a token we believed was still valid.
    func forceRefresh() async throws {
        if let inFlight = refreshTask {
            try await inFlight.value
            return
        }
        let task = Task { try await refreshAccessToken() }
        refreshTask = task
        defer { refreshTask = nil }
        try await task.value
    }

    func logout() {
        accessToken = nil
        refreshToken = nil
        tokenExpiry = nil
        isAuthenticated = false
        KeychainHelper.delete(forKey: AppConstants.keychainAccessToken)
        KeychainHelper.delete(forKey: AppConstants.keychainRefreshToken)
        KeychainHelper.delete(forKey: AppConstants.keychainTokenExpiry)
    }

    // MARK: - Token Exchange

    private func exchangeCodeForToken(code: String, verifier: String) async throws {
        var request = URLRequest(url: URL(string: AppConstants.spotifyTokenURL)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let body = [
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": AppConstants.spotifyRedirectURI,
            "client_id": AppConstants.spotifyClientID,
            "code_verifier": verifier,
        ]
        request.httpBody = body.map { "\($0.key)=\($0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, _) = try await URLSession.shared.data(for: request)
        let tokenResponse = try JSONDecoder().decode(TokenResponse.self, from: data)
        saveTokens(tokenResponse)
    }

    private func refreshAccessToken() async throws {
        guard let refreshToken else {
            throw SpotifyAuthError.notAuthenticated
        }

        var request = URLRequest(url: URL(string: AppConstants.spotifyTokenURL)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let body = [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": AppConstants.spotifyClientID,
        ]
        request.httpBody = body.map { "\($0.key)=\($0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)

        if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode != 200 {
            // 400 invalid_grant means the refresh token is revoked — the user
            // must reconnect. Anything else (429, 5xx, network) is transient:
            // keep the tokens and let the next poll retry.
            if httpResponse.statusCode == 400,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               json["error"] as? String == "invalid_grant" {
                logout()
                throw SpotifyAuthError.notAuthenticated
            }
            throw SpotifyAuthError.refreshFailed(statusCode: httpResponse.statusCode)
        }

        let tokenResponse = try JSONDecoder().decode(TokenResponse.self, from: data)
        saveTokens(tokenResponse)
    }

    // MARK: - Token Storage

    private func saveTokens(_ response: TokenResponse) {
        accessToken = response.accessToken
        if let refresh = response.refreshToken {
            refreshToken = refresh
        }
        tokenExpiry = Date.now.addingTimeInterval(TimeInterval(response.expiresIn))
        isAuthenticated = true

        KeychainHelper.save(response.accessToken, forKey: AppConstants.keychainAccessToken)
        if let refresh = response.refreshToken {
            KeychainHelper.save(refresh, forKey: AppConstants.keychainRefreshToken)
        }
        KeychainHelper.save(
            String(tokenExpiry!.timeIntervalSince1970),
            forKey: AppConstants.keychainTokenExpiry
        )
    }

    private func loadTokens() {
        accessToken = KeychainHelper.load(forKey: AppConstants.keychainAccessToken)
        refreshToken = KeychainHelper.load(forKey: AppConstants.keychainRefreshToken)
        if let expiryString = KeychainHelper.load(forKey: AppConstants.keychainTokenExpiry),
           let interval = TimeInterval(expiryString) {
            tokenExpiry = Date(timeIntervalSince1970: interval)
        }
        isAuthenticated = accessToken != nil
    }

    // MARK: - PKCE Helpers

    private func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64URLEncoded()
    }

    private func generateCodeChallenge(from verifier: String) -> String {
        let hash = SHA256.hash(data: Data(verifier.utf8))
        return Data(hash).base64URLEncoded()
    }
}

// MARK: - Supporting Types

private struct TokenResponse: Codable {
    let accessToken: String
    let tokenType: String
    let expiresIn: Int
    let refreshToken: String?
    let scope: String?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case refreshToken = "refresh_token"
        case scope
    }
}

enum SpotifyAuthError: LocalizedError {
    case invalidURL
    case noCallback
    case noAuthCode
    case notAuthenticated
    case refreshFailed(statusCode: Int)

    var errorDescription: String? {
        switch self {
        case .invalidURL: "Failed to build Spotify auth URL"
        case .noCallback: "No callback received from Spotify"
        case .noAuthCode: "No authorization code in callback"
        case .notAuthenticated: "Not authenticated with Spotify"
        case .refreshFailed(let code): "Token refresh failed (HTTP \(code)) — will retry"
        }
    }
}

// MARK: - Presentation Context for ASWebAuthenticationSession

private final class AuthPresentationContext: NSObject, ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        // Return the first key window scene's window
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first else {
            return ASPresentationAnchor()
        }
        return window
    }
}

// MARK: - Base64URL Encoding

private extension Data {
    func base64URLEncoded() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
