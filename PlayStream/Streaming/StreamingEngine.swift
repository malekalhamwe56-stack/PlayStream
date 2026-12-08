//
//  StreamingEngine.swift
//  PlayStream
//

import AVFoundation
import CoreMedia
import Foundation

/// Runs one stream: it asks the transport for samples, decodes them, draws video
/// and plays audio, and reports what actually happened.
///
/// The engine owns every resource it creates and releases them in `stop()`:
/// the decode session is invalidated, the audio engine is stopped and detached,
/// and the transport task is cancelled.
final class StreamingEngine {
    /// The renderer the player's view draws into.
    let renderer = FrameRenderer()

    private let transport: StreamEngineProviding
    private let sessions: SessionStore?
    private weak var delegate: StreamingEngineDelegate?

    private var task: Task<Void, Never>?
    private let decoder = VideoDecoder()
    private let audioDecoder = AudioDecoder()
    private let audioOutput = AudioOutput()
    private var sync = AVSyncController()

    /// Guards the mutable state below, which is touched from the transport task
    /// and from the main queue. A serial queue is used instead of NSLock because
    /// NSLock is unavailable from async contexts in Swift 6.
    private let stateLock = DispatchQueue(label: "app.playstream.streaming.state")
    private var recorder = StreamMetricsRecorder()
    private var isPaused = false
    private var hasShownAFrame = false
    private var phase: PlayerPhase = .connecting
    private var consoleName = ""
    private var startedAt: Date?
    private var currentConsole: ConsoleProfile?
    private var currentQuality: StreamQualitySettings?
    private var reconnectAttempts = 0
    private var reconnectTask: Task<Void, Never>?
    /// Set while a session is being torn down, so a cancelled task does not look
    /// like an interruption and try to pick the console up again.
    private var isStopping = false

    /// How many times the engine tries to pick the console up again before it
    /// asks the player whether to keep trying. It comes from the route policy.
    static let maximumReconnectAttempts = 3

    private var policy: ConnectionPolicy
    private var currentTransaction: Task<Void, Never>?
    /// Kept for the session record: how the console was reached, and which
    /// codec carried the picture.
    private var currentRoute: ConsoleRoute = .unknown
    private var currentCodecLabel: String?
    private var syncsVideoToAudio = true

    init(
        transport: StreamEngineProviding = AppServices.live.streamEngine,
        sessions: SessionStore? = nil,
        policy: ConnectionPolicy = .localNetwork
    ) {
        self.transport = transport
        self.sessions = sessions
        self.policy = policy
    }

    var capability: StreamingCapability {
        transport.capability
    }

    var qualityOptions: StreamQualityOptions {
        transport.qualityOptions
    }

    /// Changes how long the engine waits and how often it tries again, which is
    /// what the route to the console calls for.
    func update(policy: ConnectionPolicy) {
        stateLock.sync {
            self.policy = policy
        }
    }

    /// Records which route the stream is on, for the session record the player
    /// keeps when it stops.
    func update(route: ConsoleRoute) {
        stateLock.sync {
            currentRoute = route
        }
    }

    func setDelegate(_ delegate: StreamingEngineDelegate) {
        self.delegate = delegate
    }

    // MARK: - Lifecycle

    func start(console: ConsoleProfile, quality: StreamQualitySettings) async {
        guard capability.isAvailable else {
            report(.unavailable(capability))
            return
        }

        reconnectTask?.cancel()
        reconnectTask = nil

        stateLock.sync {
            currentConsole = console
            currentQuality = quality
            consoleName = console.name
            startedAt = Date()
            isStopping = false
        }

        report(.connecting)

        let session: StreamSession
        var timeout: TimeInterval = 0
        stateLock.sync {
            timeout = max(policy.connectTimeout, transport.minimumConnectTimeout)
        }

        do {
            session = try await Self.openSession(
                transport: transport,
                console: console,
                quality: quality,
                timeout: timeout
            )
        } catch {
            // Leaving the player cancels the attempt, which is not a failure.
            if !stateLock.sync(execute: { isStopping }) {
                report(.failed(Self.message(for: error)))
            }
            return
        }

        // The player may have been closed while the console was answering.
        if stateLock.sync(execute: { isStopping }) {
            transport.stop()
            return
        }

        stateLock.sync {
            reconnectAttempts = 0
            syncsVideoToAudio = session.descriptor.syncsVideoToAudio
        }

        // A new session sends its parameter sets again, and a decoder left over
        // from the last one may no longer be usable.
        decoder.invalidate()

        do {
            let playbackFormat = try audioDecoder.prepare(session.descriptor.audioFormat)
            try audioOutput.start(format: playbackFormat)
        } catch {
            // Audio that cannot start does not stop the video: the player says so
            // through the audio path being silent, and the metrics stay truthful.
            audioDecoder.invalidate()
        }

        let codec = session.descriptor.videoCodec
        let framing = session.descriptor.videoFraming

        stateLock.sync {
            currentCodecLabel = codec.displayName
        }

        task = Task.detached(priority: .userInitiated) { [weak self] in
            do {
                for try await sample in session.samples {
                    guard let self else { return }
                    if Task.isCancelled { return }
                    self.handle(sample, codec: codec, framing: framing)
                    // `.ended` has already asked for a reconnect.
                    if case .ended = sample { return }
                }
                if Task.isCancelled { return }
                self?.finish(reason: "The console stopped sending video.")
            } catch {
                if Task.isCancelled { return }
                self?.finish(reason: Self.message(for: error))
            }
        }
    }

