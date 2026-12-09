//
//  StreamingTests.swift
//  PlayStreamTests
//

import CoreMedia
import Foundation
import Testing
@testable import PlayStream

struct NALUnitParserTests {
    /// A one-byte H.264 SPS and PPS, and a keyframe and non-keyframe slice.
    private let sps = Data([0x67, 0x42, 0x00, 0x1E])
    private let pps = Data([0x68, 0xCE, 0x3C, 0x80])
    private let keyframe = Data([0x65, 0x88, 0x84, 0x00])
    private let slice = Data([0x41, 0x9A, 0x02, 0x10])

    private func annexB(_ units: [Data]) -> Data {
        var data = Data()
        for unit in units {
            data.append(contentsOf: [0x00, 0x00, 0x00, 0x01])
            data.append(unit)
        }
        return data
    }

    @Test func splitsAnAnnexBUnitIntoNALUnits() {
        let data = annexB([sps, pps, keyframe])

        let units = NALUnitParser.units(in: data, framing: .annexB)

        #expect(units.count == 3)
        #expect(units[0] == sps)
        #expect(units[1] == pps)
        #expect(units[2] == keyframe)
    }

    @Test func findsTheParameterSetsAndTheKeyframe() {
        let units = NALUnitParser.parse(annexB([sps, pps, keyframe]), framing: .annexB, codec: .h264)

        #expect(units.filter { $0.isParameterSet }.count == 2)
        #expect(units.last?.isKeyFrame == true)
        #expect(units.last?.type == 5)
    }

    @Test func aNonKeyframeSliceIsNotAKeyframe() {
        let units = NALUnitParser.parse(annexB([slice]), framing: .annexB, codec: .h264)

        #expect(units.count == 1)
        #expect(units[0].isKeyFrame == false)
        #expect(units[0].isParameterSet == false)
    }

    @Test func splitsALengthPrefixedUnit() {
        var data = Data()
        for unit in [sps, pps] {
            var length = UInt32(unit.count).bigEndian
            withUnsafeBytes(of: &length) { data.append(contentsOf: $0) }
            data.append(unit)
        }

        let units = NALUnitParser.units(in: data, framing: .lengthPrefixed)

        #expect(units.count == 2)
        #expect(units[0] == sps)
        #expect(units[1] == pps)
    }

    @Test func rebuildsTheFramingVideoToolboxExpects() {
        let data = NALUnitParser.lengthPrefixed([sps, pps])

        #expect(data.count == 4 + sps.count + 4 + pps.count)
        #expect(data.prefix(4) == Data([0x00, 0x00, 0x00, UInt8(sps.count)]))
    }

    @Test func readsHEVCParameterSetTypes() {
        let vps = Data([0x40, 0x01, 0x0C])
        let hevcSPS = Data([0x42, 0x01, 0x01])
        let units = NALUnitParser.parse(
            annexB([vps, hevcSPS]),
            framing: .annexB,
            codec: .h265
        )

        #expect(units.count == 2)
        #expect(units.allSatisfy { $0.isParameterSet })
        #expect(units[0].type == 32)
        #expect(units[1].type == 33)
    }

    @Test func anEmptyPacketProducesNoUnits() {
        #expect(NALUnitParser.units(in: Data(), framing: .annexB).isEmpty)
        #expect(NALUnitParser.units(in: Data(), framing: .lengthPrefixed).isEmpty)
    }
}

struct AVSyncControllerTests {
    private let sync = AVSyncController()

    @Test func showsAFrameWhenThereIsNoAudioClock() {
        #expect(sync.decision(videoTime: 12.0, audioTime: nil) == .present)
    }

    @Test func showsAFrameThatIsCloseToTheAudioClock() {
        #expect(sync.decision(videoTime: 12.020, audioTime: 12.0) == .present)
        #expect(sync.decision(videoTime: 11.980, audioTime: 12.0) == .present)
    }

    @Test func holdsAFrameThatIsTooFarAhead() {
        #expect(sync.decision(videoTime: 12.400, audioTime: 12.0) == .hold)
    }

    @Test func dropsAFrameThatIsFarBehind() {
        #expect(sync.decision(videoTime: 11.500, audioTime: 12.0) == .drop)
    }
}

