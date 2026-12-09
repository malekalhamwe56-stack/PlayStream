//
//  ChiakiEngine.swift
//  PlayStream
//
//  The console engine. chiaki-ng's library is built for iOS as ChiakiKit and
//  linked through its small C bridge (ck_*). Everything here is compiled only when
//  that library is in the build: a build without it keeps the honest "no engine
//  linked" screens the rest of the app already has.
//
//  chiaki-ng is AGPL-3.0-only, the same licence as this app. See LICENSE and
//  THIRD-PARTY-NOTICES.md.
//

import Foundation

/// The one place that decides which engine a build was made with, so every screen
/// gets the same answer about what the build can do.
enum StreamEngineFactory {
    static func makeStreaming() -> StreamEngineProviding {
        #if canImport(ChiakiKit)
        return ChiakiEngine.shared
        #else
        return UnavailableStreamEngine()
        #endif
    }

    static func makeInputTransport() -> InputTransport {
        #if canImport(ChiakiKit)
        return ChiakiEngine.shared.inputTransport
        #else
        return UnavailableInputTransport()
        #endif
    }

    /// Registration is chiaki-ng's own handshake, run with the account identifier
    /// the PlayStation Network sign-in left in the Keychain.
    static func makePairing() -> PairingEngineProviding {
        #if canImport(ChiakiKit)
        return ChiakiPairingEngine()
        #else
        return UnavailablePairingEngine()
        #endif
    }

    /// A console in standby is woken with chiaki-ng's own wake packet, sent with
    /// the registration key the console issued.
    static func makeWaker() -> ConsoleWaking {
        #if canImport(ChiakiKit)
        return ChiakiConsoleWaker()
        #else
        return UnavailableConsoleWaker()
        #endif
    }

    /// What a console has open comes from the console's own status reply, which
    /// chiaki-ng asks for.
    static func makeStatusReader() -> ConsoleStatusProviding {
        #if canImport(ChiakiKit)
        return ChiakiConsoleStatusReader()
        #else
        return UnavailableConsoleStatusReader()
        #endif
    }
}

#if canImport(ChiakiKit)

import ChiakiKit
import CoreMedia

/// chiaki-ng, through its bridge. One stream runs at a time.
final class ChiakiEngine: StreamEngineProviding {
    static let shared = ChiakiEngine()

    /// The session is created and dropped from a task, so what is running is
    /// read and written on this one queue rather than behind a lock.
    private let stateQueue = DispatchQueue(label: "app.playstream.chiaki.state")
    private var session: ChiakiSession?

    private init() {
        ck_lib_init()
    }

    var capability: StreamingCapability {
        .available(engineName: "chiaki-ng")
    }

    /// What the engine is asked for, and the range its bridge accepts. The
    /// settings screen shows only these.
    var qualityOptions: StreamQualityOptions {
        StreamQualityOptions.available(
            resolution: .hd1080,
            frameRate: .fps60,
            bitrateRange: 5...50,
            supportsHDR: true,
            supportsNetworkSmoothing: true,
            engineName: "chiaki-ng"
        )
    }

    var inputTransport: InputTransport {
        ChiakiInputTransport(engine: self)
    }

    func start(
        console: ConsoleProfile,
        quality: StreamQualitySettings
    ) async throws -> StreamSession {
        guard let credential = registration(for: console) else {
            throw StreamingError.engineUnavailable(
                "\(console.name) has no registration saved on this iPhone, so the engine has nothing to connect with. Pair the console first."
            )
        }

        let session = try ChiakiSession(
            console: console,
            quality: quality,
            credential: credential
        )
        try session.start()

        stateQueue.sync {
            self.session?.stop()
            self.session = session
        }

        return StreamSession(descriptor: session.descriptor, samples: session.samples)
    }

    func stop() {
        let running = stateQueue.sync { () -> ChiakiSession? in
            let running = session
            session = nil
            return running
        }
        running?.stop()
    }

