import Foundation

public struct SnowParticle: Sendable {
    public var position: SIMD2<Float>
    public var velocity: SIMD2<Float>
    public var radius: Float
    public var opacity: Float
    public var swayAmplitude: Float
    public var swaySpeed: Float
    var phase: Float

    public init(
        position: SIMD2<Float>,
        velocity: SIMD2<Float>,
        radius: Float,
        opacity: Float,
        swayAmplitude: Float = 8,
        swaySpeed: Float = 0.85,
        phase: Float = 0
    ) {
        self.position = position
        self.velocity = velocity
        self.radius = radius
        self.opacity = opacity
        self.swayAmplitude = swayAmplitude
        self.swaySpeed = swaySpeed
        self.phase = phase
    }
}

/// GPU layout matches Metal: 16 bytes per falling-flake instance.
public struct ParticleInstance: Sendable {
    public var position: SIMD2<Float>
    public var radius: Float
    public var opacity: Float

    public init(_ particle: SnowParticle) {
        position = particle.position
        radius = particle.radius
        opacity = particle.opacity
    }
}
