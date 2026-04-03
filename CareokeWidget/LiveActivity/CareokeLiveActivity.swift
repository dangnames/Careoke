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
            // Lock screen / banner / CarPlay
            LiveActivityView(context: context)
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                // Expanded regions
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "music.mic")
                        .foregroundStyle(.green)
                        .font(.title3)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.attributes.artistName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.currentLine)
                        .font(.headline)
                        .lineLimit(2)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    // Progress bar
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.quaternary).frame(height: 3)
                            Capsule().fill(.green).frame(width: geo.size.width * context.state.progressFraction, height: 3)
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
        // Show this Live Activity as a widget on CarPlay dashboard
        .supplementalActivityFamilies([.small])
    }
}
