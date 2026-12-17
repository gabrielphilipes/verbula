import Carbon.HIToolbox
import os

/// ⌃⌥T through Carbon `RegisterEventHotKey` (AD-007): no dependency and no Accessibility permission.
/// If the shortcut is taken by another app, registration fails silently (logged only).
@MainActor
final class GlobalHotKey {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "io.github.gabrielphilipes.verbula",
        category: "hotkey"
    )
    /// Read from the C callback, which Carbon invokes on the main thread.
    nonisolated(unsafe) private static var action: (@MainActor () -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?

    func register(_ handler: @escaping @MainActor () -> Void) {
        guard hotKeyRef == nil else { return }
        Self.action = handler

        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installStatus = InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            Task { @MainActor in GlobalHotKey.action?() }
            return noErr
        }, 1, &spec, nil, &handlerRef)
        guard installStatus == noErr else {
            Self.logger.error("InstallEventHandler failed: OSStatus \(installStatus, privacy: .public)")
            return
        }

        let id = EventHotKeyID(signature: OSType(0x5652_424C), id: 1) // "VRBL"
        let status = RegisterEventHotKey(
            UInt32(kVK_ANSI_T),
            UInt32(controlKey | optionKey),
            id,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        if status != noErr {
            hotKeyRef = nil
            Self.logger.error("RegisterEventHotKey ⌃⌥T failed: OSStatus \(status, privacy: .public)")
        }
    }
}
