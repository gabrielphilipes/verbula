import Capabilities
import Capture
import CoreGraphics
import SwiftUI
import Translate
import Translation

/// What the P4 buttons ask `PanelController` to do.
struct CapturePanelActions {
    let copy: @MainActor () -> Void
    /// "Capturar de novo": close P4 and start another capture (criterion 22).
    let captureAgain: @MainActor () -> Void
    /// The height P4 needs for its content; the panel resizes and keeps its top edge.
    let heightChanged: @MainActor (CGFloat) -> Void
}

/// P4 · Resultado da captura (canvas frames `p4-a`, `p4-reconhecendo`, `p4-sem-texto`, `p4-modelo` and
/// `p4-falha`, `.doan/canvases/2-panels.html`), in the same panel as P1 (criteria 17, 20, 22, 25).
/// The capture on the left, scaled down to fit and never cropped; the recognized text and its
/// translation on the right. Words are plain text, never underlined or clickable, and the line
/// "Clique numa palavra da imagem para abrir o card" is left out until phase 2 (AD-013).
/// The image lives only in `CaptureRecognition` while P4 is open (Q6).
struct CapturePanelView: View {
    let controller: TranslationController
    let provider: AppleTranslationProvider
    let recognition: CaptureRecognition
    let speech: SpeechController
    let actions: CapturePanelActions

    /// Canvas `.panel` width.
    static let width: CGFloat = 840
    /// The image column of the canvas grid (`grid-template-columns: 420px 1fr`), padding 16.
    static let imageColumnWidth: CGFloat = 420
    private static let imagePadding: CGFloat = 16
    /// Tallest middle area before the text column scrolls and the image shrinks further.
    static let maxMiddleHeight: CGFloat = 460
    /// Bar and footer (40 each) and their two hairlines.
    static let chromeHeight: CGFloat = 40 + 1 + 1 + 40

