import AppKit
import QuartzCore
import SnowCore
import SwiftUI

private final class FlippedLayerView: NSView {
    var onResize: ((CGSize) -> Void)?
    override var isFlipped: Bool { true }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        onResize?(newSize)
    }
}

/// Pre-rendered Retina sprites + shared drawing helpers for Café Globes bulbs.
@MainActor
enum CafeGlobeArtwork {
    static let desktopBulbRadius: CGFloat = 6.2
    static let previewBulbRadius: CGFloat = 6.8

    private static var cachedDesktopSprites: [Int: [CGImage]] = [:]
    private static var cachedPreviewSprites: [CGImage]?

    static func desktopSprites(scale: CGFloat) -> [CGImage] {
        let spriteScale = max(1, min(3, Int(scale.rounded())))
        if let cached = cachedDesktopSprites[spriteScale] { return cached }
        let sprites = CafeLightsLayout.palette.map {
            renderBulbSprite(color: $0, bulbRadius: desktopBulbRadius, scale: CGFloat(spriteScale))
        }
        cachedDesktopSprites[spriteScale] = sprites
        return sprites
    }

    static func previewSprites() -> [CGImage] {
        if let cachedPreviewSprites { return cachedPreviewSprites }
        let sprites = CafeLightsLayout.palette.map {
            renderBulbSprite(color: $0, bulbRadius: previewBulbRadius, scale: 2)
        }
        cachedPreviewSprites = sprites
        return sprites
    }

    static func spriteExtent(bulbRadius: CGFloat) -> CGSize {
        let haloRadius = bulbRadius * 2.55
        let width = ceil(haloRadius * 2 + 4)
        let height = ceil(bulbRadius * 0.95 + bulbRadius * 2 + haloRadius * 1.3 + 4)
        return CGSize(width: width, height: height)
    }

    /// Anchor point inside the sprite corresponding to where the bulb cap meets the wire.
    static func wireAnchorNormalized(bulbRadius: CGFloat) -> CGPoint {
        let size = spriteExtent(bulbRadius: bulbRadius)
        let anchorFromTop: CGFloat = 2
        return CGPoint(x: 0.5, y: anchorFromTop / max(1, size.height))
    }

    static func makeCablePath(for layout: CafeLightsLayout) -> CGPath {
        let path = CGMutablePath()
        guard let first = layout.swags.first else { return path }
        path.move(to: CGPoint(x: CGFloat(first.start.x), y: CGFloat(first.start.y)))
        for swag in layout.swags {
            path.addQuadCurve(
                to: CGPoint(x: CGFloat(swag.end.x), y: CGFloat(swag.end.y)),
                control: CGPoint(x: CGFloat(swag.control.x), y: CGFloat(swag.control.y))
            )
        }
        return path
    }

