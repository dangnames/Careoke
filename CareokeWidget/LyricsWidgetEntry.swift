//
//  LyricsWidgetEntry.swift
//  CareokeWidget
//

import WidgetKit

struct LyricsWidgetEntry: TimelineEntry {
    let date: Date
    let trackName: String
    let artistName: String
    let previousLine: String?
    let currentLine: String
    let nextLine: String?
    let isPlaying: Bool
    let albumColor: AlbumColor

    static let placeholder = LyricsWidgetEntry(
        date: .now,
        trackName: "Song Title",
        artistName: "Artist",
        previousLine: "Previous lyric line...",
        currentLine: "Current lyric line",
        nextLine: "Next lyric line...",
        isPlaying: true,
        albumColor: .defaultColor
    )

    static let noTrack = LyricsWidgetEntry(
        date: .now,
        trackName: "Careoke",
        artistName: "Play a song on Spotify",
        previousLine: nil,
        currentLine: "No lyrics yet",
        nextLine: nil,
        isPlaying: false,
        albumColor: .defaultColor
    )
}
