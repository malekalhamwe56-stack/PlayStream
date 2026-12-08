//
//  SessionSearch.swift
//  PlayStream
//

import Foundation

/// The search that filters the session history as a person types.
///
/// It looks at a session's title and at the console's name, and nothing else, so
/// a session is found by what it was called or by where it ran. Searching only
/// decides which records are read: no record is changed.
enum SessionSearch {
    static func trimmed(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func matches(_ record: SessionRecord, query: String) -> Bool {
        let needle = trimmed(query)
        guard !needle.isEmpty else { return true }

        if record.title.localizedCaseInsensitiveContains(needle) {
            return true
        }
        if record.consoleName.localizedCaseInsensitiveContains(needle) {
            return true
        }
        return false
    }

    /// Keeps the order the records were given in, so a search works with
    /// whichever sort order the history is read in.
    static func filter(_ records: [SessionRecord], query: String) -> [SessionRecord] {
        let needle = trimmed(query)
        guard !needle.isEmpty else { return records }
        return records.filter { matches($0, query: needle) }
    }
}
