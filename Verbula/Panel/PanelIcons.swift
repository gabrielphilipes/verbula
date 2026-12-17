import SwiftUI

/// Icons P1 draws from the canvas symbols (`.doan/canvases/2-panels.html`) because no SF Symbol
/// matches them: `#i-swap` (top arrow right, bottom arrow left, half heads) and `#i-copy` (two
/// overlapping rounded squares). Paths are the canvas ones in its 16 x 16 view box, stroked 1.3.
struct PanelIcon: View {
    enum Symbol {
        case swap
        case copy
    }

    let symbol: Symbol
    var size: CGFloat = 14

    var body: some View {
        PanelIconShape(symbol: symbol)
            .stroke(style: StrokeStyle(lineWidth: 1.3 * size / 16, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

private struct PanelIconShape: Shape {
    let symbol: PanelIcon.Symbol

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch symbol {
        case .swap:
            // M3 5.5h9.5L10 3 M13 10.5H3.5L6 13
            path.move(to: CGPoint(x: 3, y: 5.5))
            path.addLine(to: CGPoint(x: 12.5, y: 5.5))
            path.addLine(to: CGPoint(x: 10, y: 3))
            path.move(to: CGPoint(x: 13, y: 10.5))
            path.addLine(to: CGPoint(x: 3.5, y: 10.5))
            path.addLine(to: CGPoint(x: 6, y: 13))
        case .copy:
            // rect x5 y5 w8.5 h8.5 rx1.5; M3 10.5V3.8A1.3 1.3 0 0 1 4.3 2.5H10
            path.addRoundedRect(in: CGRect(x: 5, y: 5, width: 8.5, height: 8.5), cornerSize: CGSize(width: 1.5, height: 1.5))
            path.move(to: CGPoint(x: 3, y: 10.5))
            path.addLine(to: CGPoint(x: 3, y: 3.8))
            path.addArc(center: CGPoint(x: 4.3, y: 3.8), radius: 1.3, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
            path.addLine(to: CGPoint(x: 10, y: 2.5))
        }
        let scale = min(rect.width, rect.height) / 16
        return path.applying(CGAffineTransform(scaleX: scale, y: scale).translatedBy(x: rect.minX / scale, y: rect.minY / scale))
    }
}
