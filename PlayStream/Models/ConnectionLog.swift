//
//  ConnectionLog.swift
//  PlayStream
//

import Combine
import Foundation

/// One check this iPhone ran against a console, as the Connection log keeps it.
///
/// Every figure comes from the probe that ran: the route the console was reached
/// by, the round trip it answered in and the verdict that measurement gives. A
/// console that did not answer keeps no round trip, so the log shows no zero. It
/// holds no credential and no pairing key, because a probe never carries one.
struct ConnectionLogEntry: Identifiable, Codable, Equatable {
    enum Verdict: String, Codable, CaseIterable {
        case playable
        case poor
        case failed

        var title: String {
            switch self {
            case .playable: return "Playable"
            case .poor: return "Poor"
            case .failed: return "Failed"
            }
        }
    }

    var id: UUID
    var consoleName: String
    var ranAt: Date
    var routeLabel: String
    var isRemote: Bool
    /// Nil when the console did not answer, so nothing reads as a zero.
    var roundTrip: TimeInterval?
    /// How long the check took from start to answer, or gave up at, timed by the
    /// same clock the check already runs on. Nil for a check saved before the log
    /// timed it, so nothing reads as a zero.
    var duration: TimeInterval?
    /// The first check that failed, with what it said, when a full test found one.
    var failure: String?

    var verdict: Verdict

    var roundTripLabel: String {
        guard let roundTrip else { return "—" }
        return "\(Int((roundTrip * 1000).rounded())) ms"
    }

    /// "34 ms", or "not measured" when the check was never timed.
    var durationLabel: String {
        DiagnosticsReport.milliseconds(duration)
    }

    /// "Today, 20:42", the day and time the check ran.
    func whenLabel(at date: Date = Date(), calendar: Calendar = .current) -> String {
        let time = Self.timeFormatter.string(from: ranAt)
        if calendar.isDate(ranAt, inSameDayAs: date) { return "Today, \(time)" }
        if calendar.isDateInYesterday(ranAt) { return "Yesterday, \(time)" }
        return Self.dayTimeFormatter.string(from: ranAt)
    }

    /// "Today, 20:42 · Local network · 14 ms · took 34 ms", the line under the
    /// console name.
    func detailLine(at date: Date = Date(), calendar: Calendar = .current) -> String {
        "\(whenLabel(at: date, calendar: calendar)) · \(routeLabel) · \(roundTripLabel) · took \(durationLabel)"
    }

    static func make(
        consoleName: String,
        route: ConsoleRoute,
        result: ProbeResult,
        duration: TimeInterval? = nil,
        firstFailedCheck: DiagnosticsCheck? = nil,
        now: Date = Date()
    ) -> ConnectionLogEntry {
        let verdict: Verdict
        if result.isReachable {
            verdict = ConnectionQuality.evaluate(latency: result.latency) == .poor ? .poor : .playable
        } else {
            verdict = .failed
        }

        let failure = firstFailedCheck.map { check in
            "\(check.name): \(check.explanation)"
        }

        return ConnectionLogEntry(
            id: UUID(),
            consoleName: consoleName,
            ranAt: now,
            routeLabel: route == .unknown ? "Route unknown" : route.title,
            isRemote: route == .remoteNetwork,
            roundTrip: result.latency,
            duration: duration,
            failure: failure,
            verdict: verdict
        )
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    private static let dayTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}

/// The checks this iPhone has run, newest first, newest fifty kept.
///
/// Nothing here is a secret: it holds a console's name, the route and what the
/// probe measured, never a credential or a pairing key.
final class ConnectionLogStore: ObservableObject {
    /// How many checks the log keeps. An older check is dropped rather than
    /// letting the list grow without end.
    static let keptRuns = 50

    @Published private(set) var entries: [ConnectionLogEntry]

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private static let key = "playstream.connectionLog"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601

        if let data = defaults.data(forKey: Self.key),
           let stored = try? decoder.decode([ConnectionLogEntry].self, from: data) {
            entries = stored
        } else {
            entries = []
        }
    }

    var countLabel: String {
        switch entries.count {
        case 0: return "Nothing checked yet"
        case 1: return "1 check kept on this iPhone"
        default: return "\(entries.count) checks kept on this iPhone"
        }
    }

    /// The best round trip the log holds, or nil when none was measured.
    var bestRoundTrip: TimeInterval? {
        entries.compactMap(\.roundTrip).min()
    }

    var lastCheck: ConnectionLogEntry? {
        entries.first
    }

    var failedCount: Int {
        entries.filter { $0.verdict == .failed }.count
    }

    /// Adds a check at the top and drops the ones past the fifty the log keeps.
    func record(_ entry: ConnectionLogEntry) {
        entries.insert(entry, at: 0)
        if entries.count > Self.keptRuns {
            entries.removeLast(entries.count - Self.keptRuns)
        }
        persist()
    }

    /// Removes one check, leaving the rest as they were.
    func clear(id: UUID) {
        entries.removeAll { $0.id == id }
        persist()
    }

    func clearAll() {
        entries = []
        persist()
    }

    private func persist() {
        guard let data = try? encoder.encode(entries) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
