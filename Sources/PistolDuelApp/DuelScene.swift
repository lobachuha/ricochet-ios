import SpriteKit

final class DuelScene: SKScene {
    var onRoundResolved: ((Duelist) -> Void)?
    var onRoundAnimationCompleted: (() -> Void)?
    var onShot: ((Duelist) -> Void)?
    var onPhysicsEvent: ((DuelPhysicsEvent, TimeInterval) -> Void)?

    private let playerColor = SKColor(red: 0.04, green: 0.34, blue: 1.0, alpha: 1)
    private let botColor = SKColor(red: 1.0, green: 0.10, blue: 0.12, alpha: 1)
    private let physicsTuning = DuelPhysicsTuning()
    private var gameClock = PausableGameClock()
    private var playerGun: SKNode?
    private var botGun: SKNode?
    private var physicsSimulation: DuelPhysicsSimulation?
    private var bulletNodes: [UInt64: SKShapeNode] = [:]
    private var bulletTrailPositions: [UInt64: CGPoint] = [:]
    private var fragmentRoot: SKNode?
    private var active = false
    private var roundResolved = false
    private var isResolvingHit = false
    private var roundClockInitialized = false
    private var roundTransitionEndsAt: TimeInterval?
    private var lastFrameTime: TimeInterval = 0
    private var lastPlayerShotAt = -Double.infinity
    private var nextBotShotAt = 0.0

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = .zero
        backgroundColor = SKColor(red: 0.09, green: 0.13, blue: 0.20, alpha: 1)
        physicsWorld.gravity = .zero
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func didMove(to view: SKView) {
        configureBackdrop()
        configureBoundary()
        if active, !roundClockInitialized {
            physicsSimulation = DuelPhysicsSimulation(arena: physicsArena(), tuning: physicsTuning)
            syncSimulationNodes()
        } else if active, var simulation = physicsSimulation {
            simulation.resize(to: physicsArena())
            physicsSimulation = simulation
            syncSimulationNodes()
        }
    }

    override func didChangeSize(_ oldSize: CGSize) {
        configureBoundary()
        guard active, var simulation = physicsSimulation else { return }
        simulation.resize(to: physicsArena())
        physicsSimulation = simulation
        syncSimulationNodes()
    }

    func startRound(number: Int) {
        name = "round-\(number)"
        isPaused = false
        removeAllActions()
        removeAllChildren()
        physicsSimulation = nil
        bulletNodes.removeAll()
        bulletTrailPositions.removeAll()
        playerGun = nil
        botGun = nil
        fragmentRoot = nil
        configureBackdrop()
        configureBoundary()

        roundResolved = false
        isResolvingHit = false
        roundTransitionEndsAt = nil
        active = true
        gameClock.reset()
        roundClockInitialized = false
        lastFrameTime = 0
        lastPlayerShotAt = -Double.infinity
        physicsSimulation = DuelPhysicsSimulation(arena: physicsArena(), tuning: physicsTuning)

        let player = makeGun(side: .player)
        let bot = makeGun(side: .bot)
        addChild(player)
        addChild(bot)
        playerGun = player
        botGun = bot
        syncSimulationNodes()
    }

    func pauseRound() {
        guard (active || isResolvingHit), !isPaused else { return }
        gameClock.pause(at: ProcessInfo.processInfo.systemUptime)
        isPaused = true
    }

    func resumeRound() {
        guard (active || isResolvingHit), isPaused else { return }
        gameClock.resume(at: ProcessInfo.processInfo.systemUptime)
        isPaused = false
    }

    func cancelRound() {
        active = false
        isResolvingHit = false
        roundResolved = true
        roundTransitionEndsAt = nil
        isPaused = true
        removeAllActions()
        removeAllChildren()
        removeBullets()
        playerGun = nil
        botGun = nil
        fragmentRoot = nil
    }

