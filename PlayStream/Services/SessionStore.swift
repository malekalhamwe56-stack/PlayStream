//
//  SessionStore.swift
//  PlayStream
//

import Combine
import Foundation

/// The session history. Only the streaming engine writes records, so the list is
/// empty until a session has actually been played.
final class SessionStore: ObservableObject {
    @Published private(set) var records: [SessionRecord] = []

    private let fileURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
        load()
    }

    static func defaultFileURL() -> URL {
        let directory = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? FileManager.default.temporaryDirectory
        return directory
            .appendingPathComponent("PlayStream", isDirectory: true)
            .appendingPathComponent("sessions.json")
    }

    var recordChanges: AnyPublisher<[SessionRecord], Never> {
        $records.eraseToAnyPublisher()
    }

    func add(_ record: SessionRecord) {
        records.insert(record, at: 0)
        persist()
    }

    func remove(id: UUID) {
        records.removeAll { $0.id == id }
        persist()
    }

    func removeAll() {
        records = []
        persist()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        guard let stored = try? decoder.decode([SessionRecord].self, from: data) else { return }
        records = stored.sorted { $0.startedAt > $1.startedAt }
    }

    private func persist() {
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try encoder.encode(records).write(to: fileURL, options: .atomic)
        } catch {
            // A failed write is not worth interrupting play over; the list simply
            // stays as it is in memory for this launch.
        }
    }
}
