import SwiftUI

/// Wim's mark, "Leader": the space bar's sign ␣ with a pressed key inside
/// it. Wim's leader is the space bar — ␣s, ␣t, ␣␣ — and the mark is the
/// moment just before something happens.
///
/// Wim's own file, beside Search's `Logomark` rather than in place of it, so
/// Design.swift stays upstream's and `git merge upstream/main` stays easy.
/// Like `Logomark` it draws no plate: the bracket takes the ink of the window
/// it is in, and the key keeps its coral in light and dark. The Dock icon
/// (`Icon/icon.swift`) is the same geometry on an ink plate — one shape, two
/// places, so a change to the numbers below goes there too.
struct WimMark: View {
    /// The mark's own canvas, nothing outside it: the bracket's outer edge,
    /// stroke included. On the icon's 100-unit plate it sits at (19.5, 31.5).
    static let canvas = CGSize(width: 61, height: 36)
    /// #FF5B3A, the one colour the mark has.
    static let coral = Color(red: 1.0, green: 0.357, blue: 0.227)

    var ink: Color = Palette.ink

    var body: some View {
        ZStack {
            Bracket().fill(ink)
            Key().fill(WimMark.coral)
        }
        .aspectRatio(WimMark.canvas.width / WimMark.canvas.height, contentMode: .fit)
        .accessibilityHidden(true)
    }

    /// The canvas fit into `rect`, centred, at the largest scale that keeps it
    /// inside — an SVG viewBox's "meet".
    private static func fit(_ rect: CGRect) -> (scale: CGFloat, point: (CGFloat, CGFloat) -> CGPoint) {
        let scale = min(rect.width / canvas.width, rect.height / canvas.height)
        let ox = rect.midX - canvas.width * scale / 2
        let oy = rect.midY - canvas.height * scale / 2
        return (scale, { x, y in CGPoint(x: ox + x * scale, y: oy + y * scale) })
    }

    /// ␣: down, across and up, 9 units thick with round ends and corners of 5.
    struct Bracket: Shape {
        func path(in rect: CGRect) -> Path {
            let (s, p) = WimMark.fit(rect)
            var line = Path()
            line.move(to: p(4.5, 4.5))
            line.addArc(tangent1End: p(4.5, 31.5), tangent2End: p(56.5, 31.5), radius: 5 * s)
            line.addArc(tangent1End: p(56.5, 31.5), tangent2End: p(56.5, 4.5), radius: 5 * s)
            line.addLine(to: p(56.5, 4.5))
            return line.strokedPath(StrokeStyle(lineWidth: 9 * s, lineCap: .round, lineJoin: .round))
        }
    }

    /// The pressed key: 14 units square, corners of 3.5, centred in the cup.
    struct Key: Shape {
        func path(in rect: CGRect) -> Path {
            let (s, p) = WimMark.fit(rect)
            let origin = p(23.5, 8.5)
            return Path(
                roundedRect: CGRect(x: origin.x, y: origin.y, width: 14 * s, height: 14 * s),
                cornerRadius: 3.5 * s, style: .continuous
            )
        }
    }
}
