import AppKit
import MetalKit
import SnowCore

@MainActor
final class MetalContext {
    let device: MTLDevice
    let queue: MTLCommandQueue
    let flakePipeline: MTLRenderPipelineState

    init() throws {
        // Economical: prefer integrated/low-power GPU so decorative snow does not wake discrete GPUs.
        guard let device = MTLCopyAllDevices().first(where: { $0.isLowPower && !$0.isRemovable })
                ?? MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else {
            throw RendererError.unavailable
        }
        self.device = device
        self.queue = queue
        queue.label = "Snowy shared render queue"

        let library: MTLLibrary
        if let url = Bundle.main.url(forResource: "Snow", withExtension: "metallib") {
            library = try device.makeLibrary(URL: url)
        } else if let url = Self.findMetalSourceURL() {
            library = try device.makeLibrary(source: String(contentsOf: url, encoding: .utf8), options: nil)
        } else {
            throw RendererError.missingShaders
        }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "flakeVertex"
        descriptor.vertexFunction = library.makeFunction(name: "flakeVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "flakeFragment")
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = .bgra8Unorm
        attachment.isBlendingEnabled = true
        attachment.sourceRGBBlendFactor = .one
        attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
        attachment.sourceAlphaBlendFactor = .one
        attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        flakePipeline = try device.makeRenderPipelineState(descriptor: descriptor)
    }

    private static func findMetalSourceURL() -> URL? {
        if let direct = Bundle.main.url(forResource: "Snow", withExtension: "metal") {
            return direct
        }
        let candidateRoots = [
            Bundle.main.resourceURL,
            Bundle.main.bundleURL,
            Bundle.main.executableURL?.deletingLastPathComponent()
        ].compactMap { $0 }
        for root in candidateRoots {
            let bundleURL = root.appendingPathComponent("Snowy_Snowy.bundle")
            if let resourceBundle = Bundle(url: bundleURL),
               let url = resourceBundle.url(forResource: "Snow", withExtension: "metal") {
                return url
            }
        }
        return nil
    }
}

enum RendererError: Error {
    case unavailable, missingShaders, allocationFailed
}

@MainActor
final class MetalRenderer: NSObject, MTKViewDelegate {
    let simulation: SnowSimulation
    let view: MTKView
    var onFailure: (() -> Void)?

    private let context: MetalContext
    private let inFlight = DispatchSemaphore(value: 2)
    private var lastFrame: TimeInterval?
    private var slotIndex = 0
    private var particleSlots: [MTLBuffer] = []

    init(context: MetalContext, size: CGSize, budget: SimulationBudget, seed: UInt64) throws {
        self.context = context
        simulation = SnowSimulation(size: SIMD2(Float(size.width), Float(size.height)), budget: budget, seed: seed)
        view = MTKView(frame: CGRect(origin: .zero, size: size), device: context.device)
        super.init()

        view.isPaused = true
        view.enableSetNeedsDisplay = false
        view.autoResizeDrawable = false
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColorMake(0, 0, 0, 0)
        view.framebufferOnly = true
        view.depthStencilPixelFormat = .invalid
        view.sampleCount = 1
        view.layer?.isOpaque = false
        if let layer = view.layer as? CAMetalLayer {
            layer.isOpaque = false
            layer.maximumDrawableCount = 2
            layer.presentsWithTransaction = false
        }
        view.delegate = self

        let bufferSize = max(16, budget.flakes * MemoryLayout<ParticleInstance>.stride)
        for _ in 0..<2 {
            guard let buffer = context.device.makeBuffer(length: bufferSize, options: .cpuCacheModeWriteCombined) else {
                throw RendererError.allocationFailed
            }
            particleSlots.append(buffer)
        }
    }

    func apply(policy: RenderPolicy, scale: CGFloat, paused: Bool) {
        simulation.reducedMotion = policy.reducedMotion
        simulation.particleScale = policy.particleScale
        view.preferredFramesPerSecond = policy.framesPerSecond

        let drawableSize = CGSize(
            width: max(1, (view.bounds.width * scale).rounded(.down)),
            height: max(1, (view.bounds.height * scale).rounded(.down))
        )
        if view.drawableSize != drawableSize { view.drawableSize = drawableSize }

        if view.isPaused != paused {
            lastFrame = nil
            view.isPaused = paused
        }
        if paused { view.releaseDrawables() }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard inFlight.wait(timeout: .now()) == .success else { return }
        var submitted = false
        defer { if !submitted { inFlight.signal() } }

        let now = CACurrentMediaTime()
        let dt = Float(lastFrame.map { now - $0 } ?? (1 / Double(max(1, view.preferredFramesPerSecond))))
        lastFrame = now
        simulation.step(dt: dt)

        guard let pass = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let command = context.queue.makeCommandBuffer(),
              let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return }

        let count = simulation.flakes.count
        if count > 0 {
            let slot = particleSlots[slotIndex]
            let particles = slot.contents().bindMemory(to: ParticleInstance.self, capacity: count)
            for (index, particle) in simulation.flakes.enumerated() {
                particles[index] = ParticleInstance(particle)
            }
            if slot.storageMode == .managed {
                slot.didModifyRange(0..<(count * MemoryLayout<ParticleInstance>.stride))
            }

            var viewport = simulation.size
            encoder.setVertexBytes(&viewport, length: MemoryLayout<SIMD2<Float>>.stride, index: 1)
            encoder.setRenderPipelineState(context.flakePipeline)
            encoder.setVertexBuffer(slot, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: count)
        }

        encoder.endEncoding()
        command.present(drawable)

        let semaphore = inFlight
        let reportFailure: @Sendable () -> Void = { [weak self] in
            Task { @MainActor in self?.onFailure?() }
        }
        Self.attachCompletionHandler(to: command, semaphore: semaphore, onFailure: reportFailure)
        submitted = true
        slotIndex = (slotIndex + 1) % particleSlots.count
        command.commit()
    }

    nonisolated private static func attachCompletionHandler(
        to command: MTLCommandBuffer,
        semaphore: DispatchSemaphore,
        onFailure: @escaping @Sendable () -> Void
    ) {
        command.addCompletedHandler { completed in
            semaphore.signal()
            if completed.status == .error {
                onFailure()
            }
        }
    }
}
