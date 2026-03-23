//
//  CareokeWidgetEntryView.swift
//  CareokeWidget
//
//  CarPlay-safe lyrics display: large text, high contrast, minimal info.
//  Designed for glanceability while driving.

import SwiftUI
import WidgetKit

struct CareokeWidgetEntryView: View {
    let entry: LyricsWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // Song title + artist (compact header)
            Text(entry.trackName)
                .font(.caption2)
                .fontWeight(.medium)
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)

            Text(entry.artistName)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.4))
                .lineLimit(1)

            Spacer(minLength: 4)

            // Lyric window: previous / CURRENT / next
            VStack(alignment: .leading, spacing: 4) {
                if let previous = entry.previousLine {
                    Text(previous)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(.white.opacity(0.35))
                        .lineLimit(1)
                }

                // Current lyric — large, bold, high contrast
                Text(entry.currentLine)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)

                if let next = entry.nextLine {
                    Text(next)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(.white.opacity(0.35))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(for: .widget) {
            // Dark gradient — works with CarPlay's removable background
            LinearGradient(
                colors: [Color.black, Color(white: 0.1)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

// MARK: - Previews

#Preview("Playing", as: .systemSmall) {
    CareokeWidget()
} timeline: {
    LyricsWidgetEntry(
        date: .now,
        trackName: "Bohemian Rhapsody",
        artistName: "Queen",
        previousLine: "Is this just fantasy?",
        currentLine: "Caught in a landslide",
        nextLine: "No escape from reality",
        isPlaying: true
    )
}

#Preview("No Track", as: .systemSmall) {
    CareokeWidget()
} timeline: {
    LyricsWidgetEntry.noTrack
}
