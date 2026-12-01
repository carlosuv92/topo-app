import AppKit
import SwiftUI

@MainActor
final class SoftwareModel: ObservableObject {
    enum Scope: String, CaseIterable, Identifiable {
        case all, user, system
        var id: String { rawValue }
        var label: String {
            switch self {
            case .all: return "Todas"
            case .user: return "Usuario"
            case .system: return "Sistema"
            }
        }
    }

    @Published var apps: [AppBundle] = []
    @Published var isLoading = false
    @Published var isCalculatingSizes = false
    @Published var query = ""
    @Published var scope: Scope = .all
    @Published var selection: AppBundle.ID?
    @Published var leftovers: [Leftover] = []
    @Published var loadingLeftovers = false
    @Published var banner: String?
    @Published var isUninstalling = false
    @Published var confirming = false

    private var scanTask: Task<Void, Never>?
    private var leftoverTask: Task<Void, Never>?

    var filtered: [AppBundle] {
        apps.filter { app in
            switch scope {
            case .all: break
            case .user: if app.isSystem { return false }
            case .system: if !app.isSystem { return false }
            }
            guard !query.isEmpty else { return true }
            return app.name.localizedCaseInsensitiveContains(query)
                || (app.bundleID?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    var selectedApp: AppBundle? {
        guard let selection else { return nil }
        return apps.first { $0.id == selection }
    }

    var userApps: [AppBundle] { filtered.filter { !$0.isSystem } }
    var systemApps: [AppBundle] { filtered.filter(\.isSystem) }
    var leftoversSize: Int64 { leftovers.reduce(0) { $0 + $1.size } }

    func scan() {
        guard !isLoading else { return }
        isLoading = true
        isCalculatingSizes = true
        banner = nil
        scanTask?.cancel()

        scanTask = Task { [weak self] in
            let bundles = await Task.detached(priority: .utility) {
                AppScanner.appBundles()
            }.value
            guard let self, !Task.isCancelled else { return }

            self.apps = bundles
            self.isLoading = false

            var indexMap: [AppBundle.ID: Int] = [:]
            indexMap.reserveCapacity(bundles.count)
            for (idx, bundle) in bundles.enumerated() {
                indexMap[bundle.id] = idx
            }

            let maxConcurrent = 6
            var pendingUpdates: [(AppBundle.ID, Int64)] = []
            pendingUpdates.reserveCapacity(8)

            await withTaskGroup(of: (AppBundle.ID, Int64).self) { group in
                var nextIndex = 0
                for _ in 0..<min(maxConcurrent, bundles.count) {
                    let bundle = bundles[nextIndex]
                    nextIndex += 1
                    group.addTask(priority: .utility) {
                        (bundle.id, CleanupEngine.size(of: bundle.bundleURL))
                    }
                }

                while let result = await group.next() {
                    if Task.isCancelled {
                        group.cancelAll()
                        break
                    }
                    pendingUpdates.append(result)

                    if pendingUpdates.count >= 6 {
                        self.applySizes(pendingUpdates, indexMap: indexMap)
                        pendingUpdates.removeAll(keepingCapacity: true)
                    }

                    if nextIndex < bundles.count {
                        let nextBundle = bundles[nextIndex]
                        nextIndex += 1
                        group.addTask(priority: .utility) {
                            (nextBundle.id, CleanupEngine.size(of: nextBundle.bundleURL))
                        }
                    }
                }
            }

            if !pendingUpdates.isEmpty, !Task.isCancelled {
                self.applySizes(pendingUpdates, indexMap: indexMap)
            }
            self.isCalculatingSizes = false
        }
    }

    private func applySizes(_ updates: [(AppBundle.ID, Int64)], indexMap: [AppBundle.ID: Int]) {
        var copy = apps
        for (id, size) in updates {
            if let idx = indexMap[id], idx < copy.count, copy[idx].id == id {
                copy[idx].size = size
            } else if let fallbackIdx = copy.firstIndex(where: { $0.id == id }) {
                copy[fallbackIdx].size = size
            }
        }
        apps = copy
    }

    func select(_ app: AppBundle) {
        selection = app.id
        banner = nil
        loadLeftovers(for: app)
    }

    func loadLeftovers(for app: AppBundle) {
        leftoverTask?.cancel()
        loadingLeftovers = true
        leftovers = []
        let targetID = app.id

        leftoverTask = Task { [weak self] in
            let found = await Task.detached(priority: .utility) {
                AppScanner.leftovers(for: app)
            }.value
            guard let self, !Task.isCancelled, self.selection == targetID else { return }
            self.leftovers = found
            self.loadingLeftovers = false
        }
    }

    func uninstall() {
        guard let app = selectedApp else { return }
        isUninstalling = true
        let found = leftovers
        Task { [weak self] in
            let report = await Task.detached(priority: .userInitiated) {
                Uninstaller.uninstall(app: app, leftovers: found)
            }.value
            guard let self else { return }
            self.isUninstalling = false
            self.banner = report.summary
            self.apps.removeAll { $0.id == app.id }
            self.selection = nil
            self.leftovers = []
        }
    }
}

struct SoftwareView: View {
    @ObservedObject var model: SoftwareModel
    @ObservedObject var permissions: PermissionsModel

    var body: some View {
        VStack(spacing: 0) {
            SectionHeader(section: .software) {
                HStack(spacing: 8) {
                    SearchField(text: $model.query)
                        .frame(width: 210)
                    ActionButton(
                        title: model.isLoading ? "Leyendo…" : "Reescanear",
                        symbol: "arrow.clockwise",
                        tint: Palette.software,
                        filled: false,
                        disabled: model.isLoading
                    ) {
                        model.scan()
                    }
                }
            }

            Divider().opacity(0.45)

            HStack(spacing: 0) {
                appList
                Rectangle().fill(Palette.hairline).frame(width: 1)
                detail
            }
        }
        .onAppear {
            if model.apps.isEmpty && !model.isLoading {
                model.scan()
            }
        }
        .confirmationDialog(
            "¿Desinstalar \(model.selectedApp?.name ?? "")?",
            isPresented: $model.confirming,
            titleVisibility: .visible
        ) {
            Button("Desinstalar y limpiar restos", role: .destructive) {
                model.uninstall()
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("La app y sus archivos asociados se moverán a la Papelera. Podrás recuperarlos hasta vaciarla.")
        }
    }

    private var appList: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(SoftwareModel.Scope.allCases) { scope in
                    Button {
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                            model.scope = scope
                        }
                    } label: {
                        Text(scope.label)
                            .font(.system(size: 10.5, weight: model.scope == scope ? .semibold : .medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(model.scope == scope ? Palette.software.opacity(0.16) : Color.clear)
                            )
                            .foregroundStyle(model.scope == scope ? Palette.software : Color.secondary)
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Text("\(model.filtered.count)")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color.primary.opacity(0.02))

            Divider().opacity(0.4)

            if model.isLoading && model.apps.isEmpty {
                VStack(spacing: 10) {
                    ProgressView()
                    Text("Leyendo aplicaciones…")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.filtered.isEmpty {
                EmptyState(
                    symbol: "magnifyingglass",
                    title: "Sin coincidencias",
                    detail: "No hay aplicaciones que coincidan con «\(model.query)»."
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        if !model.userApps.isEmpty {
                            groupLabel("Instaladas por ti", count: model.userApps.count)
                            ForEach(model.userApps) { app in
                                appRow(app)
                            }
                        }
                        if !model.systemApps.isEmpty {
                            groupLabel("Del sistema", count: model.systemApps.count)
                            ForEach(model.systemApps) { app in
                                appRow(app)
                            }
                        }
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 9)
                }
            }
        }
        .background(Palette.surface.opacity(0.55))
        .frame(minWidth: 320, idealWidth: 360, maxWidth: 400)
    }

    private func groupLabel(_ text: String, count: Int) -> some View {
        HStack {
            Text(text)
                .font(.system(size: 10, weight: .semibold))
                .textCase(.uppercase)
                .tracking(0.55)
                .foregroundStyle(.secondary)
            Spacer()
            Text("\(count)")
                .font(.system(size: 9.5, weight: .medium, design: .rounded))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 8)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    private func appRow(_ app: AppBundle) -> some View {
        let isSelected = model.selection == app.id
        return Button {
            model.select(app)
        } label: {
            HStack(spacing: 10) {
                Image(nsImage: IconCache.icon(forFile: app.bundleURL.path))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name)
                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        .lineLimit(1)
                    Text(app.bundleID ?? "sin identificador")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer()

                Text(app.size > 0 ? app.size.bytes : "—")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? Palette.software.opacity(0.15) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isSelected ? Palette.software.opacity(0.24) : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var detail: some View {
        VStack(spacing: 0) {
            if !permissions.hasFullDiskAccess {
                PermissionBanner(model: permissions, compact: true)
                    .padding(.horizontal, 20)
                    .padding(.top, 14)
            }

            if let banner = model.banner, model.selectedApp == nil {
                BannerNotice(symbol: "checkmark.seal.fill", text: banner, tint: Palette.software)
                    .padding(.horizontal, 20)
                    .padding(.top, 14)
            }

            detailContent
        }
        .frame(minWidth: 380)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var detailContent: some View {
        if let app = model.selectedApp {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Card(padding: 18, tint: Palette.software) {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack(spacing: 14) {
                                Image(nsImage: IconCache.icon(forFile: app.bundleURL.path))
                                    .resizable()
                                    .interpolation(.high)
                                    .frame(width: 54, height: 54)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 7) {
                                        Text(app.name)
                                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                                        if app.isSystem {
                                            Pill(text: "sistema", tint: Palette.analyze)
                                        }
                                    }
                                    Text("Versión \(app.version)\(app.bundleID.map { " · \($0)" } ?? "")")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer()
                            }

                            Divider().opacity(0.45)

                            HStack(spacing: 28) {
                                StatBlock(
                                    label: "Huella total",
                                    value: (app.size + model.leftoversSize).bytes,
                                    tint: Palette.software,
                                    caption: "app + restos"
                                )
                                StatBlock(
                                    label: "Paquete .app",
                                    value: app.size > 0 ? app.size.bytes : "Calculando…"
                                )
                                StatBlock(
                                    label: "Restos",
                                    value: model.loadingLeftovers ? "…" : model.leftoversSize.bytes,
                                    caption: "\(model.leftovers.count) ubicaciones"
                                )
                            }
                        }
                    }

                    HStack(spacing: 10) {
                        ActionButton(
                            title: "Mostrar en Finder",
                            symbol: "arrow.up.forward.app",
                            tint: Palette.software,
                            filled: false
                        ) {
                            NSWorkspace.shared.activateFileViewerSelecting([app.bundleURL])
                        }

                        Spacer()

                        ActionButton(
                            title: model.isUninstalling ? "Desinstalando…" : "Desinstalar",
                            symbol: "trash",
                            tint: Palette.status,
                            disabled: app.isSystem || model.isUninstalling
                        ) {
                            model.confirming = true
                        }
                    }

                    if let banner = model.banner {
                        BannerNotice(symbol: "checkmark.seal.fill", text: banner, tint: Palette.software)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Archivos asociados")
                                .font(.system(size: 10.5, weight: .semibold))
                                .textCase(.uppercase)
                                .tracking(0.6)
                                .foregroundStyle(.secondary)
                            Spacer()
                            if model.loadingLeftovers {
                                ProgressView().controlSize(.mini)
                            }
                        }
                        .padding(.horizontal, 2)

                        if !model.loadingLeftovers && model.leftovers.isEmpty {
                            Card(padding: 16) {
                                HStack(spacing: 10) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Palette.clean)
                                    Text("No se encontraron restos fuera del paquete.")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        } else if !model.leftovers.isEmpty {
                            Card(padding: 0) {
                                LazyVStack(spacing: 0) {
                                    ForEach(Array(model.leftovers.enumerated()), id: \.element.id) { offset, item in
                                        if offset > 0 { Divider().opacity(0.4).padding(.leading, 38) }
                                        HStack(spacing: 10) {
                                            Image(systemName: item.requiresAdmin ? "lock.shield" : "folder")
                                                .font(.system(size: 11))
                                                .foregroundStyle(item.requiresAdmin ? Palette.analyze : .secondary)
                                                .frame(width: 16)

                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(item.kind)
                                                    .font(.system(size: 11.5, weight: .medium))
                                                Text(PathsCache.abbreviated(item.url.path))
                                                    .font(.system(size: 9.5))
                                                    .foregroundStyle(.tertiary)
                                                    .lineLimit(1)
                                                    .truncationMode(.middle)
                                            }

                                            Spacer()

                                            Text(item.size.bytes)
                                                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                                                .foregroundStyle(.secondary)
                                                .monospacedDigit()

                                            Button {
                                                NSWorkspace.shared.activateFileViewerSelecting([item.url])
                                            } label: {
                                                Image(systemName: "arrow.up.forward.app")
                                                    .font(.system(size: 9.5))
                                                    .foregroundStyle(.tertiary)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                        .padding(.horizontal, 13)
                                        .padding(.vertical, 7.5)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(22)
            }
        } else {
            EmptyState(
                symbol: "square.grid.2x2",
                title: "Selecciona una aplicación",
                detail: "Elige una app de la lista para ver su huella real y los archivos que deja fuera de su paquete."
            )
        }
    }
}

struct SearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            TextField("Buscar aplicación", text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5))
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6.5)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Palette.hairline, lineWidth: 1)
        )
    }
}
