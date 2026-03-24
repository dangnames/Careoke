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
        let now = Date()

        guard let state = readPlaybackState(), state.isPlaying, !state.lyrics.isEmpty else {
            // Not playing — show static entry, check again in 15s
            let entry = LyricsWidgetEntry.noTrack
            let timeline = Timeline(entries: [entry], policy: .after(now.addingTimeInterval(15)))
            completion(timeline)
            return
        }

        // If the data is very stale (>2 minutes), show what we have but
        // request a refresh soon so the widget picks up new App Group data
        let dataAge = now.timeIntervalSince(state.updatedAt)
        let isStale = dataAge > 120

        // ── Generate entries for remaining lyrics in the song ──
        // Pre-compute one entry per lyric transition so the widget keeps
        // advancing even if the app is suspended and can't push updates.
        var entries: [LyricsWidgetEntry] = []
        let currentProgress = state.estimatedProgressMs(at: now)

        for (index, line) in state.lyrics.enumerated() {
            // Skip lines already in the past (with small buffer)
            guard line.startMs >= currentProgress - 500 else { continue }

            let offsetMs = max(0, line.startMs - currentProgress)
            let entryDate = now.addingTimeInterval(Double(offsetMs) / 1000.0)

            // Don't generate entries more than 4 minutes into the future —
            // by then we should have fresh data from the app
            guard entryDate.timeIntervalSince(now) < 240 else { break }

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

        // Determine when to ask WidgetKit for a fresh timeline:
        // - If data is stale: refresh in 15s (try to pick up fresh App Group data)
        // - If song is about to end: refresh when it ends + 3s
        // - Safety net: refresh in 60s max so we catch song changes quickly
        let remainingMs = state.track.durationMs - currentProgress
        let songEndDate = now.addingTimeInterval(Double(remainingMs) / 1000.0 + 3)

        let refreshDate: Date
        if isStale {
            refreshDate = now.addingTimeInterval(15)
        } else {
            refreshDate = min(songEndDate, now.addingTimeInterval(60))
        }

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
