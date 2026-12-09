//
//  ConsoleHistoryTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct ConsoleHistoryTests {
    private let calendar = Calendar.current
    private let now = Date()

    private let livingRoom = ConsoleProfile(
        name: "Living room",
        model: .playStation5,
        host: "192.168.1.42"
    )

    private let bedroom = ConsoleProfile(
        name: "Bedroom",
        model: .playStation4,
        host: "192.168.1.43"
    )

    private func makeRecord(
        console: ConsoleProfile?,
        title: String = "Astro's Playroom",
        startedAt: Date,
        duration: TimeInterval,
        withConsoleID: Bool = true
    ) -> SessionRecord {
        SessionRecord(
            consoleName: console?.name ?? "Living room",
            title: title,
            startedAt: startedAt,
            duration: duration,
            consoleID: withConsoleID ? console?.id : nil,
            consoleModel: console?.model
        )
    }

    private var records: [SessionRecord] {
        [
            makeRecord(console: livingRoom, title: "Astro's Playroom", startedAt: now, duration: 65 * 60),
            makeRecord(
                console: livingRoom,
                title: "Gran Turismo 7",
                startedAt: now.addingTimeInterval(-24 * 3_600),
                duration: 110 * 60
            ),
            makeRecord(
                console: bedroom,
                title: "Bloodborne",
                startedAt: now.addingTimeInterval(-48 * 3_600),
                duration: 30 * 60
            )
        ]
    }

    private var history: ConsoleHistory {
        ConsoleHistory.make(
            records: records,
            consoleID: livingRoom.id,
            consoleName: livingRoom.name,
            consoleModel: livingRoom.model
        )
    }

    @Test func onlyThisConsolesSessionsAreCounted() {
        let summary = history

        #expect(summary.sessionCount == 2)
        #expect(summary.sessions.count == 2)
        #expect(summary.sessions.contains { $0.title == "Bloodborne" } == false)
        #expect(summary.totalDuration == 65 * 60 + 110 * 60)
        #expect(summary.totalLabel == "2 h 55 min")
    }

    @Test func theLongestSessionIsTheOneMeasured() throws {
        let summary = history

        let longest = try #require(summary.longestSession)
        #expect(longest.title == "Gran Turismo 7")
        #expect(summary.longestLabel == "1 h 50 min")
    }

    @Test func theSessionsAreListedNewestFirst() {
        let summary = history

        #expect(summary.sessions.map { $0.title } == ["Astro's Playroom", "Gran Turismo 7"])
        #expect(summary.lastPlayedAt == now)
        #expect(summary.lastPlayedLabel(now: now) == "Today")
    }

    @Test func theLastPlayedIsTheNewestSessionOnThisConsole() throws {
        let lastPlayed = try #require(history.lastSession)

        #expect(lastPlayed.title == "Astro's Playroom")
        #expect(lastPlayed.startedAt == now)
    }

    @Test func anotherConsolesNewerSessionIsNeverTheLastPlayed() throws {
        let bedroomHistory = ConsoleHistory.make(
            records: records,
            consoleID: bedroom.id,
            consoleName: bedroom.name,
            consoleModel: bedroom.model
        )

        let lastPlayed = try #require(bedroomHistory.lastSession)

        #expect(lastPlayed.title == "Bloodborne")
        // The living room's session ran later, so it is the one the dashboard
        // does not name for this console.
        #expect(lastPlayed.startedAt < now)
    }

    @Test func aConsoleWithNothingRecordedHasNothingLastPlayed() {
        let history = ConsoleHistory.make(
            records: records,
            consoleID: UUID(),
            consoleName: "Office",
            consoleModel: .playStation5
        )

        #expect(history.lastSession == nil)
    }

    @Test func theLastPlayedSaysHowLongItRan() throws {
        let lastPlayed = try #require(history.lastSession)

        #expect(lastPlayed.durationLabel == "1 h 05 min")
        #expect(lastPlayed.whenLabel.hasPrefix("Today"))
    }

    @Test func theLastPlayedSaysHowLongAgo() {
        let threeDaysAgo = calendar.date(byAdding: .day, value: -3, to: now) ?? now
        let twoWeeksAgo = calendar.date(byAdding: .day, value: -16, to: now) ?? now

        #expect(ConsoleHistory.dayLabel(for: threeDaysAgo, now: now) == "3 days ago")
        #expect(ConsoleHistory.dayLabel(for: twoWeeksAgo, now: now) == "2 weeks ago")
    }

    @Test func aRecordWrittenBeforeIDsWereKeptIsMatchedByItsName() {
        let older = makeRecord(
            console: livingRoom,
            title: "Astro Bot",
            startedAt: now.addingTimeInterval(-72 * 3_600),
            duration: 20 * 60,
            withConsoleID: false
        )

        let history = ConsoleHistory.make(
            records: records + [older],
            consoleID: livingRoom.id,
            consoleName: livingRoom.name,
            consoleModel: livingRoom.model
        )

        #expect(history.sessionCount == 3)
        #expect(history.sessions.contains { $0.title == "Astro Bot" })
    }

    @Test func anotherConsoleWithTheSameNameIsNotCounted() {
        let otherModel = makeRecord(
            console: bedroom,
            title: "Uncharted 4",
            startedAt: now.addingTimeInterval(-96 * 3_600),
            duration: 45 * 60,
            withConsoleID: false
        )
        var sameName = otherModel
        sameName.consoleName = livingRoom.name

        let history = ConsoleHistory.make(
            records: [sameName],
            consoleID: livingRoom.id,
            consoleName: livingRoom.name,
            consoleModel: livingRoom.model
        )

        #expect(history.isEmpty)
    }

    @Test func aConsoleWithNothingRecordedSaysSo() {
        let history = ConsoleHistory.make(
            records: records,
            consoleID: UUID(),
            consoleName: "Office",
            consoleModel: .playStation5
        )

        #expect(history.isEmpty)
        #expect(history.sessionCount == 0)
        #expect(history.totalLabel == "0 min")
        #expect(history.longestSession == nil)
        #expect(history.longestLabel == "—")
        #expect(history.lastPlayedLabel(now: now) == "Never")
    }

    @Test func nothingHereChangesARecord() {
        let original = records

        _ = history

        #expect(original.map { $0.title } == ["Astro's Playroom", "Gran Turismo 7", "Bloodborne"])
        #expect(original.reduce(0) { $0 + $1.duration } == 205 * 60)
    }
}


