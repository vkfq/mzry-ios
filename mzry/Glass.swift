import SwiftUI

// Liquid Glass on iOS 26+, a frosted material on older systems.

@available(iOS 26.0, *)
private func mzryGlass(_ interactive: Bool, _ tint: Color?) -> Glass {
    var g: Glass = .regular
    if let tint { g = g.tint(tint) }
    if interactive { g = g.interactive() }
    return g
}

extension View {
    @ViewBuilder
    func glass<S: Shape>(_ shape: S, interactive: Bool = false, tint: Color? = nil,
                         id: String? = nil, in ns: Namespace.ID? = nil) -> some View {
        if #available(iOS 26.0, *) {
            if let id, let ns {
                // Same id in one GlassEffectContainer = Apple's Liquid Glass morph between the shapes.
                self.glassEffect(mzryGlass(interactive, tint), in: shape).glassEffectID(id, in: ns)
            } else {
                self.glassEffect(mzryGlass(interactive, tint), in: shape)
            }
        } else {
            self.background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(Color.white.opacity(0.12), lineWidth: 0.5))
        }
    }
}

/// Lets neighbouring glass shapes blend and morph into each other (iOS 26+).
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder var content: Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

struct GlassIconButton: View {
    let symbol: String
    var size: CGFloat = 46
    var disabled = false
    var glassID: String? = nil
    var ns: Namespace.ID? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(disabled ? 0.3 : 0.95))
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .glass(Circle(), interactive: true, id: glassID, in: ns)
    }
}

/// The mzry "m": two arches, same geometry as the desktop mark (22.2 unit grid).
struct MarkGlyph: Shape {
    func path(in r: CGRect) -> Path {
        let s = min(r.width, r.height) / 22.2
        let ox = r.midX - 11.1 * s, oy = r.midY - 11.1 * s
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
        let k: CGFloat = 4.07 // cubic control height for a semicircle of radius 3.05
        var path = Path()
        path.move(to: p(5, 17.5))
        path.addLine(to: p(5, 10.6))
        path.addCurve(to: p(11.1, 10.6), control1: p(5, 10.6 - k), control2: p(11.1, 10.6 - k))
        path.addLine(to: p(11.1, 17.5))
        path.move(to: p(11.1, 10.6))
        path.addCurve(to: p(17.2, 10.6), control1: p(11.1, 10.6 - k), control2: p(17.2, 10.6 - k))
        path.addLine(to: p(17.2, 17.5))
        return path
    }
}

struct MarkView: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.11, green: 0.118, blue: 0.145), Color(red: 0.04, green: 0.043, blue: 0.055)],
                                     startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .stroke(LinearGradient(colors: [Color.white.opacity(0.33), Color.white.opacity(0.06)], startPoint: .top, endPoint: .bottom),
                        lineWidth: max(1, size / 32))
            MarkGlyph()
                .stroke(LinearGradient(colors: [Color(red: 0.96, green: 0.96, blue: 0.97), Color(red: 0.73, green: 0.75, blue: 0.94)],
                                       startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: 2.1 * size / 22.2, lineCap: .round, lineJoin: .round))
        }
        .frame(width: size, height: size)
    }
}
