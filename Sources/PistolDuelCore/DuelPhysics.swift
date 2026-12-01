import Foundation

public struct DuelPhysicsVector: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = DuelPhysicsVector(x: 0, y: 0)
}

public struct DuelPhysicsArena: Equatable, Sendable {
    public var width: Double
    public var height: Double
    public var sideInset: Double
    public var topInset: Double
    public var bottomInset: Double

    public var wallInset: Double { sideInset }

    public init(
        width: Double,
        height: Double,
        sideInset: Double = 18,
        topInset: Double = 18,
        bottomInset: Double = 18
    ) {
        self.width = max(1, width)
        self.height = max(1, height)
        self.sideInset = max(0, sideInset)
        self.topInset = max(0, topInset)
        self.bottomInset = max(0, bottomInset)
    }

    public init(width: Double, height: Double, wallInset: Double) {
        self.init(
            width: width,
            height: height,
            sideInset: wallInset,
            topInset: wallInset,
            bottomInset: wallInset
        )
    }
}

public struct DuelPhysicsGunState: Equatable, Sendable {
    public let side: Duelist
    public var position: DuelPhysicsVector
    public var velocity: DuelPhysicsVector
    public var angle: Double
    public var angularVelocity: Double

    public init(
        side: Duelist,
        position: DuelPhysicsVector,
        velocity: DuelPhysicsVector = .zero,
        angle: Double,
        angularVelocity: Double = 0
    ) {
        self.side = side
        self.position = position
        self.velocity = velocity
        self.angle = angle
        self.angularVelocity = angularVelocity
    }
}

public struct DuelPhysicsBulletState: Equatable, Sendable {
    public let id: UInt64
    public let shooter: Duelist
    public let canDamage: Bool
    public var position: DuelPhysicsVector
    public let velocity: DuelPhysicsVector
    public var age: Double

    fileprivate init(
        id: UInt64,
        shooter: Duelist,
        canDamage: Bool,
        position: DuelPhysicsVector,
        velocity: DuelPhysicsVector
    ) {
        self.id = id
        self.shooter = shooter
        self.canDamage = canDamage
        self.position = position
        self.velocity = velocity
        age = 0
    }
}

public struct DuelPhysicsTuning: Sendable {
    public static let gunScale = 1.26

    public var arenaWallInset = 18.0
    public var gravityY = -240.0
    public var initialFallSpeed = -76.0
    public var initialHorizontalDrift = 10.0
    public var gunMass = 1.2
    // Preserve the original rotational response while accounting for the current silhouette scale.
    public var gunMomentOfInertia = 520.0 * DuelPhysicsTuning.gunScale
    public var linearRetentionPerSecond = 0.96
    public var angularRetentionPerSecond = 0.90
    public var maximumGunLinearSpeed = 800.0
    public var maximumGunAngularSpeed = 16.0
    public var gunRestitution = 0.92
    public var gunFriction = 0.28
    public var recoilImpulse = 420.0
    public var openingShotRecoilMultiplier = 1.5
    public var openingShotKickAngle = 0.14
    public var followupShotKickAngle = 0.06
    public var openingFallGracePeriod = 0.18
    public var recoilOffset = 12.0 * DuelPhysicsTuning.gunScale
    public var muzzleDistance = 45.0 * DuelPhysicsTuning.gunScale
    public var bulletSpeed = 570.0
    public var bulletRadius = 4.5
    public var bulletLifetime = 2.4
    public var maximumFrameDelta = 0.1

    public init() {}
}

public enum DuelPhysicsEvent: Equatable, Sendable {
    case hit(winner: Duelist)
    case wallBounce(side: Duelist, impulse: Double)
    case gunCollision(impulse: Double)
    case bulletBoundaryImpact(position: DuelPhysicsVector, shooter: Duelist)
}

/// A deterministic fixed-step physics model shared by the app and CoreChecks.
public struct DuelPhysicsSimulation: Sendable {
    public static let fixedTimeStep = 1.0 / 120.0

    public private(set) var arena: DuelPhysicsArena
    public private(set) var player: DuelPhysicsGunState
    public private(set) var bot: DuelPhysicsGunState
    public private(set) var bullets: [DuelPhysicsBulletState] = []
    public private(set) var winner: Duelist?
    public let tuning: DuelPhysicsTuning

