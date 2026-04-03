//
//  CareokeActivityAttributes.swift
//  CareokeWidget
//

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
