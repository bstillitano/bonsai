import AppKit
import SwiftUI

/// The bonsai drawing, in a 100×100 design space.
enum BonsaiMark {
    private static func point(_ r: CGRect, _ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: r.minX + x / 100 * r.width, y: r.minY + y / 100 * r.height)
    }

    static func pot(in r: CGRect) -> Path {
        let s = r.width / 100
        var p = Path()
        p.addRoundedRect(in: CGRect(origin: point(r, 22, 76), size: CGSize(width: 56 * s, height: 5.5 * s)),
                         cornerSize: CGSize(width: 2 * s, height: 2 * s))
        p.move(to: point(r, 26, 81.5))
        p.addLine(to: point(r, 74, 81.5))
        p.addLine(to: point(r, 69.5, 92))
        p.addQuadCurve(to: point(r, 67, 93.5), control: point(r, 69, 93.5))
        p.addLine(to: point(r, 33, 93.5))
        p.addQuadCurve(to: point(r, 30.5, 92), control: point(r, 31, 93.5))
        p.closeSubpath()
        return p
    }

    /// Separate pieces: filled one by one so overlapping strokes don't cancel each other out.
    static func trunk(in r: CGRect) -> [Path] {
        let s = r.width / 100
        var lower = Path()
        lower.move(to: point(r, 50, 76))
        lower.addCurve(to: point(r, 43, 61), control1: point(r, 50, 70), control2: point(r, 41, 68))
        var upper = Path()
        upper.move(to: point(r, 43, 61))
        upper.addCurve(to: point(r, 52, 47), control1: point(r, 45, 55), control2: point(r, 53, 53))
        upper.addCurve(to: point(r, 48, 34), control1: point(r, 51, 42), control2: point(r, 47, 39))
        var left = Path()
        left.move(to: point(r, 43.5, 60))
        left.addQuadCurve(to: point(r, 31, 54), control: point(r, 37, 60))
        var right = Path()
        right.move(to: point(r, 51.5, 48))
        right.addQuadCurve(to: point(r, 66, 43), control: point(r, 58, 48))
        var root = Path()
        root.move(to: point(r, 41, 77))
        root.addQuadCurve(to: point(r, 46.5, 70), control: point(r, 45.5, 76.5))
        root.addLine(to: point(r, 53.5, 70))
        root.addQuadCurve(to: point(r, 59, 77), control: point(r, 54.5, 76.5))
        root.closeSubpath()

        return [
            root,
            lower.strokedPath(StrokeStyle(lineWidth: 8.5 * s, lineCap: .round)),
            upper.strokedPath(StrokeStyle(lineWidth: 6 * s, lineCap: .round)),
            left.strokedPath(StrokeStyle(lineWidth: 3.5 * s, lineCap: .round)),
            right.strokedPath(StrokeStyle(lineWidth: 3.5 * s, lineCap: .round)),
        ]
    }

    static func potRim(in r: CGRect) -> Path {
        let s = r.width / 100
        return Path(roundedRect: CGRect(origin: point(r, 23, 76.6), size: CGSize(width: 54 * s, height: 1.4 * s)),
                    cornerSize: CGSize(width: 0.7 * s, height: 0.7 * s))
    }

    static func foliage(in r: CGRect) -> Path {
        var p = Path()
        for (x, y, w) in [(29.0, 53.0, 27.0), (68.0, 42.0, 29.0), (47.0, 27.0, 34.0)] {
            p.addPath(pad(in: r, x: x, y: y, width: w))
        }
        return p
    }

    private static func pad(in r: CGRect, x: CGFloat, y: CGFloat, width w: CGFloat) -> Path {
        let s = r.width / 100
        var p = Path()
        let blobs: [(CGFloat, CGFloat, CGFloat)] = [
            (-0.34, 0.06, 0.22), (-0.14, -0.10, 0.27), (0.12, -0.12, 0.28), (0.34, 0.04, 0.23), (0, 0.08, 0.30),
        ]
        for (dx, dy, rad) in blobs {
            let c = point(r, x + dx * w, y + dy * w)
            let radius = rad * w * s
            p.addEllipse(in: CGRect(x: c.x - radius, y: c.y - radius * 0.82, width: radius * 2, height: radius * 1.64))
        }
        return p
    }

    static func parts(in r: CGRect) -> [Path] {
        [pot(in: r)] + trunk(in: r) + [foliage(in: r)]
    }

    @MainActor static func menuBarImage() -> NSImage {
        let view = Canvas { ctx, size in
            for part in parts(in: CGRect(origin: .zero, size: size)) { ctx.fill(part, with: .color(.black)) }
        }
        .frame(width: 18, height: 18)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = renderer.nsImage ?? NSImage()
        image.isTemplate = true
        return image
    }
}