    private var accumulator = 0.0
    private var nextBulletID: UInt64 = 1
    private var playerHasFired = false
    private var botHasFired = false
    private var playerHasLanded = false
    private var botHasLanded = false
    private var openingFallGraceRemaining = 0.0

    public init(
        arena: DuelPhysicsArena,
        tuning: DuelPhysicsTuning = DuelPhysicsTuning(),
        player: DuelPhysicsGunState? = nil,
        bot: DuelPhysicsGunState? = nil
    ) {
        self.arena = arena
        self.tuning = tuning
        self.openingFallGraceRemaining = max(0, tuning.openingFallGracePeriod)
        self.player = player ?? DuelPhysicsGunState(
            side: .player,
            position: DuelPhysicsVector(
                x: arena.sideInset + (arena.width - arena.sideInset * 2) * 0.28,
                y: arena.bottomInset + (arena.height - arena.topInset - arena.bottomInset) * 0.82
            ),
            velocity: DuelPhysicsVector(x: tuning.initialHorizontalDrift, y: tuning.initialFallSpeed),
            angle: 0
        )
        self.bot = bot ?? DuelPhysicsGunState(
            side: .bot,
            position: DuelPhysicsVector(
                x: arena.sideInset + (arena.width - arena.sideInset * 2) * 0.72,
                y: arena.bottomInset + (arena.height - arena.topInset - arena.bottomInset) * 0.82
            ),
            velocity: DuelPhysicsVector(x: -tuning.initialHorizontalDrift, y: tuning.initialFallSpeed),
            angle: .pi
        )
    }

    public func gun(for side: Duelist) -> DuelPhysicsGunState {
        side == .player ? player : bot
    }

    @discardableResult
    public mutating func fire(from side: Duelist) -> Bool {
        guard winner == nil else { return false }
        let gun = gun(for: side)
        let isOpeningShot: Bool
        switch side {
        case .player:
            isOpeningShot = !playerHasFired
            playerHasFired = true
        case .bot:
            isOpeningShot = !botHasFired
            botHasFired = true
        }
        let kickMagnitude = isOpeningShot ? tuning.openingShotKickAngle : tuning.followupShotKickAngle
        let kickAngle = side == .player ? kickMagnitude : -kickMagnitude
        var updatedGun = gun
        updatedGun.angle += kickAngle

        // Point the shot along the barrel's immediate recoil angle so each bullet
        // leaves slightly upward, away from the opponent on either side.
        let direction = vector(x: cos(updatedGun.angle), y: sin(updatedGun.angle))
        let muzzle = gun.position + direction * tuning.muzzleDistance
        bullets.append(DuelPhysicsBulletState(
            id: nextBulletID,
            shooter: side,
            canDamage: playerHasLanded && botHasLanded && openingFallGraceRemaining <= 0,
            position: muzzle,
            velocity: direction * tuning.bulletSpeed
        ))
        nextBulletID &+= 1

        let recoilMultiplier = isOpeningShot ? tuning.openingShotRecoilMultiplier : 1
        let recoil = direction * -(tuning.recoilImpulse * recoilMultiplier)
        let localRecoilOffsetY = side == .player ? tuning.recoilOffset : -tuning.recoilOffset
        let recoilOffset = rotate(vector(x: tuning.muzzleDistance, y: localRecoilOffsetY), by: updatedGun.angle)
        Self.applyImpulse(recoil, at: recoilOffset, to: &updatedGun, tuning: tuning)
        Self.clampVelocity(of: &updatedGun, tuning: tuning)
        setGun(updatedGun)
        return true
    }

    @discardableResult
    public mutating func advance(by frameDelta: Double) -> [DuelPhysicsEvent] {
        guard winner == nil, frameDelta.isFinite, frameDelta > 0 else { return [] }
        accumulator += min(frameDelta, max(0, tuning.maximumFrameDelta))

        var events: [DuelPhysicsEvent] = []
        while accumulator + 1e-10 >= Self.fixedTimeStep, winner == nil {
            accumulator -= Self.fixedTimeStep
            let stepEvents = advanceFixedStep()
            events.append(contentsOf: stepEvents)
            if winner != nil {
                accumulator = 0
            }
        }
        return events
    }

    public mutating func resize(to newArena: DuelPhysicsArena) {
        arena = newArena
        accumulator = 0
        _ = Self.resolveArenaWalls(for: &player, arena: arena, tuning: tuning)
        _ = Self.resolveArenaWalls(for: &bot, arena: arena, tuning: tuning)
    }

