//
//  AVSyncController.swift
//  PlayStream
//

import Foundation

/// Decides when a decoded frame is shown, against the audio clock.
///
/// Video follows audio: a frame waits while it is further ahead of the audio
/// clock than the player is willing to buffer, is shown once the clock reaches
/// it, and is dropped when it arrives so late that showing it would jump back.
struct AVSyncController {
    var maximumLead: TimeInterval = 0.045
    var lateTolerance: TimeInterval = 0.120
    /// Added to the audio clock before comparing, so a route that arrives later
    /// than it was scheduled (Bluetooth, AirPlay) stays in step with the picture.
    var audioOffset: TimeInterval = 0

    enum Decision: Equatable {
        case present
        case hold
        case drop
    }

    func decision(videoTime: TimeInterval, audioTime: TimeInterval?) -> Decision {
        guard let audioTime else { return .present }
        let offset = videoTime - (audioTime + audioOffset)
        if offset > maximumLead { return .hold }
        if offset < -lateTolerance { return .drop }
        return .present
    }
}
