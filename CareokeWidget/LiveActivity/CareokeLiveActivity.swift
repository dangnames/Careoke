//
//  CareokeLiveActivity.swift
//  CareokeWidget
//

import ActivityKit
import SwiftUI
import WidgetKit

struct CareokeLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CareokeActivityAttributes.self) { context in
            // This view renders on:
            //   - iPhone lock screen (banner)
            //   - CarPlay dashboard (via .supplementalActivityFamilies below)
            LiveActivityView(context: context)
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "music.mic")
                        .foregroundStyle(.green)
                        .font(.title3)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.artistName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.currentLine)
                        .font(.headline)
                        .lineLimit(2)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.quaternary).frame(height: 3)
                            Capsule()
                                .fill(.green)
                                .frame(width: geo.size.width * context.state.progressFraction, height: 3)
                        }
                    }
                    .frame(height: 3)
                    .padding(.horizontal)
                }
            } compactLeading: {
                Image(systemName: "music.mic")
                    .foregroundStyle(.green)
            } compactTrailing: {
                Text(context.state.currentLine)
                    .font(.caption2)
                    .lineLimit(1)
                    .frame(maxWidth: 80)
            } minimal: {
                Image(systemName: "music.mic")
                    .foregroundStyle(.green)
            }
        }
        // Show this Live Activity on the CarPlay dashboard as a small widget.
        // This is the key API that makes CarPlay render real-time lyrics.
        .supplementalActivityFamilies([.small])
    }
}
