//
//  DiagnosticsReport.swift
//  PlayStream
//

import Foundation

/// The report the diagnostics screen exports.
///
/// It carries only what was measured and what was checked. The console's address
/// and model are included because they are part of the diagnosis; the profile's
/// name, the account data and every credential are left out on purpose.
enum DiagnosticsReport {
    static func make(
        console: ConsoleProfile?,
        route: ConsoleRoute,
        connection: ConnectionKind,
        history: LatencyHistory,
        verdict: DiagnosticsVerdict,
        checks: [DiagnosticsCheck],
        generatedAt: Date = Date()
    ) -> String {
        var lines: [String] = []
        lines.append("PlayStream connection diagnostics")
        lines.append("Generated \(formatter.string(from: generatedAt))")
        lines.append("")

        lines.append("CONSOLE")
        if let console {
            lines.append("Model: \(console.model.displayName)")
            lines.append("Address: \(console.addressLabel)")
        } else {
            lines.append("No console saved on this iPhone")
        }
        lines.append("")

        lines.append("NETWORK")
        lines.append("Route: \(route.title)")
        lines.append("Connection: \(connection.title)")
        lines.append("Wi-Fi band and signal: not available to apps on iOS")
        lines.append("")

        lines.append("LAST 60 SECONDS")
        lines.append("Measurements: \(history.measurements.count)")
        lines.append("Latest round trip: \(milliseconds(history.latest))")
        lines.append("Average round trip: \(milliseconds(history.average))")
        lines.append("Best: \(milliseconds(history.best))")
        lines.append("Worst: \(milliseconds(history.worst))")
        lines.append("Jitter: \(milliseconds(history.jitter))")
        lines.append("Packet loss: not measured, which needs the streaming transport")
        lines.append("")

        lines.append("VERDICT")
        lines.append("\(verdict.title)")
        if let cause = verdict.likelyCause {
            lines.append("Most likely cause: \(cause)")
        }
        if let action = verdict.whatToDo {
            lines.append("What to do: \(action)")
        }
        lines.append("")

        if !checks.isEmpty {
            lines.append("FULL TEST")
            for check in checks {
                lines.append("\(statusLabel(check.status)) \(check.name): \(check.explanation)")
            }
            lines.append("")
        }

        lines.append("This report contains no account data, no credentials and no pairing keys.")
        return lines.joined(separator: "\n")
    }

    static func milliseconds(_ value: TimeInterval?) -> String {
        guard let value, value.isFinite else { return "not measured" }
        return "\(Int((value * 1000).rounded())) ms"
    }

    static func statusLabel(_ status: DiagnosticsCheck.Status) -> String {
        switch status {
        case .passed: return "PASS"
        case .failed: return "FAIL"
        case .skipped: return "SKIP"
        }
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        return formatter
    }()
}
