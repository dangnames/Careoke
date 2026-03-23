//
//  CareokeApp.swift
//  Careoke
//
//  Created by David Kaylor on 3/22/26.
//

import SwiftUI
import UIKit

@main
struct CareokeApp: App {
    @State private var appState = AppState.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Register background refresh handler at launch (before app body is evaluated)
        BackgroundRefreshManager.register(
            authService: AppState.shared.authService,
            dataStore: AppState.shared.dataStore
        )
    }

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
                        appState.playbackService.switchToRealSpotify()
                        BackgroundRefreshManager.scheduleNextRefresh()
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active:
                        // App came to foreground — ensure polling is running
                        appState.playbackService.endBackgroundTask()
                        if appState.authService.isAuthenticated {
                            appState.playbackService.startPolling()
                        }
                    case .background:
                        // App going to background — keep polling alive as long as iOS allows,
                        // then BGAppRefreshTask takes over when we get suspended
                        if appState.authService.isAuthenticated {
                            appState.playbackService.beginBackgroundExecution()
                            BackgroundRefreshManager.scheduleNextRefresh()
                        }
                    default:
                        break
                    }
                }
                .task {
                    await appState.storeKit.listenForTransactions()
                    await appState.storeKit.loadProducts()

                    if appState.authService.isAuthenticated {
                        appState.playbackService.switchToRealSpotify()
                        BackgroundRefreshManager.scheduleNextRefresh()
                    } else {
                        appState.dataStore.save(MockSpotifyService.playbackState())
                    }
                }
        }
    }
}

/// Bundles all root-level services so they are created once and never re-allocated.
@Observable
final class AppState {
    /// Shared instance used by background task registration (before @State is ready)
    static let shared = AppState()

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