    /// Natural height of the text column, measured inside its scroll view.
    @State private var textColumnHeight: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            HStack(alignment: .top, spacing: 0) {
                if recognition.image != nil {
                    imageColumn
                }
                ScrollView {
                    textColumn
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { textColumnHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .frame(height: middleHeight)
            Divider()
            footer
        }
        .frame(width: Self.width, height: panelHeight)
        .frame(maxHeight: .infinity, alignment: .top)
        // The titled panel uses a full-size content view, as P1.
        .ignoresSafeArea()
        .onChange(of: panelHeight, initial: true) { _, height in actions.heightChanged(height) }
        // AD-009: the session lives only inside this closure; each request re-runs the task.
        .translationTask(provider.configuration) { session in
            await provider.run(with: session)
        }
    }

    // MARK: Size

    private var middleHeight: CGFloat {
        min(max(Self.imageColumnHeight(for: recognition.image), textColumnHeight), Self.maxMiddleHeight)
    }

    private var panelHeight: CGFloat { Self.chromeHeight + middleHeight }

    /// Height of the panel before the text column is measured: the image column alone.
    static func initialHeight(for image: CGImage?) -> CGFloat {
        chromeHeight + min(max(imageColumnHeight(for: image), 120), maxMiddleHeight)
    }

    private static func imageColumnHeight(for image: CGImage?) -> CGFloat {
        guard let image else { return 0 }
        return imageSize(image).height + 2 * imagePadding
    }

    /// The capture at its point size, shrunk (never enlarged) to fit the column without cropping.
    static func imageSize(_ image: CGImage) -> CGSize {
        let scale = imageScale
        let width = CGFloat(image.width) / scale
        let height = CGFloat(image.height) / scale
        guard width > 0, height > 0 else { return .zero }
        let maxWidth = imageColumnWidth - 2 * imagePadding
        let maxHeight = maxMiddleHeight - 2 * imagePadding
        let fit = min(1, maxWidth / width, maxHeight / height)
        return CGSize(width: (width * fit).rounded(), height: (height * fit).rounded())
    }

    /// `screencapture` writes pixels at the screen's backing scale.
    private static var imageScale: CGFloat {
        NSScreen.main?.backingScaleFactor ?? 2
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 8) {
            PanelIcon(symbol: .capture, size: 13)
                .foregroundStyle(.secondary)
            Text("Captura")
                .font(.system(size: 13, weight: .semibold))
                .accessibilityAddTraits(.isHeader)

            // No text yet means no direction: the chips appear with the recognized text.
            if recognizedText != nil {
                HStack(spacing: 8) {
                    languageChip(controller.direction.source)
                    PanelIcon(symbol: .arrow, size: 13)
                    languageChip(controller.direction.target)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(LanguageNames.direction(controller.direction))
            }

            Spacer(minLength: 0)

            Button {
                controller.swapDirection()
            } label: {
                PanelIcon(symbol: .swap)
            }
            .help(String(localized: "Inverter"))
            .accessibilityLabel(String(localized: "Inverter direção"))
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
    }

    /// `.lang-chip`: 20 pt capsule, 11.5 semibold, "EN" / "PT".
    private func languageChip(_ language: Locale.Language) -> some View {
        Text(verbatim: (language.languageCode?.identifier ?? language.minimalIdentifier).uppercased())
            .font(.system(size: 11.5, weight: .semibold))
            .padding(.horizontal, 8)
            .frame(height: 20)
            .background(Color.primary.opacity(0.07), in: Capsule())
    }

    // MARK: Image

    @ViewBuilder
    private var imageColumn: some View {
        if let image = recognition.image {
            let size = Self.imageSize(image)
            Image(decorative: image, scale: Self.imageScale)
                .resizable()
                .interpolation(.high)
                .frame(width: size.width, height: size.height)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .accessibilityElement()
                .accessibilityLabel(String(localized: "Área capturada"))
                .padding(Self.imagePadding)
                .frame(width: Self.imageColumnWidth, alignment: .topLeading)
        }
    }

    // MARK: Text column

    private var recognizedText: String? {
        if case .text(let result) = recognition.phase { return result.text }
        return nil
    }

    @ViewBuilder
    private var textColumn: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch recognition.phase {
            case .idle, .recognizing(showsSkeleton: false):
                // Criterion 20: before 300 ms only the image.
                EmptyView()
            case .recognizing(showsSkeleton: true):
                section(String(localized: "TEXTO RECONHECIDO")) {
                    Skeleton(width: textWidth, label: String(localized: "Reconhecendo o texto"))
                }
                translationSection { EmptyView() }
            case .noText:
                noTextMessage
            case .text(let result):
                section(String(localized: "TEXTO RECONHECIDO")) {
                    Text(result.text)
                        .font(.system(size: 14))
                        .foregroundStyle(Color.primary.opacity(0.72))
                        // Canvas line height 1.5 (21 pt), half of the leading above and below.
                        .lineSpacing(3.8)
                        .padding(.vertical, 1)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !controller.pairUnsupported {
                    // Graceful degradation: no translation for the pair, the section disappears.
                    translationSection { translationContent }
                }
            }
        }
        .padding(EdgeInsets(top: 16, leading: textLeading, bottom: 16, trailing: Self.textTrailing))
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private static let textTrailing: CGFloat = 18
    private var textLeading: CGFloat { recognition.image == nil ? 18 : 4 }

    /// Width of the text column's content (the skeleton bars are fractions of it).
    private var textWidth: CGFloat {
        Self.width - (recognition.image == nil ? 0 : Self.imageColumnWidth) - textLeading - Self.textTrailing
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            columnHeader(title)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "TRADUÇÃO" under a hairline, 12 pt above the header.
    private func translationSection(@ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()
            section(String(localized: "TRADUÇÃO"), content: content)
                .padding(.top, 12)
        }
    }

    @ViewBuilder
    private var translationContent: some View {
        if controller.modelMissing {
            modelMissingNotice
        } else if let translation = controller.translation {
            Text(translation)
                .font(.system(size: 15))
                // Canvas line height 1.55 (23.25 pt), half of the leading above and below.
                .lineSpacing(4.1)
                .padding(.vertical, 2.5)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        } else if controller.showsIndicator {
            Skeleton(width: textWidth, label: String(localized: "Traduzindo"))
        }
        // Failed (`p4-falha`): blank, no message; the error is in the log and ⇄ tries again.
    }

    private func columnHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }

    /// Frame `p4-sem-texto`: the cause and "Capturar de novo" (criterion 22).
    private var noTextMessage: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Nenhum texto encontrado na área marcada.")
                .font(.system(size: 15, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text("Marque uma área com texto mais nítido ou maior.")
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: actions.captureAgain) {
                Label {
                    Text("Capturar de novo")
                } icon: {
                    PanelIcon(symbol: .capture)
                }
                .padding(.vertical, 1.75)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.top, 28)
    }

    /// Frame `p4-modelo`: pending action with the cause and "Baixar", as `p1-modelo`.
    private var modelMissingNotice: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 14))
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Os modelos de tradução \(LanguageNames.capitalized(controller.pair.study)) ↔ \(LanguageNames.capitalized(controller.pair.native)) ainda não foram baixados neste Mac.")
                        .font(.system(size: 12.5))
                        .lineSpacing(3.1)
                        .padding(.vertical, 1.55)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        controller.downloadModels()
                    } label: {
                        Text("Baixar")
                            .padding(.vertical, 1.75)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(controller.isPreparingModels)
                    .accessibilityLabel(String(localized: "Baixar os modelos de tradução"))
                }
            }
            .padding(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))

            Text("O download é feito pelo fluxo do sistema; a captura continua no painel.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineSpacing(2.9)
                .padding(.vertical, 1.45)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 14) {
            Button(action: actions.copy) {
                Label {
                    Text("Copiar")
                } icon: {
                    PanelIcon(symbol: .copy)
                }
            }
            .disabled(!controller.canCopy)
            .accessibilityLabel(String(localized: "Copiar tradução"))

            // "Ouvir" reads the recognized text aloud (frame `p4-modelo`); hidden without a voice.
            if controller.capabilities.hasVoice(for: controller.direction.source) {
                Button {
                    if let request = controller.sourceSpeech {
                        speech.toggle(request, for: .listenButton)
                    }
                } label: {
                    Label(String(localized: "Ouvir"), systemImage: "speaker.wave.2")
                }
                .disabled(recognizedText == nil || controller.sourceSpeech == nil)
                .accessibilityLabel(String(localized: "Ouvir o texto reconhecido"))
            }

            Spacer(minLength: 0)

            if controller.translation != nil {
                ShortcutHint(key: "⌘↩", label: String(localized: "copiar e fechar"))
            }
            ShortcutHint(key: "Esc", label: String(localized: "fechar"))
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
    }
}

/// Three bars at 92 %, 84 % and 58 % of the column width, 14 pt apart (`.skel`, as P1).
private struct Skeleton: View {
    let width: CGFloat
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach([0.92, 0.84, 0.58], id: \.self) { fraction in
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.primary.opacity(0.08))
                    .frame(width: width * fraction, height: 10)
            }
        }
        // Canvas: 10 pt above the first bar, collapsed with the header's 8 pt margin.
        .padding(.top, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement()
        .accessibilityLabel(label)
    }
}

/// `.hint`: a key cap and its label ("⌘↩ copiar e fechar", "Esc fechar").
private struct ShortcutHint: View {
    let key: String
    let label: String

    var body: some View {
        HStack(spacing: 4) {
            Text(verbatim: key)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 4))
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
