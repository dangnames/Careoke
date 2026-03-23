//
//  LyricLine.swift
//  Careoke
//
//  MARK: - Shared with Widget (duplicated in CareokeWidget target)

import Foundation

struct LyricLine: Codable, Identifiable, Hashable {
    let id: UUID
    let text: String
    /// Millisecond offset from track start when this line begins
    let startMs: Int
    /// Millisecond offset from track start when this line ends
    let endMs: Int

    init(id: UUID = UUID(), text: String, startMs: Int, endMs: Int) {
        self.id = id
        self.text = text
        self.startMs = startMs
        self.endMs = endMs
    }
}
