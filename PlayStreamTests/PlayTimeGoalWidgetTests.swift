//
//  PlayTimeGoalWidgetTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct WidgetPlayTimeGoalTests {
    private let calendar = Calendar.current
    private let now = Date()

    private func makeRecord(startedAt: Date, duration: TimeInterval) -> SessionRecord {
        SessionRecord(
            consoleName: "Living room",
            title: "Astro's Playroom",
            startedAt: startedAt,
            duration: duration,
            consoleModel: .playStation5
        )
    }

    private func goal(
        targetHours: Double,
        duration: TimeInterval,
        consoleName: String? = "Living room"
    ) -> WidgetPlayTimeGoal {
        WidgetPlayTimeGoal.make(
            records: [
                makeRecord(startedAt: now, duration: duration),
                makeRecord(startedAt: now.addingTimeInterval(-40 * 24 * 3_600), duration: 30 * 3_600)
            ],
            targetHours: targetHours,
            consoleName: consoleName,
            now: now,
            calendar: calendar
        )
    }

    @Test func thisWeeksPlayFillsPartOfTheGoal() {
        let goal = goal(targetHours: 5, duration: 3 * 3_600 + 20 * 60)

        #expect(goal.fraction > 0.66)
        #expect(goal.fraction < 0.67)
        #expect(goal.playedLabel == "3 h 20 min")
        #expect(goal.targetLabel == "5 h")
        #expect(goal.summaryLine == "1 h 40 min left")
        #expect(goal.footerLabel == "Living room · this week")
    }

    @Test func lastMonthsPlayIsNotCountedAgain() {
        let summary = goal(targetHours: 5, duration: 3_600)

        // The week holds one hour, so the goal is not nearly full even though the
        // history also holds a long session last month.
        #expect(summary.playedDuration == 3_600)
        #expect(abs(summary.fraction - 0.2) < 0.0001)
    }

    @Test func aWeekWithNothingPlayedFillsNoBar() {
        let summary = WidgetPlayTimeGoal.make(
            records: [],
            targetHours: 5,
            consoleName: "Living room",
            now: now,
            calendar: calendar
        )

        #expect(summary.hasGoal)
        #expect(summary.fraction == 0)
        #expect(summary.playedLabel == "0 min")
        #expect(summary.summaryLine == "5 h left")
    }

    @Test func aGoalThatWasNeverSetSaysSo() {
        let summary = WidgetPlayTimeGoal.make(
            records: [makeRecord(startedAt: now, duration: 3 * 3_600)],
            targetHours: 0,
            consoleName: nil,
            now: now,
            calendar: calendar
        )

        #expect(summary.hasGoal == false)
        #expect(summary.fraction == 0)
        #expect(summary.playedLabel == "No goal")
        #expect(summary.summaryLine == "Set one in Play time")
        #expect(summary.footerLabel == "This week")
    }

    @Test func passingTheGoalSaysHowFarPast() {
        let summary = goal(targetHours: 5, duration: 6 * 3_600)

        #expect(summary.fraction == 1)
        #expect(summary.playedLabel == "5 h")
        #expect(summary.summaryLine == "1 h past the goal")
    }

    @Test func reachingTheGoalSaysItIsReached() {
        let summary = goal(targetHours: 5, duration: 5 * 3_600)

        #expect(summary.fraction == 1)
        #expect(summary.summaryLine == "Goal reached this week")
    }

    @Test func theThreeWidgetsHaveTheirOwnKinds() {
        #expect(ConsoleStatusWidget.goalKind != ConsoleStatusWidget.kind)
        #expect(ConsoleStatusWidget.goalKind != ConsoleStatusWidget.sessionsKind)
    }
}

struct GoalWidgetStoreTests {
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "playstream.goalwidget.\(UUID().uuidString)")!
    }

    @Test func theGoalIsWrittenAndReadBack() throws {
        let defaults = makeDefaults()
        let store = ConsoleStatusWidgetStore(defaults: defaults)
        let goal = WidgetPlayTimeGoal(
            targetHours: 5,
            playedDuration: 2 * 3_600,
            consoleName: "Living room",
            updatedAt: Date()
        )

        store.saveGoal(goal)

        let loaded = try #require(ConsoleStatusWidgetStore(defaults: defaults).loadGoal())
        #expect(loaded.targetHours == 5)
        #expect(loaded.playedDuration == 2 * 3_600)
        #expect(loaded.consoleName == "Living room")
    }

    @Test func aClearedGoalLeavesNothingBehind() {
        let defaults = makeDefaults()
        let store = ConsoleStatusWidgetStore(defaults: defaults)
        store.saveGoal(
            WidgetPlayTimeGoal(
                targetHours: 5,
                playedDuration: 0,
                consoleName: nil,
                updatedAt: Date()
            )
        )

        store.clearGoal()

        #expect(ConsoleStatusWidgetStore(defaults: defaults).loadGoal() == nil)
    }
}