    /// Renders a Café Globe sprite in top-left pixel coordinates (socket at top, glass globe below).
    private static func renderBulbSprite(color: CafeLightsLayout.BulbColor,
                                         bulbRadius: CGFloat,
                                         scale: CGFloat) -> CGImage {
        let extent = spriteExtent(bulbRadius: bulbRadius)
        let pixelWidth = max(1, Int((extent.width * scale).rounded()))
        let pixelHeight = max(1, Int((extent.height * scale).rounded()))
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(
            data: nil,
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.translateBy(x: 0, y: CGFloat(pixelHeight))
        context.scaleBy(x: scale, y: -scale)

        let centerX = extent.width * 0.5
        let socketTopY: CGFloat = 2
        let socketHeight = bulbRadius * 0.85
        let socketWidth = bulbRadius * 0.78
        let globeCenterY = socketTopY + socketHeight + bulbRadius * 0.92
        let globeCenter = CGPoint(x: centerX, y: globeCenterY)
        let haloRadius = bulbRadius * 2.5

        let cr = CGFloat(color.r)
        let cg = CGFloat(color.g)
        let cb = CGFloat(color.b)

        // Soft colored ambient halo.
        let haloColors = [
            CGColor(colorSpace: space, components: [cr, cg, cb, 0.55])!,
            CGColor(colorSpace: space, components: [cr, cg, cb, 0.22])!,
            CGColor(colorSpace: space, components: [cr, cg, cb, 0.0])!
        ] as CFArray
        let haloGradient = CGGradient(colorsSpace: space, colors: haloColors, locations: [0.0, 0.42, 1.0])!
        context.drawRadialGradient(
            haloGradient,
            startCenter: globeCenter,
            startRadius: 0,
            endCenter: globeCenter,
            endRadius: haloRadius,
            options: []
        )

        // Dark socket collar connecting cable to glass globe.
        let socketRect = CGRect(
            x: centerX - socketWidth * 0.5,
            y: socketTopY,
            width: socketWidth,
            height: socketHeight + 1.5
        )
        let socketPath = CGPath(roundedRect: socketRect, cornerWidth: 1.4, cornerHeight: 1.4, transform: nil)
        context.setFillColor(CGColor(colorSpace: space, components: [0.11, 0.13, 0.13, 1.0])!)
        context.addPath(socketPath)
        context.fillPath()
        context.setStrokeColor(CGColor(colorSpace: space, components: [0.34, 0.39, 0.37, 0.75])!)
        context.setLineWidth(0.6)
        context.addPath(socketPath)
        context.strokePath()

        // Translucent colored glass bulb fill.
        let globeRect = CGRect(
            x: globeCenter.x - bulbRadius,
            y: globeCenter.y - bulbRadius,
            width: bulbRadius * 2,
            height: bulbRadius * 2
        )
        context.saveGState()
        context.addEllipse(in: globeRect)
        context.clip()

        let glassColors = [
            CGColor(colorSpace: space, components: [min(1, cr * 1.15 + 0.18), min(1, cg * 1.15 + 0.18), min(1, cb * 1.15 + 0.18), 0.96])!,
            CGColor(colorSpace: space, components: [cr * 0.88, cg * 0.88, cb * 0.88, 0.88])!,
            CGColor(colorSpace: space, components: [cr * 0.52, cg * 0.52, cb * 0.52, 0.92])!
        ] as CFArray
        let glassGradient = CGGradient(colorsSpace: space, colors: glassColors, locations: [0.0, 0.65, 1.0])!
        context.drawRadialGradient(
            glassGradient,
            startCenter: CGPoint(x: globeCenter.x, y: globeCenter.y - bulbRadius * 0.15),
            startRadius: 0,
            endCenter: globeCenter,
            endRadius: bulbRadius * 1.05,
            options: []
        )

        // Soft incandescent center warmth + clean glowing filament arch inside bulb.
        let innerGlowColors = [
            CGColor(colorSpace: space, components: [1.0, 0.96, 0.82, 0.42])!,
            CGColor(colorSpace: space, components: [1.0, 0.90, 0.68, 0.0])!
        ] as CFArray
        let innerGlow = CGGradient(colorsSpace: space, colors: innerGlowColors, locations: [0.0, 1.0])!
        context.drawRadialGradient(
            innerGlow,
            startCenter: globeCenter,
            startRadius: 0,
            endCenter: globeCenter,
            endRadius: bulbRadius * 0.68,
            options: []
        )

        context.setStrokeColor(CGColor(colorSpace: space, components: [1.0, 0.98, 0.88, 0.95])!)
        context.setLineWidth(max(0.85, bulbRadius * 0.13))
        context.setLineCap(.round)
        context.setLineJoin(.round)
        let stemWidth = bulbRadius * 0.20
        let filTop = globeCenter.y - bulbRadius * 0.82
        let filLoopBottom = globeCenter.y + bulbRadius * 0.22
        let filLoopApex = globeCenter.y - bulbRadius * 0.18
        context.move(to: CGPoint(x: globeCenter.x - stemWidth, y: filTop))
        context.addLine(to: CGPoint(x: globeCenter.x - stemWidth * 0.8, y: filLoopBottom))
        context.addQuadCurve(
            to: CGPoint(x: globeCenter.x + stemWidth * 0.8, y: filLoopBottom),
            control: CGPoint(x: globeCenter.x, y: filLoopApex)
        )
        context.addLine(to: CGPoint(x: globeCenter.x + stemWidth, y: filTop))
        context.strokePath()

        // Crisp subtle specular rim highlight on top-left of glass.
        context.setStrokeColor(CGColor(colorSpace: space, components: [1, 1, 1, 0.42])!)
        context.setLineWidth(max(0.7, bulbRadius * 0.11))
        context.addArc(
            center: globeCenter,
            radius: bulbRadius * 0.72,
            startAngle: .pi * 1.12,
            endAngle: .pi * 1.48,
            clockwise: false
        )
        context.strokePath()
        context.restoreGState()

        // Delicate outer glass rim.
        context.setStrokeColor(CGColor(colorSpace: space, components: [1, 1, 1, 0.22])!)
        context.setLineWidth(0.6)
        context.strokeEllipse(in: globeRect)

        return context.makeImage()!
    }
}

/// Static top-only Multicolor Café Globes with gentle Twinkle opacity modulation.
@MainActor
final class DesktopCafeLights {
    let view: NSView

    private let cableLayer = CAShapeLayer()
    private var bulbLayers: [CALayer] = []
    private var layout = CafeLightsLayout(width: 1440, topY: 25)
    private var size: CGSize
    private var topInset: CGFloat
    private let backingScale: CGFloat

