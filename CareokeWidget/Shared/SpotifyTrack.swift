//
//  SpotifyTrack.swift
//  CareokeWidget
//
//  MARK: - Shared with main app (duplicated from Careoke target)

import Foundation

struct SpotifyTrack: Codable, Hashable {
    let name: String
    let artist: String
    let albumArtURL: String?
    let durationMs: Int
    let spotifyID: String

    init(name: String, artist: String, albumArtURL: String? = nil, durationMs: Int, spotifyID: String = UUID().uuidString) {
        self.name = name
        self.artist = artist
        self.albumArtURL = albumArtURL
        self.durationMs = durationMs
        self.spotifyID = spotifyID
    }
}
