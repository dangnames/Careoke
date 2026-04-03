//
//  LiveActivityManager.swift
//  Careoke
//
//  Manages the Live Activity lifecycle for real-time lyrics on CarPlay,
//  lock screen, and Dynamic Island. This is the PRIMARY mechanism for
//  CarPlay lyrics because WidgetKit timeline entries do NOT reliably
//  advance on CarPlay OS. Live Activities are updated directly via
//  ActivityKit every 5 seconds from the polling loop.

import ActivityKit
import Foundation

enum LiveActivityManager {
    /// The currently running Live Activity, if any
    private(set) static var currentActivity: Activity<CareokeActivityAttributes>?

    /// Start or update the Live Activity with the current playback state.
    /// Called every 5 seconds from SpotifyPlaybackService.
    static func update(with state: PlaybackState) {
        guard state.isPlaying, !state.lyrics.isEmpty else {
            // Not playing — end any active activity
            endActivity()
            return
        }

        let window = state.lyricWindow(at: .now)
        let progressMs = state.estimatedProgressMs(at: .now)
        let fraction = min(1.0, max(0.0, Double(progressMs) / Double(state.track.durationMs)))

        let albumColor = state.albumColor ?? AlbumColor.defaultColor

        let contentState = CareokeActivityAttributes.ContentState(
            previousLine: window.previous,
            currentLine: window.current,
            nextLine: window.next,
            trackName: state.track.name,
            progressFraction: fraction,
            albumColorRed: albumColor.red,
            albumColorGreen: albumColor.green,
            albumColorBlue: albumColor.blue
        )

        if let activity = currentActivity {
            // Update existing activity
            Task {
                await activity.update(
                    ActivityContent(state: contentState, staleDate: Date.now.addingTimeInterval(15))
                )
            }
        } else {
            // Start a new activity
            startActivity(
                artistName: state.track.artist,
                contentState: contentState
            )
        }
    }

    /// Start a new Live Activity
    private static func startActivity(
        artistName: String,
        contentState: CareokeActivityAttributes.ContentState
    ) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            print("LiveActivity: Activities not enabled by user")
            return
        }

        let attributes = CareokeActivityAttributes(artistName: artistName)
        let content = ActivityContent(state: contentState, staleDate: Date.now.addingTimeInterval(15))

        do {
            let activity = try Activity.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
            currentActivity = activity
            print("LiveActivity: Started for \(contentState.trackName)")
        } catch {
            print("LiveActivity: Failed to start: \(error)")
        }
    }

    /// End the current Live Activity (when playback stops or song ends)
    static func endActivity() {
        guard let activity = currentActivity else { return }

        Task {
            let finalState = activity.content.state
            await activity.end(
                ActivityContent(state: finalState, staleDate: nil),
                dismissalPolicy: .immediate
            )
        }
        currentActivity = nil
    }

    /// End and restart the activity (needed when the song changes,
    /// because the artist name is in the static attributes)
    static func restartForNewSong(with state: PlaybackState) {
        endActivity()
        // Small delay to let the old activity dismiss
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            update(with: state)
        }
    }
}
