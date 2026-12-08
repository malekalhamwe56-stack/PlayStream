//
//  SessionConsoleFilterTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct SessionConsoleFilterTests {
    private func makeRecord(
        consoleName: String,
        title: String,
        startedAt: Date,
        duration: TimeInterval = 60
    ) -> SessionRecord {
        SessionRecord(
            consoleName: consoleName,
            title: title,
            startedAt: startedAt,
            duration: duration
        )
    }

    private var records: [SessionRecord] {
        [
            makeRecord(consoleName: "Living room", title: "Astro's Playroom", startedAt: Date(timeIntervalSince1970: 1_000)),
            makeRecord(consoleName: "Bedroom", title: "Gran Turismo 7", startedAt: Date(timeIntervalSince1970: 2_000)),
            makeRecord(consoleName: "Living room", title: "Gran Turismo 7", startedAt: Date(timeIntervalSince1970: 3_000))
        ]
    }

    @Test func allComesFirstThenTheMostRecentlyPlayedConsole() {
        let options = SessionConsoleFilter.options(for: records)

        #expect(options.count == 3)
        #expect(options.first?.isAll == true)
        #expect(options.first?.title == "All")
        #expect(options.map { $0.consoleName } == ["All", "Living room", "Bedroom"])
    }

    @Test func aConsoleIsOnlyOfferedOnce() {
        let options = SessionConsoleFilter.options(for: records)

        #expect(options.filter { $0.consoleName == "Living room" }.count == 1)
    }

    @Test func aConsoleWithNothingInTheHistoryIsNotOffered() {
        let options = SessionConsoleFilter.options(for: records)

        #expect(options.contains { $0.consoleName == "Office" } == false)
    }

    @Test func anEmptyHistoryOffersOnlyAll() {
        let options = SessionConsoleFilter.options(for: [])

        #expect(options.count == 1)
        #expect(options.first?.isAll == true)
    }

    @Test func choosingAConsoleLimitsTheList() {
        let filtered = SessionConsoleFilter.apply("Living room", to: records)

        #expect(filtered.count == 2)
        #expect(filtered.allSatisfy { $0.consoleName == "Living room" })
    }

    @Test func choosingAllKeepsEveryRecord() {
        #expect(SessionConsoleFilter.apply(nil, to: records).count == 3)
    }

    @Test func theFilterKeepsTheOrderItWasGiven() {
        let ordered = SessionSortOrder.newestFirst.sorted(records)
        let filtered = SessionConsoleFilter.apply("Living room", to: ordered)

        #expect(filtered.map { $0.startedAt } == [
            Date(timeIntervalSince1970: 3_000),
            Date(timeIntervalSince1970: 1_000)
        ])
    }

    @Test func theFilterCombinesWithTheSearch() {
        let filtered = SessionConsoleFilter.apply("Living room", to: records)
        let searched = SessionSearch.filter(filtered, query: "turismo")

        #expect(searched.count == 1)
        #expect(searched.first?.startedAt == Date(timeIntervalSince1970: 3_000))
    }

    @Test func aConsoleThatLeftTheHistoryFallsBackToAll() {
        let options = SessionConsoleFilter.options(for: records)

        #expect(SessionConsoleFilter.resolved("Office", options: options) == nil)
        #expect(SessionConsoleFilter.resolved("Living room", options: options) == "Living room")
        #expect(SessionConsoleFilter.resolved(nil, options: options) == nil)
    }

    @Test func theFilterNeverChangesARecord() {
        let original = records
        let options = SessionConsoleFilter.options(for: original)

        _ = SessionConsoleFilter.apply("Bedroom", to: original)

        #expect(original.count == 3)
        #expect(options.count == 3)
        #expect(original.reduce(0) { $0 + $1.duration } == 180)
    }
}
