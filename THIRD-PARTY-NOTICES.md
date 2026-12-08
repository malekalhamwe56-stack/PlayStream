# Third-party notices

PlayStream is licensed AGPL-3.0-only (see [LICENSE](LICENSE)). It links the
components below; each is used under its own licence, and the notices here go out
with every build.

## chiaki-ng — AGPL-3.0-only

The PlayStation Remote Play engine: the console handshake, session, video, audio and
input transport.

- Source: https://github.com/chiaki-ng/chiaki-ng
- Licence: GNU Affero General Public License v3.0 only, `COPYING` in that repository
- Used as: its library is built for iOS and linked into the app, with no changes to
  the licence terms and no additional permission taken
- The version used is the tag named in the build; the source of that tag is the
  address above

Because chiaki-ng is AGPL-3.0-only and is linked into PlayStream, the whole app is
AGPL-3.0-only. A build that is distributed has to carry its source, or a written
offer of it, and a modified build has to be published under the same licence.

## iPlay5 — AGPL-3.0-only

The iOS build of chiaki-ng's library, its Mbed TLS and Opus shims, and the small C
bridge the app calls (`ck_*`).

- Source: https://github.com/reefbarman/iPlay5
- Licence: GNU Affero General Public License v3.0 only, `LICENSE` in that repository
- Used as: `Scripts/build-engine.sh` fetches a pinned tag of that project and builds
  its `ChiakiKit` target into the xcframework PlayStream links
- Also used as: the way `Features/Pairing/ChiakiPairingEngine.swift` bridges the
  registration callback follows its `App/Chiaki/Registrar.swift`

## Components reached through chiaki-ng

- **Mbed TLS** — Apache-2.0, https://github.com/Mbed-TLS/mbedtls. The TLS library
  chiaki-ng is built against on iOS, in place of OpenSSL.
- **Opus** — BSD-3-Clause, https://github.com/xiph/opus. The audio codec.
- **nanopb** — Zlib, https://github.com/nanopb/nanopb. The protobuf encoder.
- **Jerasure and GF-Complete** — BSD-3-Clause, used by chiaki-ng for its forward
  error correction.

## Apple frameworks

SwiftUI, AVFoundation, VideoToolbox, Network, GameController, CoreHaptics,
CoreMedia, CoreImage and Security are part of iOS and are used under Apple's SDK
agreement, not under an open-source licence.
