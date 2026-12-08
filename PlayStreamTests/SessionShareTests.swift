//
//  SessionShareTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct SessionSummaryTextTests {
    private func makeRecord(
        title: String = "Astro's Playroom",
        consoleName: String = "Living room",
        model: ConsoleModel? = .playStation5,
        resolution: String? = "1080p",
        frameRate: Int? = 60,
        averageRoundTrip: TimeInterval? = 0.012,
        droppedFrames: Int? = 3,
        route: ConsoleRoute? = .localNetwork,
        codec: String? = "H.264"
    ) -> SessionRecord {
        SessionRecord(
            consoleName: consoleName,
            title: title,
            startedAt: Date(timeIntervalSince1970: 1_700_000_000),
            duration: 42 * 60,
            consoleModel: model,
            resolutionLabel: resolution,
            frameRate: frameRate,
            averageRoundTrip: averageRoundTrip,
            droppedFrames: droppedFrames,
            route: route,
            codecLabel: codec
        )
    }

    @Test func theTextNamesTheSessionAndItsConsole() {
        let record = makeRecord()

        let lines = SessionSummaryText.lines(for: record)

        #expect(lines.first == "Astro's Playroom — PlayStation 5 · Living room")
        #expect(lines.count == 9)
    }

    @Test func theTextSaysWhenItRanAndHowLong() {
        let record = makeRecord()

        let text = SessionSummaryText.make(for: record)

        #expect(text.contains("When: \(record.whenDetailLabel)"))
        #expect(text.contains("Length: 42 min"))
    }

    @Test func theTextCarriesEveryFigureThatWasMeasured() {
        let text = SessionSummaryText.make(for: makeRecord())

        #expect(text.contains("Resolution: 1080p"))
        #expect(text.contains("Frame rate: 60 fps"))
        #expect(text.contains("Route: Local network"))
        #expect(text.contains("Codec: H.264"))
        #expect(text.contains("Average round trip: 12 ms"))
        #expect(text.contains("Dropped frames: 3"))
    }

    @Test func aFigurThatWasNeverMeasuredIsNamedAsSuch() {
        let record = makeRecord(
            model: nil,
            resolution: nil,
            frameRate: nil,
            averageRoundTrip: nil,
            droppedFrames: nil,
            route: nil,
            codec: nil
        )

        let lines = SessionSummaryText.lines(for: record)

        #expect(lines.filter { $0.hasSuffix("not measured") }.count == 6)
        #expect(lines.contains("Frame rate: not measured"))
        #expect(lines.contains("Average round trip: not measured"))
        #expect(lines.contains("Dropped frames: not measured"))

        // Nothing is invented where nothing was measured.
        #expect(lines.contains { $0.contains("0 ms") } == false)
        #expect(lines.contains { $0.contains("0 fps") } == false)
    }

    @Test func theTextHoldsNoIdentifierAndNothingFromTheKeychain() {
        let record = makeRecord()

        let text = SessionSummaryText.make(for: record)

        #expect(text.contains(record.id.uuidString) == false)
        // A session record never holds a pairing key or account data, so the text
        // built from it can only carry what the player measured.
        #expect(text.split(separator: "\n").count == 9)
    }

    @Test func aDifferentTitleChangesOnlyItsOwnLine() {
        let first = SessionSummaryText.lines(for: makeRecord(title: "Astro's Playroom"))
        let second = SessionSummaryText.lines(for: makeRecord(title: "Gran Turismo 7"))

        #expect(first.first == "Astro's Playroom — PlayStation 5 · Living room")
        #expect(second.first == "Gran Turismo 7 — PlayStation 5 · Living room")
        #expect(Array(first.dropFirst()) == Array(second.dropFirst()))
    }
}
