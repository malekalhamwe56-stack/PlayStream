//
//  ConsoleReportedDetailsTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct ConsoleReportedFactsTests {
    private let consoleID = UUID()
    private let now = Date()

    private func status(
        isPS5: Bool? = true,
        version: String? = "5.10",
        nickname: String? = "Living room PS5"
    ) -> ConsoleRunningStatus {
        ConsoleRunningStatus(
            consoleID: consoleID,
            title: "Astro's Playroom",
            receivedAt: now,
            isPS5: isPS5,
            systemVersion: version,
            nickname: nickname
        )
    }

    @Test func theReplyIsReadAsTheConsolesOwnFacts() {
        let facts = ConsoleReportedFacts(status: status())

        #expect(facts.family == .playStation5)
        #expect(facts.systemVersion == "5.10")
        #expect(facts.nickname == "Living room PS5")
        #expect(facts.summaryLine == "PlayStation 5 · 5.10 · Living room PS5")
    }

    @Test func aPS4IsReadAsAPlayStation4() {
        let facts = ConsoleReportedFacts(status: status(isPS5: false))

        #expect(facts.family == .playStation4)
        #expect(facts.familyLabel == "PlayStation 4")
    }

    @Test func aConsoleThatReportsNoFamilyKeepsTheFamilyEmpty() {
        let facts = ConsoleReportedFacts(status: status(isPS5: nil))

        #expect(facts.family == nil)
        #expect(facts.familyLabel == "—")
        // What it did report is still shown.
        #expect(facts.systemVersion == "5.10")
    }

    @Test func anEmptyFieldIsNotAFact() {
        let facts = ConsoleReportedFacts(status: status(version: "   ", nickname: ""))

        #expect(facts.systemVersion == nil)
        #expect(facts.nickname == nil)
        #expect(facts.systemVersionLabel == "—")
    }

    @Test func aReplyThatReportsNothingIsEmpty() {
        let facts = ConsoleReportedFacts(status: status(isPS5: nil, version: nil, nickname: nil))

        #expect(facts.isEmpty)
        #expect(facts.summaryLine == "—")
    }
}

struct ConsoleReportedDetailsTests {
    private let consoleID = UUID()
    private let now = Date()

    private func status(version: String = "5.10") -> ConsoleRunningStatus {
        ConsoleRunningStatus(
            consoleID: consoleID,
            title: nil,
            receivedAt: now,
            isPS5: true,
            systemVersion: version,
            nickname: "Living room PS5"
        )
    }

    @Test func aConsoleThatAnsweredHasCurrentFigures() {
        let details = ConsoleReportedDetails.unknown.updated(with: status(), answered: true)

        #expect(details.isCurrent)
        #expect(details.familyLabel == "PlayStation 5")
        #expect(details.systemVersionLabel == "5.10")
        #expect(details.nicknameLabel == "Living room PS5")
        #expect(details.caption == "Reported by the console in this check")
        #expect(details.at == now)
    }

    @Test func aConsoleThatStopsAnsweringKeepsWhatItReportedAsThePast() {
        let reported = ConsoleReportedDetails.unknown.updated(with: status(), answered: true)
        let silent = reported.updated(with: nil, answered: false)

        #expect(silent.isCurrent == false)
        #expect(silent.systemVersionLabel == "5.10")
        #expect(silent.caption.contains("Last seen"))
        #expect(silent.caption.contains("not answering"))
    }

    @Test func aConsoleThatNeverReportedAndDoesNotAnswerSaysNothing() {
        let silent = ConsoleReportedDetails.unknown.updated(with: nil, answered: false)

        #expect(silent.isCurrent == false)
        #expect(silent.facts == nil)
        #expect(silent.familyLabel == "—")
        #expect(silent.summaryLine == "Not read yet")
    }

    @Test func aReplyThatCarriesNothingLeavesTheFiguresUnknown() {
        let empty = ConsoleRunningStatus(
            consoleID: consoleID,
            title: nil,
            isPS5: nil,
            systemVersion: nil,
            nickname: nil
        )

        let details = ConsoleReportedDetails.unknown.updated(with: empty, answered: true)

        #expect(details.state == .unknown)
        #expect(details.isCurrent == false)
    }

    @Test func theFiguresComeBackWhenTheConsoleAnswersAgain() {
        let reported = ConsoleReportedDetails.unknown.updated(with: status(version: "5.10"), answered: true)
        let silent = reported.updated(with: nil, answered: false)
        let again = silent.updated(with: status(version: "5.20"), answered: true)

        #expect(again.isCurrent)
        #expect(again.systemVersionLabel == "5.20")
    }

    @Test func theConsolesNameIsOfferedOnlyWhileItDiffersFromTheSavedOne() {
        let details = ConsoleReportedDetails.unknown.updated(with: status(), answered: true)

        #expect(details.reportedName(differingFrom: "Living room") == "Living room PS5")
        // Once the saved name is the console's own, there is nothing left to offer.
        #expect(details.reportedName(differingFrom: "Living room PS5") == nil)
        #expect(details.reportedName(differingFrom: "Living room PS5\n") == nil)
    }

    @Test func theNameItReportedBeforeGoingQuietIsStillOffered() {
        let reported = ConsoleReportedDetails.unknown.updated(with: status(), answered: true)
        let silent = reported.updated(with: nil, answered: false)

        #expect(silent.isCurrent == false)
        #expect(silent.reportedName(differingFrom: "Living room") == "Living room PS5")
    }

    @Test func aConsoleThatNeverReportedANameOffersNone() {
        #expect(ConsoleReportedDetails.unknown.reportedName(differingFrom: "Living room") == nil)

        let emptyFacts = ConsoleReportedDetails(
            state: .reported(ConsoleReportedFacts()),
            at: now
        )
        #expect(emptyFacts.reportedName(differingFrom: "Living room") == nil)
    }
}
