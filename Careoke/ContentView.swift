//
//  ContentView.swift
//  Careoke
//
//  Created by David Kaylor on 3/22/26.
//

import SwiftUI

struct ContentView: View {
    @Environment(SpotifyAuthService.self) private var authService

    var body: some View {
        Group {
            if authService.isAuthenticated {
                TabView {
                    Tab("Now Playing", systemImage: "music.note") {
                        HomeView()
                    }
                    Tab("Settings", systemImage: "gearshape") {
                        NavigationStack {
                            SettingsView()
                        }
                    }
                }
                .tint(.green)
            } else {
                LoginView()
            }
        }
    }
}

#Preview {
    ContentView()
        .environment(SpotifyAuthService())
        .environment(StoreKitManager())
        .environment(PlaybackDataStore())
        .environment(SpotifyPlaybackService(
            authService: SpotifyAuthService(),
            dataStore: PlaybackDataStore()
        ))
}
