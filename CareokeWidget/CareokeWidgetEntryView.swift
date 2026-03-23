//
//  CareokeWidgetEntryView.swift
//  CareokeWidget
//
//  CarPlay-safe lyrics display: large text, high contrast, minimal info.
//  Designed for glanceability while driving.
//  Background tinted with album art's dominant color.

import SwiftUI
import WidgetKit

struct CareokeWidgetEntryView: View {
    let entry: LyricsWidgetEntry

    /// Album dominant color as a SwiftUI Color
    private var tintColor: Color {
        Color(
            red: entry.albumColor.red,
            green: entry.albumColor.green,
            blue: entry.albumColor.blue
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            // ── Header: song + artist ──
            HStack(spacing: 6) {
                // Colored accent bar
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(tintColor.opacity(0.9))
                    .frame(width: 3, height: 24)

                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.trackName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)

                    Text(entry.artistName)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 6)

            // ── Lyrics: previous / CURRENT / next ──
            VStack(alignment: .leading, spacing: 5) {
                if let previous = entry.previousLine {
                    Text(previous)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(.white.opacity(0.3))
                        .lineLimit(1)
                }

                // Current lyric — large, bold, high contrast
                Text(entry.currentLine)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.65)

                if let next = entry.nextLine {
                    Text(next)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(.white.opacity(0.3))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)
        }
        .padding(14)
        .containerBackground(for: .widget) {
            // Album-art-tinted gradient background
            ZStack {
                // Base: very dark version of the album color
                Color.black

                // Radial glow from top-leading corner using album color
                RadialGradient(
                    colors: [
                        tintColor.opacity(0.45),
                        tintColor.opacity(0.15),
                        Color.clear
                    ],
                    center: .topLeading,
                    startRadius: 0,
                    endRadius: 250
                )

                // Subtle secondary glow from bottom-trailing
                RadialGradient(
                    colors: [
                        tintColor.opacity(0.2),
                        Color.clear
                    ],
                    center: .bottomTrailing,
                    startRadius: 0,
                    endRadius: 180
                )
            }
        }
    }
}

// MARK: - Previews

#Preview("Playing — Country", as: .systemSmall) {
    CareokeWidget()
} timeline: {
    LyricsWidgetEntry(
        date: .now,
        trackName: "Choosin' Texas",
        artistName: "Ella Langley",
        previousLine: "She's from Texas I can tell by the way",
        currentLine: "He's two steppin' round the room",
        nextLine: "And judgin' by the smile that's written on his face",
        isPlaying: true,
        albumColor: AlbumColor(red: 0.85, green: 0.45, blue: 0.2) // Warm sunset orange
    )
}

#Preview("Playing — Rock", as: .systemSmall) {
    CareokeWidget()
} timeline: {
    LyricsWidgetEntry(
        date: .now,
        trackName: "Bohemian Rhapsody",
        artistName: "Queen",
        previousLine: "Is this just fantasy?",
        currentLine: "Caught in a landslide",
        nextLine: "No escape from reality",
        isPlaying: true,
        albumColor: AlbumColor(red: 0.2, green: 0.4, blue: 0.9) // Cool blue
    )
}

#Preview("No Track", as: .systemSmall) {
    CareokeWidget()
} timeline: {
    LyricsWidgetEntry.noTrack
}