    override func update(_ currentTime: TimeInterval) {
        let gameTime = gameClock.gameTime(for: currentTime)
        let deltaTime = lastFrameTime > 0 ? max(0, gameTime - lastFrameTime) : 0
        lastFrameTime = gameTime
        if isResolvingHit {
            if let roundTransitionEndsAt, gameTime >= roundTransitionEndsAt {
                completeRoundAnimation()
            }
            return
        }
        guard active else { return }

        if !roundClockInitialized {
            nextBotShotAt = gameTime + Double.random(in: GameTuning.botShotDelayRange)
            roundClockInitialized = true
        }

        if gameTime >= nextBotShotAt {
            fire(from: .bot)
            nextBotShotAt = gameTime + Double.random(in: GameTuning.botShotDelayRange)
        }

        var events: [DuelPhysicsEvent] = []
        if var simulation = physicsSimulation {
            events = simulation.advance(by: deltaTime)
            physicsSimulation = simulation
        }

        syncSimulationNodes()
        updateBulletTrails()
        for event in events {
            onPhysicsEvent?(event, gameTime)
            switch event {
            case .hit(let winner):
                resolveRound(winner: winner)
            case .bulletBoundaryImpact(let position, let shooter):
                let color = shooter == .player ? playerColor : botColor
                playBulletExplosion(at: point(position), color: color)
            case .wallBounce, .gunCollision:
                break
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard active, roundClockInitialized, !touches.isEmpty else { return }
        let now = lastFrameTime
        guard now - lastPlayerShotAt >= GameTuning.playerShotCooldown else { return }
        lastPlayerShotAt = now
        fire(from: .player)
    }

    private func resolveRound(winner: Duelist) {
        guard !roundResolved else { return }
        roundResolved = true
        active = false
        isResolvingHit = true
        roundTransitionEndsAt = lastFrameTime + GameTuning.roundTransitionDuration
        removeBullets()
        destroyGun(for: winner == .player ? .bot : .player)
        onRoundResolved?(winner)
    }

    private func completeRoundAnimation() {
        guard isResolvingHit else { return }
        isResolvingHit = false
        roundTransitionEndsAt = nil
        fragmentRoot?.removeFromParent()
        fragmentRoot = nil
        onRoundAnimationCompleted?()
    }

    private func destroyGun(for side: Duelist) {
        let gun = side == .player ? playerGun : botGun
        guard let gun else { return }
        let textureName = side == .player ? "BotPistol" : "PlayerPistol"
        let texture = SKTexture(imageNamed: textureName)
        texture.filteringMode = .linear
        gun.removeFromParent()
        if side == .player {
            playerGun = nil
        } else {
            botGun = nil
        }

        let scale = DuelPhysicsTuning.gunScale
        let pieceWidth = CGFloat(72 * scale / 4)
        let pieceHeight = CGFloat(72 * scale / 2)
        let root = SKNode()
        root.name = "pistol-fragments"
        root.position = gun.position
        root.zRotation = gun.zRotation
        root.yScale = side == .bot ? -1 : 1
        root.zPosition = 4
        addChild(root)
        fragmentRoot = root

        for row in 0..<2 {
            for column in 0..<4 {
                let rect = CGRect(x: CGFloat(column) / 4, y: CGFloat(row) / 2, width: 0.25, height: 0.5)
                let pieceTexture = SKTexture(rect: rect, in: texture)
                let fragment = SKSpriteNode(texture: pieceTexture)
                fragment.size = CGSize(width: pieceWidth, height: pieceHeight)
                fragment.position = CGPoint(
                    x: (CGFloat(column) - 1.5) * pieceWidth,
                    y: (CGFloat(row) - 0.5) * pieceHeight
                )
                fragment.color = side == .player ? playerColor : botColor
                fragment.colorBlendFactor = 0.16
                root.addChild(fragment)

                let direction = CGVector(
                    dx: fragment.position.x + CGFloat.random(in: -8...8),
                    dy: fragment.position.y + CGFloat.random(in: -8...8)
                )
                let distance = CGFloat.random(in: 62...138)
                let length = max(1, hypot(direction.dx, direction.dy))
                let destination = CGPoint(
                    x: fragment.position.x + direction.dx / length * distance,
                    y: fragment.position.y + direction.dy / length * distance
                )
                let duration = GameTuning.roundTransitionDuration
                fragment.run(.group([
                    .move(to: destination, duration: duration),
                    .rotate(byAngle: CGFloat.random(in: -2.4...2.4), duration: duration),
                    .fadeOut(withDuration: duration),
                    .scale(to: 0.28, duration: duration)
                ]))
            }
        }

        let flash = SKShapeNode(circleOfRadius: 18)
        flash.fillColor = SKColor(white: 1, alpha: 0.88)
        flash.strokeColor = .clear
        flash.glowWidth = 24
        flash.zPosition = 1
        root.addChild(flash)
        flash.run(.sequence([
            .group([.scale(to: 2.2, duration: 0.20), .fadeOut(withDuration: 0.20)]),
            .removeFromParent()
        ]))

        addGunDestructionEffects(to: root, color: side == .player ? playerColor : botColor)
    }

    private func addGunDestructionEffects(to root: SKNode, color: SKColor) {
        let shockwave = SKShapeNode(circleOfRadius: 12)
        shockwave.strokeColor = color.withAlphaComponent(0.95)
        shockwave.lineWidth = 3
        shockwave.fillColor = .clear
        shockwave.glowWidth = 12
        shockwave.zPosition = 3
        root.addChild(shockwave)
        shockwave.run(.sequence([
            .group([.scale(to: 4.4, duration: 0.34), .fadeOut(withDuration: 0.34)]),
            .removeFromParent()
        ]))

        for _ in 0..<10 {
            let radius = CGFloat.random(in: 7...12)
            let smoke = SKShapeNode(circleOfRadius: radius)
            let angle = CGFloat.random(in: 0...(2 * .pi))
            let start = CGPoint(x: cos(angle) * CGFloat.random(in: 3...12), y: sin(angle) * CGFloat.random(in: 3...12))
            smoke.position = start
            smoke.fillColor = SKColor(white: CGFloat.random(in: 0.52...0.76), alpha: 0.68)
            smoke.strokeColor = .clear
            smoke.glowWidth = 5
            smoke.zPosition = 2
            root.addChild(smoke)

            let duration = TimeInterval.random(in: 0.62...0.96)
            let destination = CGPoint(
                x: start.x + cos(angle) * CGFloat.random(in: 18...48),
                y: start.y + CGFloat.random(in: 30...64)
            )
            smoke.run(.sequence([
                .group([
                    .move(to: destination, duration: duration),
                    .fadeOut(withDuration: duration),
                    .scale(to: CGFloat.random(in: 2.1...3.0), duration: duration)
                ]),
                .removeFromParent()
            ]))
        }

        let sparkColors = [
            SKColor(red: 1.0, green: 0.95, blue: 0.70, alpha: 1),
            SKColor(red: 1.0, green: 0.62, blue: 0.12, alpha: 1),
            color.withAlphaComponent(0.95)
        ]
        for _ in 0..<18 {
            let length = CGFloat.random(in: 7...15)
            let path = CGMutablePath()
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: length, y: 0))
            let spark = SKShapeNode(path: path)
            let angle = CGFloat.random(in: 0...(2 * .pi))
            let start = CGPoint(x: CGFloat.random(in: -6...6), y: CGFloat.random(in: -6...6))
            let distance = CGFloat.random(in: 28...82)
            let destination = CGPoint(
                x: start.x + cos(angle) * distance,
                y: start.y + sin(angle) * distance + CGFloat.random(in: 2...18)
            )
            let duration = TimeInterval.random(in: 0.20...0.44)
            spark.position = start
            spark.zRotation = angle
            spark.strokeColor = sparkColors.randomElement() ?? .white
            spark.lineWidth = CGFloat.random(in: 1.5...2.6)
            spark.glowWidth = 4
            spark.zPosition = 4
            root.addChild(spark)
            spark.run(.sequence([
                .group([
                    .move(to: destination, duration: duration),
                    .fadeOut(withDuration: duration),
                    .scale(to: 0.12, duration: duration)
                ]),
                .removeFromParent()
            ]))
        }
    }

