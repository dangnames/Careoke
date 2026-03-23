//
//  Color+Extensions.swift
//  Careoke
//

import SwiftUI

extension Color {
    /// High-contrast palette optimized for CarPlay / driving safety
    enum Careoke {
        static let background = Color.black
        static let currentLyric = Color.white
        static let adjacentLyric = Color.white.opacity(0.45)
        static let trackTitle = Color.white.opacity(0.6)
        static let artistName = Color.white.opacity(0.4)
        static let accent = Color.green // Spotify green
        static let proGold = Color.yellow
    }
}
