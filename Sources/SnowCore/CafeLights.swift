import Foundation

/// Pure geometry and twinkle state for top-only static Multicolor Café Globes lights.
public struct CafeLightsLayout: Equatable, Sendable {
    public struct BulbColor: Equatable, Sendable {
        public let r: Float
        public let g: Float
        public let b: Float

        public init(r: Float, g: Float, b: Float) {
            self.r = r
            self.g = g
            self.b = b
        }
    }

    public struct Swag: Equatable, Sendable {
        public let start: SIMD2<Float>
        public let control: SIMD2<Float>
        public let end: SIMD2<Float>
    }

    public struct Bulb: Equatable, Sendable {
        public let index: Int
        public let anchor: SIMD2<Float>
        /// Outward downward angle in radians for a top-left (+Y down) coordinate space.
        public let angle: Float
        public let colorIndex: Int
        public let phase: Float
        public let speed: Float
    }

    /// Multicolor Café Globes palette: Red, Green, Blue, Gold, Orange.
    public static let palette: [BulbColor] = [
        BulbColor(r: 0.92, g: 0.21, b: 0.20), // Red
        BulbColor(r: 0.16, g: 0.78, b: 0.34), // Green
        BulbColor(r: 0.20, g: 0.46, b: 0.98), // Blue
        BulbColor(r: 0.96, g: 0.74, b: 0.18), // Gold/Yellow
        BulbColor(r: 0.95, g: 0.49, b: 0.13)  // Orange
    ]

    public let swags: [Swag]
    public let bulbs: [Bulb]

    public init(width: Float, topY: Float, swagCount: Int? = nil, sag: Float = 26, bulbsPerSwag: Int? = nil) {
        let safeWidth = max(40, width.isFinite ? width : 40)
        let resolvedSwags = max(1, swagCount ?? max(4, Int((safeWidth / 250).rounded())))
        let swagWidth = safeWidth / Float(resolvedSwags)
        let resolvedBulbsPerSwag = max(2, bulbsPerSwag ?? max(4, min(7, Int((swagWidth / 46).rounded()))))

        var builtSwags: [Swag] = []
        var builtBulbs: [Bulb] = []
        builtSwags.reserveCapacity(resolvedSwags)
        builtBulbs.reserveCapacity(resolvedSwags * resolvedBulbsPerSwag)

        var bulbIndex = 0
        for swagIndex in 0..<resolvedSwags {
            let x0 = Float(swagIndex) * swagWidth
            let x1 = Float(swagIndex + 1) * swagWidth
            // Quadratic Bezier control point at y = topY + 2 * sag places midpoint at y = topY + sag.
            let start = SIMD2<Float>(x0, topY)
            let control = SIMD2<Float>((x0 + x1) * 0.5, topY + sag * 2)
            let end = SIMD2<Float>(x1, topY)
            builtSwags.append(Swag(start: start, control: control, end: end))

            let minT: Float = 0.16
            let maxT: Float = 0.84
            for slot in 0..<resolvedBulbsPerSwag {
                let fraction = resolvedBulbsPerSwag == 1
                    ? 0.5
                    : minT + (maxT - minT) * Float(slot) / Float(resolvedBulbsPerSwag - 1)
                let oneMinus = 1 - fraction
                let point = oneMinus * oneMinus * start
                    + 2 * oneMinus * fraction * control
                    + fraction * fraction * end
                let tangent = 2 * oneMinus * (control - start) + 2 * fraction * (end - control)
                // Positive angle tilts down-left in top-left coords; damp gently for natural drape.
                let angle = atan2(tangent.y, max(1, tangent.x)) * 0.72
                let phase = Float((bulbIndex * 73 + 19) % 360) * (.pi / 180)
                let speed: Float = 1.65 + Float((bulbIndex * 29) % 7) * 0.24
                builtBulbs.append(Bulb(
                    index: bulbIndex,
                    anchor: point,
                    angle: angle,
                    colorIndex: bulbIndex % Self.palette.count,
                    phase: phase,
                    speed: speed
                ))
                bulbIndex += 1
            }
        }

        swags = builtSwags
        bulbs = builtBulbs
    }

    /// Twinkle brightness in 0.50...1.0 for smooth, cozy sparkle without harsh flashing.
    public static func twinkleBrightness(for bulb: Bulb, at time: Double, reducedMotion: Bool) -> Float {
        guard !reducedMotion else { return 0.90 }
        let t = Float(time.truncatingRemainder(dividingBy: 3600))
        let primary = 0.5 + 0.5 * sin(t * bulb.speed + bulb.phase)
        let shimmer = 0.5 + 0.5 * sin(t * (bulb.speed * 0.57) + bulb.phase * 1.7)
        let level = pow(primary, 1.5) * 0.75 + shimmer * 0.25
        return 0.50 + 0.50 * max(0, min(1, level))
    }
}
