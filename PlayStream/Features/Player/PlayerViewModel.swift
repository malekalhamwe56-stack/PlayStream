//
//  PlayerViewModel.swift
//  PlayStream
//

import Combine
import Foundation
import SwiftUI

/// Which page the performance overlay is on. The one button beside it steps
/// through them: the player's own figures, then what the engine measures itself,
/// then away.
enum PerformanceOverlayPage: Equatable {
    case hidden
    case player
    case engine

    var isVisible: Bool {
        self != .hidden
    }

    var next: PerformanceOverlayPage {
        switch self {
        case .hidden: return .player
        case .player: return .engine
        case .engine: return .hidden
        }
    }

    /// The page's name, shown above its figures so the two are never confused.
    var title: String {
        switch self {
        case .hidden, .player: return "Player"
        case .engine: return "chiaki-ng"
        }
    }
}

final class PlayerViewModel: ObservableObject, StreamingEngineDelegate {
    let console: ConsoleProfile
    let engine: StreamingEngine
    /// The on-screen pad for touch play.
    let virtualController: VirtualControllerViewModel

    @Published private(set) var phase: PlayerPhase = .connecting
    @Published private(set) var metrics: StreamMetrics = .empty
    /// What the engine measures itself, or nil until it reports one.
    @Published private(set) var engineDetail: StreamEngineDetail?
    @Published private(set) var isOverlayVisible = true
    @Published private(set) var performanceOverlay: PerformanceOverlayPage = .hidden
    @Published var isMuted = false
    /// Shown as a banner for a moment when a pad connects or drops.
    @Published private(set) var controllerBanner: String?
    /// Whether the on-screen pad is switched on for this player.
    @Published var isVirtualControllerEnabled: Bool
    @Published var isEditingVirtualLayout = false
    /// The one-time hint about turning the phone sideways, shown the first time
    /// the player opens.
    @Published private(set) var isShowingLandscapeHint: Bool
    /// True while a physical pad is connected, which fades the on-screen one.
    @Published private(set) var isControllerConnected: Bool
    /// Whether the console is reached on this network or over the internet.
    @Published private(set) var route: ConsoleRoute

    let routeMonitor: RouteMonitor

    private let controllers: ControllerManager
    private let streamQuality: StreamQualityStore
    private let audioSettings: AudioSettingsStore
    private let appPreferences: AppPreferencesStore
    private let landscapeHints: LandscapeHintStore
    private var wasAutoMuted = false
    private var overlayTask: Task<Void, Never>?
    private var metricsTask: Task<Void, Never>?
    private var bannerTask: Task<Void, Never>?
    private var cancellables: Set<AnyCancellable> = []
    private var knownControllerIDs: Set<String> = []

    init(
        console: ConsoleProfile,
        transport: StreamEngineProviding = AppServices.live.streamEngine,
        sessions: SessionStore? = AppServices.live.sessions,
        controllers: ControllerManager = AppServices.live.controllers,
        virtualLayouts: VirtualControllerLayoutStore = AppServices.live.virtualLayouts,
        streamQuality: StreamQualityStore = AppServices.live.streamQuality,
        audioSettings: AudioSettingsStore = AppServices.live.audioSettings,
        appPreferences: AppPreferencesStore = AppServices.live.appPreferences,
        landscapeHints: LandscapeHintStore = LandscapeHintStore(),
        inspector: NetworkInspector = NetworkInspector()
    ) {
        self.console = console
        self.controllers = controllers
        self.streamQuality = streamQuality
        self.audioSettings = audioSettings
        self.appPreferences = appPreferences
        self.landscapeHints = landscapeHints
        isShowingLandscapeHint = !landscapeHints.hasBeenShown

        let currentRoute = inspector.route(to: console.host)
        route = currentRoute
        routeMonitor = RouteMonitor(host: console.host, inspector: inspector)

        engine = StreamingEngine(
            transport: transport,
            sessions: sessions,
            policy: ConnectionPolicy.forRoute(currentRoute)
        )
        engine.update(route: currentRoute)
        virtualController = VirtualControllerViewModel(
            consoleID: console.id,
            store: virtualLayouts,
            controllers: controllers
        )
        phase = transport.capability.isAvailable ? .connecting : .unavailable(transport.capability)
        knownControllerIDs = Set(controllers.connected.map { $0.id })
        isControllerConnected = !controllers.connected.isEmpty
        // Touch play is on unless a pad is already connected.
        isVirtualControllerEnabled = controllers.connected.isEmpty
    }