    private mutating func advanceFixedStep() -> [DuelPhysicsEvent] {
        let delta = Self.fixedTimeStep
        let previousPlayer = player
        let previousBot = bot
        var events: [DuelPhysicsEvent] = []

        Self.integrate(&player, delta: delta, tuning: tuning)
        Self.integrate(&bot, delta: delta, tuning: tuning)

        events.append(contentsOf: Self.resolveArenaWalls(for: &player, arena: arena, tuning: tuning))
        events.append(contentsOf: Self.resolveArenaWalls(for: &bot, arena: arena, tuning: tuning))
        for _ in 0..<2 {
            if let event = resolveGunCollision() {
                events.append(event)
            }
            events.append(contentsOf: Self.resolveArenaWalls(for: &player, arena: arena, tuning: tuning))
            events.append(contentsOf: Self.resolveArenaWalls(for: &bot, arena: arena, tuning: tuning))
        }

        if !playerHasLanded {
            playerHasLanded = Self.hasTouchedFloor(player, arena: arena)
        }
        if !botHasLanded {
            botHasLanded = Self.hasTouchedFloor(bot, arena: arena)
        }
        if playerHasLanded && botHasLanded {
            openingFallGraceRemaining = max(0, openingFallGraceRemaining - delta)
        }

        for index in bullets.indices.reversed() {
            let previousPosition = bullets[index].position
            bullets[index].position += bullets[index].velocity * delta
            bullets[index].age += delta

            let target = bullets[index].shooter == .player ? bot : player
            let previousTarget = bullets[index].shooter == .player ? previousBot : previousPlayer
            if bullets[index].canDamage, sweptBulletHitsGun(
                from: previousPosition,
                to: bullets[index].position,
                previousGun: previousTarget,
                gun: target
            ) {
                let winningSide = bullets[index].shooter
                winner = winningSide
                bullets.removeAll()
                events.append(.hit(winner: winningSide))
                return events
            }

            if let impact = bulletBoundaryImpact(from: previousPosition, to: bullets[index].position) {
                let shooter = bullets[index].shooter
                bullets.remove(at: index)
                events.append(.bulletBoundaryImpact(position: impact, shooter: shooter))
            }
        }

        bullets.removeAll { $0.age >= tuning.bulletLifetime }
        return events
    }

    private static func integrate(_ gun: inout DuelPhysicsGunState, delta: Double, tuning: DuelPhysicsTuning) {
        gun.velocity.y += tuning.gravityY * delta
        gun.velocity *= retention(tuning.linearRetentionPerSecond, delta: delta)
        gun.angularVelocity *= retention(tuning.angularRetentionPerSecond, delta: delta)
        gun.position += gun.velocity * delta
        gun.angle += gun.angularVelocity * delta
        if abs(gun.angle) > .pi * 4 {
            gun.angle = gun.angle.truncatingRemainder(dividingBy: .pi * 2)
        }
        clampVelocity(of: &gun, tuning: tuning)
    }

    private static func retention(_ value: Double, delta: Double) -> Double {
        pow(min(1, max(0, value)), delta)
    }

    private static func resolveArenaWalls(
        for gun: inout DuelPhysicsGunState,
        arena: DuelPhysicsArena,
        tuning: DuelPhysicsTuning
    ) -> [DuelPhysicsEvent] {
        var events: [DuelPhysicsEvent] = []
        let left = arena.sideInset
        let right = max(left, arena.width - arena.sideInset)
        let bottom = arena.bottomInset
        let top = max(bottom, arena.height - arena.topInset)

        let walls = [
            (normal: vector(x: 1, y: 0), plane: left),
            (normal: vector(x: -1, y: 0), plane: -right),
            (normal: vector(x: 0, y: 1), plane: bottom),
            (normal: vector(x: 0, y: -1), plane: -top)
        ]

        for _ in 0..<2 {
            for wall in walls {
                let vertices = worldVertices(of: gun)
                let minimumProjection = vertices.map { dot($0, wall.normal) }.min() ?? dot(gun.position, wall.normal)
                let penetration = wall.plane - minimumProjection
                guard penetration > 0 else { continue }

                let contact = supportPoint(vertices, axis: wall.normal, maximum: false)
                let offset = contact - gun.position
                gun.position += wall.normal * penetration

                let contactVelocity = gun.velocity + perpendicular(offset) * gun.angularVelocity
                let normalSpeed = dot(contactVelocity, wall.normal)
                guard normalSpeed < 0 else { continue }

                let inverseMass = 1 / max(0.001, tuning.gunMass)
                let inverseInertia = 1 / max(0.001, tuning.gunMomentOfInertia)
                let lever = cross(offset, wall.normal)
                let effectiveInverseMass = inverseMass + lever * lever * inverseInertia
                let impulseMagnitude = -(1 + tuning.gunRestitution) * normalSpeed / effectiveInverseMass
                applyImpulse(wall.normal * impulseMagnitude, at: offset, to: &gun, tuning: tuning)
                if impulseMagnitude > 0 {
                    events.append(.wallBounce(side: gun.side, impulse: impulseMagnitude))
                }
            }
        }
        clampVelocity(of: &gun, tuning: tuning)
        return events
    }

