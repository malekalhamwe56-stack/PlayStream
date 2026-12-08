//
//  RouteMonitor.swift
//  PlayStream
//

import Combine
import Foundation
import Network

/// Follows whether the console is on this iPhone's own network while a screen is
/// open, so the route shown is the route the console is reached by now.
final class RouteMonitor: ObservableObject {
    let host: String

    @Published private(set) var route: ConsoleRoute = .unknown
    @Published private(set) var connection: ConnectionKind = .other

    /// Called with the route before and after every change.
    var onChange: ((ConsoleRoute, ConsoleRoute) -> Void)?

    private let inspector: NetworkInspector
    private var monitor: NWPathMonitor?
    private let queue = DispatchQueue(label: "app.playstream.route.monitor")

    init(host: String, inspector: NetworkInspector = NetworkInspector()) {
        self.host = host
        self.inspector = inspector
        route = inspector.route(to: host)
        connection = inspector.connection()
    }

    deinit {
        monitor?.cancel()
    }

    func start() {
        guard monitor == nil else { return }

        route = inspector.route(to: host)
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let newRoute = self.inspector.route(to: self.host)
            let newConnection = ConnectionKind.make(from: path)

            DispatchQueue.main.async {
                self.connection = newConnection
                guard newRoute != self.route else { return }
                let previous = self.route
                self.route = newRoute
                self.onChange?(previous, newRoute)
            }
        }
        monitor.start(queue: queue)
        self.monitor = monitor
    }

    func stop() {
        monitor?.cancel()
        monitor = nil
    }
}
