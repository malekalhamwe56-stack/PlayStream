//
//  PSNSignInTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

/// A sign-in state for the pairing tests, kept in memory rather than the Keychain.
enum TestPSNAccount {
    static func signedIn(userID: String = "1234567890") -> PSNAccountService {
        let store = KeychainPSNAccountStore(secrets: InMemorySecretStore())
        try? store.save(PSNAccount(userID: userID, signedInAt: Date()))
        return PSNAccountService(store: store)
    }

    static func signedOut() -> PSNAccountService {
        PSNAccountService(store: KeychainPSNAccountStore(secrets: InMemorySecretStore()))
    }
}

struct PSNAccountTests {
    @Test func theIdentifierIsTheUserIdAsEightLittleEndianBytes() throws {
        let account = PSNAccount(userID: "1234567890", signedInAt: Date())

        let bytes = try #require(account.identifierBytes)
        #expect(bytes.count == 8)
        #expect([UInt8](bytes) == [0xD2, 0x02, 0x96, 0x49, 0x00, 0x00, 0x00, 0x00])
    }

    @Test func theIdentifierIsAlsoKeptInBase64() throws {
        let account = PSNAccount(userID: "1234567890", signedInAt: Date())

        // Sony prints the identifier as base64, and that is what the screens say.
        #expect(account.accountIdentifier == "0gKWSQAAAAA=")
    }

    @Test func anIdThatIsNotANumberHasNoIdentifier() {
        let account = PSNAccount(userID: "not-a-number", signedInAt: Date())

        #expect(account.identifierBytes == nil)
        #expect(account.accountIdentifier == nil)
    }

    @Test func theScreenShowsOnlyTheEndOfTheIdentifier() {
        let account = PSNAccount(userID: "1234567890", signedInAt: Date())

        #expect(account.maskedIdentifier == "•••• SQAAAAA")
        #expect(account.maskedIdentifier.contains(account.userID) == false)
    }
}

struct PSNAccountStoreTests {
    @Test func theAccountIsKeptInTheKeychainAndReadBack() throws {
        let secrets = InMemorySecretStore()
        let store = KeychainPSNAccountStore(secrets: secrets)
        let signedInAt = Date(timeIntervalSince1970: 1_700_000_000)
        let account = PSNAccount(userID: "1234567890", signedInAt: signedInAt, onlineName: "player")

        try store.save(account)

        let loaded = try store.account()
        #expect(loaded == account)
        #expect(secrets.storage.keys.contains("psn.account"))
    }

    @Test func nothingIsReadBeforeASignIn() throws {
        let store = KeychainPSNAccountStore(secrets: InMemorySecretStore())

        #expect(try store.account() == nil)
    }

    @Test func signingOutDeletesTheAccount() throws {
        let secrets = InMemorySecretStore()
        let store = KeychainPSNAccountStore(secrets: secrets)
        try store.save(PSNAccount(userID: "42", signedInAt: Date()))

        try store.delete()

        #expect(try store.account() == nil)
        #expect(secrets.storage.isEmpty)
    }

    @Test func theServiceReportsWhatIsStored() throws {
        let secrets = InMemorySecretStore()
        let service = PSNAccountService(store: KeychainPSNAccountStore(secrets: secrets))

        #expect(service.isSignedIn == false)
        #expect(service.identifierBytes == nil)

        try KeychainPSNAccountStore(secrets: secrets)
            .save(PSNAccount(userID: "1234567890", signedInAt: Date()))
        service.reload()

        #expect(service.isSignedIn)
        #expect(service.identifierBytes?.count == 8)
    }
}

struct PSNSignInLinkTests {
    @Test func theCodeIsReadFromTheAddressSonyEndsOn() {
        let url = URL(string: "https://remoteplay.dl.playstation.net/remoteplay/redirect?code=abc123&state=x")!

        #expect(PSNSignInService.code(from: url) == "abc123")
    }

    @Test func anotherAddressIsNeverReadAsASignIn() {
        #expect(PSNSignInService.code(from: URL(string: "https://example.com/?code=abc123")!) == nil)
        #expect(PSNSignInService.code(from: URL(string: "https://remoteplay.dl.playstation.net/other?code=abc")!) == nil)
    }

    @Test func anAddressWithoutACodeHasNothing() {
        let url = URL(string: "https://remoteplay.dl.playstation.net/remoteplay/redirect")!

        #expect(PSNSignInService.code(from: url) == nil)
        #expect(PSNSignInService.code(fromLink: "not a link") == nil)
        #expect(PSNSignInService.code(fromLink: "  https://remoteplay.dl.playstation.net/remoteplay/redirect?code=xyz  ") == "xyz")
    }
}

struct PairingRequestTests {
    private let console = ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42")

    @Test func theEightDigitsBecomeThePin() {
        let request = PairingRequest(console: console, code: "12345678", account: nil)

        #expect(request.pin == 12_345_678)
    }

    @Test func aHalfTypedCodeIsNeverAPin() {
        #expect(PairingRequest(console: console, code: "1234", account: nil).pin == nil)
        #expect(PairingRequest(console: console, code: "", account: nil).pin == nil)
        #expect(PairingRequest(console: console, code: "1234567a", account: nil).pin == nil)
        #expect(PairingRequest(console: console, code: "123456789", account: nil).pin == nil)
    }
}

struct PairingSignInTests {
    private func makeModel(
        psn: PSNAccountService,
        engine: PairingEngineProviding
    ) -> PairingViewModel {
        let consoles = ConsoleStore(fileURL: TestFiles.storeURL())
        let console = consoles.add(
            ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42")
        )
        let pairing = ConsolePairingService(
            credentials: KeychainPairingCredentialStore(secrets: InMemorySecretStore()),
            engine: engine
        )
        return PairingViewModel(
            consoleID: console.id,
            consoleStore: consoles,
            pairing: pairing,
            engine: engine,
            psn: psn
        )
    }

    /// A handshake with no account signed in says so and sends nothing.
    @Test func pairingWithoutASignInStopsWithWhatIsMissing() async {
        let engine = StubPairingEngine(
            declaredSteps: [PairingStep(id: "register", title: "Register this iPhone")]
        )
        let model = makeModel(psn: TestPSNAccount.signedOut(), engine: engine)

        model.code = "12345678"
        #expect(model.canStart == false)

        await model.start()

        guard case .failed(let message) = model.phase else {
            Issue.record("Expected the pairing to stop and say what is missing.")
            return
        }
        #expect(message.contains("PlayStation Network"))
        #expect(model.pairingState == .unpaired)
    }

    /// A code that is not eight digits is not sent either.
    @Test func pairingNeedsTheEightDigits() async {
        let engine = StubPairingEngine(
            declaredSteps: [PairingStep(id: "register", title: "Register this iPhone")]
        )
        let model = makeModel(psn: TestPSNAccount.signedIn(), engine: engine)

        model.code = "1234"
        #expect(model.canStart == false)

        await model.start()

        guard case .failed(let message) = model.phase else {
            Issue.record("Expected the pairing to stop on the code.")
            return
        }
        #expect(message.contains("eight digits"))
    }
}