    init(size: CGSize, topInset: CGFloat, backingScale: CGFloat = 2) {
        self.size = size
        self.topInset = topInset
        self.backingScale = max(1, min(3, backingScale.rounded()))

        let container = FlippedLayerView(frame: CGRect(origin: .zero, size: size))
        container.wantsLayer = true
        container.layer?.isOpaque = false
        container.layer?.masksToBounds = true
        container.autoresizingMask = [.width, .height]
        view = container

        cableLayer.fillColor = nil
        cableLayer.strokeColor = CGColor(red: 0.10, green: 0.12, blue: 0.12, alpha: 0.94)
        cableLayer.lineWidth = 1.4
        cableLayer.lineCap = .round
        cableLayer.lineJoin = .round
        container.layer?.addSublayer(cableLayer)

        container.onResize = { [weak self] newSize in
            MainActor.assumeIsolated { self?.handleResize(newSize) }
        }

        rebuildLayout()
    }

    private func handleResize(_ newSize: CGSize) {
        guard abs(newSize.width - size.width) > 0.5 || abs(newSize.height - size.height) > 0.5 else { return }
        size = newSize
        rebuildLayout()
    }

    func updateTopInset(_ newInset: CGFloat) {
        guard abs(newInset - topInset) > 0.5 else { return }
        topInset = newInset
        rebuildLayout()
    }

    func updateTwinkle(at time: Double, reducedMotion: Bool) {
        guard !bulbLayers.isEmpty else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (bulb, layer) in zip(layout.bulbs, bulbLayers) {
            layer.opacity = CafeLightsLayout.twinkleBrightness(for: bulb, at: time, reducedMotion: reducedMotion)
        }
        CATransaction.commit()
    }

    private func rebuildLayout() {
        layout = CafeLightsLayout(width: Float(size.width), topY: Float(topInset))
        let sprites = CafeGlobeArtwork.desktopSprites(scale: backingScale)
        let spriteSize = CafeGlobeArtwork.spriteExtent(bulbRadius: CafeGlobeArtwork.desktopBulbRadius)
        let anchor = CafeGlobeArtwork.wireAnchorNormalized(bulbRadius: CafeGlobeArtwork.desktopBulbRadius)

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        cableLayer.frame = CGRect(origin: .zero, size: size)
        cableLayer.path = CafeGlobeArtwork.makeCablePath(for: layout)

        for layer in bulbLayers { layer.removeFromSuperlayer() }
        bulbLayers.removeAll(keepingCapacity: true)

        for bulb in layout.bulbs {
            let layer = CALayer()
            layer.contents = sprites[bulb.colorIndex]
            layer.contentsScale = backingScale
            layer.bounds = CGRect(origin: .zero, size: spriteSize)
            layer.anchorPoint = anchor
            layer.position = CGPoint(x: CGFloat(bulb.anchor.x), y: CGFloat(bulb.anchor.y))
            layer.transform = CATransform3DMakeRotation(CGFloat(bulb.angle), 0, 0, 1)
            layer.opacity = 0.88
            view.layer?.addSublayer(layer)
            bulbLayers.append(layer)
        }

        CATransaction.commit()
    }
}

/// Compact 3-swag Café Globes preview graphic rendered in the Lights tab.
struct CafeLightsPreviewView: View {
    let enabled: Bool
    let isAnimating: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: !isAnimating || reduceMotion)) { timeline in
            Canvas { context, size in
                let layout = CafeLightsLayout(
                    width: Float(size.width),
                    topY: 4,
                    swagCount: 3,
                    sag: 19,
                    bulbsPerSwag: 4
                )
                let path = Path(CafeGlobeArtwork.makeCablePath(for: layout))
                context.stroke(
                    path,
                    with: .color(Color(red: 0.14, green: 0.16, blue: 0.16).opacity(enabled ? 0.95 : 0.45)),
                    style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round)
                )

                let sprites = CafeGlobeArtwork.previewSprites()
                let spriteSize = CafeGlobeArtwork.spriteExtent(bulbRadius: CafeGlobeArtwork.previewBulbRadius)
                let anchor = CafeGlobeArtwork.wireAnchorNormalized(bulbRadius: CafeGlobeArtwork.previewBulbRadius)
                let now = timeline.date.timeIntervalSinceReferenceDate

                for bulb in layout.bulbs {
                    let brightness = enabled
                        ? CafeLightsLayout.twinkleBrightness(for: bulb, at: now, reducedMotion: reduceMotion)
                        : 0.18
                    let image = Image(decorative: sprites[bulb.colorIndex], scale: 2)
                    context.drawLayer { layerContext in
                        layerContext.opacity = Double(brightness)
                        layerContext.translateBy(x: CGFloat(bulb.anchor.x), y: CGFloat(bulb.anchor.y))
                        layerContext.rotate(by: .radians(Double(bulb.angle)))
                        let drawRect = CGRect(
                            x: -spriteSize.width * anchor.x,
                            y: -spriteSize.height * anchor.y,
                            width: spriteSize.width,
                            height: spriteSize.height
                        )
                        layerContext.draw(image, in: drawRect)
                    }
                }
            }
        }
        .frame(height: 58)
        .frame(maxWidth: .infinity)
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.04),
                    .init(color: .black, location: 0.96),
                    .init(color: .clear, location: 1)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .accessibilityHidden(true)
    }
}
