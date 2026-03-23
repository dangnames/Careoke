//
//  NowPlayingView.swift
//  Careoke
//
//  Full-screen karaoke-style lyrics display for the iPhone.

import Combine
import SwiftUI

struct NowPlayingView: View {
    @Environment(SpotifyPlaybackService.self) private var playbackService

    @State private var displayTimer = Timer.publish(every: 0.3, on: .main, in: .common).autoconnect()
    @State private var currentWindow: (previous: String?, current: String, next: String?) = (nil, "...", nil)

    private var state: PlaybackState { playbackService.currentState }

    var body: some View {
        VStack(spacing: 0) {
            // Track info header
            VStack(spacing: 4) {
                Text(state.track.name)
                    .font(.headline)
                    .lineLimit(1)

                Text(state.track.artist)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 16)
            .padding(.horizontal)

            // Progress bar
            GeometryReader { geo in
                let progress = Double(state.estimatedProgressMs()) / Double(max(state.track.durationMs, 1))
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.quaternary)
                        .frame(height: 4)

                    Capsule()
                        .fill(Color.green)
                        .frame(width: geo.size.width * min(progress, 1.0), height: 4)
                }
            }
            .frame(height: 4)
            .padding(.horizontal)
            .padding(.top, 12)

            Spacer()

            // Lyrics display — karaoke style
            VStack(spacing: 16) {
                if let previous = currentWindow.previous {
                    Text(previous)
                        .font(.title3)
                        .foregroundStyle(.secondary.opacity(0.5))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }

                Text(currentWindow.current)
                    .font(.title.bold())
                    .foregroundStyle(.primary)
                    .lineLimit(3)
                    .multilineTextAlignment(.center)
                    .animation(.easeInOut(duration: 0.3), value: currentWindow.current)

                if let next = currentWindow.next {
                    Text(next)
                        .font(.title3)
                        .foregroundStyle(.secondary.opacity(0.5))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 24)

            Spacer()

            // Playback indicator
            HStack(spacing: 8) {
                Image(systemName: state.isPlaying ? "music.note" : "pause.circle")
                    .foregroundStyle(.green)

                Text(state.isPlaying ? "Playing" : "Paused")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if playbackService.useMockData {
                    Text("(Demo)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.bottom, 16)
        }
        .onReceive(displayTimer) { _ in
            currentWindow = state.lyricWindow()
        }
        .onAppear {
            currentWindow = state.lyricWindow()
        }
    }
}
