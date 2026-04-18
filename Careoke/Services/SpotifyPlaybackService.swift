//
//  SpotifyPlaybackService.swift
//  Careoke
//
//  Polls Spotify's "currently playing" endpoint and writes state
//  to the App Group for the widget to consume.
//  Fetches synced lyrics from LRCLIB (free, open-source).

import Foundation
import UIKit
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

    /// Cache lyrics per Spotify track ID to avoid re-fetching every poll
    private var lyricsCache: [String: [LyricLine]] = [:]
    /// Cache dominant color per album art URL
    private var colorCache: [String: AlbumColor] = [:]
    /// Background task identifier for extended execution
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    /// Track the last song ID and play state so we only reload the widget
    /// timeline on actual changes (song change or play/pause toggle)
    private var lastTrackID: String?
    private var lastIsPlaying: Bool = false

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

    // MARK: - Switch to real Spotify after login

    func switchToRealSpotify() {
        useMockData = false
        mockEngine.stop()
        lastTrackID = nil  // Force widget reload on first real fetch
        startPolling()
    }

    // MARK: - Background Execution

    /// Request extended background execution so polling continues when the app
    /// moves to the background. iOS grants ~30 seconds (sometimes more).
    /// Polling keeps running at 5s intervals during this window.
    /// When time expires, the BGAppRefreshTask fallback takes over.
    func beginBackgroundExecution() {
        guard backgroundTaskID == .invalid else { return }
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "CareokePoll") { [weak self] in
            // iOS is about to suspend us — clean up
            self?.endBackgroundTask()
        }
    }

    func endBackgroundTask() {
        guard backgroundTaskID != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTaskID)
        backgroundTaskID = .invalid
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

            // Widget timeline: only reload on song/playback changes to avoid
            // CarPlay's slow-reload problem. Pre-computed entries advance
            // autonomously on iPhone. (CarPlay will still be ~60s cadence —
            // that's why we use the Live Activity below for real-time.)
            let newTrackID = state.track.spotifyID
            let wasPlaying = lastIsPlaying
            let songChanged = newTrackID != lastTrackID
            let playbackToggled = state.isPlaying != wasPlaying
            lastTrackID = newTrackID
            lastIsPlaying = state.isPlaying

            if songChanged || playbackToggled {
                WidgetCenter.shared.reloadAllTimelines()
            }

            // Live Activity: update EVERY poll (5s). This is the PRIMARY
            // real-time lyrics display on CarPlay dashboard via
            // .supplementalActivityFamilies([.small]). ActivityKit updates
            // are NOT throttled the way WidgetKit timelines are.
            // IMPORTANT: Just call update() — never restart. All dynamic
            // data lives in ContentState, so song changes are just state
            // updates with no flicker.
            LiveActivityManager.update(with: state)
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

        // 401 = token expired, try refresh
        if httpResponse.statusCode == 401 {
            throw SpotifyPlaybackError.apiError(statusCode: 401)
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

        // Fetch synced lyrics from LRCLIB (cached per track)
        let lyrics = await fetchLyrics(
            trackName: trackName,
            artistName: artistName,
            durationSeconds: durationMs / 1000,
            trackID: trackID
        )

        // Extract dominant color from album art (cached per URL)
        let albumColor = await extractAlbumColor(from: artURL)

        return PlaybackState(
            track: track,
            lyrics: lyrics,
            progressMs: progressMs,
            isPlaying: isPlaying,
            updatedAt: .now,
            albumColor: albumColor
        )
    }

    // MARK: - LRCLIB Lyrics Fetching

    /// Fetches synced lyrics from LRCLIB.net — free, open-source, no API key needed.
    /// Returns cached lyrics if we already fetched for this track.
    /// Falls back to plain (unsynced) lyrics if synced aren't available.
    private func fetchLyrics(trackName: String, artistName: String, durationSeconds: Int, trackID: String) async -> [LyricLine] {
        // Return cached lyrics if available
        if let cached = lyricsCache[trackID] {
            return cached
        }

        do {
            let lyrics = try await fetchFromLRCLIB(
                trackName: trackName,
                artistName: artistName,
                durationSeconds: durationSeconds
            )
            lyricsCache[trackID] = lyrics
            return lyrics
        } catch {
            print("LRCLIB lyrics fetch failed: \(error) — showing track info only")
            // Return a single-line fallback so the widget shows something
            let fallback = [
                LyricLine(text: "\(trackName)", startMs: 0, endMs: durationSeconds * 1000)
            ]
            lyricsCache[trackID] = fallback
            return fallback
        }
    }

    private func fetchFromLRCLIB(trackName: String, artistName: String, durationSeconds: Int) async throws -> [LyricLine] {
        var components = URLComponents(string: "https://lrclib.net/api/get")!
        components.queryItems = [
            URLQueryItem(name: "track_name", value: trackName),
            URLQueryItem(name: "artist_name", value: artistName),
            URLQueryItem(name: "duration", value: String(durationSeconds)),
        ]

        guard let url = components.url else { throw LyricsError.invalidURL }

        var request = URLRequest(url: url)
        request.setValue("Careoke/1.0 (https://github.com/careoke)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw LyricsError.notFound
        }

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        // Prefer synced lyrics (LRC format with timestamps)
        if let syncedLyrics = json?["syncedLyrics"] as? String, !syncedLyrics.isEmpty {
            return parseLRC(syncedLyrics)
        }

        // Fall back to plain lyrics (no timestamps — distribute evenly)
        if let plainLyrics = json?["plainLyrics"] as? String, !plainLyrics.isEmpty {
            return distributeEvenly(plainLyrics, durationMs: durationSeconds * 1000)
        }

        throw LyricsError.notFound
    }

    /// Parse LRC format: "[mm:ss.xx] lyric text" into [LyricLine]
    private func parseLRC(_ lrc: String) -> [LyricLine] {
        let pattern = #"\[(\d{2}):(\d{2})\.(\d{2,3})\]\s*(.*)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }

        var lines: [(text: String, startMs: Int)] = []

        for line in lrc.components(separatedBy: .newlines) {
            let range = NSRange(line.startIndex..., in: line)
            guard let match = regex.firstMatch(in: line, range: range) else { continue }

            let minutes = Int((line as NSString).substring(with: match.range(at: 1))) ?? 0
            let seconds = Int((line as NSString).substring(with: match.range(at: 2))) ?? 0
            let centiseconds = Int((line as NSString).substring(with: match.range(at: 3))) ?? 0
            let text = (line as NSString).substring(with: match.range(at: 4)).trimmingCharacters(in: .whitespaces)

            // Skip empty lines (instrumental breaks)
            guard !text.isEmpty else { continue }

            // Convert centiseconds (may be 2 or 3 digits) to milliseconds
            let ms = centiseconds < 100 ? centiseconds * 10 : centiseconds
            let startMs = (minutes * 60 + seconds) * 1000 + ms
            lines.append((text: text, startMs: startMs))
        }

        // Convert to LyricLine with endMs = next line's startMs
        return lines.enumerated().map { index, item in
            let endMs = index < lines.count - 1 ? lines[index + 1].startMs : item.startMs + 5000
            return LyricLine(text: item.text, startMs: item.startMs, endMs: endMs)
        }
    }

    // MARK: - Album Art Color Extraction

    /// Downloads album art and extracts the dominant color, with caching.
    private func extractAlbumColor(from urlString: String?) async -> AlbumColor {
        guard let urlString, let url = URL(string: urlString) else {
            return .defaultColor
        }

        // Return cached color
        if let cached = colorCache[urlString] {
            return cached
        }

        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            guard let image = UIImage(data: data) else { return .defaultColor }
            let color = dominantColor(from: image)
            colorCache[urlString] = color
            return color
        } catch {
            return .defaultColor
        }
    }

    /// Samples pixels from the image to find the dominant vibrant color.
    /// Uses center-weighted sampling and filters out near-gray/near-black/near-white pixels.
    private func dominantColor(from image: UIImage) -> AlbumColor {
        guard let cgImage = image.cgImage else { return .defaultColor }

        // Scale down to 40x40 for fast sampling
        let size = 40
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var pixelData = [UInt8](repeating: 0, count: size * size * 4)
        let context = CGContext(
            data: &pixelData,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))

        // Accumulate color buckets, preferring saturated colors
        var bestR: Double = 0.15, bestG: Double = 0.15, bestB: Double = 0.15
        var bestSaturation: Double = 0

        for y in stride(from: 4, to: size - 4, by: 2) {
            for x in stride(from: 4, to: size - 4, by: 2) {
                let offset = (y * size + x) * 4
                let r = Double(pixelData[offset]) / 255.0
                let g = Double(pixelData[offset + 1]) / 255.0
                let b = Double(pixelData[offset + 2]) / 255.0

                let maxC = max(r, g, b)
                let minC = min(r, g, b)
                let saturation = maxC > 0 ? (maxC - minC) / maxC : 0
                let brightness = maxC

                // Skip near-black, near-white, and desaturated pixels
                guard brightness > 0.15, brightness < 0.9, saturation > 0.2 else { continue }

                // Weight by saturation — prefer vivid colors
                let weight = saturation * (0.5 + brightness * 0.5)
                if weight > bestSaturation {
                    bestSaturation = weight
                    bestR = r
                    bestG = g
                    bestB = b
                }
            }
        }

        return AlbumColor(red: bestR, green: bestG, blue: bestB)
    }

    /// For plain (unsynced) lyrics: distribute lines evenly across the track duration
    private func distributeEvenly(_ plainLyrics: String, durationMs: Int) -> [LyricLine] {
        let lines = plainLyrics.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        guard !lines.isEmpty else { return [] }

        let interval = durationMs / lines.count
        return lines.enumerated().map { index, text in
            LyricLine(
                text: text,
                startMs: index * interval,
                endMs: (index + 1) * interval
            )
        }
    }
}

// MARK: - Error Types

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

private enum LyricsError: Error {
    case invalidURL
    case notFound
}
