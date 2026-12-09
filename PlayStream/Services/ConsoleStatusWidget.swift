//
//  ConsoleStatusWidget.swift
//  PlayStream
//

import Foundation
import WidgetKit

/// The names the app and its widget share.
///
/// The widget is a separate process, so the two sides agree on an App Group, on
/// the widget's kind and on the shape of the small status snapshot in the shared
/// container. The widget keeps its own copy of the shape, because it cannot link
/// this target's code.
enum ConsoleStatusWidget {
    static let appGroup = "group.com.organizationName.PlayStream.shared"
    static let kind = "com.organizationName.PlayStream.playstreamwidgetextension.widget"
    static let statusKey = "consoleStatus"

    /// The second widget shows the recent sessions, so it has its own kind and
    /// its own key in the same shared container.
    static let sessionsKind = "com.organizationName.PlayStream.playstreamwidgetextension.sessions"
    static let sessionsKey = "recentSessions"

    /// How many sessions the sessions widget has room for.
    static let sessionsShown = 3

    /// The third widget shows the weekly goal, so it has its own kind and its
    /// own key in the same shared container.
    static let goalKind = "com.organizationName.PlayStream.playstreamwidgetextension.goal"
    static let goalKey = "playTimeGoal"

    /// A figure older than this is not shown, because the console may have gone
    /// since; the widget says "Not checked" instead of an old number.
    static let staleAfter: TimeInterval = 15 * 60
}

/// One session as the sessions widget reads it. It is written from a record the
/// player saved, so it can never be a session the history does not have.
struct WidgetSessionSnapshot: Codable, Equatable, Identifiable {
    var id: UUID
    var title: String
    var consoleName: String
    var startedAt: Date
    var duration: TimeInterval

    var whenLabel: String {
        let calendar = Calendar.current
        let time = Self.timeFormatter.string(from: startedAt)
        if calendar.isDateInToday(startedAt) { return "Today \(time)" }
        if calendar.isDateInYesterday(startedAt) { return "Yesterday \(time)" }
        return Self.dayFormatter.string(from: startedAt)
    }

    var durationLabel: String {
        let minutes = Int((duration / 60).rounded())
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(String(format: "%02d", rest)) min"
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()
}

/// What the sessions widget reads: the newest few sessions, in the order the
/// history keeps them.
struct WidgetRecentSessions: Codable, Equatable {
    var updatedAt: Date
    var sessions: [WidgetSessionSnapshot]

    static func make(from records: [SessionRecord], limit: Int = ConsoleStatusWidget.sessionsShown) -> WidgetRecentSessions {
        let sessions = records
            .sorted { $0.startedAt > $1.startedAt }
            .prefix(max(limit, 0))
            .map { record in
                WidgetSessionSnapshot(
                    id: record.id,
                    title: record.title,
                    consoleName: record.consoleName,
                    startedAt: record.startedAt,
                    duration: record.duration
                )
            }

        return WidgetRecentSessions(updatedAt: Date(), sessions: Array(sessions))
    }
}

/// What the app writes to the shared container for the widget to read.
struct WidgetConsoleStatus: Codable, Equatable {
    var consoleName: String
    var consoleID: UUID?
    var consoleModel: String
    var isReachable: Bool
    var routeLabel: String
    var isRemote: Bool
    /// Nil when no round trip was measured, so the widget does not show a zero.
    var roundTrip: TimeInterval?
    var checkedAt: Date

    var roundTripLabel: String {
        guard let roundTrip else { return "Not measured" }
        return "\(Int((roundTrip * 1000).rounded())) ms"
    }

    func isStale(at date: Date = Date()) -> Bool {
        date.timeIntervalSince(checkedAt) > ConsoleStatusWidget.staleAfter
    }
}

/// The weekly goal as the widget reads it. A goal of no hours is no goal at all,
/// so the widget says so rather than filling a bar against nothing, and a week
/// with nothing played fills none of the bar.
struct WidgetPlayTimeGoal: Codable, Equatable {
    var targetHours: Double
    var playedDuration: TimeInterval
    /// The console the play was on, when one was picked.
    var consoleName: String?
    var updatedAt: Date

    var hasGoal: Bool {
        targetHours > 0
    }

    var targetLabel: String {
        let whole = Int(targetHours.rounded())
        return whole == 1 ? "1 h" : "\(whole) h"
    }

    /// The played time, never reading past the goal, or "No goal" when none was
    /// ever set.
    var playedLabel: String {
        guard hasGoal else { return "No goal" }
        return Self.durationLabel(min(playedDuration, targetHours * 3_600))
    }

    /// 0 while nothing has been played this week, so the bar starts empty
    /// rather than looking finished.
    var fraction: Double {
        guard hasGoal, targetHours > 0 else { return 0 }
        return min(max(playedDuration / (targetHours * 3_600), 0), 1)
    }

