import SpriteKit
import SwiftUI

struct ContentView: View {
    @StateObject private var session = GameSession()
    @StateObject private var audio = GameAudioController()
    @State private var gameScene = DuelScene(size: CGSize(width: 390, height: 844))
    @State private var isShowingSettings = false
    @State private var isShowingStartupIntro = true

    var body: some View {
        ZStack {
            if session.isInGame {
                gameView
            } else {
                titleScreen
            }

            if isShowingStartupIntro {
                StartupIntroView(
                    playIdent: audio.playStartupIdent,
                    onComplete: {
                        isShowingStartupIntro = false
                        audio.startMenuMusic()
                    }
                )
                .zIndex(1)
            }
        }
        .background(Color(red: 0.035, green: 0.055, blue: 0.10))
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .sheet(isPresented: $isShowingSettings) {
            settingsSheet
        }
    }

    private var titleScreen: some View {
        VStack(spacing: 0) {
            Spacer()
            HStack(spacing: 12) {
                gunMark(imageName: "BotPistol", color: Color(red: 0.04, green: 0.34, blue: 1.0), angle: -12, pointsLeft: false)
                gunMark(imageName: "PlayerPistol", color: Color(red: 1.0, green: 0.10, blue: 0.12), angle: 12, pointsLeft: true)
            }
            .padding(.bottom, 28)

            Text("РИКОШЕТ")
                .font(.system(size: 38, weight: .black, design: .rounded))
                .tracking(3)
                .foregroundStyle(.white)
            Text("ДУЭЛЬ НА ИНЕРЦИИ")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .tracking(3)
                .foregroundStyle(.white.opacity(0.55))
                .padding(.top, 8)

            Spacer()
            VStack(spacing: 12) {
                Button(action: beginMatch) {
                    Text("НАЧАТЬ ДУЭЛЬ")
                        .font(.system(size: 16, weight: .black, design: .rounded))
                        .tracking(1.5)
                        .foregroundStyle(Color(red: 0.04, green: 0.09, blue: 0.14))
                        .frame(maxWidth: .infinity)
                        .frame(height: 58)
                        .background(Color.cyan, in: Capsule())
                }
                Button {
                    isShowingSettings = true
                } label: {
                    Label("НАСТРОЙКИ", systemImage: "slider.horizontal.3")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .tracking(1)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(.white.opacity(0.055), in: Capsule())
                        .overlay(Capsule().stroke(.white.opacity(0.13), lineWidth: 1))
                }
            }
            .padding(.horizontal, 32)
            Text("Первым выиграй два раунда")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.55))
                .padding(.top, 14)
                .padding(.bottom, 42)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var gameView: some View {
        ZStack(alignment: .top) {
            SpriteView(scene: gameScene, options: [.ignoresSiblingOrder])
                .ignoresSafeArea()
                .accessibilityLabel("Игровая арена. Нажмите, чтобы выстрелить")

            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    scoreBar
                    Spacer(minLength: 0)
                    if session.canPause {
                        pauseButton
                    }
                }
                Text("РАУНД \(min(session.match.roundNumber, 3)) / 3")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(.white.opacity(0.56))
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.top, 14)

