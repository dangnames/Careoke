//
//  BackgroundRefreshManager.swift
//  Careoke
//
//  Schedules BGAppRefreshTask to periodically fetch Spotify playback
//  and update the widget even when the app is suspended.

import BackgroundTasks
import Foundation
import WidgetKit

enum BackgroundRefreshManager {
    static let taskIdentifier = "dkaylor.Careoke.refresh"

    /// Register the background task handler — call once at app launch
    static func register(authService: SpotifyAuthService, dataStore: PlaybackDataStore) {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else { return }
            handleRefresh(refreshTask, authService: authService, dataStore: dataStore)
        }
    }

    /// Schedule the next background refresh — call after each successful update
    static func scheduleNextRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        // Request refresh in 5 minutes (system may delay further)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 5 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            print("BackgroundRefresh: Failed to schedule: \(error)")
        }
    }

    private static func handleRefresh(
        _ task: BGAppRefreshTask,
        authService: SpotifyAuthService,
        dataStore: PlaybackDataStore
    ) {
        // Schedule the next one immediately
        scheduleNextRefresh()

        let fetchTask = Task {
            do {
                guard authService.isAuthenticated else { return }

                let token = try await authService.validAccessToken()
                let state = try await fetchCurrentPlayback(token: token)

                if let state {
                    dataStore.save(state)
                    // Fallback path: if the keep-alive was disabled or killed,
                    // this at least re-syncs the Live Activity every ~15 min.
                    await MainActor.run {
                        LiveActivityManager.shared.sync(with: state)
                    }
                }
            } catch {
                print("BackgroundRefresh: Fetch failed: \(error)")
            }
        }

        // If the system kills us, cancel the fetch
        task.expirationHandler = {
            fetchTask.cancel()
        }

        // Mark complete when done
        Task {
            _ = await fetchTask.result
            task.setTaskCompleted(success: true)
        }
    }

    /// Lightweight fetch — just get current track + progress, skip lyrics
    /// (lyrics are cached in the playback service when the app is foregrounded)
    private static func fetchCurrentPlayback(token: String) async throws -> PlaybackState? {
        let url = URL(string: "\(AppConstants.spotifyBaseURL)/me/player/currently-playing")!
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else { return nil }
        guard httpResponse.statusCode == 200 else { return nil }

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        guard let item = json?["item"] as? [String: Any],
              let trackName = item["name"] as? String,
              let artists = item["artists"] as? [[String: Any]],
              let artistName = artists.first?["name"] as? String,
              let durationMs = item["duration_ms"] as? Int,
              let trackID = item["id"] as? String,
              let progressMs = json?["progress_ms"] as? Int,
              let isPlaying = json?["is_playing"] as? Bool else {
            return nil
        }

        let track = SpotifyTrack(
            name: trackName,
            artist: artistName,
            durationMs: durationMs,
            spotifyID: trackID
        )

        // Re-use existing lyrics from the last saved state if same track
        let existingState = PlaybackDataStore.readFromAppGroup()
        let lyrics: [LyricLine]
        if existingState?.track.spotifyID == trackID {
            lyrics = existingState?.lyrics ?? []
        } else {
            // New track — provide minimal placeholder; full lyrics load when app opens
            lyrics = [LyricLine(text: trackName, startMs: 0, endMs: durationMs)]
        }

        let albumColor = existingState?.track.spotifyID == trackID
            ? existingState?.albumColor ?? .defaultColor
            : .defaultColor

        return PlaybackState(
            track: track,
            lyrics: lyrics,
            progressMs: progressMs,
            isPlaying: isPlaying,
            updatedAt: .now,
            albumColor: albumColor
        )
    }
}
