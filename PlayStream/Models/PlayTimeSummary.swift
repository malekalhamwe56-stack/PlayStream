//
//  PlayTimeSummary.swift
//  PlayStream
//

import Foundation

/// The period a play-time summary covers.
enum PlayTimePeriod: String, Codable, CaseIterable, Identifiable {
    case week
    case month
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .week: return "Week"
        case .month: return "Month"
        case .all: return "All"
        }
    }

    var caption: String {
        switch self {
        case .week: return "THIS WEEK"
        case .month: return "THIS MONTH"
        case .all: return "ALL TIME"
        }
    }

    /// The same period, written the way a sentence would begin with it.
    var titleLabel: String {
        switch self {
        case .week: return "This week"
        case .month: return "This month"
        case .all: return "All time"
        }
    }

    /// The period just before this one, for a comparison to name.
    var previousLabel: String {
        switch self {
        case .week: return "last week"
        case .month: return "last month"
        case .all: return ""
        }
    }

    /// The stretch of time this period covers. All time covers everything and
    /// has nothing before it, so it has no interval.
    func dateInterval(now: Date = Date(), calendar: Calendar = .current) -> DateInterval? {
        switch self {
        case .week: return calendar.dateInterval(of: .weekOfYear, for: now)
        case .month: return calendar.dateInterval(of: .month, for: now)
        case .all: return nil
        }
    }

    /// The stretch just before this one, ending where this one starts, so a
    /// session in the current period is never counted again as an earlier one.
    func previousInterval(now: Date = Date(), calendar: Calendar = .current) -> DateInterval? {
        guard let current = dateInterval(now: now, calendar: calendar) else { return nil }

        let component: Calendar.Component = self == .week ? .weekOfYear : .month
        guard let start = calendar.date(byAdding: component, value: -1, to: current.start),
              start < current.start
        else {
            return nil
        }
        return DateInterval(start: start, end: current.start)
    }

    /// Whether a session that started at this date falls in the period. A period
    /// with nothing in it is empty, not a period of zeroes.
    func contains(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard date <= now else { return false }
        guard let interval = dateInterval(now: now, calendar: calendar) else { return true }
        return interval.contains(date)
    }
}

/// One period set against the one before it, so the screen can say whether the
/// play time went up, down or stayed put.
struct PlayTimeComparison: Equatable {
    enum Trend: Equatable {
        case more
        case less
        case same

        var symbolName: String {
            switch self {
            case .more: return "arrow.up.right"
            case .less: return "arrow.down.right"
            case .same: return "equal"
            }
        }
    }

    var period: PlayTimePeriod
    var currentDuration: TimeInterval
    var previousDuration: TimeInterval
    var previousSessionCount: Int

    /// Whole minutes, so a difference of a few seconds reads as the same rather
    /// than as a change too small to see.
    var differenceMinutes: Int {
        Int(((currentDuration - previousDuration) / 60).rounded())
    }

    var trend: Trend {
        if differenceMinutes > 0 { return .more }
        if differenceMinutes < 0 { return .less }
        return .same
    }

    /// "1 h 10 min more than last week", "40 min less than last week", or
    /// "about the same as last week".
    var changeLabel: String {
        switch trend {
        case .same:
            return "about the same as \(period.previousLabel)"
        case .more:
            return "\(PlayTimeSummary.durationLabel(TimeInterval(differenceMinutes) * 60)) more than \(period.previousLabel)"
        case .less:
            return "\(PlayTimeSummary.durationLabel(TimeInterval(-differenceMinutes) * 60)) less than \(period.previousLabel)"
        }
    }

    /// "This week · 3 h 20 min, 1 h 10 min more than last week".
    var line: String {
        "\(period.titleLabel) · \(PlayTimeSummary.durationLabel(currentDuration)), \(changeLabel)"
    }

    /// Nothing to compare when the period has no earlier one to set it against,
    /// or when the earlier one held no session at all.
    static func make(
        records: [SessionRecord],
        period: PlayTimePeriod,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> PlayTimeComparison? {
        guard let earlier = period.previousInterval(now: now, calendar: calendar) else { return nil }

        // A DateInterval counts its end as inside it, and that instant already
        // belongs to the current period.
        let before = records.filter { earlier.contains($0.startedAt) && $0.startedAt < earlier.end }
        guard before.isEmpty == false else { return nil }

        let current = records.filter { period.contains($0.startedAt, now: now, calendar: calendar) }

        return PlayTimeComparison(
            period: period,
            currentDuration: current.reduce(0) { $0 + $1.duration },
            previousDuration: before.reduce(0) { $0 + $1.duration },
            previousSessionCount: before.count
        )
    }
}

/// How much has been played in a period, worked out only from the session
/// records on this iPhone.
struct PlayTimeSummary: Equatable {
    struct ConsoleTotal: Identifiable, Equatable {
        var consoleName: String
        var model: ConsoleModel?
        var duration: TimeInterval
        var sessionCount: Int

        var id: String { consoleName }
    }

    var period: PlayTimePeriod
    var sessionCount: Int
    var totalDuration: TimeInterval
    /// Longest first, so the bar that fills is the console played most.
    var consoles: [ConsoleTotal]

    var isEmpty: Bool {
        sessionCount == 0
    }

    var averageDuration: TimeInterval {
        guard sessionCount > 0 else { return 0 }
        return totalDuration / Double(sessionCount)
    }

    var totalLabel: String {
        Self.durationLabel(totalDuration)
    }

    var summaryLine: String {
        guard sessionCount > 0 else {
            return "Sessions you stream will add up here."
        }
        let sessions = sessionCount == 1 ? "1 session" : "\(sessionCount) sessions"
        return "\(sessions) · \(Self.durationLabel(averageDuration)) on average"
    }

    /// The longest console's time, which the bars are measured against.
    var longestConsoleDuration: TimeInterval {
        consoles.first?.duration ?? 0
    }

    func fraction(for total: ConsoleTotal) -> Double {
        guard longestConsoleDuration > 0 else { return 0 }
        return min(max(total.duration / longestConsoleDuration, 0), 1)
    }

    static func make(
        records: [SessionRecord],
        period: PlayTimePeriod,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> PlayTimeSummary {
        let inPeriod = records.filter { period.contains($0.startedAt, now: now, calendar: calendar) }

        var totals: [String: ConsoleTotal] = [:]
        for record in inPeriod {
            var total = totals[record.consoleName] ?? ConsoleTotal(
                consoleName: record.consoleName,
                model: record.consoleModel,
                duration: 0,
                sessionCount: 0
            )
            total.duration += record.duration
            total.sessionCount += 1
            if total.model == nil {
                total.model = record.consoleModel
            }
            totals[record.consoleName] = total
        }

        let consoles = totals.values.sorted { left, right in
            if left.duration == right.duration {
                return left.consoleName < right.consoleName
            }
            return left.duration > right.duration
        }

        return PlayTimeSummary(
            period: period,
            sessionCount: inPeriod.count,
            totalDuration: inPeriod.reduce(0) { $0 + $1.duration },
            consoles: consoles
        )
    }

    /// "12 h 40 min", "42 min", "1 h", or "< 1 min" for a very short session.
    static func durationLabel(_ duration: TimeInterval) -> String {
        guard duration > 0 else { return "0 min" }

        if duration < 60 { return "< 1 min" }
        let minutes = Int((duration / 60).rounded())
        if minutes < 60 { return "\(minutes) min" }

        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}
