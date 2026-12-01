import AppKit
import SwiftUI

/// Panel de detalle de archivos.
///
/// - `.confirm`: revisión previa a limpiar (con botón de eliminar).
/// - `.inspect`: solo lectura, para consultar una categoría cuando quieras
///   (sin seleccionar nada ni iniciar una limpieza).
struct ReviewSheet: View {
    enum Mode {
        case confirm
        case inspect
    }

    let groups: [ReviewGroup]
    let total: Int64
    var mode: Mode = .confirm
    var onConfirm: () -> Void = {}

    @Environment(\.dismiss) private var dismiss

    private var singleCategory: CleanCategory? {
        groups.count == 1 ? groups[0].category : nil
    }

    private var accent: Color {
        mode == .confirm ? Palette.clean : (singleCategory?.tint ?? Palette.software)
    }

    private var itemCount: Int {
        groups.reduce(0) { $0 + $1.items.count }
    }

    /// En modo lectura el panel se ajusta a lo que hay: no tiene sentido
    /// dejar medio panel vacío cuando una categoría tiene 4 archivos.
    private var sheetHeight: CGFloat {
        guard mode == .inspect else { return 570 }
        let estimated = 210 + CGFloat(itemCount) * 42 + CGFloat(max(groups.count - 1, 0)) * 30
        return min(570, max(300, estimated))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.45)

            if itemCount == 0 {
                EmptyState(
                    symbol: "checkmark.seal",
                    title: "Nada que mostrar",
                    detail: "Esta categoría está vacía ahora mismo."
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(groups) { group in
                            // Con una sola categoría el título ya está en la
                            // cabecera: repetirlo sería ruido.
                            if groups.count > 1 {
                                sectionHeader(group)
                            }
                            itemsCard(group)
                        }
                    }
                    .padding(20)
                }
            }

            Divider().opacity(0.45)
            footer
        }
        .frame(width: 660, height: sheetHeight)
        .background(Palette.canvas)
    }

    // MARK: - Cabecera

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            IconBadge(
                symbol: mode == .confirm ? "checklist" : (singleCategory?.symbol ?? "list.bullet"),
                tint: accent,
                size: 36
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 1) {
                Text(total.bytes)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(accent)
                    .monospacedDigit()
                Text("\(itemCount) elemento\(itemCount == 1 ? "" : "s")")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 24)
        .padding(.bottom, 14)
        .background(.bar)
    }

    private var title: String {
        switch mode {
        case .confirm:
            return "Revisar antes de limpiar"
        case .inspect:
            return singleCategory?.title ?? "Detalle"
        }
    }

    private var subtitle: String {
        switch mode {
        case .confirm:
            return "Esto es lo que se va a borrar. Nada se elimina hasta que confirmes."
        case .inspect:
            return singleCategory?.detail
                ?? "Contenido actual, agrupado por categoría. Solo lectura."
        }
    }

    // MARK: - Pie

    private var footer: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: mode == .confirm ? "exclamationmark.triangle.fill" : "eye")
                    .font(.system(size: 10.5))
                    .foregroundStyle(mode == .confirm ? Palette.analyze : Color.secondary)

                Text(
                    mode == .confirm
                        ? "Se borra definitivamente: no pasa por la Papelera."
                        : "Solo lectura: desde aquí no se elimina nada."
                )
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
            }

            Spacer()

            if mode == .confirm {
                Button("Cancelar") { dismiss() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)

                ActionButton(
                    title: "Eliminar \(total.bytes)",
                    symbol: "trash",
                    tint: Palette.clean
                ) {
                    dismiss()
                    onConfirm()
                }
            } else {
                ActionButton(title: "Cerrar", symbol: "xmark", tint: accent, filled: false) {
                    dismiss()
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .background(.bar)
    }

    // MARK: - Secciones

    private func sectionHeader(_ group: ReviewGroup) -> some View {
        HStack(spacing: 6) {
            Image(systemName: group.category.symbol)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(group.category.tint)

            Text(group.category.title)
                .font(.system(size: 10.5, weight: .semibold))
                .textCase(.uppercase)
                .tracking(0.55)
                .foregroundStyle(.secondary)

            if group.category.isSensitive {
                Pill(text: "revisar", tint: Palette.analyze)
            }
            if group.category.requiresAdmin {
                Pill(text: "admin", tint: .secondary)
            }

            Spacer()

            Text("\(group.items.count) elem. · \(group.total.bytes)")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.tertiary)
                .monospacedDigit()
        }
        .padding(.horizontal, 2)
    }

    private func itemsCard(_ group: ReviewGroup) -> some View {
        Card(padding: 0, cornerRadius: 12) {
            LazyVStack(spacing: 0) {
                ForEach(Array(group.items.enumerated()), id: \.element.id) { offset, item in
                    if offset > 0 {
                        Divider().opacity(0.35).padding(.leading, 32)
                    }
                    itemRow(item)
                }
            }
        }
    }

    private func itemRow(_ item: CleanItem) -> some View {
        HStack(spacing: 9) {
            Image(systemName: "doc")
                .font(.system(size: 9.5))
                .foregroundStyle(.tertiary)
                .frame(width: 14)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.name)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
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
            .help("Mostrar en el Finder")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}

struct ReviewGroup: Identifiable {
    var id: String { category.id }
    let category: CleanCategory
    let items: [CleanItem]

    var total: Int64 { items.reduce(0) { $0 + $1.size } }
}
