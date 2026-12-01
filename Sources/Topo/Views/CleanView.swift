import AppKit
import SwiftUI

@MainActor
final class CleanModel: ObservableObject {
    struct Row: Identifiable {
        var id: String { category.id }
        let category: CleanCategory
        var items: [CleanItem] = []
        var selected: Set<UUID> = []
        var scanned = false
        var error: String?

        var size: Int64 { items.reduce(0) { $0 + $1.size } }
        var selectedSize: Int64 {
            items.reduce(0) { $0 + (selected.contains($1.id) ? $1.size : 0) }
        }
    }

    @Published var rows: [Row] = CleanCategory.all.map { Row(category: $0) }
    @Published var isScanning = false
    @Published var isCleaning = false
    @Published var banner: String?
    @Published var expanded: Set<Int> = []
    @Published var review: ReviewState?

    /// Qué se está mostrando en el panel: la selección para limpiar o el
    /// detalle de una categoría concreta (solo lectura).
    enum ReviewState: Identifiable {
        case selection
        case category(ReviewGroup)

        var id: String {
            switch self {
            case .selection: return "selection"
            case .category(let group): return "category-\(group.category.id)"
            }
        }
    }

    private var task: Task<Void, Never>?

    var totalSize: Int64 { rows.reduce(0) { $0 + $1.size } }
    var selectedSize: Int64 { rows.reduce(0) { $0 + $1.selectedSize } }
    var selectedCount: Int { rows.reduce(0) { $0 + $1.selected.count } }
    var totalCount: Int { rows.reduce(0) { $0 + $1.items.count } }
    var scannedCount: Int { rows.filter(\.scanned).count }
    var hasScanned: Bool { rows.contains { $0.scanned } }
    var selectionFraction: Double {
        guard totalSize > 0 else { return 0 }
        return Double(selectedSize) / Double(totalSize)
    }

    var reviewGroups: [ReviewGroup] {
        rows.compactMap { row in
            let items = row.items.filter { row.selected.contains($0.id) }
            guard !items.isEmpty else { return nil }
            return ReviewGroup(category: row.category, items: items)
        }
    }

    func scan() {
        guard !isScanning else { return }
        isScanning = true
        banner = nil
        for index in rows.indices {
            rows[index].items = []
            rows[index].selected = []
            rows[index].scanned = false
            rows[index].error = nil
        }

        let categories = rows.map(\.category)
        task?.cancel()
        task = Task { [weak self] in
            guard let self else { return }
            let maxConcurrent = 5

            await withTaskGroup(of: (Int, [CleanItem]).self) { group in
                var nextIndex = 0
                for _ in 0..<min(maxConcurrent, categories.count) {
                    let index = nextIndex
                    let category = categories[index]
                    nextIndex += 1
                    group.addTask(priority: .utility) {
                        (index, CleanupEngine.scan(category))
                    }
                }

                while let (index, items) = await group.next() {
                    if Task.isCancelled {
                        group.cancelAll()
                        break
                    }

                    let category = categories[index]
                    self.rows[index].items = items
                    self.rows[index].selected = category.isSensitive
                        ? []
                        : Set(items.map(\.id))
                    self.rows[index].scanned = true

                    if nextIndex < categories.count {
                        let upcomingIndex = nextIndex
                        let upcomingCategory = categories[upcomingIndex]
                        nextIndex += 1
                        group.addTask(priority: .utility) {
                            (upcomingIndex, CleanupEngine.scan(upcomingCategory))
                        }
                    }
                }
            }

            self.isScanning = false
        }
    }

    func toggle(_ rowIndex: Int, _ item: CleanItem) {
        if rows[rowIndex].selected.contains(item.id) {
            rows[rowIndex].selected.remove(item.id)
        } else {
            rows[rowIndex].selected.insert(item.id)
        }
    }

    func toggleGroup(_ rowIndex: Int) {
        let row = rows[rowIndex]
        rows[rowIndex].selected = row.selected.count == row.items.count
            ? []
            : Set(row.items.map(\.id))
    }

    func selectSafe() {
        for index in rows.indices {
            rows[index].selected = rows[index].category.isSensitive
                ? []
                : Set(rows[index].items.map(\.id))
        }
    }

    func selectAll() {
        for index in rows.indices {
            rows[index].selected = Set(rows[index].items.map(\.id))
        }
    }

    func selectNone() {
        for index in rows.indices {
            rows[index].selected = []
        }
    }

