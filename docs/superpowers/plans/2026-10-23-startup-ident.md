# Lobachuha Startup Ident Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (or implement natively in the current session).

**Goal:** Show the approved Lobachuha Games logo at app startup, then reveal the existing game menu after a short original audio ident.

**Architecture:** Keep the static iOS launch screen unchanged and place a full-screen SwiftUI overlay above the existing `ContentView`. Animate the approved image with opacity and scale, play a bundled WAV through `GameAudioController`, fade the image to black, then remove the overlay.

**Tech Stack:** Swift, SwiftUI, AVFoundation, Xcode asset catalog.

**Spec:** User request in this conversation.

## Global Constraints

- Preserve the approved image composition and the exact `lobachuha` / `GAMES` lettering.
- Show the logo fading in while scaling from 0.82 to 1.0, hold for 1 second, fade to black, then reveal the existing menu.
- Use an original cinematic startup sound and respect the existing sound-effects volume setting.
- Keep the portrait iOS app and existing gameplay/menu behavior intact.
- Do not add or run tests unless requested.

## Review Focus

- The overlay must cover the full portrait display and not crop the approved logo.
- The menu must only become interactive after the final black transition.
- The ident audio must load from the app bundle and obey the sound-effects volume setting.

---

### Task 1: Add and wire the startup ident

**Files:**
- Create: `Assets.xcassets/LobachuhaSplash.imageset/Contents.json`
- Create: `Assets.xcassets/LobachuhaSplash.imageset/LobachuhaSplash.png`
- Create: `Sources/PistolDuelApp/StartupIntroView.swift`
- Modify: `Sources/PistolDuelApp/ContentView.swift`
- Modify: `Sources/PistolDuelApp/GameAudioController.swift`
- Create: `Resources/Audio/StartupIdent.wav`
- Modify: `PistolDuel.xcodeproj/project.pbxproj`

- [x] Add the approved logo image to the asset catalog.
- [x] Add a full-screen startup overlay with a 2.5-second fade/scale-in, 1-second hold, 0.8-second fade-out, and a 0.25-second black pause before revealing the menu.
- [x] Create an original cinematic synthesized swell and bundle it as `StartupIdent.wav`.
- [x] Play the sound once at startup through the existing effects-volume path.
- [x] Build the iOS Simulator target with signing disabled; do not run tests.
