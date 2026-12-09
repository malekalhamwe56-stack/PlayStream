//
//  ConnectionLogFilter.swift
//  PlayStream
//

import Foundation

/// The console filter above the Connection log.
///
/// The chips are built from the checks the log actually holds, so a console with
/// nothing in the log is never offered. Filtering only decides which checks are
/// read: no check is changed and none is removed from the log.
enum ConnectionLogFilter {
    /// `All` first, then each console by the newest check the log holds for it,
    /// so the console checked last is nearest the start.
    static func options(for entries: [ConnectionLogEntry]) -> [SessionConsoleOption] {
        var seen = Set<String>()
        let consoles = entries.compactMap { entry -> String? in
            seen.insert(entry.consoleName).inserted ? entry.consoleName : nil
        }

        return [SessionConsoleOption(consoleName: "All", isAll: true)]
            + consoles.map { SessionConsoleOption(consoleName: $0, isAll: false) }
    }

    /// The console that is actually filtered on. A console whose last check was
    /// cleared falls back to every console rather than to an empty list.
    static func resolved(_ selection: String?, options: [SessionConsoleOption]) -> String? {
        guard let selection else { return nil }
        let names = options.filter { !$0.isAll }.map { $0.consoleName }
        return names.contains(selection) ? selection : nil
    }

    /// Keeps the order the log keeps, newest first, so the filter works with it.
    static func apply(_ selection: String?, to entries: [ConnectionLogEntry]) -> [ConnectionLogEntry] {
        guard let selection else { return entries }
        return entries.filter { $0.consoleName == selection }
    }
}
