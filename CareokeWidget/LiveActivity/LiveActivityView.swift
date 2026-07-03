//
//  LiveActivityView.swift
//  CareokeWidget
//
//  Renders on CarPlay dashboard (via .supplementalActivityFamilies([.small])),
//  iPhone lock screen, and Dynamic Island.
//
//  This is the PRIMARY real-time lyrics display — it updates in sync with
//  ActivityKit's update() calls every 5 seconds, bypassing WidgetKit's
//  CarPlay throttling.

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
        VStack(alignment: .leading, spacing: 0) {
            // ── Header: track + artist (compact) ──
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(tintColor)
                    .frame(width: 3, height: 22)

                VStack(alignment: .leading, spacing: 1) {
                    Text(context.state.trackName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)

                    Text(context.state.artistName)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                }
                Spacer()

                if context.isStale {
                    // Updates stopped (app killed or keep-alive off) — say so
                    // instead of showing silently frozen lyrics. Worded as
                    // state, not an instruction to touch the phone (CarPlay
                    // guideline).
                    Label("Lyrics paused", systemImage: "pause.circle")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.orange)
                        .labelStyle(.titleAndIcon)
                } else if !context.state.isPlaying {
                    Image(systemName: "pause.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }

            Spacer(minLength: 6)

            // ── Lyrics: previous / CURRENT / next ──
            VStack(alignment: .leading, spacing: 4) {
                if let previous = context.state.previousLine {
                    Text(previous)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(.white.opacity(0.3))
                        .lineLimit(1)
                }

                // Current lyric — large, bold, high contrast
                Text(context.state.currentLine)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.65)

                if let next = context.state.nextLine {
                    Text(next)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(.white.opacity(0.3))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 4)

            // Progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.12))
                        .frame(height: 2)
                    Capsule()
                        .fill(tintColor)
                        .frame(width: geo.size.width * context.state.progressFraction, height: 2)
                }
            }
            .frame(height: 2)
        }
        .padding(12)
        .background {
            ZStack {
                Color.black
                RadialGradient(
                    colors: [tintColor.opacity(0.4), tintColor.opacity(0.1), .clear],
                    center: .topLeading,
                    startRadius: 0,
                    endRadius: 250
                )
            }
        }
    }
}

// MARK: - Dynamic Island helpers (unused but kept for future use)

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
                Text(context.state.trackName).font(.caption)
                Spacer()
                Text(context.state.artistName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(context.state.currentLine)
                .font(.headline)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding()
    }
}

struct MinimalView: View {
    var body: some View {
        Image(systemName: "music.mic").foregroundStyle(.green)
    }
}
