//
//  PlayTimeGoalWidgetSync.swift
//  PlayStream
//

import Combine
import Foundation

/// Keeps the weekly goal widget in step with this week's sessions and the goal
/// the player set, so the widget never shows a goal or a figure of its own.
final class PlayTimeGoalWidgetSync {
    private let widget: ConsoleStatusWidgetStore
    private let sessions: SessionStore
    private let goal: PlayTimeGoalStore
    private let consoles: ConsoleStore
    private var cancellables: Set<AnyCancellable> = []

    init(
        sessions: SessionStore,
        goal: PlayTimeGoalStore,
        consoles: ConsoleStore,
        widget: ConsoleStatusWidgetStore = ConsoleStatusWidgetStore()
    ) {
        self.sessions = sessions
        self.goal = goal
        self.consoles = consoles
        self.widget = widget

        sessions.recordChanges
            .sink { [weak self] _ in
                self?.refresh()
            }
            .store(in: &cancellables)
    }

    /// Writes the week as it stands now. It runs when a session is recorded and
    /// when the app comes back to the front, where the goal may have changed.
    func refresh() {
        widget.saveGoal(
            WidgetPlayTimeGoal.make(
                records: sessions.records,
                targetHours: goal.hours,
                consoleName: consoles.lastActive?.name
            )
        )
    }
}
