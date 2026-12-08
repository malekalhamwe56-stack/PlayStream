//
//  StreamMetrics.swift
//  PlayStream
//

import Foundation

struct StreamMetrics: Equatable {
    var framesPerSecond: Double = 0
    var decodeTime: TimeInterval = 0
    var bitrate: Double = 0
    var droppedFrames: Int = 0
    var jitter: TimeInterval = 0
    var roundTripTime: TimeInterval = 0
    /// The mean of every round trip measured during the session, which is what a
    /// session record keeps. Nil when none was measured.
    var averageRoundTrip: TimeInterval?
    var hasVideo: Bool = false
    var hasNetwork: Bool = false

    static let empty = StreamMetrics()

    var fpsLabel: String {
        hasVideo ? String(format: "%.1f", framesPerSecond) : "—"
    }

    var decodeLabel: String {
        hasVideo ? String(format: "%.1f ms", decodeTime * 1000) : "—"
    }

    var bitrateLabel: String {
        hasVideo ? String(format: "%.1f Mb/s", bitrate / 1_000_000) : "—"
    }

    var droppedLabel: String {
        hasVideo ? "\(droppedFrames)" : "—"
    }

    var jitterLabel: String {
        hasNetwork ? String(format: "%.1f ms", jitter * 1000) : "—"
    }

    var roundTripLabel: String {
        hasNetwork ? String(format: "%.0f ms", roundTripTime * 1000) : "—"
    }
}

/// Averages the figures the player shows over a one-second window. Nothing is
/// reported until something actually arrived.
struct StreamMetricsRecorder {
    private var bytes: [(time: TimeInterval, count: Int)] = []
    private var frames: [TimeInterval] = []
    private var decodeTimes: [TimeInterval] = []
    private var dropped = 0
    private var jitter: TimeInterval?
    private var roundTrip: TimeInterval?
    private var roundTripTotal: TimeInterval = 0
    private var roundTripCount = 0

    private static let window: TimeInterval = 1.0

    mutating func recordVideoBytes(_ count: Int, at time: TimeInterval) {
        bytes.append((time: time, count: count))
        prune(at: time)
    }

    mutating func recordPresentedFrame(at time: TimeInterval, decodeTime: TimeInterval) {
        frames.append(time)
        decodeTimes.append(decodeTime)
        if decodeTimes.count > 30 {
            decodeTimes.removeFirst(decodeTimes.count - 30)
        }
        prune(at: time)
    }

    mutating func recordDroppedFrames(_ count: Int) {
        dropped += count
    }

    mutating func recordNetwork(jitter: TimeInterval, roundTripTime: TimeInterval) {
        self.jitter = jitter
        roundTrip = roundTripTime
        guard roundTripTime.isFinite, roundTripTime > 0 else { return }
        roundTripTotal += roundTripTime
        roundTripCount += 1
    }

    /// Every round trip measured so far, averaged. Nil before anything was
    /// measured, so a record can say so rather than keeping a zero.
    var averageRoundTrip: TimeInterval? {
        roundTripCount == 0 ? nil : roundTripTotal / Double(roundTripCount)
    }

    mutating func snapshot(at time: TimeInterval) -> StreamMetrics {
        prune(at: time)

        let frameSeconds = Self.span(of: frames)
        let byteCount = bytes.reduce(0) { $0 + $1.count }

        return StreamMetrics(
            framesPerSecond: frames.isEmpty ? 0 : Double(frames.count) / max(frameSeconds, 0.1),
            decodeTime: decodeTimes.isEmpty ? 0 : decodeTimes.reduce(0, +) / Double(decodeTimes.count),
            bitrate: Double(byteCount) * 8 / max(Self.span(of: bytes.map { $0.time }), 0.1),
            droppedFrames: dropped,
            jitter: jitter ?? 0,
            roundTripTime: roundTrip ?? 0,
            averageRoundTrip: averageRoundTrip,
            hasVideo: !frames.isEmpty || !bytes.isEmpty,
            hasNetwork: jitter != nil && roundTrip != nil
        )
    }

    private mutating func prune(at time: TimeInterval) {
        let cutoff = time - Self.window
        bytes.removeAll { $0.time < cutoff }
        frames.removeAll { $0 < cutoff }
    }

    private static func span(of times: [TimeInterval]) -> TimeInterval {
        guard let first = times.first, let last = times.last else { return 0 }
        return last - first
    }
}
