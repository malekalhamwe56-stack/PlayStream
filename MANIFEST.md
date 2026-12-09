# PlayStream — every file in the app

This is the whole source of the app: what each file is and where it lives. The
folder is a git repository, so the files can also be exported, zipped or pushed
from the app's Files tab.

Total: 108 Swift files, 1 Xcode project, 2 plists, 1 licence, 3 documents.

## The Xcode project

| Path | What it is |
| --- | --- |
| `PlayStream.xcodeproj/project.pbxproj` | The project: targets, build settings, synchronized folders |
| `PlayStream.xcodeproj/project.xcworkspace/contents.xcworkspacedata` | Workspace file |
| `PlayStream/Info.plist` | Bundle keys, local-network text, URL scheme, orientations |

## App and lifecycle — `PlayStream/App/`

| File | What it does |
| --- | --- |
| `PlayStreamApp.swift` | The `@main` App, with the app delegate attached |
| `AppDelegate.swift` | Launch, quick actions registration, scene delegate, orientation mask |
| `SceneDelegate.swift` | Receives a quick action that launched the app |
| `RootView.swift` | Splash → onboarding → dashboard, the app lock, deep links |
| `AppServices.swift` | The composition root: every store and engine built once |
| `OrientationPolicy.swift` | Landscape only while the player is open |
| `DeepLink.swift` | `playstream://console/<id>` links from the widget |
| `QuickActions.swift` | The icon's quick actions, built from what is saved |

## Models — `PlayStream/Models/`

| File | What it does |
| --- | --- |
| `ConsoleModel.swift` | PS5 / PS4 / unknown, inferred from what a console reports |
| `ConsoleProfile.swift` | A saved console: name, model, address, last connection |
| `DiscoveredConsole.swift` | A console a scan found |
| `ProbeResult.swift` | Whether a console answered, and how fast |
| `ConnectionQuality.swift` | Grades a round trip into a quality |
| `SessionRecord.swift` | One streamed session and its measured figures |
| `SessionSummaryText.swift` | A session as the text the Share action gives |
| `SessionSearch.swift` | Search over the history |
| `SessionSortOrder.swift` | Newest first or longest first, remembered |
| `SessionConsoleFilter.swift` | The console chips above the history |
| `ConsoleHistory.swift` | One console's own sessions and totals |
| `ConsoleRunningTitle.swift` | The game a console reports, and how it is presented |
| `ConsoleReportedDetails.swift` | The family, system software and name a console reports |
| `ConnectionLog.swift` | Every check the app ran, newest fifty, nothing secret |
| `PlayTimeSummary.swift` | Play time per period, the comparison, the labels |
| `PlayStreamBackup.swift` | The backup file format and its limits |
| `StreamPreferences.swift` | Resolution and frame-rate choices |
| `StreamQuality.swift` | Quality settings, what the engine honours, their costs |
| `AudioSettings.swift` | Output, volumes, balance, Bluetooth offset |
| `AppPreferences.swift` | Appearance, haptics, auto-connect, lock |
| `PairingCapability.swift` | What the build can do about pairing |
| `PairingCredential.swift` | What a completed pairing leaves in the Keychain |
| `LegalText.swift` | Privacy policy, licence list, support contact |

## Services — `PlayStream/Services/`

| File | What it does |
| --- | --- |
| `ConsoleStore.swift` | Saved consoles on disk: pin, order, active |
| `SessionStore.swift` | The session history on disk |
| `SessionNoteStore.swift` | The player's own notes, per session |
| `PlayTimeGoalStore.swift` | The weekly goal and how far it has filled |
| `PreferencesStore.swift` | The onboarding flag |
| `StreamQualityStore.swift` | Quality per console and the global default |
| `AudioSettingsStore.swift` | The audio settings |
| `AppPreferencesStore.swift` | The app's own preferences |
| `ConsolePairingService.swift` | Pairing state per console |
| `ConsoleWakeService.swift` | Wakes a console in standby and waits for it |
| `PSNAccountService.swift` | The PlayStation Network account and its sign-in |
| `ConsoleStatusWidget.swift` | The shared container the widgets read |
| `RecentSessionsWidgetSync.swift` | Keeps the sessions widget in step |
| `BackupService.swift` | Export, plan and import a backup |

## Security — `PlayStream/Security/`

| File | What it does |
| --- | --- |
| `KeychainSecretStore.swift` | Keychain reads and writes, this device only |
| `PairingCredentialStore.swift` | Where a console's registration lives |
| `PSNAccount.swift` | The account identifier, in the Keychain, and its sign-in errors |
| `AppLock.swift` | Face ID or passcode, and the gate the app opens behind |