    private func playBulletExplosion(at position: CGPoint, color: SKColor) {
        let root = SKNode()
        root.position = position
        root.zPosition = 3
        addChild(root)

        let ring = SKShapeNode(circleOfRadius: 5)
        ring.strokeColor = color.withAlphaComponent(0.95)
        ring.lineWidth = 2.5
        ring.fillColor = .clear
        ring.glowWidth = 8
        root.addChild(ring)
        ring.run(.sequence([
            .group([.scale(to: 4.2, duration: 0.22), .fadeOut(withDuration: 0.22)]),
            .removeFromParent()
        ]))

        for _ in 0..<7 {
            let spark = SKShapeNode(circleOfRadius: CGFloat.random(in: 1.5...3))
            spark.fillColor = color.withAlphaComponent(0.95)
            spark.strokeColor = .clear
            root.addChild(spark)
            let angle = CGFloat.random(in: 0...(2 * .pi))
            let distance = CGFloat.random(in: 16...38)
            let duration = TimeInterval.random(in: 0.16...0.30)
            spark.run(.sequence([
                .group([
                    .move(to: CGPoint(x: cos(angle) * distance, y: sin(angle) * distance), duration: duration),
                    .fadeOut(withDuration: duration),
                    .scale(to: 0.15, duration: duration)
                ]),
                .removeFromParent()
            ]))
        }

        root.run(.sequence([.wait(forDuration: 0.36), .removeFromParent()]))
    }

