//
//  SessionConsoleFilter.swift
//  PlayStream
//

import Foundation

/// One chip in the console filter, or `All` when it stands for every console.
struct SessionConsoleOption: Identifiable, Equatable {
    var consoleName: String
    var isAll: Bool

    var id: String { isAll ? "all" : consoleName }

    var title: String {
        isAll ? "All" : consoleName
    }
}

/// The console filter above the session history.
///
/// The chips are built from the consoles the history itself holds, so a console
/// with nothing in the history is never offered. Filtering only decides which
/// records are read: no record is changed.
enum SessionConsoleFilter {
    /// `All` first, then each console by the one played most recently, so the
    /// console a person reached for last is nearest the start.
    static func options(for records: [SessionRecord]) -> [SessionConsoleOption] {
        var latest: [String: Date] = [:]
        for record in records {
            if let date = latest[record.consoleName] {
                if record.startedAt > date {
                    latest[record.consoleName] = record.startedAt
                }
            } else {
                latest[record.consoleName] = record.startedAt
            }
        }

        let consoles = latest.keys.sorted { left, right in
            let leftDate = latest[left] ?? .distantPast
            let rightDate = latest[right] ?? .distantPast
            if leftDate == rightDate {
                return left < right
            }
            return leftDate > rightDate
        }

        return [SessionConsoleOption(consoleName: "All", isAll: true)]
            + consoles.map { SessionConsoleOption(consoleName: $0, isAll: false) }
    }

    /// The console that is actually filtered on. A console that is no longer in
    /// the history falls back to every console rather than to an empty list.
    static func resolved(_ selection: String?, options: [SessionConsoleOption]) -> String? {
        guard let selection else { return nil }
        let names = options.filter { !$0.isAll }.map { $0.consoleName }
        return names.contains(selection) ? selection : nil
    }

    /// Keeps the order the records were given in, so the filter works with
    /// whichever sort order the history is read in.
    static func apply(_ selection: String?, to records: [SessionRecord]) -> [SessionRecord] {
        guard let selection else { return records }
        return records.filter { $0.consoleName == selection }
    }
}
