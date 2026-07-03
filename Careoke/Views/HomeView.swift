//
//  HomeView.swift
//  Careoke
//

import SwiftUI

struct HomeView: View {
    @Environment(SpotifyPlaybackService.self) private var playbackService
    @Environment(StoreKitManager.self) private var storeKit

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if playbackService.currentState.isPlaying {
                    NowPlayingView()
                } else {
                    notPlayingView
                }
            }
            .navigationTitle("Careoke")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(destination: SettingsView()) {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .onAppear {
                // Polling is managed at the app level — just ensure it's
                // running (never restart: that cancels the in-flight fetch)
                if !playbackService.useMockData {
                    playbackService.ensurePolling()
                }
            }
        }
    }

    private var notPlayingView: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "music.note")
                .font(.system(size: 60))
                .foregroundStyle(.tertiary)

            Text("No Track Playing")
                .font(.title2)
                .foregroundStyle(.secondary)

            Text("Play a song on Spotify and lyrics will appear here and on your widget.")
                .font(.subheadline)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            if playbackService.useMockData {
                Button("Start Demo Playback") {
                    playbackService.startPolling()
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
            }

            if let error = playbackService.error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.top)
            }

            Spacer()
        }
    }
}