    func send(_ input: ControllerInput) {
        let running = stateQueue.sync { session }
        running?.send(input)
    }

    /// A completed registration leaves the console's key and the "morning" key,
    /// sixteen bytes each, in one Keychain entry.
    private func registration(for console: ConsoleProfile) -> Data? {
        let store: PairingCredentialStoring = KeychainPairingCredentialStore()
        guard let credential = try? store.credential(for: console.id),
              !credential.isExpired(),
              credential.registrationKey.count == 32
        else {
            return nil
        }
        return credential.registrationKey
    }
}

/// Hands what the pad and the on-screen controls report to the running session.
struct ChiakiInputTransport: InputTransport {
    let engine: ChiakiEngine

    var isAvailable: Bool { true }

    func send(_ input: ControllerInput) throws {
        engine.send(input)
    }
}

/// One chiaki session: what it produces, and what is sent back.
final class ChiakiSession {
    private var handle: OpaquePointer?
    private var continuation: AsyncThrowingStream<StreamSample, Error>.Continuation?
    private var audioTimer: DispatchSourceTimer?
    private var statisticsTimer: DispatchSourceTimer?
    private var touchID: Int32 = -1

    let descriptor: StreamSessionDescriptor
    let samples: AsyncThrowingStream<StreamSample, Error>

