import AppKit
import ImageIO
import Carbon.HIToolbox
import Probes
import SwiftUI
import Translation

/// S1, criterion 2: translate the same paragraph through
/// (a) `.translationTask()` in the open window,
/// (b) `TranslationSession(installedSource:target:)` with no view,
/// (c) a global shortcut (⌃⌥T) with the window closed - view-less and through a hidden host view.
@main
struct HostApp: App {
    @State private var model = HostModel.shared

    var body: some Scene {
        Window("TranslationHost", id: "main") {
            HostView(model: model)
                .frame(minWidth: 720, minHeight: 560)
        }
        MenuBarExtra("TranslationHost", systemImage: "character.bubble") {
            OpenWindowButton()
            Button("Sair") { NSApp.terminate(nil) }
        }
    }
}

struct OpenWindowButton: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button("Abrir janela") { openWindow(id: "main"); NSApp.activate() }
    }
}

@MainActor @Observable
final class HostModel {
    static let shared = HostModel()
    let rec = Recorder(suite: "translation-host")

    var direction = Direction.all[1] // en→pt-BR
    var statuses: [String: String] = [:]
    var log: [String] = []

    // (a) and the hidden host use a configuration; changing it re-runs `.translationTask`.
    var windowConfig: TranslationSession.Configuration?
    var hiddenConfig: TranslationSession.Configuration?
    var prepareConfig: TranslationSession.Configuration?
    var hiddenStartedAt: ContinuousClock.Instant?

    func append(_ line: String) {
        log.append(line)
        rec.log("- \(line)")
    }

    func refreshStatuses() async {
        for d in Direction.all {
            statuses[d.description] = TranslationProbe.describe(await TranslationProbe.status(d))
        }
    }

    var paragraph: String { Samples.paragraph(direction.source) }

    func config() -> TranslationSession.Configuration {
        .init(source: direction.source.language, target: direction.target.language)
    }

    func runWindowPath() { windowConfig = config() ; windowConfig?.invalidate() }

    func runViewless(label: String) async {
        let outcome = await TranslationProbe.translateWithoutView(paragraph, direction)
        append("\(label) \(direction) sem view: \(TranslationProbe.describe(outcome))")
    }

    func runHidden() {
        hiddenStartedAt = .now
        if hiddenConfig == nil { hiddenConfig = config() } else { hiddenConfig?.invalidate() }
    }

    func prepare(_ d: Direction) {
        direction = d
        prepareConfig = .init(source: d.source.language, target: d.target.language)
    }

    /// S2, criterion 6: run `screencapture -i` and record exit code and resulting file.
    /// The image goes to a temporary file and is deleted right away (Must never: no personal capture in the repo).
    func runScreencapture() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("verbula-spike-\(UUID().uuidString).png")
        let start = ContinuousClock.now
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-i", "-x", url.path]
        process.terminationHandler = { p in
            let code = p.terminationStatus
            Task { @MainActor in
                let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
                let size = (attrs?[.size] as? Int) ?? 0
                var dims = ""
                if let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                   let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
                    dims = " \(props[kCGImagePropertyPixelWidth] ?? "?")x\(props[kCGImagePropertyPixelHeight] ?? "?") px"
                }
                let preflight = CGPreflightScreenCaptureAccess()
                self.append("screencapture -i: saída \(code), arquivo \(size > 0 ? "\(size) bytes\(dims)" : "não criado"), Gravação de Tela concedida: \(preflight), \(milliseconds(since: start)) ms")
                try? FileManager.default.removeItem(at: url)
            }
        }
        do { try process.run() } catch { append("screencapture -i: não executou - \(error)") }
    }

    /// (c): fired by the global shortcut, whatever window state.
    func shortcutFired() {
        let windowOpen = NSApp.windows.contains { $0.isVisible && $0.title == "TranslationHost" }
        append("atalho ⌃⌥T disparado - janela aberta: \(windowOpen)")
        Task { await runViewless(label: "(c) atalho →") }
        runHidden()
    }
}

