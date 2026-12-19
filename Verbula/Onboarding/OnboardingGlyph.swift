import SwiftUI

/// Icons the onboarding draws from the canvas symbols (`.doan/canvases/1-installation-onboarding.html`)
/// because no SF Symbol matches them: `translate` is the 文A of O1, O3 and the O5 menu bar (SF
/// `translate` draws two speech bubbles) and `keyboard` is the O4 outline with two key rows (SF
/// `keyboard` draws a full key grid). Paths are the canvas ones in its 20 x 20 view box, stroked 1.5.
struct OnboardingGlyph: View {
    enum Symbol {
        case translate
        case keyboard
    }

    let symbol: Symbol
    var size: CGFloat = 20

    var body: some View {
        OnboardingGlyphShape(symbol: symbol)
            .stroke(style: StrokeStyle(lineWidth: 1.5 * size / 20, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

private struct OnboardingGlyphShape: Shape {
    let symbol: OnboardingGlyph.Symbol

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch symbol {
        case .translate:
            // M3 5h8 M7 3v2 M5 5c0 3 2 5 5 6 M9 5c-.5 3-2.5 5.5-5.5 6.5
            path.move(to: CGPoint(x: 3, y: 5))
            path.addLine(to: CGPoint(x: 11, y: 5))
            path.move(to: CGPoint(x: 7, y: 3))
            path.addLine(to: CGPoint(x: 7, y: 5))
            path.move(to: CGPoint(x: 5, y: 5))
            path.addCurve(to: CGPoint(x: 10, y: 11), control1: CGPoint(x: 5, y: 8), control2: CGPoint(x: 7, y: 10))
            path.move(to: CGPoint(x: 9, y: 5))
            path.addCurve(to: CGPoint(x: 3.5, y: 11.5), control1: CGPoint(x: 8.5, y: 8), control2: CGPoint(x: 6.5, y: 10.5))
            // M11 17l3.5-8 3.5 8 M12.2 14.5h4.6
            path.move(to: CGPoint(x: 11, y: 17))
            path.addLine(to: CGPoint(x: 14.5, y: 9))
            path.addLine(to: CGPoint(x: 18, y: 17))
            path.move(to: CGPoint(x: 12.2, y: 14.5))
            path.addLine(to: CGPoint(x: 16.8, y: 14.5))
        case .keyboard:
            // rect x2.5 y5 w15 h10 rx2; M5.5 8h1 M8.5 8h1 M11.5 8h1 M14 8h.5 M6 12h8
            path.addRoundedRect(in: CGRect(x: 2.5, y: 5, width: 15, height: 10), cornerSize: CGSize(width: 2, height: 2))
            for (x, length) in [(5.5, 1.0), (8.5, 1.0), (11.5, 1.0), (14, 0.5)] {
                path.move(to: CGPoint(x: x, y: 8))
                path.addLine(to: CGPoint(x: x + length, y: 8))
            }
            path.move(to: CGPoint(x: 6, y: 12))
            path.addLine(to: CGPoint(x: 14, y: 12))
        }
        return path.applying(CGAffineTransform(scaleX: rect.width / 20, y: rect.height / 20))
    }
}
