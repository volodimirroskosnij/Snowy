import SnowCore
import SwiftUI

struct SnowyPanelView: View {
    @ObservedObject var model: SnowyPanelModel

    var body: some View {
        VStack(spacing: 12) {
            PanelHeader(statusMessage: model.statusMessage) {
                model.onQuit?()
            }

            TabSegmentedBar(selectedTab: $model.selectedTab)

            Group {
                switch model.selectedTab {
                case .snow:
                    SnowTabCard(model: model)
                case .lights:
                    LightsTabCard(model: model)
                }
            }
            .disabled(!model.available)
        }
        .padding(14)
        .frame(width: MenuBarPanelController.panelWidth)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { height in
            model.onContentHeight?(height)
        }
        .animation(.easeInOut(duration: 0.16), value: model.selectedTab)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct PanelHeader: View {
    let statusMessage: String?
    let onQuit: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(red: 0.15, green: 0.22, blue: 0.29))
                Image(systemName: "snowflake")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color(red: 0.36, green: 0.72, blue: 0.98))
            }
            .frame(width: 34, height: 34)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text("Snowy")
                    .font(.system(size: 16, weight: .semibold))
                Text(statusMessage ?? "A little winter, anywhere.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            Button(action: onQuit) {
                Image(systemName: "power")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut("q")
            .help("Quit Snowy")
            .accessibilityLabel("Quit Snowy")
        }
    }
}

private struct TabSegmentedBar: View {
    @Binding var selectedTab: SnowyPanelModel.Tab

    var body: some View {
        HStack(spacing: 4) {
            ForEach(SnowyPanelModel.Tab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    selectedTab = tab
                } label: {
                    Text(tab.rawValue)
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(isSelected ? Color.primary.opacity(0.18) : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.08))
        )
    }
}

private struct SnowTabCard: View {
    @ObservedObject var model: SnowyPanelModel

    private var snowBinding: Binding<Bool> {
        Binding(
            get: { model.snowEnabled },
            set: { model.setSnowEnabled($0) }
        )
    }

    private var intensityBinding: Binding<Double> {
        Binding(
            get: { Double(model.intensityPercent) },
            set: { model.setIntensityPercent(Int($0.rounded())) }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "cloud.snow.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(Color(red: 0.34, green: 0.69, blue: 0.96))
                    .accessibilityHidden(true)

                Text("Snowfall")
                    .font(.system(size: 13.5, weight: .semibold))

                Spacer()

                Toggle("Snowfall", isOn: snowBinding)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(Color(red: 0.25, green: 0.56, blue: 0.85))
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Intensity")
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    Text("\(model.intensityPercent)%")
                        .font(.system(size: 12.5, weight: .regular).monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Slider(value: intensityBinding, in: 1...100)
                    .controlSize(.small)
                    .tint(Color(red: 0.25, green: 0.56, blue: 0.85))
            }
            .opacity(model.snowEnabled ? 1 : 0.45)
            .disabled(!model.snowEnabled)

            Spacer(minLength: 0)
        }
        .frame(height: 92, alignment: .top)
        .padding(13)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1)
                )
        )
    }
}

private struct LightsTabCard: View {
    @ObservedObject var model: SnowyPanelModel

    private var lightsBinding: Binding<Bool> {
        Binding(
            get: { model.lightsEnabled },
            set: { model.setLightsEnabled($0) }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(Color(red: 0.95, green: 0.62, blue: 0.14))
                    .accessibilityHidden(true)

                Text("Holiday lights")
                    .font(.system(size: 13.5, weight: .semibold))

                Spacer()

                Toggle("Holiday lights", isOn: lightsBinding)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(Color(red: 0.86, green: 0.58, blue: 0.14))
            }

            CafeLightsPreviewView(
                enabled: model.lightsEnabled,
                isAnimating: model.lightsEnabled && model.isVisible
            )
        }
        .frame(height: 92, alignment: .top)
        .padding(13)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1)
                )
        )
    }
}
