//
//  PlayTimeGoalStore.swift
//  PlayStream
//

import Combine
import Foundation

/// How far this week's play has filled the weekly goal. It is worked out from the
/// same session records the Play time screen adds up, and from nothing else.
struct PlayTimeGoalProgress: Equatable {
    var targetHours: Double
    var playedDuration: TimeInterval

    var targetDuration: TimeInterval {
        targetHours * 3_600
    }

    /// 0 while nothing has been played this week, so the bar starts empty rather
    /// than full.
    var fraction: Double {
        guard targetDuration > 0 else { return 0 }
        return min(max(playedDuration / targetDuration, 0), 1)
    }

    var isReached: Bool {
        playedDuration >= targetDuration
    }

    var remaining: TimeInterval {
        max(targetDuration - playedDuration, 0)
    }

    var overDuration: TimeInterval {
        max(playedDuration - targetDuration, 0)
    }

    /// "2 h of 5 h this week", with the played time never reading past the goal.
    var progressLine: String {
        let played = PlayTimeSummary.durationLabel(min(playedDuration, targetDuration))
        return "\(played) of \(Self.hoursLabel(targetHours)) this week"
    }

    /// "2 h 30 min left this week", "Goal reached this week", or how far past
    /// the goal the week has gone.
    var summaryLine: String {
        let over = Int((overDuration / 60).rounded())
        if isReached, over == 0 {
            return "Goal reached this week"
        }
        if isReached {
            return "\(PlayTimeSummary.durationLabel(overDuration)) past your goal"
        }

        let left = Int((remaining / 60).rounded())
        return left == 0
            ? "Goal reached this week"
            : "\(PlayTimeSummary.durationLabel(remaining)) left this week"
    }

    static func hoursLabel(_ hours: Double) -> String {
        let whole = Int(hours.rounded())
        return whole == 1 ? "1 h" : "\(whole) h"
    }

    static func make(
        records: [SessionRecord],
        targetHours: Double,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> PlayTimeGoalProgress {
        let week = PlayTimeSummary.make(records: records, period: .week, now: now, calendar: calendar)
        return PlayTimeGoalProgress(targetHours: targetHours, playedDuration: week.totalDuration)
    }
}

/// The weekly goal the player set. Nothing here is a secret, so it stays in
/// UserDefaults rather than the Keychain.
final class PlayTimeGoalStore: ObservableObject {
    @Published private(set) var hours: Double

    static let minimumHours: Double = 1
    static let maximumHours: Double = 40

    private let defaults: UserDefaults

    private static let key = "playstream.playTimeGoalHours"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hours = defaults.double(forKey: Self.key)
    }

    /// A goal that was never set is no goal at all, so the screen offers one
    /// instead of showing a bar against nothing.
    var hasGoal: Bool {
        hours > 0
    }

    /// Keeps a whole number of hours, inside what the screen offers.
    func set(hours: Double) {
        let clamped = min(max(hours.rounded(), Self.minimumHours), Self.maximumHours)
        self.hours = clamped
        defaults.set(clamped, forKey: Self.key)
    }
}