    var isShowingPerformanceOverlay: Bool {
        performanceOverlay.isVisible
    }

    /// Steps the performance overlay to its next page, from the same button that
    /// opens it: the player's figures, then the engine's own, then off.
    func cyclePerformanceOverlay() {
        performanceOverlay = performanceOverlay.next
        revealOverlay()
    }

    var routeLabel: String {
        route.title
    }

    var isRemote: Bool {
        route == .remoteNetwork
    }

    /// Whether the player holds this iPhone's screen on, from the preferences.
    var keepsScreenAwake: Bool {
        appPreferences.preferences.keepsScreenAwake
    }

    var qualityOptions: StreamQualityOptions {
        engine.capability.isAvailable ? engine.qualityOptions : .unavailable
    }

    /// The quality the next stream for this console would ask for.
    var qualitySettings: StreamQualitySettings {
        streamQuality.settings(for: console.id)
    }

    /// The pad is drawn while it is switched on, and fades away while a physical
    /// pad is connected, so it never sits under a real controller's thumbs. It is
    /// not offered at all when no stream can start, because it would control nothing.
    var isVirtualControllerVisible: Bool {
        isVirtualControllerEnabled && !isControllerConnected && capability.isAvailable
    }

    var qualitySummary: String {
        "\(qualitySettings.resolution.label) · \(qualitySettings.frameRate.label) fps"
    }

    var capability: StreamingCapability {
        engine.capability
    }

    var renderer: FrameRenderer {
        engine.renderer
    }

    var isPlaying: Bool {
        phase == .playing
    }

    var canControl: Bool {
        switch phase {
        case .playing, .paused, .reconnecting, .needsDecision: return true
        case .connecting, .unavailable, .ended, .failed: return false
        }
    }

    func start() {
        engine.setDelegate(self)
        watchControllers()
        watchRoute()
        applyAudioSettings()

        audioSettings.objectWillChange
            .sink { [weak self] _ in
                self?.applyAudioSettings()
            }
            .store(in: &cancellables)

        guard capability.isAvailable else { return }

        let console = console
        let quality = qualitySettings
        Task { [weak self] in
            await self?.engine.start(console: console, quality: quality)
        }
        startMetricsUpdates()
        scheduleOverlayHide()
    }

    func togglePause() {
        switch phase {
        case .playing:
            engine.pause()
        case .paused:
            engine.resume()
        default:
            break
        }
        revealOverlay()
    }

    func toggleMute() {
        isMuted.toggle()
        engine.setMuted(isMuted)
    }

    /// Puts the one-time hint away, and remembers that it was shown so it does
    /// not come back on the next stream.
    func dismissLandscapeHint() {
        guard isShowingLandscapeHint else { return }
        isShowingLandscapeHint = false
        landscapeHints.markShown()
    }

    /// The hint has done its job once the phone is sideways.
    func hintShouldHide(forIsLandscape isLandscape: Bool) {
        guard isLandscape else { return }
        dismissLandscapeHint()
    }

    /// Silences the console's sound when the app goes to the background, when
    /// the audio settings ask for it, and puts the sound back on return.
    func setBackgrounded(_ isBackgrounded: Bool) {
        guard audioSettings.settings.isMutedInBackground else { return }

        if isBackgrounded {
            guard !isMuted else { return }
            wasAutoMuted = false
            engine.setMuted(true)
            wasAutoMuted = true
        } else if wasAutoMuted {
            engine.setMuted(isMuted)
            wasAutoMuted = false
        }
    }

    private func applyAudioSettings() {
        engine.update(audioSettings: audioSettings.settings)
    }

    /// Keeps trying after the console was unreachable for too long.
    func resumeAfterDecision() {
        engine.resumeAfterDecision()
    }

