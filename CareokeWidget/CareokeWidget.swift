//
//  CareokeWidget.swift
//  CareokeWidget
//

import SwiftUI
import WidgetKit

struct CareokeWidget: Widget {
    let kind = AppConstants.widgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: LyricsTimelineProvider()) { entry in
            CareokeWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Careoke Lyrics")
        .description("See synced lyrics from Spotify at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}
