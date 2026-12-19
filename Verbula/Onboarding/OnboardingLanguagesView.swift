import Capabilities
import SwiftUI

/// O2 · Idiomas (frame `o2-a`, criteria 5-9): the native language (the system's by default) and
/// the study language, which lists only the pairs the macOS translation supports. "Continuar" is
/// the container's; it saves the pair (criterion 10).
struct OnboardingLanguagesView: View {
    let model: OnboardingModel

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: "globe")
                .font(.system(size: 26))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            OnboardingTitle(String(localized: "Quais idiomas você usa?"))
                .padding(.top, 14)
                .padding(.bottom, 6)
            OnboardingSubtitle(String(localized: "Você pode adicionar outros idiomas de estudo depois, em Ajustes."))
                .padding(.bottom, 18)
            form
            Text(String(localized: "O idioma nativo começa com o idioma do sistema. A lista de estudo mostra só os pares que a tradução do macOS suporta."))
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(1.5)
                .frame(maxWidth: 400)
                .padding(.top, 14)
        }
    }

    /// `.o2a-form`: 340 pt inside 22 pt of padding, grey, two pop-up rows and the green line of the pair.
    private var form: some View {
        VStack(spacing: 12) {
            row(String(localized: "Idioma nativo")) {
                picker(
                    String(localized: "Idioma nativo"),
                    selection: Binding(get: { model.flow.nativeTag }, set: { model.chooseNative($0) }),
                    entries: model.catalog?.entries ?? []
                )
            }
            row(String(localized: "Idioma de estudo")) {
                picker(
                    String(localized: "Idioma de estudo"),
                    selection: Binding(get: { model.flow.studyTag }, set: { model.chooseStudy($0) }),
                    entries: model.studyOptions
                )
            }
            pairLine
        }
        .frame(width: 340)
        .padding(EdgeInsets(top: 18, leading: 22, bottom: 18, trailing: 22))
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
    }

    private func row(_ title: String, @ViewBuilder control: () -> some View) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13))
            Spacer(minLength: 12)
            control()
        }
    }

    /// A pop-up menu; "Escolha…" while nothing is chosen (criteria 5, 8).
    private func picker(_ label: String, selection: Binding<String?>, entries: [LanguageCatalog.Entry]) -> some View {
        Picker(label, selection: selection) {
            if selection.wrappedValue == nil {
                Text(String(localized: "Escolha…")).tag(String?.none)
            }
            ForEach(entries) { entry in
                Text(entry.name).tag(Optional(entry.tag))
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
    }

    /// `.o2a-pair`: "Português → Inglês · par suportado pela tradução do macOS", hidden until the
    /// study language is chosen (criterion 5).
    private var pairLine: some View {
        let native = model.flow.nativeTag.map { LanguageNames.capitalized(Locale.Language(identifier: $0)) } ?? ""
        let study = model.flow.studyTag.map { LanguageNames.capitalized(Locale.Language(identifier: $0)) } ?? ""
        let visible = model.flow.nativeTag != nil && model.flow.studyTag != nil
        return VStack(alignment: .leading, spacing: 8) {
            Divider()
            // One text, so a long pair wraps instead of being cut.
            Text("\(native)  \(Text(Image(systemName: "arrow.right")).foregroundStyle(Color.secondary))  \(Text(String(localized: "\(study) · par suportado pela tradução do macOS")))")
                .font(.system(size: 11.5))
                .foregroundStyle(.green)
                .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "\(native) para \(study): par suportado pela tradução do macOS"))
        }
        .opacity(visible ? 1 : 0)
        .accessibilityHidden(!visible)
    }
}
