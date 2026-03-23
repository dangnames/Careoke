//
//  MockSpotifyService.swift
//  Careoke
//
//  Provides hardcoded track + lyrics for MVP testing without a Spotify account.

import Foundation

enum MockSpotifyService {
    static let track = SpotifyTrack(
        name: "Bohemian Rhapsody",
        artist: "Queen",
        albumArtURL: nil,
        durationMs: 354_000,
        spotifyID: "mock-bohemian-rhapsody"
    )

    /// Mock synced lyrics with timestamps (milliseconds).
    /// TODO: Replace with real Musixmatch synced lyrics API:
    ///   GET https://apic-desktop.musixmatch.com/ws/1.1/macro.subtitles.get
    ///   ?format=json&q_track=...&q_artist=...&usertoken=...
    static let lyrics: [LyricLine] = [
        LyricLine(text: "Is this the real life?", startMs: 0, endMs: 4_500),
        LyricLine(text: "Is this just fantasy?", startMs: 4_500, endMs: 9_000),
        LyricLine(text: "Caught in a landslide", startMs: 9_000, endMs: 13_000),
        LyricLine(text: "No escape from reality", startMs: 13_000, endMs: 18_000),
        LyricLine(text: "Open your eyes", startMs: 18_000, endMs: 22_000),
        LyricLine(text: "Look up to the skies and see", startMs: 22_000, endMs: 27_000),
        LyricLine(text: "I'm just a poor boy", startMs: 27_000, endMs: 30_000),
        LyricLine(text: "I need no sympathy", startMs: 30_000, endMs: 34_000),
        LyricLine(text: "Because I'm easy come, easy go", startMs: 34_000, endMs: 38_000),
        LyricLine(text: "Little high, little low", startMs: 38_000, endMs: 42_000),
        LyricLine(text: "Any way the wind blows", startMs: 42_000, endMs: 47_000),
        LyricLine(text: "Doesn't really matter to me", startMs: 47_000, endMs: 52_000),
        LyricLine(text: "To me...", startMs: 52_000, endMs: 58_000),
        LyricLine(text: "Mama, just killed a man", startMs: 58_000, endMs: 62_000),
        LyricLine(text: "Put a gun against his head", startMs: 62_000, endMs: 66_000),
        LyricLine(text: "Pulled my trigger, now he's dead", startMs: 66_000, endMs: 70_000),
        LyricLine(text: "Mama, life had just begun", startMs: 70_000, endMs: 75_000),
        LyricLine(text: "But now I've gone and thrown it all away", startMs: 75_000, endMs: 82_000),
    ]

    /// Build a PlaybackState at a given progress point (for previews and testing)
    static func playbackState(progressMs: Int = 0, isPlaying: Bool = true) -> PlaybackState {
        PlaybackState(
            track: track,
            lyrics: lyrics,
            progressMs: progressMs,
            isPlaying: isPlaying,
            updatedAt: .now
        )
    }
}

// MARK: - Mock Playback Engine

/// Simulates Spotify playback by advancing progress over time.
/// Used when no Spotify account is connected.
@Observable
final class MockPlaybackEngine {
    private(set) var isRunning = false
    private var startTime: Date = .now
    private var startProgressMs: Int = 0
    private var timer: Timer?

    var currentProgressMs: Int {
        guard isRunning else { return startProgressMs }
        let elapsed = Int(Date.now.timeIntervalSince(startTime) * 1000)
        let progress = startProgressMs + elapsed
        let duration = MockSpotifyService.track.durationMs
        return progress % duration // Loop playback
    }

    func start(from progressMs: Int = 0) {
        startProgressMs = progressMs
        startTime = .now
        isRunning = true
    }

    func stop() {
        startProgressMs = currentProgressMs
        isRunning = false
    }

    func buildPlaybackState() -> PlaybackState {
        MockSpotifyService.playbackState(
            progressMs: currentProgressMs,
            isPlaying: isRunning
        )
    }
}
