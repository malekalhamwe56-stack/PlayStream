//
//  PlayTimeGoalTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct PlayTimeGoalProgressTests {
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

    private var thisWeek: [SessionRecord] {
        [makeRecord(startedAt: now, duration: 2 * 3_600)]
    }

    @Test func thisWeeksPlayFillsPartOfTheGoal() {
        let progress = PlayTimeGoalProgress.make(
            records: thisWeek,
            targetHours: 5,
            now: now,
            calendar: calendar
        )

        #expect(abs(progress.fraction - 0.4) < 0.0001)
        #expect(progress.isReached == false)
        #expect(progress.progressLine == "2 h of 5 h this week")
        #expect(progress.summaryLine == "3 h left this week")
    }

    @Test func anEmptyWeekShowsAnEmptyBar() {
        let progress = PlayTimeGoalProgress.make(
            records: [],
            targetHours: 5,
            now: now,
            calendar: calendar
        )

        #expect(progress.fraction == 0)
        #expect(progress.playedDuration == 0)
        #expect(progress.summaryLine == "5 h left this week")
    }

    @Test func aReachedGoalStopsTheBarThereAndSaysItIsReached() {
        let records = [makeRecord(startedAt: now, duration: 5 * 3_600)]
        let progress = PlayTimeGoalProgress.make(
            records: records,
            targetHours: 5,
            now: now,
            calendar: calendar
        )

        #expect(progress.fraction == 1)
        #expect(progress.isReached)
        #expect(progress.summaryLine == "Goal reached this week")
    }

    @Test func goingPastTheGoalSaysHowFar() {
        let records = [makeRecord(startedAt: now, duration: 6 * 3_600)]
        let progress = PlayTimeGoalProgress.make(
            records: records,
            targetHours: 5,
            now: now,
            calendar: calendar
        )

        #expect(progress.fraction == 1)
        #expect(progress.overDuration == 3_600)
        #expect(progress.progressLine == "5 h of 5 h this week")
        #expect(progress.summaryLine == "1 h past your goal")
    }

    @Test func onlyThisWeeksSessionsAreCounted() {
        let old = makeRecord(startedAt: now.addingTimeInterval(-40 * 24 * 3_600), duration: 30 * 3_600)
        let progress = PlayTimeGoalProgress.make(
            records: thisWeek + [old],
            targetHours: 5,
            now: now,
            calendar: calendar
        )

        #expect(progress.playedDuration == 2 * 3_600)
        #expect(progress.fraction < 1)
    }

    @Test func theGoalReadsInHours() {
        #expect(PlayTimeGoalProgress.hoursLabel(1) == "1 h")
        #expect(PlayTimeGoalProgress.hoursLabel(5) == "5 h")
    }
}

struct PlayTimeGoalStoreTests {
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "playstream.goal.\(UUID().uuidString)")!
    }

    @Test func aFreshInstallHasNoGoal() {
        let store = PlayTimeGoalStore(defaults: makeDefaults())

        #expect(store.hasGoal == false)
        #expect(store.hours == 0)
    }

    @Test func aGoalIsKeptForTheNextLaunch() {
        let defaults = makeDefaults()
        let store = PlayTimeGoalStore(defaults: defaults)

        store.set(hours: 6)

        #expect(store.hasGoal)
        #expect(store.hours == 6)
        #expect(PlayTimeGoalStore(defaults: defaults).hours == 6)
    }

    @Test func theGoalStaysInsideTheHoursTheScreenOffers() {
        let store = PlayTimeGoalStore(defaults: makeDefaults())

        store.set(hours: 0)
        #expect(store.hours == PlayTimeGoalStore.minimumHours)

        store.set(hours: 400)
        #expect(store.hours == PlayTimeGoalStore.maximumHours)

        store.set(hours: 4.4)
        #expect(store.hours == 4)
    }
}
