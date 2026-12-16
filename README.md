# Lockpaw: Treasure Puzzle

iOS puzzle game (iPhone only): turn the rings of antique locks until every notch points up, the lock clicks open, and the treasure inside goes to the raccoon's curiosity museum.

## Layout
- `LockpawCore/` — pure Swift package with all game rules, no UI. `swift test` runs on macOS (and Linux).
  - `LockSpec`, `LockPuzzle` — rings, click positions, drive links (belt +1 / gear −1), rust, moves, stars.
  - `Solver` — BFS from the open state: exact fewest-moves for any state, and the stethoscope hint.
  - `Generator`, `LevelCurve` — seeded levels (same level = same lock everywhere), always solvable, exact par.
  - `World`, `PlayerProgress` — 5 locations × 9 treasures (one every 3 levels), coins, boosters, save data.
- `Lockpaw/` — SwiftUI app (XcodeGen `project.yml`). The lock and UI are **temporary placeholders** until the Gemini art arrives (`/mnt/project-files/locks/lockpaw-gemini-prompts.md` in the project files).

## Rules of the lock
- Position 0 = notch straight up; the lock opens when every ring is at 0.
- One gesture on one ring = one move, any number of clicks.
- A link turns another ring too (same or opposite direction); links don't cascade and don't run backwards.
- A rusted ring can't be turned by hand but still follows links; the oil booster removes rust.

## Build
CI (`.github/workflows/ios.yml`) runs the core tests and an unsigned simulator build on every push.
Locally: `cd Lockpaw && xcodegen generate && open Lockpaw.xcodeproj`.
