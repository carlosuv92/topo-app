import Foundation

struct UninstallReport {
    var trashed: Int = 0
    var freed: Int64 = 0
    var failures: [String] = []

    var summary: String {
        if failures.isEmpty {
            return "\(trashed) elemento\(trashed == 1 ? "" : "s") movido\(trashed == 1 ? "" : "s") a la Papelera · \(freed.bytes)"
        }
        return "Movidos \(trashed) · \(freed.bytes). \(failures.count) con problemas."
    }
}

enum Uninstaller {

    static func uninstall(app: AppBundle, leftovers: [Leftover], moveToTrash: Bool = true) -> UninstallReport {
        var report = UninstallReport()

        if AppScanner.isRunning(app) {
            AppScanner.terminate(app)
            // Give the app a moment to flush its state before removing files.
            Thread.sleep(forTimeInterval: 1.2)
        }

        var targets: [(url: URL, knownSize: Int64)] = [
            (app.bundleURL, app.size)
        ]
        for leftover in leftovers where !leftover.requiresAdmin {
            targets.append((leftover.url, leftover.size))
        }
        let adminLeftovers = leftovers.filter(\.requiresAdmin)

        for target in targets {
            let url = target.url
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            // Measure before moving/removing; after trashing, the original URL no longer exists.
            let freedSize = target.knownSize > 0 ? target.knownSize : CleanupEngine.size(of: url)
            do {
                if moveToTrash {
                    try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                } else {
                    try FileManager.default.removeItem(at: url)
                }
                report.trashed += 1
                report.freed += freedSize
            } catch {
                report.failures.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }

        if !adminLeftovers.isEmpty {
            let command = adminLeftovers
                .map { "rm -rf \(Paths.quote($0.url.path))" }
                .joined(separator: " ; ")
            let result = Admin.run(command)
            if result.ok {
                report.trashed += adminLeftovers.count
                report.freed += adminLeftovers.reduce(0) { $0 + $1.size }
            } else {
                report.failures.append(
                    "Elementos del sistema no eliminados: \(result.combined)"
                )
            }
        }

        return report
    }
}
