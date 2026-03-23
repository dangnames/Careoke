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

            // Widget section
            Section("Widget") {
                Label("Add the Careoke widget to your Home Screen or CarPlay dashboard for glanceable lyrics.", systemImage: "widget.small")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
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
                    Text("1.0.0")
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
