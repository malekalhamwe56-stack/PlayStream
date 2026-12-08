//
//  PlayStreamWidgetExtension.swift
//  PlayStream
//

import SwiftUI
import WidgetKit

/// The names the app and this widget share. The widget is its own process, so it
/// keeps its own copy of the snapshot's shape.
private enum Shared {
    static let appGroup = "group.com.organizationName.PlayStream.shared"
    static let kind = "com.organizationName.PlayStream.playstreamwidgetextension.widget"
    static let statusKey = "consoleStatus"
    static let sessionsKind = "com.organizationName.PlayStream.playstreamwidgetextension.sessions"
    static let sessionsKey = "recentSessions"
    static let staleAfter: TimeInterval = 15 * 60
}

struct SharedConsoleStatus: Codable {
    var consoleName: String
    var consoleID: UUID?
    var consoleModel: String
    var isReachable: Bool
    var routeLabel: String
    var isRemote: Bool
    var roundTrip: TimeInterval?
    var checkedAt: Date

    func isStale(at date: Date) -> Bool {
        date.timeIntervalSince(checkedAt) > Shared.staleAfter
    }

    var roundTripLabel: String {
        guard let roundTrip else { return "Not measured" }
        return "\(Int((roundTrip * 1000).rounded())) ms"
    }
}

private enum WidgetPalette {
    static let background = Color(red: 0.02, green: 0.03, blue: 0.06)
    static let card = Color(red: 0.05, green: 0.08, blue: 0.14)
    static let accent = Color(red: 0.13, green: 0.83, blue: 0.93)
    static let textPrimary = Color(red: 0.95, green: 0.97, blue: 0.99)
    static let textSecondary = Color(red: 0.56, green: 0.64, blue: 0.75)
    static let textTertiary = Color(red: 0.37, green: 0.44, blue: 0.54)
    static let warning = Color(red: 0.96, green: 0.73, blue: 0.29)
}

// MARK: - Entry

struct ConsoleStatusEntry: TimelineEntry {
    let date: Date
    /// Nil when no console has been checked, so the widget says so rather than
    /// showing a console of its own.
    let status: SharedConsoleStatus?
    var isPlaceholder: Bool = false
}

// MARK: - Provider

struct ConsoleStatusProvider: TimelineProvider {
    private static let refreshInterval: TimeInterval = 15 * 60

    func placeholder(in context: Context) -> ConsoleStatusEntry {
        ConsoleStatusEntry(date: Date(), status: nil, isPlaceholder: true)
    }

    func getSnapshot(
        in context: Context,
        completion: @escaping (ConsoleStatusEntry) -> Void
    ) {
        completion(entry(at: Date()))
    }

