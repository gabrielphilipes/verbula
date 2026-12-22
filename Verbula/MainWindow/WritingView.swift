import Capabilities
import SwiftUI
import Writing

/// J3 · Escrever (canvas frames `j3-b`, `j3-vazio`, `j3-carregando`, `j3-sem-erros`, `j3-falha`,
/// `j3-outro-idioma`, `j3-longo`, `.doan/canvases/3-main-window.html`; F7): the editor of the active
/// study language and the inspector with its corrections.
struct WritingView: View {
    let document: WritingDocument
    let pair: LanguagePair
    /// Criterion 24: `j3b-tone`, remembered by `WritingDocuments`.
    @Binding var tone: WritingTone
    /// Criteria 29-31: "Salvar “<palavra>”".
    let saver: WritingSaver
    let studyLanguageID: UUID
    /// The keys saved in the active language: a saved word offers no "Salvar" (criterion 29).
    let savedKeys: Set<String>

    /// The card highlighted in the inspector and in the editor: the one under the caret or the
    /// last one clicked; the first one otherwise (`j3b-fix1`).
    @State private var activeID: Correction.ID?
    /// Criterion 14 (common Loading state): "Corrigindo…" only after ~300 ms.
    @State private var showsCorrecting = false

    var body: some View {
        HStack(spacing: 0) {
            editor
            Divider()
            inspector
        }
        .navigationTitle(String(localized: "Escrever"))
        .navigationSubtitle(subtitle)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Picker(String(localized: "Tom"), selection: $tone) {
                    Text("Formal").tag(WritingTone.formal)
                    Text("Casual").tag(WritingTone.casual)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            ToolbarItem(placement: .primaryAction) {
                // `j3b-natural` (criterion 25); `j3n-natural` while it rewrites.
                Button(action: rewrite) {
                    if document.isRewriting {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.mini)
                            Text("Reescrevendo…")
                        }
                    } else {
                        Label(String(localized: "Mais natural"), systemImage: "sparkle")
                            .labelStyle(.titleAndIcon)
                    }
                }
                // `j3n-natural` draws "Reescrevendo…" as a normal button; a click then does nothing.
                .disabled(!document.isRewriting && Paragraphs.split(document.text).allSatisfy(\.isBlank))
            }
            ToolbarItem(placement: .primaryAction) {
                // `j3b-applyall` (criterion 19): disabled without visible corrections.
                Button(String(localized: "Aplicar todas"), action: applyAll)
                    .buttonStyle(.borderedProminent)
                    .disabled(document.corrections.isEmpty || document.isRewriting)
            }
        }
        .task(id: document.summary.isCorrecting) {
            guard document.summary.isCorrecting else {
                showsCorrecting = false
                return
            }
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { showsCorrecting = true }
        }
        // Criterion 16b: a request the system limited in the background is asked again.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            document.retryRateLimited()
        }
    }

    /// Criterion 20: "3 sugestões", "1 sugestão", "Nenhuma sugestão" or nothing.
    private var subtitle: String {
        // `j3-natural-falha`: no subtitle while the failure line shows.
        if document.rewriteFailed { return "" }
        switch SuggestionCount(visible: document.corrections.count, summary: document.summary) {
        case .hidden: return ""
        case .none: return String(localized: "Nenhuma sugestão")
        case .some(let count): return count == 1 ? String(localized: "1 sugestão") : String(localized: "\(count) sugestões")
        }
    }

    private var active: Correction.ID? {
        let corrections = document.corrections
        if let activeID, corrections.contains(where: { $0.id == activeID }) { return activeID }
        return corrections.first?.id
    }

    // MARK: Editor

    private var editor: some View {
        WritingEditor(
            document: document,
            corrections: document.corrections,
            // `j3n-editor`: no active correction while rewriting.
            activeID: document.isRewriting ? nil : active,
            isEditable: !document.isRewriting,
            caretMoved: { location in
                if let under = document.corrections.first(where: { NSLocationInRange(location, $0.range) || NSMaxRange($0.range) == location }) {
                    activeID = under.id
                }
            }
        )
        .overlay(alignment: .topLeading) {
            // `j3v-placeholder` (criterion 3): teaches the next step until something is written.
            if document.text.isEmpty {
                Text("Escreva em \(LanguageNames.lowercased(pair.study)). As correções aparecem enquanto você escreve.")
                    .font(.system(size: 14.5))
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 37)
                    .padding(.top, 24)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        // `j3n-editor`: dimmed while rewriting (criterion 28).
        .opacity(document.isRewriting ? 0.5 : 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
    }

    // MARK: Inspector

    private var inspector: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Correções")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
                statusLines
                ForEach(document.corrections) { correction in
                    CorrectionCard(
                        correction: correction,
                        isActive: !document.isRewriting && correction.id == active,
                        select: { activeID = correction.id },
                        apply: { apply(correction) },
                        ignore: { document.ignore(correction.id) },
                        saveWord: correction.offersSave(savedKeys: savedKeys) ? correction.newWord?.word : nil,
                        saveState: saver.states[correction.id],
                        save: { saver.save(correction, in: document, studyLanguageID: studyLanguageID) }
                    )
                    // `j3n-fix1` (criterion 28).
                    .opacity(document.isRewriting ? 0.5 : 1)
                    .disabled(document.isRewriting)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 290)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    /// The lines above the corrections (`.save-msg`): loading, failure (AD-065), other language,
    /// too long, no corrections, or where the corrections will appear.
    @ViewBuilder
    private var statusLines: some View {
        let summary = document.summary
        if document.rewriteFailed {
            // `j3nf-msg` (criterion 27).
            WritingStatusLine(String(localized: "Não foi possível reescrever. Tente de novo."))
            Button(String(localized: "Tentar de novo"), action: rewrite)
        }
        if showsCorrecting {
            // `j3c-loading` (criterion 14).
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("Corrigindo…")
            }
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
        }
        if summary.failed > 0 {
            // `j3f-msg` (criterion 16).
            WritingStatusLine(String(localized: "Não foi possível corrigir. Tente de novo."))
            Button(String(localized: "Tentar de novo")) { document.retryFailed() }
        }
        if summary.otherLanguage > 0 {
            // `j3o-msg` (criterion 11).
            let language = LanguageNames.lowercased(pair.study)
            WritingStatusLine(summary.otherLanguage == 1
                ? String(localized: "1 parágrafo não está em \(language) e ficou sem correções.")
                : String(localized: "\(summary.otherLanguage) parágrafos não estão em \(language) e ficaram sem correções."))
        }
        if summary.tooLong > 0 {
            // `j3l-msg` (criterion 17).
            WritingStatusLine(summary.tooLong == 1
                ? String(localized: "1 parágrafo é longo demais para corrigir. Divida-o em partes menores.")
                : String(localized: "\(summary.tooLong) parágrafos são longos demais para corrigir. Divida-os em partes menores."))
        }
        if document.corrections.isEmpty, !showsCorrecting, !document.rewriteFailed, summary.failed == 0, summary.otherLanguage == 0, summary.tooLong == 0 {
            if summary.hasCorrected, !summary.isCorrecting {
                // `j3s-ok` (criterion 15).
                Label {
                    Text("Nenhuma correção neste texto.")
                } icon: {
                    // `j3s-ok`: the check in green.
                    Image(systemName: "checkmark").foregroundStyle(Color.green)
                }
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            } else if !summary.isCorrecting {
                // `j3v-quiet`.
                Text("As correções aparecem aqui.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func apply(_ correction: Correction) {
        document.apply(correction.id)
        document.undoManager.setActionName(String(localized: "Aplicar correção"))
    }

    /// Criterion 26: one undo action, named for the Edit menu.
    private func rewrite() {
        guard !document.isRewriting else { return }
        document.rewrite(tone: tone, actionName: String(localized: "Mais natural"))
    }

    private func applyAll() {
        document.applyAll()
        document.undoManager.setActionName(String(localized: "Aplicar todas"))
    }
}

/// `.save-msg` with the warning icon (pattern AD-065).
private struct WritingStatusLine: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Label {
            Text(text)
        } icon: {
            // `.save-msg svg`: the outlined warning in orange.
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(Color.orange)
        }
        .font(.system(size: 11.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// `.fix` of `j3-b`: "original → correção" and its actions; `.fix.on` for the active one.
private struct CorrectionCard: View {
    let correction: Correction
    let isActive: Bool
    let select: () -> Void
    let apply: () -> Void
    let ignore: () -> Void
    /// Criterion 29: the word "Salvar" offers, if any.
    let saveWord: String?
    let saveState: WritingSaver.State?
    let save: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text(correction.original)
                    .strikethrough()
                    .foregroundStyle(Color.red)
                    .padding(.horizontal, 2)
                    .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 3))
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .semibold))
                    .accessibilityHidden(true)
                Text(correction.replacement)
                    .foregroundStyle(Color(red: 0x1D / 255, green: 0x7A / 255, blue: 0x34 / 255))
                    .padding(.horizontal, 2)
                    .background(Color.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 3))
            }
            .font(.system(size: 12.5, weight: .semibold))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "\(correction.original) para \(correction.replacement)"))

            // `.ex` (criterion 13): arrives after the correction; study-language words in italics.
            if let explanation = correction.explanation {
                Text(Self.markdown(explanation))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 6) {
                if isActive {
                    Button(String(localized: "Aplicar"), action: apply)
                        .buttonStyle(.borderedProminent)
                } else {
                    Button(String(localized: "Aplicar"), action: apply)
                }
                // Criterion 18: "Ignorar" on the active card, as `j3b-fix1` (`j3b-fix2`/`fix3` have none).
                if isActive {
                    Button(String(localized: "Ignorar"), action: ignore)
                }
                // `j3b-fix2` (criteria 29-31).
                if let saveWord {
                    Button(action: save) {
                        Label(String(localized: "Salvar “\(saveWord)”"), systemImage: "plus")
                    }
                    .disabled(saveState == .saving)
                    .accessibilityLabel(String(localized: "Salvar \(saveWord) no vocabulário"))
                }
            }
            .padding(.top, 2)
            if saveWord != nil, saveState == .failed {
                WritingStatusLine(String(localized: "Não foi possível salvar. Tente de novo."))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isActive ? Color(nsColor: .textBackgroundColor) : Color(nsColor: .controlBackgroundColor).opacity(0),
            in: RoundedRectangle(cornerRadius: 8)
        )
        .overlay {
            if isActive {
                RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accentColor, lineWidth: 1.5)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .onTapGesture(perform: select)
    }

    private static func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }
}
