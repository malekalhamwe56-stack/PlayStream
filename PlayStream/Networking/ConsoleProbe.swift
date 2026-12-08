//
//  ConsoleProbe.swift
//  PlayStream
//

import Foundation
import Network

protocol ConsoleProbing {
    func probe(host: String, port: UInt16, timeout: TimeInterval) async -> ProbeResult
}

/// Opens a real TCP connection to a console's Remote Play port and measures how
/// long the console took to accept it. A console that is switched off, asleep or
/// on another network never accepts, and that is reported as unreachable.
final class ConsoleProbe: ConsoleProbing {
    private let queue = DispatchQueue(label: "app.playstream.probe", qos: .userInitiated)

    func probe(host: String, port: UInt16, timeout: TimeInterval = 3) async -> ProbeResult {
        await withCheckedContinuation { (continuation: CheckedContinuation<ProbeResult, Never>) in
            perform(host: host, port: port, timeout: timeout) { result in
                continuation.resume(returning: result)
            }
        }
    }

    private func perform(
        host: String,
        port: UInt16,
        timeout: TimeInterval,
        completion: @escaping (ProbeResult) -> Void
    ) {
        guard let endpointPort = NWEndpoint.Port(rawValue: port) else {
            completion(.unreachable("Port \(port) is not a valid network port."))
            return
        }

        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        let connection = NWConnection(host: NWEndpoint.Host(host), port: endpointPort, using: parameters)

        let started = Date()
        let lock = NSLock()
        var hasFinished = false

        let finish: (ProbeResult) -> Void = { result in
            lock.lock()
            let alreadyFinished = hasFinished
            hasFinished = true
            lock.unlock()
            guard !alreadyFinished else { return }
            connection.cancel()
            DispatchQueue.main.async {
                completion(result)
            }
        }

        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                finish(.reachable(latency: Date().timeIntervalSince(started)))
            case .failed(let error):
                finish(.unreachable(Self.describe(error)))
            case .cancelled:
                finish(.unreachable("The connection closed before the console answered."))
            case .waiting, .setup, .preparing:
                // `.waiting` can be a transient condition, so the timeout decides.
                break
            @unknown default:
                break
            }
        }

        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + timeout) {
            finish(.unreachable("The console did not answer within \(Int(timeout)) seconds."))
        }
    }

    private static func describe(_ error: NWError) -> String {
        switch error {
        case .posix(let code):
            return NetworkAddress.description(forPOSIXCode: code.rawValue)
        case .dns:
            return "The address could not be resolved."
        case .tls:
            return "The secure connection could not be established."
        @unknown default:
            return error.localizedDescription
        }
    }
}
