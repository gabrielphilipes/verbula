import Observation

/// The `a6-c` confirmation of "Apagar todos os dados" (phase 3b criteria 18, 25; Must never
/// "Apagar sem confirmar"): `Repouso --> Confirmando` ("Apagar…"), `Confirmando --> Repouso`
/// (Cancelar, Esc, closing the alert) and `Confirmando --> Apagando` ("Apagar tudo" only). The A6
/// erases only when `confirm()` answers `true`, so an alert answered twice, or answered after it was
/// cancelled, never erases.
@MainActor @Observable
public final class EraseConfirmation {
    /// The alert is shown.
    public private(set) var isConfirming = false

    public init() {}

    /// "Apagar…": shows the alert.
    public func ask() {
        isConfirming = true
    }

    /// "Cancelar", Esc or closing the alert: nothing is erased.
    public func cancel() {
        isConfirming = false
    }

    /// "Apagar tudo": `true` once, only while the alert is shown; the caller erases then.
    public func confirm() -> Bool {
        guard isConfirming else { return false }
        isConfirming = false
        return true
    }
}
