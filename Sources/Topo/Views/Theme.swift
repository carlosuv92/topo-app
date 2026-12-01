import AppKit
import SwiftUI

enum Palette {
    static let clean = Color(red: 0.12, green: 0.76, blue: 0.56)
    static let software = Color(red: 0.22, green: 0.54, blue: 1.00)
    static let optimize = Color(red: 0.55, green: 0.42, blue: 0.96)
    static let analyze = Color(red: 0.96, green: 0.56, blue: 0.18)
    static let status = Color(red: 0.96, green: 0.34, blue: 0.40)

    static let canvas = Color(nsColor: .underPageBackgroundColor)
    static let surface = Color(nsColor: .controlBackgroundColor)
    static let elevated = Color(nsColor: .windowBackgroundColor)
    static let hairline = Color.primary.opacity(0.08)
    static let subtleFill = Color.primary.opacity(0.045)
}

enum PathsCache {
    static let homePath = Paths.home.path
    static func abbreviated(_ path: String) -> String {
        if path.hasPrefix(homePath) {
            return "~" + path.dropFirst(homePath.count)
        }
        return path
    }
}

enum IconCache {
    private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 300
        return cache
    }()

    static func icon(forFile path: String) -> NSImage {
        let key = path as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        let image = NSWorkspace.shared.icon(forFile: path)
        cache.setObject(image, forKey: key)
        return image
    }
}

enum Section: String, CaseIterable, Identifiable {
    case clean, software, optimize, analyze, status

    var id: String { rawValue }

    enum Group: String, CaseIterable {
        case maintenance = "Mantenimiento"
        case diagnostics = "Diagnóstico"
    }

    var group: Group {
        switch self {
        case .clean, .software, .optimize: return .maintenance
        case .analyze, .status: return .diagnostics
        }
    }

    var title: String {
        switch self {
        case .clean: return "Limpieza"
        case .software: return "Aplicaciones"
        case .optimize: return "Optimizar"
        case .analyze: return "Disco"
        case .status: return "Estado"
        }
    }

    var symbol: String {
        switch self {
        case .clean: return "sparkles"
        case .software: return "square.grid.2x2"
        case .optimize: return "slider.horizontal.3"
        case .analyze: return "chart.pie"
        case .status: return "waveform.path.ecg"
        }
    }

    var tint: Color {
        switch self {
        case .clean: return Palette.clean
        case .software: return Palette.software
        case .optimize: return Palette.optimize
        case .analyze: return Palette.analyze
        case .status: return Palette.status
        }
    }

    var subtitle: String {
        switch self {
        case .clean: return "Cachés, registros y restos que ya no necesitas"
        case .software: return "Desinstala apps junto con todo lo que dejan"
        case .optimize: return "Mantenimiento del sistema con un clic"
        case .analyze: return "Encuentra qué está ocupando tu disco"
        case .status: return "CPU, memoria, red y batería en vivo"
        }
    }
}

// MARK: - Estado sin macros
//
// macOS 27 define `@State` como macro y el plugin `SwiftUIMacros` solo viene
// con Xcode completo. Con Command Line Tools usamos `@StateObject`, que sigue
// siendo un property wrapper normal.

final class HoverBox: ObservableObject {
    @Published var isOn = false
}

// MARK: - Contenedores y cabeceras

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    var cornerRadius: CGFloat = 15
    var tint: Color? = nil
    let content: Content

    init(
        padding: CGFloat = 16,
        cornerRadius: CGFloat = 15,
        tint: Color? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.tint = tint
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Palette.surface)
                    if let tint {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [tint.opacity(0.09), tint.opacity(0.015), Color.clear],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        tint != nil ? tint!.opacity(0.20) : Palette.hairline,
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.045), radius: 8, x: 0, y: 2)
    }
}

struct SectionHeader<Trailing: View>: View {
    let section: Section
    let trailing: Trailing

    init(section: Section, @ViewBuilder trailing: () -> Trailing) {
        self.section = section
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            IconBadge(symbol: section.symbol, tint: section.tint, size: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text(section.title)
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                Text(section.subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 12)

            trailing
        }
        .padding(.horizontal, 24)
        .padding(.top, 30)
        .padding(.bottom, 14)
        .background(.bar)
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(section: Section) {
        self.init(section: section) { EmptyView() }
    }
}

struct IconBadge: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 30

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [tint.opacity(0.22), tint.opacity(0.11)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: size, height: size)
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .strokeBorder(tint.opacity(0.22), lineWidth: 0.75)
            )
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: size * 0.44, weight: .semibold))
                    .foregroundStyle(tint)
            )
    }
}

struct Pill: View {
    let text: String
    var tint: Color = .secondary

    var body: some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .textCase(.uppercase)
            .tracking(0.45)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(tint.opacity(0.13)))
            .foregroundStyle(tint)
    }
}

struct BannerNotice: View {
    let symbol: String
    let text: String
    var tint: Color = Palette.clean

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(.primary.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(tint.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(tint.opacity(0.20), lineWidth: 1)
        )
    }
}

// MARK: - Acciones

