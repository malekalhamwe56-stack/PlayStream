//
//  ConsoleRunningTitleTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct ConsoleRunningTitleTests {
    private let consoleID = UUID()
    private let now = Date()

    private func status(_ title: String?) -> ConsoleRunningStatus {
        ConsoleRunningStatus(consoleID: consoleID, title: title, receivedAt: now)
    }

    @Test func aConsoleThatNamesAGameShowsItAsCurrent() {
        let title = ConsoleRunningTitle.unknown.updated(with: status("Astro's Playroom"), answered: true)

        #expect(title.state == .running("Astro's Playroom"))
        #expect(title.headline == "Astro's Playroom")
        #expect(title.caption == "Open on the console now")
        #expect(title.isCurrent)
        #expect(title.at == now)
    }

    @Test func aConsoleWithNothingOpenSaysSo() {
        let title = ConsoleRunningTitle.unknown.updated(with: status(nil), answered: true)

        #expect(title.state == .nothing)
        #expect(title.headline == "Nothing is running")
        #expect(title.title == nil)
        #expect(title.isCurrent)
    }

    @Test func aConsoleThatStopsAnsweringKeepsTheLastTitleAsThePast() {
        let running = ConsoleRunningTitle.unknown.updated(with: status("Gran Turismo 7"), answered: true)
        let silent = running.updated(with: nil, answered: false)

        #expect(silent.state == .lastKnown("Gran Turismo 7"))
        #expect(silent.headline == "Gran Turismo 7")
        #expect(silent.isCurrent == false)
        #expect(silent.caption.contains("Last seen"))
        #expect(silent.caption.contains("not answering"))
    }

    @Test func aConsoleThatNeverNamedAGameAndDoesNotAnswerSaysNothing() {
        let silent = ConsoleRunningTitle.unknown.updated(with: nil, answered: false)

        #expect(silent.state == .unknown)
        #expect(silent.title == nil)
        #expect(silent.headline == "Not read yet")
    }

    @Test func aConsoleThatAnsweredNothingBeforeAndStaysSilentHasNoTitleToKeep() {
        let nothing = ConsoleRunningTitle.unknown.updated(with: status(nil), answered: true)
        let silent = nothing.updated(with: nil, answered: false)

        #expect(silent.state == .unknown)
        #expect(silent.title == nil)
    }

    @Test func theTitleComesBackWhenTheConsoleAnswersAgain() {
        let running = ConsoleRunningTitle.unknown.updated(with: status("Bloodborne"), answered: true)
        let silent = running.updated(with: nil, answered: false)
        let again = silent.updated(with: status("Astro Bot"), answered: true)

        #expect(again.state == .running("Astro Bot"))
        #expect(again.isCurrent)
    }
}