    private func makeGun(side: Duelist) -> SKNode {
        let gun = SKNode()
        gun.name = side == .player ? "player-gun" : "bot-gun"
        let textureName = side == .player ? "BotPistol" : "PlayerPistol"
        let texture = SKTexture(imageNamed: textureName)
        texture.filteringMode = .linear
        let spriteSize = CGFloat(72 * DuelPhysicsTuning.gunScale)
        let sprite = SKSpriteNode(texture: texture, size: CGSize(width: spriteSize, height: spriteSize))
        sprite.name = "pistol-sprite"
        // The bot keeps the same downward grip while its barrel points left.
        if side == .bot {
            sprite.yScale = -1
        }
        sprite.zPosition = 1
        gun.addChild(sprite)
        return gun
    }

    private func fire(from side: Duelist) {
        guard active, var simulation = physicsSimulation, simulation.fire(from: side) else { return }
        physicsSimulation = simulation
        syncSimulationNodes()
        onShot?(side)
        let gun = simulation.gun(for: side)
        playMuzzleEffect(at: muzzleEffectPosition(for: gun), angle: gun.angle)
    }

    private func muzzleEffectPosition(for gun: DuelPhysicsGunState) -> CGPoint {
        let angle = gun.angle
        let localMuzzleY = (gun.side == .bot ? -8.0 : 8.0) * DuelPhysicsTuning.gunScale
        let offsetX = physicsTuning.muzzleDistance * cos(angle) - localMuzzleY * sin(angle)
        let offsetY = physicsTuning.muzzleDistance * sin(angle) + localMuzzleY * cos(angle)
        return point(DuelPhysicsVector(x: gun.position.x + offsetX, y: gun.position.y + offsetY))
    }

    private func playMuzzleEffect(at position: CGPoint, angle: Double) {
        let effectRoot = SKNode()
        effectRoot.position = position
        effectRoot.zRotation = angle
        effectRoot.setScale(DuelPhysicsTuning.gunScale)
        effectRoot.zPosition = 5
        addChild(effectRoot)

        let outerPath = CGMutablePath()
        outerPath.move(to: CGPoint(x: 0, y: 0))
        outerPath.addLine(to: CGPoint(x: 8, y: -7))
        outerPath.addLine(to: CGPoint(x: 21, y: 0))
        outerPath.addLine(to: CGPoint(x: 8, y: 7))
        outerPath.closeSubpath()
        let flame = SKShapeNode(path: outerPath)
        flame.fillColor = SKColor(red: 1.0, green: 0.38, blue: 0.08, alpha: 0.96)
        flame.strokeColor = .clear
        effectRoot.addChild(flame)

        let corePath = CGMutablePath()
        corePath.move(to: CGPoint(x: 1, y: 0))
        corePath.addLine(to: CGPoint(x: 7, y: -3.2))
        corePath.addLine(to: CGPoint(x: 14, y: 0))
        corePath.addLine(to: CGPoint(x: 7, y: 3.2))
        corePath.closeSubpath()
        let core = SKShapeNode(path: corePath)
        core.fillColor = SKColor(red: 1.0, green: 0.90, blue: 0.55, alpha: 0.98)
        core.strokeColor = .clear
        effectRoot.addChild(core)

        let flameFade = SKAction.group([
            .fadeOut(withDuration: 0.085),
            .scaleX(to: 0.45, duration: 0.085),
            .scaleY(to: 0.65, duration: 0.085)
        ])
        flame.run(.sequence([flameFade, .removeFromParent()]))
        core.run(.sequence([.fadeOut(withDuration: 0.065), .removeFromParent()]))

        for _ in 0..<5 {
            let radius = CGFloat.random(in: 2.0...3.8)
            let puff = SKShapeNode(circleOfRadius: radius)
            puff.position = CGPoint(x: CGFloat.random(in: 5...12), y: CGFloat.random(in: -2.5...2.5))
            puff.fillColor = SKColor(white: CGFloat.random(in: 0.52...0.72), alpha: 0.45)
            puff.strokeColor = .clear
            puff.zPosition = 1
            effectRoot.addChild(puff)

            let destination = CGPoint(
                x: puff.position.x + CGFloat.random(in: 12...27),
                y: puff.position.y + CGFloat.random(in: -7...7)
            )
            let duration = TimeInterval.random(in: 0.24...0.38)
            let drift = SKAction.group([
                .move(to: destination, duration: duration),
                .fadeOut(withDuration: duration),
                .scale(to: 2.2, duration: duration)
            ])
            puff.run(.sequence([drift, .removeFromParent()]))
        }

        effectRoot.run(.sequence([.wait(forDuration: 0.42), .removeFromParent()]))
    }