struct HostView: View {
    @Bindable var model: HostModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Direções").font(.headline)
            ForEach(Direction.all, id: \.description) { d in
                HStack {
                    Text(d.description).frame(width: 90, alignment: .leading)
                    Text(model.statuses[d.description] ?? "…").foregroundStyle(.secondary)
                    Spacer()
                    Button("Baixar / preparar") { model.prepare(d) }
                    Button("Usar") { model.direction = d }
                }
            }
            Divider()
            Text("Direção ativa: \(model.direction.description)").font(.headline)
            HStack {
                Button("(a) .translationTask() na janela") { model.runWindowPath() }
                Button("(b) sem view") { Task { await model.runViewless(label: "(b)") } }
                Button("(c) host oculto") { model.runHidden() }
            }
            HStack {
                Button("S2: screencapture -i") { model.runScreencapture() }
                Text("Teste: marcar uma área; apertar Esc; e com a Gravação de Tela negada.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("(c) com a janela fechada: feche esta janela e pressione ⌃⌥T. O resultado aparece aqui ao reabrir pelo menu da barra.")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(model.log.enumerated()), id: \.offset) { _, line in
                        Text(line).textSelection(.enabled).font(.system(.body, design: .monospaced))
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
        .task {
            await model.refreshStatuses()
            HotKey.register { HostModel.shared.shortcutFired() }
            HiddenHost.install()
        }
        .translationTask(model.windowConfig) { session in
            // Swift 6: the action runs on the main actor and TranslationSession is not Sendable;
            // its nonisolated async methods "send" it. See docs/phase-0-api-limits.md.
            nonisolated(unsafe) let session = session
            let outcome = await TranslationProbe.translate(model.paragraph, with: session)
            model.append("(a) \(model.direction) .translationTask: \(TranslationProbe.describe(outcome))")
        }
        .translationTask(model.prepareConfig) { session in
            nonisolated(unsafe) let session = session
            do {
                try await session.prepareTranslation()
                model.append("preparar \(model.direction): ok")
            } catch {
                model.append("preparar \(model.direction): erro - \(error)")
            }
            await model.refreshStatuses()
        }
    }
}

/// A permanent, invisible panel hosting a view with `.translationTask` - the PRD's mitigation
/// ("manter uma view hospedeira permanente").
@MainActor
enum HiddenHost {
    private static var panel: NSPanel?

    static func install() {
        guard panel == nil else { return }
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 1, height: 1),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.alphaValue = 0
        p.ignoresMouseEvents = true
        p.isReleasedWhenClosed = false
        p.contentView = NSHostingView(rootView: HiddenHostView(model: HostModel.shared))
        p.orderFrontRegardless()
        panel = p
    }
}

struct HiddenHostView: View {
    @Bindable var model: HostModel
    var body: some View {
        Color.clear
            .translationTask(model.hiddenConfig) { session in
                nonisolated(unsafe) let session = session
                let outcome = await TranslationProbe.translate(model.paragraph, with: session)
                let windowOpen = NSApp.windows.contains { $0.isVisible && $0.title == "TranslationHost" }
                model.append("(c) host oculto \(model.direction) (janela aberta: \(windowOpen), do gatilho ao fim: \(model.hiddenStartedAt.map { "\(milliseconds(since: $0)) ms" } ?? "?")): \(TranslationProbe.describe(outcome))")
            }
    }
}

/// Global shortcut through Carbon `RegisterEventHotKey`, no dependency.
@MainActor
enum HotKey {
    nonisolated(unsafe) private static var action: (@MainActor () -> Void)?
    private static var ref: EventHotKeyRef?

    static func register(_ handler: @escaping @MainActor () -> Void) {
        guard ref == nil else { return }
        action = handler
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            Task { @MainActor in HotKey.action?() }
            return noErr
        }, 1, &spec, nil, nil)
        let id = EventHotKeyID(signature: OSType(0x5652_424C), id: 1) // "VRBL"
        RegisterEventHotKey(UInt32(kVK_ANSI_T), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &ref)
    }
}
