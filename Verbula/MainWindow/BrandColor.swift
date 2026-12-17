import SwiftUI

/// Verbula's one custom colour (PRD visual identity), `--brand` / `--brand-tint` in
/// `.doan/assets/macos.css`. Everything else uses the system accent colour.
extension Color {
    static let brand = Color(red: 0x5B / 255, green: 0x4B / 255, blue: 0xD6 / 255)
    /// `--brand-tint` (#EEEBFC) is the brand at about 11 % over white; as an opacity it also works
    /// on dark backgrounds.
    static let brandTint = brand.opacity(0.11)
}