    /// "1 h 40 min left", "Goal reached this week", "20 min past the goal", or
    /// what to do when no goal was set.
    var summaryLine: String {
        guard hasGoal else { return "Set one in Play time" }

        let target = targetHours * 3_600
        if playedDuration > target {
            return "\(Self.durationLabel(playedDuration - target)) past the goal"
        }

        let remaining = target - playedDuration
        return Int((remaining / 60).rounded()) == 0
            ? "Goal reached this week"
            : "\(Self.durationLabel(remaining)) left"
    }

    var footerLabel: String {
        guard let consoleName else { return "This week" }
        return "\(consoleName) · this week"
    }

    static func make(
        records: [SessionRecord],
        targetHours: Double,
        consoleName: String?,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> WidgetPlayTimeGoal {
        let week = PlayTimeSummary.make(
            records: records,
            period: .week,
            now: now,
            calendar: calendar
        )
        return WidgetPlayTimeGoal(
            targetHours: targetHours,
            playedDuration: week.totalDuration,
            consoleName: consoleName,
            updatedAt: now
        )
    }

    static func durationLabel(_ duration: TimeInterval) -> String {
        let minutes = Int((duration / 60).rounded())
        if minutes == 0 { return "0 min" }
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(String(format: "%02d", rest)) min"
    }
}

/// The app's side of the shared container: it writes what the last check found
/// and what the history holds, and asks the widgets to redraw.
final class ConsoleStatusWidgetStore {
    private let defaults: UserDefaults?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults? = UserDefaults(suiteName: ConsoleStatusWidget.appGroup)) {
        self.defaults = defaults
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    var isAvailable: Bool {
        defaults != nil
    }

    func save(_ status: WidgetConsoleStatus) {
        guard let defaults, let data = try? encoder.encode(status) else { return }
        defaults.set(data, forKey: ConsoleStatusWidget.statusKey)
        WidgetCenter.shared.reloadTimelines(ofKind: ConsoleStatusWidget.kind)
    }

    func clear() {
        guard let defaults else { return }
        defaults.removeObject(forKey: ConsoleStatusWidget.statusKey)
        WidgetCenter.shared.reloadTimelines(ofKind: ConsoleStatusWidget.kind)
    }

    func load() -> WidgetConsoleStatus? {
        guard let defaults,
              let data = defaults.data(forKey: ConsoleStatusWidget.statusKey)
        else {
            return nil
        }
        return try? decoder.decode(WidgetConsoleStatus.self, from: data)
    }

    // MARK: - Renaming

    /// Keeps the widget's name for a console in step with the saved profile.
    /// Only the name changes: what the last check measured, and when, stay as
    /// they were, so the widget never presents an old figure as a new one.
    func rename(consoleID: UUID, to name: String) {
        guard var status = load(), status.consoleID == consoleID else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, status.consoleName != trimmed else { return }
        status.consoleName = trimmed
        save(status)
    }

    // MARK: - Recent sessions

    func saveSessions(_ recent: WidgetRecentSessions) {
        guard let defaults, let data = try? encoder.encode(recent) else { return }
        defaults.set(data, forKey: ConsoleStatusWidget.sessionsKey)
        WidgetCenter.shared.reloadTimelines(ofKind: ConsoleStatusWidget.sessionsKind)
    }

    func loadSessions() -> WidgetRecentSessions? {
        guard let defaults,
              let data = defaults.data(forKey: ConsoleStatusWidget.sessionsKey)
        else {
            return nil
        }
        return try? decoder.decode(WidgetRecentSessions.self, from: data)
    }

    func clearSessions() {
        guard let defaults else { return }
        defaults.removeObject(forKey: ConsoleStatusWidget.sessionsKey)
        WidgetCenter.shared.reloadTimelines(ofKind: ConsoleStatusWidget.sessionsKind)
    }

    // MARK: - Weekly goal

    func saveGoal(_ goal: WidgetPlayTimeGoal) {
        guard let defaults, let data = try? encoder.encode(goal) else { return }
        defaults.set(data, forKey: ConsoleStatusWidget.goalKey)
        WidgetCenter.shared.reloadTimelines(ofKind: ConsoleStatusWidget.goalKind)
    }

    func loadGoal() -> WidgetPlayTimeGoal? {
        guard let defaults,
              let data = defaults.data(forKey: ConsoleStatusWidget.goalKey)
        else {
            return nil
        }
        return try? decoder.decode(WidgetPlayTimeGoal.self, from: data)
    }

    func clearGoal() {
        guard let defaults else { return }
        defaults.removeObject(forKey: ConsoleStatusWidget.goalKey)
        WidgetCenter.shared.reloadTimelines(ofKind: ConsoleStatusWidget.goalKind)
    }
}
