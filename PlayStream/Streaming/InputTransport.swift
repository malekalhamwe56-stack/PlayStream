//
//  InputTransport.swift
//  PlayStream
//

import Foundation

/// Where controller input goes. The transport belongs to the console engine: the
/// app maps the input and hands it over, and never sends anything itself.
protocol InputTransport {
    var isAvailable: Bool { get }
    func send(_ input: ControllerInput) throws
}

/// The transport this build ships with: none.
struct UnavailableInputTransport: InputTransport {
    var isAvailable: Bool { false }

    func send(_ input: ControllerInput) throws {
        throw StreamingError.engineUnavailable(
            "No transport is linked into this build, so controller input stays on this iPhone."
        )
    }
}
