//
//  PlayTimeSummaryTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct PlayTimeSummaryTests {
    private let now = Date()

    private func makeRecord(
        consoleName: String,
        title: String,
        startedAt: Date,
        duration: TimeInterval,
        model: ConsoleModel? = .playStation5
    ) -> SessionRecord {
        SessionRecord(
            consoleName: consoleName,
            title: title,
            startedAt: startedAt,
            duration: duration,
            consoleModel: model
        )
    }

    private var records: [SessionRecord] {
        [
            makeRecord(
                consoleName: "Living room",
                title: "Astro's Playroom",
                startedAt: now.addingTimeInterval(-600),
                duration: 30 * 60
            ),
            makeRecord(
                consoleName: "Living room",
                title: "Gran Turismo 7",
                startedAt: now.addingTimeInterval(-1_200),
                duration: 20 * 60
            ),
            makeRecord(
                consoleName: "Bedroom",
                title: "Astro's Playroom",
                startedAt: now.addingTimeInterval(-40 * 24 * 3_600),
                duration: 60 * 60,
                model: .playStation4
            )
        ]
    }

    @Test func todayIsInThisWeekAndThisMonth() {
        #expect(PlayTimePeriod.week.contains(now))
        #expect(PlayTimePeriod.month.contains(now))
        #expect(PlayTimePeriod.all.contains(now))
    }

    @Test func aSessionFromFortyDaysAgoIsOnlyInAll() {
        let old = now.addingTimeInterval(-40 * 24 * 3_600)

        #expect(PlayTimePeriod.week.contains(old) == false)
        #expect(PlayTimePeriod.month.contains(old) == false)
        #expect(PlayTimePeriod.all.contains(old))
    }

    @Test func aSessionInTheFutureIsInNoPeriod() {
        let future = now.addingTimeInterval(2 * 24 * 3_600)

        #expect(PlayTimePeriod.all.contains(future, now: now) == false)
        #expect(PlayTimePeriod.month.contains(future, now: now) == false)
    }

    @Test func thisWeekAddsUpWhatWasPlayedThisWeek() {
        let summary = PlayTimeSummary.make(records: records, period: .week, now: now)

        #expect(summary.sessionCount == 2)
        #expect(summary.totalDuration == 50 * 60)
        #expect(summary.totalLabel == "50 min")
    }

    @Test func thisMonthCountsTheMonthAndTheAverage() {
        let summary = PlayTimeSummary.make(records: records, period: .month, now: now)

        #expect(summary.sessionCount == 2)
        #expect(summary.totalLabel == "50 min")
        #expect(summary.summaryLine == "2 sessions · 25 min on average")
    }

    @Test func allTimeCountsEverySession() {
        let summary = PlayTimeSummary.make(records: records, period: .all, now: now)

        #expect(summary.sessionCount == 3)
        #expect(summary.totalLabel == "1 h 50 min")
        #expect(summary.consoles.count == 2)
    }

    @Test func consolesAreOrderedByWhatWasPlayedMost() throws {
        let summary = PlayTimeSummary.make(records: records, period: .all, now: now)

        #expect(summary.consoles.map { $0.consoleName } == ["Bedroom", "Living room"])

        let bedroom = try #require(summary.consoles.first)
        #expect(bedroom.duration == 60 * 60)
        #expect(bedroom.sessionCount == 1)
        #expect(bedroom.model == .playStation4)
    }

    @Test func theSameConsoleAddsUpAcrossSessions() throws {
        let summary = PlayTimeSummary.make(records: records, period: .week, now: now)

        #expect(summary.consoles.count == 1)

        let livingRoom = try #require(summary.consoles.first)
        #expect(livingRoom.consoleName == "Living room")
        #expect(livingRoom.duration == 50 * 60)
        #expect(livingRoom.sessionCount == 2)
    }

    @Test func theBarsAreMeasuredAgainstTheLongestConsole() {
        let summary = PlayTimeSummary.make(records: records, period: .all, now: now)

        #expect(summary.longestConsoleDuration == 60 * 60)
        if let bedroom = summary.consoles.first {
            #expect(summary.fraction(for: bedroom) == 1)
        }
        if let livingRoom = summary.consoles.last {
            #expect(abs(summary.fraction(for: livingRoom) - (50.0 / 60.0)) < 0.001)
        }
    }

    @Test func aPeriodWithNothingInItSaysSo() {
        let onlyLastYear = [
            makeRecord(
                consoleName: "Office",
                title: "Old",
                startedAt: now.addingTimeInterval(-400 * 24 * 3_600),
                duration: 30 * 60
            )
        ]

        let summary = PlayTimeSummary.make(records: onlyLastYear, period: .week, now: now)

        #expect(summary.isEmpty)
        #expect(summary.sessionCount == 0)
        #expect(summary.consoles.isEmpty)
        #expect(summary.summaryLine == "Sessions you stream will add up here.")
        #expect(summary.totalLabel == "0 min")
    }

    @Test func anEmptyHistoryIsEmptyInEveryPeriod() {
        for period in PlayTimePeriod.allCases {
            let summary = PlayTimeSummary.make(records: [], period: period, now: now)
            #expect(summary.isEmpty)
            #expect(summary.consoles.isEmpty)
        }
    }

    @Test func theLengthsReadInHoursAndMinutes() {
        #expect(PlayTimeSummary.durationLabel(0) == "0 min")
        #expect(PlayTimeSummary.durationLabel(30) == "< 1 min")
        #expect(PlayTimeSummary.durationLabel(42 * 60) == "42 min")
        #expect(PlayTimeSummary.durationLabel(60 * 60) == "1 h")
        #expect(PlayTimeSummary.durationLabel(101 * 60) == "1 h 41 min")
        #expect(PlayTimeSummary.durationLabel(12 * 3_600 + 40 * 60) == "12 h 40 min")
    }

    @Test func theSummaryNeverChangesARecord() {
        let original = records

        _ = PlayTimeSummary.make(records: original, period: .all, now: now)

        #expect(original.map { $0.title } == ["Astro's Playroom", "Gran Turismo 7", "Astro's Playroom"])
        #expect(original.reduce(0) { $0 + $1.duration } == 110 * 60)
    }

    @Test func oneSessionReadsAsOneSession() {
        let single = [
            makeRecord(
                consoleName: "Living room",
                title: "Astro's Playroom",
                startedAt: now,
                duration: 42 * 60
            )
        ]

        let summary = PlayTimeSummary.make(records: single, period: .month, now: now)

        #expect(summary.summaryLine == "1 session · 42 min on average")
    }
}


