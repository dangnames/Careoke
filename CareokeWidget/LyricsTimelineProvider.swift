//
//  LyricsTimelineProvider.swift
//  CareokeWidget
//
//  Reads PlaybackState from App Group and generates timeline entries
//  aligned to lyric transitions for smooth updates.
//
//  IMPORTANT: WidgetKit heavily throttles refresh requests, especially
//  on CarPlay (~60s minimum). We CANNOT rely on frequent refreshes.
//  Instead, we pre-compute an entry for EVERY remaining lyric line in
//  the song so the widget advances entirely on its own. The refresh
//  policy is only used to detect song changes or playback state changes.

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

        guard let state = readPlaybackState(), !state.lyrics.isEmpty else {
            // Nothing to show. Long refresh policy — the app reloads the
            // timeline explicitly when playback starts, so a short interval
            // here just burns WidgetKit's refresh budget while idle.
            let entry = LyricsWidgetEntry.noTrack
            let timeline = Timeline(entries: [entry], policy: .after(now.addingTimeInterval(15 * 60)))
            completion(timeline)
            return
        }

        // Paused: show the current line frozen — not "play a song" — and wait
        // for the app to reload the timeline when playback resumes.
        guard state.isPlaying else {
            let timeline = Timeline(entries: [buildEntry(at: now)], policy: .after(now.addingTimeInterval(15 * 60)))
            completion(timeline)
            return
        }

        // ── Generate an entry for EVERY remaining lyric line in the song ──
        // This is the key insight: we cannot rely on WidgetKit refreshes
        // for lyric-by-lyric updates because CarPlay throttles to ~60s.
        // By pre-computing ALL future entries, the widget advances lyrics
        // entirely on its own without any refresh needed until the song ends.
        var entries: [LyricsWidgetEntry] = []
        // Apply the user's timing offset so pre-computed entries fire at the
        // same shifted times lyricWindow reports.
        let currentProgress = state.estimatedProgressMs(at: now) + PlaybackState.lyricOffsetMs()

        for (index, line) in state.lyrics.enumerated() {
            // Skip lines already in the past (with small buffer for current line)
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

        // Add a "song ended" entry after the last lyric. If the next-song
        // reload gets throttled (background reload budget), the widget can be
        // stranded on this entry — make it say so instead of looking blank;
        // tapping the widget opens the app, which force-reloads on foreground.
        if let lastLyric = state.lyrics.last {
            let endOffsetMs = max(0, lastLyric.endMs - currentProgress)
            let endDate = now.addingTimeInterval(Double(endOffsetMs) / 1000.0 + 1)
            entries.append(LyricsWidgetEntry(
                date: endDate,
                trackName: state.track.name,
                artistName: state.track.artist,
                previousLine: lastLyric.text,
                currentLine: "♪",
                nextLine: "Tap to refresh",
                isPlaying: true,
                albumColor: state.albumColor
            ))
        }

        // Always include a "now" entry at the front
        if entries.isEmpty || (entries.first?.date ?? now) > now {
            entries.insert(buildEntry(at: now), at: 0)
        }

        // ── Refresh policy: ONLY refresh when the song ends ──
        // DO NOT add a short safety-net refresh (e.g. 30s). On CarPlay,
        // every refresh REPLACES the entire pre-computed timeline, and
        // CarPlay's WidgetKit is slow to rebuild — causing the widget to
        // freeze for seconds during each refresh. Let the pre-computed
        // entries advance lyrics autonomously for the entire song.
        // Song changes are handled by the app calling reloadAllTimelines().
        // Refresh at the real song end (unshifted by the lyric offset)
        let remainingMs = state.track.durationMs - state.estimatedProgressMs(at: now)
        let refreshDate = now.addingTimeInterval(Double(remainingMs) / 1000.0 + 2)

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
