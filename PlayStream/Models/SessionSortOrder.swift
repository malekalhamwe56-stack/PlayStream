//
//  SessionSortOrder.swift
//  PlayStream
//

import Combine
import Foundation

/// The order the session history is read in.
///
/// Sorting never changes a record: it only decides which one comes first, so the
/// dashboard's own three rows keep the newest first whatever is chosen here.
enum SessionSortOrder: String, Codable, CaseIterable, Identifiable {
    case newestFirst
    case longestFirst

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newestFirst: return "Newest"
        case .longestFirst: return "Longest"
        }
    }

    var explanation: String {
        switch self {
        case .newestFirst:
            return "The session you played last comes first."
        case .longestFirst:
            return "The session you played longest comes first, and sessions of the same length keep the newest first."
        }
    }

    func sorted(_ records: [SessionRecord]) -> [SessionRecord] {
        switch self {
        case .newestFirst:
            return records.sorted { $0.startedAt > $1.startedAt }
        case .longestFirst:
            return records.sorted { left, right in
                if left.duration == right.duration {
                    return left.startedAt > right.startedAt
                }
                return left.duration > right.duration
            }
        }
    }
}

/// Remembers the order the history was last read in.
final class SessionSortStore: ObservableObject {
    @Published private(set) var order: SessionSortOrder

    private let defaults: UserDefaults
    private static let key = "playstream.sessionSortOrder"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.string(forKey: Self.key)
        order = stored.flatMap(SessionSortOrder.init(rawValue:)) ?? .newestFirst
    }

    func set(_ order: SessionSortOrder) {
        guard self.order != order else { return }
        self.order = order
        defaults.set(order.rawValue, forKey: Self.key)
    }
}
