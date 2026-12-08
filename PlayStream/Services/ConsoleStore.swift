//
//  ConsoleStore.swift
//  PlayStream
//

import Combine
import Foundation

/// The consoles the user saved, persisted as JSON in Application Support.
/// No credentials are stored here: it holds only what is shown in the UI.
final class ConsoleStore: ObservableObject {
    @Published private(set) var profiles: [ConsoleProfile] = []
    @Published private(set) var lastActiveID: UUID?
    /// The console the user pinned. Only one is pinned at a time, so pinning
    /// another moves the pin rather than adding a second.
    @Published private(set) var pinnedID: UUID?
    /// The order the user dragged the switcher into. The pinned console is not in
    /// it, because that one stays first whatever the order says.
    @Published private(set) var orderIDs: [UUID] = []
    /// Set when a saved file exists but could not be read, so the UI can say so
    /// instead of silently presenting an empty list.
    @Published private(set) var loadIssue: String?

    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    private struct Snapshot: Codable {
        var profiles: [ConsoleProfile]
        var lastActiveID: UUID?
        var pinnedID: UUID?
        /// Optional so a file saved before the switcher could be reordered still
        /// reads: those files simply have no order of their own.
        var orderIDs: [UUID]?
    }

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL()

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder

        load()
    }

    static func defaultFileURL() -> URL {
        let directory = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? FileManager.default.temporaryDirectory
        return directory
            .appendingPathComponent("PlayStream", isDirectory: true)
            .appendingPathComponent("consoles.json")
    }

    /// The saved list as a publisher, so a view model can follow changes
    /// without owning the store.
    var profileChanges: AnyPublisher<[ConsoleProfile], Never> {
        $profiles.eraseToAnyPublisher()
    }

    var lastActive: ConsoleProfile? {
        if let lastActiveID, let match = profiles.first(where: { $0.id == lastActiveID }) {
            return match
        }
        return profiles.sorted { $0.savedAt > $1.savedAt }.first
    }

    func profile(withID id: UUID) -> ConsoleProfile? {
        profiles.first { $0.id == id }
    }

    func profile(withHost host: String) -> ConsoleProfile? {
        profiles.first { $0.host == host }
    }

    /// Saves a console, or refreshes the entry of a console already saved at the
    /// same address so the list never holds duplicates.
    @discardableResult
    func add(_ profile: ConsoleProfile) -> ConsoleProfile {
        var stored = profile
        if let index = profiles.firstIndex(where: { $0.host == profile.host }) {
            stored.id = profiles[index].id
            stored.savedAt = profiles[index].savedAt
            stored.lastConnectedAt = profiles[index].lastConnectedAt
            profiles[index] = stored
        } else {
            profiles.append(stored)
        }
        lastActiveID = stored.id
        persist()
        return stored
    }

    func rename(id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[index].name = trimmed
        persist()
    }

    func remove(id: UUID) {
        profiles.removeAll { $0.id == id }
        if lastActiveID == id {
            lastActiveID = profiles.sorted { $0.savedAt > $1.savedAt }.first?.id
        }
        if pinnedID == id {
            pinnedID = nil
        }
        orderIDs.removeAll { $0 == id }
        persist()
    }

    func removeAll() {
        profiles = []
        lastActiveID = nil
        pinnedID = nil
        orderIDs = []
        persist()
    }

    func markActive(id: UUID) {
        guard profiles.contains(where: { $0.id == id }) else { return }
        lastActiveID = id
        persist()
    }

    // MARK: - Pinning

    var pinned: ConsoleProfile? {
        guard let pinnedID else { return nil }
        return profiles.first { $0.id == pinnedID }
    }

    /// Pins a console, moving the pin off whichever console had it.
    func pin(id: UUID) {
        guard profiles.contains(where: { $0.id == id }), pinnedID != id else { return }
        pinnedID = id
        persist()
    }

    func unpin(id: UUID) {
        guard pinnedID == id else { return }
        pinnedID = nil
        persist()
    }

    func togglePin(id: UUID) {
        if pinnedID == id {
            unpin(id: id)
        } else {
            pin(id: id)
        }
    }

    /// The order the switcher shows: the pinned console first, then the consoles in
    /// the order they were dragged into, then any console the order does not name
    /// yet, with the one the dashboard shows first and the rest newest first.
    var orderedForSwitcher: [ConsoleProfile] {
        let activeID = lastActive?.id

        var ordered: [ConsoleProfile] = []
        if let pinned {
            ordered.append(pinned)
        }

        for id in orderIDs {
            guard id != pinnedID,
                  let profile = profiles.first(where: { $0.id == id })
            else {
                continue
            }
            ordered.append(profile)
        }

        let listed = Set(ordered.map { $0.id })
        let rest = profiles
            .filter { !listed.contains($0.id) }
            .sorted { left, right in
                if left.id == activeID { return true }
                if right.id == activeID { return false }
                return left.savedAt > right.savedAt
            }

        ordered.append(contentsOf: rest)
        return ordered
    }

    // MARK: - Order

    /// Moves a console by hand, as the switcher's drag reports it. The pins and
    /// the console the dashboard shows are untouched: only the order changes.
    func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        var ordered = orderedForSwitcher
        ordered.move(fromOffsets: source, toOffset: destination)
        keepOrder(ordered.map { $0.id })
    }

    /// Keeps the order of the consoles the user dragged, leaving out the pinned
    /// console and anything no longer saved.
    private func keepOrder(_ ids: [UUID]) {
        var kept: [UUID] = []
        for id in ids {
            guard id != pinnedID,
                  profiles.contains(where: { $0.id == id }),
                  !kept.contains(id)
            else {
                continue
            }
            kept.append(id)
        }

        guard kept != orderIDs else { return }
        orderIDs = kept
        persist()
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            let snapshot = try decoder.decode(Snapshot.self, from: data)
            profiles = snapshot.profiles
            lastActiveID = snapshot.lastActiveID
            pinnedID = snapshot.pinnedID
            orderIDs = snapshot.orderIDs ?? []
        } catch {
            loadIssue = "The saved console list could not be read."
        }
    }

    private func persist() {
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let snapshot = Snapshot(
                profiles: profiles,
                lastActiveID: lastActiveID,
                pinnedID: pinnedID,
                orderIDs: orderIDs
            )
            let data = try encoder.encode(snapshot)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            loadIssue = "The console list could not be saved to this device."
        }
    }
}
