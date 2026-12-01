import Foundation
import PistolDuelCore

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else { fatalError("FAILED: \(message)") }
    print("PASS: \(message)")
}

var secondRoundWin = GameMatch()
secondRoundWin.start()
secondRoundWin.recordHit(by: .player)
secondRoundWin.startNextRound()
secondRoundWin.recordHit(by: .player)
check(secondRoundWin.phase == .finished(winner: .player), "match ends on a second win")
check(secondRoundWin.playerWins == 2 && secondRoundWin.roundNumber == 2, "score and round are recorded")

var thirdRound = GameMatch()
thirdRound.start()
thirdRound.recordHit(by: .player)
thirdRound.startNextRound()
thirdRound.recordHit(by: .bot)
thirdRound.startNextRound()
thirdRound.recordHit(by: .player)
check(thirdRound.phase == .finished(winner: .player) && thirdRound.roundNumber == 3, "third round decides a split match")
thirdRound.startNextRound()
check(thirdRound.phase == .finished(winner: .player) && thirdRound.roundNumber == 3, "finished match cannot start an extra round")

var singleHit = GameMatch()
singleHit.start()
singleHit.recordHit(by: .bot)
singleHit.recordHit(by: .player)
check(singleHit.botWins == 1 && singleHit.playerWins == 0, "only the first hit scores during a round")

singleHit.start()
check(singleHit.phase == .active && singleHit.roundNumber == 1, "new match starts at round one")
check(singleHit.playerWins == 0 && singleHit.botWins == 0, "new match resets the score")

var pausedClock = PausableGameClock()
check(pausedClock.gameTime(for: 10) == 10, "game clock starts in real time")
pausedClock.pause(at: 20)
pausedClock.resume(at: 25)
check(pausedClock.gameTime(for: 30) == 25, "game clock excludes time spent paused")
pausedClock.pause(at: 40)
pausedClock.resume(at: 40)
check(pausedClock.gameTime(for: 50) == 45, "zero-length pause does not add time to the pause shift")
pausedClock.reset()
check(pausedClock.gameTime(for: 10) == 10, "new round resets paused game time")
check(GameTuning.roundTransitionDuration == 2, "automatic round transition waits two seconds")
var transitionClock = PausableGameClock()
let transitionStartedAt = transitionClock.gameTime(for: 100)
check(transitionClock.gameTime(for: 101) - transitionStartedAt == 1, "round transition advances during play")
transitionClock.pause(at: 101)
check(transitionClock.gameTime(for: 110) == 101, "round transition timer freezes during pause")
transitionClock.resume(at: 110)
check(abs(transitionClock.gameTime(for: 111) - transitionStartedAt - 2) < 0.000001, "round transition resumes with only one second remaining")

func physicsSimulation(
    player: DuelPhysicsGunState? = nil,
    bot: DuelPhysicsGunState? = nil,
    gravity: Double = 0,
    damping: Double = 1
) -> DuelPhysicsSimulation {
    var tuning = DuelPhysicsTuning()
    tuning.gravityY = gravity
    tuning.linearRetentionPerSecond = damping
    tuning.angularRetentionPerSecond = damping
    return DuelPhysicsSimulation(
        arena: DuelPhysicsArena(width: 600, height: 800, wallInset: 18),
        tuning: tuning,
        player: player ?? DuelPhysicsGunState(
            side: .player,
            position: DuelPhysicsVector(x: 120, y: 400),
            angle: 0
        ),
        bot: bot ?? DuelPhysicsGunState(
            side: .bot,
            position: DuelPhysicsVector(x: 480, y: 400),
            angle: .pi
        )
    )
}

var recoilSimulation = physicsSimulation()
check(recoilSimulation.fire(from: .player), "player shot is accepted")
check(recoilSimulation.player.velocity.x < 0, "recoil moves the gun opposite the shot")
check(recoilSimulation.player.angularVelocity > 0, "off-center recoil adds angular velocity")

var openingPlayerRecoil = physicsSimulation(
    player: DuelPhysicsGunState(side: .player, position: DuelPhysicsVector(x: 120, y: 400), angle: 0)
)
_ = openingPlayerRecoil.fire(from: .player)
let playerOpeningRecoilVelocity = openingPlayerRecoil.player.velocity
let playerOpeningRecoilSpeed = hypot(playerOpeningRecoilVelocity.x, playerOpeningRecoilVelocity.y)
_ = openingPlayerRecoil.fire(from: .player)
let playerFollowupRecoilSpeed = hypot(
    openingPlayerRecoil.player.velocity.x - playerOpeningRecoilVelocity.x,
    openingPlayerRecoil.player.velocity.y - playerOpeningRecoilVelocity.y
)
check(abs(playerOpeningRecoilSpeed - 525) < 0.0001, "player's first shot creates a 525-unit-per-second recoil kick")
check(abs(playerFollowupRecoilSpeed - 350) < 0.0001, "player's later shots keep the 420-impulse recoil")

