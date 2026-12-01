import SwiftUI

struct StatusView: View {
    @EnvironmentObject private var monitor: SystemMonitor

    var body: some View {
        VStack(spacing: 0) {
            SectionHeader(section: .status) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(Palette.clean)
                        .frame(width: 7, height: 7)
                    Text("En vivo · 1s")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .background(Capsule().fill(Color.primary.opacity(0.055)))
                .overlay(Capsule().strokeBorder(Palette.hairline, lineWidth: 1))
            }

            Divider().opacity(0.45)

            ScrollView {
                VStack(spacing: 14) {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 270), spacing: 12)],
                        spacing: 12
                    ) {
                        cpuCard
                        memoryCard
                        diskCard
                    }

                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 270), spacing: 12)],
                        spacing: 12
                    ) {
                        coresCard
                        networkCard
                        batteryCard
                    }

                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 340), spacing: 12)],
                        spacing: 12
                    ) {
                        processesCard
                        machineCard
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
            }
        }
        .onAppear { monitor.beginDetailedMonitoring() }
        .onDisappear { monitor.endDetailedMonitoring() }
    }

    // MARK: - Fila Hero

    private var cpuCard: some View {
        Card(tint: Palette.status) {
            VStack(alignment: .leading, spacing: 12) {
                cardTitle("CPU", symbol: "cpu", tint: Palette.status)

                HStack(spacing: 14) {
                    RingGauge(
                        value: monitor.metrics.cpu,
                        tint: Palette.status,
                        size: 52,
                        lineWidth: 6,
                        label: "\(Int(monitor.metrics.cpu * 100))%"
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(monitor.metrics.coreCount) núcleos activos")
                            .font(.system(size: 12, weight: .medium))
                        HStack(spacing: 12) {
                            load(label: "1m", value: monitor.metrics.load1)
                            load(label: "5m", value: monitor.metrics.load5)
                            load(label: "15m", value: monitor.metrics.load15)
                        }
                    }
                    Spacer(minLength: 0)
                }

                Sparkline(values: monitor.metrics.cpuHistory, tint: Palette.status, normalizedMax: 1.0)
                    .frame(height: 40)
            }
        }
    }

    private var memoryCard: some View {
        let total = max(Double(monitor.metrics.memoryTotal), 1)
        let activeFrac = Double(monitor.metrics.memoryActive) / total
        let wiredFrac = Double(monitor.metrics.memoryWired) / total
        let compressedFrac = Double(monitor.metrics.memoryCompressed) / total

        return Card(tint: Palette.optimize) {
            VStack(alignment: .leading, spacing: 12) {
                cardTitle("Memoria", symbol: "memorychip", tint: Palette.optimize)

                HStack(spacing: 14) {
                    RingGauge(
                        value: monitor.metrics.memoryFraction,
                        tint: Palette.optimize,
                        size: 52,
                        lineWidth: 6,
                        label: "\(Int(monitor.metrics.memoryFraction * 100))%"
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(monitor.metrics.memoryUsed.bytes)
                            .font(.system(size: 19, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text("de \(monitor.metrics.memoryTotal.bytes) RAM")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }

                GeometryReader { proxy in
                    HStack(spacing: 1.5) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Palette.optimize)
                            .frame(width: max(proxy.size.width * activeFrac, activeFrac > 0 ? 2 : 0))
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Palette.software)
                            .frame(width: max(proxy.size.width * wiredFrac, wiredFrac > 0 ? 2 : 0))
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Palette.analyze)
                            .frame(width: max(proxy.size.width * compressedFrac, compressedFrac > 0 ? 2 : 0))
                        Spacer(minLength: 0)
                    }
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
                    .clipShape(Capsule())
                }
                .frame(height: 7)

                HStack(spacing: 10) {
                    legendDot("Activa", monitor.metrics.memoryActive.bytes, Palette.optimize)
                    legendDot("Cableada", monitor.metrics.memoryWired.bytes, Palette.software)
                    legendDot("Compr.", monitor.metrics.memoryCompressed.bytes, Palette.analyze)
                }
            }
        }
    }

    private var diskCard: some View {
        Card(tint: Palette.analyze) {
            VStack(alignment: .leading, spacing: 12) {
                cardTitle("Disco", symbol: "internaldrive", tint: Palette.analyze)

                HStack(spacing: 14) {
                    RingGauge(
                        value: monitor.metrics.diskFraction,
                        tint: Palette.analyze,
                        size: 52,
                        lineWidth: 6,
                        label: "\(Int(monitor.metrics.diskFraction * 100))%"
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(monitor.metrics.diskFree.bytes)
                            .font(.system(size: 19, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text("disponibles de \(monitor.metrics.diskTotal.bytes)")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }

                MetricBar(value: monitor.metrics.diskFraction, tint: Palette.analyze, height: 7)

                HStack {
                    Text("Ocupado: \((max(monitor.metrics.diskTotal - monitor.metrics.diskFree, 0)).bytes)")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("APFS")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    // MARK: - Fila Intermedia

    private var coresCard: some View {
        let cores = monitor.metrics.cpuCores
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                cardTitle("Carga por núcleo", symbol: "square.grid.3x2", tint: Palette.status)

                if cores.isEmpty {
                    Text("Midiendo núcleos…")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                } else {
                    HStack(alignment: .bottom, spacing: 5) {
                        ForEach(Array(cores.enumerated()), id: \.offset) { _, usage in
                            VStack(spacing: 4) {
                                GeometryReader { proxy in
                                    ZStack(alignment: .bottom) {
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .fill(Color.primary.opacity(0.07))
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .fill(usage > 0.75 ? Palette.status : (usage > 0.4 ? Palette.analyze : Palette.clean))
                                            .frame(height: max(proxy.size.height * usage, 3))
                                            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: usage)
                                    }
                                }
                                .frame(height: 58)
                            }
                        }
                    }
                    Text("\(cores.count) hilos lógicos monitorizados")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    private var networkCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 11) {
                cardTitle("Red", symbol: "network", tint: Palette.software)
                HStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.down")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(Palette.software)
                            Text(speed(monitor.metrics.netDown))
                                .font(.system(size: 16.5, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                        }
                        Text("descarga")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(Palette.optimize)
                            Text(speed(monitor.metrics.netUp))
                                .font(.system(size: 16.5, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                        }
                        Text("subida")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }
                    Spacer(minLength: 0)
                }
                Sparkline(values: monitor.metrics.netDownHistory, tint: Palette.software)
                    .frame(height: 36)
            }
        }
    }

    private var batteryCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 11) {
                cardTitle("Batería y energía", symbol: "battery.75", tint: Palette.clean)
                if let level = monitor.metrics.batteryLevel {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text("\(level)")
                            .font(.system(size: 28, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                        Text("%")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Pill(
                            text: monitor.metrics.batteryCharging
                                ? "cargando"
                                : (monitor.metrics.batteryOnAC ? "corriente" : "batería"),
                            tint: monitor.metrics.batteryCharging ? Palette.clean : .secondary
                        )
                    }
                    MetricBar(
                        value: Double(level) / 100,
                        tint: level < 20 ? Palette.status : Palette.clean,
                        height: 7
                    )
                } else {
                    Text("Conectado a corriente alterna (sin batería).")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 10)
                }
                Text("Tiempo encendido: \(uptime)")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: - Fila Inferior

    private var processesCard: some View {
        let maxCPU = max(monitor.metrics.processes.map(\.cpu).max() ?? 100, 100)
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                cardTitle("Procesos con más CPU", symbol: "list.bullet.rectangle", tint: Palette.analyze)
                if monitor.metrics.processes.isEmpty {
                    Text("Midiendo procesos…")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .padding(.vertical, 10)
                } else {
                    ForEach(monitor.metrics.processes.prefix(6)) { process in
                        HStack(spacing: 10) {
                            Text(process.name)
                                .font(.system(size: 11.5, weight: .medium))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Text(String(format: "%.1f%%", process.cpu))
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .frame(width: 52, alignment: .trailing)

                            MetricBar(
                                value: process.cpu / maxCPU,
                                tint: Palette.analyze,
                                height: 5
                            )
                            .frame(width: 72)
                        }
                    }
                }
            }
        }
    }

    private var machineCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                cardTitle("Equipo", symbol: "desktopcomputer", tint: Palette.optimize)
                VStack(alignment: .leading, spacing: 7) {
                    infoRow("Chip", monitor.metrics.chipName)
                    infoRow("Núcleos", "\(monitor.metrics.coreCount) lógicos")
                    infoRow("Memoria", monitor.metrics.memoryTotal.bytes)
                    infoRow("Sistema", ProcessInfo.processInfo.operatingSystemVersionString)
                    infoRow("Actividad", uptime)
                }
            }
        }
    }

    // MARK: - Piezas

    private func cardTitle(_ title: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .textCase(.uppercase)
                .tracking(0.55)
                .foregroundStyle(.secondary)
            Spacer()
        }
    }

    private func legendDot(_ label: String, _ value: String, _ tint: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(tint).frame(width: 5.5, height: 5.5)
            Text("\(label) \(value)")
                .font(.system(size: 9.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private func load(label: String, value: Double) -> some View {
        HStack(spacing: 3) {
            Text(label)
                .font(.system(size: 9.5))
                .foregroundStyle(.tertiary)
            Text(String(format: "%.2f", value))
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 62, alignment: .leading)
            Text(value)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
    }

    private func speed(_ bytesPerSecond: Double) -> String {
        let value = Int64(max(bytesPerSecond, 0))
        return "\(value.bytes)/s"
    }

    private var uptime: String {
        let total = Int(monitor.metrics.uptime)
        let days = total / 86_400
        let hours = (total % 86_400) / 3_600
        let minutes = (total % 3_600) / 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }
}
