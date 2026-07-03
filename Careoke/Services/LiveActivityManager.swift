//
//  LiveActivityManager.swift
//  Careoke
//
//  Manages a single long-lived Live Activity for CarPlay lyrics.
//
//  LIFECYCLE:
//  1. First playback poll with lyrics → start activity (adopting any
//     activity left over from a previous app launch instead of stacking
//     a duplicate on top of it)
//  2. Every poll → update activity content immediately, then schedule an
//     update at each upcoming lyric line boundary so lines flip exactly
//     on time — not on the next poll tick. The schedule covers the whole
//     rest of the song, so lyrics keep advancing even if the network
//     drops (tunnels, dead zones); the next successful poll re-syncs it.
//  3. Song change → just another content update (all dynamic data lives
//     in ContentState; attributes never change)
//  4. Session idle / logout → end activity
//
//  This is the PRIMARY real-time lyrics display for CarPlay via
//  .supplementalActivityFamilies([.small]). It only works while the app
//  process is alive — BackgroundKeepAlive keeps it alive during drives.

import ActivityKit
import Foundation

@MainActor
@Observable
final class LiveActivityManager {
    static let shared = LiveActivityManager()

    // MARK: - State

    private var currentActivity: Activity<CareokeActivityAttributes>?
    /// Most recent playback state — line-boundary updates read this at fire
    /// time so they always render from the freshest position estimate.
    private var latestState: PlaybackState?
    /// Fires an activity update at each upcoming lyric line boundary.
    private var scheduleTask: Task<Void, Never>?
    /// Serializes activity.update() calls — a slow update from poll N landing
    /// after poll N+1's would briefly jump lyrics backwards.
    private var updateTask: Task<Void, Never>?

    /// True if Live Activities are enabled by the user in system settings.
    nonisolated static var isAvailable: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    /// True if we currently have a running activity (observable for Settings UI).
    private(set) var isRunning = false

    private init() {}

    // MARK: - Public API

    /// Called after every successful playback poll.
    func sync(with state: PlaybackState) {
        latestState = state

        guard Self.isAvailable else { return }
        guard !state.lyrics.isEmpty, state.track.durationMs > 0 else {
            // Nothing playing (Spotify 204) — keep the activity but stop
            // advancing lines. The idle timeout in SpotifyPlaybackService
            // ends the session if this persists.
            scheduleTask?.cancel()
            return
        }

        ensureActivity(with: state)
        pushUpdate(using: state)
        scheduleLineUpdates(for: state)
    }

    /// Explicitly end the current activity (logout, user request, or
    /// prolonged idle). Never called on transient empty states.
    func stop() {
        scheduleTask?.cancel()
        scheduleTask = nil
        latestState = nil

        // End our activity AND any orphans from previous launches.
        let activities = Activity<CareokeActivityAttributes>.activities
        currentActivity = nil
        isRunning = false
        Task {
            for activity in activities {
                await activity.end(
                    ActivityContent(state: activity.content.state, staleDate: nil),
                    dismissalPolicy: .immediate
                )
            }
        }
    }

    // MARK: - Activity lifecycle

    private func ensureActivity(with state: PlaybackState) {
        if let activity = currentActivity, activity.activityState == .active {
            return
        }

        // Adopt an activity that survived an app relaunch rather than
        // starting a duplicate next to a frozen zombie.
        let existing = Activity<CareokeActivityAttributes>.activities
        if let adopted = existing.first(where: { $0.activityState == .active }) {
            currentActivity = adopted
            isRunning = true
            // End any extra duplicates that may have stacked up.
            for extra in existing where extra.id != adopted.id {
                Task { await extra.end(nil, dismissalPolicy: .immediate) }
            }
            print("LiveActivity: adopted existing session \(adopted.attributes.sessionID)")
            return
        }

        // Start fresh. Note: iOS only allows starting from the foreground;
        // if this fails in the background we retry on a later poll (and
        // succeed next time the user opens the app).
        let attributes = CareokeActivityAttributes(sessionID: UUID().uuidString)
        do {
            let activity = try Activity.request(
                attributes: attributes,
                content: makeContent(from: state),
                pushType: nil
            )
            currentActivity = activity
            isRunning = true
            print("LiveActivity: started session \(attributes.sessionID)")
        } catch {
            isRunning = false
            print("LiveActivity: failed to start: \(error)")
        }
    }

    private func pushUpdate(using state: PlaybackState) {
        guard let activity = currentActivity, activity.activityState == .active else {
            isRunning = false
            return
        }
        let content = makeContent(from: state)
        let previous = updateTask
        updateTask = Task {
            await previous?.value
            await activity.update(content)
        }
    }

    // MARK: - Line-boundary scheduling

    /// Schedule one update at the start of every remaining lyric line (plus
    /// the end of the last line), so the current line flips exactly on time
    /// instead of waiting for the next poll. Recreated on every poll, which
    /// re-anchors the timing to Spotify's reported position.
    private func scheduleLineUpdates(for state: PlaybackState) {
        scheduleTask?.cancel()
        scheduleTask = nil

        guard state.isPlaying else { return }

        var anchorsMs = state.lyrics.map(\.startMs)
        if let last = state.lyrics.last {
            anchorsMs.append(last.endMs)
        }

        // Fire earlier/later by the user's timing offset so the schedule
        // matches what lyricWindow will report at fire time.
        let offsetMs = PlaybackState.lyricOffsetMs()

        scheduleTask = Task { [weak self] in
            for anchorMs in anchorsMs {
                // Fire 80ms past the boundary so the window lands inside the
                // new line, anchored to the poll's position report.
                let fireDate = state.updatedAt.addingTimeInterval(
                    Double(anchorMs - offsetMs - state.progressMs) / 1000.0 + 0.08
                )
                let delay = fireDate.timeIntervalSinceNow
                guard delay > 0 else { continue }

                do {
                    try await Task.sleep(for: .seconds(delay))
                } catch {
                    return // cancelled — a fresh poll rescheduled us
                }
                guard let self, !Task.isCancelled else { return }
                if let latest = self.latestState {
                    self.pushUpdate(using: latest)
                }
            }
        }
    }

    // MARK: - Content

    private func makeContent(from state: PlaybackState) -> ActivityContent<CareokeActivityAttributes.ContentState> {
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
            isPlaying: state.isPlaying,
            albumColorRed: color.red,
            albumColorGreen: color.green,
            albumColorBlue: color.blue
        )

        // If updates stop for 60s (process killed, keep-alive disabled), the
        // system marks the activity stale and the view shows a resync hint
        // instead of silently frozen lyrics.
        return ActivityContent(
            state: contentState,
            staleDate: Date.now.addingTimeInterval(60)
        )
    }
}