## Networking — `PlayStream/Networking/`

| File | What it does |
| --- | --- |
| `SSDPDiscoveryService.swift` | The M-SEARCH scan over BSD UDP sockets |
| `SSDPParser.swift` | Reads the replies |
| `DIALDescriptionClient.swift` | Asks a console what it is |
| `ConsoleProbe.swift` | TCP probe of the Remote Play port, with latency |
| `PSNSignInService.swift` | Sony's sign-in, and the code that becomes the account id |
| `NetworkAddress.swift` | IPv4 parsing and checking |
| `ConnectionPolicy.swift` | Timeouts and retries for each route |
| `RouteMonitor.swift` | Follows whether the console is on this network |

## Diagnostics — `PlayStream/Diagnostics/`

| File | What it does |
| --- | --- |
| `LatencyHistory.swift` | The rolling window and the verdict |
| `NetworkRoute.swift` | Local or remote, interfaces, Wi-Fi details |
| `DiagnosticsRunner.swift` | The sequence of real checks |
| `DiagnosticsReport.swift` | The text report, with nothing private in it |

## Streaming — `PlayStream/Streaming/`

| File | What it does |
| --- | --- |
| `StreamTypes.swift` | Samples, phases, capability, the engine's own counters, the engine seam |
| `StreamingEngine.swift` | The decode loop, A/V routing, reconnect, session records |
| `ChiakiEngine.swift` | chiaki-ng through its C bridge — compiled only when the library is in the build |
| `InputTransport.swift` | Where controller input goes |
| `NALUnitParser.swift` | Annex-B to NAL units |
| `AVSyncController.swift` | The audio clock the picture is presented against |
| `StreamMetrics.swift` | fps, decode time, bitrate, drops, round trip |

## Video and audio — `PlayStream/Video/`, `PlayStream/Audio/`

| File | What it does |
| --- | --- |
| `VideoDecoder.swift` | VideoToolbox H.264/H.265, HDR detection |
| `FrameRenderer.swift` | Core Image onto a CAMetalLayer drawable |
| `MetalVideoView.swift` | The UIView that carries the layer |
| `AudioDecoder.swift` | PCM passthrough and AAC-LC |
| `AudioOutput.swift` | AVAudioEngine, volume, balance, route |

## Controllers — `PlayStream/Controller/`

| File | What it does |
| --- | --- |
| `ControllerInput.swift` | Buttons, sticks, triggers, touchpad, haptics |
| `ControllerInputMapper.swift` | Dead zone, sensitivity, inversion, remapping |
| `ControllerManager.swift` | Watches GameController, drives haptics |
| `PadHandler.swift` | Reads one physical pad |
| `ControllerSettings.swift` | Dead zone, sensitivity, inversion, mapping |
| `ControllerTestModel.swift` | What the Controller test screen says and draws |
| `VirtualControllerLayout.swift` | Where each on-screen control sits, per console |
| `VirtualControllerInput.swift` | Multi-touch, hit testing, stick tracking |
| `VirtualControllerViewModel.swift` | The pad's state and the editor's changes |
| `VirtualControllerPreset.swift` | Named layouts, saved and applied |

## Design system — `PlayStream/DesignSystem/`

| File | What it does |
| --- | --- |
| `Theme.swift` | Palette, typography, background, app mark |
| `Components.swift` | Buttons, cards, chips, rows, empty states, console shape |

## Screens — `PlayStream/Features/`

| File | What it does |
| --- | --- |
| `Splash/SplashView.swift` | The opening mark |
| `Onboarding/OnboardingView.swift` | Three pages, shown once |
| `Dashboard/DashboardView.swift` | The dashboard, what the console last played, the session row |
| `Dashboard/DashboardViewModel.swift` | Console state, probe, connect, route, last played, widget status |
| `Discovery/ConsoleDiscoveryView.swift` | The scan screen and its states |
| `Discovery/DiscoveryViewModel.swift` | Runs the scan |
| `Discovery/ManualConsoleSheet.swift` | Add a console by address |
| `ConsoleDetail/ConsoleDetailView.swift` | One console: details, route, connection, played here |
| `ConsoleHistory/ConsoleHistoryView.swift` | A console's own history |
| `ConsoleSwitcher/ConsoleSwitcherView.swift` | Choose, pin and reorder consoles |
| `Pairing/PairingEngine.swift` | The pairing seam |
| `Pairing/PairingSheet.swift` | The pairing steps |
| `Pairing/PairingViewModel.swift` | Runs them |
| `Player/PlayerView.swift` | The player screen |
| `Player/PlayerViewModel.swift` | Its state and controls |
| `Player/VirtualControllerOverlay.swift` | The on-screen pad |
| `Player/VirtualControllerEditorView.swift` | The layout editor and presets |
| `Session/SessionDetailView.swift` | One session, its note and share |
| `Session/PlayTimeView.swift` | Play time, the comparison and the weekly goal |
| `Diagnostics/DiagnosticsView.swift` | The diagnostics screen |
| `Diagnostics/DiagnosticsViewModel.swift` | Sampling and the full test |
| `Settings/SettingsSheet.swift` | Settings, and the session history sheet |
| `Settings/ConnectionLogView.swift` | The connection log and its totals |
| `Settings/StreamingSettingsView.swift` | Quality |
| `Settings/AudioSettingsView.swift` | Audio |
| `Settings/ControllerSettingsView.swift` | Controllers |
| `Settings/PreferencesView.swift` | Preferences and the app lock |
| `Settings/BackupView.swift` | Back up and restore |
| `Settings/AboutView.swift` | About, privacy and licences |
| `Settings/PSNSignInView.swift` | Sony's sign-in page, in the app |

