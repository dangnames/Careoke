//
//  CareokeActivityAttributes.swift
//  CareokeWidget
//
//  Live Activity attributes for CarPlay real-time lyrics display.
//
//  DESIGN PRINCIPLE: Put ALL dynamic data in ContentState, NOTHING in
//  static attributes. The activity lives for the entire listening session
//  and is only updated (never restarted) — so song changes are just
//  state updates. This avoids flicker and empty-state gaps that killed
//  the previous implementation.

import ActivityKit
import Foundation

struct CareokeActivityAttributes: ActivityAttributes {
    /// Session identifier for debugging. Never changes during the activity.
    let sessionID: String

    /// Dynamic data — EVERYTHING that can change between polls lives here.
    /// ContentState is what `activity.update()` sends.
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
