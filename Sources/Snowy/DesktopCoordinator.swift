import AppKit
import MetalKit
import SnowCore

private final class SnowPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class DesktopCoordinator {
    var onStateChange: (() -> Void)?
    private(set) var failed = false
    private(set) var policy: RenderPolicy

    var snowEnabled: Bool {
        didSet {
            guard snowEnabled != oldValue else { return }
            UserDefaults.standard.set(snowEnabled, forKey: "snowEnabled")
            updateState()
        }
    }

    var intensityPercent: Int {
        didSet {
            let clamped = max(1, min(100, intensityPercent))
            if intensityPercent != clamped {
                intensityPercent = clamped
                return
            }
            guard intensityPercent != oldValue else { return }
            UserDefaults.standard.set(intensityPercent, forKey: "intensityPercent")
            for display in displays {
                display.renderer.simulation.intensityPercent = intensityPercent
            }
            onStateChange?()
        }
    }

    var lightsEnabled: Bool {
        didSet {
            guard lightsEnabled != oldValue else { return }
            UserDefaults.standard.set(lightsEnabled, forKey: "lightsEnabled")
            updateState()
        }
    }

    private let context: MetalContext
    private var displays: [Display] = []
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var twinkleTimer: Timer?
    private var screensAwake = true
    private var sessionActive = true
    private var reconfiguring = false
    private var stopping = false
    private var updatingState = false

    @MainActor
    private final class Display {
        let screenID: UInt32
        let panel: SnowPanel
        let renderer: MetalRenderer
        let lights: DesktopCafeLights
        let nativeScale: CGFloat

        init(screenID: UInt32, panel: SnowPanel, renderer: MetalRenderer, lights: DesktopCafeLights, nativeScale: CGFloat) {
            self.screenID = screenID
            self.panel = panel
            self.renderer = renderer
            self.lights = lights
            self.nativeScale = nativeScale
        }
    }

    init() throws {
        context = try MetalContext()
        let defaults = UserDefaults.standard
        snowEnabled = defaults.object(forKey: "snowEnabled") as? Bool ?? true
        lightsEnabled = defaults.object(forKey: "lightsEnabled") as? Bool ?? true
        let storedIntensity = defaults.object(forKey: "intensityPercent") as? Int
            ?? SnowSimulation.defaultIntensityPercent
        intensityPercent = max(1, min(100, storedIntensity))
        policy = Self.readPolicy()
        installObservers()
        configureDisplays()
    }

    func stop() {
        stopping = true
        twinkleTimer?.invalidate()
        twinkleTimer = nil
        for display in displays {
            display.renderer.view.isPaused = true
            display.panel.close()
        }
        displays.removeAll()
        for (center, observer) in observers {
            center.removeObserver(observer)
        }
        observers.removeAll()
    }

    private static func readPolicy() -> RenderPolicy {
        let process = ProcessInfo.processInfo
        return RenderPolicy(
            lowPower: process.isLowPowerModeEnabled,
            thermalLevel: process.thermalState.rawValue,
            reducedMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        )
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         action: @escaping @MainActor @Sendable () -> Void) {
        let observer = center.addObserver(forName: name, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { action() }
        }
        observers.append((center, observer))
    }

    private func installObservers() {
        let notifications = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter
        observe(notifications, .NSProcessInfoPowerStateDidChange) { [weak self] in self?.refreshPolicy() }
        observe(notifications, ProcessInfo.thermalStateDidChangeNotification) { [weak self] in self?.refreshPolicy() }
        observe(workspace, NSWorkspace.accessibilityDisplayOptionsDidChangeNotification) { [weak self] in
            self?.refreshPolicy()
        }
        observe(notifications, NSApplication.didChangeScreenParametersNotification) { [weak self] in
            self?.configureDisplays()
        }
        observe(workspace, NSWorkspace.activeSpaceDidChangeNotification) { [weak self] in
            self?.refreshLightInsets()
            self?.updateState()
        }
        observe(workspace, NSWorkspace.screensDidSleepNotification) { [weak self] in
            self?.screensAwake = false
            self?.updateState()
        }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { [weak self] in
            self?.screensAwake = true
            self?.updateState()
        }
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { [weak self] in
            self?.sessionActive = false
            self?.updateState()
        }
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { [weak self] in
            self?.sessionActive = true
            self?.updateState()
        }
    }

    private func refreshPolicy() {
        policy = Self.readPolicy()
        updateState()
    }

    private func refreshLightInsets() {
        let screens = NSScreen.screens.prefix(6)
        for display in displays {
            guard let screen = screens.first(where: { Self.screenID(for: $0) == display.screenID }) else { continue }
            display.lights.updateTopInset(Self.menuBarTopInset(for: screen))
        }
    }

