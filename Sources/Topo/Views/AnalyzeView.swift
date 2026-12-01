import AppKit
import SwiftUI

@MainActor
final class AnalyzeModel: ObservableObject {
    enum Mode: String, CaseIterable, Identifiable {
        case browse, large
        var id: String { rawValue }
        var label: String { self == .browse ? "Explorar" : "Archivos grandes" }
    }

    @Published var path = Paths.home
    @Published var entries: [DiskEntry] = []
    @Published var loading = false
    @Published var mode: Mode = .browse

    private var loadTask: Task<Void, Never>?
    private var largeTask: Task<Void, Never>?

    @Published var largeFiles: [DiskEntry] = []
    @Published var largeScanning = false
    @Published var largeScanned = false

    /// Trailing components of `path` relative to the home directory.
    var breadcrumbs: [(title: String, url: URL)] {
        let home = Paths.home.standardizedFileURL.path
        let current = path.standardizedFileURL.path

        if current == "/" {
            return [("Macintosh HD", URL(fileURLWithPath: "/"))]
        }

        guard current.hasPrefix(home + "/") || current == home else {
            return [("Macintosh HD", URL(fileURLWithPath: "/")), (path.lastPathComponent, path)]
        }

        var result: [(String, URL)] = [("Inicio", Paths.home)]
        guard current != home else { return result }

        let relative = String(current.dropFirst(home.count)).split(separator: "/")
        var accumulated = Paths.home
        for component in relative {
            accumulated.appendPathComponent(String(component))
            result.append((String(component), accumulated))
        }
        return result
    }

    var totalSize: Int64 { entries.reduce(0) { $0 + $1.size } }

    func load(_ url: URL) {
        loadTask?.cancel()
        path = url
        loading = true
        entries = []
        let target = url

        loadTask = Task { [weak self] in
            let children = await Task.detached(priority: .userInitiated) {
                DiskAnalyzer.childURLs(of: target)
            }.value
            guard let self, !Task.isCancelled else { return }

            var results: [DiskEntry] = []
            results.reserveCapacity(children.count)
            let maxConcurrent = 6
            var lastPublish = Date()

            await withTaskGroup(of: DiskEntry.self) { group in
                var nextIndex = 0
                for _ in 0..<min(maxConcurrent, children.count) {
                    let child = children[nextIndex]
                    nextIndex += 1
                    group.addTask(priority: .userInitiated) {
                        DiskAnalyzer.entry(for: child)
                    }
                }

                while let entry = await group.next() {
                    if Task.isCancelled {
                        group.cancelAll()
                        break
                    }
                    results.append(entry)

                    let now = Date()
                    if results.count % 10 == 0 || now.timeIntervalSince(lastPublish) >= 0.12 {
                        lastPublish = now
                        self.entries = results.sorted { $0.size > $1.size }
                    }

                    if nextIndex < children.count {
                        let nextChild = children[nextIndex]
                        nextIndex += 1
                        group.addTask(priority: .userInitiated) {
                            DiskAnalyzer.entry(for: nextChild)
                        }
                    }
                }
            }

            guard !Task.isCancelled else { return }
            self.entries = results.sorted { $0.size > $1.size }
            self.loading = false
        }
    }

    func enter(_ entry: DiskEntry) {
        guard entry.isDirectory else {
            NSWorkspace.shared.activateFileViewerSelecting([entry.url])
            return
        }
        load(entry.url)
    }

    func findLarge(force: Bool = false) {
        mode = .large
        if largeScanned && !force { return }
        guard !largeScanning else { return }

        largeTask?.cancel()
        largeScanning = true
        largeScanned = true
        largeFiles = []

        largeTask = Task { [weak self] in
            let found = await Task.detached(priority: .utility) {
                DiskAnalyzer.largeFiles(under: Paths.home)
            }.value
            guard let self, !Task.isCancelled else { return }
            self.largeFiles = found
            self.largeScanning = false
        }
    }
}

struct AnalyzeView: View {
    @ObservedObject var model: AnalyzeModel