struct StreamMetricsTests {
    @Test func reportsNothingBeforeAnythingArrives() {
        var recorder = StreamMetricsRecorder()
        let metrics = recorder.snapshot(at: 100)

        #expect(metrics.hasVideo == false)
        #expect(metrics.hasNetwork == false)
        #expect(metrics.fpsLabel == "—")
        #expect(metrics.decodeLabel == "—")
        #expect(metrics.bitrateLabel == "—")
        #expect(metrics.droppedLabel == "—")
        #expect(metrics.jitterLabel == "—")
        #expect(metrics.roundTripLabel == "—")
    }

    @Test func reportsWhatWasMeasured() {
        var recorder = StreamMetricsRecorder()
        for index in 0..<10 {
            recorder.recordPresentedFrame(
                at: 100 + Double(index) * 0.05,
                decodeTime: 0.004
            )
            recorder.recordVideoBytes(3_000, at: 100 + Double(index) * 0.05)
        }
        recorder.recordNetwork(jitter: 0.0018, roundTripTime: 0.012)
        recorder.recordDroppedFrames(2)

        let metrics = recorder.snapshot(at: 100.5)

        #expect(metrics.hasVideo)
        #expect(metrics.hasNetwork)
        #expect(metrics.framesPerSecond > 15)
        #expect(metrics.decodeLabel == "4.0 ms")
        #expect(metrics.droppedLabel == "2")
        #expect(metrics.jitterLabel == "1.8 ms")
        #expect(metrics.roundTripLabel == "12 ms")
        #expect(metrics.bitrateLabel.hasSuffix("Mb/s"))
    }

    @Test func dropsFiguresThatFellOutOfTheWindow() {
        var recorder = StreamMetricsRecorder()
        recorder.recordPresentedFrame(at: 100, decodeTime: 0.005)
        recorder.recordVideoBytes(1_000, at: 100)

        let later = recorder.snapshot(at: 110)

        #expect(later.hasVideo == false)
        #expect(later.framesPerSecond == 0)
    }
}

struct StreamingCapabilityTests {
    @Test func thisBuildReportsThatNoEngineCanStream() {
        let engine = UnavailableStreamEngine()

        #expect(engine.capability.isAvailable == false)
        #expect(engine.capability.headline.isEmpty == false)
        #expect(engine.capability.reasons.isEmpty == false)
    }

    @Test func askingAnUnavailableEngineToStartFailsInsteadOfPretending() async {
        let engine = UnavailableStreamEngine()
        let console = ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42")

        #expect(engine.qualityOptions.hasAnyOption == false)
        #expect(engine.qualityOptions.hiddenNotes.isEmpty == false)

        await #expect(throws: StreamingError.self) {
            _ = try await engine.start(console: console, quality: engine.qualityOptions.recommended)
        }
    }

    @Test func thePlayerOpensOnTheEnginesHonestState() {
        let console = ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42")
        let model = PlayerViewModel(
            console: console,
            transport: UnavailableStreamEngine(),
            sessions: SessionStore(fileURL: TestFiles.storeURL())
        )

        guard case .unavailable(let capability) = model.phase else {
            Issue.record("Expected the player to open on the unavailable state.")
            return
        }
        #expect(capability.isAvailable == false)
        #expect(model.canControl == false)
        #expect(model.metrics == .empty)

        model.start()
        model.stop()

        guard case .unavailable = model.phase else {
            Issue.record("Starting must not change the state when no engine is linked.")
            return
        }
    }
}


struct StreamEngineDetailTests {
    @Test func nothingIsMeasuredBeforeTheStreamConnects() {
        let detail = StreamEngineDetail.none

        #expect(detail.hasMeasurements == false)
        #expect(detail.takionLabel == "—")
    }

    @Test func aConnectedStreamReportsTheEnginesOwnTotals() {
        let detail = StreamEngineDetail(
            packetsLate: 12,
            packetsSkipped: 4,
            fecFailures: 2,
            framesPatched: 7,
            reorderWait: 0.018,
            takionVersion: 12
        )

        #expect(detail.hasMeasurements)
        #expect(detail.lateLabel == "12")
        #expect(detail.skippedLabel == "4")
        #expect(detail.fecLabel == "2")
        #expect(detail.patchedLabel == "7")
        #expect(detail.reorderWaitLabel == "18 ms")
        #expect(detail.takionLabel == "v12")
    }

