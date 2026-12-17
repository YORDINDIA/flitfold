# Flitfold • technical plan

1. **Platform.** Use Flutter and Dart for one Android and iOS application. A [CustomPainter](https://api.flutter.dev/flutter/rendering/CustomPainter-class.html) projects a solid in 3D with an orthographic camera. The same projected geometry drives drawing and touch selection. The six flat faces need no general-purpose scene engine. Cache static scenery. Schedule board frames only during interaction and animation.
2. **Rules.** Keep coordinates, paths, actions, game state, level generation, solving and save data in plain Dart. The UI sends actions to the rules and animates the returned paths. Use a deterministic seed and a versioned save. Write a local file on changes and when the app leaves the foreground. Keep a previous save for recovery.
3. **Layout.** Put the rules in `lib/game.dart`, generation and solver in `lib/levels.dart`, and progress in `lib/save.dart`. Keep the camera and renderer in `lib/board.dart`, the first-launch guide in `lib/welcome.dart`, navigation in `lib/main.dart` and audio in `lib/audio.dart`. Bundle art, fonts and sound locally. Use `test/` for regression tests and `tool/` for verification and asset generation.
4. **Level format.** A campaign number or a date and seed select the dimensions, difficulty and modifiers. Each arrow has a stable ID, a path of surface cells and one or more exits. A level also holds marked seams, turn pads, stops and optional patrol cells. Keep topology independent of camera orientation. Run the solver on each board. Replay its actions with the same rules that process player input.
5. **Verification order.** Run a playable small board first. Verify the 200-level generator and solver next. Test navigation, saves, modes and input before the final graphics and audio pass. Finish with the full test suite, Android and iOS builds, emulator and simulator checks where available, and build instructions. Record physical-device gaps explicitly.

## Screen design

Show the illustrated guide to a new player. Compute its check and cross from the practice board's actual paths. Keep the two actions in the safe area while the instructions scroll on small screens. Save the first-visit flag only after the player chooses an action. Keep practice out of the five saved games.

Use a mountain lake at sunrise. The cube floats above the water. Gold marks the primary action. Dark ink keeps the outlines and type visible against the sky.

| Color | Use |
| --- | --- |
| Sky `#2864CC` | Upper sky |
| Mist `#A9E6FF` | Lower sky |
| Cream `#FFEFCE` | Horizon |
| Ink `#173564` | Text and edges |
| Snow `#FAFEFF` | Cube and controls |
| Sun `#FFCD40` | Primary action and rewards |
| Coral `#E94955` | Hearts |
| Red `#D22C47` | Blocked guide route |

Use [Lilita One](https://fonts.google.com/specimen/Lilita+One) for the wordmark, headings, primary actions and coins. Use [Nunito](https://fonts.google.com/specimen/Nunito) for instructions, secondary actions and other counters. Both fonts ship with the game.

```
Home                  Play                   Wide screen
coins        settings pause    level    view  level   |            |
       Flitfold         hearts   progress     hearts  |            | undo
                                              left    |            | hint
     floating cube         puzzle                     |   puzzle   | cut
                                              view    |            | retry
         Play            route / tip          pause   |            |
    four shortcuts     undo hint cut retry
```

Give the cube the center of the Home screen and put the mode list one tap from Home. Use a horizontal layout when the phone turns. Keep board actions within reach, outside the camera viewport. Pause timed play whenever the board is covered.

## Difficulty and saved games in 1.1

Use 7 × 7 faces from Level 1. Increase one dimension per axis at levels 37, 87 and 141. Use a rectangular prism on selected levels. Grow a new arrow behind an existing blocker when possible. Limit secondary heads that bypass an entire sequence. Shuffle the finished arrows with the same deterministic seed before assigning colors and gems. Verify legal orders again after the shuffle.

Save the layout version with each run. An old log depends on its original arrow IDs. Replay it on the old generator until the player completes the board or confirms a restart. The [verification report](docs/UPDATE.md) lists the checks for both versions.