    func clean() {
        let selection = rows.flatMap { row in
            row.items.filter { row.selected.contains($0.id) }
        }
        guard !selection.isEmpty else { return }

        isCleaning = true
        let categories = Dictionary(uniqueKeysWithValues: CleanCategory.all.map { ($0.id, $0) })

        Task { [weak self] in
            let report = await Task.detached(priority: .userInitiated) {
                CleanupEngine.delete(items: selection, categories: categories)
            }.value

            guard let self else { return }
            self.isCleaning = false
            self.banner = report.summary
            if !report.failures.isEmpty {
                self.banner = report.summary + " " + report.failures.prefix(3).joined(separator: " · ")
            }
            self.scan()
        }
    }
}

struct CleanView: View {
    @ObservedObject var model: CleanModel
    @ObservedObject var permissions: PermissionsModel

    var body: some View {
        VStack(spacing: 0) {
            SectionHeader(section: .clean) {
                HStack(spacing: 8) {
                    ActionButton(
                        title: model.isScanning ? "Escaneando…" : "Escanear",
                        symbol: "arrow.clockwise",
                        tint: Palette.clean,
                        filled: false,
                        disabled: model.isScanning || model.isCleaning
                    ) {
                        model.scan()
                    }

                    ActionButton(
                        title: model.isCleaning ? "Limpiando…" : "Revisar y limpiar",
                        symbol: "checklist",
                        tint: Palette.clean,
                        disabled: model.selectedCount == 0 || model.isScanning || model.isCleaning
                    ) {
                        model.review = .selection
                    }
                }
            }

            Divider().opacity(0.45)
            bodyContent
        }
        .onAppear {
            if !model.hasScanned && !model.isScanning {
                model.scan()
            }
        }
        .sheet(item: $model.review) { state in
            switch state {
            case .selection:
                ReviewSheet(
                    groups: model.reviewGroups,
                    total: model.selectedSize,
                    mode: .confirm,
                    onConfirm: { model.clean() }
                )
            case .category(let group):
                ReviewSheet(
                    groups: [group],
                    total: group.total,
                    mode: .inspect
                )
            }
        }
    }

    @ViewBuilder
    private var bodyContent: some View {
        if !model.hasScanned && model.isScanning {
            VStack(spacing: 14) {
                ProgressView()
                    .controlSize(.regular)
                Text("Analizando cachés y registros del Mac…")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(spacing: 16) {
                    PermissionBanner(model: permissions)

                    heroSummary

                    if let banner = model.banner {
                        BannerNotice(symbol: "checkmark.seal.fill", text: banner, tint: Palette.clean)
                    }

                    ForEach(CleanCategory.groups, id: \.self) { group in
                        let indices = model.rows.indices.filter { model.rows[$0].category.group == group }
                        if indices.contains(where: { !model.rows[$0].items.isEmpty }) || isGroupScanning(indices) {
                            groupSection(group: group, indices: indices)
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
            }
        }
    }

    private var heroSummary: some View {
        Card(padding: 18, tint: Palette.clean) {
            VStack(spacing: 14) {
                HStack(spacing: 20) {
                    RingGauge(
                        value: model.selectionFraction,
                        tint: Palette.clean,
                        size: 58,
                        lineWidth: 6.5,
                        label: "\(Int(model.selectionFraction * 100))%"
                    )

                    HStack(spacing: 28) {
                        StatBlock(
                            label: "Para liberar",
                            value: model.selectedSize.bytes,
                            tint: Palette.clean,
                            caption: "\(model.selectedCount) marcados"
                        )

                        StatBlock(
                            label: "Total detectado",
                            value: model.totalSize.bytes,
                            tint: .primary,
                            caption: model.isScanning
                                ? "\(model.scannedCount)/\(model.rows.count) zonas"
                                : "\(model.totalCount) elementos"
                        )
                    }

                    Spacer(minLength: 12)

                    VStack(alignment: .trailing, spacing: 7) {
                        HStack(spacing: 2) {
                            SplitAction(title: "Seguros", symbol: "shield.checkmark.fill", disabled: model.isScanning) {
                                model.selectSafe()
                            }
                            SplitAction(title: "Todo", symbol: "checkmark.circle.fill", disabled: model.isScanning) {
                                model.selectAll()
                            }
                            SplitAction(title: "Nada", symbol: "circle.slash", disabled: model.isScanning) {
                                model.selectNone()
                            }
                        }
                        .padding(3)
                        .background(Capsule().fill(Color.primary.opacity(0.05)))
                        .overlay(Capsule().strokeBorder(Palette.hairline, lineWidth: 1))

                        Text("Los elementos sensibles llegan desmarcados.")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                }

                MetricBar(value: model.selectionFraction, tint: Palette.clean, height: 5)
            }
        }
    }

    private func isGroupScanning(_ indices: [Int]) -> Bool {
        model.isScanning && indices.contains { !model.rows[$0].scanned }
    }

    private func groupSection(group: String, indices: [Int]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(group)
                    .font(.system(size: 10.5, weight: .semibold))
                    .textCase(.uppercase)
                    .tracking(0.65)
                    .foregroundStyle(.secondary)
                Spacer()
                let size = indices.reduce(Int64(0)) { $0 + model.rows[$1].size }
                if size > 0 {
                    Text(size.bytes)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 4)

            Card(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(indices.enumerated()), id: \.element) { offset, index in
                        if offset > 0 {
                            Divider().opacity(0.4).padding(.leading, 54)
                        }
                        CleanCategoryRowView(
                            row: model.rows[index],
                            isExpanded: model.expanded.contains(index),
                            onToggleGroup: { model.toggleGroup(index) },
                            onToggleExpand: {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                    if model.expanded.contains(index) {
                                        model.expanded.remove(index)
                                    } else {
                                        model.expanded.insert(index)
                                    }
                                }
                            },
                            onToggleItem: { item in model.toggle(index, item) },
                            onInspect: {
                                model.review = .category(
                                    ReviewGroup(
                                        category: model.rows[index].category,
                                        items: model.rows[index].items
                                    )
                                )
                            }
                        )
                    }
                }
            }
        }
    }
}

