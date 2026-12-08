//
//  LatencyHistory.swift
//  PlayStream
//

import Foundation

struct LatencyMeasurement: Equatable {
    var roundTrip: TimeInterval
    var timestamp: Date
}

/// The round trips measured over the last minute, and what they mean.
///
/// Every figure here comes from a real measurement: a round trip this iPhone
/// measured to the console. Nothing is estimated, and a window with no
/// measurement reports nothing rather than a zero.
struct LatencyHistory {
    static let window: TimeInterval = 60
    private static let capacity = 300

    private(set) var measurements: [LatencyMeasurement] = []

    mutating func record(_ roundTrip: TimeInterval, at date: Date = Date()) {
        guard roundTrip.isFinite, roundTrip >= 0 else { return }
        measurements.append(LatencyMeasurement(roundTrip: roundTrip, timestamp: date))
        if measurements.count > Self.capacity {
            measurements.removeFirst(measurements.count - Self.capacity)
        }
        prune(now: date)
    }

    mutating func prune(now: Date = Date()) {
        let cutoff = now.addingTimeInterval(-Self.window)
        measurements.removeAll { $0.timestamp < cutoff }
    }

    var isEmpty: Bool {
        measurements.isEmpty
    }

    var average: TimeInterval? {
        guard !measurements.isEmpty else { return nil }
        let total = measurements.reduce(0.0) { $0 + $1.roundTrip }
        return total / Double(measurements.count)
    }

    var worst: TimeInterval? {
        measurements.map { $0.roundTrip }.max()
    }

    var best: TimeInterval? {
        measurements.map { $0.roundTrip }.min()
    }

    /// The mean change between one round trip and the next, which is the jitter
    /// this link actually shows.
    var jitter: TimeInterval? {
        guard measurements.count > 1 else { return nil }
        var total = 0.0
        for index in 1..<measurements.count {
            total += abs(measurements[index].roundTrip - measurements[index - 1].roundTrip)
        }
        return total / Double(measurements.count - 1)
    }

    /// The values the sparkline draws, oldest first, at most `limit` of them.
    func series(limit: Int = 60) -> [Double] {
        let values = measurements.map { $0.roundTrip }
        guard values.count > limit else { return values }
        return Array(values.suffix(limit))
    }

    /// The last measurement, which is the round trip the screen shows live.
    var latest: TimeInterval? {
        measurements.last?.roundTrip
    }
}

/// The plain-language answer: how good the link is, what most likely causes it
/// and what to do about it.
struct DiagnosticsVerdict: Equatable {
    enum Grade: Equatable {
        case excellent
        case playable
        case poor
        case unknown
    }

    var grade: Grade
    var title: String
    var likelyCause: String?
    var whatToDo: String?

    static let unknown = DiagnosticsVerdict(
        grade: .unknown,
        title: "Not measured yet",
        likelyCause: nil,
        whatToDo: "Open this screen on the same network as the console to measure the link."
    )

    /// Grades the figures that were measured. The route decides what the cause is
    /// likely to be, because a slow local link and a slow connection over the
    /// internet are different problems.
    static func make(
        average: TimeInterval?,
        jitter: TimeInterval?,
        route: ConsoleRoute,
        connection: ConnectionKind
    ) -> DiagnosticsVerdict {
        guard let average else { return .unknown }

        let isJittery = (jitter ?? 0) > 0.012
        let grade: Grade
        if average < 0.035 && !isJittery {
            grade = .excellent
        } else if average < 0.090 && !isJittery {
            grade = .playable
        } else {
            grade = .poor
        }

        guard grade != .excellent else {
            return DiagnosticsVerdict(
                grade: grade,
                title: "Excellent",
                likelyCause: nil,
                whatToDo: nil
            )
        }

        if isJittery {
            return DiagnosticsVerdict(
                grade: grade,
                title: grade == .poor ? "Poor" : "Playable",
                likelyCause: "The round trips vary a lot, which usually means Wi-Fi interference or another device using the same channel.",
                whatToDo: "Move closer to the router, or switch the console and this iPhone to the 5 GHz band."
            )
        }

        if route == .remoteNetwork {
            return DiagnosticsVerdict(
                grade: grade,
                title: grade == .poor ? "Poor" : "Playable",
                likelyCause: "The console is reached over the internet, so every frame takes the long way around.",
                whatToDo: "Stream from the same network as the console when you can."
            )
        }

        if connection == .cellular {
            return DiagnosticsVerdict(
                grade: grade,
                title: grade == .poor ? "Poor" : "Playable",
                likelyCause: "This iPhone is on a mobile connection rather than the console's network.",
                whatToDo: "Join the Wi-Fi network the console is on."
            )
        }

        return DiagnosticsVerdict(
            grade: grade,
            title: grade == .poor ? "Poor" : "Playable",
            likelyCause: "The round trip to the console is long for a local network.",
            whatToDo: "Check that the console is wired to the router, and that this iPhone is on the 5 GHz band."
        )
    }

    var tintIsWarning: Bool {
        grade == .poor
    }
}
