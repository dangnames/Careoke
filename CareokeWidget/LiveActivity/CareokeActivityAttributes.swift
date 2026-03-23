//
//  CareokeActivityAttributes.swift
//  CareokeWidget
//

import ActivityKit
import Foundation

struct CareokeActivityAttributes: ActivityAttributes {
    /// Static data that doesn't change during the activity
    let artistName: String

    /// Dynamic data updated as lyrics progress
    struct ContentState: Codable, Hashable {
        let currentLine: String
        let nextLine: String?
        let trackName: String
        let progressFraction: Double
    }
}
