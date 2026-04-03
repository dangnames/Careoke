//
//  CareokeActivityAttributes.swift
//  Careoke
//
//  MARK: - Shared with Widget
//  This file is duplicated in CareokeWidget/LiveActivity/CareokeActivityAttributes.swift
//  Keep both copies in sync.

import ActivityKit
import Foundation

struct CareokeActivityAttributes: ActivityAttributes {
    /// Static data that doesn't change during the activity
    let artistName: String

    /// Dynamic data updated every 5s as lyrics progress
    struct ContentState: Codable, Hashable {
        let previousLine: String?
        let currentLine: String
        let nextLine: String?
        let trackName: String
        let progressFraction: Double
        /// Album-derived tint color (RGB 0-1)
        let albumColorRed: Double
        let albumColorGreen: Double
        let albumColorBlue: Double
    }
}
