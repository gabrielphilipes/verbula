import AppKit
import KeyboardShortcuts
import Translate

/// P0: the "V" in the menu bar, without a counter (criterion 23), and the menu of `StatusMenu`.
@MainActor
final class StatusItemController: NSObject {
    /// What P0 offers.
    enum Mode: Equatable {
        /// Criterion 22: the first-run onboarding is not completed.
        case settingUp
        /// Daily use: the study languages and the active one (AD-056, criterion 30).
        case ready(StudyMenu)
    }

    private let onTranslate: () -> Void
    private let onTranslateSelection: () -> Void
    /// P0 "Revisar" (phase 3a criterion 3) and its counter (criterion 19).
    private let onReview: () -> Void
    private let reviewCount: () -> Int
    private let onHistory: () -> Void
    private let onVocabulary: () -> Void
    private let onCapture: () -> Void
    private let onSettings: () -> Void
    private let onContinueSetup: () -> Void
    private let onChooseLanguage: (StudyLanguageEntry.ID) -> Void
    private let onManageLanguages: () -> Void
    private var item: NSStatusItem?
    private var captureItem: NSMenuItem?
    private var mode: Mode = .settingUp
    private var captureAvailable = true
    #if DEBUG
    /// 2a S7 (criterion 38): "Semear vocabulário de exemplo", last block of P0 in the Dev build.
    var onSeedSampleVocabulary: (() -> Void)?
    #endif

    init(
        onTranslate: @escaping () -> Void,
        onTranslateSelection: @escaping () -> Void,
        onReview: @escaping () -> Void,
        reviewCount: @escaping () -> Int,
        onHistory: @escaping () -> Void,
        onVocabulary: @escaping () -> Void,
        onCapture: @escaping () -> Void,
        onSettings: @escaping () -> Void,
        onContinueSetup: @escaping () -> Void,
        onChooseLanguage: @escaping (StudyLanguageEntry.ID) -> Void,
        onManageLanguages: @escaping () -> Void
    ) {
        self.onTranslate = onTranslate
        self.onTranslateSelection = onTranslateSelection
        self.onReview = onReview
        self.reviewCount = reviewCount
        self.onHistory = onHistory
        self.onVocabulary = onVocabulary
        self.onCapture = onCapture
        self.onSettings = onSettings
        self.onContinueSetup = onContinueSetup
        self.onChooseLanguage = onChooseLanguage
        self.onManageLanguages = onManageLanguages
    }

    /// Criterion 27 (F3.5): "Capturar da tela" disappears when the OCR reads no language of the pair.
    func setCaptureAvailable(_ available: Bool) {
        captureAvailable = available
        captureItem?.isHidden = !available
    }

    /// Rebuilds the menu for `mode` (onboarding completed, active language or list changed).
    func setMode(_ mode: Mode) {
        guard mode != self.mode else { return }
        self.mode = mode
        item?.menu = makeMenu()
    }

    func install() {
        guard item == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.attributedTitle = NSAttributedString(string: "V", attributes: [.font: Self.glyphFont])
            button.setAccessibilityLabel("Verbula")
        }
        item.menu = makeMenu()
        self.item = item
    }

    private func makeMenu() -> NSMenu {
        guard case .ready(let study) = mode else {
            captureItem = nil
            return StatusMenu.makeSettingUp(target: self, continueSetup: #selector(continueSetup(_:)))
        }
        let menu = StatusMenu.make(
            study: study,
            target: self,
            translate: #selector(translate(_:)),
            translateSelection: #selector(translateSelection(_:)),
            review: #selector(showReview(_:)),
            reviewCount: reviewCount(),
            history: #selector(showHistory(_:)),
            vocabulary: #selector(showVocabulary(_:)),
            capture: #selector(capture(_:)),
            settings: #selector(showSettings(_:)),
            chooseLanguage: #selector(chooseLanguage(_:)),
            manageLanguages: #selector(manageLanguages(_:))
        )
        // `StatusMenu` already shows the current shortcut (criterion 27); kept to hide it (F3.5).
        captureItem = menu.items.first { $0.action == #selector(capture(_:)) }
        captureItem?.isHidden = !captureAvailable
        // Phase 3a criterion 19: "Revisar (n)" is read again each time the menu opens.
        menu.delegate = self
        #if DEBUG
        menu.addItem(.separator())
        let seed = NSMenuItem(
            title: "Semear vocabulário de exemplo", action: #selector(seedSampleVocabulary(_:)), keyEquivalent: ""
        )
        seed.target = self
        seed.isEnabled = onSeedSampleVocabulary != nil
        menu.addItem(seed)
        #endif
        return menu
    }

    #if DEBUG
    @objc private func seedSampleVocabulary(_ sender: Any?) {
        onSeedSampleVocabulary?()
    }
    #endif

    @objc private func continueSetup(_ sender: Any?) {
        onContinueSetup()
    }

    @objc private func chooseLanguage(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? StudyLanguageEntry.ID else { return }
        onChooseLanguage(id)
    }

    @objc private func manageLanguages(_ sender: Any?) {
        onManageLanguages()
    }

    @objc private func capture(_ sender: Any?) {
        onCapture()
    }

    @objc private func translate(_ sender: Any?) {
        onTranslate()
    }

    @objc private func translateSelection(_ sender: Any?) {
        onTranslateSelection()
    }

    @objc private func showReview(_ sender: Any?) {
        onReview()
    }

    @objc private func showHistory(_ sender: Any?) {
        onHistory()
    }

    @objc private func showVocabulary(_ sender: Any?) {
        onVocabulary()
    }

    @objc private func showSettings(_ sender: Any?) {
        onSettings()
    }

    /// Canvas P0 `.mb-glyph`: serif ("New York"), bold, 14 pt.
    private static var glyphFont: NSFont {
        let base = NSFont.systemFont(ofSize: 14, weight: .bold)
        guard let serif = base.fontDescriptor.withDesign(.serif) else { return base }
        return NSFont(descriptor: serif, size: 14) ?? base
    }
}

extension StatusItemController: NSMenuDelegate {
    /// Phase 3a criterion 19: the "Revisar (n)" counter as it is when the menu opens.
    func menuNeedsUpdate(_ menu: NSMenu) {
        StatusMenu.updateReview(in: menu, count: reviewCount())
    }
}
