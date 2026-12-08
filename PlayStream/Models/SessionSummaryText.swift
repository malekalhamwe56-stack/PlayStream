//
//  SessionSummaryText.swift
//  PlayStream
//

import Foundation

/// One session as the short text the Session detail's Share action hands out.
///
/// Every figure is read from the record the player wrote when the stream stopped,
/// and a figure that was never measured says "not measured" rather than being
/// left out. The record holds no key or account data, so nothing of that kind can
/// be shared from here.
enum SessionSummaryText {
    static func make(for record: SessionRecord) -> String {
        lines(for: record).joined(separator: "\n")
    }

    /// One figure per line, so the text reads the same pasted into a message as
    /// it does in the share sheet.
    static func lines(for record: SessionRecord) -> [String] {
        [
            "\(record.title) — \(record.consoleSubtitle)",
            "When: \(record.whenDetailLabel)",
            "Length: \(record.durationLabel)",
            "Resolution: \(record.resolutionLabelOrMissing)",
            "Frame rate: \(record.frameRateLabel)",
            "Route: \(record.routeLabel)",
            "Codec: \(record.codecLabelOrMissing)",
            "Average round trip: \(record.roundTripLabel)",
            "Dropped frames: \(record.droppedFramesLabel)"
        ]
    }
}
