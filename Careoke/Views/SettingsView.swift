//
//  SettingsView.swift
//  Careoke
//

import SwiftUI

struct SettingsView: View {
    @Environment(SpotifyAuthService.self) private var authService
    @Environment(SpotifyPlaybackService.self) private var playbackService
    @Environment(StoreKitManager.self) private var storeKit

    @State private var showSubscription = false
    @AppStorage(AppConstants.keepAliveEnabledKey) private var keepAliveEnabled = true
    // App Group store so the widget and Live Activity read the same offset
    @AppStorage(AppConstants.lyricOffsetMsKey, store: UserDefaults(suiteName: AppConstants.appGroupID))
    private var lyricOffsetMs = 0

    private var lyricOffsetLabel: String {
        if lyricOffsetMs == 0 { return "On time" }
        let seconds = String(format: "%.2f", abs(Double(lyricOffsetMs)) / 1000)
        return lyricOffsetMs > 0 ? "\(seconds)s earlier" : "\(seconds)s later"
    }

    var body: some View {
        List {
            // Account section
            Section("Account") {
                if authService.isAuthenticated {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text("Connected to Spotify")
                    }

                    Button("Disconnect", role: .destructive) {
                        authService.logout()
                        playbackService.stopPolling()
                        LiveActivityManager.shared.stop()
                    }
                } else {
                    HStack {
                        Image(systemName: "xmark.circle")
                            .foregroundStyle(.secondary)
                        Text("Not connected")
                    }
                }
            }

            // Subscription section
            Section("Subscription") {
                HStack {
                    Text("Status")
                    Spacer()
                    Text(storeKit.isPro ? "Pro" : "Free")
                        .foregroundStyle(storeKit.isPro ? .yellow : .secondary)
                        .fontWeight(storeKit.isPro ? .bold : .regular)
                }

                if !storeKit.isPro {
                    Button("Upgrade to Pro") {
                        showSubscription = true
                    }
                    .foregroundStyle(.yellow)
                }

                Button("Restore Purchases") {
                    Task { try? await storeKit.restore() }
                }
            }

            // CarPlay / Live Activity section
            Section {
                if LiveActivityManager.isAvailable {
                    HStack {
                        Image(systemName: LiveActivityManager.shared.isRunning ? "dot.radiowaves.left.and.right" : "circle.dotted")
                            .foregroundStyle(LiveActivityManager.shared.isRunning ? .green : .secondary)
                        Text("Live Activity")
                        Spacer()
                        Text(LiveActivityManager.shared.isRunning ? "Active" : "Not running")
                            .foregroundStyle(.secondary)
                            .font(.subheadline)
                    }

                    Toggle("Keep Lyrics Live in Background", isOn: $keepAliveEnabled)
                        .onChange(of: keepAliveEnabled) { _, enabled in
                            if !enabled {
                                BackgroundKeepAlive.shared.stop()
                            }
                        }

                    if LiveActivityManager.shared.isRunning {
                        Button("Stop Live Activity", role: .destructive) {
                            LiveActivityManager.shared.stop()
                        }
                    }
                } else {
                    Label("Live Activities are disabled in system settings. Enable them in Settings → Careoke to get real-time lyrics on CarPlay.", systemImage: "exclamationmark.triangle")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }
            } header: {
                Text("CarPlay Lyrics")
            } footer: {
                Text("Lyrics on CarPlay update from your phone, so Careoke holds a silent audio session (mixed with Spotify — you won't hear anything) to keep updating while you drive. Turning this off makes lyrics freeze about 30 seconds after you leave the app.")
                    .font(.caption)
            }

            // Lyric timing section
            Section {
                HStack {
                    Button {
                        lyricOffsetMs = max(lyricOffsetMs - 250, -5000)
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.title2)
                    }
                    .buttonStyle(.borderless)

                    Spacer()

                    VStack(spacing: 2) {
                        Text(lyricOffsetLabel)
                            .font(.headline)
                            .monospacedDigit()
                        Text("Lyric timing")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        lyricOffsetMs = min(lyricOffsetMs + 250, 5000)
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                    }
                    .buttonStyle(.borderless)
                }

                if lyricOffsetMs != 0 {
                    Button("Reset to On Time") {
                        lyricOffsetMs = 0
                    }
                }
            } header: {
                Text("Lyric Timing")
            } footer: {
                Text("Adjust in ¼-second steps. If lyrics show up after they're sung, tap + to show them earlier; if they show up too soon, tap −. Applies everywhere: app, widget, and CarPlay.")
                    .font(.caption)
            }
            .onChange(of: lyricOffsetMs) { _, _ in
                playbackService.applyLyricTimingChange()
            }

            // Widget section
            Section {
                Label("Add the Careoke widget to your Home Screen for glanceable lyrics.", systemImage: "widget.small")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Home Screen Widget")
            }

            // Debug section
            Section("Debug") {
                @Bindable var service = playbackService
                Toggle("Use Demo Data", isOn: $service.useMockData)

                HStack {
                    Text("Polling")
                    Spacer()
                    Text(playbackService.currentState.isPlaying ? "Active" : "Idle")
                        .foregroundStyle(.secondary)
                }
            }

            // About section
            Section("About") {
                HStack {
                    Text("Version")
                    Spacer()
                    Text(Bundle.main.appVersionDisplay)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Settings")
        .sheet(isPresented: $showSubscription) {
            SubscriptionView()
        }
    }
}

private extension Bundle {
    var appVersionDisplay: String {
        let version = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}
