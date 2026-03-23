//
//  PlaybackState.swift
//  CareokeWidget
//
//  MARK: - Shared with main app (duplicated from Careoke target)

import Foundation

struct PlaybackState: Codable {
    let track: SpotifyTrack
    let lyrics: [LyricLine]
    let progressMs: Int
    let isPlaying: Bool
    let updatedAt: Date

    func estimatedProgressMs(at now: Date = .now) -> Int {
        guard isPlaying else { return progressMs }
        let elapsedMs = Int(now.timeIntervalSince(updatedAt) * 1000)
        return min(progressMs + elapsedMs, track.durationMs)
    }

    func currentLyricIndex(at progressMs: Int) -> Int? {
        lyrics.firstIndex { progressMs >= $0.startMs && progressMs < $0.endMs }
    }

    func lyricWindow(at now: Date = .now) -> (previous: String?, current: String, next: String?) {
        let progress = estimatedProgressMs(at: now)
        guard let index = currentLyricIndex(at: progress) else {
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

    static let empty = PlaybackState(
        track: SpotifyTrack(name: "No Track Playing", artist: "—", durationMs: 0),
        lyrics: [],
        progressMs: 0,
        isPlaying: false,
        updatedAt: .now
    )
}
