//
//  LiveActivityView.swift
//  CareokeWidget
//
//  Lock screen, CarPlay, and Dynamic Island views for live lyrics.
//  This is the PRIMARY lyrics display for CarPlay since WidgetKit
//  timeline entries don't reliably advance on CarPlay OS.

import ActivityKit
import SwiftUI
import WidgetKit

struct LiveActivityView: View {
    let context: ActivityViewContext<CareokeActivityAttributes>

    private var tintColor: Color {
        Color(
            red: context.state.albumColorRed,
            green: context.state.albumColorGreen,
            blue: context.state.albumColorBlue
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Track info header
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(tintColor)
                    .frame(width: 3, height: 24)

                VStack(alignment: .leading, spacing: 1) {
                    Text(context.state.trackName)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                    Text(context.attributes.artistName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "music.mic")
                    .foregroundStyle(tintColor)
            }

            Spacer(minLength: 4)

            // Previous line (dimmed)
            if let prev = context.state.previousLine {
                Text(prev)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.4))
                    .lineLimit(1)
            }

            // Current lyric — large, bold, high contrast
            Text(context.state.currentLine)
                .font(.title3.bold())
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.7)

            // Next line (dimmed)
            if let next = context.state.nextLine {
                Text(next)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.4))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            // Progress bar with album tint
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.15))
                        .frame(height: 3)
                    Capsule()
                        .fill(tintColor)
                        .frame(width: geo.size.width * context.state.progressFraction, height: 3)
                }
            }
            .frame(height: 3)
        }
        .padding(16)
    }
}

// MARK: - Dynamic Island Views

struct CompactLeadingView: View {
    let context: ActivityViewContext<CareokeActivityAttributes>

    var body: some View {
        Image(systemName: "music.mic")
            .foregroundStyle(.green)
    }
}

struct CompactTrailingView: View {
    let context: ActivityViewContext<CareokeActivityAttributes>

    var body: some View {
        Text(context.state.currentLine)
            .font(.caption2)
            .lineLimit(1)
    }
}

struct ExpandedView: View {
    let context: ActivityViewContext<CareokeActivityAttributes>

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(context.state.trackName)
                    .font(.caption)
                Spacer()
                Text(context.attributes.artistName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(context.state.currentLine)
                .font(.headline)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary).frame(height: 3)
                    Capsule().fill(.green).frame(width: geo.size.width * context.state.progressFraction, height: 3)
                }
            }
            .frame(height: 3)
        }
        .padding()
    }
}

struct MinimalView: View {
    var body: some View {
        Image(systemName: "music.mic")
            .foregroundStyle(.green)
    }
}