struct PlayTimeComparisonTests {
    private let calendar = Calendar.current
    private let now = Date()

    private func makeRecord(
        startedAt: Date,
        duration: TimeInterval,
        consoleName: String = "Living room"
    ) -> SessionRecord {
        SessionRecord(
            consoleName: consoleName,
            title: "Astro's Playroom",
            startedAt: startedAt,
            duration: duration,
            consoleModel: .playStation5
        )
    }

    /// A moment inside last week, whatever day today is.
    private var lastWeekMoment: Date {
        let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let lastWeekStart = calendar.date(byAdding: .weekOfYear, value: -1, to: start) ?? start
        return lastWeekStart.addingTimeInterval(3_600)
    }

    /// A moment inside last month.
    private var lastMonthMoment: Date {
        let start = calendar.dateInterval(of: .month, for: now)?.start ?? now
        let lastMonthEnd = calendar.date(byAdding: .day, value: -1, to: start) ?? start
        return lastMonthEnd
    }

    @Test func thisWeekIsSetAgainstLastWeek() throws {
        let records = [
            makeRecord(startedAt: now, duration: 3 * 3_600 + 20 * 60),
            makeRecord(startedAt: lastWeekMoment, duration: 2 * 3_600 + 10 * 60)
        ]

        let comparison = try #require(
            PlayTimeComparison.make(records: records, period: .week, now: now, calendar: calendar)
        )

