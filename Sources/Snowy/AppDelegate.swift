import AppKit
import SnowCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var coordinator: DesktopCoordinator?
    private let model = SnowyPanelModel()
    private var panel: MenuBarPanelController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        configurePanel()
        do {
            let coordinator = try DesktopCoordinator()
            self.coordinator = coordinator
            coordinator.onStateChange = { [weak self] in self?.syncState() }
        } catch {
            model.markUnavailable()
        }
        syncState()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panel?.show()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        panel?.close()
        coordinator?.stop()
    }

    private func configurePanel() {
        let panel = MenuBarPanelController(rootView: SnowyPanelView(model: model))
        self.panel = panel
        panel.onOpen = { [weak self] in self?.model.isVisible = true }
        panel.onClose = { [weak self] in self?.model.isVisible = false }
        panel.onEscape = { [weak panel] in panel?.close() }
        panel.makeContextMenu = { [weak self] in self?.makeContextMenu() }

        model.onContentHeight = { [weak panel] height in panel?.contentHeightChanged(height) }
        model.onSnowEnabled = { [weak self] value in self?.coordinator?.snowEnabled = value }
        model.onIntensityPercent = { [weak self] value in self?.coordinator?.intensityPercent = value }
        model.onLightsEnabled = { [weak self] value in self?.coordinator?.lightsEnabled = value }
        model.onQuit = { NSApp.terminate(nil) }
    }

    private func syncState() {
        guard let coordinator else {
            panel?.setDimmed(false)
            return
        }
        let statusMessage: String?
        if coordinator.failed {
            statusMessage = "Rendering stopped. Relaunch to retry."
        } else if coordinator.policy.suspended {
            statusMessage = "Resting while your Mac cools down"
        } else if coordinator.policy.reducedMotion {
            statusMessage = "Reduced motion active"
        } else {
            statusMessage = nil
        }

        model.update(
            snowEnabled: coordinator.snowEnabled,
            intensityPercent: coordinator.intensityPercent,
            lightsEnabled: coordinator.lightsEnabled,
            statusMessage: statusMessage
        )
        panel?.setDimmed(!coordinator.snowEnabled && !coordinator.lightsEnabled)
    }

    private func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let snowTitle = coordinator?.snowEnabled == true ? "Turn Snow Off" : "Turn Snow On"
        let snowItem = NSMenuItem(title: snowTitle, action: #selector(toggleSnow), keyEquivalent: "")
        snowItem.target = self
        snowItem.isEnabled = coordinator != nil
        menu.addItem(snowItem)

        let lightsTitle = coordinator?.lightsEnabled == true ? "Turn Holiday Lights Off" : "Turn Holiday Lights On"
        let lightsItem = NSMenuItem(title: lightsTitle, action: #selector(toggleLights), keyEquivalent: "")
        lightsItem.target = self
        lightsItem.isEnabled = coordinator != nil
        menu.addItem(lightsItem)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Snowy", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        return menu
    }

    @objc private func toggleSnow() { coordinator?.snowEnabled.toggle() }
    @objc private func toggleLights() { coordinator?.lightsEnabled.toggle() }
}
