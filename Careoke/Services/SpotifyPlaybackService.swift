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
    /// Track the last song ID for seek detection
    private var lastTrackID: String?
    /// Last time Spotify reported actively playing — drives the idle timeout
    /// that releases the keep-alive session and ends the Live Activity.
    private var lastPlayingAt: Date = .distantPast
    /// Consecutive fetch failures, surfaced in Settings for diagnosis.
    private(set) var consecutiveFailures = 0

    /// End the session after this long with nothing playing.
    private static let idleTimeout: TimeInterval = 10 * 60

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
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    /// Start polling only if it isn't already running. Views call this on
    /// appearance — a full startPolling() there cancelled the in-flight fetch
    /// on every tab switch, surfacing spurious cancellation errors.
    func ensurePolling() {
        guard pollingTask == nil else { return }
        startPolling()
    }

    func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
        mockEngine.stop()
        BackgroundKeepAlive.shared.stop()
    }

    /// Called when the user changes the lyric timing offset in Settings.
    /// Re-anchors the Live Activity's line schedule and rebuilds the widget
    /// timeline (foreground reloads don't count against WidgetKit's budget).
    func applyLyricTimingChange() {
        LiveActivityManager.shared.sync(with: currentState)
        WidgetCenter.shared.reloadTimelines(ofKind: AppConstants.widgetKind)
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

            let previousState = currentState
            currentState = state
            dataStore.save(state)
            error = nil
            consecutiveFailures = 0

            // Widget timeline reloads on song/playback changes happen inside
            // dataStore.save — exactly ONE reload request per change. From
            // the background these count against WidgetKit's limited daily
            // budget, so never issue duplicates: a long listening session
            // was exhausting the budget, after which song changes stopped
            // reaching the widget entirely.
            let newTrackID = state.track.spotifyID
            let songChanged = newTrackID != lastTrackID
            // Scrubbing within a track invalidates the widget's pre-computed
            // entries: reload when reported progress jumps >4s from projection
            // (dataStore can't detect this — it has no previous estimate).
            let seeked = !songChanged && state.isPlaying
                && previousState.track.spotifyID == newTrackID
                && abs(state.progressMs - previousState.estimatedProgressMs(at: state.updatedAt)) > 4000
            lastTrackID = newTrackID

            if seeked {
                WidgetCenter.shared.reloadTimelines(ofKind: AppConstants.widgetKind)
            }

            // Live Activity: the PRIMARY real-time lyrics display on the
            // CarPlay dashboard. sync() updates content immediately AND
            // schedules an update at every upcoming lyric line boundary, so
            // lines flip on time instead of on the next poll tick.
            await MainActor.run {
                LiveActivityManager.shared.sync(with: state)
            }

            // Keep-alive: while Spotify is actively playing, hold a silent
            // mixed audio session so iOS doesn't suspend us mid-drive —
            // suspension is what froze CarPlay lyrics after ~30s in the
            // background. Released after a period of no playback.
            if state.isPlaying {
                lastPlayingAt = .now
                if !useMockData {
                    BackgroundKeepAlive.shared.start()
                }
            } else if Date.now.timeIntervalSince(lastPlayingAt) > Self.idleTimeout {
                BackgroundKeepAlive.shared.stop()
                await MainActor.run {
                    if LiveActivityManager.shared.isRunning {
                        LiveActivityManager.shared.stop()
                    }
                }
            }
        } catch is CancellationError {
            // Polling was restarted/stopped mid-fetch — not an error.
        } catch let urlError as URLError where urlError.code == .cancelled {
            // Same, surfaced through URLSession.
        } catch {
            self.error = error.localizedDescription
            consecutiveFailures += 1
            // Do NOT tear anything down on transient errors: the Live
            // Activity's line schedule keeps lyrics advancing from the last
            // known position (tunnels, dead zones) until polling recovers.
        }
    }

    private func fetchFromSpotify(allowRetryOn401: Bool = true) async throws -> PlaybackState {
        let token = try await authService.validAccessToken()
        let url = URL(string: "\(AppConstants.spotifyBaseURL)/me/player/currently-playing")!
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        // Anchor for all lyric timing: progress_ms is only accurate as of THIS
        // moment. The lyrics/artwork fetches below can take seconds on a new
        // track, and stamping updatedAt after them made every song start late.
        let fetchedAt = Date.now

        guard let httpResponse = response as? HTTPURLResponse else {
            throw SpotifyPlaybackError.invalidResponse
        }

        // 204 = no track playing
        if httpResponse.statusCode == 204 {
            return .empty
        }

        // 401 despite a "valid" token means our stored expiry is wrong or the
        // token was revoked server-side. Force one refresh and retry — without
        // this, a bad expiry date meant polling 401'd silently forever.
        if httpResponse.statusCode == 401 {
            guard allowRetryOn401 else {
                throw SpotifyPlaybackError.apiError(statusCode: 401)
            }
            try await authService.forceRefresh()
            return try await fetchFromSpotify(allowRetryOn401: false)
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
            updatedAt: fetchedAt,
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

    /// Parse LRC format into [LyricLine].
    /// Handles the full common syntax: multiple timestamps per line for
    /// repeated lyrics ("[01:10.00][02:30.00]same chorus line"), optional
    /// fractional seconds, out-of-order input (sorted before computing end
    /// times), and empty-text lines, which LRC uses to mark instrumental
    /// breaks (shown as "♪").
    private func parseLRC(_ lrc: String) -> [LyricLine] {
        let timestampPattern = #"\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?\]"#
        guard let regex = try? NSRegularExpression(pattern: timestampPattern) else { return [] }

        var stamped: [(text: String, startMs: Int)] = []

        for rawLine in lrc.components(separatedBy: .newlines) {
            let nsLine = rawLine as NSString
            let matches = regex.matches(in: rawLine, range: NSRange(location: 0, length: nsLine.length))
            // Metadata tags like [ar:Artist] don't match the numeric pattern
            guard let lastMatch = matches.last else { continue }

            let text = nsLine.substring(from: lastMatch.range.location + lastMatch.range.length)
                .trimmingCharacters(in: .whitespaces)

            for match in matches {
                let minutes = Int(nsLine.substring(with: match.range(at: 1))) ?? 0
                let seconds = Int(nsLine.substring(with: match.range(at: 2))) ?? 0
                var fractionMs = 0
                if match.range(at: 3).location != NSNotFound {
                    let fraction = nsLine.substring(with: match.range(at: 3))
                    let value = Int(fraction) ?? 0
                    switch fraction.count {
                    case 1: fractionMs = value * 100
                    case 2: fractionMs = value * 10
                    default: fractionMs = value
                    }
                }
                let startMs = (minutes * 60 + seconds) * 1000 + fractionMs
                stamped.append((text: text.isEmpty ? "♪" : text, startMs: startMs))
            }
        }

        // Repeated-timestamp expansion breaks ordering (and LRCLIB doesn't
        // guarantee it anyway); unsorted lines produce endMs < startMs, which
        // makes them undisplayable.
        stamped.sort { $0.startMs < $1.startMs }

        // Collapse runs of instrumental markers into one
        var lines: [(text: String, startMs: Int)] = []
        for item in stamped {
            if item.text == "♪", lines.last?.text == "♪" { continue }
            lines.append(item)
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
            // Pixel scanning off the main actor — the poll loop runs on it
            // (project-default MainActor isolation).
            let color = await Task.detached(priority: .utility) {
                Self.dominantColor(from: image)
            }.value
            colorCache[urlString] = color
            return color
        } catch {
            return .defaultColor
        }
    }

    /// Samples pixels from the image to find the dominant vibrant color.
    /// Uses center-weighted sampling and filters out near-gray/near-black/near-white pixels.
    nonisolated private static func dominantColor(from image: UIImage) -> AlbumColor {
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
