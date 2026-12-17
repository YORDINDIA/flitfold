# Flitfold 1.1 • First game and difficulty report

**Tap Play level 1 to start with 45 arrows.** Six arrows can leave immediately. The first view shows three of them. Without cutters, the eight arrows on the front face must leave in one specific order.

<p>
<img src="welcome.png" alt="How to play with a marked open path and a blocked path" width="31%">
<img src="level-1.png" alt="The 45-arrow opening with three hearts" width="31%">
<img src="level-200.png" alt="Level 200 with one heart and 103 arrows" width="31%">
</p>

## 1. Level design

| Level 1 | Version 1.0 | Version 1.1 |
| --- | ---: | ---: |
| Grid per face | 4 × 4 | 7 × 7 |
| Arrows | 9 | 45 |
| Cells covered | 43 of 96 (44.8%) | 234 of 294 (79.6%) |
| Bends | 18 | 106 |
| Clear starting arrows | 7 of 9 (77.8%) | 6 of 45 (13.3%) |
| Dependency layers | 2 | 8 |

One layer is the set of arrows that can launch at the same time. Remove that set, then count the next set until the board is clear. The comparison omits the moving guard from this measure. The full solver includes it.

The generator gives priority to paths that depend on earlier removals. It restricts extra heads that would bypass a long sequence. It shuffles arrow IDs before assigning colors and gems. Before that change, arrow 0 was a safe opening on all 200 boards. Now it is safe on 20.

| Group | Mean arrows | Mean bends | Mean layers | Mean clear tips over first 10 moves | Mean solver moves |
| --- | ---: | ---: | ---: | ---: | ---: |
| Old 1–20 | 18.75 | 25.25 | 3.15 | 57.79% | 17.75 |
| New 1–20 | 43.65 | 112.30 | 7.30 | 17.06% | 41.90 |
| Old 181–200 | 78.55 | 263.50 | 11.05 | 16.42% | 70.65 |
| New 181–200 | 97.70 | 282.05 | 15.05 | 8.23% | 91.20 |

The [level-by-level data](levels.csv) compares every campaign level with its previous version. All 200 have more arrows and more solver launches. The share of clear starting tips fell on every board. Some arrows have multiple heads. The raw number of safe tips fell on 181 levels, stayed the same on 10 and rose on nine. Dependency depth increased on 188, stayed the same on three and fell on nine. Occupied area increased on 198. The opening percentage averages up to ten solver launches.

The opening chapter ranges from 41 to 52 arrows. Cube size increases at levels 37, 87 and 141. The largest cube still has 10 × 10 faces. The largest prism face grew from 11 × 9 to 11 × 10. The final chapter has more bends in total with fewer bends per arrow. Level 200 has 103 arrows, 115 heads, 20 layers and one heart.

| First round | Arrows in 1.0 | Arrows in 1.1 | Clear tips in 1.1 | Limit in 1.1 |
| --- | ---: | ---: | ---: | --- |
| Time trial | 19 | 44 | 6 of 46 | 191 seconds |
| Move limit | 22 | 44 | 8 of 46 | 45 moves |
| Endless | 15 | 41 | 6 of 41 | Three hearts |

The daily board uses the local date. Its arrow count varies.

## 2. First launch

The [guide](welcome.png) uses the actual practice paths. The check marks an escape. The cross shows where an arrow meets its blocker. The player can read the diagram without sound or color cues.

1. **Play level 1** starts the hard board with three hearts. No extra lesson appears.
2. **Practice** teaches tap, hold and rotate on the separate nine-arrow cube. Finish or skip on first launch to start Level 1. Exit early through Pause to return home.
3. **Home** skips the guide. **Settings → How to play** opens it again. Practice from Settings returns to Settings and preserves the current board.

The controls stay in the safe area. On short screens, only the instructions scroll. An unavailable-storage warning has its own space. The short portrait header increased the visible cube width from about 152 to 194 logical pixels in the 320 × 568 large-text test. A hold keeps the selected arrow in place as the route strip appears.

[Clear preview](preview.png) · [Blocked preview](blocked.png) · [Home](home.png)

## 3. Research and review decisions

Six agents worked on research, generation, solver checks, first launch, save compatibility and screen tests. The integration review changed the color order, moved the blocked marker off the clear arrow, fixed clipped actions and required a continuous hold in practice.

- [Apple's onboarding guidance](https://developer.apple.com/design/human-interface-guidelines/onboarding) recommends short, optional instruction with a safe way to learn. [Andersen and colleagues](https://grail.cs.washington.edu/wp-content/uploads/2015/08/andersen2012tio.pdf) found that tutorial benefits vary with game complexity. Practice remains optional. The game explains each new obstacle when it first appears.
- [Pelánek's puzzle study](https://arxiv.org/abs/1403.7373) examines both individual steps and dependencies. [Kristensen and Burelli](https://arxiv.org/abs/2401.17436) evaluated simulation alongside player data. The counts here measure the board. Human completion rates and perceived difficulty remain unmeasured.
- [Android's touch guidance](https://developer.android.com/guide/topics/ui/accessibility/apps) and [Apple's button guidance](https://developer.apple.com/design/human-interface-guidelines/buttons) informed the controls. The two guide actions are at least 51 logical pixels high. Dense paths on the cube are smaller. Players can tap the full path or pinch to enlarge it.
- [W3C's pointer cancellation guidance](https://www.w3.org/WAI/WCAG22/Understanding/pointer-cancellation.html) informed the release behavior. A 340 ms hold previews a route. Moving 14 logical pixels cancels. For smaller movements, releasing off the target cancels after a two-pixel tolerance for finger movement. A cancelled hold cannot authorize a later tap.

## 4. Verification

| Work area | Result |
| --- | --- |
| Solver | Verified 200 distinct campaign layouts and 2,500 boards in each of four other modes. Completed 10,600 additional shuffled solutions. |
| Opening choices | The regression suite visited all 5,764 positions reachable by clear launches before moves 1–10, without cutters. The highest share of clear heads was 8 of 36. An independent check combined the six faces' legal states and found no deadlock among 1,267,200 such Level 1 configurations. |
| Input | All 16,114 campaign head centers could be selected in a 320 × 280 viewport with the face turned toward the camera. Each initial view had 2–6 available exits. The Level 1 tests also tap visible path cells with small offsets. |
| Layout and navigation | Seven screen sizes, portrait, landscape, display insets, practice exit and restart, guide replay, reduced motion and storage warnings were checked. The large-text run requested 1.5×. The game caps the effective scale at 1.25×. |
| Saves | A separate comparison restored 300 profiles from 1.0 across 7,087 actions. A further 1,000 old recipes matched the original generator. Regression fixtures keep both layout versions under test. |

The two local save files alternate. Each new save records the layout version of every run. An existing run keeps its original puzzle even if it only has a saved camera angle. Resume shows the old campaign as **Classic**. Restart warns before it replaces that layout. Practice has no save slot and cannot spend items or grant rewards.

## 5. Repeat the checks

Run these commands from the project root after setup. The extended verification took 261 seconds on the development Mac.

```sh
flutter analyze
flutter test --reporter expanded
dart tool/verify.dart --compare
dart tool/verify.dart 2500 --shuffle --compare
```

See [builds and device tests](../README.md#verification) for platform results and limits. The 300-profile migration sweep and independent face analysis were one-time audits. The source tests include the saved fixtures, opening checks and complete campaign verification.
