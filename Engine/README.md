# The console engine

PlayStream streams through **chiaki-ng**, the open-source PlayStation Remote Play
engine. It is not written in Swift and it is not part of the Xcode project: it is a
C library, built for iOS separately, and linked in as `ChiakiKit.xcframework`.

## Building it

```sh
brew install cmake ninja
Scripts/build-engine.sh            # device and simulator
SLICES=sim Scripts/build-engine.sh # simulator only
```

The result is `Frameworks/ChiakiKit.xcframework`. Add it to the PlayStream target
once (Xcode › the target › General › Frameworks, Libraries, and Embedded Content),
and the app streams: `Streaming/ChiakiEngine.swift` compiles against it, and the
engine it hands the player is a real one.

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

## What it takes before a console streams

1. Build the library and add the xcframework to the target (above), or run
   `Scripts/package-ipa.sh`, which links it without changing the project.
2. On the console, turn Remote Play on.
3. **Pair once.** The pairing screen asks for your PSN account ID (the Base64 value
   or the number, never a password) and the eight-digit code the console shows
   under Link Device. PlayStream does not sign in to PSN itself.

Not handled yet: a console user with a login passcode (turn it off for that user),
and play over the internet (the library is built for the local network only).