    private func syncSimulationNodes() {
        guard let simulation = physicsSimulation else { return }
        syncGun(playerGun, with: simulation.player)
        syncGun(botGun, with: simulation.bot)

        let liveBulletIDs = Set(simulation.bullets.map(\.id))
        for bullet in simulation.bullets {
            let node: SKShapeNode
            if let existing = bulletNodes[bullet.id] {
                node = existing
            } else {
                node = makeBullet(shooter: bullet.shooter)
                addChild(node)
                bulletNodes[bullet.id] = node
                bulletTrailPositions[bullet.id] = point(bullet.position)
            }
            node.position = point(bullet.position)
        }

        for identifier in Array(bulletNodes.keys) where !liveBulletIDs.contains(identifier) {
            bulletNodes[identifier]?.removeFromParent()
            bulletNodes.removeValue(forKey: identifier)
            bulletTrailPositions.removeValue(forKey: identifier)
        }
    }

    private func syncGun(_ node: SKNode?, with state: DuelPhysicsGunState) {
        node?.position = point(state.position)
        node?.zRotation = state.angle
    }

    private func makeBullet(shooter: Duelist) -> SKShapeNode {
        let color = shooter == .player ? playerColor : botColor
        let bullet = SKShapeNode(circleOfRadius: CGFloat(physicsTuning.bulletRadius))
        bullet.name = shooter == .player ? "player-bullet" : "bot-bullet"
        bullet.fillColor = color
        bullet.strokeColor = .white.withAlphaComponent(0.8)
        bullet.lineWidth = 1
        bullet.glowWidth = 8
        return bullet
    }

    private func updateBulletTrails() {
        guard let simulation = physicsSimulation else { return }
        for bullet in simulation.bullets {
            guard let from = bulletTrailPositions[bullet.id] else { continue }
            let to = point(bullet.position)
            if hypot(to.x - from.x, to.y - from.y) > 0.5 {
                let path = CGMutablePath()
                path.move(to: from)
                path.addLine(to: to)
                let segment = SKShapeNode(path: path)
                segment.strokeColor = bullet.shooter == .player ? playerColor : botColor
                segment.lineWidth = 3
                segment.lineCap = .round
                segment.glowWidth = 3
                segment.zPosition = 2
                addChild(segment)
                segment.run(.sequence([
                    .fadeOut(withDuration: GameTuning.bulletTrailDuration),
                    .removeFromParent()
                ]))
                bulletTrailPositions[bullet.id] = to
            }
        }
    }

    private func removeBullets() {
        for node in bulletNodes.values {
            node.removeFromParent()
        }
        bulletNodes.removeAll()
        bulletTrailPositions.removeAll()
    }

    private func physicsArena() -> DuelPhysicsArena {
        let safeAreaTop = Double(view?.safeAreaInsets.top ?? 0)
        let verticalInset = max(physicsTuning.arenaWallInset, safeAreaTop)
        return DuelPhysicsArena(
            width: Double(size.width),
            height: Double(size.height),
            sideInset: physicsTuning.arenaWallInset,
            topInset: verticalInset,
            bottomInset: verticalInset
        )
    }

    private func point(_ value: DuelPhysicsVector) -> CGPoint {
        CGPoint(x: value.x, y: value.y)
    }

    private func configureBackdrop() {
        for dot in children where dot.name == "backdrop-dot" {
            dot.removeFromParent()
        }
        for index in 0..<26 {
            let x = CGFloat((index * 73 + 29) % max(Int(size.width), 1))
            let y = CGFloat((index * 131 + 47) % max(Int(size.height), 1))
            let dot = SKShapeNode(circleOfRadius: index.isMultiple(of: 3) ? 1.4 : 0.8)
            dot.name = "backdrop-dot"
            dot.position = CGPoint(x: x, y: y)
            dot.fillColor = .white.withAlphaComponent(index.isMultiple(of: 3) ? 0.30 : 0.18)
            dot.strokeColor = .clear
            dot.zPosition = -2
            addChild(dot)
        }
    }

    private func configureBoundary() {
        childNode(withName: "arena-boundary")?.removeFromParent()
        let arena = physicsArena()
        let frame = CGRect(
            x: CGFloat(arena.sideInset),
            y: CGFloat(arena.bottomInset),
            width: CGFloat(max(1, arena.width - arena.sideInset * 2)),
            height: CGFloat(max(1, arena.height - arena.topInset - arena.bottomInset))
        )
        let border = SKShapeNode(rect: frame, cornerRadius: 18)
        border.name = "arena-boundary"
        border.strokeColor = .white.withAlphaComponent(0.28)
        border.lineWidth = 1.5
        border.fillColor = .clear
        border.zPosition = -1
        addChild(border)
    }
}
