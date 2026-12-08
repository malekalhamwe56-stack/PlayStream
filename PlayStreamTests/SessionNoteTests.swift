//
//  SessionNoteTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct SessionNoteTests {
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "playstream.notes.\(UUID().uuidString)")!
    }

    private var record: SessionRecord {
        SessionRecord(
            consoleName: "Living room",
            title: "Astro's Playroom",
            startedAt: Date(timeIntervalSince1970: 1_700_000_000),
            duration: 42 * 60,
            consoleModel: .playStation5,
            resolutionLabel: "1080p",
            frameRate: 60,
            averageRoundTrip: 0.012,
            droppedFrames: 3,
            route: .localNetwork,
            codecLabel: "H.264"
        )
    }

    @Test func aSessionStartsWithNoNote() {
        let notes = SessionNoteStore(defaults: makeDefaults())

        #expect(notes.note(for: record.id) == nil)
    }

    @Test func aNoteIsKeptTrimmedForTheNextLaunch() throws {
        // One record for the whole test: each read of `record` makes a new ID.
        let record = self.record
        let defaults = makeDefaults()
        let notes = SessionNoteStore(defaults: defaults)

        notes.set("  Aim assist off, much better.  ", for: record.id)

        let kept = try #require(notes.note(for: record.id))
        #expect(kept == "Aim assist off, much better.")
        #expect(SessionNoteStore(defaults: defaults).note(for: record.id) == "Aim assist off, much better.")
    }

    @Test func editingANoteReplacesIt() {
        let record = self.record
        let notes = SessionNoteStore(defaults: makeDefaults())

        notes.set("First go", for: record.id)
        notes.set("Second go", for: record.id)

        #expect(notes.note(for: record.id) == "Second go")
    }

    @Test func aNoteOfNothingRemovesIt() {
        let record = self.record
        let defaults = makeDefaults()
        let notes = SessionNoteStore(defaults: defaults)

        notes.set("Worth keeping", for: record.id)
        notes.set("   \n ", for: record.id)

        #expect(notes.note(for: record.id) == nil)
        #expect(SessionNoteStore(defaults: defaults).note(for: record.id) == nil)
    }

    @Test func removingANoteLeavesItRemoved() {
        let record = self.record
        let defaults = makeDefaults()
        let notes = SessionNoteStore(defaults: defaults)

        notes.set("Worth keeping", for: record.id)
        notes.remove(for: record.id)

        #expect(notes.note(for: record.id) == nil)
        #expect(SessionNoteStore(defaults: defaults).note(for: record.id) == nil)
    }

    @Test func aNoteBelongsToOneSessionOnly() {
        let notes = SessionNoteStore(defaults: makeDefaults())
        var other = record
        other.title = "Gran Turismo 7"

        notes.set("Worth keeping", for: record.id)

        #expect(notes.note(for: other.id) == nil)
        #expect(notes.notes.count == 1)
    }

    @Test func aNoteIsLeftOutOfTheSharedSummary() throws {
        let record = self.record
        let notes = SessionNoteStore(defaults: makeDefaults())
        notes.set("Aim assist off, much better.", for: record.id)

        let note = try #require(notes.note(for: record.id))
        let summary = SessionSummaryText.make(for: record)

        #expect(summary.contains(note) == false)
        #expect(summary.contains("Resolution: 1080p"))
    }

    @Test func normalisingKeepsTheWordsAndDropsTheSpaces() {
        #expect(SessionNote.normalised("   ") == nil)
        #expect(SessionNote.normalised("\n\n") == nil)
        #expect(SessionNote.normalised("  A good run  ") == "A good run")
    }
}
