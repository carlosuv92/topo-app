import SwiftUI

@MainActor
final class OptimizeModel: ObservableObject {
    struct State {
        var running = false
        var result: OptimizeRun?
    }

    @Published var states: [String: State] = [:]
    @Published var runningAll = false

    var completedCount: Int {
        states.values.filter { $0.result?.success == true }.count
    }

    func isRunning(_ task: OptimizeTask) -> Bool {
        states[task.id]?.running ?? false
    }

    func run(_ task: OptimizeTask) {
        guard !runningAll, !isRunning(task) else { return }
        states[task.id] = State(running: true, result: nil)
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Optimizer.run(task)
            }.value
            self?.states[task.id] = State(running: false, result: result)
        }
    }

    func runMaintenance() {
        guard !runningAll else { return }
        runningAll = true
        Task { [weak self] in
            guard let self else { return }
            for task in Optimizer.tasks where !task.requiresAdmin {
                self.states[task.id] = State(running: true, result: nil)
                let result = await Task.detached(priority: .userInitiated) {
                    Optimizer.run(task)
                }.value
                self.states[task.id] = State(running: false, result: result)
            }
            self.runningAll = false
        }
    }
}

struct OptimizeView: View {
    @ObservedObject var model: OptimizeModel

    private var freeTaskCount: Int {
        Optimizer.tasks.filter { !$0.requiresAdmin }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            SectionHeader(section: .optimize) {
                ActionButton(
                    title: model.runningAll ? "Ejecutando…" : "Ejecutar tareas libres",
                    symbol: "play.fill",
                    tint: Palette.optimize,
                    disabled: model.runningAll || freeTaskCount == 0
                ) {
                    model.runMaintenance()
                }
            }

            Divider().opacity(0.45)

            ScrollView {
                VStack(spacing: 16) {
                    heroCard

                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 340), spacing: 12)],
                        spacing: 12
                    ) {
                        ForEach(Optimizer.tasks) { task in
                            taskCard(task)
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
            }
        }
    }

    private var heroCard: some View {
        Card(padding: 18, tint: Palette.optimize) {
            HStack(spacing: 20) {
                IconBadge(symbol: "bolt.shield.fill", tint: Palette.optimize, size: 46)

                HStack(spacing: 28) {
                    StatBlock(
                        label: "Tareas disponibles",
                        value: "\(Optimizer.tasks.count)",
                        tint: Palette.optimize,
                        caption: "\(freeTaskCount) sin contraseña"
                    )
                    StatBlock(
                        label: "Completadas",
                        value: "\(model.completedCount)",
                        caption: "en esta sesión"
                    )
                }

                Spacer(minLength: 12)

                Text("Las tareas con etiqueta «Admin» piden autorización nativa de macOS.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 230)
            }
        }
    }

    private func taskCard(_ task: OptimizeTask) -> some View {
        let state = model.states[task.id]
        let running = state?.running == true

        return Card(padding: 15) {
            VStack(alignment: .leading, spacing: 11) {
                HStack(alignment: .top, spacing: 12) {
                    IconBadge(symbol: task.symbol, tint: Palette.optimize, size: 32)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(task.title)
                                .font(.system(size: 13, weight: .semibold))
                            Pill(
                                text: task.requiresAdmin ? "admin" : "libre",
                                tint: task.requiresAdmin ? Palette.analyze : Palette.clean
                            )
                        }
                        Text(task.detail)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 6)
                }

                HStack(spacing: 8) {
                    if running {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("Ejecutando…")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                        }
                    } else if let result = state?.result {
                        HStack(spacing: 5) {
                            Image(systemName: result.success ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(result.success ? Palette.clean : Palette.status)
                            Text(result.success ? "Completado" : "Con incidencias")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(result.success ? Palette.clean : Palette.status)
                        }
                    } else {
                        Text(task.badge)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                    }

                    Spacer()

                    ActionButton(
                        title: "Ejecutar",
                        symbol: "play.fill",
                        tint: Palette.optimize,
                        filled: false,
                        disabled: running || model.runningAll
                    ) {
                        model.run(task)
                    }
                }

                if let result = state?.result, !result.output.isEmpty {
                    Text(result.output)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.045))
                        )
                        .textSelection(.enabled)
                }
            }
        }
    }
}
