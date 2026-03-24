//
//  LyricsTimelineProvider.swift
//  CareokeWidget
//
//  Reads PlaybackState from App Group and generates timeline entries
//  aligned to lyric transitions for smooth updates.

import WidgetKit
import Foundation

struct LyricsTimelineProvider: TimelineProvider {
    typealias Entry = LyricsWidgetEntry

    // MARK: - Placeholder (shown while widget loads)

    func placeholder(in context: Context) -> LyricsWidgetEntry {
        .placeholder
    }

    // MARK: - Snapshot (shown in widget gallery)

    func getSnapshot(in context: Context, completion: @escaping (LyricsWidgetEntry) -> Void) {
        if context.isPreview {
            completion(.placeholder)
            return
        }
        let entry = buildEntry(at: .now)
        completion(entry)
    }

    // MARK: - Timeline

    func getTimeline(in context: Context, completion: @escaping (Timeline<LyricsWidgetEntry>) -> Void) {
        guard let state = readPlaybackState(), state.isPlaying, !state.lyrics.isEmpty else {
            // Not playing — show static entry, check again in 30s
            let entry = LyricsWidgetEntry.noTrack
            let timeline = Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(30)))
            completion(timeline)
            return
        }

        // ── Generate entries for ALL remaining lyrics in the song ──
        // This makes the widget self-sufficient: even if the app gets
        // suspended, lyrics keep advancing based on pre-computed times.
        var entries: [LyricsWidgetEntry] = []
        let now = Date()
        let currentProgress = state.estimatedProgressMs(at: now)

        for (index, line) in state.lyrics.enumerated() {
            // Skip lines already in the past
            guard line.startMs >= currentProgress - 500 else { continue }

            let offsetMs = max(0, line.startMs - currentProgress)
            let entryDate = now.addingTimeInterval(Double(offsetMs) / 1000.0)

            let previous = index > 0 ? state.lyrics[index - 1].text : nil
            let next = index < state.lyrics.count - 1 ? state.lyrics[index + 1].text : nil

            entries.append(LyricsWidgetEntry(
                date: entryDate,
                trackName: state.track.name,
                artistName: state.track.artist,
                previousLine: previous,
                currentLine: line.text,
                nextLine: next,
                isPlaying: true,
                albumColor: state.albumColor
            ))
        }

        // Always include a "now" entry
        if entries.isEmpty {
            entries.append(buildEntry(at: now))
        }

        // Calculate when the song ends, then refresh to pick up the next track
        let remainingMs = state.track.durationMs - currentProgress
        let songEndDate = now.addingTimeInterval(Double(remainingMs) / 1000.0 + 5)

        // Refresh when the song should be over (to pick up the next track),
        // or in 5 minutes max (whichever is sooner) as a safety net
        let maxRefresh = now.addingTimeInterval(300)
        let refreshDate = min(songEndDate, maxRefresh)

        let timeline = Timeline(entries: entries, policy: .after(refreshDate))
        completion(timeline)
    }

    // MARK: - Helpers

    private func readPlaybackState() -> PlaybackState? {
        let defaults = UserDefaults(suiteName: AppConstants.appGroupID)
        guard let data = defaults?.data(forKey: AppConstants.playbackStateKey) else { return nil }
        return try? JSONDecoder().decode(PlaybackState.self, from: data)
    }

    private func buildEntry(at date: Date) -> LyricsWidgetEntry {
        guard let state = readPlaybackState() else { return .noTrack }
        let window = state.lyricWindow(at: date)
        return LyricsWidgetEntry(
            date: date,
            trackName: state.track.name,
            artistName: state.track.artist,
            previousLine: window.previous,
            currentLine: window.current,
            nextLine: window.next,
            isPlaying: state.isPlaying,
            albumColor: state.albumColor
        )
    }
}
