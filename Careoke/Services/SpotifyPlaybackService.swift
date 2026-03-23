//
//  SpotifyPlaybackService.swift
//  Careoke
//
//  Polls Spotify's "currently playing" endpoint and writes state
//  to the App Group for the widget to consume.

import Foundation
import WidgetKit

@Observable
final class SpotifyPlaybackService {
    private let authService: SpotifyAuthService
    private let dataStore: PlaybackDataStore
    private var pollingTask: Task<Void, Never>?
    private let mockEngine = MockPlaybackEngine()

    private(set) var currentState: PlaybackState = .empty
    private(set) var error: String?

    /// When true, uses mock data instead of Spotify API
    var useMockData = true

    init(authService: SpotifyAuthService, dataStore: PlaybackDataStore) {
        self.authService = authService
        self.dataStore = dataStore
    }

    // MARK: - Polling Control

    func startPolling() {
        stopPolling()

        if useMockData {
            mockEngine.start()
        }

        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.fetchAndUpdate()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
        mockEngine.stop()
    }

    // MARK: - Fetch

    private func fetchAndUpdate() async {
        do {
            let state: PlaybackState

            if useMockData {
                state = mockEngine.buildPlaybackState()
            } else {
                state = try await fetchFromSpotify()
            }

            currentState = state
            dataStore.save(state)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func fetchFromSpotify() async throws -> PlaybackState {
        let token = try await authService.validAccessToken()
        let url = URL(string: "\(AppConstants.spotifyBaseURL)/me/player/currently-playing")!
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw SpotifyPlaybackError.invalidResponse
        }

        // 204 = no track playing
        if httpResponse.statusCode == 204 {
            return .empty
        }

        guard httpResponse.statusCode == 200 else {
            throw SpotifyPlaybackError.apiError(statusCode: httpResponse.statusCode)
        }

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        guard let item = json?["item"] as? [String: Any],
              let trackName = item["name"] as? String,
              let artists = item["artists"] as? [[String: Any]],
              let artistName = artists.first?["name"] as? String,
              let durationMs = item["duration_ms"] as? Int,
              let trackID = item["id"] as? String,
              let progressMs = json?["progress_ms"] as? Int,
              let isPlaying = json?["is_playing"] as? Bool else {
            throw SpotifyPlaybackError.parseError
        }

        let albumArtURL = (item["album"] as? [String: Any])?["images"] as? [[String: Any]]
        let artURL = albumArtURL?.first?["url"] as? String

        let track = SpotifyTrack(
            name: trackName,
            artist: artistName,
            albumArtURL: artURL,
            durationMs: durationMs,
            spotifyID: trackID
        )

        // TODO: Replace with real Musixmatch API integration:
        //   1. Look up lyrics by track name + artist
        //   2. GET https://apic-desktop.musixmatch.com/ws/1.1/macro.subtitles.get
        //      ?format=json&q_track={trackName}&q_artist={artistName}&usertoken={token}
        //   3. Parse subtitle_list → subtitle → subtitle_body (LRC format)
        //   4. Convert LRC timestamps to [LyricLine]
        //
        // For MVP, use mock lyrics for any track:
        let lyrics = MockSpotifyService.lyrics

        return PlaybackState(
            track: track,
            lyrics: lyrics,
            progressMs: progressMs,
            isPlaying: isPlaying,
            updatedAt: .now
        )
    }
}

enum SpotifyPlaybackError: LocalizedError {
    case invalidResponse
    case apiError(statusCode: Int)
    case parseError

    var errorDescription: String? {
        switch self {
        case .invalidResponse: "Invalid response from Spotify"
        case .apiError(let code): "Spotify API error (HTTP \(code))"
        case .parseError: "Failed to parse Spotify response"
        }
    }
}
