//
//  RecentSessionsWidgetSync.swift
//  PlayStream
//

import Combine
import Foundation

/// Keeps the sessions widget in step with the history.
///
/// It watches the session store and writes the newest few sessions into the
/// shared container, so the widget only ever shows a session the history has.
final class RecentSessionsWidgetSync {
    private let widget: ConsoleStatusWidgetStore
    private var cancellables: Set<AnyCancellable> = []

    init(
        sessions: SessionStore,
        widget: ConsoleStatusWidgetStore = ConsoleStatusWidgetStore(),
        limit: Int = ConsoleStatusWidget.sessionsShown
    ) {
        self.widget = widget

        sessions.recordChanges
            .sink { [weak self] records in
                guard let self else { return }
                self.widget.saveSessions(WidgetRecentSessions.make(from: records, limit: limit))
            }
            .store(in: &cancellables)
    }

    /// Writes the current history again, for a launch where it may not have been
    /// written yet.
    func refresh(from sessions: SessionStore) {
        widget.saveSessions(WidgetRecentSessions.make(from: sessions.records))
    }
}