    init(
        console: ConsoleProfile,
        quality: StreamQualitySettings,
        credential: Data
    ) throws {
        let bytes = [UInt8](credential)
        let isPS5 = console.model != .playStation4
        let codec: CKCodec = quality.isHDR
            ? CK_CODEC_H265_HDR
            : (isPS5 ? CK_CODEC_H265 : CK_CODEC_H264)

        descriptor = StreamSessionDescriptor(
            videoCodec: codec.rawValue == CK_CODEC_H264.rawValue ? .h264 : .h265,
            videoFraming: .annexB,
            audioFormat: AudioStreamFormat(
                codec: .pcm16,
                sampleRate: 48_000,
                channelCount: 2,
                decoderConfiguration: nil
            )
        )

        var stream: AsyncThrowingStream<StreamSample, Error>!
        var continuation: AsyncThrowingStream<StreamSample, Error>.Continuation!
        (stream, continuation) = AsyncThrowingStream.makeStream()
        samples = stream
        self.continuation = continuation

        let bitrate = quality.bitrateMode == .automatic
            ? 0
            : quality.manualBitrateMbps * 1_000
        let height = quality.resolution.height
        let width = height * 16 / 9

        var config = CKSessionConfig(
            host: nil,
            ps5: isPS5,
            regist_key: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0),
            rp_key: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0),
            width: UInt32(width),
            height: UInt32(height),
            max_fps: UInt32(quality.frameRate.rawValue),
            bitrate_kbps: UInt32(max(bitrate, 0)),
            codec: codec,
            enable_dualsense: true,
            enable_keyboard: false,
            packet_loss_max: 0.05,
            verbose_log: false,
            enable_takion_v20: isPS5,
            // The switch on the Streaming screen: chiaki-ng's own smoothing, which
            // waits a little longer for a late packet instead of freezing.
            network_smoothing: quality.networkSmoothing
        )

        // A C array of sixteen bytes arrives as a tuple, so both keys are copied
        // in through its address.
        withUnsafeMutablePointer(to: &config.regist_key) { pointer in
            pointer.withMemoryRebound(to: UInt8.self, capacity: 16) { destination in
                for index in 0..<16 { destination[index] = bytes[index] }
            }
        }
        withUnsafeMutablePointer(to: &config.rp_key) { pointer in
            pointer.withMemoryRebound(to: UInt8.self, capacity: 16) { destination in
                for index in 0..<16 { destination[index] = bytes[16 + index] }
            }
        }

        let user = Unmanaged.passUnretained(self).toOpaque()
        let callbacks = CKSessionCallbacks(
            on_video: { user, buffer, size, _, _ in
                guard let user, let buffer else { return true }
                Unmanaged<ChiakiSession>.fromOpaque(user)
                    .takeUnretainedValue()
                    .receiveVideo(buffer, size: size)
                return true
            },
            on_event: { user, type, _, message in
                guard let user else { return }
                Unmanaged<ChiakiSession>.fromOpaque(user)
                    .takeUnretainedValue()
                    .receiveEvent(type, message: message)
            },
            on_rumble: { user, left, right in
                guard let user else { return }
                Unmanaged<ChiakiSession>.fromOpaque(user)
                    .takeUnretainedValue()
                    .receiveRumble(left: left, right: right)
            },
            on_trigger_effects: nil,
            on_haptics: nil,
            on_pad_info: nil,
            on_log: nil,
            user: user
        )

        // The host string has to outlive the call that copies it.
        let created: OpaquePointer? = console.host.withCString { host in
            config.host = host
            return ck_session_create(&config, [callbacks].withUnsafeBufferPointer { $0.baseAddress })
        }

        guard let created else {
            throw StreamingError.transportFailed(
                "chiaki-ng could not open a session for \(console.name)."
            )
        }
        handle = created
    }

    func start() throws {
        guard let handle else { return }
        let status = ck_session_start(handle)
        guard status == 0 else {
            throw StreamingError.transportFailed(
                "The console did not open the stream (\(status))."
            )
        }
        startAudioPump()
        startStatistics()
    }

    func stop() {
        audioTimer?.cancel()
        statisticsTimer?.cancel()
        audioTimer = nil
        statisticsTimer = nil

        if let handle {
            ck_session_stop(handle)
            ck_session_destroy(handle)
        }
        handle = nil
        continuation?.finish()
        continuation = nil
    }

    // MARK: - What the console sends

    private func receiveVideo(_ buffer: UnsafePointer<UInt8>, size: Int) {
        let data = Data(bytes: buffer, count: size)
        continuation?.yield(
            .video(
                VideoAccessUnit(
                    data: data,
                    presentationTime: CMClockGetTime(CMClockGetHostTimeClock())
                )
            )
        )
    }

    private func receiveEvent(_ type: CKEventType, message: UnsafePointer<CChar>?) {
        switch type.rawValue {
        case CK_EVENT_CONNECTED.rawValue:
            continuation?.yield(.statistics(StreamStatistics(jitter: 0, roundTripTime: 0)))
        case CK_EVENT_QUIT.rawValue:
            let reason = message.map { String(cString: $0) } ?? "The console ended the stream."
            continuation?.yield(.ended(reason))
            continuation?.finish()
        default:
            break
        }
    }

    private func receiveRumble(left: UInt8, right: UInt8) {
        continuation?.yield(
            .haptics(
                HapticFeedback(
                    lowFrequency: Float(left) / 255,
                    highFrequency: Float(right) / 255,
                    duration: 0.15,
                    triggerResistance: nil
                )
            )
        )
    }

    // MARK: - What the app sends

    func send(_ input: ControllerInput) {
        guard let handle else { return }

        var pad = CKPadState(
            buttons: 0,
            l2: UInt8(max(0, min(input.leftTrigger, 1)) * 255),
            r2: UInt8(max(0, min(input.rightTrigger, 1)) * 255),
            left_x: Int16(input.leftStick.x * 32_767),
            left_y: Int16(input.leftStick.y * 32_767),
            right_x: Int16(input.rightStick.x * 32_767),
            right_y: Int16(input.rightStick.y * 32_767)
        )
        for button in input.buttons {
            pad.buttons |= Self.mask(for: button)
        }
        ck_session_set_pad(handle, &pad)

        // The touch surface reports a position in its own 0...1 space.
        if let touchpad = input.touchpad, touchpad.isTouching {
            let x = UInt16(max(0, min(touchpad.x, 1)) * 1_919)
            let y = UInt16(max(0, min(touchpad.y, 1)) * 1_079)
            if touchID < 0 {
                touchID = ck_session_touch_start(handle, x, y)
            } else {
                ck_session_touch_move(handle, touchID, x, y)
            }
        } else if touchID >= 0 {
            ck_session_touch_stop(handle, touchID)
            touchID = -1
        }
    }

    private static func mask(for button: ControllerButton) -> UInt32 {
        switch button {
        case .cross: return UInt32(CK_BUTTON_CROSS.rawValue)
        case .circle: return UInt32(CK_BUTTON_MOON.rawValue)
        case .square: return UInt32(CK_BUTTON_BOX.rawValue)
        case .triangle: return UInt32(CK_BUTTON_PYRAMID.rawValue)
        case .left: return UInt32(CK_BUTTON_DPAD_LEFT.rawValue)
        case .right: return UInt32(CK_BUTTON_DPAD_RIGHT.rawValue)
        case .up: return UInt32(CK_BUTTON_DPAD_UP.rawValue)
        case .down: return UInt32(CK_BUTTON_DPAD_DOWN.rawValue)
        case .l1: return UInt32(CK_BUTTON_L1.rawValue)
        case .r1: return UInt32(CK_BUTTON_R1.rawValue)
        case .l3: return UInt32(CK_BUTTON_L3.rawValue)
        case .r3: return UInt32(CK_BUTTON_R3.rawValue)
        case .options: return UInt32(CK_BUTTON_OPTIONS.rawValue)
        case .create: return UInt32(CK_BUTTON_SHARE.rawValue)
        case .touchpad: return UInt32(CK_BUTTON_TOUCHPAD.rawValue)
        case .l2, .r2: return 0
        }
    }

    // MARK: - Pulls

    /// The engine decodes the console's audio itself, so it is pulled: the pump
    /// reads what has arrived and hands it on as linear PCM.
    private func startAudioPump() {
        let timer = DispatchSource.makeTimerSource(
            queue: DispatchQueue(label: "app.playstream.chiaki.audio")
        )
        timer.schedule(deadline: .now(), repeating: .milliseconds(10))
        timer.setEventHandler { [weak self] in
            self?.pumpAudio()
        }
        timer.resume()
        audioTimer = timer
    }

    private func pumpAudio() {
        guard let handle else { return }

        let frames = 480
        var buffer = [Int16](repeating: 0, count: frames * 2)
        let read = buffer.withUnsafeMutableBufferPointer { pointer -> Int in
            guard let base = pointer.baseAddress else { return 0 }
            return ck_session_audio_read(handle, base, frames)
        }
        guard read > 0 else { return }

        let data = buffer.withUnsafeBufferPointer { pointer in
            Data(bytes: pointer.baseAddress!, count: read * 2 * MemoryLayout<Int16>.size)
        }
        continuation?.yield(
            .audio(
                AudioAccessUnit(
                    data: data,
                    presentationTime: CMClockGetTime(CMClockGetHostTimeClock()),
                    format: AudioStreamFormat(
                        codec: .pcm16,
                        sampleRate: 48_000,
                        channelCount: 2,
                        decoderConfiguration: nil
                    )
                )
            )
        )
    }

    private func startStatistics() {
        let timer = DispatchSource.makeTimerSource(
            queue: DispatchQueue(label: "app.playstream.chiaki.stats")
        )
        timer.schedule(deadline: .now() + 1, repeating: .seconds(1))
        timer.setEventHandler { [weak self] in
            guard let self, let handle = self.handle else { return }
            let roundTrip = ck_session_rtt_ms(handle) / 1_000
            self.continuation?.yield(
                .statistics(StreamStatistics(jitter: 0, roundTripTime: roundTrip))
            )

            // chiaki-ng's own counters, reported only once the stream connection is
            // up: before that it has measured nothing and says so.
            let detail = Self.detail(of: handle)
            if detail.hasMeasurements {
                self.continuation?.yield(.engineDetail(detail))
            }
        }
        timer.resume()
        statisticsTimer = timer
    }

    /// What chiaki-ng measures itself, read from its running totals.
    private static func detail(of handle: OpaquePointer) -> StreamEngineDetail {
        var stats = CKNetStats()
        ck_session_net_stats(handle, &stats)

        return StreamEngineDetail(
            packetsLate: Int(stats.packets_late),
            packetsSkipped: Int(stats.packets_skipped),
            fecFailures: Int(stats.fec_failures),
            framesPatched: Int(stats.frames_patched),
            reorderWait: stats.reorder_wait_ms / 1_000,
            takionVersion: Int(ck_session_takion_version(handle))
        )
    }
}

