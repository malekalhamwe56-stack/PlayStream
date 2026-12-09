//
//  DashboardViewModel.swift
//  PlayStream
//

import Combine
import Foundation

final class DashboardViewModel: ObservableObject {
    struct ConnectMessage: Identifiable, Equatable {
        let id = UUID()
        var title: String
        var message: String
    }

    enum Status: Equatable {
        case unknown
        case checking
        case reachable(latency: TimeInterval)
        case unreachable(String)
    }

    enum StatusTone {
        case neutral
        case positive
        case negative
    }

    @Published private(set) var activeConsole: ConsoleProfile?
    @Published private(set) var status: Status = .unknown
    @Published private(set) var sessionHistory: [SessionRecord] = []
    @Published private(set) var isConnecting = false
    @Published private(set) var controllerName = "No controller"
    @Published private(set) var controllerCaption = "Not detected"
    @Published var connectMessage: ConnectMessage?
    /// Set when a console answered and the player should open for it.
    @Published var playerConsole: ConsoleProfile?

    /// What this build can do about streaming, reported by the engine so the
    /// dashboard never promises more than the player can deliver.
    var streamingCapability: StreamingCapability {
        streamEngine.capability
    }

    var resolutionLabel: String {
        streamQuality.settings(for: activeConsole?.id).resolution.label
    }

    var frameRateLabel: String {
        streamQuality.settings(for: activeConsole?.id).frameRate.label
    }

    private let consoleStore: ConsoleStore
    private let sessionStore: SessionStore
    private let probe: ConsoleProbing
    private let statusReader: ConsoleStatusProviding
    private let streamEngine: StreamEngineProviding
    private let controllers: ControllerManager
    private let streamQuality: StreamQualityStore
    private let inspector: NetworkInspector
    private let appPreferences: AppPreferencesStore
    private let widgetStatus: ConsoleStatusWidgetStore
    private let connectionLog: ConnectionLogStore
    private var routeMonitor: RouteMonitor?
    private var cancellables: Set<AnyCancellable> = []
    private var hasStarted = false
    private var hasAutoConnected = false

    @Published private(set) var route: ConsoleRoute = .unknown

    /// The game the selected console reports it has open, read from the console's
    /// own status reply during a check. Another console's title is never kept.
    @Published private(set) var runningTitle: ConsoleRunningTitle = .unknown
    private var runningTitleConsoleID: UUID?

    /// The family, system software and nickname the selected console reports about
    /// itself, from the same reply. Another console's figures are never kept.
    @Published private(set) var reportedDetails: ConsoleReportedDetails = .unknown

    init(
        consoles: ConsoleStore = AppServices.live.consoles,
        sessions: SessionStore = AppServices.live.sessions,
        probe: ConsoleProbing = AppServices.live.probe,
        statusReader: ConsoleStatusProviding = AppServices.live.statusReader,
        streamEngine: StreamEngineProviding = AppServices.live.streamEngine,
        controllers: ControllerManager = AppServices.live.controllers,
        streamQuality: StreamQualityStore = AppServices.live.streamQuality,
        appPreferences: AppPreferencesStore = AppServices.live.appPreferences,
        widgetStatus: ConsoleStatusWidgetStore = AppServices.live.widgetStatus,
        connectionLog: ConnectionLogStore = AppServices.live.connectionLog,
        inspector: NetworkInspector = NetworkInspector()
    ) {
        consoleStore = consoles
        sessionStore = sessions
        self.probe = probe
        self.statusReader = statusReader
        self.streamEngine = streamEngine
        self.controllers = controllers
        self.streamQuality = streamQuality
        self.appPreferences = appPreferences
        self.widgetStatus = widgetStatus
        self.connectionLog = connectionLog
        self.inspector = inspector

        streamQuality.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        sessionStore.recordChanges
            .dropFirst()
            .sink { [weak self] records in
                self?.sessionHistory = records
            }
            .store(in: &cancellables)

        consoleStore.profileChanges
            .dropFirst()
            .sink { [weak self] _ in
                self?.handleConsoleListChange()
            }
            .store(in: &cancellables)

        controllers.$connected
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateControllerSummary()
            }
            .store(in: &cancellables)