private struct CleanCategoryRowView: View {
    let row: CleanModel.Row
    let isExpanded: Bool
    let onToggleGroup: () -> Void
    let onToggleExpand: () -> Void
    let onToggleItem: (CleanItem) -> Void
    let onInspect: () -> Void

    @StateObject private var hover = HoverBox()

    private var isOn: Bool {
        !row.items.isEmpty && row.selected.count == row.items.count
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: onToggleGroup) {
                    CheckCircle(isOn: isOn, tint: row.category.tint)
                }
                .buttonStyle(.plain)
                .disabled(row.items.isEmpty)

                IconBadge(symbol: row.category.symbol, tint: row.category.tint, size: 28)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(row.category.title)
                            .font(.system(size: 12.5, weight: .medium))
                        if row.category.requiresAdmin {
                            Pill(text: "admin", tint: .secondary)
                        }
                        if row.category.isSensitive {
                            Pill(text: "revisar", tint: Palette.analyze)
                        }
                    }
                    Text(row.category.detail)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if !row.scanned {
                    ProgressView().controlSize(.mini)
                } else if row.size > 0 {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(row.size.bytes)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(.primary)
                            .monospacedDigit()
                        if row.selected.count > 0 && row.selected.count < row.items.count {
                            Text("\(row.selectedSize.bytes) marc.")
                                .font(.system(size: 9.5, design: .rounded))
                                .foregroundStyle(row.category.tint)
                        }
                    }
                } else {
                    Text("Limpio")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.tertiary)
                }

                if !row.items.isEmpty {
                    HStack(spacing: 2) {
                        Button(action: onInspect) {
                            Image(systemName: "eye")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 22, height: 22)
                                .background(
                                    Circle().fill(Color.primary.opacity(hover.isOn ? 0.06 : 0.0))
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Ver detalle de esta categoría")

                        Button(action: onToggleExpand) {
                            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(.secondary)
                                .frame(width: 22, height: 22)
                                .background(
                                    Circle().fill(Color.primary.opacity(hover.isOn ? 0.06 : 0.0))
                                )
                        }
                        .buttonStyle(.plain)
                        .help(isExpanded ? "Contraer" : "Desplegar en la lista")
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(hover.isOn ? Color.primary.opacity(0.025) : Color.clear)
            .contentShape(Rectangle())
            .onHover { hover.isOn = $0 }
            .onTapGesture(perform: onToggleGroup)

            if isExpanded {
                VStack(spacing: 0) {
                    ForEach(row.items.prefix(50)) { item in
                        itemRow(item: item)
                    }
                    if row.items.count > 50 {
                        Text("+ \(row.items.count - 50) elementos más")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                            .padding(.vertical, 6)
                    }
                }
                .padding(.bottom, 8)
                .background(Color.primary.opacity(0.018))
            }
        }
    }

    private func itemRow(item: CleanItem) -> some View {
        let itemOn = row.selected.contains(item.id)
        return HStack(spacing: 9) {
            Button {
                onToggleItem(item)
            } label: {
                CheckCircle(isOn: itemOn, tint: row.category.tint)
                    .scaleEffect(0.84)
            }
            .buttonStyle(.plain)

            Text(item.name)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer()

            Text(item.size.bytes)
                .font(.system(size: 10.5, design: .rounded))
                .foregroundStyle(.tertiary)
                .monospacedDigit()

            Button {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            } label: {
                Image(systemName: "arrow.up.forward.app")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .help("Mostrar en el Finder")
        }
        .padding(.leading, 44)
        .padding(.trailing, 14)
        .padding(.vertical, 3.5)
    }
}