enum BonsaiColors {
    static let jade = Color(red: 0.44, green: 0.80, blue: 0.56)
    static let moss = Color(red: 0.22, green: 0.55, blue: 0.38)
    static let forestTop = Color(red: 0.13, green: 0.24, blue: 0.19)
    static let forestBottom = Color(red: 0.05, green: 0.11, blue: 0.08)
    static let paper = Color(red: 0.96, green: 0.91, blue: 0.82)
    static let bark = Color(red: 0.52, green: 0.33, blue: 0.22)
    static let barkDark = Color(red: 0.33, green: 0.20, blue: 0.13)
    static let glaze = Color(red: 0.22, green: 0.36, blue: 0.55)
    static let glazeDark = Color(red: 0.12, green: 0.20, blue: 0.34)
}

/// Full-colour app icon artwork, drawn on the macOS 1024pt icon grid.
struct BonsaiIcon: View {
    var body: some View {
        GeometryReader { geo in
            let side = geo.size.width
            let tile = side * 0.805
            ZStack {
                RoundedRectangle(cornerRadius: tile * 0.225, style: .continuous)
                    .fill(LinearGradient(colors: [BonsaiColors.forestTop, BonsaiColors.forestBottom], startPoint: .top, endPoint: .bottom))
                    .overlay(
                        RoundedRectangle(cornerRadius: tile * 0.225, style: .continuous)
                            .fill(RadialGradient(colors: [BonsaiColors.jade.opacity(0.22), .clear],
                                                 center: .init(x: 0.5, y: 0.35), startRadius: 0, endRadius: tile * 0.6))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: tile * 0.225, style: .continuous)
                            .strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.02)], startPoint: .top, endPoint: .bottom),
                                          lineWidth: tile * 0.006)
                    )
                    .frame(width: tile, height: tile)
                    .shadow(color: .black.opacity(0.35), radius: side * 0.025, y: side * 0.012)

                Circle()
                    .fill(RadialGradient(colors: [BonsaiColors.paper, BonsaiColors.paper.opacity(0.75)],
                                         center: .center, startRadius: 0, endRadius: tile * 0.25))
                    .frame(width: tile * 0.36, height: tile * 0.36)
                    .offset(x: tile * 0.15, y: -tile * 0.17)
                    .opacity(0.78)

                Canvas { ctx, size in
                    let r = CGRect(origin: .zero, size: size)
                    ctx.addFilter(.shadow(color: .black.opacity(0.35), radius: size.width * 0.012, y: size.width * 0.008))
                    ctx.drawLayer { ctx in
                        let bark = GraphicsContext.Shading.linearGradient(
                            Gradient(colors: [BonsaiColors.bark, BonsaiColors.barkDark]),
                            startPoint: CGPoint(x: r.minX + r.width * 0.4, y: r.minY + r.height * 0.3),
                            endPoint: CGPoint(x: r.minX + r.width * 0.6, y: r.minY + r.height * 0.8))
                        for part in BonsaiMark.trunk(in: r) { ctx.fill(part, with: bark) }
                        ctx.fill(BonsaiMark.foliage(in: r), with: .linearGradient(
                            Gradient(colors: [BonsaiColors.jade, BonsaiColors.moss]),
                            startPoint: CGPoint(x: r.midX, y: r.minY + r.height * 0.15), endPoint: CGPoint(x: r.midX, y: r.minY + r.height * 0.65)))
                        ctx.fill(BonsaiMark.pot(in: r), with: .linearGradient(
                            Gradient(colors: [BonsaiColors.glaze, BonsaiColors.glazeDark]),
                            startPoint: CGPoint(x: r.midX, y: r.minY + r.height * 0.76), endPoint: CGPoint(x: r.midX, y: r.maxY)))
                        ctx.fill(BonsaiMark.potRim(in: r), with: .color(.white.opacity(0.18)))
                    }
                }
                .frame(width: tile * 0.74, height: tile * 0.74)
                .offset(y: tile * 0.02)
            }
            .frame(width: side, height: side)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    @MainActor static func writePNG(to path: String, size: CGFloat = 1024) {
        let renderer = ImageRenderer(content: BonsaiIcon().frame(width: size, height: size))
        renderer.scale = 1
        if let tiff = renderer.nsImage?.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) {
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        }
    }
}
