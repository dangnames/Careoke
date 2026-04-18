//
//  LiveActivityManager.swift
//  Careoke
//
//  Manages a single long-lived Live Activity for CarPlay lyrics.
//
//  LIFECYCLE:
//  1. First playback poll with lyrics → start activity
//  2. Every subsequent poll → update activity (never restart)
//  3. User explicitly stops Spotify → end activity
//  4. Song change → just update, since all data is in ContentState
//
//  This is the PRIMARY real-time lyrics display for CarPlay because
//  the Live Activity UI renders on the CarPlay dashboard via
//  .supplementalActivityFamilies([.small]) without any WidgetKit
//  throttling. Updates via ActivityKit are direct and honor 5s cadence.

import ActivityKit
import Foundation

enum LiveActivityManager {

    // MARK: - State

    private static var currentActivity: Activity<CareokeActivityAttributes>?

    /// True if Live Activities are enabled by the user in system settings.
    static var isAvailable: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    /// True if we currently have a running activity.
    static var isRunning: Bool {
        guard let activity = currentActivity else { return false }
        return activity.activityState == .active
    }

    // MARK: - Public API

    /// Update the Live Activity with current playback state.
    /// Starts a new activity if none exists; otherwise just updates content.
    /// Called every 5 seconds from SpotifyPlaybackService.
    /// CRITICAL: Never ends the activity here — only updates.
    static func update(with state: PlaybackState) {
        guard isAvailable else { return }
        guard state.isPlaying, !state.lyrics.isEmpty else { return }

        let content = makeContent(from: state)

        // Reuse existing activity if it's still active
        if let activity = currentActivity, activity.activityState == .active {
            Task {
                await activity.update(content)
            }
            return
        }

        // Otherwise start a new one
        startActivity(content: content)
    }

    /// Explicitly end the current activity (e.g. user logged out,
    /// or a long period of no playback). This is the ONLY place that
    /// dismisses the activity — never call this on transient empty states.
    static func stop() {
        guard let activity = currentActivity else { return }
        let finalState = activity.content.state
        Task {
            await activity.end(
                ActivityContent(state: finalState, staleDate: nil),
                dismissalPolicy: .immediate
            )
        }
        currentActivity = nil
    }

    // MARK: - Private

    private static func startActivity(content: ActivityContent<CareokeActivityAttributes.ContentState>) {
        let attributes = CareokeActivityAttributes(sessionID: UUID().uuidString)

        do {
            let activity = try Activity.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
            currentActivity = activity
            print("LiveActivity: Started session \(attributes.sessionID)")
        } catch {
            print("LiveActivity: Failed to start: \(error)")
        }
    }

    private static func makeContent(from state: PlaybackState) -> ActivityContent<CareokeActivityAttributes.ContentState> {
        let window = state.lyricWindow(at: .now)
        let progressMs = state.estimatedProgressMs(at: .now)
        let fraction = state.track.durationMs > 0
            ? min(1.0, max(0.0, Double(progressMs) / Double(state.track.durationMs)))
            : 0.0

        let color = state.albumColor

        let contentState = CareokeActivityAttributes.ContentState(
            trackName: state.track.name,
            artistName: state.track.artist,
            previousLine: window.previous,
            currentLine: window.current,
            nextLine: window.next,
            progressFraction: fraction,
            albumColorRed: color.red,
            albumColorGreen: color.green,
            albumColorBlue: color.blue
        )

        // Long staleDate (2 minutes) prevents the system from marking the
        // activity stale during brief update gaps (backgrounded app,
        // network hiccup). We update every 5s anyway.
        return ActivityContent(
            state: contentState,
            staleDate: Date.now.addingTimeInterval(120)
        )
    }
}
