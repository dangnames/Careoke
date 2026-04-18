//
//  LiveActivityView.swift
//  CareokeWidget
//
//  Lock screen and Dynamic Island views for live lyrics.

import ActivityKit
import SwiftUI
import WidgetKit

struct LiveActivityView: View {
    let context: ActivityViewContext<CareokeActivityAttributes>

    var body: some View {
        // Lock screen / banner expanded view
        VStack(alignment: .leading, spacing: 8) {
            // Track info
            HStack {
                Image(systemName: "music.mic")
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.trackName)
                        .font(.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                    Text(context.attributes.artistName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            // Current lyric — large and bold
            Text(context.state.currentLine)
                .font(.title3.bold())
                .lineLimit(2)

            // Next lyric
            if let next = context.state.nextLine {
                Text(next)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            // Progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.quaternary)
                        .frame(height: 3)
                    Capsule()
                        .fill(.green)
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

            // Progress bar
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
