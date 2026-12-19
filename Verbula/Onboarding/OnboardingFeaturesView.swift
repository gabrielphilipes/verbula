import Capabilities
import SwiftUI
import Translation

/// O3 · Recursos do par (frame `o3-a`, criteria 13-18): the five features of the active pair with
/// their `PairFeatures` state, "Baixar modelos de tradução" (the system's download flow, F1.3) and
/// the Apple Intelligence note.
struct OnboardingFeaturesView: View {
    let model: OnboardingModel

    /// The direction whose models the system is asked to download. Set by the button; the view's
    /// `.translationTask` runs `prepareTranslation()` with it (AD-009: the session never leaves it).
    @State private var download: TranslationSession.Configuration?
    /// Directions still to download after the current one.
    @State private var pendingDownloads: [TranslationDirection] = []

    var body: some View {
        let pair = model.languages.activePair
        let native = pair.map { LanguageNames.capitalized($0.native) } ?? ""
        let study = pair.map { LanguageNames.capitalized($0.study) } ?? ""
        let features = model.features
        VStack(spacing: 0) {
            OnboardingTitle(String(localized: "O que funciona em \(native) → \(study)"))
                .padding(.top, 4)
                .padding(.bottom, 6)
            if let pair, let features {
                list(pair: pair, features: features)
                // Criterion 16: nothing to download, no download buttons.
                if features.translation == .needsDownload {
                    actions(pair: pair)
                }
                // Criterion 18: only when the Mac (or the macOS) is the reason.
                if features.explanations == .unavailableOnThisMac {
                    Text(String(localized: "Este Mac não tem Apple Intelligence: as explicações geradas e o modo Escrever ficam de fora. Tradução, captura, dicionário e revisão funcionam."))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 400)
                        .padding(.top, 16)
                }
            } else {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 440, height: 232)
            }
        }
        .task(id: pair) { await model.refreshFeatures() }
        .translationTask(download) { session in
            // Criterion 15: the system's download flow; then the state is read again.
            // Swift 6: the session only lives in this closure (AD-009), as in `AppleTranslationProvider.run`.
            nonisolated(unsafe) let session = session
            do {
                try await session.prepareTranslation()
            } catch {
                // Cancelled or failed: stop and show what is installed.
                pendingDownloads = []
            }
            await model.refreshFeatures()
            downloadNext()
        }
    }

    /// `.feats`: 440 pt, one `.feat-row` per feature.
    private func list(pair: LanguagePair, features: PairFeatures) -> some View {
        let study = LanguageNames.lowercased(pair.study)
        return SettingsBox {
            FeatureRow(
                glyph: .translate,
                title: String(localized: "Tradução"),
                caption: String(localized: "Modelos \(LanguageNames.capitalized(pair.native)) ↔ \(LanguageNames.capitalized(pair.study))"),
                state: features.translation
            )
            SettingsRowDivider()
            FeatureRow(
                symbol: "text.viewfinder",
                title: String(localized: "Captura da tela (OCR)"),
                caption: captureCaption(features.captureLanguages),
                state: features.capture
            )
            SettingsRowDivider()
            FeatureRow(
                symbol: "book",
                title: String(localized: "Forma de dicionário"),
                // D4: the canvas example only holds for English.
                caption: pair.study.languageCode == .english
                    ? String(localized: "Agrupa run, ran e running")
                    : String(localized: "Agrupa as formas de uma palavra"),
                state: features.dictionaryForm
            )
            SettingsRowDivider()
            FeatureRow(
                symbol: "sparkles",
                title: String(localized: "Explicações com IA"),
                caption: String(localized: "Requer Apple Intelligence"),
                state: features.explanations
            )
            SettingsRowDivider()
            FeatureRow(
                symbol: "speaker.wave.2",
                title: String(localized: "Pronúncia"),
                // D5: the canvas caption would be false without a voice.
                caption: features.pronunciation == .available
                    ? String(localized: "Vozes em \(study) instaladas")
                    : String(localized: "Nenhuma voz em \(study) instalada"),
                state: features.pronunciation
            )
        }
        .frame(width: 440)
    }

    /// D6: names the languages the OCR reads ("Reconhece texto em inglês e português"); without
    /// any, no caption.
    private func captureCaption(_ languages: [Locale.Language]) -> String? {
        guard !languages.isEmpty else { return nil }
        let names = languages.map(LanguageNames.lowercased).formatted(.list(type: .and).locale(LanguageNames.interfaceLocale))
        return String(localized: "Reconhece texto em \(names)")
    }

    /// `.o3a-actions`: "Baixar modelos de tradução" and "Baixar depois" (criteria 15, 17).
    private func actions(pair: LanguagePair) -> some View {
        HStack(spacing: 10) {
            Button {
                startDownload(pair: pair)
            } label: {
                Label(String(localized: "Baixar modelos de tradução"), systemImage: "arrow.down.circle")
            }
            .buttonStyle(.borderedProminent)
            .disabled(download != nil)
            Button(String(localized: "Baixar depois")) { model.skip() }
                .buttonStyle(.borderless)
                .foregroundStyle(.tint)
        }
        .padding(.top, 14)
    }

    /// Asks for each direction that still needs its models, one after the other.
    private func startDownload(pair: LanguagePair) {
        guard download == nil else { return }
        let capabilities = model.capabilities
        Task {
            var missing: [TranslationDirection] = []
            for direction in [pair.fromStudy, pair.fromNative]
            where await capabilities.translationStatus(for: direction) == .supported {
                missing.append(direction)
            }
            pendingDownloads = missing
            downloadNext()
        }
    }

    private func downloadNext() {
        guard !pendingDownloads.isEmpty else {
            download = nil
            return
        }
        let direction = pendingDownloads.removeFirst()
        download = TranslationSession.Configuration(source: direction.source, target: direction.target)
    }
}

/// `.feat-row`: the accent icon, title and caption, and the state tag.
private struct FeatureRow: View {
    /// An SF Symbol, or the canvas glyph when no symbol matches (`OnboardingGlyph`).
    var symbol: String?
    var glyph: OnboardingGlyph.Symbol?
    let title: String
    let caption: String?
    let state: FeatureState

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let glyph {
                    OnboardingGlyph(symbol: glyph, size: 16)
                } else if let symbol {
                    Image(systemName: symbol).font(.system(size: 14))
                }
            }
            .foregroundStyle(.tint)
            .frame(width: 16, height: 16)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13))
                if let caption {
                    Text(caption)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            FeatureTag(state: state)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .accessibilityElement(children: .combine)
    }
}

/// `.tag` (green, orange or grey): 18 pt high, 11 pt medium.
private struct FeatureTag: View {
    let state: FeatureState

    var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, 6)
            .frame(height: 18)
            .background(background, in: RoundedRectangle(cornerRadius: 4))
    }

    private var label: String {
        switch state {
        case .available: String(localized: "Disponível")
        case .needsDownload: String(localized: "Precisa baixar")
        case .unavailableOnThisMac, .unavailable: String(localized: "Indisponível")
        }
    }

    private var foreground: Color {
        switch state {
        case .available: Color(red: 0x1D / 255, green: 0x7A / 255, blue: 0x34 / 255)
        case .needsDownload: Color(red: 0xC8 / 255, green: 0x64 / 255, blue: 0)
        case .unavailableOnThisMac, .unavailable: .secondary
        }
    }

    private var background: Color {
        switch state {
        case .available: Color.green.opacity(0.14)
        case .needsDownload: Color.orange.opacity(0.14)
        case .unavailableOnThisMac, .unavailable: Color.primary.opacity(0.06)
        }
    }
}