    private mutating func resolveGunCollision() -> DuelPhysicsEvent? {
        guard let collision = minimumOverlapBetween(player, bot) else { return nil }
        let normal = collision.normal
        let inverseMass = 1 / max(0.001, tuning.gunMass)
        let penetration = max(0, collision.penetration - 0.01)
        let correction = normal * (penetration * 0.8 / (inverseMass * 2))
        let originalPlayerPosition = player.position
        let originalBotPosition = bot.position
        let offsetPlayer = collision.contact - originalPlayerPosition
        let offsetBot = collision.contact - originalBotPosition
        player.position -= correction * inverseMass
        bot.position += correction * inverseMass

        let velocityPlayer = player.velocity + perpendicular(offsetPlayer) * player.angularVelocity
        let velocityBot = bot.velocity + perpendicular(offsetBot) * bot.angularVelocity
        let relativeVelocity = velocityBot - velocityPlayer
        let normalSpeed = dot(relativeVelocity, normal)
        guard normalSpeed < 0 else { return nil }

        let inertia = max(0.001, tuning.gunMomentOfInertia)
        let playerLever = cross(offsetPlayer, normal)
        let botLever = cross(offsetBot, normal)
        let denominator = inverseMass * 2 + playerLever * playerLever / inertia + botLever * botLever / inertia
        let magnitude = -(1 + tuning.gunRestitution) * normalSpeed / denominator
        let normalImpulse = normal * magnitude
        Self.applyImpulse(-normalImpulse, at: offsetPlayer, to: &player, tuning: tuning)
        Self.applyImpulse(normalImpulse, at: offsetBot, to: &bot, tuning: tuning)

        let afterPlayerVelocity = player.velocity + perpendicular(offsetPlayer) * player.angularVelocity
        let afterBotVelocity = bot.velocity + perpendicular(offsetBot) * bot.angularVelocity
        let tangentVelocity = (afterBotVelocity - afterPlayerVelocity) - normal * dot(afterBotVelocity - afterPlayerVelocity, normal)
        guard length(tangentVelocity) > 1e-8 else { return .gunCollision(impulse: magnitude) }
        let tangent = normalized(tangentVelocity)
        let playerTangentLever = cross(offsetPlayer, tangent)
        let botTangentLever = cross(offsetBot, tangent)
        let tangentDenominator = inverseMass * 2 + playerTangentLever * playerTangentLever / inertia + botTangentLever * botTangentLever / inertia
        let frictionImpulseMagnitude = min(
            magnitude * max(0, tuning.gunFriction),
            abs(dot(afterBotVelocity - afterPlayerVelocity, tangent)) / tangentDenominator
        )
        let frictionImpulse = tangent * -copysign(frictionImpulseMagnitude, dot(afterBotVelocity - afterPlayerVelocity, tangent))
        Self.applyImpulse(-frictionImpulse, at: offsetPlayer, to: &player, tuning: tuning)
        Self.applyImpulse(frictionImpulse, at: offsetBot, to: &bot, tuning: tuning)
        Self.clampVelocity(of: &player, tuning: tuning)
        Self.clampVelocity(of: &bot, tuning: tuning)
        return .gunCollision(impulse: magnitude)
    }

