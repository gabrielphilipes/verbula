import Capabilities
import SwiftUI
import Translate

/// A2 · Idiomas (canvas frame `a2-a`, `.doan/canvases/4-settings.html`; 1c criteria 37-44): the
/// native language, the study languages of that native with "+", "−" and "Arquivar", the features
/// of the selected pair and the translation models in System Settings. No "Apagar de vez" until
/// phase 2 (AD-053); word counts are 0 until phases 2 and 3 (Q4).
struct LanguagesSettingsView: View {
    let model: LanguagesSettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsForm.blockSpacing) {
            SettingsBox {
                NativeRow(model: model)
            }
            studySection
            featuresSection
            SettingsBox {
                HStack(spacing: 12) {
                    SettingsRowLabel(
                        title: String(localized: "Modelos de tradução"),
                        description: String(localized: "Baixados e gerenciados pelo sistema")
                    )
                    Button(action: model.openSystemSettings) {
                        HStack(spacing: 5) {
                            Text(String(localized: "Abrir Ajustes do Sistema"))
                            Image(systemName: "arrow.up.forward.square")
                                .imageScale(.small)
                        }
                    }
                }
                .settingsRowPadding()
            }
        }
        .padding(SettingsForm.padding)
        .frame(width: SettingsForm.width, alignment: .topLeading)
        .task { await model.loadCatalogIfNeeded() }
        .task(id: model.native) { await model.loadAddOptions() }
        .task(id: FeaturesKey(selection: model.selected?.id, refresh: model.refreshCount)) {
            await model.loadFeatures()
        }
    }

    private struct FeaturesKey: Equatable {
        let selection: StudyLanguageEntry.ID?
        let refresh: Int
    }

    // MARK: Idiomas de estudo

    private var studySection: some View {
        SettingsSection(
            String(localized: "Idiomas de estudo"),
            // The canvas footer also says "Apagar de vez fica no menu do idioma…": phase 2 (AD-053).
            footer: String(localized: "Remover arquiva o idioma: palavras e fila de revisão ficam guardadas.")
        ) {
            VStack(spacing: 0) {
                ForEach(Array(model.list.enumerated()), id: \.element.id) { index, language in
                    if index > 0 { SettingsRowDivider() }
                    StudyLanguageRow(
                        name: LanguageNames.name(tag: language.studyLanguage),
                        isSelected: language.id == model.selected?.id
                    ) {
                        model.select(language.id)
                    }
                }
                SettingsRowDivider()
                listBar
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    /// `.pm`: "+", "−" and "Arquivar" under the list.
    private var listBar: some View {
        HStack(spacing: 0) {
            Menu {
                ForEach(model.languagesToAdd) { entry in
                    Button(entry.name) { model.add(entry) }
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: 26, height: 24)
                    .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .disabled(model.languagesToAdd.isEmpty)
            .accessibilityLabel(String(localized: "Adicionar idioma de estudo"))
            barDivider
            Button(action: model.archiveSelected) {
                Image(systemName: "minus")
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: 26, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!model.canArchive)
            .accessibilityLabel(String(localized: "Arquivar"))
            barDivider
            Button(action: model.archiveSelected) {
                Text(String(localized: "Arquivar"))
                    .font(.system(size: 12))
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!model.canArchive)
            barDivider
            Spacer(minLength: 0)
        }
        .foregroundStyle(.secondary)
        .frame(height: 24)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.6))
    }

    private var barDivider: some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor).opacity(0.5))
            .frame(width: 1, height: 24)
    }

    // MARK: Recursos

    @ViewBuilder private var featuresSection: some View {
        if let selected = model.selected {
            let pair = model.languages.pair(of: selected)
            SettingsSection(
                String(localized: "Recursos: \(LanguageNames.capitalized(pair.native)) → \(LanguageNames.capitalized(pair.study))"),
                footer: String(localized: "Recursos sem suporte não aparecem nas telas de uso; a explicação fica só aqui. Explicações com IA exigem macOS 26 e Apple Intelligence.")
            ) {
                FeatureRow(title: String(localized: "Tradução"), state: model.features?.translation)
                SettingsRowDivider()
                FeatureRow(title: String(localized: "OCR (captura da tela)"), state: model.features?.capture)
                SettingsRowDivider()
                FeatureRow(title: String(localized: "Lematização"), state: model.features?.dictionaryForm)
                SettingsRowDivider()
                FeatureRow(title: String(localized: "Explicações com IA"), state: model.features?.explanations)
                SettingsRowDivider()
                FeatureRow(title: String(localized: "Voz"), state: model.features?.pronunciation)
            }
        }
    }
}

/// "Idioma nativo" with the pop-up of the catalog (criteria 38, 39).
private struct NativeRow: View {
    let model: LanguagesSettingsModel

    var body: some View {
        HStack(spacing: 12) {
            Text(String(localized: "Idioma nativo"))
                .font(.system(size: 13))
                .frame(maxWidth: .infinity, alignment: .leading)
            Picker(String(localized: "Idioma nativo"), selection: binding) {
                ForEach(model.nativeOptions, id: \.tag) { option in
                    Text(option.name)
                        .tag(option.tag)
                        // Criterion 39: the only study language of the list cannot become the native.
                        .disabled(option.tag == model.languages.soleStudyLanguage)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
        }
        .settingsRowPadding()
    }

    private var binding: Binding<String> {
        Binding(
            get: { model.native ?? "" },
            set: { tag in Task { await model.changeNative(to: tag) } }
        )
    }
}

/// `.lang-row`: name and "<n> palavras · <n> para hoje"; the selected row is filled with the accent.
private struct StudyLanguageRow: View {
    let name: String
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.system(size: 13))
                // Phases 2 and 3 count words and reviews (Q4).
                Text(String(localized: "\(0) palavras · \(0) para hoje"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(isSelected ? AnyShapeStyle(Color.white.opacity(0.82)) : AnyShapeStyle(.tertiary))
            }
            .foregroundStyle(isSelected ? AnyShapeStyle(Color.white) : AnyShapeStyle(.primary))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 7)
            .padding(.horizontal, 12)
            .background(isSelected ? Color.accentColor : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// `.form-row` with a `.cap`: the feature and its state.
private struct FeatureRow: View {
    let title: String
    /// `nil` while it is read.
    let state: FeatureState?

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 13))
                .frame(maxWidth: .infinity, alignment: .leading)
            if let state {
                HStack(spacing: 5) {
                    Image(systemName: state.symbol)
                        .font(.system(size: 13))
                    Text(state.label)
                        .font(.system(size: 12))
                }
                .foregroundStyle(state.color)
            } else {
                ProgressView()
                    .controlSize(.mini)
            }
        }
        .frame(minHeight: 22)
        .settingsRowPadding()
        .accessibilityElement(children: .combine)
    }
}

private extension FeatureState {
    var label: String {
        switch self {
        case .available: String(localized: "Disponível")
        case .needsDownload: String(localized: "Precisa baixar")
        case .unavailableOnThisMac: String(localized: "Indisponível neste Mac")
        case .unavailable: String(localized: "Indisponível")
        }
    }

    var symbol: String {
        switch self {
        case .available: "checkmark.circle"
        case .needsDownload: "arrow.down.circle"
        case .unavailableOnThisMac, .unavailable: "minus.circle"
        }
    }

    var color: Color {
        switch self {
        case .available: .green
        case .needsDownload: .orange
        case .unavailableOnThisMac, .unavailable: Color(nsColor: .tertiaryLabelColor)
        }
    }
}
