//
//  SessionDetailTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct SessionRecordDetailTests {
    private func makeRecord(
        resolution: String? = "1080p",
        frameRate: Int? = 60,
        averageRoundTrip: TimeInterval? = 0.012,
        droppedFrames: Int? = 3,
        route: ConsoleRoute? = .localNetwork,
        codec: String? = "H.264"
    ) -> SessionRecord {
        SessionRecord(
            consoleName: "Living room",
            title: "Living room",
            startedAt: Date(timeIntervalSince1970: 1_700_000_000),
            duration: 42 * 60,
            consoleID: UUID(),
            consoleModel: .playStation5,
            resolutionLabel: resolution,
            frameRate: frameRate,
            averageRoundTrip: averageRoundTrip,
            droppedFrames: droppedFrames,
            route: route,
            codecLabel: codec
        )
    }

    @Test func namesTheConsoleAndItsModel() {
        let record = makeRecord()

        #expect(record.consoleSubtitle == "PlayStation 5 · Living room")
        #expect(record.durationLabel == "42 min")
    }

    @Test func showsTheFiguresThatWereMeasured() {
        let record = makeRecord()

        #expect(record.roundTripLabel == "12 ms")
        #expect(record.droppedFramesLabel == "3")
        #expect(record.frameRateLabel == "60 fps")
        #expect(record.resolutionLabelOrMissing == "1080p")
        #expect(record.routeLabel == "Local network")
        #expect(record.codecLabelOrMissing == "H.264")
    }

    @Test func aFigureThatWasNeverMeasuredSaysSo() {
        let record = makeRecord(
            resolution: nil,
            frameRate: nil,
            averageRoundTrip: nil,
            droppedFrames: nil,
            route: nil,
            codec: nil
        )

        #expect(record.roundTripLabel == "not measured")
        #expect(record.droppedFramesLabel == "not measured")
        #expect(record.frameRateLabel == "not measured")
        #expect(record.resolutionLabelOrMissing == "not measured")
        #expect(record.routeLabel == "not measured")
        #expect(record.codecLabelOrMissing == "not measured")
    }

    @Test func aRecordWithoutAModelStillNamesTheConsole() {
        var record = makeRecord()
        record.consoleModel = nil

        #expect(record.consoleSubtitle == "Living room")
    }

    @Test func theWhenFigureCarriesTheDayAndTheTime() {
        let record = SessionRecord(
            consoleName: "Living room",
            title: "Living room",
            startedAt: Date(),
            duration: 60
        )

        #expect(record.whenDetailLabel.hasPrefix("Today "))
        #expect(record.whenDetailLabel.count > "Today ".count)
    }
}

struct SessionRecordPersistenceTests {
    private func makeDefaults() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("PlayStreamTests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("sessions.json")
    }

    @Test func keepsEveryFigureForTheNextLaunch() throws {
        let url = makeDefaults()
        let store = SessionStore(fileURL: url)
        let consoleID = UUID()

        store.add(
            SessionRecord(
                consoleName: "Living room",
                title: "Living room",
                startedAt: Date(),
                duration: 42 * 60,
                consoleID: consoleID,
                consoleModel: .playStation5,
                resolutionLabel: "1440p",
                frameRate: 120,
                averageRoundTrip: 0.02,
                droppedFrames: 7,
                route: .remoteNetwork,
                codecLabel: "H.265"
            )
        )

        let reloaded = SessionStore(fileURL: url)
        let record = try #require(reloaded.records.first)

        #expect(record.consoleID == consoleID)
        #expect(record.consoleModel == .playStation5)
        #expect(record.resolutionLabel == "1440p")
        #expect(record.frameRate == 120)
        #expect(record.droppedFrames == 7)
        #expect(record.route == .remoteNetwork)
        #expect(record.codecLabel == "H.265")
    }

    @Test func anOldRecordWithoutFiguresStillLoads() throws {
        let url = makeDefaults()
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let old = """
        [{"id":"\(UUID().uuidString)","consoleName":"Bedroom","title":"Bedroom","startedAt":"2024-01-02T03:04:05Z","duration":600}]
        """
        try Data(old.utf8).write(to: url)

        let store = SessionStore(fileURL: url)
        let record = try #require(store.records.first)

        #expect(record.consoleName == "Bedroom")
        #expect(record.consoleModel == nil)
        #expect(record.roundTripLabel == "not measured")
        #expect(record.droppedFramesLabel == "not measured")
    }

    @Test func removingASessionKeepsTheOthers() {
        let store = SessionStore(fileURL: makeDefaults())
        let first = SessionRecord(consoleName: "One", title: "One", startedAt: Date(), duration: 60)
        let second = SessionRecord(consoleName: "Two", title: "Two", startedAt: Date(), duration: 120)

        store.add(first)
        store.add(second)
        store.remove(id: first.id)

        #expect(store.records.count == 1)
        #expect(store.records.first?.consoleName == "Two")
    }
}

struct AverageRoundTripTests {
    @Test func nothingIsAveragedBeforeARoundTripIsMeasured() {
        let recorder = StreamMetricsRecorder()

        #expect(recorder.averageRoundTrip == nil)
        #expect(recorder.snapshot(at: 10).averageRoundTrip == nil)
    }

    @Test func averagesEveryRoundTripOfTheSession() {
        var recorder = StreamMetricsRecorder()

        recorder.recordNetwork(jitter: 0.001, roundTripTime: 0.010)
        recorder.recordNetwork(jitter: 0.001, roundTripTime: 0.020)
        recorder.recordNetwork(jitter: 0.001, roundTripTime: 0.030)

        let metrics = recorder.snapshot(at: 10)

        #expect(metrics.averageRoundTrip != nil)
        if let average = metrics.averageRoundTrip {
            #expect(abs(average - 0.020) < 0.0001)
        }
    }

    @Test func anImpossibleRoundTripIsNotAveraged() {
        var recorder = StreamMetricsRecorder()

        recorder.recordNetwork(jitter: 0, roundTripTime: 0)
        recorder.recordNetwork(jitter: 0, roundTripTime: .infinity)

        #expect(recorder.snapshot(at: 10).averageRoundTrip == nil)
    }
}
