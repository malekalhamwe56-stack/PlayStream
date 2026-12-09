//
//  ConsoleRunningTitle.swift
//  PlayStream
//

import Foundation

/// What a console said about itself, read from its own status reply. It exists
/// only when the console answered, so nothing here is a guess.
struct ConsoleRunningStatus: Equatable {
    var consoleID: UUID
    /// The game the console reports, or nil when it reports that nothing is
    /// running.
    var title: String?
    var receivedAt: Date
    /// The family the console reports itself as, when it says.
    var isPS5: Bool?
    /// The system software version it reports.
    var systemVersion: String?
    /// The name the console gives itself, which is not the name saved here.
    var nickname: String?

    init(
        consoleID: UUID,
        title: String?,
        receivedAt: Date = Date(),
        isPS5: Bool? = nil,
        systemVersion: String? = nil,
        nickname: String? = nil
    ) {
        self.consoleID = consoleID
        self.title = title
        self.receivedAt = receivedAt
        self.isPS5 = isPS5
        self.systemVersion = systemVersion
        self.nickname = nickname
    }
}

/// Asks a console what it has open. A build with no engine has nothing to ask
/// with, and says so rather than reporting a title of its own.
protocol ConsoleStatusProviding {
    var isAvailable: Bool { get }

    /// One status reply, or nil when the console did not answer.
    func status(for console: ConsoleProfile, timeout: TimeInterval) async -> ConsoleRunningStatus?
}

struct UnavailableConsoleStatusReader: ConsoleStatusProviding {
    var isAvailable: Bool { false }

    func status(for console: ConsoleProfile, timeout: TimeInterval) async -> ConsoleRunningStatus? {
        nil
    }
}

/// What the hero card says about the game the console has open.
///
/// A title is only presented as current when the console answered and named it
/// in this check. A console that stops answering keeps the last title it
/// reported, marked as the past rather than as what is running now.
struct ConsoleRunningTitle: Equatable {
    enum State: Equatable {
        /// The console answered and named the game it has open.
        case running(String)
        /// The console answered and said nothing is open.
        case nothing
        /// The console did not answer, so the last title it reported is kept.
        case lastKnown(String)
        /// The console did not answer and had never named a game.
        case unknown
    }

    var state: State
    var at: Date?

    static let unknown = ConsoleRunningTitle(state: .unknown, at: nil)

    var title: String? {
        switch state {
        case .running(let title), .lastKnown(let title): return title
        case .nothing, .unknown: return nil
        }
    }

    /// Whether the console answered in this check, which is the only time a
    /// figure is presented as current.
    var isCurrent: Bool {
        switch state {
        case .running, .nothing: return true
        case .lastKnown, .unknown: return false
        }
    }

    var headline: String {
        switch state {
        case .running(let title): return title
        case .nothing: return "Nothing is running"
        case .lastKnown(let title): return title
        case .unknown: return "Not read yet"
        }
    }

    /// The line under the headline, saying where the figure came from.
    var caption: String {
        switch state {
        case .running:
            return "Open on the console now"
        case .nothing:
            return "The console answered: no game is open"
        case .lastKnown:
            guard let at else { return "The console is not answering" }
            return "Last seen \(Self.timeFormatter.string(from: at)) · the console is not answering"
        case .unknown:
            return "A connection check reads what the console has open"
        }
    }

    /// The state after a check: the status reply when there is one, and the last
    /// title kept when the console stayed silent.
    func updated(with status: ConsoleRunningStatus?, answered: Bool) -> ConsoleRunningTitle {
        guard answered, let status else {
            switch state {
            case .running(let title):
                return ConsoleRunningTitle(state: .lastKnown(title), at: at)
            case .lastKnown, .nothing, .unknown:
                return ConsoleRunningTitle(state: .unknown, at: at)
            }
        }

        guard let title = status.title else {
            return ConsoleRunningTitle(state: .nothing, at: status.receivedAt)
        }
        return ConsoleRunningTitle(state: .running(title), at: status.receivedAt)
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()
}