    func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<ConsoleStatusEntry>) -> Void
    ) {
        let now = Date()
        let entry = entry(at: now)
        // The widget is redrawn on its own timeline; the figures it shows are
        // only the ones the app last measured.
        let next = now.addingTimeInterval(Self.refreshInterval)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private func entry(at date: Date) -> ConsoleStatusEntry {
        ConsoleStatusEntry(date: date, status: Self.loadStatus())
    }

    private static func loadStatus() -> SharedConsoleStatus? {
        guard let defaults = UserDefaults(suiteName: Shared.appGroup),
              let data = defaults.data(forKey: Shared.statusKey)
        else {
            return nil
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(SharedConsoleStatus.self, from: data)
    }
}

// MARK: - View

struct ConsoleStatusWidgetView: View {
    var entry: ConsoleStatusEntry

    @Environment(\.widgetFamily) private var family

    private var status: SharedConsoleStatus? {
        entry.isPlaceholder ? nil : entry.status
    }

    private var isStale: Bool {
        guard let status else { return false }
        return status.isStale(at: entry.date)
    }

    var body: some View {
        Group {
            if let status, !isStale {
                content(for: status)
            } else if status != nil {
                notChecked
            } else {
                noConsole
            }
        }
        .widgetURL(status.flatMap { $0.consoleID }.flatMap(url(for:)))
    }

    private func url(for consoleID: UUID) -> URL? {
        URL(string: "playstream://console/\(consoleID.uuidString)")
    }

    // MARK: Content

    private func content(for status: SharedConsoleStatus) -> some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 8) {
            Text(status.consoleName)
                .font(.system(size: family == .systemSmall ? 16 : 18, weight: .bold))
                .foregroundStyle(WidgetPalette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(status.consoleModel)
                .font(.system(size: 12))
                .foregroundStyle(WidgetPalette.textSecondary)
                .lineLimit(1)

            statusRow(status)

            routeRow(status)

            Text(status.isReachable ? status.roundTripLabel : "—")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(WidgetPalette.textTertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func statusRow(_ status: SharedConsoleStatus) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(status.isReachable ? WidgetPalette.accent : WidgetPalette.warning)
                .frame(width: 7, height: 7)
            Text(status.isReachable ? "Ready" : "Not responding")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(status.isReachable ? WidgetPalette.textPrimary : WidgetPalette.warning)
                .lineLimit(1)
        }
    }

    private func routeRow(_ status: SharedConsoleStatus) -> some View {
        HStack(spacing: 5) {
            Image(systemName: status.isRemote ? "globe" : "house.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(status.isRemote ? WidgetPalette.warning : WidgetPalette.textSecondary)
            Text(status.routeLabel)
                .font(.system(size: 11))
                .foregroundStyle(status.isRemote ? WidgetPalette.warning : WidgetPalette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private var notChecked: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let status {
                Text(status.consoleName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(WidgetPalette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(status.routeLabel)
                    .font(.system(size: 11))
                    .foregroundStyle(WidgetPalette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Text("Not checked")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(WidgetPalette.textPrimary)
            Text("Open PlayStream to check it again.")
                .font(.system(size: 11))
                .foregroundStyle(WidgetPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var noConsole: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("No console yet")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(WidgetPalette.textPrimary)
            Text("Open PlayStream to find the console on your network.")
                .font(.system(size: 11))
                .foregroundStyle(WidgetPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Widget

struct ConsoleStatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Shared.kind, provider: ConsoleStatusProvider()) { entry in
            ConsoleStatusWidgetView(entry: entry)
                .containerBackground(WidgetPalette.background, for: .widget)
        }
        .configurationDisplayName("Console status")
        .description("The console you played last, whether it answers, and how it is reached.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Recent sessions

struct WidgetSessionSnapshot: Codable, Equatable, Identifiable {
    var id: UUID
    var title: String
    var consoleName: String
    var startedAt: Date
    var duration: TimeInterval

    func whenLabel(at date: Date) -> String {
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

struct WidgetRecentSessions: Codable, Equatable {
    var updatedAt: Date
    var sessions: [WidgetSessionSnapshot]
}

// MARK: - Recent sessions entry

struct RecentSessionsEntry: TimelineEntry {
    let date: Date
    let sessions: [WidgetSessionSnapshot]
}

struct RecentSessionsProvider: TimelineProvider {
    private static let refreshInterval: TimeInterval = 15 * 60

    func placeholder(in context: Context) -> RecentSessionsEntry {
        RecentSessionsEntry(date: Date(), sessions: [])
    }

    func getSnapshot(
        in context: Context,
        completion: @escaping (RecentSessionsEntry) -> Void
    ) {
        completion(RecentSessionsEntry(date: Date(), sessions: Self.loadSessions()))
    }

    func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<RecentSessionsEntry>) -> Void
    ) {
        let now = Date()
        let entry = RecentSessionsEntry(date: now, sessions: Self.loadSessions())
        // The widget is redrawn on its own timeline, from what the history holds.
        completion(
            Timeline(
                entries: [entry],
                policy: .after(now.addingTimeInterval(Self.refreshInterval))
            )
        )
    }

    /// Reads the history the app wrote. Nothing is invented here, so a session
    /// that is not in the history cannot appear in the widget.
    private static func loadSessions() -> [WidgetSessionSnapshot] {
        guard let defaults = UserDefaults(suiteName: Shared.appGroup),
              let data = defaults.data(forKey: Shared.sessionsKey)
        else {
            return []
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let recent = try? decoder.decode(WidgetRecentSessions.self, from: data) else {
            return []
        }
        return Array(recent.sessions.prefix(3))
    }
}

struct RecentSessionsWidgetView: View {
    var entry: RecentSessionsEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("RECENT SESSIONS")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(WidgetPalette.textSecondary)

            if entry.sessions.isEmpty {
                emptyState
            } else {
                ForEach(entry.sessions) { session in
                    row(session)
                }
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func row(_ session: WidgetSessionSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(session.title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(WidgetPalette.textPrimary)
                .lineLimit(1)

            HStack(spacing: 4) {
                Text(session.whenLabel(at: entry.date))
                    .foregroundStyle(WidgetPalette.textSecondary)
                Text("·")
                    .foregroundStyle(WidgetPalette.textTertiary)
                Text(session.durationLabel)
                    .foregroundStyle(WidgetPalette.accent)
            }
            .font(.system(size: 11))
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("No sessions yet")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(WidgetPalette.textPrimary)
            Text("Sessions show up here once you have played one.")
                .font(.system(size: 11))
                .foregroundStyle(WidgetPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct RecentSessionsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Shared.sessionsKind, provider: RecentSessionsProvider()) { entry in
            RecentSessionsWidgetView(entry: entry)
                .containerBackground(WidgetPalette.background, for: .widget)
        }
        .configurationDisplayName("Recent sessions")
        .description("The last few sessions you played, with when and how long.")
        .supportedFamilies([.systemMedium])
    }
}

@main
struct PlayStreamWidgetBundle: WidgetBundle {
    var body: some Widget {
        ConsoleStatusWidget()
        RecentSessionsWidget()
    }
}
