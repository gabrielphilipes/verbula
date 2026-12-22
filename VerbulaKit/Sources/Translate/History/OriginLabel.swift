import Foundation

/// What the J4 detail says about where a record came from (1b criterion 26): "Digitado",
/// "Seleção em <app>", "Captura em <app>", or "Seleção"/"Captura" when the app is unknown.
/// The app turns each case into its localized text.
public enum OriginLabel: Sendable, Equatable {
    case typed
    /// `app` is `nil` when `sourceAppName` is missing, empty or only whitespace.
    case selection(app: String?)
    case capture(app: String?)
    /// "Escrita" (phase 3c, AD-138): written in the J3, never with an app.
    case writing

    /// Typed text never names an app, even if one was stored.
    public init(origin: RecordOrigin, appName: String?) {
        let trimmed = appName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let app = trimmed?.isEmpty == false ? trimmed : nil
        switch origin {
        case .typed: self = .typed
        case .selection: self = .selection(app: app)
        case .capture: self = .capture(app: app)
        case .writing: self = .writing
        }
    }
}