    /// Tries the console again now rather than waiting out the engine's backoff,
    /// with the attempt count starting over. A failed attempt leaves the automatic
    /// ones running.
    func reconnectNow() {
        engine.reconnectNow()
        revealOverlay()
    }

    /// Ends the session from the resume-or-end prompt.
    func endAfterDecision() {
        engine.stop()
        phase = .ended("You ended the session.")
    }

    /// Shows the controls when they are hidden, and hides them when they are not.
    func toggleOverlay() {
        if isOverlayVisible {
            overlayTask?.cancel()
            isOverlayVisible = false
        } else {
            revealOverlay()
        }
    }

    /// Brings the controls back after a tap, and hides them again after a few
    /// seconds while the stream is playing.
    func revealOverlay() {
        isOverlayVisible = true
        scheduleOverlayHide()
    }

    func stop() {
        overlayTask?.cancel()
        metricsTask?.cancel()
        bannerTask?.cancel()
        routeMonitor.stop()
        engine.stop()
    }

    /// Follows the route while the player is open. When the iPhone comes back
    /// onto the console's own network, the stream is picked up by the direct
    /// route instead of staying on the long way round.
    private func watchRoute() {
        routeMonitor.onChange = { [weak self] previous, current in
            guard let self else { return }
            self.route = current
            self.engine.update(policy: ConnectionPolicy.forRoute(current))
            self.engine.update(route: current)

            if RouteDecision.shouldFallBackToLocal(previous: previous, current: current) {
                self.showBanner("Back on your local network — reconnecting")
                self.engine.restart(reason: "The iPhone rejoined the console's own network.")
            } else if current == .remoteNetwork {
                self.showBanner("Now reaching the console over the internet")
            }
        }
        routeMonitor.start()
    }

    // MARK: - Controllers

    /// Follows the pad list and puts a short banner in the player when one arrives
    /// or drops, so a disconnected pad is never a silent surprise.
    private func watchControllers() {
        controllers.$connected
            .receive(on: DispatchQueue.main)
            .sink { [weak self] list in
                guard let self else { return }
                let identifiers = Set(list.map { $0.id })

                let added = list.filter { !self.knownControllerIDs.contains($0.id) }
                let removedCount = self.knownControllerIDs.subtracting(identifiers).count
                self.knownControllerIDs = identifiers

                if let joined = added.first {
                    self.showBanner("\(joined.name) connected")
                    self.isVirtualControllerEnabled = false
                } else if removedCount > 0 {
                    self.showBanner("Controller disconnected")
                    self.isVirtualControllerEnabled = true
                }
                self.isControllerConnected = !list.isEmpty
            }
            .store(in: &cancellables)
    }

    private func showBanner(_ text: String) {
        bannerTask?.cancel()
        withAnimation(.easeInOut(duration: 0.2)) {
            controllerBanner = text
        }
        bannerTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard let self, !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.25)) {
                self.controllerBanner = nil
            }
        }
    }

    // MARK: - StreamingEngineDelegate

    func engineDidChangePhase(_ phase: PlayerPhase) {
        self.phase = phase
        if phase == .playing {
            scheduleOverlayHide()
        } else {
            overlayTask?.cancel()
            isOverlayVisible = true
        }
    }

    func engineDidUpdateMetrics(_ metrics: StreamMetrics) {
        self.metrics = metrics
    }

    /// Rumble the console sent goes to every pad that supports it. A pad without
    /// haptics is simply not told anything.
    func engineDidReceiveHaptics(_ feedback: HapticFeedback) {
        controllers.playHaptics(feedback)
    }

    // MARK: - Internals

    private func startMetricsUpdates() {
        metricsTask?.cancel()
        metricsTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard let self else { return }
                self.metrics = self.engine.metrics
                self.engineDetail = self.engine.streamDetail
            }
        }
    }

    private func scheduleOverlayHide() {
        overlayTask?.cancel()
        guard phase == .playing else { return }
        overlayTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard let self, !Task.isCancelled, self.phase == .playing else { return }
            withAnimation(.easeInOut(duration: 0.3)) {
                self.isOverlayVisible = false
            }
        }
    }
}