    private static func screenID(for screen: NSScreen) -> UInt32? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    private static func menuBarTopInset(for screen: NSScreen) -> CGFloat {
        let frame = screen.frame
        let visible = screen.visibleFrame
        let screenHasMenuBar = NSScreen.screensHaveSeparateSpaces || screen == NSScreen.screens.first
        let menuBarReserve = screenHasMenuBar ? NSStatusBar.system.thickness : 0
        return max(frame.maxY - visible.maxY, screen.safeAreaInsets.top, menuBarReserve)
    }

    private func configureDisplays() {
        reconfiguring = true
        failed = false
        for display in displays {
            display.renderer.view.isPaused = true
            display.panel.close()
        }
        displays.removeAll()

        let screens = Array(NSScreen.screens.prefix(6))
        guard !screens.isEmpty else {
            reconfiguring = false
            updateState()
            return
        }

        do {
            for (index, screen) in screens.enumerated() {
                let frame = screen.frame
                let budget = SimulationBudget(
                    flakes: SimulationBudget.recommendedFlakes(forArea: Double(frame.width * frame.height))
                )
                let resolvedScreenID = Self.screenID(for: screen) ?? UInt32(index + 1)
                let renderer = try MetalRenderer(context: context, size: frame.size, budget: budget, seed: UInt64(resolvedScreenID))
                renderer.simulation.intensityPercent = intensityPercent
                renderer.onFailure = { [weak self] in
                    self?.failed = true
                    self?.updateState()
                }

                let panel = SnowPanel(
                    contentRect: frame,
                    styleMask: [.borderless, .nonactivatingPanel],
                    backing: .buffered,
                    defer: false
                )
                panel.isReleasedWhenClosed = false
                panel.backgroundColor = .clear
                panel.isOpaque = false
                panel.hasShadow = false
                panel.ignoresMouseEvents = true
                panel.hidesOnDeactivate = false
                panel.isMovable = false
                panel.animationBehavior = .none
                // Above normal, floating, Dock, and fullscreen app windows; below the system menu bar and Snowy's popover.
                panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) - 1)
                panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
                panel.isExcludedFromWindowsMenu = true

                let lights = DesktopCafeLights(
                    size: frame.size,
                    topInset: Self.menuBarTopInset(for: screen),
                    backingScale: screen.backingScaleFactor
                )
                let content = NSView(frame: CGRect(origin: .zero, size: frame.size))
                renderer.view.autoresizingMask = [.width, .height]
                content.addSubview(renderer.view)
                content.addSubview(lights.view)
                panel.contentView = content
                panel.setFrame(frame, display: false)

                let display = Display(
                    screenID: resolvedScreenID,
                    panel: panel,
                    renderer: renderer,
                    lights: lights,
                    nativeScale: screen.backingScaleFactor
                )
                displays.append(display)
            }
        } catch {
            failed = true
        }

        reconfiguring = false
        updateState()
    }

    private var desktopAvailable: Bool { screensAwake && sessionActive && !failed && !policy.suspended }

    private func updateState() {
        guard !reconfiguring, !stopping, !updatingState else { return }
        updatingState = true
        defer { updatingState = false }

        let totalArea = max(1, displays.reduce(CGFloat(0)) {
            $0 + $1.renderer.view.bounds.width * $1.renderer.view.bounds.height
        })
        let pixelBudgetScale = sqrt(6_000_000 / totalArea)

        let showSnow = snowEnabled && desktopAvailable && !policy.reducedMotion
        let showLights = lightsEnabled && screensAwake && sessionActive

        for display in displays {
            if showSnow || showLights {
                if !display.panel.isVisible { display.panel.orderFrontRegardless() }
            } else if display.panel.isVisible {
                display.panel.orderOut(nil)
            }

            display.renderer.view.isHidden = !showSnow
            display.lights.view.isHidden = !showLights

            let scale = min(display.nativeScale, min(CGFloat(policy.renderScale), pixelBudgetScale))
            display.renderer.apply(policy: policy, scale: scale, paused: !showSnow)
        }

        updateTwinkleTimer(active: showLights)
        onStateChange?()
    }

    private func updateTwinkleTimer(active: Bool) {
        let shouldAnimate = active && !policy.reducedMotion && !policy.suspended && !displays.isEmpty
        if !shouldAnimate {
            twinkleTimer?.invalidate()
            twinkleTimer = nil
            if active {
                let now = CACurrentMediaTime()
                for display in displays {
                    display.lights.updateTwinkle(at: now, reducedMotion: true)
                }
            }
            return
        }

        if twinkleTimer == nil {
            let interval: TimeInterval = 1 / 15
            let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.stepTwinkle() }
            }
            timer.tolerance = interval * 0.25
            RunLoop.main.add(timer, forMode: .common)
            twinkleTimer = timer
            stepTwinkle()
        }
    }

    private func stepTwinkle() {
        let now = CACurrentMediaTime()
        for display in displays {
            display.lights.updateTwinkle(at: now, reducedMotion: policy.reducedMotion)
        }
    }
}
