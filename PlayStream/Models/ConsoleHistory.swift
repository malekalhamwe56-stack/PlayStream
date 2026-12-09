//
//  ConsoleHistory.swift
//  PlayStream
//

import Foundation

/// What one console has played, worked out from the same session records the
/// history holds, so another console's sessions are never counted here.
struct ConsoleHistory: Equatable {
    /// Newest first, the order the screen lists them in.
    var sessions: [SessionRecord]

    var isEmpty: Bool { sessions.isEmpty }
    var sessionCount: Int { sessions.count }

    /// The newest session this console recorded, which is the one the dashboard
    /// names as what it last played. Another console's sessions never reach it,
    /// because `make` leaves them out.
    var lastSession: SessionRecord? { sessions.first }

    var totalDuration: TimeInterval {
        sessions.reduce(0) { $0 + $1.duration }
    }

    var totalLabel: String {
        PlayTimeSummary.durationLabel(totalDuration)
    }

    /// The single longest session, which is the one the record's duration is
    /// always written for.
    var longestSession: SessionRecord? {
        sessions.max { $0.duration < $1.duration }
    }

    var longestLabel: String {
        guard let longestSession else { return "—" }
        return PlayTimeSummary.durationLabel(longestSession.duration)
    }

    var lastPlayedAt: Date? {
        sessions.first?.startedAt
    }

    /// "Today", "Yesterday", "3 days ago", "2 weeks ago" or the date itself.
    /// A console with nothing recorded has nothing to name.
    func lastPlayedLabel(now: Date = Date(), calendar: Calendar = .current) -> String {
        guard let lastPlayedAt else { return "Never" }
        return Self.dayLabel(for: lastPlayedAt, now: now, calendar: calendar)
    }

    /// Whether a record was played on this console. A record written before ids
    /// were kept is matched by the console name it stored, and by its model when
    /// it has one.
    static func matches(
        _ record: SessionRecord,
        consoleID: UUID,
        consoleName: String,
        consoleModel: ConsoleModel?
    ) -> Bool {
        if let recordID = record.consoleID {
            return recordID == consoleID
        }

        guard record.consoleName == consoleName else { return false }
        guard let consoleModel, let recordModel = record.consoleModel else { return true }
        return recordModel == consoleModel
    }

    static func make(
        records: [SessionRecord],
        consoleID: UUID,
        consoleName: String,
        consoleModel: ConsoleModel?
    ) -> ConsoleHistory {
        let sessions = records
            .filter {
                matches(
                    $0,
                    consoleID: consoleID,
                    consoleName: consoleName,
                    consoleModel: consoleModel
                )
            }
            .sorted { $0.startedAt > $1.startedAt }

        return ConsoleHistory(sessions: sessions)
    }

    static func dayLabel(for date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }

        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: date),
            to: calendar.startOfDay(for: now)
        ).day ?? 0

        if days > 1 && days < 7 { return "\(days) days ago" }
        if days == 7 { return "1 week ago" }
        if days > 7 && days < 28 { return "\(days / 7) weeks ago" }

        return dayFormatter.string(from: date)
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()
}