// MARK: - Registration

/// chiaki-ng's registration handshake. The console is put into its link mode,
/// the eight digits it shows are sent with the account identifier from the PSN
/// sign-in, and the console answers with the keys it will accept next time.
struct ChiakiPairingEngine: PairingEngineProviding {
    var capability: PairingCapability {
        .available(engineName: "chiaki-ng")
    }

    func steps(for console: ConsoleProfile) -> [PairingStep] {
        [
            PairingStep(id: "account", title: "PlayStation Network account"),
            PairingStep(id: "code", title: "The eight digits on \(console.name)"),
            PairingStep(id: "handshake", title: "The console's answer"),
            PairingStep(id: "keychain", title: "The registration key in the Keychain")
        ]
    }

    func pair(
        _ request: PairingRequest,
        onProgress: @escaping (PairingProgress) -> Void
    ) async throws -> PairingCredential {
        var states = steps(for: request.console).map { PairingStepState(step: $0) }
        func report(_ index: Int, _ status: PairingStepStatus) {
            states[index].status = status
            onProgress(PairingProgress(stepStates: states))
        }

        // Nothing is sent before there is an account to register against.
        guard let account = request.account,
              let identifier = account.identifierBytes,
              identifier.count == 8
        else {
            let message = PairingError.signInRequired.errorDescription ?? "Sign in first."
            report(0, .failed(message))
            throw PairingError.signInRequired
        }
        report(0, .succeeded)

        guard let pin = request.pin else {
            let message = PairingError.invalidCode.errorDescription ?? "The code is not eight digits."
            report(1, .failed(message))
            throw PairingError.invalidCode
        }
        report(1, .succeeded)

        report(2, .running)
        let keys = try await ChiakiRegistration.run(
            console: request.console,
            pin: pin,
            identifier: identifier
        )
        report(2, .succeeded)

        report(3, .running)
        let credential = PairingCredential(
            registrationKey: keys,
            accountIdentifier: account.accountIdentifier,
            accountOnlineName: account.onlineName,
            consoleHost: request.console.host,
            issuedAt: Date(),
            expiresAt: nil
        )
        report(3, .succeeded)

        return credential
    }
}

