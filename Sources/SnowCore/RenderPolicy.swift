import Foundation

/// Always runs in an economical rendering envelope that scales down further on battery,
/// thermal pressure, or Reduce Motion.
public struct RenderPolicy: Equatable, Sendable {
    public var framesPerSecond: Int
    public var particleScale: Float
    public var renderScale: Float
    public var reducedMotion: Bool
    public var suspended: Bool

    public init(lowPower: Bool, thermalLevel: Int, reducedMotion: Bool) {
        self.reducedMotion = reducedMotion
        suspended = thermalLevel >= 3
        if reducedMotion {
            framesPerSecond = 15
            particleScale = 0
            renderScale = 1
        } else if thermalLevel >= 2 {
            framesPerSecond = 15
            particleScale = 0.35
            renderScale = 1
        } else if lowPower {
            framesPerSecond = 18
            particleScale = 0.65
            renderScale = 1
        } else {
            framesPerSecond = 24
            particleScale = 1
            renderScale = 1
        }
    }
}

public struct SimulationBudget: Sendable {
    public static let maximumFlakes = 900
    public let flakes: Int

    public init(flakes: Int = 450) {
        self.flakes = max(0, min(Self.maximumFlakes, flakes))
    }

    public static func recommendedFlakes(forArea area: Double) -> Int {
        let clampedArea = area.isFinite ? max(1, area) : 1
        return min(maximumFlakes, max(200, Int(clampedArea / 1_000_000 * 380)))
    }
}
