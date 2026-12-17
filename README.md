# Flitfold

**Run `flutter pub get` and `flutter run` from this directory.** On the first screen, tap **Play level 1** for a 45-arrow puzzle. Tap **Practice** for three guided actions on a separate nine-arrow cube.

<p>
<img src="docs/welcome.png" alt="First launch with a clear and a blocked arrow" width="29%">
<img src="docs/level-1.png" alt="Level 1 with 45 arrows and three hearts" width="29%">
<img src="docs/preview.png" alt="A held arrow with its route and exit marked" width="29%">
</p>

Flitfold is an offline 3D puzzle for Android and iOS. The game uses one Flutter project. See the [feature checklist](FEATURES.md), [technical plan](PLAN.md) and [difficulty and first-launch report](docs/UPDATE.md).

## First game

1. **Read the diagram.** The arrow with the check can escape. It blocks the arrow below it. Removing it opens that path. Clear every arrow on all six faces.
2. **Choose a start.** Play level 1 opens the full puzzle immediately. Practice teaches tap, hold and rotate. Finishing or skipping the first practice opens Level 1. The Home button goes to the [main menu](docs/home.png).
3. **Replay the guide** from Settings → How to play. Practice from Settings returns there. It cannot spend items, award coins or replace a saved game.

**Upgrading from 1.0** keeps your progress. A saved board keeps its original layout. Use Pause → Restart → Restart board to switch it to the harder version. This discards the moves on that board. Replaying a completed level also uses the new layout.

## Play a packaged build

The delivery folder `dist/` contains local test builds. The source ZIP omits these binaries. The Android application ID and iOS bundle ID are both `si.yord.flitfold`.

**Android** — Install `Flitfold-android.apk` on an Android 7.0 or later device. With one authorized device connected, run the following commands from the delivery directory.

```sh
adb install -r Flitfold-android.apk
adb shell am start -n si.yord.flitfold/.MainActivity
```

**iOS Simulator** — Open an iPhone or iPad simulator in Xcode on macOS. With one simulator running, use these commands from the delivery directory.

```sh
ditto -x -k Flitfold-ios-simulator.zip Flitfold-sim
xcrun simctl install booted Flitfold-sim/Runner.app
xcrun simctl launch booted si.yord.flitfold
```

The ZIP targets the simulator. A physical iPhone requires an iOS build signed for that device. The APK and AAB use a local Android test signature. Use the APK for installation. Use the AAB for bundle testing.

## Controls

1. **Tap an arrow** to launch it. On a fork, tap near the head you want. A clear path removes the arrow. A blocked launch costs one heart. A red × marks the last blocked head.
2. **Drag** to rotate with a fixed up direction. Tap Reset view to return to the starting angle and zoom.
3. **Hold for 340 ms** to see the path. Lift to launch or slide away to cancel. A check marks a clear route. A cross marks an obstacle.
4. **Pinch** to zoom from 0.8× to 3×. Move two fingers together to pan while zoomed. The path strip shows the selected arrow on each affected face. A second touch cancels the launch.
5. **Use the toolbar** for Undo, Hint, Cut, Restart or Wait. Undo restores the whole turn, including chains and spent cutters. The pause menu contains the rules and settings.

A bolt marks an automatic launch when its last blocker leaves. Gold edges connect adjacent faces. Red rings park arrows for a second launch. Blue tiles change direction. The purple guard moves after a safe turn. **Wait** advances the guard without using a move. A gold diamond earns a gem when you finish the board.

## Modes and progress

| Mode | Rules |
| --- | --- |
| Campaign | Clear 200 levels. Start on Hard. Expert begins at 61 and Master at 141, with earlier challenge levels every 10 and 20 boards. Levels 100 and 200 allow one heart. |
| Time trial | Finish within 15 seconds plus 4 seconds per move in the verified solution. Pausing or leaving the app stops the clock. |
| Move limit | Match the solution's move count. Early rounds give one extra move. A collision costs a move. |
| Daily puzzle | The local calendar date selects the board. The first clear gives 35 bonus coins. |
| Endless | Play consecutive seeded boards. Difficulty rises to stage 200. Further rounds use new seeds at that difficulty. |

