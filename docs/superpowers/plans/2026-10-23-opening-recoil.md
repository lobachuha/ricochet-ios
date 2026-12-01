# Smaller Pistols and Opening Recoil Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Reduce the pistols to 1.26x their original art size, prevent an immediate player shot at round start, and give each side's first shot a stronger kick.

**Architecture:** Keep the existing SwiftUI/SpriteKit split and shared deterministic physics core. Store first-shot state in each round's physics simulation, and gate player input using the existing pausable game clock.

**Tech Stack:** Swift, SwiftUI, SpriteKit, Swift Package Manager, `PistolDuelCoreChecks`.

**Spec:** `docs/superpowers/specs/2026-10-23-opening-recoil-design.md`

## Global Constraints

- Shared pistol scale is `1.26` (10% below the current `1.4`).
- Player opening fire delay is `0.45` game-clock seconds per round.
- Each duelist's first shot uses `1.5x` the current recoil impulse; later shots use the existing `336` impulse.
- Keep bullet speed, gravity, scoring, and bot shot timing unchanged.
- Pause time does not count toward the opening fire delay.

## Review Focus

- A new round must reset each side's boosted first shot and the player fire delay; test fresh simulation recoil and `PlayerOpeningFireGate.reset()`.
- Pausing during the opening delay must preserve the remaining game-clock delay; test `PlayerOpeningFireGate` with `PausableGameClock`.
- Firing at the exact 0.45-second boundary must be allowed, while firing just before it is blocked; test both sides of the threshold.
- First-shot recoil must be 1.5x for both player and bot, while subsequent recoil remains 336; test both sides and second shots.
- Sprite and collider dimensions must follow the same 1.26 scale; check the shared scale in core tests and the scene's scale-derived sprite/effect construction in review.

---

### Task 1: Shared scale, first-shot recoil, and opening-fire timing

**Files:**
- Modify: `Sources/PistolDuelCore/DuelPhysics.swift`
- Modify: `Sources/PistolDuelCore/GameMatch.swift`
- Test: `Scripts/CoreChecks/main.swift`

**Interfaces:**
- Add `DuelPhysicsTuning.openingShotRecoilMultiplier = 1.5`.
- Add `GameTuning.playerOpeningFireDelay = 0.45` and `GameTuning.playerCanFire(roundElapsed:)`.
- `DuelPhysicsSimulation.fire(from:)` boosts the first shot by each side only; later shots keep the base impulse.

- [x] **Step 1: Write failing core checks** for the 1.26 shared scale, both sides receiving a 1.5x first-shot recoil, each side returning to base recoil on its second shot, and the fire predicate returning false at 0.449 seconds and true at 0.45 seconds.
- [x] **Step 2: Run `swift run PistolDuelCoreChecks`** and confirm it fails on the new expected behaviors.
- [x] **Step 3: Implement the shared tuning and per-side first-shot state** in `DuelPhysics.swift`; add the opening-fire delay and predicate in `GameMatch.swift`.
- [x] **Step 4: Update existing recoil calibration checks** to compare the normal 336 impulse against the prior 420 impulse without the opening-shot multiplier, then run `swift run PistolDuelCoreChecks` and confirm every check passes.

### Task 2: Gate player fire at the start of each round

**Files:**
- Modify: `Sources/PistolDuelCore/GameMatch.swift`
- Modify: `Sources/PistolDuelApp/DuelScene.swift`
- Test: `Scripts/CoreChecks/main.swift`

**Interfaces:**
- Add `PlayerOpeningFireGate.beginRound(at:)`, `reset()`, and `canFire(at:)` in `GameMatch.swift`; use the existing `GameTuning.playerCanFire(roundElapsed:)` predicate.
- Keep a `PlayerOpeningFireGate` in `DuelScene`; begin it on the first game-clock update and reset it from `startRound(number:)`.

- [x] **Step 1: Add failing checks** showing the gate denies fire before a round starts, denies fire at 0.449 seconds, allows it at 0.45 seconds, remains locked across a paused interval, and resets between rounds.
- [x] **Step 2: Run `swift run PistolDuelCoreChecks`** and confirm the new timing checks fail before implementation.
- [x] **Step 3: Implement the gate and apply it to `touchesEnded`** while leaving the bot's existing delayed firing unchanged; reset the gate for every round.
- [x] **Step 4: Run `swift run PistolDuelCoreChecks`** and build the iOS Simulator target with `xcodebuild -quiet -project PistolDuel.xcodeproj -scheme PistolDuel -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/xcode-derived CODE_SIGNING_ALLOWED=NO build`.
