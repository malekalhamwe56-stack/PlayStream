//
//  QuickActions.swift
//  PlayStream
//

import Combine
import SwiftUI
import UIKit

/// The home screen quick actions on PlayStream's app icon. Each one opens a
/// screen the app already has, with what is saved on this iPhone.
enum QuickAction: String, CaseIterable, Identifiable {
    case pinnedConsole = "playstream.quickaction.pinnedConsole"
    case recentSessions = "playstream.quickaction.recentSessions"
    case playTime = "playstream.quickaction.playTime"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pinnedConsole: return "Console"
        case .recentSessions: return "Recent sessions"
        case .playTime: return "Play time"
        }
    }

    var systemImageName: String {
        switch self {
        case .pinnedConsole: return "gamecontroller.fill"
        case .recentSessions: return "clock.arrow.circlepath"
        case .playTime: return "chart.bar.fill"
        }
    }

    /// One action as the icon offers it: the title iOS shows, and the line under
    /// it that says what the screen holds.
    struct Offer: Equatable {
        var action: QuickAction
        var title: String
        var subtitle: String?
    }
}

/// Builds the icon's quick actions from what is saved. A screen with nothing in
/// it is not offered, so an action never opens an empty list.
enum QuickActions {
    static func offers(consoles: ConsoleStore, sessions: SessionStore) -> [QuickAction.Offer] {
        var offers: [QuickAction.Offer] = []

        // The dashboard is worth opening on a console only when one was pinned.
        if let pinned = consoles.pinned {
            offers.append(
                QuickAction.Offer(
                    action: .pinnedConsole,
                    title: QuickAction.pinnedConsole.title,
                    subtitle: pinned.name
                )
            )
        }

        let records = sessions.records
        guard records.isEmpty == false else { return offers }

        offers.append(
            QuickAction.Offer(
                action: .recentSessions,
                title: QuickAction.recentSessions.title,
                subtitle: records.count == 1 ? "1 session" : "\(records.count) sessions"
            )
        )

        // The summary would open on "Nothing played" when the month is empty, so
        // the line under it says what this month actually holds.
        let month = PlayTimeSummary.make(records: records, period: .month)
        offers.append(
            QuickAction.Offer(
                action: .playTime,
                title: QuickAction.playTime.title,
                subtitle: month.isEmpty ? nil : "This month · \(month.totalLabel)"
            )
        )

        return offers
    }

    static func items(for offers: [QuickAction.Offer]) -> [UIApplicationShortcutItem] {
        offers.map { offer in
            UIApplicationShortcutItem(
                type: offer.action.rawValue,
                localizedTitle: offer.title,
                localizedSubtitle: offer.subtitle,
                icon: UIApplicationShortcutIcon(systemImageName: offer.action.systemImageName)
            )
        }
    }

    /// Registers what is saved now. Called when the app launches, so the icon
    /// offers the screens the history and the console list can actually fill.
    static func register(
        consoles: ConsoleStore = AppServices.live.consoles,
        sessions: SessionStore = AppServices.live.sessions
    ) {
        UIApplication.shared.shortcutItems = items(for: offers(consoles: consoles, sessions: sessions))
    }

    static func action(for item: UIApplicationShortcutItem) -> QuickAction? {
        QuickAction(rawValue: item.type)
    }
}

/// Whether a quick action may open its screen yet. A quick action picked while
/// the app is locked waits, so the lock stays in front of the app.
private struct DeliversQuickActionsKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var deliversQuickActions: Bool {
        get { self[DeliversQuickActionsKey.self] }
        set { self[DeliversQuickActionsKey.self] = newValue }
    }
}

/// Carries a quick action from the app delegate to the view that opens the
/// screen, whichever moment the action arrives in.
final class QuickActionRouter: ObservableObject {
    static let shared = QuickActionRouter()

    /// Set until the screen it names has been opened, so an action that arrives
    /// during launch is not lost.
    @Published private(set) var pending: QuickAction?

    func send(_ action: QuickAction) {
        pending = action
    }

    /// Takes the pending action away, so one tap opens one screen.
    func take() -> QuickAction? {
        let action = pending
        pending = nil
        return action
    }
}