    private func minimumOverlapBetween(
        _ first: DuelPhysicsGunState,
        _ second: DuelPhysicsGunState
    ) -> GunCollision? {
        var best: GunCollision?
        for firstBox in gunBoxes {
            let firstVertices = Self.worldVertices(of: first, box: firstBox)
            for secondBox in gunBoxes {
                let secondVertices = Self.worldVertices(of: second, box: secondBox)
                guard let collision = overlap(
                    firstVertices,
                    secondVertices,
                    centerDelta: second.position - first.position
                ) else { continue }
                if best == nil || collision.penetration < best!.penetration {
                    best = collision
                }
            }
        }
        return best
    }

    private func overlap(
        _ first: [DuelPhysicsVector],
        _ second: [DuelPhysicsVector],
        centerDelta: DuelPhysicsVector
    ) -> GunCollision? {
        let axes = [
            normalized(first[1] - first[0]),
            normalized(first[3] - first[0]),
            normalized(second[1] - second[0]),
            normalized(second[3] - second[0])
        ]
        var smallestSeparation = Double.infinity
        var smallestAxis = DuelPhysicsVector.zero
        for axis in axes {
            let firstProjection = first.map { dot($0, axis) }
            let secondProjection = second.map { dot($0, axis) }
            let firstMin = firstProjection.min()!
            let firstMax = firstProjection.max()!
            let secondMin = secondProjection.min()!
            let secondMax = secondProjection.max()!
            let moveFirstNegative = firstMax - secondMin
            let moveFirstPositive = secondMax - firstMin
            guard moveFirstNegative > 0, moveFirstPositive > 0 else { return nil }

            let separation: Double
            let orientedAxis: DuelPhysicsVector
            if moveFirstNegative < moveFirstPositive {
                separation = moveFirstNegative
                orientedAxis = axis
            } else if moveFirstPositive < moveFirstNegative {
                separation = moveFirstPositive
                orientedAxis = -axis
            } else {
                separation = moveFirstNegative
                orientedAxis = dot(centerDelta, axis) >= 0 ? axis : -axis
            }
            if separation < smallestSeparation {
                smallestSeparation = separation
                smallestAxis = orientedAxis
            }
        }
        let firstSupport = Self.supportPoint(first, axis: smallestAxis, maximum: true)
        let secondSupport = Self.supportPoint(second, axis: smallestAxis, maximum: false)
        return GunCollision(
            normal: smallestAxis,
            penetration: smallestSeparation,
            contact: (firstSupport + secondSupport) * 0.5
        )
    }

    private func sweptBulletHitsGun(
        from start: DuelPhysicsVector,
        to end: DuelPhysicsVector,
        previousGun: DuelPhysicsGunState,
        gun: DuelPhysicsGunState
    ) -> Bool {
        let samples = 4
        let angleDelta = (gun.angle - previousGun.angle).truncatingRemainder(dividingBy: .pi * 2)
        for sample in 0..<samples {
            let startFraction = Double(sample) / Double(samples)
            let endFraction = Double(sample + 1) / Double(samples)
            let midpoint = (startFraction + endFraction) * 0.5
            let bulletStart = lerp(start, end, startFraction)
            let bulletEnd = lerp(start, end, endFraction)
            let targetPosition = lerp(previousGun.position, gun.position, midpoint)
            let targetAngle = previousGun.angle + angleDelta * midpoint
            for box in gunBoxes {
                let rotatedStart = rotate(bulletStart - targetPosition, by: -targetAngle)
                let rotatedEnd = rotate(bulletEnd - targetPosition, by: -targetAngle)
                // The bot sprite and its rendered collider are vertically mirrored in world space.
                let localStart = gun.side == .bot
                    ? vector(x: rotatedStart.x, y: -rotatedStart.y)
                    : rotatedStart
                let localEnd = gun.side == .bot
                    ? vector(x: rotatedEnd.x, y: -rotatedEnd.y)
                    : rotatedEnd
                if segmentIntersectsBox(localStart, localEnd, box: box, expansion: tuning.bulletRadius) {
                    return true
                }
            }
        }
        return false
    }

