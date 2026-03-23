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
                .task {
                    await appState.storeKit.listenForTransactions()
                    await appState.storeKit.loadProducts()
                    // Write initial mock data so widget has something to show
                    appState.dataStore.save(MockSpotifyService.playbackState())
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
