import SwiftUI

@MainActor
final class NavigationModel: ObservableObject {
    @Published var selection: Section = .clean

    init() {
        // Permite abrir la app en una pestaña concreta:
        // open dist/Topo.app --env TOPO_TAB=status
        if let raw = ProcessInfo.processInfo.environment["TOPO_TAB"],
           let section = Section(rawValue: raw) {
            selection = section
        }
    }
}

struct RootView: View {
    @StateObject private var navigation = NavigationModel()
    @StateObject private var onboarding = OnboardingModel()
    @StateObject private var permissions = PermissionsModel()
    @StateObject private var cleanModel = CleanModel()
    @StateObject private var softwareModel = SoftwareModel()
    @StateObject private var optimizeModel = OptimizeModel()
    @StateObject private var analyzeModel = AnalyzeModel()

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(selection: $navigation.selection)
                .frame(width: 224)

            Rectangle()
                .fill(Palette.hairline)
                .frame(width: 1)

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.canvas)
        }
        .ignoresSafeArea(.container, edges: .top)
        .sheet(isPresented: $onboarding.isPresented) {
            WelcomeSheet(model: onboarding)
        }
        .onReceive(NotificationCenter.default.publisher(for: .topoShowWelcome)) { _ in
            onboarding.isPresented = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            permissions.refreshIfNeeded()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch navigation.selection {
        case .clean:
            CleanView(model: cleanModel, permissions: permissions)
        case .software:
            SoftwareView(model: softwareModel, permissions: permissions)
        case .optimize:
            OptimizeView(model: optimizeModel)
        case .analyze:
            AnalyzeView(model: analyzeModel)
        case .status:
            StatusView()
        }
    }
}

private struct Sidebar: View {
    @Binding var selection: Section

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            brand
                .padding(.horizontal, 16)
                .padding(.top, 36)
                .padding(.bottom, 20)

            VStack(alignment: .leading, spacing: 16) {
                ForEach(Section.Group.allCases, id: \.self) { group in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(group.rawValue)
                            .font(.system(size: 10, weight: .semibold))
                            .textCase(.uppercase)
                            .tracking(0.65)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 10)
                            .padding(.bottom, 2)

                        ForEach(Section.allCases.filter { $0.group == group }) { section in
                            SidebarRow(
                                section: section,
                                isSelected: selection == section,
                                action: {
                                    withAnimation(.spring(response: 0.25, dampingFraction: 0.88)) {
                                        selection = section
                                    }
                                }
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 10)

            Spacer(minLength: 12)

            SidebarDiskWidget {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.88)) {
                    selection = .analyze
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 14)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.ultraThinMaterial)
    }

    private var brand: some View {
        HStack(spacing: 10) {
            AppIconMark(size: 32)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text("Topo")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                    Text(CleanupCLI.version)
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                }
                Text("Mantenimiento Mac")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct SidebarDiskWidget: View {
    @EnvironmentObject private var monitor: SystemMonitor
    let onOpenAnalyze: () -> Void

    @StateObject private var hover = HoverBox()

    var body: some View {
        Button(action: onOpenAnalyze) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    RingGauge(
                        value: monitor.metrics.diskFraction,
                        tint: Palette.analyze,
                        size: 34,
                        lineWidth: 4,
                        label: "\(Int(monitor.metrics.diskFraction * 100))%"
                    )

                    VStack(alignment: .leading, spacing: 1) {
                        Text("Macintosh HD")
                            .font(.system(size: 11, weight: .semibold))
                        Text("\(monitor.metrics.diskFree.bytes) libres")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.tertiary)
                }

                MetricBar(value: monitor.metrics.diskFraction, tint: Palette.analyze, height: 4)
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(hover.isOn ? Color.primary.opacity(0.07) : Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Palette.hairline, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onHover { hover.isOn = $0 }
    }
}

private struct SidebarRow: View {
    let section: Section
    let isSelected: Bool
    let action: () -> Void

    @StateObject private var hover = HoverBox()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isSelected ? section.tint.opacity(0.20) : Color.clear)
                        .frame(width: 26, height: 26)
                    Image(systemName: section.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isSelected ? section.tint : Color.secondary)
                }

                Text(section.title)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.78))

                Spacer(minLength: 0)

                if isSelected {
                    Circle()
                        .fill(section.tint)
                        .frame(width: 5, height: 5)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        isSelected
                            ? section.tint.opacity(0.12)
                            : (hover.isOn ? Color.primary.opacity(0.055) : Color.clear)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isSelected ? section.tint.opacity(0.22) : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.isOn = $0 }
    }
}
