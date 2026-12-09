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

    /// Registration needs the account identifier the app does not collect yet, so
    /// pairing keeps reporting that plainly rather than half-running a handshake.
    static func makePairing() -> PairingEngineProviding {
        UnavailablePairingEngine()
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
            network_smoothing: true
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
        }
        timer.resume()
        statisticsTimer = timer
    }
}

#endif
