# Flitfold • feature checklist

Research date 17 December 2026. Flitfold uses original levels, rules for special pieces, art and sound. The sources describe released builds, player reports and announced features. A check marks a feature or offline equivalent implemented in Flitfold. See [verification](README.md#verification) for test coverage.

## 1. Board and controls

The [Google Play listing and reviews](https://play.google.com/store/apps/details?id=jp.co.goodroid.hyper.puzzle.arrows3dcubepuzzle&hl=en_IN) and the [App Store reviews](https://apps.apple.com/us/app/cubeaway-3dpuzzle/id6760325543?see-all=reviews) describe the goal, controls, difficulty and common errors.

- [x] Rotate a six-sided solid. Tap any part of an arrow to follow its head. Clear every arrow. **Improvement** — only visible faces accept input. The first drag or second touch cancels a tap.
- [x] Find an order that opens other paths. **Improvement** — marked arrows can launch in a chain. Undo can reverse the whole turn.
- [x] A blocked arrow bounces and costs a heart. Retry the same board or spend coins to continue once. **Improvement** — a red × marks the last blocked head. The [guide](https://tipsandtricksfor.com/cubeaway-tips-and-tricks-guide/amp/) reports a version that forgave repeated hits. Flitfold charges one heart for each blocked launch, as requested.
- [x] Pinch to zoom. **Improvement** — fixed up direction, view reset, sensitivity, grid, hold to inspect, slide to cancel, a route overview and separate controls outside the board.
- [x] Play untimed stages with difficulty labels and a one-heart challenge at levels 100 and 200. **Improvement** — 200 unique campaign stages start with 45 arrows on a 7 × 7 grid per face. Optional modes cover timed, limited-move, daily and endless play.

### First launch in 1.1

- [x] **Added** — [a visual guide](docs/welcome.png) shows a safe arrow, an obstacle, the goal, the heart cost and the controls. See it again from Settings → How to play.
- [x] **Added** — start [Level 1](docs/level-1.png) in one tap or learn on a separate practice cube. A cancelled hold cannot advance practice.
- [x] **Improved** — every campaign board has more arrows and a smaller share of clear starting tips. See the [comparison](docs/UPDATE.md) and [data for each level](docs/levels.csv). Saved games retain their layouts until restart or completion.

## 2. Special pieces

The [play guide](https://tipsandtricksfor.com/cubeaway-tips-and-tricks-guide/amp/) and [review summary](https://pup10.com/review/cubeaway/) describe these variants. A [Google Play review](https://play.google.com/store/apps/details?id=jp.co.goodroid.hyper.puzzle.arrows3dcubepuzzle) also describes moving blockers. Details vary between versions. These are Flitfold's rules.

- [x] Double-ended and forked arrows. Choose one of two or three exits by tapping near a head.
- [x] Yellow edges lead to the adjacent face. A blue turn marker redirects a route. **Improvement** — show the actual continuation in the preview.
- [x] Red stops park an arrow. A second launch releases it. **Improvement** — use a ring on the board and explain the extra move.
- [x] Moving snake. **Improvement** — it advances one position per successful turn. A free step lets the player wait. It stays still while the player examines a path.
- [x] Alternate shapes and a see-through view. **Improvement** — include rectangular prisms and an optional translucent finish. The far side cannot receive a tap.

## 3. Progress and rewards

The [developer's version history](https://apps.apple.com/us/app/cubeaway-3dpuzzle/id6760325543) lists streaks, a race, a collection, monthly rewards, leagues, a store and an upcoming save feature. The [move-count report](https://pup10.com/review/cubeaway/) describes an earlier variant.

- [x] Earn coins and boosters. Request hints and continue after a loss. **Improvement** — no hint pop-ups. Basic hints and restarts are free.
- [x] Earn rewards for consecutive wins. Collect items from boards and reach checkpoints. Advance on a monthly track.
- [x] Collect trophies, move up leagues and take part in a race. **Offline adaptation** — local targets and personal records replace network opponents.
- [x] Spend earned coins in a shop. **Offline adaptation** — no ads, purchases, tracking, sign-in, server, paid pass or limit on retries. Rewards come from play.
- [x] **Added** — unlockable finishes and scenery, day and night palettes, motion control, color-blind palette, independent sound, music and haptics.

The research covers public gameplay reports. It does not establish every private experiment, exact booster rule, price, language pack or seasonal schedule. This project supplies original equivalents for the documented play features and an English interface.
