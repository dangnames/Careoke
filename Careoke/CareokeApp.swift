//
//  CareokeApp.swift
//  Careoke
//
//  Created by David Kaylor on 3/22/26.
//

import SwiftUI

@main
struct CareokeApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(appState.authService)
                .environment(appState.storeKit)
                .environment(appState.dataStore)
                .environment(appState.playbackService)
                .onOpenURL { url in
                    appState.authService.handleCallback(url: url)
                }
                .onChange(of: appState.authService.isAuthenticated) { _, isAuthed in
                    if isAuthed {
                        // User just logged in — switch to real Spotify
                        appState.playbackService.switchToRealSpotify()
                    }
                }
                .task {
                    await appState.storeKit.listenForTransactions()
                    await appState.storeKit.loadProducts()

                    if appState.authService.isAuthenticated {
                        // Already logged in from a previous session
                        appState.playbackService.switchToRealSpotify()
                    } else {
                        // Write mock data so widget has something before login
                        appState.dataStore.save(MockSpotifyService.playbackState())
                    }
                }
        }
    }
}

/// Bundles all root-level services so they are created once and never re-allocated.
@Observable
final class AppState {
    let authService = SpotifyAuthService()
    let storeKit = StoreKitManager()
    let dataStore = PlaybackDataStore()
    let playbackService: SpotifyPlaybackService

    init() {
        let ps = SpotifyPlaybackService(authService: authService, dataStore: dataStore)
        ps.useMockData = !authService.isAuthenticated
        self.playbackService = ps
    }
}