    private func bulletBoundaryImpact(from start: DuelPhysicsVector, to end: DuelPhysicsVector) -> DuelPhysicsVector? {
        let radius = tuning.bulletRadius
        let left = arena.sideInset + radius
        let right = max(left, arena.width - arena.sideInset - radius)
        let bottom = arena.bottomInset + radius
        let top = max(bottom, arena.height - arena.topInset - radius)
        guard end.x < left || end.x > right || end.y < bottom || end.y > top else { return nil }

        let delta = end - start
        var candidates: [(fraction: Double, position: DuelPhysicsVector)] = []
        if delta.x < 0, end.x < left {
            let fraction = (left - start.x) / delta.x
            let position = start + delta * fraction
            if (0...1).contains(fraction), position.y >= bottom, position.y <= top {
                candidates.append((fraction, position))
            }
        }
        if delta.x > 0, end.x > right {
            let fraction = (right - start.x) / delta.x
            let position = start + delta * fraction
            if (0...1).contains(fraction), position.y >= bottom, position.y <= top {
                candidates.append((fraction, position))
            }
        }
        if delta.y < 0, end.y < bottom {
            let fraction = (bottom - start.y) / delta.y
            let position = start + delta * fraction
            if (0...1).contains(fraction), position.x >= left, position.x <= right {
                candidates.append((fraction, position))
            }
        }
        if delta.y > 0, end.y > top {
            let fraction = (top - start.y) / delta.y
            let position = start + delta * fraction
            if (0...1).contains(fraction), position.x >= left, position.x <= right {
                candidates.append((fraction, position))
            }
        }
        if let firstImpact = candidates.min(by: { $0.fraction < $1.fraction }) {
            return firstImpact.position
        }

        // A segment that crosses a corner can miss both single-edge validity tests.
        return vector(x: min(right, max(left, end.x)), y: min(top, max(bottom, end.y)))
    }

    private func segmentIntersectsBox(
        _ start: DuelPhysicsVector,
        _ end: DuelPhysicsVector,
        box: GunBox,
        expansion: Double
    ) -> Bool {
        let minX = box.center.x - box.halfWidth - expansion
        let maxX = box.center.x + box.halfWidth + expansion
        let minY = box.center.y - box.halfHeight - expansion
        let maxY = box.center.y + box.halfHeight + expansion
        let delta = end - start
        var minimum = 0.0
        var maximum = 1.0

        for (origin, direction, lower, upper) in [
            (start.x, delta.x, minX, maxX),
            (start.y, delta.y, minY, maxY)
        ] {
            if abs(direction) < 1e-12 {
                if origin < lower || origin > upper { return false }
                continue
            }
            let first = (lower - origin) / direction
            let second = (upper - origin) / direction
            minimum = max(minimum, min(first, second))
            maximum = min(maximum, max(first, second))
            if minimum > maximum { return false }
        }
        return true
    }

    private static func worldVertices(of gun: DuelPhysicsGunState) -> [DuelPhysicsVector] {
        gunBoxes.flatMap { worldVertices(of: gun, box: $0) }
    }

    private static func hasTouchedFloor(_ gun: DuelPhysicsGunState, arena: DuelPhysicsArena) -> Bool {
        let lowestPoint = worldVertices(of: gun).map(\.y).min() ?? gun.position.y
        return lowestPoint <= arena.bottomInset + 1e-5
    }

    private static func worldVertices(of gun: DuelPhysicsGunState, box: GunBox) -> [DuelPhysicsVector] {
        let localCorners = [
            vector(x: box.center.x - box.halfWidth, y: box.center.y - box.halfHeight),
            vector(x: box.center.x + box.halfWidth, y: box.center.y - box.halfHeight),
            vector(x: box.center.x + box.halfWidth, y: box.center.y + box.halfHeight),
            vector(x: box.center.x - box.halfWidth, y: box.center.y + box.halfHeight)
        ]
        return localCorners.map { corner in
            // Match the bot sprite's vertical mirror before rotating it toward the player.
            let localCorner = gun.side == .bot
                ? vector(x: corner.x, y: -corner.y)
                : corner
            return gun.position + rotate(localCorner, by: gun.angle)
        }
    }

    private static func supportPoint(
        _ points: [DuelPhysicsVector],
        axis: DuelPhysicsVector,
        maximum: Bool
    ) -> DuelPhysicsVector {
        guard !points.isEmpty else { return .zero }
        let projections = points.map { dot($0, axis) }
        let target = maximum ? projections.max()! : projections.min()!
        let supports = zip(points, projections).filter { abs($0.1 - target) < 1e-7 }.map(\.0)
        return supports.reduce(.zero, +) * (1 / Double(max(1, supports.count)))
    }

