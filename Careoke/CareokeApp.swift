//
//  CareokeApp.swift
//  Careoke
//
//  Created by David Kaylor on 3/22/26.
//

import SwiftUI

@main
struct CareokeApp: App {
    @State private var authService = SpotifyAuthService()
    @State private var storeKit = StoreKitManager()
    @State private var dataStore = PlaybackDataStore()
    @State private var playbackService: SpotifyPlaybackService?

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(authService)
                .environment(storeKit)
                .environment(dataStore)
                .environment(resolvedPlaybackService)
                .onOpenURL { url in
                    authService.handleCallback(url: url)
                }
                .task {
                    await storeKit.listenForTransactions()
                    await storeKit.loadProducts()
                    // Write initial mock data so widget has something to show
                    dataStore.save(MockSpotifyService.playbackState())
                }
        }
    }

    /// Lazily create the playback service (needs authService and dataStore)
    private var resolvedPlaybackService: SpotifyPlaybackService {
        if let existing = playbackService {
            return existing
        }
        let service = SpotifyPlaybackService(authService: authService, dataStore: dataStore)
        service.useMockData = !authService.isAuthenticated
        DispatchQueue.main.async {
            playbackService = service
        }
        return service
    }
}
