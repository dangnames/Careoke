//
//  PlaybackDataStore.swift
//  Careoke
//
//  Bridge between the main app and widget extension via App Group UserDefaults.

import Foundation
import WidgetKit

@Observable
final class PlaybackDataStore {
    private let defaults: UserDefaults?

    private(set) var currentState: PlaybackState = .empty

    init() {
        self.defaults = UserDefaults(suiteName: AppConstants.appGroupID)
        self.currentState = Self.read(from: defaults) ?? .empty
    }

    /// Track ID from the last time we told the widget to reload.
    /// We only reload timelines when the track changes — NOT every 5s poll.
    /// This prevents WidgetKit from throttling us.
    private var lastReloadedTrackID: String?

    // MARK: - Write (called by main app)

    func save(_ state: PlaybackState) {
        let trackChanged = state.track.spotifyID != currentState.track.spotifyID
        let playbackToggled = state.isPlaying != currentState.isPlaying

        currentState = state
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults?.set(data, forKey: AppConstants.playbackStateKey)

        // Only reload the widget timeline when:
        // 1. The track changes (new song = new set of lyrics to schedule)
        // 2. Playback toggled (pause/resume changes timeline behavior)
        // 3. First write for this track (widget needs initial data)
        if trackChanged || playbackToggled || lastReloadedTrackID != state.track.spotifyID {
            lastReloadedTrackID = state.track.spotifyID
            WidgetCenter.shared.reloadTimelines(ofKind: AppConstants.widgetKind)
        }
    }

    // MARK: - Read (called by widget)

    static func read(from defaults: UserDefaults?) -> PlaybackState? {
        guard let data = defaults?.data(forKey: AppConstants.playbackStateKey) else { return nil }
        return try? JSONDecoder().decode(PlaybackState.self, from: data)
    }

    /// Convenience for widget to read from App Group directly
    static func readFromAppGroup() -> PlaybackState? {
        let defaults = UserDefaults(suiteName: AppConstants.appGroupID)
        return read(from: defaults)
    }

    // MARK: - Free Tier Track Counting

    func recordTrackPlay(trackID: String) -> Bool {
        let today = Calendar.current.startOfDay(for: .now)
        let savedDate = defaults?.object(forKey: AppConstants.dailyTrackDateKey) as? Date ?? .distantPast
        let savedDay = Calendar.current.startOfDay(for: savedDate)

        var count: Int
        if savedDay == today {
            count = defaults?.integer(forKey: AppConstants.dailyTrackCountKey) ?? 0
        } else {
            count = 0
            defaults?.set(today, forKey: AppConstants.dailyTrackDateKey)
        }

        count += 1
        defaults?.set(count, forKey: AppConstants.dailyTrackCountKey)
        return count <= AppConstants.freeTrackLimitPerDay
    }
}
