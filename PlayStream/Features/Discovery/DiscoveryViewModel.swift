//
//  DiscoveryViewModel.swift
//  PlayStream
//

import Foundation

final class DiscoveryViewModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case scanning
        case results
        case empty
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var consoles: [DiscoveredConsole] = []

    private let discovery: ConsoleDiscovering
    private var hasScanned = false

    init(discovery: ConsoleDiscovering = AppServices.live.discovery) {
        self.discovery = discovery
    }

    var isScanning: Bool {
        phase == .scanning
    }

    func scanIfNeeded() async {
        guard !hasScanned else { return }
        await scan(seconds: 6)
    }

    func scan(seconds: TimeInterval) async {
        hasScanned = true
        phase = .scanning
        consoles = []

        let outcome = await discovery.scan(duration: seconds)
        consoles = outcome.consoles

        if let message = outcome.message, outcome.consoles.isEmpty {
            phase = .failed(message)
        } else if outcome.consoles.isEmpty {
            phase = .empty
        } else {
            phase = .results
        }
    }
}