var openingBotRecoil = physicsSimulation(
    bot: DuelPhysicsGunState(side: .bot, position: DuelPhysicsVector(x: 480, y: 400), angle: .pi)
)
_ = openingBotRecoil.fire(from: .bot)
let botOpeningRecoilVelocity = openingBotRecoil.bot.velocity
let botOpeningRecoilSpeed = hypot(botOpeningRecoilVelocity.x, botOpeningRecoilVelocity.y)
_ = openingBotRecoil.fire(from: .bot)
let botFollowupRecoilSpeed = hypot(
    openingBotRecoil.bot.velocity.x - botOpeningRecoilVelocity.x,
    openingBotRecoil.bot.velocity.y - botOpeningRecoilVelocity.y
)
check(abs(botOpeningRecoilSpeed - 525) < 0.0001, "bot's first shot creates a 525-unit-per-second recoil kick")
check(abs(botFollowupRecoilSpeed - 350) < 0.0001, "bot's later shots keep the 420-impulse recoil")
var originalTuning = DuelPhysicsTuning()
originalTuning.recoilImpulse = 420
originalTuning.recoilOffset = 12
originalTuning.muzzleDistance = 45
originalTuning.gunMomentOfInertia = 520
originalTuning.maximumGunAngularSpeed = 16
originalTuning.openingShotRecoilMultiplier = 1
let comparisonGun = DuelPhysicsGunState(
    side: .player,
    position: DuelPhysicsVector(x: 300, y: 400),
    angle: .pi / 4
)
let comparisonArena = DuelPhysicsArena(width: 1000, height: 1000)
var originalRecoilSimulation = DuelPhysicsSimulation(
    arena: comparisonArena,
    tuning: originalTuning,
    player: comparisonGun,
    bot: DuelPhysicsGunState(side: .bot, position: DuelPhysicsVector(x: 800, y: 800), angle: .pi)
)
var normalRecoilTuning = DuelPhysicsTuning()
normalRecoilTuning.openingShotRecoilMultiplier = 1
var adjustedRecoilSimulation = DuelPhysicsSimulation(
    arena: comparisonArena,
    tuning: normalRecoilTuning,
    player: comparisonGun,
    bot: DuelPhysicsGunState(side: .bot, position: DuelPhysicsVector(x: 800, y: 800), angle: .pi)
)
_ = originalRecoilSimulation.fire(from: .player)
_ = adjustedRecoilSimulation.fire(from: .player)
let linearRecoilRatio = hypot(
    adjustedRecoilSimulation.player.velocity.x,
    adjustedRecoilSimulation.player.velocity.y
) / hypot(originalRecoilSimulation.player.velocity.x, originalRecoilSimulation.player.velocity.y)
let rotationRatio = adjustedRecoilSimulation.player.angularVelocity / originalRecoilSimulation.player.angularVelocity
check(abs(linearRecoilRatio - 1.0) < 0.0001, "recoil restores the previous linear response at the current pistol scale")
check(abs(rotationRatio - 1.0) < 0.0001, "recoil restores the previous rotational response at the current pistol scale")
check(DuelPhysicsTuning.gunScale == 1.26, "pistol visual and collider scale is 1.26")

var enlargedGunCollision = physicsSimulation(
    player: DuelPhysicsGunState(side: .player, position: DuelPhysicsVector(x: 200, y: 400), angle: 0),
    bot: DuelPhysicsGunState(side: .bot, position: DuelPhysicsVector(x: 295, y: 400), angle: .pi)
)
_ = enlargedGunCollision.advance(by: DuelPhysicsSimulation.fixedTimeStep)
check(enlargedGunCollision.player.position.x < 200, "enlarged pistol colliders separate overlapping guns")

let safeAreaArena = DuelPhysicsArena(width: 600, height: 800, sideInset: 18, topInset: 60, bottomInset: 40)
check(
    safeAreaArena.sideInset == 18 && safeAreaArena.topInset == 60 && safeAreaArena.bottomInset == 40,
    "arena keeps independent side, top, and bottom insets"
)
let safeAreaStartPositions = DuelPhysicsSimulation(arena: safeAreaArena, tuning: DuelPhysicsTuning())
check(
    safeAreaStartPositions.player.position.y > safeAreaArena.bottomInset &&
        safeAreaStartPositions.bot.position.y < safeAreaArena.height - safeAreaArena.topInset,
    "starting pistols are positioned within the inset arena"
)