        #expect(comparison.trend == .more)
        #expect(comparison.previousSessionCount == 1)
        #expect(comparison.previousDuration == 2 * 3_600 + 10 * 60)
        #expect(comparison.currentDuration == 3 * 3_600 + 20 * 60)
        #expect(comparison.line == "This week · 3 h 20 min, 1 h 10 min more than last week")
    }

    @Test func aQuieterWeekSaysLess() throws {
        let records = [
            makeRecord(startedAt: now, duration: 40 * 60),
            makeRecord(startedAt: lastWeekMoment, duration: 80 * 60)
        ]

        let comparison = try #require(
            PlayTimeComparison.make(records: records, period: .week, now: now, calendar: calendar)
        )

        #expect(comparison.trend == .less)
        #expect(comparison.line == "This week · 40 min, 40 min less than last week")
    }

    @Test func anEvenWeekSaysAboutTheSame() throws {
        let records = [
            makeRecord(startedAt: now, duration: 42 * 60),
            makeRecord(startedAt: lastWeekMoment, duration: 42 * 60)
        ]

        let comparison = try #require(
            PlayTimeComparison.make(records: records, period: .week, now: now, calendar: calendar)
        )

        #expect(comparison.trend == .same)
        #expect(comparison.line == "This week · 42 min, about the same as last week")
    }

    @Test func aDifferenceOfSecondsIsTheSame() throws {
        let records = [
            makeRecord(startedAt: now, duration: 42 * 60 + 20),
            makeRecord(startedAt: lastWeekMoment, duration: 42 * 60)
        ]

        let comparison = try #require(
            PlayTimeComparison.make(records: records, period: .week, now: now, calendar: calendar)
        )

        #expect(comparison.trend == .same)
    }

    @Test func aFirstWeekHasNothingToCompareWith() {
        let records = [makeRecord(startedAt: now, duration: 30 * 60)]

        #expect(
            PlayTimeComparison.make(records: records, period: .week, now: now, calendar: calendar) == nil
        )
    }

    @Test func allTimeIsNeverSetAgainstAnything() {
        let records = [
            makeRecord(startedAt: now, duration: 30 * 60),
            makeRecord(startedAt: lastWeekMoment, duration: 30 * 60)
        ]

        #expect(
            PlayTimeComparison.make(records: records, period: .all, now: now, calendar: calendar) == nil
        )
    }

    @Test func thisWeeksSessionsAreNotCountedAgainAsLastWeeks() throws {
        let records = [
            makeRecord(startedAt: now, duration: 50 * 60),
            makeRecord(startedAt: lastWeekMoment, duration: 10 * 60)
        ]

        let comparison = try #require(
            PlayTimeComparison.make(records: records, period: .week, now: now, calendar: calendar)
        )

        #expect(comparison.currentDuration == 50 * 60)
        #expect(comparison.previousDuration == 10 * 60)
        #expect(comparison.line == "This week · 50 min, 40 min more than last week")
    }

    @Test func theEarlierPeriodEndsWhereThisOneStarts() throws {
        let current = try #require(PlayTimePeriod.week.dateInterval(now: now, calendar: calendar))
        let earlier = try #require(PlayTimePeriod.week.previousInterval(now: now, calendar: calendar))

        #expect(earlier.end == current.start)
        #expect(earlier.start < earlier.end)

        // The first instant of this week counts for this week only.
        let records = [
            makeRecord(startedAt: current.start, duration: 50 * 60),
            makeRecord(startedAt: lastWeekMoment, duration: 10 * 60)
        ]
        let comparison = try #require(
            PlayTimeComparison.make(records: records, period: .week, now: now, calendar: calendar)
        )
        #expect(comparison.previousDuration == 10 * 60)
        #expect(PlayTimePeriod.all.previousInterval(now: now, calendar: calendar) == nil)
    }

    @Test func aMonthIsSetAgainstTheMonthBefore() throws {
        let records = [
            makeRecord(startedAt: now, duration: 2 * 3_600),
            makeRecord(startedAt: lastMonthMoment, duration: 3_600)
        ]

        let comparison = try #require(
            PlayTimeComparison.make(records: records, period: .month, now: now, calendar: calendar)
        )

        #expect(comparison.trend == .more)
        #expect(comparison.line == "This month · 2 h, 1 h more than last month")
    }

    @Test func anEmptyHistoryHasNothingToCompare() {
        for period in PlayTimePeriod.allCases {
            #expect(PlayTimeComparison.make(records: [], period: period, now: now, calendar: calendar) == nil)
        }
    }
}
