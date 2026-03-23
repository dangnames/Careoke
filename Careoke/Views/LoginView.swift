//
//  LoginView.swift
//  Careoke
//

import SwiftUI

struct LoginView: View {
    @Environment(SpotifyAuthService.self) private var authService

    @State private var errorMessage: String?
    @State private var showMockMode = false

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            // Branding
            Image(systemName: "music.mic")
                .font(.system(size: 80))
                .foregroundStyle(.green)

            Text("Careoke")
                .font(.largeTitle.bold())

            Text("Synced lyrics on your CarPlay dashboard")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Spacer()

            // Spotify Login
            Button {
                Task {
                    do {
                        try await authService.login()
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.right.circle.fill")
                    Text("Connect Spotify")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .disabled(authService.isLoading)

            // Demo mode for testing without Spotify
            Button("Try Demo Mode") {
                showMockMode = true
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Spacer()
        }
        .padding(.horizontal, 32)
        .sheet(isPresented: $showMockMode) {
            DemoModeSheet()
        }
    }
}

/// Simple sheet explaining demo mode
private struct DemoModeSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: "play.circle")
                    .font(.system(size: 60))
                    .foregroundStyle(.green)

                Text("Demo Mode")
                    .font(.title2.bold())

                Text("Uses mock lyrics data so you can test the widget without a Spotify account. Add the Careoke widget to your home screen to see it in action.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)

                Spacer()
            }
            .padding(32)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    LoginView()
        .environment(SpotifyAuthService())
}
