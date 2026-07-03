//
//  Constants.swift
//  CareokeWidget
//
//  MARK: - Shared with main app (subset needed by widget)

import Foundation

enum AppConstants {
    static let appGroupID = "group.dkaylor.Careoke"
    static let playbackStateKey = "currentPlayback"
    static let widgetKind = "CareokeWidget"
    /// User-tunable lyric timing offset in ms (positive = show lyrics
    /// earlier). Written by the app's Settings screen.
    static let lyricOffsetMsKey = "lyricOffsetMs"
}
