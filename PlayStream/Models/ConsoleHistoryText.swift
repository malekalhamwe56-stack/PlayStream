//
//  ConsoleHistoryText.swift
//  PlayStream
//

import Foundation

/// One console's history as the plain text its Share action hands out.
///
/// Every line comes from the same session records the screen lists: nothing is
/// added and nothing is measured here. A session record holds no account data, no
/// pairing key and no note, so none of that can be in the text.
enum ConsoleHistoryText {
    static func make(
        consoleName: String,
        history: ConsoleHistory,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        lines(consoleName: consoleName, history: history, now: now, calendar: calendar)
            .joined(separator: "\n")
    }

    /// The console and what was played on it, then one line per session, newest
    /// first. A console with nothing recorded says so instead of listing nothing.
    static func lines(
        consoleName: String,
        history: ConsoleHistory,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [String] {
        guard !history.isEmpty else {
            return ["\(consoleName) has no session recorded on this iPhone."]
        }

        let sessions = history.sessionCount == 1 ? "1 session" : "\(history.sessionCount) sessions"

        return [
            "\(consoleName) — \(history.totalLabel) on \(sessions)",
            "Last played \(history.lastPlayedLabel(now: now, calendar: calendar)) · longest session \(history.longestLabel)",
            ""
        ] + history.sessions.map { record in
            "\(record.title) — \(record.whenLabel)"
        }
    }
}