    @Test func theOverlayStepsThroughBothPagesAndAway() {
        #expect(PerformanceOverlayPage.hidden.next == .player)
        #expect(PerformanceOverlayPage.player.next == .engine)
        #expect(PerformanceOverlayPage.engine.next == .hidden)

        #expect(PerformanceOverlayPage.hidden.isVisible == false)
        #expect(PerformanceOverlayPage.player.isVisible)
        #expect(PerformanceOverlayPage.engine.isVisible)
        #expect(PerformanceOverlayPage.player.title == "Player")
        #expect(PerformanceOverlayPage.engine.title == "chiaki-ng")
    }
}


/// Counts how many sessions the engine asked the transport to open.
private actor SessionRequestCounter {
    private(set) var count = 0

    func increment() {
        count += 1
    }
}

/// A transport that never connects, so every attempt fails at once.
private struct RefusingStreamEngine: StreamEngineProviding {
    let counter: SessionRequestCounter

    var capability: StreamingCapability {
        .available(engineName: "Test engine")
    }

    var qualityOptions: StreamQualityOptions {
        .unavailable
    }

    func start(console: ConsoleProfile, quality: StreamQualitySettings) async throws -> StreamSession {
        await counter.increment()
        throw StreamingError.transportFailed("The console did not answer.")
    }
}

struct ReconnectNowTests {
    private let console = ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42")

    /// A backoff so long the automatic attempt would never fire during a test.
    private let longBackoff = ConnectionPolicy(
        probeTimeout: 1,
        connectTimeout: 1,
        maximumReconnectAttempts: 3,
        backoffBase: 30,
        maximumBackoff: 30
    )

    /// A backoff short enough for the automatic attempts to run through in a test.
    private let shortBackoff = ConnectionPolicy(
        probeTimeout: 1,
        connectTimeout: 1,
        maximumReconnectAttempts: 3,
        backoffBase: 0.05,
        maximumBackoff: 0.05
    )

    /// Polls until the count is reached, for two seconds at most.
    private func waitForCount(_ counter: SessionRequestCounter, atLeast expected: Int) async -> Int {
        for _ in 0..<100 {
            let count = await counter.count
            if count >= expected { return count }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return await counter.count
    }

    @Test func doesNothingWhenNoStreamIsWaitingToReconnect() async {
        let counter = SessionRequestCounter()
        let engine = StreamingEngine(
            transport: RefusingStreamEngine(counter: counter),
            sessions: nil,
            policy: longBackoff
        )

        engine.reconnectNow()
        try? await Task.sleep(nanoseconds: 100_000_000)

        let count = await counter.count
        #expect(count == 0)
    }

    @Test func aManualAttemptDoesNotWaitOutTheBackoff() async {
        let counter = SessionRequestCounter()
        let engine = StreamingEngine(
            transport: RefusingStreamEngine(counter: counter),
            sessions: nil,
            policy: longBackoff
        )

        await engine.start(console: console, quality: StreamQualityOptions.unavailable.recommended)
        engine.requestReconnect(reason: "The connection to the console was lost.")
        engine.reconnectNow()

        // The automatic attempt is thirty seconds away, so a second request means
        // the manual one went straight out.
        let count = await waitForCount(counter, atLeast: 2)
        #expect(count == 2)
        engine.stop()
    }

    @Test func aFailedManualAttemptLeavesTheAutomaticOnesRunning() async {
        let counter = SessionRequestCounter()
        let engine = StreamingEngine(
            transport: RefusingStreamEngine(counter: counter),
            sessions: nil,
            policy: shortBackoff
        )

        await engine.start(console: console, quality: StreamQualityOptions.unavailable.recommended)
        engine.requestReconnect(reason: "The connection to the console was lost.")
        engine.reconnectNow()

        // The first connect, the manual attempt and the three automatic ones that
        // follow it. After that the engine asks the player and stops on its own.
        let reached = await waitForCount(counter, atLeast: 5)
        try? await Task.sleep(nanoseconds: 300_000_000)
        let settled = await counter.count
        #expect(reached == 5)
        #expect(settled == 5)
        engine.stop()
    }
}
