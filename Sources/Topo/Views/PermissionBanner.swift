import AppKit
import SwiftUI

/// Aviso para pedir Acceso Total al Disco, al estilo de las apps nativas:
/// aparece solo cuando hace falta y lleva directo al panel correcto.
struct PermissionBanner: View {
    @ObservedObject var model: PermissionsModel
    var compact: Bool = false

    var body: some View {
        if !model.hasFullDiskAccess {
            HStack(alignment: .center, spacing: 12) {
                IconBadge(symbol: "lock.shield", tint: Palette.analyze, size: 32)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Activa el Acceso Total al Disco")
                        .font(.system(size: 12, weight: .semibold))

                    Text(
                        compact
                            ? "Así Topo puede leer restos de apps dentro de ~/Library/Containers."
                            : "macOS protege Correo, Safari, Mensajes y parte de ~/Library/Containers. Sin este permiso esas zonas se omiten al buscar restos."
                    )
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                    if model.justRechecked {
                        Text("Sigue sin estar activo. Si acabas de concederlo, cierra y vuelve a abrir Topo.")
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.analyze)
                    }
                }

                Spacer(minLength: 8)

                HStack(spacing: 8) {
                    Button("Ya lo activé") {
                        model.refresh()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)

                    ActionButton(
                        title: "Abrir Ajustes",
                        symbol: "arrow.up.forward.app",
                        tint: Palette.analyze,
                        filled: false
                    ) {
                        Permissions.openFullDiskAccessSettings()
                    }
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Palette.analyze.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Palette.analyze.opacity(0.20), lineWidth: 1)
            )
        }
    }
}