## Utilities and resources

| File | What it does |
| --- | --- |
| `PlayStream/Utils/ApiKeyManager.swift` | Keychain-backed keys the template ships with |
| `PlayStream/ENCRYPTED_KEYS.plist` | The template's encrypted key file |
| `PlayStream/PlayStream.entitlements` | The App Group |
| `PlayStream/Assets.xcassets/` | The app icon and accent colour |
| `PlayStream/Resources/.gitkeep` | Keeps the resources folder |

## Widget extension — `PlayStreamWidgetExtension/`

| File | What it does |
| --- | --- |
| `PlayStreamWidgetExtension.swift` | Both widgets: console status and recent sessions |
| `Info.plist` | The extension's bundle |
| `PlayStreamWidgetExtension.entitlements` | The shared App Group |

## Tests — `PlayStreamTests/` (33 files)

`PlayStreamTests.swift` (dashboard), `SSDPParserTests`, `ConsoleStoreTests`,
`ValueTests`, `PairingTests`, `StreamingTests`, `ControllerTests`,
`VirtualControllerTests`, `DiagnosticsTests`, `OrientationTests`,
`SettingsAndLegalTests`, `BackupTests`, `WidgetStatusTests`,
`RecentSessionsWidgetTests`, `ConsolePinTests`, `SessionSortTests`,
`SessionSearchTests`, `PlayTimeSummaryTests`, `SessionConsoleFilterTests`,
`SessionDetailTests`, `RemoteConnectionTests`, `StreamQualityTests`,
`ConsoleSwitcherTests`, `ConsoleSwitcherReorderTests`, `AppLockTests`,
`SessionShareTests`, `ControllerPresetTests`, `PlayTimeGoalTests`,
`ConsoleHistoryTests`, `SessionNoteTests`, `QuickActionTests`,
`ConnectionLogTests`, `PSNSignInTests`, `ConsoleWakeTests`,
`ConsoleRunningTitleTests`, `ConsoleReportedDetailsTests`, `ControllerTestTests`.

`PlayStreamUITests/` holds the two launch tests the template ships with.

## Documents and scripts

| File | What it is |
| --- | --- |
| `LICENSE` | The GNU Affero GPL v3.0, the app's licence |
| `README.md` | What the app is, the licence, how to build |
| `THIRD-PARTY-NOTICES.md` | chiaki-ng, iPlay5, Mbed TLS, Opus, nanopb, Jerasure |
| `Engine/README.md` | What the engine library is made of and what is still needed |
| `Scripts/build-engine.sh` | Builds `ChiakiKit.xcframework` from chiaki-ng for iOS |
| `.github/workflows/build-engine.yml` | Builds that library on a Mac and keeps it in the repository |
| `Frameworks/Package.swift` | Links that library to the app and the widget, as a package |
| `.gitignore` | Ignores build output and the engine checkout |

## The engine library — `Frameworks/`

`ChiakiKit.xcframework` is chiaki-ng built for iOS: what the app streams through.
It is a binary, so it is built on a Mac (`.github/workflows/build-engine.yml`) and
kept in the repository, and `Frameworks/Package.swift` gives it to the app and the
widget as a package, which is how the target links it without naming a framework by
hand. A build with the library in it reports chiaki-ng as linked; without it the
streaming screens say the library is not in the build.

## The engine checkout — `chiaki-ng/`

A second repository beside the app: chiaki-ng's own source, cloned so the engine
can be built and read. It is not part of the app's target and is not edited.
