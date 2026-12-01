<div align="center">

# 🎯 Рикошет · Ricochet

**A quick-fire iPhone duel where every shot sets things in motion.**

Built with SwiftUI and SpriteKit · iOS 17+ · Play offline

</div>

## 🔫 The duel

Two pistols drift and spin around the arena. Tap to fire, watch the recoil change your movement, and line up your next shot while your opponent does the same. Land the first hit to take the round; win two rounds to claim the match.

## ✨ Features

- 🎮 **One-touch action** — tap the arena to shoot.
- 💥 **Physics-driven duels** — recoil, momentum, and wall ricochets keep each round moving.
- 🤖 **Single-player matches** — face a bot in a best-of-three duel.
- 🎵 **Original game audio** — music and sound effects bring the arena to life.
- 📱 **Made for iPhone** — a portrait arcade game that works offline.

> The in-game interface is currently in Russian.

## 🚀 Run the game

1. Open `PistolDuel.xcodeproj` in Xcode.
2. Select the **PistolDuel** scheme and an iPhone simulator or connected iPhone.
3. Build and run the app with **⌘R**.

The app targets **iOS 17 or later**. To run it on a physical device, configure signing with your own Apple Developer team and bundle identifier in Xcode.

## 🧪 Check the game rules

The match and physics logic live in a separate Swift package. Run its checks from the project directory:

```sh
swift run PistolDuelCoreChecks
```

## 🗂️ Project structure

```text
Sources/PistolDuelApp/   SwiftUI interface, SpriteKit scene, and audio
Sources/PistolDuelCore/  Match rules, physics, and game clock
Resources/Audio/         Music and sound effects
Assets.xcassets/         Game artwork and app icon
Scripts/CoreChecks/      Executable checks for core game logic
AppStore/                Draft App Store metadata
```

## 🔒 Privacy

Ricochet is designed to work offline without an account, advertising, analytics, or data collection. See `PrivacyInfo.xcprivacy` for the app's privacy manifest.