        activeConsole = consoleStore.lastActive
        sessionHistory = sessionStore.records
        updateControllerSummary()
        updateRoute()
    }

    var routeLabel: String {
        route == .unknown ? "Route unknown" : route.title
    }

    /// How many consoles are saved, which decides whether the dashboard offers
    /// the switcher.
    var savedConsoleCount: Int {
        consoleStore.profiles.count
    }

    var isRemote: Bool {
        route == .remoteNetwork
    }

    /// The waits and retries this console's route calls for.
    var connectionPolicy: ConnectionPolicy {
        ConnectionPolicy.forRoute(route)
    }

    /// Follows the route of the saved console, so the dashboard says whether the
    /// console is on this network or reached the long way round.
    private func updateRoute() {
        guard let console = activeConsole else {
            routeMonitor?.stop()
            routeMonitor = nil
            route = .unknown
            widgetStatus.clear()
            return
        }

        if routeMonitor?.host != console.host {
            routeMonitor?.stop()
            let monitor = RouteMonitor(host: console.host, inspector: inspector)
            monitor.onChange = { [weak self] _, current in
                self?.route = current
            }
            monitor.start()
            routeMonitor = monitor
        }

        route = routeMonitor?.route ?? inspector.route(to: console.host)
    }

    private func handleConsoleListChange() {
        let updatedActive = consoleStore.lastActive
        guard updatedActive?.id != activeConsole?.id else { return }
        activeConsole = updatedActive
        updateRoute()
        checkActiveConsole()
    }

    /// Checks the saved console once, the first time the dashboard appears. The
    /// check is not run from `init` so a view that is thrown away never touches
    /// the network.
    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        refresh()

        // Only when the preference asks for it, and only once per launch.
        if appPreferences.preferences.autoConnectLastConsole,
           activeConsole != nil,
           !hasAutoConnected {
            hasAutoConnected = true
            Task { await connect() }
        }
    }

    // MARK: - Derived state

    var recentSessions: [SessionRecord] {
        Array(sessionHistory.prefix(3))
    }

    /// What the selected console last played, read from the newest session
    /// recorded for it. Another console's sessions are never read here, so the
    /// card names a game that really ran on the console it shows.
    var lastPlayed: SessionRecord? {
        guard let console = activeConsole else { return nil }
        return ConsoleHistory.make(
            records: sessionHistory,
            consoleID: console.id,
            consoleName: console.name,
            consoleModel: console.model
        ).lastSession
    }

    var isChecking: Bool {
        status == .checking
    }

    var quality: ConnectionQuality {
        guard case .reachable(let latency) = status else { return .unknown }
        return ConnectionQuality.evaluate(latency: latency)
    }

    var latencyLabel: String {
        switch status {
        case .reachable(let latency):
            return "\(Int((latency * 1000).rounded())) ms"
        case .checking:
            return "Checking"
        default:
            return "—"
        }
    }

    var statusText: String {
        switch status {
        case .unknown: return "Not checked yet"
        case .checking: return "Checking the console…"
        case .reachable: return "Ready on your network"
        case .unreachable: return "Not responding"
        }
    }

    var statusTone: StatusTone {
        switch status {
        case .reachable: return .positive
        case .unreachable: return .negative
        case .unknown, .checking: return .neutral
        }
    }

    // MARK: - Actions

    func refresh() {
        activeConsole = consoleStore.lastActive
        sessionHistory = sessionStore.records
        updateControllerSummary()
        updateRoute()
        checkActiveConsole()
    }

    func checkActiveConsole() {
        guard let console = activeConsole else {
            status = .unknown
            runningTitle = .unknown
            reportedDetails = .unknown
            runningTitleConsoleID = nil
            return
        }

        // A title belongs to the console that reported it, so switching consoles
        // starts from nothing rather than from another console's game or details.
        if runningTitleConsoleID != console.id {
            runningTitle = .unknown
            reportedDetails = .unknown
            runningTitleConsoleID = console.id
        }

        Task {
            await check(console)
        }
    }

    /// Waits as long as the route calls for: a console over the internet takes
    /// longer to answer than one on this network.
    func check(_ console: ConsoleProfile) async {
        status = .checking
        // The check is timed from the moment it starts until the console has
        // answered, by the same clock the probe runs on.
        let started = Date()
        let result = await probe.probe(
            host: console.host,
            port: console.remotePlayPort,
            timeout: connectionPolicy.probeTimeout
        )
        guard activeConsole?.id == console.id else { return }
        if result.isReachable, let latency = result.latency {
            status = .reachable(latency: latency)
        } else {
            status = .unreachable(result.failureReason ?? "The console did not answer.")
        }
        writeWidgetStatus(for: console, result: result)

        // What the console has open comes from the console itself, so it is only
        // asked when it answered, and a silent console keeps the last title it
        // reported rather than a guess.
        let running = result.isReachable
            ? await statusReader.status(for: console, timeout: connectionPolicy.probeTimeout)
            : nil
        guard activeConsole?.id == console.id else { return }
        runningTitle = runningTitle.updated(with: running, answered: result.isReachable)
        reportedDetails = reportedDetails.updated(with: running, answered: result.isReachable)
        runningTitleConsoleID = console.id

        // Every check this iPhone runs is kept, with what it measured and how
        // long it took to get its answer.
        connectionLog.record(
            ConnectionLogEntry.make(
                consoleName: console.name,
                route: inspector.route(to: console.host),
                result: result,
                duration: Date().timeIntervalSince(started)
            )
        )
    }

    /// Hands the widget what this check actually found, so the widget shows a
    /// real result and never one of its own.
    private func writeWidgetStatus(for console: ConsoleProfile, result: ProbeResult) {
        let route = inspector.route(to: console.host)
        widgetStatus.save(
            WidgetConsoleStatus(
                consoleName: console.name,
                consoleID: console.id,
                consoleModel: console.model.displayName,
                isReachable: result.isReachable,
                routeLabel: route == .unknown ? "Route unknown" : route.title,
                isRemote: route == .remoteNetwork,
                roundTrip: result.latency,
                checkedAt: Date()
            )
        )
    }

    /// Checks the console for real, then opens the player for it. The player is
    /// where the truth about streaming lives: it reports its own state, and in a
    /// build with no transport it says so instead of showing a picture.
    func connect() async {
        guard let console = activeConsole else {
            connectMessage = ConnectMessage(
                title: "No console yet",
                message: "Find a console on your network first, then connect to it."
            )
            return
        }
        guard !isConnecting else { return }

        isConnecting = true
        status = .checking
        let result = await probe.probe(
            host: console.host,
            port: console.remotePlayPort,
            timeout: connectionPolicy.probeTimeout
        )
        isConnecting = false
        writeWidgetStatus(for: console, result: result)

        if result.isReachable, let latency = result.latency {
            status = .reachable(latency: latency)
            playerConsole = console
        } else {
            let reason = result.failureReason ?? "The console did not answer."
            status = .unreachable(reason)
            connectMessage = ConnectMessage(
                title: "Console not responding",
                message: reason
                    + "\n\nCheck that \(console.name) is switched on with Remote Play enabled, that it is on the same network as this iPhone, and that local network access is allowed for PlayStream in Settings."
            )
        }
    }

    // MARK: - Internals

    private func updateControllerSummary() {
        if let controller = controllers.connected.first {
            controllerName = controller.name
            controllerCaption = controller.batteryLevel.map {
                "\(Int(($0 * 100).rounded()))%"
            } ?? "Connected"
        } else {
            controllerName = "No controller"
            controllerCaption = "Not detected"
        }
    }
}
