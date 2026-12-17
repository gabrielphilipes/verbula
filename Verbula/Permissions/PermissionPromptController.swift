import AppKit
import Capture
import SwiftUI

/// Shows P5 in its own small window (criteria 9, 10). One P5 at a time; showing it again replaces it.
@MainActor
final class PermissionPromptController: NSObject, NSWindowDelegate {
    private let gate: PermissionGate
    private let system: SystemPermissions
    private var window: NSWindow?
    /// The app that was active before P5; it gets the focus back when P5 closes.
    private var previousApp: NSRunningApplication?

    init(gate: PermissionGate, system: SystemPermissions) {
        self.gate = gate
        self.system = system
    }

    func show(_ permission: Permission, state: PermissionPromptState) {
        let frontmost = NSWorkspace.shared.frontmostApplication
        if frontmost != NSRunningApplication.current { previousApp = frontmost }

        let window = self.window ?? makeWindow()
        self.window = window
        window.title = permission == .accessibility
            ? String(localized: "Permissão de Acessibilidade")
            : String(localized: "Permissão de Gravação de Tela")
        let hosting = NSHostingView(rootView: PermissionPromptView(
            permission: permission,
            state: state,
            onDismiss: { [weak self] in self?.close() },
            onOpenSystemSettings: { [weak self] in self?.openSystemSettings(for: permission) }
        ))
        // The view pads for the transparent title bar itself; without this the fitting size counts
        // the title bar twice and leaves an empty band below the buttons.
        hosting.safeAreaRegions = []
        window.contentView = hosting
        window.setContentSize(hosting.fittingSize)
        window.center()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        guard let window, window.isVisible else { return }
        window.orderOut(nil)
        handBackFocus()
    }

    /// Criterion 10: the system prompt, then System Settings at the right pane. P5 closes: the steps
    /// continue in System Settings, and the next gesture shows "Permissão negada" while the
    /// permission is still missing (D7).
    private func openSystemSettings(for permission: Permission) {
        gate.didOpenSystemSettings(for: permission)
        system.request(permission)
        system.openSettings(for: permission)
        window?.orderOut(nil)
        previousApp = nil
    }

    private func handBackFocus() {
        defer { previousApp = nil }
        let otherWindows = NSApp.windows.contains { $0 !== window && $0.isVisible && $0.canBecomeMain }
        guard !otherWindows, let previousApp, !previousApp.isTerminated else { return }
        previousApp.activate(from: .current, options: [])
    }

    func windowWillClose(_ notification: Notification) {
        handBackFocus()
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: PermissionPromptView.width, height: 280),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: true
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.backgroundColor = .textBackgroundColor
        window.delegate = self
        return window
    }
}
