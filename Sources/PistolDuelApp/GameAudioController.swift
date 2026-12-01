import AVFoundation
import Combine
import OSLog
import UIKit

@MainActor
final class GameAudioController: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var musicVolume: Double {
        didSet {
            let value = Self.clampedVolume(musicVolume)
            if value != musicVolume { musicVolume = value }
            UserDefaults.standard.set(value, forKey: Self.musicVolumeKey)
            musicPlayer?.volume = Float(value)
            menuMusicPlayer?.volume = Float(value)
        }
    }

    @Published var effectsVolume: Double {
        didSet {
            let value = Self.clampedVolume(effectsVolume)
            if value != effectsVolume { effectsVolume = value }
            UserDefaults.standard.set(value, forKey: Self.effectsVolumeKey)
        }
    }

    @Published var vibrationEnabled: Bool {
        didSet {
            UserDefaults.standard.set(vibrationEnabled, forKey: Self.vibrationEnabledKey)
        }
    }

    private static let musicVolumeKey = "game.musicVolume"
    private static let effectsVolumeKey = "game.effectsVolume"
    private static let vibrationEnabledKey = "game.vibrationEnabled"
    private static let minimumImpact = 38.0
    private static let impactCooldown = 0.18
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "PistolDuel", category: "GameAudio")

    private var didConfigureAudioSession = false
    private var musicPlayer: AVAudioPlayer?
    private var menuMusicPlayer: AVAudioPlayer?
    private var effectPlayers: [AVAudioPlayer] = []
    private let shotHaptic = UIImpactFeedbackGenerator(style: .light)
    private var lastPlayerBounceAt = -Double.infinity
    private var lastBotBounceAt = -Double.infinity
    private var lastGunCollisionAt = -Double.infinity

    override init() {
        musicVolume = Self.savedVolume(forKey: Self.musicVolumeKey)
        effectsVolume = Self.savedVolume(forKey: Self.effectsVolumeKey)
        vibrationEnabled = UserDefaults.standard.object(forKey: Self.vibrationEnabledKey) as? Bool ?? true
        super.init()
    }

    func playStartupIdent() {
        playEffect(named: "StartupIdent", impact: 320)
    }

    func startMenuMusic() {
        guard prepareAudioSession() else { return }
        if let menuMusicPlayer {
            menuMusicPlayer.volume = Float(musicVolume)
            guard menuMusicPlayer.isPlaying || menuMusicPlayer.play() else {
                logger.error("Failed to start menu music playback.")
                return
            }
            return
        }

        guard let player = makePlayer(named: "MenuTheme") else { return }
        player.numberOfLoops = -1
        player.volume = 0
        player.prepareToPlay()
        guard player.play() else {
            logger.error("Failed to start menu music playback.")
            return
        }
        player.setVolume(Float(musicVolume), fadeDuration: 1.0)
        menuMusicPlayer = player
    }

    func stopMenuMusic() {
        menuMusicPlayer?.stop()
        menuMusicPlayer = nil
    }

    func startGameplayMusic() {
        guard prepareAudioSession() else { return }
        stopMenuMusic()
        resetImpactCooldowns()

        if let musicPlayer {
            musicPlayer.stop()
            musicPlayer.currentTime = 0
            musicPlayer.volume = Float(musicVolume)
            guard musicPlayer.play() else {
                logger.error("Failed to start gameplay music playback.")
                return
            }
            return
        }

        guard let player = makePlayer(named: "DuelTheme") else { return }
        player.numberOfLoops = -1
        player.volume = Float(musicVolume)
        player.prepareToPlay()
        guard player.play() else {
            logger.error("Failed to start gameplay music playback.")
            return
        }
        musicPlayer = player
    }

    func pauseGameplayAudio() {
        musicPlayer?.pause()
        stopEffects()
    }

    func resumeGameplayMusic() {
        guard prepareAudioSession() else { return }
        if musicPlayer == nil {
            startGameplayMusic()
        } else {
            guard musicPlayer?.play() == true else {
                logger.error("Failed to resume gameplay music playback.")
                return
            }
        }
    }

    func stopGameplayMusic() {
        musicPlayer?.stop()
        musicPlayer = nil
        stopEffects()
    }

    func playShot() {
        playEffect(named: "PistolShot")
    }

    func playShotHaptic() {
        guard vibrationEnabled else { return }
        shotHaptic.prepare()
        shotHaptic.impactOccurred(intensity: 0.7)
    }

    func playPhysicsEvent(_ event: DuelPhysicsEvent, at time: TimeInterval) {
        switch event {
        case .hit:
            playEffect(named: "Explosion", impact: 310)
        case .bulletBoundaryImpact:
            playEffect(named: "Explosion", impact: 210)
        case .wallBounce(let side, let impulse):
            guard impulse >= Self.minimumImpact else { return }
            let lastPlayback = side == .player ? lastPlayerBounceAt : lastBotBounceAt
            guard time - lastPlayback >= Self.impactCooldown else { return }
            if side == .player {
                lastPlayerBounceAt = time
            } else {
                lastBotBounceAt = time
            }
            playEffect(named: "WallRicochet", impact: impulse)
        case .gunCollision(let impulse):
            guard impulse >= Self.minimumImpact,
                  time - lastGunCollisionAt >= Self.impactCooldown else { return }
            lastGunCollisionAt = time
            playEffect(named: "PistolClank", impact: impulse)
        }
    }

    private func playEffect(named name: String, impact: Double = 260) {
        guard effectsVolume > 0 else { return }
        guard prepareAudioSession() else { return }
        guard let player = makePlayer(named: name) else { return }
        let impactScale = min(1, max(0.28, impact / 320))
        player.volume = Float(effectsVolume * impactScale)
        player.prepareToPlay()
        player.delegate = self
        guard player.play() else {
            logger.error("Failed to play sound effect \(name, privacy: .public).")
            return
        }
        effectPlayers.append(player)
    }

    private func makePlayer(named name: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else {
            logger.error("Audio resource \(name, privacy: .public).wav is missing from the app bundle.")
            return nil
        }
        do {
            return try AVAudioPlayer(contentsOf: url)
        } catch {
            logger.error("Could not load audio resource \(name, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private func prepareAudioSession() -> Bool {
        let session = AVAudioSession.sharedInstance()
        do {
            if !didConfigureAudioSession {
                try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
                didConfigureAudioSession = true
            }
            try session.setActive(true)
            return true
        } catch {
            logger.error("Could not activate the game audio session: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    private func resetImpactCooldowns() {
        lastPlayerBounceAt = -Double.infinity
        lastBotBounceAt = -Double.infinity
        lastGunCollisionAt = -Double.infinity
    }

    private func stopEffects() {
        let players = effectPlayers
        effectPlayers.removeAll()
        players.forEach { $0.stop() }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        effectPlayers.removeAll { $0 === player }
    }

    private static func savedVolume(forKey key: String) -> Double {
        guard UserDefaults.standard.object(forKey: key) != nil else { return 1 }
        return clampedVolume(UserDefaults.standard.double(forKey: key))
    }

    private static func clampedVolume(_ value: Double) -> Double {
        min(1, max(0, value.isFinite ? value : 1))
    }
}