    var body: some View {
        VStack(spacing: 0) {
            SectionHeader(section: .analyze) {
                HStack(spacing: 8) {
                    if model.mode == .large {
                        ActionButton(
                            title: model.largeScanning ? "Buscando…" : "Reescanear",
                            symbol: "arrow.clockwise",
                            tint: Palette.analyze,
                            filled: false,
                            disabled: model.largeScanning
                        ) {
                            model.findLarge(force: true)
                        }
                    } else {
                        ActionButton(
                            title: model.loading ? "Analizando…" : "Actualizar",
                            symbol: "arrow.clockwise",
                            tint: Palette.analyze,
                            filled: false,
                            disabled: model.loading
                        ) {
                            model.load(model.path)
                        }
                    }

                    HStack(spacing: 3) {
                        ForEach(AnalyzeModel.Mode.allCases) { mode in
                            Button {
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.88)) {
                                    if mode == .large {
                                        model.findLarge()
                                    } else {
                                        model.mode = .browse
                                    }
                                }
                            } label: {
                                Text(mode.label)
                                    .font(.system(size: 11, weight: model.mode == mode ? .semibold : .medium))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .fill(model.mode == mode ? Palette.analyze.opacity(0.18) : Color.clear)
                                    )
                                    .foregroundStyle(model.mode == mode ? Palette.analyze : Color.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Palette.hairline, lineWidth: 1)
                    )
                }
            }

            Divider().opacity(0.45)

            if model.mode == .browse {
                browserBar
                Divider().opacity(0.4)
                browseContent
            } else {
                largeContent
            }
        }
        .onAppear {
            if model.entries.isEmpty && !model.loading {
                model.load(model.path)
            }
        }
    }

    private var browserBar: some View {
        HStack(spacing: 10) {
            Button {
                let parent = model.path.deletingLastPathComponent()
                if parent.path != model.path.path { model.load(parent) }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 10, weight: .bold))
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.primary.opacity(0.06)))
            }
            .buttonStyle(.plain)
            .disabled(model.path.path == "/")
            .opacity(model.path.path == "/" ? 0.4 : 1)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(Array(model.breadcrumbs.enumerated()), id: \.offset) { index, crumb in
                        if index > 0 {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.tertiary)
                        }
                        Button {
                            model.load(crumb.url)
                        } label: {
                            Text(crumb.title)
                                .font(.system(size: 11, weight: index == model.breadcrumbs.count - 1 ? .semibold : .medium))
                                .foregroundStyle(index == model.breadcrumbs.count - 1 ? Color.primary : Color.secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(index == model.breadcrumbs.count - 1 ? Color.primary.opacity(0.06) : Color.clear)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Spacer()

            Text(model.entries.isEmpty ? "—" : model.totalSize.bytes)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.analyze)
                .monospacedDigit()
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 9)
        .background(Color.primary.opacity(0.015))
    }

    @ViewBuilder
    private var browseContent: some View {
        if model.loading && model.entries.isEmpty {
            VStack(spacing: 12) {
                ProgressView()
                Text("Calculando tamaños de carpetas…")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.entries.isEmpty {
            EmptyState(
                symbol: "folder",
                title: "Carpeta vacía",
                detail: "No hay elementos visibles en esta ubicación."
            )
        } else {
            ScrollView {
                VStack(spacing: 14) {
                    AnalyzeHeroCard(
                        folderName: model.breadcrumbs.last?.title ?? model.path.lastPathComponent,
                        folderSize: model.totalSize,
                        itemCount: model.entries.count
                    )

                    Card(padding: 6) {
                        LazyVStack(spacing: 2) {
                            ForEach(model.entries) { entry in
                                entryRow(entry)
                            }
                            if model.loading {
                                HStack(spacing: 7) {
                                    ProgressView().controlSize(.mini)
                                    Text("Calculando elementos restantes…")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, 10)
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }
        }
    }

    private func entryRow(_ entry: DiskEntry) -> some View {
        let fraction = model.totalSize > 0 ? Double(entry.size) / Double(model.totalSize) : 0
        let share = Int((fraction * 100).rounded())
        return Button {
            model.enter(entry)
        } label: {
            HStack(spacing: 11) {
                Image(systemName: entry.isDirectory ? "folder.fill" : "doc.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(entry.isDirectory ? Palette.analyze : Color.secondary.opacity(0.65))
                    .frame(width: 20)

                Text(entry.name)
                    .font(.system(size: 12, weight: entry.isDirectory ? .medium : .regular))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(width: 210, alignment: .leading)

                MetricBar(value: fraction, tint: Palette.analyze, height: 6.5)

                Text(share > 0 ? "\(share)%" : "<1%")
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
                    .frame(width: 34, alignment: .trailing)

                Text(entry.size.bytes)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .monospacedDigit()
                    .frame(width: 76, alignment: .trailing)

                if entry.isDirectory {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 12)
                } else {
                    Color.clear.frame(width: 12)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var largeContent: some View {
        if model.largeScanning {
            VStack(spacing: 12) {
                ProgressView()
                Text("Buscando archivos de más de 200 MB…")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.largeFiles.isEmpty {
            EmptyState(
                symbol: "checkmark.seal",
                title: "Sin archivos gigantes",
                detail: "No encontramos archivos de más de 200 MB en tu carpeta personal."
            )
        } else {
            ScrollView {
                VStack(spacing: 14) {
                    Card(padding: 16, tint: Palette.analyze) {
                        HStack(spacing: 24) {
                            StatBlock(
                                label: "Archivos grandes",
                                value: "\(model.largeFiles.count)",
                                tint: Palette.analyze,
                                caption: "mayores de 200 MB"
                            )
                            StatBlock(
                                label: "Espacio ocupado",
                                value: model.largeFiles.reduce(0) { $0 + $1.size }.bytes,
                                caption: "en carpeta personal"
                            )
                            Spacer()
                        }
                    }

                    Card(padding: 0) {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(model.largeFiles.enumerated()), id: \.element.id) { offset, file in
                                if offset > 0 { Divider().opacity(0.4).padding(.leading, 44) }
                                HStack(spacing: 11) {
                                    IconBadge(symbol: "doc.fill", tint: Palette.analyze, size: 28)

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(file.name)
                                            .font(.system(size: 12, weight: .medium))
                                            .lineLimit(1)
                                        Text(PathsCache.abbreviated(file.url.deletingLastPathComponent().path))
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }

                                    Spacer()

                                    Text(file.size.bytes)
                                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                        .foregroundStyle(Palette.analyze)
                                        .monospacedDigit()

                                    Button {
                                        NSWorkspace.shared.activateFileViewerSelecting([file.url])
                                    } label: {
                                        Image(systemName: "arrow.up.forward.app")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.secondary)
                                            .padding(5)
                                            .background(Circle().fill(Color.primary.opacity(0.05)))
                                    }
                                    .buttonStyle(.plain)
                                    .help("Mostrar en el Finder")
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }
        }
    }
}

private struct AnalyzeHeroCard: View {
    @EnvironmentObject private var monitor: SystemMonitor
    let folderName: String
    let folderSize: Int64
    let itemCount: Int

    var body: some View {
        Card(padding: 18, tint: Palette.analyze) {
            HStack(spacing: 20) {
                RingGauge(
                    value: monitor.metrics.diskFraction,
                    tint: Palette.analyze,
                    size: 54,
                    lineWidth: 6,
                    label: "\(Int(monitor.metrics.diskFraction * 100))%"
                )

                HStack(spacing: 28) {
                    StatBlock(
                        label: folderName,
                        value: folderSize.bytes,
                        tint: Palette.analyze,
                        caption: "\(itemCount) elementos"
                    )
                    StatBlock(
                        label: "Disco libre",
                        value: monitor.metrics.diskFree.bytes,
                        caption: "de \(monitor.metrics.diskTotal.bytes)"
                    )
                }

                Spacer(minLength: 0)
            }
        }
    }
}
