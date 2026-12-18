import AppKit
import SwiftUI

/// Verbula's one custom colour (PRD visual identity), `--brand` / `--brand-tint` in
/// `.doan/assets/macos.css`. Everything else uses the system accent colour.
extension Color {
    static let brand = Color(red: 0x5B / 255, green: 0x4B / 255, blue: 0xD6 / 255)
    /// `--brand-tint` (#EEEBFC) is the brand at about 11 % over white; as an opacity it also works
    /// on dark backgrounds.
    static let brandTint = brand.opacity(0.11)

    /// `--orange-tint`, the pending-action banner of P1 and P4: opaque cream (#FFF3E6 in the
    /// captures), because orange at low opacity over the grey panel turns pink. Dark mode keeps
    /// orange at 12 %.
    static let orangeTint = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor.systemOrange.withAlphaComponent(0.12)
            : NSColor(srgbRed: 1, green: 0xF3 / 255, blue: 0xE6 / 255, alpha: 1)
    })
}