/// One registration, waited on from the task that asked for it: chiaki's own
/// thread calls back once, and the answer is carried to that task.
private enum ChiakiRegistration {
    /// The registration key the console issued and the key that protects the
    /// stream, sixteen bytes each, in the order the session reads them.
    static func run(console: ConsoleProfile, pin: UInt32, identifier: Data) async throws -> Data {
        let waiter = RegistrationWaiter()
        let isPS5 = console.model != .playStation4
        let bytes = [UInt8](identifier)

        let handle: OpaquePointer? = console.host.withCString { host in
            bytes.withUnsafeBufferPointer { account in
                ck_regist_start(
                    host,
                    isPS5,
                    account.baseAddress,
                    pin,
                    registrationCallback,
                    Unmanaged.passRetained(waiter).toOpaque()
                )
            }
        }

        guard let handle else {
            throw PairingError.engineUnavailable(
                "chiaki-ng could not start the registration with \(console.name), so nothing was sent."
            )
        }
        waiter.attach(handle)

        let registered = try await waiter.wait()

        var keys = Data()
        withUnsafeBytes(of: registered.regist_key) { keys.append(contentsOf: $0) }
        withUnsafeBytes(of: registered.rp_key) { keys.append(contentsOf: $0) }
        return keys
    }
}

/// The answer chiaki's registration thread gives, held until the task that
/// started it asks for it.
private final class RegistrationWaiter {
    private let queue = DispatchQueue(label: "app.playstream.chiaki.regist")
    private var handle: OpaquePointer?
    private var answer: Result<CKRegisteredHost, Error>?
    private var waiting: CheckedContinuation<CKRegisteredHost, Error>?

