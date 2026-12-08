//
//  ChiakiDiscoveryService.swift
//  PlayStream
//
//  The console search of the engine: it asks every address on the local subnet,
//  so it needs no multicast entitlement. The sweep itself is iPlay5's
//  (github.com/reefbarman/iPlay5), AGPL-3.0-only like this app.
//

#if canImport(ChiakiKit)

import ChiakiKit
import Foundation

final class ChiakiDiscoveryService: ConsoleDiscovering {
    /// Replies arrive on the engine's thread, several times per console.
    private final class Collector {
        private let lock = NSLock()
        private var found: [String: DiscoveredConsole] = [:]

        func add(_ console: DiscoveredConsole) {
            lock.lock()
            found[console.host] = console
            lock.unlock()
        }

        var consoles: [DiscoveredConsole] {
            lock.lock()
            defer { lock.unlock() }
            return Array(found.values)
        }
    }

    func scan(duration: TimeInterval) async -> DiscoveryOutcome {
        guard ChiakiLibrary.isReady else {
            return DiscoveryOutcome(message: "The console engine could not be started.")
        }

        return await withCheckedContinuation { (continuation: CheckedContinuation<DiscoveryOutcome, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let collector = Collector()
                let user = Unmanaged.passUnretained(collector).toOpaque()
                let handle = ck_discovery_start({ user, status in
                    guard let user, let status else { return }
                    let value = status.pointee
                    let host = ChiakiLibrary.string(value.host_addr)
                    guard !host.isEmpty else { return }
                    let name = ChiakiLibrary.string(value.host_name)
                    Unmanaged<Collector>.fromOpaque(user).takeUnretainedValue().add(
                        DiscoveredConsole(
                            host: host,
                            remotePlayPort: ConsoleProfile.defaultRemotePlayPort,
                            model: value.ps5 ? .playStation5 : .playStation4,
                            reportedName: name.isEmpty ? nil : name,
                            server: nil,
                            locationURL: nil,
                            lastSeen: Date()
                        )
                    )
                }, user)

                guard let handle else {
                    continuation.resume(returning: DiscoveryOutcome(message: "The console search could not start."))
                    return
                }

                Thread.sleep(forTimeInterval: max(duration, 1))
                // Stopping joins the engine's threads: no reply arrives after it.
                ck_discovery_stop(handle)
                let consoles = collector.consoles
                withExtendedLifetime(collector) {}
                continuation.resume(returning: DiscoveryOutcome(consoles: consoles))
            }
        }
    }
}

#endif
