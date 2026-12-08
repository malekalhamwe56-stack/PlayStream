//
//  SessionRecord.swift
//  PlayStream
//

import Foundation

/// One streamed session, written by the player when a stream stops.
///
/// The figures are the ones that were measured while it ran. A figure that was
/// never measured stays empty and reads as "not measured" rather than as a zero.
struct SessionRecord: Identifiable, Codable, Hashable {
    var id: UUID
    var consoleName: String
    var title: String
    var startedAt: Date
    var duration: TimeInterval

    var consoleID: UUID?
    var consoleModel: ConsoleModel?
    var resolutionLabel: String?
    var frameRate: Int?
    var averageRoundTrip: TimeInterval?
    var droppedFrames: Int?
    var route: ConsoleRoute?
    var codecLabel: String?

    init(
        id: UUID = UUID(),
        consoleName: String,
        title: String,
        startedAt: Date,
        duration: TimeInterval,
        consoleID: UUID? = nil,
        consoleModel: ConsoleModel? = nil,
        resolutionLabel: String? = nil,
        frameRate: Int? = nil,
        averageRoundTrip: TimeInterval? = nil,
        droppedFrames: Int? = nil,
        route: ConsoleRoute? = nil,
        codecLabel: String? = nil
    ) {
        self.id = id
        self.consoleName = consoleName
        self.title = title
        self.startedAt = startedAt
        self.duration = duration
        self.consoleID = consoleID
        self.consoleModel = consoleModel
        self.resolutionLabel = resolutionLabel
        self.frameRate = frameRate
        self.averageRoundTrip = averageRoundTrip
        self.droppedFrames = droppedFrames
        self.route = route
        self.codecLabel = codecLabel
    }

    var durationLabel: String {
        let totalMinutes = Int((duration / 60).rounded())
        if totalMinutes < 60 {
            return "\(totalMinutes) min"
        }
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        return minutes == 0 ? "\(hours) h" : "\(hours) h \(String(format: "%02d", minutes)) min"
    }

    /// The line the dashboard rows show.
    var whenLabel: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(startedAt) { return "Today, \(durationLabel)" }
        if calendar.isDateInYesterday(startedAt) { return "Yesterday, \(durationLabel)" }
        return Self.dateFormatter.string(from: startedAt)
    }

    /// The day and time the session started, for the detail's first figure.
    var whenDetailLabel: String {
        let calendar = Calendar.current
        let time = Self.timeFormatter.string(from: startedAt)
        if calendar.isDateInToday(startedAt) { return "Today \(time)" }
        if calendar.isDateInYesterday(startedAt) { return "Yesterday \(time)" }
        return Self.dayTimeFormatter.string(from: startedAt)
    }

    var consoleSubtitle: String {
        [consoleModel?.displayName, consoleName]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    var resolutionLabelOrMissing: String {
        resolutionLabel ?? "not measured"
    }

    var frameRateLabel: String {
        guard let frameRate else { return "not measured" }
        return "\(frameRate) fps"
    }

    var roundTripLabel: String {
        guard let averageRoundTrip else { return "not measured" }
        return "\(Int((averageRoundTrip * 1000).rounded())) ms"
    }

    var droppedFramesLabel: String {
        guard let droppedFrames else { return "not measured" }
        return "\(droppedFrames)"
    }

    var routeLabel: String {
        route?.title ?? "not measured"
    }

    var codecLabelOrMissing: String {
        codecLabel ?? "not measured"
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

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
