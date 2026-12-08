//
//  PairingTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

final class InMemorySecretStore: SecretStoring {
    private(set) var storage: [String: Data] = [:]

    func data(for key: String) throws -> Data? {
        storage[key]
    }

    func set(_ data: Data, for key: String) throws {
        storage[key] = data
    }

    func delete(_ key: String) throws {
        storage[key] = nil
    }
}

/// A test-only engine, so the flow can be checked with an engine linked in. The
/// app itself ships no such engine.
final class StubPairingEngine: PairingEngineProviding {
    var capability: PairingCapability
    var declaredSteps: [PairingStep]
    var credential: PairingCredential?
    var failure: PairingError?

    init(
        capability: PairingCapability = .available(engineName: "Test engine"),
        declaredSteps: [PairingStep] = [],
        credential: PairingCredential? = nil,
        failure: PairingError? = nil
    ) {
        self.capability = capability
        self.declaredSteps = declaredSteps
        self.credential = credential
        self.failure = failure
    }

    func steps(for console: ConsoleProfile) -> [PairingStep] {
        declaredSteps
    }

    func pair(
        console: ConsoleProfile,
        onProgress: @escaping (PairingProgress) -> Void
    ) async throws -> PairingCredential {
        var states = declaredSteps.map { PairingStepState(step: $0) }
        for index in states.indices {
            states[index].status = .running
            onProgress(PairingProgress(stepStates: states))
            try await Task.sleep(nanoseconds: 1_000)
            states[index].status = .succeeded
            onProgress(PairingProgress(stepStates: states))
        }

        if let failure {
            throw failure
        }
        guard let credential else {
            throw PairingError.cancelled
        }
        return credential
    }
}

struct PairingCredentialStoreTests {
    @Test func savesOneKeychainItemPerConsole() throws {
        let secrets = InMemorySecretStore()
        let store = KeychainPairingCredentialStore(secrets: secrets)
        let consoleID = UUID()
        let credential = PairingCredential(
            registrationKey: Data([0x01, 0x02, 0x03]),
            accountIdentifier: "account-7",
            accountOnlineName: "player",
            consoleHost: "192.168.1.42",
            issuedAt: Date(),
            expiresAt: nil
        )

        try store.save(credential, for: consoleID)

        #expect(secrets.storage.keys.contains("console.\(consoleID.uuidString)"))

        let loaded = try store.credential(for: consoleID)
        #expect(loaded?.registrationKey == Data([0x01, 0x02, 0x03]))
        #expect(loaded?.accountIdentifier == "account-7")
        #expect(loaded?.consoleHost == "192.168.1.42")
    }

    @Test func readsNothingForAConsoleThatWasNeverPaired() throws {
        let store = KeychainPairingCredentialStore(secrets: InMemorySecretStore())

        #expect(try store.credential(for: UUID()) == nil)
    }

    @Test func forgettingOneConsoleLeavesTheOthers() throws {
        let secrets = InMemorySecretStore()
        let store = KeychainPairingCredentialStore(secrets: secrets)
        let first = UUID()
        let second = UUID()

        try store.save(Self.credential(host: "10.0.0.5"), for: first)
        try store.save(Self.credential(host: "10.0.0.6"), for: second)

        try store.deleteCredential(for: first)

        #expect(try store.credential(for: first) == nil)
        #expect(try store.credential(for: second) != nil)
    }

    @Test func deletesEverySavedRegistration() throws {
        let secrets = InMemorySecretStore()
        let store = KeychainPairingCredentialStore(secrets: secrets)

        try store.save(Self.credential(host: "10.0.0.5"), for: UUID())
        try store.save(Self.credential(host: "10.0.0.6"), for: UUID())

        try store.deleteAll()

        #expect(secrets.storage.isEmpty)
        #expect(try store.credential(for: UUID()) == nil)
    }

    @Test func neverPrintsTheRegistrationKey() {
        let credential = PairingCredential(
            registrationKey: Data([0xDE, 0xAD, 0xBE, 0xEF]),
            accountIdentifier: "account-7",
            accountOnlineName: "player",
            consoleHost: "10.0.0.5",
            issuedAt: Date(timeIntervalSince1970: 1_700_000_000),
            expiresAt: nil
        )

        let description = String(describing: credential)

        #expect(description.contains("10.0.0.5"))
        #expect(description.contains("account-7") == false)
        #expect(description.contains("player") == false)
    }

