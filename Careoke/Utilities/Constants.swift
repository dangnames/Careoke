//
//  Constants.swift
//  Careoke
//

import Foundation

enum AppConstants {
    // MARK: - App Group
    static let appGroupID = "group.dkaylor.Careoke"

    // MARK: - Spotify
    /// Register your app at https://developer.spotify.com/dashboard
    /// Set redirect URI to: careoke://callback
    static let spotifyClientID = "6e377721fda1467da7bc3cb12c6e7eed"
    static let spotifyRedirectURI = "careoke://callback"
    static let spotifyAuthURL = "https://accounts.spotify.com/authorize"
    static let spotifyTokenURL = "https://accounts.spotify.com/api/token"
    static let spotifyScopes = "user-read-currently-playing user-read-playback-state"
    static let spotifyBaseURL = "https://api.spotify.com/v1"

    // MARK: - Keychain Keys
    static let keychainAccessToken = "spotify_access_token"
    static let keychainRefreshToken = "spotify_refresh_token"
    static let keychainTokenExpiry = "spotify_token_expiry"

    // MARK: - UserDefaults Keys (App Group)
    static let playbackStateKey = "currentPlayback"
    static let dailyTrackCountKey = "dailyTrackCount"
    static let dailyTrackDateKey = "dailyTrackDate"
    /// User-tunable lyric timing offset in ms (positive = show lyrics
    /// earlier). In the App Group so the widget and Live Activity match.
    static let lyricOffsetMsKey = "lyricOffsetMs"

    // MARK: - UserDefaults Keys (standard)
    /// Background keep-alive toggle (Settings → CarPlay Lyrics)
    static let keepAliveEnabledKey = "backgroundKeepAliveEnabled"

    // MARK: - Widget
    static let widgetKind = "CareokeWidget"
    static let widgetRefreshInterval: TimeInterval = 10

    // MARK: - Free Tier Limits
    static let freeTrackLimitPerDay = 3
}
