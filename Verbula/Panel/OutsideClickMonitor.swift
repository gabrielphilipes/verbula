import AppKit

/// Reports mouse-downs outside P1 (criterion 14). P1 never activates the app, so `resignKey`
/// alone misses clicks; a global monitor sees clicks in other apps and a local one sees clicks in
/// Verbula's other windows (status item). Mouse monitors need no Accessibility permission.
@MainActor
final class OutsideClickMonitor {
    private var monitors: [Any] = []

    /// Starts watching; `onOutsideClick` runs for every mouse-down outside `panel` and its sheets.
    func start(for panel: NSWindow, onOutsideClick: @escaping @MainActor () -> Void) {
        stop()
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { _ in
            MainActor.assumeIsolated { onOutsideClick() }
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak panel] event in
            MainActor.assumeIsolated {
                if let panel, !Self.belongs(event.window, to: panel) { onOutsideClick() }
            }
            return event
        }) {
            monitors.append(local)
        }
    }

    func stop() {
        for monitor in monitors { NSEvent.removeMonitor(monitor) }
        monitors.removeAll()
    }

    /// The panel itself, a menu, a sheet on it (e.g. a system download prompt) or one of its child windows.
    private static func belongs(_ window: NSWindow?, to panel: NSWindow) -> Bool {
        guard let window else { return false }
        if window === panel { return true }
        // A context menu opened from the panel (e.g. on the selected translation).
        if window.level >= .popUpMenu { return true }
        if window.sheetParent === panel { return true }
        return panel.childWindows?.contains { $0 === window } ?? false
    }
}
