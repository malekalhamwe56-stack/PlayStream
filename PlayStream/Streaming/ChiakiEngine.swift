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

    static func makePairing() -> PairingEngineProviding {
        #if canImport(ChiakiKit)
        return ChiakiPairingEngine()
        #else
        return UnavailablePairingEngine()
        #endif
    }

    /// With the engine linked, its own console search runs next to SSDP.
    static func makeDiscovery() -> ConsoleDiscovering {
        #if canImport(ChiakiKit)
        return CombinedDiscoveryService(primary: ChiakiDiscoveryService(), secondary: SSDPDiscoveryService())
        #else
        return SSDPDiscoveryService()
        #endif
    }
}

#if canImport(ChiakiKit)

import ChiakiKit
import CoreMedia

/// chiaki-ng, through its bridge. One stream runs at a time.
final class ChiakiEngine: StreamEngineProviding {
    static let shared = ChiakiEngine()

    private let lock = NSLock()
    private var session: ChiakiSession?

    private init() {
        _ = ChiakiLibrary.isReady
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
            engineName: "chiaki-ng"
        )
    }

    /// Opening a Remote Play session takes several round trips with the console.
    var minimumConnectTimeout: TimeInterval { 30 }

    var inputTransport: InputTransport {
        ChiakiInputTransport(engine: self)
    }

    /// Returns once the console has accepted the stream, and throws with the
    /// engine's own reason when it does not.
    func start(
        console: ConsoleProfile,
        quality: StreamQualitySettings
    ) async throws -> StreamSession {
        guard let credential = registration(for: console) else {
            throw StreamingError.engineUnavailable(
                "\(console.name) has no registration saved on this iPhone, so the engine has nothing to connect with. Pair the console first."
            )
        }

        // The console serves one client at a time, so the old session has to be
        // gone before the next one asks.
        stop()
        await ChiakiSession.waitForTeardown()

        let session = try ChiakiSession(
            console: console,
            quality: quality,
            credential: credential
        )
        replace(with: session)

        do {
            try session.start()
            try await withTaskCancellationHandler {
                try await session.waitUntilConnected()
            } onCancel: {
                session.abortConnecting()
            }
        } catch {
            session.stop()
            throw error
        }

        return StreamSession(descriptor: session.descriptor, samples: session.samples)
    }

    func stop() {
        replace(with: nil)
    }

    func send(_ input: ControllerInput) {
        lock.lock()
        let running = session
        lock.unlock()
        running?.send(input)
    }

    /// Asks a console in rest mode to wake up. It needs the registration, so a
    /// console that was never paired is not sent anything.
    func wake(console: ConsoleProfile) -> Bool {
        guard ChiakiLibrary.isReady, let credential = registration(for: console) else {
            return false
        }
        let key = [UInt8](credential.prefix(16))
        let isPS5 = console.model != .playStation4
        let status = console.host.withCString { host in
            key.withUnsafeBufferPointer { ck_wakeup(host, $0.baseAddress, isPS5) }
        }
        return status == 0
    }

    private func replace(with next: ChiakiSession?) {
        lock.lock()
        let previous = session
        session = next
        lock.unlock()
        previous?.stop()
    }

    /// A completed registration leaves the console's key and the "morning" key,
    /// sixteen bytes each, in one Keychain entry.
    private func registration(for console: ConsoleProfile) -> Data? {
        let store = KeychainPairingCredentialStore()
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
    /// Sessions are destroyed here, off the main thread: destroying one joins the
    /// engine's threads.
    private static let teardownQueue = DispatchQueue(label: "app.playstream.chiaki.teardown")

    /// Guards the handle, the timers and the touch, which are used from the main
    /// thread, the audio pump and the statistics timer.
    private let handleLock = NSLock()
    private var handle: OpaquePointer?
    private var audioTimer: DispatchSourceTimer?
    private var statisticsTimer: DispatchSourceTimer?
    private var touchID: Int32 = -1

    private let connectLock = NSLock()
    private var connectResult: Result<Void, Error>?
    private var connectWaiter: CheckedContinuation<Void, Error>?

    let descriptor: StreamSessionDescriptor
    let samples: AsyncThrowingStream<StreamSample, Error>
    private let continuation: AsyncThrowingStream<StreamSample, Error>.Continuation

    init(
        console: ConsoleProfile,
        quality: StreamQualitySettings,
        credential: Data
    ) throws {
        let bytes = [UInt8](credential)
        let isPS5 = console.model != .playStation4
        // A PS4 only sends H.264.
        let codec: CKCodec = !isPS5
            ? CK_CODEC_H264
            : (quality.isHDR ? CK_CODEC_H265_HDR : CK_CODEC_H265)

        descriptor = StreamSessionDescriptor(
            videoCodec: isPS5 ? .h265 : .h264,
            videoFraming: .annexB,
            audioFormat: AudioStreamFormat(
                codec: .pcm16,
                sampleRate: 48_000,
                channelCount: 2,
                decoderConfiguration: nil
            ),
            // A live stream: frames are shown as they arrive.
            syncsVideoToAudio: false
        )

        let (stream, continuation) = AsyncThrowingStream<StreamSample, Error>.makeStream()
        samples = stream
        self.continuation = continuation

        let height = quality.resolution.height
        let width = height * 16 / 9
        // The console has to be told a number: "automatic" uses chiaki-ng's
        // usual figure for the resolution.
        let bitrate = quality.bitrateMode == .automatic
            ? (height >= 1080 ? 15_000 : 10_000)
            : quality.manualBitrateMbps * 1_000

        var config = CKSessionConfig()
        config.ps5 = isPS5
        config.width = UInt32(width)
        config.height = UInt32(height)
        config.max_fps = UInt32(quality.frameRate.rawValue)
        config.bitrate_kbps = UInt32(max(bitrate, 2_000))
        config.codec = codec
        config.enable_dualsense = true
        config.enable_keyboard = false
        config.packet_loss_max = 0.05
        config.verbose_log = false
        config.enable_takion_v20 = false
        config.network_smoothing = true

        // A C array of sixteen bytes arrives as a tuple, so both keys are copied
        // in through its bytes.
        withUnsafeMutableBytes(of: &config.regist_key) { _ = bytes[0..<16].copyBytes(to: $0) }
        withUnsafeMutableBytes(of: &config.rp_key) { _ = bytes[16..<32].copyBytes(to: $0) }

        var callbacks = CKSessionCallbacks()
        callbacks.user = Unmanaged.passUnretained(self).toOpaque()
        callbacks.on_video = { user, buffer, size, _, _ in
            guard let user, let buffer else { return true }
            Unmanaged<ChiakiSession>.fromOpaque(user)
                .takeUnretainedValue()
                .receiveVideo(buffer, size: Int(size))
            return true
        }
        callbacks.on_event = { user, type, _, message in
            guard let user else { return }
            Unmanaged<ChiakiSession>.fromOpaque(user)
                .takeUnretainedValue()
                .receiveEvent(type, message: message.map { String(cString: $0) })
        }
        callbacks.on_rumble = { user, left, right in
            guard let user else { return }
            Unmanaged<ChiakiSession>.fromOpaque(user)
                .takeUnretainedValue()
                .receiveRumble(left: left, right: right)
        }

        // The host string has to outlive the call that copies it.
        let created: OpaquePointer? = console.host.withCString { host in
            config.host = host
            return ck_session_create(&config, &callbacks)
        }

        guard let created else {
            throw StreamingError.transportFailed(
                "chiaki-ng could not open a session for \(console.name)."
            )
        }
        handle = created
    }

    func start() throws {
        guard let status = withHandle({ ck_session_start($0) }) else {
            throw CancellationError()
        }
        guard status == 0 else {
            throw StreamingError.transportFailed(
                "The console did not open the stream (\(status))."
            )
        }
        startAudioPump()
        startStatistics()
    }

    /// Ends the session. Safe to call more than once and from any thread except
    /// the engine's own callbacks.
    func stop() {
        handleLock.lock()
        let running = handle
        handle = nil
        audioTimer?.cancel()
        statisticsTimer?.cancel()
        audioTimer = nil
        statisticsTimer = nil
        handleLock.unlock()

        // Finished first, so the "stopped" event the teardown produces is not
        // taken for the console dropping us.
        continuation.finish()
        settleConnection(.failure(CancellationError()))

        if let running {
            // The closure keeps this object alive while callbacks can still fire.
            Self.teardownQueue.async {
                ck_session_destroy(running)
                withExtendedLifetime(self) {}
            }
        }
    }

    static func waitForTeardown() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            teardownQueue.async { continuation.resume() }
        }
    }

    // MARK: - Connecting

    func waitUntilConnected() async throws {
        try await withCheckedThrowingContinuation { (waiter: CheckedContinuation<Void, Error>) in
            connectLock.lock()
            if let result = connectResult {
                connectLock.unlock()
                waiter.resume(with: result)
                return
            }
            connectWaiter = waiter
            connectLock.unlock()
        }
    }

    func abortConnecting() {
        settleConnection(.failure(CancellationError()))
    }

    /// The first answer wins; later ones are ignored.
    private func settleConnection(_ result: Result<Void, Error>) {
        connectLock.lock()
        guard connectResult == nil else {
            connectLock.unlock()
            return
        }
        connectResult = result
        let waiter = connectWaiter
        connectWaiter = nil
        connectLock.unlock()
        waiter?.resume(with: result)
    }

    // MARK: - What the console sends

    private func receiveVideo(_ buffer: UnsafePointer<UInt8>, size: Int) {
        let data = Data(bytes: buffer, count: size)
        continuation.yield(
            .video(
                VideoAccessUnit(
                    data: data,
                    presentationTime: CMClockGetTime(CMClockGetHostTimeClock())
                )
            )
        )
    }

    private func receiveEvent(_ type: CKEventType, message: String?) {
        switch type.rawValue {
        case CK_EVENT_CONNECTED.rawValue:
            settleConnection(.success(()))
        case CK_EVENT_LOGIN_PIN_REQUEST.rawValue:
            settleConnection(.failure(StreamingError.transportFailed(
                "The console asks for your user passcode, which PlayStream cannot enter yet. On the console, turn the passcode off for this user under Users and Accounts, then connect again."
            )))
        case CK_EVENT_QUIT.rawValue:
            let reason = message ?? "The console ended the stream."
            settleConnection(.failure(StreamingError.transportFailed(reason)))
            continuation.yield(.ended(reason))
            continuation.finish()
        default:
            break
        }
    }

    private func receiveRumble(left: UInt8, right: UInt8) {
        continuation.yield(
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
        var pad = CKPadState()
        pad.l2 = UInt8(max(0, min(input.leftTrigger, 1)) * 255)
        pad.r2 = UInt8(max(0, min(input.rightTrigger, 1)) * 255)
        // The app's sticks report up as positive; the console expects the
        // opposite.
        pad.left_x = Self.axis(input.leftStick.x)
        pad.left_y = Self.axis(-input.leftStick.y)
        pad.right_x = Self.axis(input.rightStick.x)
        pad.right_y = Self.axis(-input.rightStick.y)
        for button in input.buttons {
            pad.buttons |= Self.mask(for: button)
        }
        if input.isHomePressed {
            pad.buttons |= UInt32(CK_BUTTON_PS.rawValue)
        }

        handleLock.lock()
        defer { handleLock.unlock() }
        guard let handle else { return }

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

    private static func axis(_ value: CGFloat) -> Int16 {
        guard value.isFinite else { return 0 }
        return Int16(max(-1, min(value, 1)) * 32_767)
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

    private func withHandle<T>(_ body: (OpaquePointer) -> T) -> T? {
        handleLock.lock()
        defer { handleLock.unlock() }
        guard let handle else { return nil }
        return body(handle)
    }

    // MARK: - Pulls

    /// The engine decodes the console's audio itself, so it is pulled: the pump
    /// reads what has arrived and hands it on as linear PCM.
    private func startAudioPump() {
        let timer = DispatchSource.makeTimerSource(
            queue: DispatchQueue(label: "app.playstream.chiaki.audio", qos: .userInteractive)
        )
        timer.schedule(deadline: .now(), repeating: .milliseconds(10))
        timer.setEventHandler { [weak self] in
            self?.pumpAudio()
        }
        timer.resume()
        handleLock.lock()
        audioTimer = timer
        handleLock.unlock()
    }

    private func pumpAudio() {
        let frames = 480
        // A late timer finds more than one chunk waiting, so it catches up.
        for _ in 0..<8 {
            var buffer = [Int16](repeating: 0, count: frames * 2)
            let read = buffer.withUnsafeMutableBufferPointer { pointer -> Int in
                guard let base = pointer.baseAddress else { return 0 }
                return withHandle { Int(ck_session_audio_read($0, base, frames)) } ?? 0
            }
            guard read > 0 else { return }

            let data = buffer.withUnsafeBufferPointer { pointer in
                Data(bytes: pointer.baseAddress!, count: read * 2 * MemoryLayout<Int16>.size)
            }
            continuation.yield(
                .audio(
                    AudioAccessUnit(
                        data: data,
                        presentationTime: CMClockGetTime(CMClockGetHostTimeClock()),
                        format: descriptor.audioFormat
                    )
                )
            )
            guard read == frames else { return }
        }
    }

    private func startStatistics() {
        let timer = DispatchSource.makeTimerSource(
            queue: DispatchQueue(label: "app.playstream.chiaki.stats")
        )
        timer.schedule(deadline: .now() + 1, repeating: .seconds(1))
        timer.setEventHandler { [weak self] in
            guard let self, let milliseconds = self.withHandle({ ck_session_rtt_ms($0) }) else { return }
            self.continuation.yield(
                .statistics(StreamStatistics(jitter: 0, roundTripTime: milliseconds / 1_000))
            )
        }
        timer.resume()
        handleLock.lock()
        statisticsTimer = timer
        handleLock.unlock()
    }
}

#endif
