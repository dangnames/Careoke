//
//  PlaybackState.swift
//  Careoke
//
//  MARK: - Shared with Widget (duplicated in CareokeWidget target)

import Foundation

/// RGB color components (0–1) extracted from album art, used to tint the widget.
struct AlbumColor: Codable, Hashable {
    let red: Double
    let green: Double
    let blue: Double

    nonisolated static let defaultColor = AlbumColor(red: 0.15, green: 0.15, blue: 0.15)
}

struct PlaybackState: Codable {
    let track: SpotifyTrack
    let lyrics: [LyricLine]
    let progressMs: Int
    let isPlaying: Bool
    let updatedAt: Date
    /// Dominant color from the album art, used to tint widget background
    let albumColor: AlbumColor

    /// Estimate current progress by adding elapsed time since last update
    func estimatedProgressMs(at now: Date = .now) -> Int {
        guard isPlaying else { return progressMs }
        let elapsedMs = Int(now.timeIntervalSince(updatedAt) * 1000)
        return min(progressMs + elapsedMs, track.durationMs)
    }

    /// User-tunable lyric timing offset (Settings → Lyric Timing).
    /// Positive shifts lyrics earlier. Applied to lyric lookup only —
    /// never to the progress bar.
    static func lyricOffsetMs() -> Int {
        UserDefaults(suiteName: AppConstants.appGroupID)?.integer(forKey: AppConstants.lyricOffsetMsKey) ?? 0
    }

    /// Find the index of the lyric line at the given progress
    func currentLyricIndex(at progressMs: Int) -> Int? {
        lyrics.firstIndex { progressMs >= $0.startMs && progressMs < $0.endMs }
    }

    /// Get previous, current, and next lyric lines for display
    func lyricWindow(at now: Date = .now) -> (previous: String?, current: String, next: String?) {
        let progress = estimatedProgressMs(at: now) + Self.lyricOffsetMs()
        guard let index = currentLyricIndex(at: progress) else {
            // Before first lyric or after last
            if let first = lyrics.first, progress < first.startMs {
                return (nil, "...", first.text)
            }
            return (lyrics.last?.text, "...", nil)
        }

        let previous = index > 0 ? lyrics[index - 1].text : nil
        let current = lyrics[index].text
        let next = index < lyrics.count - 1 ? lyrics[index + 1].text : nil
        return (previous, current, next)
    }

    init(track: SpotifyTrack, lyrics: [LyricLine], progressMs: Int, isPlaying: Bool, updatedAt: Date, albumColor: AlbumColor = .defaultColor) {
        self.track = track
        self.lyrics = lyrics
        self.progressMs = progressMs
        self.isPlaying = isPlaying
        self.updatedAt = updatedAt
        self.albumColor = albumColor
    }

    static let empty = PlaybackState(
        track: SpotifyTrack(name: "No Track Playing", artist: "—", durationMs: 0),
        lyrics: [],
        progressMs: 0,
        isPlaying: false,
        updatedAt: .now,
        albumColor: .defaultColor
    )
}
