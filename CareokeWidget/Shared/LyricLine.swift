//
//  LyricLine.swift
//  CareokeWidget
//
//  MARK: - Shared with main app (duplicated from Careoke target)

import Foundation

struct LyricLine: Codable, Identifiable, Hashable {
    let id: UUID
    let text: String
    let startMs: Int
    let endMs: Int

    init(id: UUID = UUID(), text: String, startMs: Int, endMs: Int) {
        self.id = id
        self.text = text
        self.startMs = startMs
        self.endMs = endMs
    }
}
