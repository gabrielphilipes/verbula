import AppKit
import ApplicationServices
import Capture
import CoreGraphics

/// The system side of `PermissionGate`: reads, requests and opens the System Settings pane of each
/// permission. Reading never prompts.
@MainActor
final class SystemPermissions: PermissionChecking {
    func isGranted(_ permission: Permission) -> Bool {
        switch permission {
        case .accessibility: AXIsProcessTrusted()
        case .screenRecording: CGPreflightScreenCaptureAccess()
        }
    }

    /// Shows the system request: puts Verbula in the list of the permission (criteria 10, 19).
    func request(_ permission: Permission) {
        switch permission {
        case .accessibility:
            // `kAXTrustedCheckOptionPrompt`, spelled out: the imported global is not concurrency-safe.
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        case .screenRecording:
            _ = CGRequestScreenCaptureAccess()
        }
    }

    /// System Settings › Privacidade e Segurança › Acessibilidade / Gravação de Tela.
    func openSettings(for permission: Permission) {
        let anchor = switch permission {
        case .accessibility: "Privacy_Accessibility"
        case .screenRecording: "Privacy_ScreenCapture"
        }
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") else { return }
        NSWorkspace.shared.open(url)
    }
}
