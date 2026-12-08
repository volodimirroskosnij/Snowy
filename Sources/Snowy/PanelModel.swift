import AppKit
import SnowCore

@MainActor
final class SnowyPanelModel: ObservableObject {
    enum Tab: String, CaseIterable, Identifiable {
        case snow = "Snow"
        case lights = "Lights"

        var id: Self { self }
    }

    @Published var selectedTab: Tab = .snow
    @Published var isVisible = false
    @Published private(set) var available = true
    @Published private(set) var snowEnabled = true
    @Published private(set) var intensityPercent = SnowSimulation.defaultIntensityPercent
    @Published private(set) var lightsEnabled = true
    @Published private(set) var statusMessage: String?

    var onSnowEnabled: ((Bool) -> Void)?
    var onIntensityPercent: ((Int) -> Void)?
    var onLightsEnabled: ((Bool) -> Void)?
    var onContentHeight: ((CGFloat) -> Void)?
    var onQuit: (() -> Void)?

    func update(snowEnabled: Bool, intensityPercent: Int, lightsEnabled: Bool, statusMessage: String?) {
        if self.snowEnabled != snowEnabled { self.snowEnabled = snowEnabled }
        if self.intensityPercent != intensityPercent { self.intensityPercent = intensityPercent }
        if self.lightsEnabled != lightsEnabled { self.lightsEnabled = lightsEnabled }
        if self.statusMessage != statusMessage { self.statusMessage = statusMessage }
    }

    func markUnavailable() {
        available = false
        statusMessage = "Metal is unavailable on this Mac"
    }

    func setSnowEnabled(_ enabled: Bool) {
        guard available, snowEnabled != enabled else { return }
        snowEnabled = enabled
        onSnowEnabled?(enabled)
    }

    func setIntensityPercent(_ percent: Int) {
        guard available else { return }
        let clamped = max(1, min(100, percent))
        guard intensityPercent != clamped else { return }
        intensityPercent = clamped
        onIntensityPercent?(clamped)
    }

    func setLightsEnabled(_ enabled: Bool) {
        guard available, lightsEnabled != enabled else { return }
        lightsEnabled = enabled
        onLightsEnabled?(enabled)
    }
}
