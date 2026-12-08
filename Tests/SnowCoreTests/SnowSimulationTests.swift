import Foundation
import Testing
@testable import SnowCore

struct SnowSimulationTests {
    @Test func defaultIntensityIsTwentyPercent() {
        let simulation = SnowSimulation(size: SIMD2(1200, 800), budget: SimulationBudget(flakes: 500), seed: 1)
        #expect(simulation.intensityPercent == 20)
        #expect(simulation.targetFlakeCount == 100)
    }

    @Test func intensityClampsAndScalesFlakeCount() {
        let simulation = SnowSimulation(size: SIMD2(1200, 800), budget: SimulationBudget(flakes: 400), seed: 2)
        simulation.intensityPercent = 0
        #expect(simulation.intensityPercent == 1)
        #expect(simulation.targetFlakeCount >= 1)

        simulation.intensityPercent = 250
        #expect(simulation.intensityPercent == 100)
        #expect(simulation.targetFlakeCount == 400)

        simulation.intensityPercent = 50
        simulation.step(dt: 1 / 24)
        #expect(simulation.flakes.count == 200)

        simulation.intensityPercent = 25
        simulation.step(dt: 1 / 24)
        #expect(simulation.flakes.count == 100)
    }

    @Test func ignoresNonFiniteOrNonPositiveDeltaTime() {
        let simulation = SnowSimulation(size: SIMD2(800, 600), budget: SimulationBudget(flakes: 100), seed: 3)
        simulation.step(dt: 0)
        simulation.step(dt: -0.5)
        simulation.step(dt: .nan)
        simulation.step(dt: .infinity)
        #expect(simulation.flakes.isEmpty)
    }

    @Test func initialSpawnDistributesFlakesAndRecyclesPastBottomEdge() {
        let simulation = SnowSimulation(size: SIMD2(800, 600), budget: SimulationBudget(flakes: 200), seed: 7)
        simulation.intensityPercent = 100
        simulation.step(dt: 1 / 24)

        #expect(simulation.flakes.contains(where: { $0.position.y > 300 }))

        for _ in 0..<2000 {
            simulation.step(dt: 0.05)
        }
        for flake in simulation.flakes {
            #expect(flake.position.y >= -(flake.radius + 10))
            #expect(flake.position.y <= 600 + flake.radius + 10)
        }
    }

    @Test func economicalRenderPolicyAndBudgetBounds() {
        let normal = RenderPolicy(lowPower: false, thermalLevel: 0, reducedMotion: false)
        #expect(normal.framesPerSecond == 24)
        #expect(normal.renderScale == 1)
        #expect(normal.particleScale == 1)
        #expect(!normal.suspended)

        let lowPower = RenderPolicy(lowPower: true, thermalLevel: 0, reducedMotion: false)
        #expect(lowPower.framesPerSecond == 18)
        #expect(lowPower.particleScale < 1)

        let serious = RenderPolicy(lowPower: false, thermalLevel: 2, reducedMotion: false)
        #expect(serious.framesPerSecond == 15)
        #expect(serious.particleScale < 0.5)

        let reduced = RenderPolicy(lowPower: false, thermalLevel: 0, reducedMotion: true)
        #expect(reduced.particleScale == 0)

        let critical = RenderPolicy(lowPower: false, thermalLevel: 3, reducedMotion: false)
        #expect(critical.suspended)

        #expect(SimulationBudget.recommendedFlakes(forArea: 0) == 200)
        #expect(SimulationBudget.recommendedFlakes(forArea: .nan) == 200)
        #expect(SimulationBudget.recommendedFlakes(forArea: 20_000_000) == SimulationBudget.maximumFlakes)
    }

    @Test func cafeLightsLayoutHangsBelowTopInsetAndHandlesNarrowWidths() {
        let layout = CafeLightsLayout(width: 1200, topY: 32, swagCount: 4, sag: 24, bulbsPerSwag: 5)
        #expect(layout.swags.count == 4)
        #expect(layout.bulbs.count == 20)

        for swag in layout.swags {
            #expect(abs(swag.start.y - 32) < 0.001)
            #expect(abs(swag.end.y - 32) < 0.001)
        }

        // First bulb hangs on the downward left slope; last bulb of first swag on upward right slope.
        #expect(layout.bulbs[0].angle > 0)
        #expect(layout.bulbs[4].angle < 0)
        #expect(layout.bulbs[0].anchor.y > 32)

        for index in 0..<5 {
            #expect(layout.bulbs[index].colorIndex == index)
        }

        let narrow = CafeLightsLayout(width: 10, topY: 0, swagCount: 1, sag: 12, bulbsPerSwag: 1)
        #expect(narrow.swags.count == 1)
        #expect(narrow.bulbs.count == 2)

        for bulb in layout.bulbs {
            let value = CafeLightsLayout.twinkleBrightness(for: bulb, at: 12.34, reducedMotion: false)
            #expect(value >= 0.50)
            #expect(value <= 1.0)
            #expect(abs(CafeLightsLayout.twinkleBrightness(for: bulb, at: 12.34, reducedMotion: true) - 0.90) < 0.001)
        }
    }
}