Clear all six faces to win. Earn one star for the win, one for keeping all hearts and one for using no hints or cutters. A continue limits the win to one star. One continue per run costs 25 earned coins and restores hearts. It adds 45 seconds in Time trial or three moves in Move limit. Hints, retries and restarts are free.

Use **Rewards** for the collection, monthly pass, weekly race and leagues. The race uses a personal target. Use **Shop** to select from five cube finishes and four landscapes, including the starter choices. **Settings** controls the light or dark theme, grid, color-blind palette, motion, sound effects, music, haptics and camera sensitivity.

Each mode has one local save. When an unfinished run has moves or elapsed time, the game asks before replacing it with another board in that mode. A camera change alone does not trigger this prompt. The game saves after turns, camera changes, settings changes and backgrounding. The timer also saves every five seconds. A forced termination can lose time since the last write.

Two versioned JSON files alternate in the app's private application support directory under `Flitfold/`. The game replays the saved actions and keeps the previous valid file for recovery. Android backup is disabled. The iOS save directory is excluded from backup. Removing the app can erase progress. There is no account, backend, tracking, ad service, payment flow or cloud sync.

## Set up the source

1. Install the [Flutter SDK](https://docs.flutter.dev/install). The tested versions are Flutter 3.47.4 and Dart 3.13.3. Use the included dependency lockfile.
2. For Android, install Android Studio, Android SDK 36 and a Gradle-compatible JDK. Java and Kotlin target version 17.
3. For iOS, use macOS, Xcode and an iOS simulator runtime. The app targets iOS 15 or later. The project uses Swift Package Manager.
4. Run the setup checks below. The first build can require network access for build tools and dependencies. Gameplay works offline.
5. Run `flutter run`. If several devices are available, use `flutter run -d DEVICE_ID` with the ID from `flutter devices`.

```sh
flutter doctor -v
flutter pub get
flutter devices
```

## Build Android

```sh
flutter build apk --release -t lib/main.dart
flutter build appbundle --release -t lib/main.dart
```

The APK is at `build/app/outputs/flutter-apk/app-release.apk`. The bundle is at `build/app/outputs/bundle/release/app-release.aab`.

For distribution, configure an upload keystore using the [Flutter Android signing guide](https://docs.flutter.dev/deployment/android#sign-the-app). Put `storeFile` (absolute path), `storePassword`, `keyAlias` and `keyPassword` in the ignored `android/key.properties` file. Keep keys and passwords out of the source archive. Without that file, Gradle uses the debug signing key for local testing.

## Build iOS

```sh
flutter build ios --simulator --debug -t lib/main.dart
flutter build ios --profile --no-codesign -t lib/main.dart
```

The simulator bundle is `build/ios/iphonesimulator/Runner.app`. The unsigned device check produces `build/ios/iphoneos/Runner.app`.

For a signed build, open `ios/Runner.xcworkspace` in Xcode. Check the Runner target's bundle ID, team and provisioning under **Signing & Capabilities**. Run on the connected device from Xcode or use `flutter run -d DEVICE_ID`. To create an archive with configured signing, run `flutter build ipa --release`. See [Flutter iOS deployment](https://docs.flutter.dev/deployment/ios).

## Verification

```sh
flutter analyze
flutter test --reporter expanded
dart tool/verify.dart 2500 --shuffle
```

For a faster campaign-only check, run `dart tool/verify.dart`. Add `--detail` for level metrics or `--compare` to compare both layout versions. To capture UI images, run `flutter test --dart-define=CAPTURE=true test/app_test.dart`. Images go to `build/screens/`.

| Check | Result |
| --- | --- |
| Static analysis and Flutter tests | No analyzer issues. 47 tests passed, including first launch, practice, all 16,114 campaign arrowheads, upgrades, recovery, controls, timers, rewards and the final level. |
| Solver | 200 unique campaign layouts and 2,500 boards in each extra mode passed. Another 10,600 shuffled solutions cleared without cuts or lost hearts. |
| Android | API 36 emulator in airplane mode. A fresh install showed the guide and practice led to the hard board. A separate upgrade preserved seven arrows and three hearts from 1.0. After restarting on the 45-arrow board, an automated touch test stopped the app mid-game, resumed from the saved angle and earned three stars in 45 moves. The APK has no internet permission. |
| iOS | The extracted simulator bundle launched and showed the saved Level 3 and 78 coins. Two native tests confirmed decoding of all nine audio files and backup exclusion. The unsigned ARM64 device build compiled. |
| Layout | Phone and tablet sizes, portrait, landscape, safe insets, larger text, all cube finishes and a two-face preview at 3× zoom passed. The game caps effective text scale at 1.25×. |

Run native tests from Xcode with **Product → Test** on the Runner scheme. For a command-line run, replace `SIMULATOR_ID` with an ID from `xcrun simctl list devices available` after building the simulator target.

```sh
xcodebuild test -workspace ios/Runner.xcworkspace -scheme Runner \
  -configuration Debug -destination 'platform=iOS Simulator,id=SIMULATOR_ID' \
  -only-testing:RunnerTests
```

### Frame timing

Run the separate rotation test on a physical device with `flutter run --profile -t tool/benchmark.dart`. Add `--dart-define=SKIN=3` for the translucent finish. The test rotates level 200 for 10 seconds. It reports average FPS and the 95th percentile of build and raster time. It does not touch player saves. Use `flutter run -t lib/main.dart` to return to the game.

The renderer reuses the current position's vector drawing commands. Lighting and camera angles update independently. A move or a change of finish invalidates the cache.

Level 200 has 103 arrows. These measurements use a 1080 × 2400 Android emulator with host GPU acceleration. Each row shows two repeat runs of the release benchmark.

| Finish | Average FPS | Build p95 | Raster p95 |
| --- | ---: | ---: | ---: |
| Standard | 59.8 / 59.5 | 0.46 / 0.58 ms | 19.51 / 20.11 ms |
| Translucent | 59.9 / 59.9 | 0.56 / 0.57 ms | 18.50 / 18.14 ms |

Earlier translucent runs ranged from 38.3 to 53.6 FPS while other simulator or host activity varied. A trial that removed shadows on the far side did not give a repeatable gain. The original finish ships. Even on the faster runs, the 95th-percentile raster times exceeded the 16.67 ms frame budget. These figures cannot establish sustained 60 FPS on a phone. Physical touch accuracy, frame pacing, battery use, heat, haptics and speaker quality remain unverified. No store upload or review submission was made.

## Project files

| Path | Purpose |
| --- | --- |
| `lib/game.dart`, `lib/levels.dart` | Plain Dart surface geometry, rules, generator, solver and hints. |
| `lib/save.dart` | Options, reward logic, mode slots, event replay and atomic saves. |
| `lib/board.dart`, `lib/motion.dart`, `lib/art.dart` | Orthographic camera, touch picking, cube materials, animations and scenery. |
| `lib/main.dart`, `lib/welcome.dart`, `lib/play.dart`, `lib/ui.dart`, `lib/audio.dart` | Navigation, first launch, play screen, controls, lifecycle and device feedback. |
| `test/`, `tool/`, `assets/` | Regression tests, verification tools, authored audio and local fonts. |

Practice uses a hand-authored board. A mode and number select the seed and difficulty of every main puzzle. The generator grows paths backward from available exits. It accepts a board only after a solver replay. A parked arrow has an open corner exit. Waiting can cycle the patrol without spending a move. The solver uses these properties to find a safe sequence without exploring every permutation. Its move count gives a playable target. A shorter solution can exist.

The game draws the scenes, arrow paths and launcher art with code. Run `dart tool/sound.dart` to regenerate the original PCM audio and `flutter test tool/icons.dart` to regenerate the platform art. Lilita One and Nunito ship with their [Lilita One](assets/fonts/LilitaOne-OFL.txt) and [Nunito](assets/fonts/Nunito-OFL.txt) Open Font Licenses. Flutter supplies the Material icons.
