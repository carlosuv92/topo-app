import AppKit
import SwiftUI

/// Revisión previa al borrado: muestra exactamente qué se va a eliminar,
/// agrupado por categoría, con rutas y tamaños.
struct ReviewSheet: View {
    let groups: [ReviewGroup]
    let total: Int64
    var onConfirm: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.45)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(groups) { group in
                        section(group)
                    }
                }
                .padding(20)
            }

            Divider().opacity(0.45)
            footer
        }
        .frame(width: 660, height: 570)
        .background(Palette.canvas)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            IconBadge(symbol: "checklist", tint: Palette.clean, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text("Revisar antes de limpiar")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                Text("Esto es lo que se va a borrar. Nada se elimina hasta que confirmes.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(total.bytes)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.clean)
                    .monospacedDigit()
                Text("\(itemCount) elementos")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 24)
        .padding(.bottom, 14)
        .background(.bar)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Palette.analyze)
                Text("Se borra definitivamente: no pasa por la Papelera.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()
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
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .background(.bar)
    }

    private func section(_ group: ReviewGroup) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: group.category.symbol)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(group.category.tint)
                Text(group.category.title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .textCase(.uppercase)
                    .tracking(0.55)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(group.items.count) elem. · \(group.total.bytes)")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 2)

            Card(padding: 0, cornerRadius: 12) {
                LazyVStack(spacing: 0) {
                    ForEach(Array(group.items.enumerated()), id: \.element.id) { offset, item in
                        if offset > 0 { Divider().opacity(0.35).padding(.leading, 32) }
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
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                    }
                }
            }
        }
    }

    private var itemCount: Int {
        groups.reduce(0) { $0 + $1.items.count }
    }
}

struct ReviewGroup: Identifiable {
    var id: String { category.id }
    let category: CleanCategory
    let items: [CleanItem]

    var total: Int64 { items.reduce(0) { $0 + $1.size } }
}
