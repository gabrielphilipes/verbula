import AppKit
import SwiftUI

/// Esc while an alert whose default button is "Cancelar" is shown (2b criteria 30, 37, 57; AD-070):
/// the alert gives Return to "Cancelar" and so no button answers Esc; a local key monitor, like the
/// J4 card's (AD-092), cancels it. Used by the J2 word deletion and the A2 language deletion.
struct EscapeCancels: ViewModifier {
    let isActive: Bool
    let cancel: @MainActor () -> Void
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onChange(of: isActive, initial: true) { _, active in
                if active { start() } else { stop() }
            }
            .onDisappear(perform: stop)
    }

    private func start() {
        guard monitor == nil else { return }
        let cancel = cancel
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == 53,
                  event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty,
                  event.window?.isSheet == true
            else { return event }
            MainActor.assumeIsolated { cancel() }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
