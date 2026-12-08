import Foundation

struct RandomSource: Sendable {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 1 : seed
    }

    mutating func unit() -> Float {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Float(state >> 40) / Float(1 << 24)
    }

    mutating func value(_ lower: Float, _ upper: Float) -> Float {
        lower + (upper - lower) * unit()
    }
}
