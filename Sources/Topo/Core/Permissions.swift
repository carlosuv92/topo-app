import AppKit
import Foundation

/// Detección y guía de permisos del sistema.
///
/// topo funciona sin permisos especiales gracias a que solo toca cachés y
/// registros. Aun así, hay dos áreas que macOS protege y que solo se pueden
/// analizar con Acceso Total al Disco:
///
/// - `~/Library/Mail`, `~/Library/Safari`, `~/Library/Messages`
/// - buena parte de `~/Library/Containers` (restos de apps)
enum Permissions {

    static let probes = [
        "~/Library/Safari",
        "~/Library/Mail",
        "~/Library/Messages",
        "~/Library/Calendars",
        "~/Library/Application Support/AddressBook"
    ]

    /// `true` cuando podemos leer al menos una carpeta protegida por TCC.
    /// Si todo falla por permisos o ninguna zona existe aún, asumimos que no
    /// hay Acceso Total al Disco confirmado.
    static var hasFullDiskAccess: Bool {
        for probe in probes {
            let url = Paths.expand(probe)
            do {
                _ = try FileManager.default.contentsOfDirectory(atPath: url.path)
                return true
            } catch let error as NSError {
                if (error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoPermissionError)
                    || (error.domain == NSPOSIXErrorDomain && error.code == Int(EPERM)) {
                    return false
                }
            }
        }

        return false
    }

    static func openFullDiskAccessSettings() {
        let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
        )
        if let url {
            NSWorkspace.shared.open(url)
        }
    }

    static func openLoginItemsSettings() {
        let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LoginItems"
        )
        if let url {
            NSWorkspace.shared.open(url)
        }
    }
}

@MainActor
final class PermissionsModel: ObservableObject {
    @Published var hasFullDiskAccess: Bool = Permissions.hasFullDiskAccess
    @Published var justRechecked = false

    func refresh() {
        hasFullDiskAccess = Permissions.hasFullDiskAccess
        justRechecked = true
    }

    func refreshIfNeeded() {
        guard !hasFullDiskAccess else { return }
        let updated = Permissions.hasFullDiskAccess
        if updated {
            hasFullDiskAccess = true
            justRechecked = false
        }
    }
}