    private static func applyImpulse(
        _ impulse: DuelPhysicsVector,
        at offset: DuelPhysicsVector,
        to gun: inout DuelPhysicsGunState,
        tuning: DuelPhysicsTuning
    ) {
        gun.velocity += impulse * (1 / max(0.001, tuning.gunMass))
        gun.angularVelocity += cross(offset, impulse) / max(0.001, tuning.gunMomentOfInertia)
    }

    private static func clampVelocity(of gun: inout DuelPhysicsGunState, tuning: DuelPhysicsTuning) {
        let speed = length(gun.velocity)
        if speed > tuning.maximumGunLinearSpeed, speed > 0 {
            gun.velocity *= tuning.maximumGunLinearSpeed / speed
        }
        gun.angularVelocity = min(tuning.maximumGunAngularSpeed, max(-tuning.maximumGunAngularSpeed, gun.angularVelocity))
    }

    private mutating func setGun(_ gun: DuelPhysicsGunState) {
        if gun.side == .player {
            player = gun
        } else {
            bot = gun
        }
    }
}

private struct GunBox {
    var center: DuelPhysicsVector
    var halfWidth: Double
    var halfHeight: Double
}

private struct GunCollision {
    var normal: DuelPhysicsVector
    var penetration: Double
    var contact: DuelPhysicsVector
}

private let baseGunBoxes = [
    GunBox(center: vector(x: 8, y: 1), halfWidth: 32, halfHeight: 7),
    GunBox(center: vector(x: 7, y: -16), halfWidth: 6.5, halfHeight: 12.5)
]
private let gunBoxes = baseGunBoxes.map {
    GunBox(
        center: $0.center * DuelPhysicsTuning.gunScale,
        halfWidth: $0.halfWidth * DuelPhysicsTuning.gunScale,
        halfHeight: $0.halfHeight * DuelPhysicsTuning.gunScale
    )
}

private func vector(x: Double, y: Double) -> DuelPhysicsVector {
    DuelPhysicsVector(x: x, y: y)
}

private func +(lhs: DuelPhysicsVector, rhs: DuelPhysicsVector) -> DuelPhysicsVector {
    vector(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
}

private func -(lhs: DuelPhysicsVector, rhs: DuelPhysicsVector) -> DuelPhysicsVector {
    vector(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
}

private prefix func -(value: DuelPhysicsVector) -> DuelPhysicsVector {
    vector(x: -value.x, y: -value.y)
}

private func *(lhs: DuelPhysicsVector, rhs: Double) -> DuelPhysicsVector {
    vector(x: lhs.x * rhs, y: lhs.y * rhs)
}

private func *(lhs: Double, rhs: DuelPhysicsVector) -> DuelPhysicsVector {
    rhs * lhs
}

private func +=(lhs: inout DuelPhysicsVector, rhs: DuelPhysicsVector) {
    lhs = lhs + rhs
}

private func -=(lhs: inout DuelPhysicsVector, rhs: DuelPhysicsVector) {
    lhs = lhs - rhs
}

private func *=(lhs: inout DuelPhysicsVector, rhs: Double) {
    lhs = lhs * rhs
}

private func dot(_ lhs: DuelPhysicsVector, _ rhs: DuelPhysicsVector) -> Double {
    lhs.x * rhs.x + lhs.y * rhs.y
}

private func cross(_ lhs: DuelPhysicsVector, _ rhs: DuelPhysicsVector) -> Double {
    lhs.x * rhs.y - lhs.y * rhs.x
}

private func length(_ value: DuelPhysicsVector) -> Double {
    sqrt(dot(value, value))
}

private func normalized(_ value: DuelPhysicsVector) -> DuelPhysicsVector {
    let magnitude = length(value)
    return magnitude > 1e-12 ? value * (1 / magnitude) : .zero
}

private func rotate(_ value: DuelPhysicsVector, by angle: Double) -> DuelPhysicsVector {
    let cosine = cos(angle)
    let sine = sin(angle)
    return vector(x: value.x * cosine - value.y * sine, y: value.x * sine + value.y * cosine)
}

private func perpendicular(_ value: DuelPhysicsVector) -> DuelPhysicsVector {
    vector(x: -value.y, y: value.x)
}

private func lerp(_ start: DuelPhysicsVector, _ end: DuelPhysicsVector, _ fraction: Double) -> DuelPhysicsVector {
    start + (end - start) * fraction
}