    static func credential(host: String) -> PairingCredential {
        PairingCredential(
            registrationKey: Data(repeating: 0xAB, count: 16),
            accountIdentifier: "account",
            accountOnlineName: "player",
            consoleHost: host,
            issuedAt: Date(),
            expiresAt: nil
        )
    }
}

struct ConsolePairingServiceTests {
    @Test func aConsoleWithoutARegistrationIsUnpaired() {
        let service = ConsolePairingService(
            credentials: KeychainPairingCredentialStore(secrets: InMemorySecretStore()),
            engine: UnavailablePairingEngine()
        )
        let consoleID = UUID()

        service.refresh(consoleID: consoleID)

        #expect(service.state(for: consoleID) == .unpaired)
        #expect(service.state(for: consoleID).needsPairing)
        #expect(service.capability.isAvailable == false)
    }

    @Test func anExpiredRegistrationAsksForPairingAgain() throws {
        let secrets = InMemorySecretStore()
        let service = ConsolePairingService(
            credentials: KeychainPairingCredentialStore(secrets: secrets),
            engine: UnavailablePairingEngine()
        )
        let consoleID = UUID()
        let expiredAt = Date().addingTimeInterval(-3_600)
        let credential = PairingCredential(
            registrationKey: Data(repeating: 0x10, count: 16),
            accountIdentifier: "account",
            accountOnlineName: nil,
            consoleHost: "10.0.0.5",
            issuedAt: expiredAt,
            expiresAt: expiredAt
        )

        try service.store(credential, for: consoleID)

        guard case .expired = service.state(for: consoleID) else {
            Issue.record("Expected the console to be reported as expired.")
            return
        }
        #expect(service.state(for: consoleID).needsPairing)
    }

    @Test func aRegistrationWithNoExpiryStaysPaired() throws {
        let secrets = InMemorySecretStore()
        let service = ConsolePairingService(
            credentials: KeychainPairingCredentialStore(secrets: secrets),
            engine: UnavailablePairingEngine()
        )
        let consoleID = UUID()

        try service.store(PairingCredentialStoreTests.credential(host: "10.0.0.5"), for: consoleID)

        guard case .paired = service.state(for: consoleID) else {
            Issue.record("Expected the console to be reported as paired.")
            return
        }
        #expect(service.state(for: consoleID).isPaired)
    }

    @Test func forgettingADeletesItsKeychainItem() throws {
        let secrets = InMemorySecretStore()
        let service = ConsolePairingService(
            credentials: KeychainPairingCredentialStore(secrets: secrets),
            engine: UnavailablePairingEngine()
        )
        let consoleID = UUID()

        try service.store(PairingCredentialStoreTests.credential(host: "10.0.0.5"), for: consoleID)
        service.forget(consoleID: consoleID)

        #expect(service.state(for: consoleID) == .unpaired)
        #expect(secrets.storage.keys.contains("console.\(consoleID.uuidString)") == false)
    }
}

struct PairingFlowTests {
    @Test func thisBuildReportsThatNoEngineCanPair() {
        let engine = UnavailablePairingEngine()
        let console = ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42")

        #expect(engine.capability.isAvailable == false)
        #expect(engine.capability.headline.isEmpty == false)
        #expect(engine.capability.reasons.isEmpty == false)
        #expect(engine.steps(for: console).isEmpty)
    }

