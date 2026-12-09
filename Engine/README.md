# The console engine

PlayStream streams through **chiaki-ng**, the open-source PlayStation Remote Play
engine. It is not written in Swift: it is a C library, built for iOS from its own
source, and linked in as `ChiakiKit.xcframework`.

## Building it

```sh
brew install cmake ninja
bash Scripts/build-engine.sh            # device and simulator
SLICES=sim bash Scripts/build-engine.sh # simulator only
```

The result is `Frameworks/ChiakiKit.xcframework`, and the app's target links it
through `Frameworks/Package.swift`, so nothing has to be added to the project by
hand. The library the app is built with is kept in the repository, put there by the
job in `.github/workflows/build-engine.yml`; building the app is enough.

Without that file the app still builds and runs. Every streaming screen then says
plainly that this build was made without the engine library, which is what the
`#if canImport(ChiakiKit)` in that file is for. Nothing pretends to stream.

## What the library is made of

- **chiaki-ng** — the protocol engine, AGPL-3.0-only,
  <https://github.com/chiaki-ng/chiaki-ng>
- **Mbed TLS** — Apache-2.0, in place of OpenSSL
- **Opus** — BSD-3-Clause, the audio codec
- **nanopb** — Zlib, the protobuf encoder
- **Jerasure and GF-Complete** — BSD-3-Clause, forward error correction

The iOS build of the library, its two dependency shims and the small C bridge the
Swift code calls (`ck_lib_init`, `ck_session_create`, `ck_session_start`,
`ck_session_set_pad`, `ck_session_audio_read`, and the rest) come from the **iPlay5**
project, AGPL-3.0-only, <https://github.com/reefbarman/iPlay5>. `Scripts/build-engine.sh`
fetches it at a pinned tag and builds its `ChiakiKit` target, so this repository
builds the recipe that is known to work rather than a second, unproven port. iPlay5
is credited in `THIRD-PARTY-NOTICES.md`.

## Where a build stands

The library is built and kept in the repository, the app's target links it through
`Frameworks/Package.swift`, and a build of the app compiles
`Streaming/ChiakiEngine.swift` against it and links `libChiakiKit.a`: the app says
chiaki-ng is linked, and the player asks it for a stream.

## Pairing

chiaki-ng's registration handshake needs the account identifier that comes from a
PlayStation Network sign-in. PlayStream signs in to PSN on Sony's own page, under
**Settings › PlayStation Network**, keeps only the account identifier it gets back
in the Keychain, and sends it nowhere but the console's own registration. With an
account signed in, **Pair this console** in Console Details runs the real handshake:
the console shows eight digits, they are sent with the identifier, and the console's
registration key is written to the Keychain.
