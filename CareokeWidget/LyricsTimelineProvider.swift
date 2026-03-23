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
        guard let state = readPlaybackState(), state.isPlaying else {
            // Not playing — show static entry, refresh in 30s
            let entry = LyricsWidgetEntry.noTrack
            let timeline = Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(30)))
            completion(timeline)
            return
        }

        // Generate entries for upcoming lyric transitions
        var entries: [LyricsWidgetEntry] = []
        let now = Date()
        let currentProgress = state.estimatedProgressMs(at: now)

        // Find lyrics that will become current in the next 15 seconds
        let lookAheadMs = currentProgress + 15_000

        for (index, line) in state.lyrics.enumerated() {
            guard line.startMs >= currentProgress, line.startMs <= lookAheadMs else { continue }

            let offsetMs = line.startMs - currentProgress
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

        // Always include a "now" entry if we have none
        if entries.isEmpty {
            entries.append(buildEntry(at: now))
        }

        // Request refresh after the last entry + a small buffer
        let refreshDate = (entries.last?.date ?? now).addingTimeInterval(10)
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