    func attach(_ handle: OpaquePointer) {
        queue.sync {
            self.handle = handle
        }
    }

    func wait() async throws -> CKRegisteredHost {
        try await withCheckedThrowingContinuation { continuation in
            queue.sync {
                if let answer {
                    self.answer = nil
                    continuation.resume(with: answer)
                } else {
                    waiting = continuation
                }
            }
        }
    }

    /// Called from chiaki's own thread. The registration is freed off that
    /// thread, because destroying it joins the thread it would be running on.
    func finish(_ result: Result<CKRegisteredHost, Error>) {
        var continuation: CheckedContinuation<CKRegisteredHost, Error>?
        var finishedHandle: OpaquePointer?

        queue.sync {
            finishedHandle = handle
            handle = nil
            if let waiting {
                self.waiting = nil
                continuation = waiting
            } else {
                answer = result
            }
        }

        continuation?.resume(with: result)

        if let finishedHandle {
            DispatchQueue.global(qos: .utility).async {
                ck_regist_destroy(finishedHandle)
            }
        }
    }
}

/// chiaki's registration callback, which reports once and releases the waiter.
private func registrationCallback(
    _ user: UnsafeMutableRawPointer?,
    _ success: Bool,
    _ host: UnsafePointer<CKRegisteredHost>?,
    _ error: UnsafePointer<CChar>?
) {
    guard let user else { return }
    let waiter = Unmanaged<RegistrationWaiter>.fromOpaque(user).takeRetainedValue()

    if success, let host {
        waiter.finish(.success(host.pointee))
        return
    }

    let detail = error.map { String(cString: $0) }
        ?? "the console did not answer the registration."
    waiter.finish(.failure(PairingError.registrationRejected(detail)))
}

// MARK: - Waking

/// chiaki-ng's wake packet: it turns a console in standby on, and it is sent with
/// the registration key the console itself issued.
struct ChiakiConsoleWaker: ConsoleWaking {
    var isAvailable: Bool { true }

    func wake(console: ConsoleProfile, registrationKey: Data) throws {
        // The console's registration key is an ASCII hex string, sixteen bytes,
        // and that is what the packet carries. Anything else is not sent.
        guard registrationKey.count >= 16 else {
            throw ConsoleWakeError.refused(
                "The saved registration for \(console.name) is too short to wake it. Pair the console again."
            )
        }

        let key = [UInt8](registrationKey.prefix(16))
        let isPS5 = console.model != .playStation4

        let status: Int32 = console.host.withCString { host in
            key.withUnsafeBufferPointer { bytes in
                ck_wakeup(host, bytes.baseAddress, isPS5)
            }
        }

        guard status == 0 else {
            throw ConsoleWakeError.refused(
                "chiaki-ng could not send the wake packet to \(console.name) (\(status))."
            )
        }
    }
}

// MARK: - What the console has open

/// Asks one console for its status, which is where the game it has open is named.
/// chiaki-ng's monitor polls the console directly, so no multicast entitlement is
/// needed; it is stopped as soon as the first reply arrives, or when the wait runs
/// out.
struct ChiakiConsoleStatusReader: ConsoleStatusProviding {
    var isAvailable: Bool { true }

