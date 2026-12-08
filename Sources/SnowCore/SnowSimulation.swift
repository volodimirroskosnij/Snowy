import Foundation

/// Pure Modern snowfall simulation with fixed Calm drift, no surface collisions,
/// and no pointer interaction.
public final class SnowSimulation {
    public static let defaultIntensityPercent = 20

    public let size: SIMD2<Float>
    public let budget: SimulationBudget
    public internal(set) var flakes: [SnowParticle] = []

    /// User-configurable snowfall intensity percentage in 1...100.
    public var intensityPercent: Int = defaultIntensityPercent {
        didSet {
            let clamped = max(1, min(100, intensityPercent))
            if intensityPercent != clamped { intensityPercent = clamped }
        }
    }

    public var reducedMotion = false
    public var particleScale: Float = 1

    private var random: RandomSource
    private var breezePhasePrimary: Float = 0
    private var breezePhaseSecondary: Float = 0

    public init(size: SIMD2<Float>, budget: SimulationBudget = SimulationBudget(), seed: UInt64 = 1) {
        let width = size.x.isFinite ? max(1, min(65_536, size.x)) : 1
        let height = size.y.isFinite ? max(1, min(65_536, size.y)) : 1
        self.size = SIMD2(width, height)
        self.budget = budget
        random = RandomSource(seed: seed)
        flakes.reserveCapacity(budget.flakes)
    }

    public var targetFlakeCount: Int {
        guard !reducedMotion, budget.flakes > 0 else { return 0 }
        let intensityFraction = Float(max(1, min(100, intensityPercent))) / 100
        let scale = max(0, min(1, particleScale))
        guard scale > 0 else { return 0 }
        return max(1, min(budget.flakes, Int((Float(budget.flakes) * intensityFraction * scale).rounded())))
    }

    public func step(dt rawDT: Float) {
        guard rawDT.isFinite, rawDT > 0 else { return }
        let dt = min(rawDT, 0.05)

        breezePhasePrimary = (breezePhasePrimary + dt * 0.21).truncatingRemainder(dividingBy: .pi * 2)
        breezePhaseSecondary = (breezePhaseSecondary + dt * 0.07).truncatingRemainder(dividingBy: .pi * 2)

        let desired = targetFlakeCount
        if flakes.count > desired {
            flakes.removeLast(flakes.count - desired)
        }
        while flakes.count < desired {
            flakes.append(makeFlake(scattered: true))
        }

        // Fixed Calm breeze: subtle ambient sway without directional gusts.
        let ambientBreeze = sin(breezePhasePrimary) * 4 + sin(breezePhaseSecondary) * 2.5

        for index in flakes.indices {
            var flake = flakes[index]
            flake.phase += dt * flake.swaySpeed
            if flake.phase > .pi * 2 { flake.phase -= .pi * 2 }

            let vx = flake.velocity.x + ambientBreeze + sin(flake.phase) * flake.swayAmplitude
            flake.position.x += vx * dt
            flake.position.y += flake.velocity.y * dt

            let margin = flake.radius + 8
            if flake.position.y > size.y + margin {
                flake = makeFlake(scattered: false)
            } else {
                if flake.position.x < -margin { flake.position.x = size.x + margin * 0.5 }
                if flake.position.x > size.x + margin { flake.position.x = -margin * 0.5 }
            }
            flakes[index] = flake
        }
    }

    private func makeFlake(scattered: Bool) -> SnowParticle {
        let depth = random.unit()
        // Soft Modern circular bokeh flakes with smooth depth layering.
        let radius = 0.85 + depth * depth * 2.15
        let fallSpeed = 20 + depth * 36
        let horizontalDrift = random.value(-4.5, 4.5)
        let opacity = 0.22 + depth * 0.48
        let minX = min(radius, size.x * 0.5)
        let maxX = max(minX, size.x - minX)
        let x = random.value(minX, maxX)
        let y = scattered ? random.value(0, size.y) : -radius - 4

        return SnowParticle(
            position: SIMD2(x, y),
            velocity: SIMD2(horizontalDrift, fallSpeed),
            radius: radius,
            opacity: opacity,
            swayAmplitude: 4.5 + (1 - depth) * 5.5,
            swaySpeed: 0.65 + depth * 0.55,
            phase: random.value(0, .pi * 2)
        )
    }
}