            if session.isPaused {
                pauseCard
            } else if session.isResolvingHit {
                EmptyView()
            } else {
                switch session.match.phase {
                case .betweenRounds:
                    EmptyView()
                case .finished(let winner):
                    resultCard(
                        title: winner == .player ? "ПОБЕДА!" : "ПОРАЖЕНИЕ",
                        subtitle: "ИТОГ  \(session.match.playerWins) : \(session.match.botWins)",
                        buttonTitle: "ИГРАТЬ СНОВА",
                        action: beginMatch
                    )
                case .ready, .active:
                    EmptyView()
                }
            }
        }
        .onAppear(perform: connectScene)
    }

    private var scoreBar: some View {
        HStack(spacing: 18) {
            scoreLabel(name: "ТЫ", score: session.match.playerWins, color: Color(red: 0.04, green: 0.34, blue: 1.0))
            Text("—")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.4))
            scoreLabel(name: "ВРАГ", score: session.match.botWins, color: Color(red: 1.0, green: 0.10, blue: 0.12))
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 13)
        .background(.black.opacity(0.38), in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.1), lineWidth: 1))
    }

    private var pauseButton: some View {
        Button(action: pauseMatch) {
            Image(systemName: "pause.fill")
                .font(.system(size: 16, weight: .black))
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(.black.opacity(0.38), in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.15), lineWidth: 1))
        }
        .accessibilityLabel("Пауза")
    }

    private func scoreLabel(name: String, score: Int, color: Color) -> some View {
        HStack(spacing: 8) {
            Text(name)
                .font(.system(size: 11, weight: .black, design: .rounded))
                .tracking(1)
                .foregroundStyle(color)
            Text("\(score)")
                .font(.system(size: 20, weight: .black, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(minWidth: 58)
    }

    private func resultCard(title: String, subtitle: String, buttonTitle: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 14) {
            Text(title)
                .font(.system(size: 27, weight: .black, design: .rounded))
                .tracking(1)
                .foregroundStyle(.white)
            Text(subtitle)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.65))
            panelButton(title: buttonTitle, primary: true, action: action)
                .padding(.top, 8)
        }
        .padding(26)
        .frame(maxWidth: 300)
        .background(Color(red: 0.08, green: 0.12, blue: 0.20), in: RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(.white.opacity(0.12), lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 30, y: 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.5))
    }

    private var pauseCard: some View {
        VStack(spacing: 13) {
            Text("ПАУЗА")
                .font(.system(size: 27, weight: .black, design: .rounded))
                .tracking(2)
                .foregroundStyle(.white)
            Text("Матч остановлен")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.58))
                .padding(.bottom, 4)
            panelButton(title: "ПРОДОЛЖИТЬ", primary: true, action: resumeMatch)
            panelButton(title: "НАЧАТЬ ЗАНОВО", primary: false, action: beginMatch)
            panelButton(title: "В ГЛАВНОЕ МЕНЮ", primary: false, action: returnToMenu)
        }
        .padding(24)
        .frame(maxWidth: 310)
        .background(Color(red: 0.08, green: 0.12, blue: 0.20), in: RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(.white.opacity(0.12), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 30, y: 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.56))
    }

    private func panelButton(title: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .black, design: .rounded))
                .tracking(1)
                .foregroundStyle(primary ? Color(red: 0.04, green: 0.09, blue: 0.14) : .white)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background {
                    if primary {
                        Capsule().fill(Color.cyan)
                    } else {
                        Capsule().fill(.white.opacity(0.055))
                    }
                }
                .overlay {
                    if !primary {
                        Capsule().stroke(.white.opacity(0.14), lineWidth: 1)
                    }
                }
        }
    }

    private var settingsSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 28) {
                volumeControl(title: "МУЗЫКА", icon: "music.note", value: $audio.musicVolume)
                volumeControl(title: "ЗВУКОВЫЕ ЭФФЕКТЫ", icon: "speaker.wave.2.fill", value: $audio.effectsVolume)
                Toggle(isOn: $audio.vibrationEnabled) {
                    Label("ВИБРАЦИЯ", systemImage: "iphone.radiowaves.left.and.right")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .tracking(1.1)
                        .foregroundStyle(.white.opacity(0.82))
                }
                .tint(.cyan)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 26)
            .padding(.top, 26)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(red: 0.035, green: 0.055, blue: 0.10))
            .navigationTitle("НАСТРОЙКИ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("ГОТОВО") { isShowingSettings = false }
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .tracking(1)
                        .foregroundStyle(.cyan)
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }

    private func volumeControl(title: String, icon: String, value: Binding<Double>) -> some View {
        VStack(spacing: 13) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.cyan)
                    .frame(width: 22)
                Text(title)
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(.white.opacity(0.82))
                Spacer()
                Text("\(Int(value.wrappedValue * 100))%")
                    .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
            }
            Slider(value: value, in: 0...1)
                .tint(.cyan)
                .accessibilityLabel(title == "МУЗЫКА" ? "Громкость музыки" : "Громкость звуковых эффектов")
        }
    }

    private func gunMark(imageName: String, color: Color, angle: Double, pointsLeft: Bool) -> some View {
        Image(imageName)
            .resizable()
            .scaledToFit()
            .frame(width: 68, height: 68)
            .scaleEffect(x: pointsLeft ? -1 : 1, y: 1)
            .rotationEffect(.degrees(angle))
            .frame(width: 70, height: 70)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(color.opacity(0.25), lineWidth: 1))
    }

    private func connectScene() {
        gameScene.onRoundResolved = { winner in
            session.recordHit(by: winner)
        }
        gameScene.onRoundAnimationCompleted = completeRoundAnimation
        gameScene.onShot = { side in
            audio.playShot()
            if side == .player {
                audio.playShotHaptic()
            }
        }
        gameScene.onPhysicsEvent = { event, time in
            audio.playPhysicsEvent(event, at: time)
        }
    }

    private func beginMatch() {
        connectScene()
        session.startMatch()
        gameScene.startRound(number: 1)
        audio.startGameplayMusic()
    }

    private func completeRoundAnimation() {
        session.completeRoundTransition()
        if case .active = session.match.phase {
            gameScene.startRound(number: session.match.roundNumber)
        } else {
            audio.stopGameplayMusic()
        }
    }

    private func pauseMatch() {
        session.pauseMatch()
        guard session.isPaused else { return }
        gameScene.pauseRound()
        audio.pauseGameplayAudio()
    }

    private func resumeMatch() {
        gameScene.resumeRound()
        session.resumeMatch()
        audio.resumeGameplayMusic()
    }

    private func returnToMenu() {
        gameScene.cancelRound()
        session.returnToMenu()
        audio.stopGameplayMusic()
        audio.startMenuMusic()
    }
}
