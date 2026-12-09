//
//  ConsoleReportedDetails.swift
//  PlayStream
//

import Foundation

/// What a console says about itself: its family, the system software it runs and
/// the name it goes by. Every figure comes from the console's own status reply,
/// so a figure that was never reported stays empty rather than being filled in
/// from what this iPhone saved.
struct ConsoleReportedFacts: Equatable {
    /// The family the console reports, or nil when it did not say.
    var family: ConsoleModel?
    var systemVersion: String?
    var nickname: String?

    static let none = ConsoleReportedFacts()

    init(
        family: ConsoleModel? = nil,
        systemVersion: String? = nil,
        nickname: String? = nil
    ) {
        self.family = family
        self.systemVersion = systemVersion
        self.nickname = nickname
    }

    /// The family, version and nickname a status reply carries.
    init(status: ConsoleRunningStatus) {
        if let isPS5 = status.isPS5 {
            family = isPS5 ? .playStation5 : .playStation4
        }
        systemVersion = Self.cleaned(status.systemVersion)
        nickname = Self.cleaned(status.nickname)
    }

    var isEmpty: Bool {
        family == nil && systemVersion == nil && nickname == nil
    }

    var familyLabel: String {
        family?.displayName ?? "—"
    }

    var systemVersionLabel: String {
        systemVersion ?? "—"
    }

    var nicknameLabel: String {
        nickname ?? "—"
    }

    /// "PlayStation 5 · 5.10 · Living room PS5", leaving out whatever the console
    /// did not report.
    var summaryLine: String {
        let parts = [family?.displayName, systemVersion, nickname].compactMap { $0 }
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }

    private static func cleaned(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// What the dashboard and Console Details say about the console itself.
///
/// The figures are presented as current only when the console answered in this
/// check. A console that stops answering keeps the last values it reported, with
/// the time it reported them, so they are never mistaken for what it runs now.
struct ConsoleReportedDetails: Equatable {
    enum State: Equatable {
        /// The console answered and reported these figures.
        case reported(ConsoleReportedFacts)
        /// The console did not answer, so the last figures it reported are kept.
        case lastKnown(ConsoleReportedFacts)
        /// The console did not answer and had never reported anything.
        case unknown
    }

    var state: State
    var at: Date?

    static let unknown = ConsoleReportedDetails(state: .unknown, at: nil)

    var facts: ConsoleReportedFacts? {
        switch state {
        case .reported(let facts), .lastKnown(let facts): return facts
        case .unknown: return nil
        }
    }

    /// Whether the console answered in this check, which is the only time a figure
    /// is presented as current.
    var isCurrent: Bool {
        switch state {
        case .reported: return true
        case .lastKnown, .unknown: return false
        }
    }

    var familyLabel: String {
        facts?.familyLabel ?? "—"
    }

    var systemVersionLabel: String {
        facts?.systemVersionLabel ?? "—"
    }

    var nicknameLabel: String {
        facts?.nicknameLabel ?? "—"
    }

    /// The compact line the dashboard shows.
    var summaryLine: String {
        guard let facts else { return "Not read yet" }
        return facts.summaryLine
    }

    /// Where the figures came from, in one line.
    var caption: String {
        switch state {
        case .reported:
            return "Reported by the console in this check"
        case .lastKnown:
            guard let at else { return "The console is not answering" }
            return "Last seen \(Self.timeFormatter.string(from: at)) · the console is not answering"
        case .unknown:
            return "A connection check reads the console's own details"
        }
    }

    /// The name the saved profile could take: the nickname the console reported
    /// when it last answered, and only when that differs from the name it has
    /// now. A console that never reported one offers none.
    func reportedName(differingFrom currentName: String) -> String? {
        guard let nickname = facts?.nickname else { return nil }
        let current = currentName.trimmingCharacters(in: .whitespacesAndNewlines)
        return nickname == current ? nil : nickname
    }

    /// The state after a check: the reply when the console answered, and the last
    /// figures kept when it stayed silent.
    func updated(with status: ConsoleRunningStatus?, answered: Bool) -> ConsoleReportedDetails {
        guard answered, let status else {
            switch state {
            case .reported(let facts):
                return ConsoleReportedDetails(state: .lastKnown(facts), at: at)
            case .lastKnown, .unknown:
                return ConsoleReportedDetails(state: .unknown, at: at)
            }
        }

        let facts = ConsoleReportedFacts(status: status)
        guard !facts.isEmpty else {
            return ConsoleReportedDetails(state: .unknown, at: status.receivedAt)
        }
        return ConsoleReportedDetails(state: .reported(facts), at: status.receivedAt)
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()
}
