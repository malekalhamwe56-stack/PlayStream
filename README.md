# PlayStream

An app for PlayStation Remote Play on iPhone and iPad, written in SwiftUI. It keeps
the consoles you saved, finds them on your network, remembers every session you
played and shows how the link behaved, and streams the console's picture and sound
through chiaki-ng.

## Licence

PlayStream is licensed under the **GNU Affero General Public License v3.0 only**
(AGPL-3.0-only). The full text is in [LICENSE](LICENSE).

It links [chiaki-ng](https://github.com/chiaki-ng/chiaki-ng), the open-source
PlayStation Remote Play engine, which is also AGPL-3.0-only. Because the two are
linked into one program, the whole app is AGPL-3.0-only: the source for a build has
to go out with that build, and a modified build has to be published under the same
licence.

The other bundled components, with their licences, are listed in
[THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) and in the app under
**Settings › About › Licences**.

## Source of a build

The source of a build is the repository it was built from, at the tag or commit the
build names. A build handed to someone else has to carry that source, or a written
offer of it, with it.

## Playing

A step-by-step guide in Arabic is in [PLAY-AR.md](PLAY-AR.md).

## Building

The app itself is an Xcode project: open `PlayStream.xcodeproj`, set the team and
bundle identifier, and build for a device or the simulator.

Streaming needs the engine library, which is the part that is not Apple's: chiaki-ng
is built for iOS from its own source and linked in as `ChiakiKit.xcframework`.

```sh
brew install cmake ninja
Scripts/build-engine.sh
```

Then add `Frameworks/ChiakiKit.xcframework` to the PlayStream target once. A build
without it still runs, and its streaming screens say plainly that the engine library
is not in the build rather than pretending to stream. [Engine/README.md](Engine/README.md)
covers what the library is made of and what it takes before a console streams.

`Scripts/package-ipa.sh` builds the app with the engine linked into an unsigned IPA
for sideloading. The **Build** workflow on GitHub does the same on every push to
`main` and keeps the IPA as a run artifact.