    func status(for console: ConsoleProfile, timeout: TimeInterval) async -> ConsoleRunningStatus? {
        // The waiter is held by this call for as long as the console is asked, so
        // chiaki's callback always finds it alive.
        let waiter = StatusWaiter(consoleID: console.id)

        let monitor: OpaquePointer? = console.host.withCString { host in
            ck_host_monitor_start(host, statusCallback, Unmanaged.passUnretained(waiter).toOpaque())
        }

        guard let monitor else { return nil }
        waiter.attach(monitor)

        return await waiter.wait(timeout: timeout)
    }
}

/// The console's first status reply, held until the task that asked for it takes
/// it. The monitor is stopped off chiaki's own thread, because stopping it joins
/// the thread the callback would be running on.
private final class StatusWaiter {
    private let consoleID: UUID
    private let queue = DispatchQueue(label: "app.playstream.chiaki.status")
    private var monitor: OpaquePointer?
    private var waiting: CheckedContinuation<ConsoleRunningStatus?, Never>?
    private var pending: ConsoleRunningStatus?
    private var hasAnswered = false

    init(consoleID: UUID) {
        self.consoleID = consoleID
    }

    func attach(_ monitor: OpaquePointer) {
        queue.sync {
            self.monitor = monitor
        }
    }

    func wait(timeout: TimeInterval) async -> ConsoleRunningStatus? {
        await withCheckedContinuation { continuation in
            queue.async {
                // A reply can arrive before the task asks for it, so it is kept.
                if self.hasAnswered {
                    continuation.resume(returning: self.pending)
                    return
                }

                self.waiting = continuation
                self.queue.asyncAfter(deadline: .now() + timeout) {
                    self.finish(nil)
                }
            }
        }
    }

    /// Called from chiaki's own thread with the console's status.
    func receive(_ status: CKHostStatus) {
        // A console that is not answering reports UNKNOWN, which is not a reply
        // about what it has open or what it runs.
        guard status.state != CK_HOST_STATE_UNKNOWN else { return }

        var copy = status
        finish(
            ConsoleRunningStatus(
                consoleID: consoleID,
                title: Self.field(&copy.running_app_name, capacity: 128),
                isPS5: status.ps5,
                systemVersion: Self.field(&copy.system_version, capacity: 32),
                nickname: Self.field(&copy.host_name, capacity: 64)
            )
        )
    }

    private func finish(_ status: ConsoleRunningStatus?) {
        var continuation: CheckedContinuation<ConsoleRunningStatus?, Never>?
        var finishedMonitor: OpaquePointer?

        queue.sync {
            guard !hasAnswered else { return }
            hasAnswered = true
            pending = status
            finishedMonitor = monitor
            monitor = nil
            continuation = waiting
            waiting = nil
        }

        continuation?.resume(returning: status)

        if let finishedMonitor {
            DispatchQueue.global(qos: .utility).async {
                ck_host_monitor_stop(finishedMonitor)
            }
        }
    }

    /// One of the console's C string fields as text, and nil when it is empty.
    /// A field arrives as a C array, which Swift gives as a tuple, so it is read
    /// through its address and cut at the first zero byte.
    private static func field<T>(_ tuple: inout T, capacity: Int) -> String? {
        withUnsafePointer(to: &tuple) { pointer in
            pointer.withMemoryRebound(to: UInt8.self, capacity: capacity) { bytes in
                let buffer = UnsafeBufferPointer(start: bytes, count: capacity)
                let value = String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : trimmed
            }
        }
    }
}

/// chiaki's status callback, which reports once and releases the waiter.
private func statusCallback(_ user: UnsafeMutableRawPointer?, _ status: UnsafePointer<CKHostStatus>?) {
    guard let user, let status else { return }
    let waiter = Unmanaged<StatusWaiter>.fromOpaque(user).takeUnretainedValue()
    waiter.receive(status.pointee)
}

#endif
