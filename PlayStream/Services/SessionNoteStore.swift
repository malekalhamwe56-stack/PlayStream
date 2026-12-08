//
//  SessionNoteStore.swift
//  PlayStream
//

import Combine
import Foundation

/// The words a player can leave about a session. A note is what the player thought
/// of it rather than something measured, so it is kept apart from the record's
/// figures and never goes into the text the Share action gives.
enum SessionNote {
    static let title = "NOTE"
    static let addTitle = "Add a note"
    static let placeholder = "What you made of it"
    static let explanation = "Your own words about this session, kept on this iPhone with it. A note is not something the app measured, so it stays out of the shared summary."

    /// The note as it is kept: trimmed, and nothing at all when there is nothing
    /// but spaces in it.
    static func normalised(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// The notes the player wrote, saved against the session they belong to. Nothing
/// here is a secret, so it stays in UserDefaults rather than the Keychain.
final class SessionNoteStore: ObservableObject {
    @Published private(set) var notes: [UUID: String]

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private static let key = "playstream.sessionNotes"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let stored = try? decoder.decode([UUID: String].self, from: data) {
            notes = stored
        } else {
            notes = [:]
        }
    }

    func note(for sessionID: UUID) -> String? {
        notes[sessionID]
    }

    /// Saves a note, or removes it when the text holds nothing. Only that
    /// session's note is touched.
    func set(_ text: String, for sessionID: UUID) {
        guard let note = SessionNote.normalised(text) else {
            remove(for: sessionID)
            return
        }
        notes[sessionID] = note
        persist()
    }

    func remove(for sessionID: UUID) {
        guard notes[sessionID] != nil else { return }
        notes[sessionID] = nil
        persist()
    }

    private func persist() {
        guard let data = try? encoder.encode(notes) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
