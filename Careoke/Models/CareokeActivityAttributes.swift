//
//  CareokeActivityAttributes.swift
//  Careoke
//
//  MARK: - Shared with Widget
//  Keep in sync with CareokeWidget/LiveActivity/CareokeActivityAttributes.swift
//
//  All dynamic data lives in ContentState so the activity never needs
//  to be restarted — only updated. This is critical for avoiding
//  flicker on CarPlay.

import ActivityKit
import Foundation

struct CareokeActivityAttributes: ActivityAttributes {
    let sessionID: String

    struct ContentState: Codable, Hashable {
        let trackName: String
        let artistName: String
        let previousLine: String?
        let currentLine: String
        let nextLine: String?
        let progressFraction: Double
        let isPlaying: Bool
        let albumColorRed: Double
        let albumColorGreen: Double
        let albumColorBlue: Double
    }
}
