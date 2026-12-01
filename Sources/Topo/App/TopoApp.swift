import SwiftUI

@main
struct TopoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var monitor = SystemMonitor()

    init() {
        let arguments = CommandLine.arguments

        if arguments.contains("--help") || arguments.contains("-h") {
            CleanupCLI.help()
            exit(0)
        }
        if arguments.contains("--version") || arguments.contains("-v") {
            print("topo \(CleanupCLI.version)")
            exit(0)
        }
        if arguments.contains("--scan") {
            CleanupCLI.run()
            exit(0)
        }
        if arguments.contains("--selftest") {
            exit(SafetySelfTest.run())
        }
        if arguments.contains("--permissions") {
            CleanupCLI.permissions()
            exit(0)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(monitor)
                .frame(minWidth: 1000, minHeight: 660)
                .task { monitor.start() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1140, height: 760)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .help) {
                Button("Bienvenida de Topo") {
                    NotificationCenter.default.post(name: .topoShowWelcome, object: nil)
                }
                .keyboardShortcut("/", modifiers: [.command, .shift])
            }
        }

        MenuBarExtra {
            MenuBarPanel()
                .environmentObject(monitor)
        } label: {
            MenuBarLabel(metrics: monitor.metrics)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

private struct MenuBarLabel: View {
    let metrics: Metrics

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "gauge.with.dots.needle.33percent")
                .font(.system(size: 11, weight: .semibold))
            Text("\(Int(metrics.cpu * 100))%")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
    }
}

private struct MenuBarPanel: View {
    @EnvironmentObject private var monitor: SystemMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                AppIconMark(size: 24)
                VStack(alignment: .leading, spacing: -1) {
                    Text("Topo")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                    Text(monitor.metrics.chipName)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    NSApp.activate(ignoringOtherApps: true)
                    NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
                } label: {
                    Image(systemName: "macwindow")
                        .font(.system(size: 11, weight: .medium))
                        .padding(6)
                        .background(Circle().fill(Color.primary.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Abrir ventana principal")
            }

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                spacing: 8
            ) {
                miniTile(
                    title: "CPU",
                    value: "\(Int(monitor.metrics.cpu * 100))%",
                    detail: "\(monitor.metrics.coreCount) núcleos",
                    fraction: monitor.metrics.cpu,
                    tint: Palette.status
                )
                miniTile(
                    title: "Memoria",
                    value: monitor.metrics.memoryUsed.bytes,
                    detail: "de \(monitor.metrics.memoryTotal.bytes)",
                    fraction: monitor.metrics.memoryFraction,
                    tint: Palette.optimize
                )
                miniTile(
                    title: "Disco",
                    value: monitor.metrics.diskFree.bytes,
                    detail: "libres",
                    fraction: monitor.metrics.diskFraction,
                    tint: Palette.analyze
                )
                miniTile(
                    title: "Red",
                    value: "↓ \(Int64(max(monitor.metrics.netDown, 0)).bytes)/s",
                    detail: "↑ \(Int64(max(monitor.metrics.netUp, 0)).bytes)/s",
                    fraction: nil,
                    tint: Palette.software
                )
            }

            if let level = monitor.metrics.batteryLevel {
                HStack(spacing: 8) {
                    Image(systemName: monitor.metrics.batteryCharging ? "battery.100.bolt" : "battery.75")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.clean)
                    Text("Batería")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(level)%\(monitor.metrics.batteryCharging ? " · Cargando" : "")")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                )
            }

            Divider().opacity(0.6)

            HStack {
                Button("Abrir Topo") {
                    NSApp.activate(ignoringOtherApps: true)
                    NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.clean)

                Spacer()

                Button("Salir") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 296)
        .onAppear { monitor.beginDetailedMonitoring() }
        .onDisappear { monitor.endDetailedMonitoring() }
    }

    private func miniTile(
        title: String,
        value: String,
        detail: String,
        fraction: Double?,
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Circle()
                    .fill(tint)
                    .frame(width: 6, height: 6)
            }
            Text(value)
                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
            if let fraction {
                MetricBar(value: fraction, tint: tint, height: 4)
            }
            Text(detail)
                .font(.system(size: 9.5))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Palette.hairline, lineWidth: 0.75)
        )
    }
}
