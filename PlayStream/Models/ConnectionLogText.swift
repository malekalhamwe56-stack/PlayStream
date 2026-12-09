//
//  ConnectionLogText.swift
//  PlayStream
//

import Foundation

/// The Connection log as the plain text its Share action hands out.
///
/// Every line comes from the entries the log keeps, newest first, and nothing is
/// measured here. An entry holds a console's name, its route, what the probe
/// measured and the first failed check, never a credential or a pairing key, so
/// none of that can be in the text.
enum ConnectionLogText {
    static func make(
        entries: [ConnectionLogEntry],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        lines(entries: entries, now: now, calendar: calendar)
            .joined(separator: "\n")
    }

    /// One block per check, newest first. An empty log says so instead of listing
    /// nothing.
    static func lines(
        entries: [ConnectionLogEntry],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [String] {
        guard !entries.isEmpty else {
            return ["No connection check has been kept on this iPhone."]
        }

        var lines = ["PlayStream connection log", ""]
        for entry in entries {
            lines.append("\(entry.consoleName) — \(entry.whenLabel(at: now, calendar: calendar))")
            lines.append("Route: \(entry.routeLabel)")
            lines.append("Round trip: \(DiagnosticsReport.milliseconds(entry.roundTrip))")
            lines.append("Verdict: \(entry.verdict.title)")
            if let failure = entry.failure {
                lines.append("First failed check: \(failure)")
            }
            lines.append("")
        }
        return lines
    }
}
