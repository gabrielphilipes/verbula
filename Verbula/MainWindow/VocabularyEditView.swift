import Lexicon
import Study
import SwiftUI
import Translate

/// J2 · Editar (canvas frame `j2-editar`, `.doan/canvases/3-main-window.html`, 2b criteria 19-28):
/// the fields of the draft (`WordEdit`), the note about the dictionary, the contexts with their trash
/// and "Apagar palavra…". It replaces `VocabularyDetailView` while the word is edited; "Cancelar" and
/// "Salvar" are in `VocabularyView`'s toolbar. Nothing is written until "Salvar"
/// (`Vocabulary.apply`); the review state of the frame is left out until phase 3 (AD-066).
struct VocabularyEditView: View {
    @Binding var edit: WordEdit
    let vocabulary: Vocabulary
    /// The last "Salvar" did not reach the disk (criterion 28).
    let saveFailed: Bool
    /// "Apagar palavra…" (S4): the same confirmation as the toolbar's trash.
    let deleteWord: (() -> Void)?
    /// The lemma field starts focused, as in the frame.
    @FocusState private var lemmaFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            form
            deleteFooter
        }
        .onAppear { lemmaFocused = true }
    }

    private var form: some View {
        ScrollView {
            // `.detail` of the canvas: 26/32 pt padding.
            VStack(alignment: .leading, spacing: 0) {
                if saveFailed {
                    failureLine
                        .padding(.bottom, 14)
                }
                lemmaAndClass
                field(String(localized: "Tradução")) {
                    TextField(String(localized: "Tradução"), text: $edit.translation)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.large)
                        .font(.system(size: 13))
                        .labelsHidden()
                }
                .padding(.top, 14)
                explanation
                    .padding(.top, 14)
                Text(String(localized: "A definição do dicionário vem do sistema e não é editável."))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
                Divider()
                    .padding(.vertical, 12)
                occurrences
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 26)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Fields

    private var failureLine: some View {
        // AD-065, criterion 28: one line with the cause; "Salvar" stays to try again.
        Label(String(localized: "Não foi possível salvar. Tente de novo."), systemImage: "exclamationmark.triangle.fill")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .symbolRenderingMode(.multicolor)
    }

    private var lemmaAndClass: some View {
        HStack(alignment: .top, spacing: 12) {
            field(String(localized: "Palavra (forma de dicionário)")) {
                TextField(String(localized: "Palavra (forma de dicionário)"), text: $edit.lemma)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.large)
                    .font(.system(size: 15, weight: .semibold))
                    .labelsHidden()
                    .focused($lemmaFocused)
            }
            field(String(localized: "Classe")) {
                // Criterion 20: the 2a classes, "phrasal verb", "expressão" and "Sem classe" (AD-094).
                Picker(String(localized: "Classe"), selection: $edit.wordClass) {
                    ForEach(VocabularyClass.all, id: \.self) { wordClass in
                        Text(VocabularyFormatting.name(of: wordClass))
                            .tag(Optional(wordClass))
                    }
                    Divider()
                    Text(String(localized: "Sem classe"))
                        .tag(VocabularyClass?.none)
                }
                .pickerStyle(.menu)
                .controlSize(.large)
                .labelsHidden()
                .fixedSize()
            }
            .frame(width: 150, alignment: .leading)
        }
    }

    private var explanation: some View {
        VStack(alignment: .leading, spacing: 5) {
            // Model text keeps its badge, now editable (2a Must never "Conteúdo gerado sem selo").
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                fieldTitle(String(localized: "Explicação"))
                GeneratedBadge(editable: true)
            }
            TextEditor(text: $edit.explanation)
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 4)
                .padding(.vertical, 6)
                .frame(minHeight: 52)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(nsColor: .separatorColor)))
                .accessibilityLabel(String(localized: "Explicação"))
        }
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            fieldTitle(title)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func fieldTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
    }

    // MARK: Ocorrências

    private var occurrences: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(VocabularyFormatting.occurrences(edit.original.contexts.count))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.tertiary)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(edit.original.contexts.enumerated()), id: \.element.id) { index, context in
                    if index > 0 { Divider() }
                    EditContextRow(
                        context: context,
                        vocabulary: vocabulary,
                        isRemoved: edit.isRemoved(context.id),
                        canToggle: edit.canToggleRemoval(of: context.id),
                        toggle: { edit.toggleRemoval(of: context.id) }
                    )
                }
            }
        }
    }

    // MARK: Apagar palavra…

    private var deleteFooter: some View {
        HStack(alignment: .center, spacing: 10) {
            Button(role: .destructive) {
                deleteWord?()
            } label: {
                Label(String(localized: "Apagar palavra…"), systemImage: "trash")
                    .foregroundStyle(deleteWord == nil ? Color.secondary : Color.red)
            }
            .disabled(deleteWord == nil)
            Text(String(localized: "Remove a palavra, os contextos e a fila de revisão dela, com confirmação."))
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .textBackgroundColor))
    }
}

/// One context of the edit (`.edit-occ`): the sentence with the form marked, date and origin, the
/// thumbnail and the trash. A marked context is struck through until "Salvar" (criterion 25, AD-072).
private struct EditContextRow: View {
    let context: VocabularyContext
    let vocabulary: Vocabulary
    let isRemoved: Bool
    let canToggle: Bool
    let toggle: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(sentence)
                    .font(.system(size: 13))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(VocabularyFormatting.dateAndOrigin(context))
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(isRemoved ? 0.55 : 1)
            .accessibilityElement(children: .combine)
            ContextThumbnail(contextID: context.id, vocabulary: vocabulary)
                .opacity(isRemoved ? 0.55 : 1)
            Button(action: toggle) {
                Image(systemName: isRemoved ? "trash.slash" : "trash")
                    .font(.system(size: 11))
                    .foregroundStyle(canToggle ? Color.red : Color.secondary)
                    .frame(width: 16, height: 16)
            }
            .disabled(!canToggle)
            .help(isRemoved ? String(localized: "Manter contexto") : String(localized: "Remover contexto"))
            .accessibilityLabel(isRemoved ? String(localized: "Manter contexto") : String(localized: "Remover contexto"))
        }
        .padding(.vertical, 10)
    }

    private var sentence: AttributedString {
        var text = VocabularyFormatting.sentence(context, size: 13)
        if isRemoved { text.strikethroughStyle = .single }
        return text
    }
}