var wallSimulation = physicsSimulation(
    player: DuelPhysicsGunState(
        side: .player,
        position: DuelPhysicsVector(x: 60, y: 100),
        velocity: DuelPhysicsVector(x: -300, y: 0),
        angle: .pi / 4
    )
)
for _ in 0..<36 { _ = wallSimulation.advance(by: 1.0 / 120.0) }
check(wallSimulation.player.velocity.x > 0, "rotated gun collider bounces from the arena wall")

var wallEventSimulation = physicsSimulation(
    player: DuelPhysicsGunState(
        side: .player,
        position: DuelPhysicsVector(x: 60, y: 100),
        velocity: DuelPhysicsVector(x: -300, y: 0),
        angle: 0
    )
)
var wallEvents: [DuelPhysicsEvent] = []
for _ in 0..<36 { wallEvents += wallEventSimulation.advance(by: 1.0 / 120.0) }
check(wallEvents.contains(where: { event in
    if case .wallBounce(side: .player, impulse: _) = event { return true }
    return false
}), "wall rebounds emit a player bounce event")

var bulletBoundarySimulation = physicsSimulation(
    player: DuelPhysicsGunState(side: .player, position: DuelPhysicsVector(x: 100, y: 400), angle: 0),
    bot: DuelPhysicsGunState(side: .bot, position: DuelPhysicsVector(x: 480, y: 700), angle: .pi)
)
_ = bulletBoundarySimulation.fire(from: .player)
var bulletBoundaryEvents: [DuelPhysicsEvent] = []
for _ in 0..<120 {
    bulletBoundaryEvents += bulletBoundarySimulation.advance(by: DuelPhysicsSimulation.fixedTimeStep)
}
let bulletImpact = bulletBoundaryEvents.compactMap { event -> DuelPhysicsVector? in
    if case .bulletBoundaryImpact(let position, .player) = event { return position }
    return nil
}.first
check(bulletImpact != nil, "a bullet hitting the arena boundary emits one impact event")
check(
    bulletImpact.map { abs($0.x - (600 - 18 - 4.5)) < 0.001 } == true,
    "bullet impact position is on the inner edge of the boundary"
)
check(bulletBoundarySimulation.bullets.isEmpty, "a boundary impact removes the bullet")
check(
    bulletBoundaryEvents.filter { if case .bulletBoundaryImpact = $0 { return true }; return false }.count == 1,
    "one bullet creates only one boundary impact event"
)

var wallTargetPrioritySimulation = physicsSimulation(
    player: DuelPhysicsGunState(side: .player, position: DuelPhysicsVector(x: 500, y: 400), angle: 0),
    bot: DuelPhysicsGunState(side: .bot, position: DuelPhysicsVector(x: 575, y: 400), angle: .pi)
)
_ = wallTargetPrioritySimulation.fire(from: .player)
let wallTargetPriorityEvents = wallTargetPrioritySimulation.advance(by: DuelPhysicsSimulation.fixedTimeStep)
check(
    wallTargetPriorityEvents.contains(where: { if case .hit(winner: .player) = $0 { return true }; return false }),
    "a target hit wins when the bullet reaches the target beside a wall"
)
check(
    !wallTargetPriorityEvents.contains(where: { if case .bulletBoundaryImpact = $0 { return true }; return false }),
    "target collision takes priority over a wall impact"
)

var spinningWallSimulation = physicsSimulation(
    player: DuelPhysicsGunState(
        side: .player,
        position: DuelPhysicsVector(x: 43, y: 200),
        angle: 0,
        angularVelocity: 12
    )
)
for _ in 0..<2 { _ = spinningWallSimulation.advance(by: 1.0 / 120.0) }
check(spinningWallSimulation.player.velocity.x > 0, "rotating wall contact transfers angular motion into a bounce")

var collisionSimulation = physicsSimulation(
    player: DuelPhysicsGunState(
        side: .player,
        position: DuelPhysicsVector(x: 220, y: 300),
        velocity: DuelPhysicsVector(x: 300, y: 0),
        angle: 0
    ),
    bot: DuelPhysicsGunState(
        side: .bot,
        position: DuelPhysicsVector(x: 380, y: 300),
        velocity: DuelPhysicsVector(x: -300, y: 0),
        angle: .pi
    )
)
for _ in 0..<3 { _ = collisionSimulation.advance(by: 0.1) }
check(collisionSimulation.player.velocity.x < 0, "gun-to-gun collision exchanges momentum")
check(collisionSimulation.bot.velocity.x > 0, "both guns respond to a collision")

