import SwiftUI

/// Icons P1, P4 and P5 draw from the canvas symbols (`.doan/canvases/2-panels.html`) because no SF
/// Symbol matches them: `#i-swap` (top arrow right, bottom arrow left, half heads), `#i-copy` (two
/// overlapping rounded squares), `#i-capture` (viewfinder corners with two text lines), `#i-arrow`
/// `#i-record` (a monitor with a filled dot) and `#i-access` (a standing figure, arms open; the SF
/// Symbols draw it circled or filled). Paths are the canvas ones in its 16 x 16 view box, stroked 1.3
/// (`#i-access` 1.4); the dot of `#i-record` and the head of `#i-access` are filled.
struct PanelIcon: View {
    enum Symbol {
        case swap
        case copy
        case capture
        case arrow
        case record
        case access
        /// `i-image`, the P4 hint "Clique numa palavra da imagem para abrir o card" (phase 2a).
        case image
    }

    let symbol: Symbol
    var size: CGFloat = 14

    var body: some View {
        PanelIconShape(symbol: symbol)
            .stroke(style: StrokeStyle(lineWidth: (symbol == .access ? 1.4 : 1.3) * size / 16, lineCap: .round, lineJoin: .round))
            .overlay {
                if symbol == .record {
                    // <circle cx="8" cy="7.3" r="1.9" fill="currentColor"/>
                    Circle()
                        .frame(width: 3.8 * size / 16, height: 3.8 * size / 16)
                        .position(x: 8 * size / 16, y: 7.3 * size / 16)
                } else if symbol == .image {
                    // <circle cx="5.8" cy="6.3" r="1.1" fill="currentColor"/>
                    Circle()
                        .frame(width: 2.2 * size / 16, height: 2.2 * size / 16)
                        .position(x: 5.8 * size / 16, y: 6.3 * size / 16)
                } else if symbol == .access {
                    // <circle cx="8" cy="3.2" r="1.4" fill="currentColor"/>
                    Circle()
                        .frame(width: 2.8 * size / 16, height: 2.8 * size / 16)
                        .position(x: 8 * size / 16, y: 3.2 * size / 16)
                }
            }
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
        case .capture:
            // M2 5V3a1 1 0 0 1 1-1h2 M11 2h2a1 1 0 0 1 1 1v2 M14 11v2a1 1 0 0 1-1 1h-2 M5 14H3a1 1 0 0 1-1-1v-2
            path.move(to: CGPoint(x: 2, y: 5))
            path.addLine(to: CGPoint(x: 2, y: 3))
            path.addArc(center: CGPoint(x: 3, y: 3), radius: 1, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
            path.addLine(to: CGPoint(x: 5, y: 2))
            path.move(to: CGPoint(x: 11, y: 2))
            path.addLine(to: CGPoint(x: 13, y: 2))
            path.addArc(center: CGPoint(x: 13, y: 3), radius: 1, startAngle: .degrees(270), endAngle: .degrees(0), clockwise: false)
            path.addLine(to: CGPoint(x: 14, y: 5))
            path.move(to: CGPoint(x: 14, y: 11))
            path.addLine(to: CGPoint(x: 14, y: 13))
            path.addArc(center: CGPoint(x: 13, y: 13), radius: 1, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
            path.addLine(to: CGPoint(x: 11, y: 14))
            path.move(to: CGPoint(x: 5, y: 14))
            path.addLine(to: CGPoint(x: 3, y: 14))
            path.addArc(center: CGPoint(x: 3, y: 13), radius: 1, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
            path.addLine(to: CGPoint(x: 2, y: 11))
            // M5.5 6.5h5 M5.5 9.5h3.5
            path.move(to: CGPoint(x: 5.5, y: 6.5))
            path.addLine(to: CGPoint(x: 10.5, y: 6.5))
            path.move(to: CGPoint(x: 5.5, y: 9.5))
            path.addLine(to: CGPoint(x: 9, y: 9.5))
        case .arrow:
            // M2.5 8h11 M10 4.5L13.5 8 10 11.5
            path.move(to: CGPoint(x: 2.5, y: 8))
            path.addLine(to: CGPoint(x: 13.5, y: 8))
            path.move(to: CGPoint(x: 10, y: 4.5))
            path.addLine(to: CGPoint(x: 13.5, y: 8))
            path.addLine(to: CGPoint(x: 10, y: 11.5))
        case .record:
            // rect x1.8 y3 w12.4 h8.6 rx1.4; M5.5 14h5 (the dot is the overlay of `PanelIcon`)
            path.addRoundedRect(in: CGRect(x: 1.8, y: 3, width: 12.4, height: 8.6), cornerSize: CGSize(width: 1.4, height: 1.4))
            path.move(to: CGPoint(x: 5.5, y: 14))
            path.addLine(to: CGPoint(x: 10.5, y: 14))
        case .access:
            // M3 5.8c1.7.5 3.3.7 5 .7s3.3-.2 5-.7 M8 6.5v3.2 M8 9.7l-2.2 4.3 M8 9.7l2.2 4.3 (the head is
            // the overlay of `PanelIcon`)
            path.move(to: CGPoint(x: 3, y: 5.8))
            path.addCurve(to: CGPoint(x: 8, y: 6.5), control1: CGPoint(x: 4.7, y: 6.3), control2: CGPoint(x: 6.3, y: 6.5))
            path.addCurve(to: CGPoint(x: 13, y: 5.8), control1: CGPoint(x: 9.7, y: 6.5), control2: CGPoint(x: 11.3, y: 6.3))
            path.move(to: CGPoint(x: 8, y: 6.5))
            path.addLine(to: CGPoint(x: 8, y: 9.7))
            path.addLine(to: CGPoint(x: 5.8, y: 14))
            path.move(to: CGPoint(x: 8, y: 9.7))
            path.addLine(to: CGPoint(x: 10.2, y: 14))
        case .image:
            // rect x2 y3 w12 h10 rx1.5; M2.5 11.5l3.5-3 2.5 2 2-1.5 3 2.5 (the dot is the overlay)
            path.addRoundedRect(in: CGRect(x: 2, y: 3, width: 12, height: 10), cornerSize: CGSize(width: 1.5, height: 1.5))
            path.move(to: CGPoint(x: 2.5, y: 11.5))
            path.addLine(to: CGPoint(x: 6, y: 8.5))
            path.addLine(to: CGPoint(x: 8.5, y: 10.5))
            path.addLine(to: CGPoint(x: 10.5, y: 9))
            path.addLine(to: CGPoint(x: 13.5, y: 11.5))
        }
        let scale = min(rect.width, rect.height) / 16
        return path.applying(CGAffineTransform(scaleX: scale, y: scale).translatedBy(x: rect.minX / scale, y: rect.minY / scale))
    }
}