    @Test func theSheetStopsInsteadOfPretendingToPair() async {
        let consoles = ConsoleStore(fileURL: TestFiles.storeURL())
        let console = consoles.add(ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"))
        let engine = UnavailablePairingEngine()
        let pairing = ConsolePairingService(
            credentials: KeychainPairingCredentialStore(secrets: InMemorySecretStore()),
            engine: engine
        )

        let model = PairingViewModel(
            consoleID: console.id,
            consoleStore: consoles,
            pairing: pairing,
            engine: engine
        )

        #expect(model.phase == .unavailable)
        #expect(model.stepStates.isEmpty)

        await model.start()

        #expect(model.phase == .unavailable)
        #expect(model.pairingState == .unpaired)
        #expect(model.stepStates.isEmpty)
    }

    @Test func aLinkedEngineWalksItsOwnSteps() async {
        let secrets = InMemorySecretStore()
        let consoles = ConsoleStore(fileURL: TestFiles.storeURL())
        let console = consoles.add(ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"))
        let steps = [
            PairingStep(id: "discover", title: "Find the console"),
            PairingStep(id: "register", title: "Register this iPhone")
        ]
        let credential = PairingCredential(
            registrationKey: Data(repeating: 0x5A, count: 16),
            accountIdentifier: "account",
            accountOnlineName: "player",
            consoleHost: "192.168.1.42",
            issuedAt: Date(),
            expiresAt: Date().addingTimeInterval(86_400)
        )
        let engine = StubPairingEngine(declaredSteps: steps, credential: credential)
        let pairing = ConsolePairingService(
            credentials: KeychainPairingCredentialStore(secrets: secrets),
            engine: engine
        )

        let model = PairingViewModel(
            consoleID: console.id,
            consoleStore: consoles,
            pairing: pairing,
            engine: engine
        )

        #expect(model.phase == .ready)
        #expect(model.stepStates.count == 2)

        await model.start()

        #expect(model.phase == .finished)
        #expect(model.stepStates.allSatisfy { $0.status == .succeeded })
        #expect(pairing.state(for: console.id).isPaired)
        #expect(secrets.storage.keys.contains("console.\(console.id.uuidString)"))
    }

    @Test func aFailedStepReportsTheExactError() async {
        let secrets = InMemorySecretStore()
        let consoles = ConsoleStore(fileURL: TestFiles.storeURL())
        let console = consoles.add(ConsoleProfile(name: "Bedroom", model: .playStation4, host: "10.0.0.9"))
        let steps = [
            PairingStep(id: "discover", title: "Find the console"),
            PairingStep(id: "register", title: "Register this iPhone")
        ]
        let engine = StubPairingEngine(
            declaredSteps: steps,
            failure: .registrationRejected("signature mismatch")
        )
        let pairing = ConsolePairingService(
            credentials: KeychainPairingCredentialStore(secrets: secrets),
            engine: engine
        )

        let model = PairingViewModel(
            consoleID: console.id,
            consoleStore: consoles,
            pairing: pairing,
            engine: engine
        )

        await model.start()

        #expect(model.phase == .failed("The console rejected the registration: signature mismatch"))
        #expect(model.pairingState == .unpaired)
        #expect(secrets.storage.isEmpty)
    }
}

struct PairingInputTests {
    @Test func readsABase64AccountIDAndTheCode() throws {
        let input = try #require(PairingInput(accountText: " AQIDBAUGBwg= ", pinText: "1234 5678"))

        #expect(input.accountID == Data([1, 2, 3, 4, 5, 6, 7, 8]))
        #expect(input.pin == 12_345_678)
        #expect(input.accountIDBase64 == "AQIDBAUGBwg=")
    }

    @Test func readsADecimalAccountIDAsLittleEndianBytes() {
        #expect(PairingInput.accountID(from: "578437695752307201") == Data([1, 2, 3, 4, 5, 6, 7, 8]))
    }

    @Test func acceptsArabicIndicDigitsAndLeadingZeros() {
        #expect(PairingInput.pin(from: "\u{0661}\u{0662}\u{0663}\u{0664}\u{0665}\u{0666}\u{0667}\u{0668}") == 12_345_678)
        #expect(PairingInput.pin(from: "00000042") == 42)
    }

    @Test func refusesIncompleteOrWrongText() {
        #expect(PairingInput.accountID(from: "") == nil)
        #expect(PairingInput.accountID(from: "my-online-name") == nil)
        #expect(PairingInput.accountID(from: "AQID") == nil)
        #expect(PairingInput.pin(from: "1234567") == nil)
        #expect(PairingInput.pin(from: "123456789") == nil)
        #expect(PairingInput.pin(from: "1234abcd") == nil)
    }
}