var collisionEventSimulation = physicsSimulation(
    player: DuelPhysicsGunState(
        side: .player,
        position: DuelPhysicsVector(x: 220, y: 300),
        velocity: DuelPhysicsVector(x: 300, y: 0),
        angle: 0
    ),
    bot: DuelPhysicsGunState(
        side: .bot,
        position: DuelPhysicsVector(x: 380, y: 300),
        velocity: DuelPhysicsVector(x: -300, y: 0),
        angle: .pi
    )
)
var collisionEvents: [DuelPhysicsEvent] = []
for _ in 0..<3 { collisionEvents += collisionEventSimulation.advance(by: 0.1) }
check(collisionEvents.contains(where: { event in
    if case .gunCollision(impulse: _) = event { return true }
    return false
}), "pistol contacts emit a collision event")

var hitSimulation = physicsSimulation(
    player: DuelPhysicsGunState(
        side: .player,
        position: DuelPhysicsVector(x: 100, y: 400),
        angle: 0
    ),
    bot: DuelPhysicsGunState(
        side: .bot,
        position: DuelPhysicsVector(x: 300, y: 400),
        angle: .pi
    )
)
check(hitSimulation.fire(from: .player), "simulation creates a projectile")
var hitEvents: [DuelPhysicsEvent] = []
for _ in 0..<60 { hitEvents += hitSimulation.advance(by: 1.0 / 120.0) }
let hitWinners = hitEvents.compactMap { event -> Duelist? in
    if case .hit(let winner) = event { return winner }
    return nil
}
check(hitWinners == [.player], "swept projectile collision resolves one hit")
check(hitSimulation.advance(by: 1.0 / 60.0).isEmpty, "resolved hit is not emitted again")

var botGripHitSimulation = physicsSimulation(
    player: DuelPhysicsGunState(
        side: .player,
        position: DuelPhysicsVector(x: 100, y: 300 - 16 * DuelPhysicsTuning.gunScale),
        angle: 0
    ),
    bot: DuelPhysicsGunState(
        side: .bot,
        position: DuelPhysicsVector(x: 300, y: 300),
        angle: .pi
    )
)
_ = botGripHitSimulation.fire(from: .player)
var botGripHitEvents: [DuelPhysicsEvent] = []
for _ in 0..<60 { botGripHitEvents += botGripHitSimulation.advance(by: 1.0 / 120.0) }
check(botGripHitEvents.contains(.hit(winner: .player)), "player bullet hits the bot's visible mirrored grip")

var botAboveGripMissSimulation = physicsSimulation(
    player: DuelPhysicsGunState(
        side: .player,
        position: DuelPhysicsVector(x: 100, y: 300 + 16 * DuelPhysicsTuning.gunScale),
        angle: 0
    ),
    bot: DuelPhysicsGunState(
        side: .bot,
        position: DuelPhysicsVector(x: 300, y: 300),
        angle: .pi
    )
)
_ = botAboveGripMissSimulation.fire(from: .player)
var botAboveGripEvents: [DuelPhysicsEvent] = []
for _ in 0..<60 { botAboveGripEvents += botAboveGripMissSimulation.advance(by: 1.0 / 120.0) }
check(!botAboveGripEvents.contains(.hit(winner: .player)), "bullet above the mirrored bot grip does not hit")

var thirtyFPS = physicsSimulation()
var sixtyFPS = physicsSimulation()
var oneTwentyFPS = physicsSimulation()
_ = thirtyFPS.fire(from: .player)
_ = sixtyFPS.fire(from: .player)
_ = oneTwentyFPS.fire(from: .player)
for _ in 0..<30 { _ = thirtyFPS.advance(by: 1.0 / 30.0) }
for _ in 0..<60 { _ = sixtyFPS.advance(by: 1.0 / 60.0) }
for _ in 0..<120 { _ = oneTwentyFPS.advance(by: 1.0 / 120.0) }
check(thirtyFPS.player == sixtyFPS.player, "fixed-step trajectory matches at 30 and 60 FPS")
check(sixtyFPS.player == oneTwentyFPS.player, "fixed-step trajectory matches at 60 and 120 FPS")

var resizedSimulation = physicsSimulation(
    player: DuelPhysicsGunState(
        side: .player,
        position: DuelPhysicsVector(x: 550, y: 400),
        angle: 0
    )
)
resizedSimulation.resize(to: DuelPhysicsArena(width: 320, height: 400, wallInset: 18))
check(resizedSimulation.player.position.x < 280, "arena resize moves the full gun collider back inside")

var longFrameSimulation = physicsSimulation(
    player: DuelPhysicsGunState(
        side: .player,
        position: DuelPhysicsVector(x: 150, y: 400),
        velocity: DuelPhysicsVector(x: 100, y: 0),
        angle: 0
    )
)
_ = longFrameSimulation.advance(by: 2)
check(longFrameSimulation.player.position.x < 162, "long frame is capped to avoid a large simulation jump")