struct ActionButton: View {
    let title: String
    let symbol: String
    var tint: Color = .accentColor
    var filled: Bool = true
    var disabled: Bool = false
    var action: () -> Void

    @StateObject private var hover = HoverBox()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .bold))
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 7)
            .foregroundStyle(filled ? Color.white : tint)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        filled
                            ? tint.opacity(hover.isOn ? 1.0 : 0.90)
                            : tint.opacity(hover.isOn ? 0.16 : 0.09)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(filled ? Color.white.opacity(0.16) : tint.opacity(0.24), lineWidth: 1)
            )
            .scaleEffect(hover.isOn && !disabled ? 1.015 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.85), value: hover.isOn)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1)
        .onHover { hover.isOn = $0 }
    }
}

// MARK: - Datos y visualizaciones

struct MetricBar: View {
    let value: Double
    var tint: Color = Palette.clean
    var height: CGFloat = 6

    var body: some View {
        let clamped = min(max(value, 0), 1)
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [tint, tint.opacity(0.75)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(proxy.size.width * clamped, clamped > 0 ? 3 : 0))
                    .animation(.spring(response: 0.38, dampingFraction: 0.9), value: clamped)
            }
        }
        .frame(height: height)
    }
}

struct RingGauge: View {
    let value: Double
    var tint: Color
    var size: CGFloat = 54
    var lineWidth: CGFloat = 6
    var label: String? = nil

    var body: some View {
        let clamped = min(max(value, 0), 1)
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.08), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: clamped)
                .stroke(
                    AngularGradient(
                        colors: [tint.opacity(0.75), tint],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.45, dampingFraction: 0.88), value: clamped)

            if let label {
                Text(label)
                    .font(.system(size: size * 0.24, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
        }
        .frame(width: size, height: size)
    }
}

struct Sparkline: View {
    let values: [Double]
    var tint: Color
    var filled: Bool = true
    var normalizedMax: Double? = nil

    var body: some View {
        Canvas { context, size in
            guard values.count > 1 else { return }
            let peak = max(normalizedMax ?? (values.max() ?? 0), 0.0001)
            let stepX = size.width / CGFloat(max(values.count - 1, 1))

            var line = Path()
            for (index, value) in values.enumerated() {
                let x = CGFloat(index) * stepX
                let clamped = min(max(value / peak, 0), 1)
                let y = size.height - (CGFloat(clamped) * size.height * 0.88) - 2
                if index == 0 {
                    line.move(to: CGPoint(x: x, y: y))
                } else {
                    line.addLine(to: CGPoint(x: x, y: y))
                }
            }

            if filled {
                var area = line
                area.addLine(to: CGPoint(x: size.width, y: size.height))
                area.addLine(to: CGPoint(x: 0, y: size.height))
                area.closeSubpath()
                context.fill(
                    area,
                    with: .linearGradient(
                        Gradient(colors: [tint.opacity(0.28), tint.opacity(0.01)]),
                        startPoint: .zero,
                        endPoint: CGPoint(x: 0, y: size.height)
                    )
                )
            }

            context.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
        }
    }
}

struct StatBlock: View {
    let label: String
    let value: String
    var tint: Color = .primary
    var caption: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .textCase(.uppercase)
                .tracking(0.55)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 21, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
                .monospacedDigit()
                .contentTransition(.numericText())
            if let caption {
                Text(caption)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: 11) {
            IconBadge(symbol: symbol, tint: .secondary, size: 48)
            Text(title)
                .font(.system(size: 14, weight: .semibold))
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

struct CheckCircle: View {
    let isOn: Bool
    var tint: Color

    var body: some View {
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 15.5, weight: .medium))
            .foregroundStyle(isOn ? tint : Color.secondary.opacity(0.45))
            .contentTransition(.symbolEffect(.replace))
    }
}

/// Icono real de la app (el .icns del bundle), cacheado en memoria y recortado a squircle.
struct AppIconMark: View {
    var size: CGFloat = 28

    private static let cachedBundleIcon: NSImage? = {
        guard let path = Bundle.main.path(forResource: "AppIcon", ofType: "icns") else { return nil }
        return NSImage(contentsOfFile: path)
    }()

    var body: some View {
        Group {
            if let bundleIcon = Self.cachedBundleIcon {
                Image(nsImage: bundleIcon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: size, height: size)
            } else {
                RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Palette.clean, Palette.software],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: size, height: size)
                    .overlay(
                        Image(systemName: "pawprint.fill")
                            .font(.system(size: size * 0.44, weight: .bold))
                            .foregroundStyle(.white)
                    )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
    }
}

/// Segmento dentro de un control agrupado (estilo "Todo | Nada").
struct SplitAction: View {
    let title: String
    let symbol: String
    var disabled: Bool = false
    let action: () -> Void

    @StateObject private var hover = HoverBox()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 9, weight: .bold))
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
            }
            .foregroundStyle(hover.isOn && !disabled ? Color.primary : Color.secondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(hover.isOn && !disabled ? Color.primary.opacity(0.08) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1)
        .onHover { hover.isOn = $0 }
    }
}