    func pause() {
        stateLock.sync {
            isPaused = true
        }
        report(.paused)
    }

    func resume() {
        stateLock.sync {
            isPaused = false
        }
        report(.playing)
    }

    func setMuted(_ isMuted: Bool) {
        audioOutput.setVolume(isMuted ? 0 : 1)
    }

    /// Applies the audio settings: the volume and balance on the player, the
    /// route iOS is asked for, and the offset that keeps a delayed route in
    /// step with the picture.
    func update(audioSettings: AudioSettings) {
        audioOutput.apply(destination: audioSettings.destination)
        audioOutput.setVolume(audioSettings.gain)
        audioOutput.setBalance(audioSettings.balance)
        sync.audioOffset = audioSettings.bluetoothLatencyOffset
    }

    /// Keeps trying after an interruption, waiting longer between each attempt,
    /// and asks the player whether to go on once the attempts run out.
    func requestReconnect(reason: String) {
        reconnectTask?.cancel()

        var stopping = false
        var attempt = 1
        var console: ConsoleProfile?
        var quality: StreamQualitySettings?
        var limit = 0
        var delay: TimeInterval = 0
        stateLock.sync {
            stopping = isStopping
            attempt = reconnectAttempts + 1
            reconnectAttempts = attempt
            console = currentConsole
            quality = currentQuality
            limit = policy.maximumReconnectAttempts
            delay = policy.backoff(attempt: attempt)
        }

        guard !stopping else { return }

        guard attempt <= limit, let console, let quality else {
            report(.needsDecision(reason))
            return
        }

        report(.reconnecting(attempt: attempt))

        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            // `start` cancels any pending reconnect, which must not be this one.
            self.reconnectTask = nil
            await self.start(console: console, quality: quality)
        }
    }

    /// Picks the stream up again by a different route, used when the phone comes
    /// back onto the console's own network. It starts the attempts again because
    /// the link is a different one now.
    func restart(reason: String) {
        var console: ConsoleProfile?
        var quality: StreamQualitySettings?
        stateLock.sync {
            reconnectAttempts = 0
            reconnectTask?.cancel()
            reconnectTask = nil
            console = currentConsole
            quality = currentQuality
        }

        guard let console, let quality else { return }
        report(.reconnecting(attempt: 1))

        task?.cancel()
        task = nil
        decoder.invalidate()
        audioOutput.stop()

        Task { [weak self] in
            await self?.start(console: console, quality: quality)
        }
    }

    /// Keeps trying again after the player chose to resume.
    func resumeAfterDecision() {
        var console: ConsoleProfile?
        var quality: StreamQualitySettings?
        stateLock.sync {
            reconnectAttempts = 0
            console = currentConsole
            quality = currentQuality
        }

        guard let console, let quality else { return }
        Task { [weak self] in
            await self?.start(console: console, quality: quality)
        }
    }

    func stop() {
        stateLock.sync {
            isStopping = true
        }
        task?.cancel()
        task = nil
        reconnectTask?.cancel()
        reconnectTask = nil
        transport.stop()
        decoder.invalidate()
        audioDecoder.invalidate()
        audioOutput.stop()

        var started: Date?
        var shown = false
        var name = ""
        var consoleID: UUID?
        var consoleModel: ConsoleModel?
        var quality: StreamQualitySettings?
        var route: ConsoleRoute = .unknown
        var codecLabel: String?
        var sessionMetrics = StreamMetrics.empty
        stateLock.sync {
            isStopping = true
            started = startedAt
            shown = hasShownAFrame
            name = consoleName
            consoleID = currentConsole?.id
            consoleModel = currentConsole?.model
            quality = currentQuality
            route = currentRoute
            codecLabel = currentCodecLabel
            sessionMetrics = recorder.snapshot(at: Date().timeIntervalSinceReferenceDate)

            hasShownAFrame = false
            startedAt = nil
            currentConsole = nil
            currentQuality = nil
            currentCodecLabel = nil
            currentRoute = .unknown
            reconnectAttempts = 0
        }

        // A session is recorded only when a frame was actually on screen. Its
        // figures are the ones that were measured; anything that was not measured
        // is left empty so the record can say so.
        if shown, let started, let sessions {
            sessions.add(
                SessionRecord(
                    consoleName: name,
                    title: name,
                    startedAt: started,
                    duration: Date().timeIntervalSince(started),
                    consoleID: consoleID,
                    consoleModel: consoleModel,
                    resolutionLabel: quality?.resolution.label,
                    frameRate: quality?.frameRate.rawValue,
                    averageRoundTrip: sessionMetrics.averageRoundTrip,
                    droppedFrames: sessionMetrics.hasVideo ? sessionMetrics.droppedFrames : nil,
                    route: route,
                    codecLabel: codecLabel
                )
            )
        }
    }

    var metrics: StreamMetrics {
        stateLock.sync {
            recorder.snapshot(at: Date().timeIntervalSinceReferenceDate)
        }
    }

    // MARK: - Opening a session

    /// Opens the transport, but not forever: a console that never answers is
    /// reported as unreachable once the route's timeout runs out, rather than
    /// leaving the player waiting behind a spinner.
    private static func openSession(
        transport: StreamEngineProviding,
        console: ConsoleProfile,
        quality: StreamQualitySettings,
        timeout: TimeInterval
    ) async throws -> StreamSession {
        try await withThrowingTaskGroup(of: StreamSession.self) { group in
            group.addTask {
                try await transport.start(console: console, quality: quality)
            }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(max(timeout, 1) * 1_000_000_000))
                throw StreamingError.transportFailed(
                    "The console did not open a stream within \(Int(timeout)) seconds."
                )
            }

            guard let session = try await group.next() else {
                throw StreamingError.transportFailed("The console did not answer.")
            }
            group.cancelAll()
            return session
        }
    }

    // MARK: - Sample handling

    private func handle(_ sample: StreamSample, codec: VideoCodec, framing: VideoFraming) {
        switch sample {
        case .video(let unit):
            recordBytes(unit.data.count)
            let units = NALUnitParser.parse(unit.data, framing: framing, codec: codec)
            guard !units.isEmpty else { return }

            do {
                try decoder.decode(unit, units: units, codec: codec) { [weak self] frame in
                    self?.present(frame)
                }
            } catch {
                report(.failed(Self.message(for: error)))
            }

        case .audio(let unit):
            recordBytes(unit.data.count)
            guard !isPausedNow else { return }
            guard let buffer = try? audioDecoder.decode(unit) else { return }
            audioOutput.play(buffer)

        case .statistics(let statistics):
            stateLock.sync {
                recorder.recordNetwork(
                    jitter: statistics.jitter,
                    roundTripTime: statistics.roundTripTime
                )
            }

        case .haptics(let feedback):
            DispatchQueue.main.async { [weak self] in
                self?.delegate?.engineDidReceiveHaptics(feedback)
            }

        case .interrupted(let attempt):
            _ = attempt
            requestReconnect(reason: "The connection to the console was lost.")

        case .ended(let reason):
            finish(reason: reason)
        }
    }

    private func present(_ frame: VideoDecoder.DecodedFrame) {
        let seconds = CMTimeGetSeconds(frame.presentationTime)
        let videoTime = seconds.isFinite ? seconds : 0
        let decision = stateLock.sync(execute: { syncsVideoToAudio })
            ? sync.decision(videoTime: videoTime, audioTime: audioOutput.currentTime)
            : .present

        guard decision == .present, !isPausedNow else {
            stateLock.sync {
                recorder.recordDroppedFrames(1)
            }
            return
        }

        let decodeTime = decoder.lastDecodeTime
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.renderer.present(frame.pixelBuffer, isHDR: frame.isHDR)

            var alreadyPlaying = false
            self.stateLock.sync {
                self.hasShownAFrame = true
                self.recorder.recordPresentedFrame(
                    at: Date().timeIntervalSinceReferenceDate,
                    decodeTime: decodeTime
                )
                alreadyPlaying = self.phase == .playing
            }

            if !alreadyPlaying {
                self.report(.playing)
            }
        }
    }

    private func recordBytes(_ count: Int) {
        stateLock.sync {
            recorder.recordVideoBytes(count, at: Date().timeIntervalSinceReferenceDate)
        }
    }

    private var isPausedNow: Bool {
        stateLock.sync {
            isPaused
        }
    }

    /// A stream that stopped is picked up again rather than dropped: the engine
    /// retries with backoff and asks the player once the attempts run out. A
    /// paused stream is left alone.
    private func finish(reason: String) {
        if isPausedNow {
            return
        }
        requestReconnect(reason: reason)
    }

    // MARK: - Reporting

    private func report(_ newPhase: PlayerPhase) {
        stateLock.sync {
            phase = newPhase
        }

        DispatchQueue.main.async { [weak self] in
            guard let self, let delegate = self.delegate else { return }
            delegate.engineDidChangePhase(newPhase)
            delegate.engineDidUpdateMetrics(self.metrics)
        }
    }

    private static func message(for error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}

protocol StreamingEngineDelegate: AnyObject {
    func engineDidChangePhase(_ phase: PlayerPhase)
    func engineDidUpdateMetrics(_ metrics: StreamMetrics)
    func engineDidReceiveHaptics(_ feedback: HapticFeedback)
}