struct ConsoleHistoryTextTests {
    private let calendar = Calendar.current
    private let now = Date()

    private func makeRecord(
        title: String,
        startedAt: Date,
        duration: TimeInterval
    ) -> SessionRecord {
        SessionRecord(
            consoleName: "Living room",
            title: title,
            startedAt: startedAt,
            duration: duration,
            consoleModel: .playStation5
        )
    }

    private var history: ConsoleHistory {
        ConsoleHistory.make(
            records: [
                makeRecord(title: "Astro's Playroom", startedAt: now, duration: 65 * 60),
                makeRecord(
                    title: "Gran Turismo 7",
                    startedAt: now.addingTimeInterval(-24 * 3_600),
                    duration: 110 * 60
                )
            ],
            consoleID: UUID(),
            consoleName: "Living room",
            consoleModel: .playStation5
        )
    }

    @Test func theTextNamesTheConsoleAndWhatItTotals() {
        let text = ConsoleHistoryText.make(
            consoleName: "Living room",
            history: history,
            now: now,
            calendar: calendar
        )

        #expect(text.contains("Living room — 2 h 55 min on 2 sessions"))
    }

    @Test func theTextSaysWhenItWasLastPlayedAndItsLongestSession() {
        let text = ConsoleHistoryText.make(
            consoleName: "Living room",
            history: history,
            now: now,
            calendar: calendar
        )

        #expect(text.contains("Last played Today · longest session 1 h 50 min"))
    }

    @Test func eachSessionIsOneLineNewestFirst() throws {
        let text = ConsoleHistoryText.make(
            consoleName: "Living room",
            history: history,
            now: now,
            calendar: calendar
        )

        let lines = text.split(separator: "\n").map(String.init)
        let sessions = try #require(lines.last(where: { $0.contains("Astro's Playroom") }))
        let earlier = try #require(lines.last(where: { $0.contains("Gran Turismo 7") }))

        #expect(sessions.hasPrefix("Astro's Playroom — Today, 1 h 05 min"))
        #expect(earlier.hasPrefix("Gran Turismo 7 — Yesterday, 1 h 50 min"))

        // The newest session comes first in the text.
        let order = lines.compactMap { line -> String? in
            if line.contains("Astro's Playroom") { return "newest" }
            if line.contains("Gran Turismo 7") { return "older" }
            return nil
        }
        #expect(order == ["newest", "older"])
    }

    @Test func aConsoleWithNothingRecordedSaysSo() {
        let empty = ConsoleHistory.make(
            records: [],
            consoleID: UUID(),
            consoleName: "Living room",
            consoleModel: .playStation5
        )

        let text = ConsoleHistoryText.make(consoleName: "Living room", history: empty)

        #expect(text == "Living room has no session recorded on this iPhone.")
    }

    @Test func aNoteIsLeftOutOfTheText() {
        let record = makeRecord(title: "Astro's Playroom", startedAt: now, duration: 42 * 60)
        let notes = SessionNoteStore(defaults: UserDefaults(suiteName: "playstream.historytext.\(UUID().uuidString)")!)
        notes.set("Aim assist off, much better.", for: record.id)

        let history = ConsoleHistory.make(
            records: [record],
            consoleID: UUID(),
            consoleName: "Living room",
            consoleModel: .playStation5
        )
        let text = ConsoleHistoryText.make(
            consoleName: "Living room",
            history: history,
            now: now,
            calendar: calendar
        )

        #expect(text.contains("Aim assist off") == false)
        #expect(text.contains("Astro's Playroom"))
    }
}
