# AGENTS.md — Verbula

Instructions for AI agents working in this repository. Read this file before changing code or design.

## Design source of truth: Doan canvases

Everything under `.doan/` is the **definitive reference for the app's design**. That includes every canvas in `.doan/canvases/`, any design system in `.doan/ds/`, the documents attached to them, and the shared assets in `.doan/assets/`. They win over the code, over screenshots and over your own judgment whenever they disagree.

Canvases can be added, split or renamed at any time. Do not rely on a fixed list: run `doan ls --json` (or browse `.doan/`) to find the canvas and frame for the screen you are working on. Frames are titled with the screen IDs used in the PRD (I, O, P, J, A).

### Rules

1. **Implement from the canvas.** Before building or changing any UI, open the matching canvas frame and build exactly what it draws: layout, copy, states and variations. If an action's result is not drawn, do not invent UI or copy — leave it out and say so.
2. **Code never drifts silently from the canvas.** Any visual or UX change made directly in code that is not in the canvases (layout, spacing, copy, labels, icons, states, flows, new components or screens) **must be synced back to the canvas in the same task**. A UI change is not done until code and canvas match.
3. **When they conflict, the canvas wins.** If code and canvas differ and the difference is not an intentional, user-approved change, fix the code. If the user approved a change in code, update the canvas to reflect it.
4. **Drawn but not built.** When a canvas shows something that does not exist in code yet, mark it on the canvas as "not in code" (Doan rule B).
5. **Link frames to code.** When a frame is implemented, add `data-doan-implements="<repo-relative path>"` to it so the canvas points to its SwiftUI view.
6. **Use the Doan workflow for every canvas edit.** Load the `doan` skill (or run `doan skill`) and follow its guide: `doan work start/update` before editing, `doan check <paths> --json` must pass after editing, then `doan work done`. Keep canvas, frame and element ids stable.
7. **Ask before redesigning.** Do not create new design variations or change an approved frame on your own initiative; propose it and wait for the user's decision.

## Product summary (from the PRD)

The full product requirements document is [`PRD.md`](PRD.md) (in Portuguese). Read it for requirements, screens, phases, risks and decisions.

Verbula is a native, open-source (GPL-3.0) macOS app in SwiftUI that translates text and turns each translation into study material. The user translates what they are reading (typed, selected or captured from the screen), opens details for any word, saves what they want to learn and reviews it later with spaced repetition. Everything runs on-device with Apple APIs: no API keys, no accounts, no servers. It works with any language pair the system supports.

The core loop is **translate → understand → save → review → write**.

### Product principles

1. **Native first.** Every MVP feature uses Apple frameworks. External dependencies only when the system has no equivalent (global shortcuts).
2. **Private and offline.** No text, capture or saved word leaves the Mac. No account, telemetry or network calls.
3. **Learning is the goal; translation is the entry point.** Every translation screen offers a one-click path to understand and save.
4. **Graceful degradation.** When a feature is unavailable for the language pair or hardware, its section disappears. Never show an error for missing support; explanations live in Settings > Languages (A2).
5. **Stay out of the way.** Lives in the menu bar, opens by shortcut, closes with Esc.

### Requirements and IDs

The PRD defines the functional requirements as blocks **F1–F7** with numbered items (e.g. `F2.4`), and the planned delivery phases. Both change over time, so they are not copied here: check the PRD and the GitHub Issues for the current scope and status.

Reference requirement (`F2.4`) and screen (`P1`) IDs in issues and commits.

### Screens and UI

The canvases hold the current list of screens; do not duplicate it here. Screen IDs use a stable prefix per surface: **I** installation, **O** onboarding, **P** menu bar and floating panels, **J** main window, **A** Settings.

Rules that apply to every screen:

- **Surfaces**: translating happens in floating panels over any app (no window); studying happens in the main window. Permissions are requested on first use of a feature, never during onboarding.
- **Common states**: Empty (teach the next step), Loading (show content as it arrives; indicator only after ~300 ms; AI output streams), Unsupported (hide the section or shortcut), Pending action (one line with the cause and a button that fixes it).
- **Visual identity**: standard macOS look (SF Pro, system materials and accent color); only the icon and one brand color are custom.

### Technical stack

- Swift 6, SwiftUI, SwiftData; macOS 15+. AI features (F4.4, F7) need macOS 26 + Apple Intelligence, checked at runtime.
- APIs: Translation (`TranslationSession`, `LanguageAvailability`), Vision (`RecognizeTextRequest`), `screencapture -i` for area capture, NaturalLanguage (`NLTagger`), Dictionary Services (`DCSCopyTextDefinition`), Foundation Models (`LanguageModelSession`, `@Generable`), AVFoundation (`AVSpeechSynthesizer`).
- Only external dependency planned: `KeyboardShortcuts` (pin exact versions).
- Modules: **Capture**, **Translate**, **Lexicon**, **Study** (FSRS, export), **Writing**, **Capabilities**.
- `LanguageCapabilities` is the single source the UI uses to show or hide features per language pair.
- Translation sits behind a `TranslationProvider` protocol; the MVP has only the Apple implementation.
- Data model: `StudyLanguage`, `WordEntry` (unique per lemma per study language), `Occurrence`, `ReviewState` (FSRS), `TranslationRecord`.

### Non-functional requirements

- No network calls by the app; only system-managed language model downloads.
- Screen Recording and Accessibility permissions are requested only on first use of the feature.
- Panel visible right after the shortcut; paragraph translation and OCR in about one second.
- Full VoiceOver and keyboard navigation; respect system text size and contrast.
- UI in Portuguese and English at launch, using String Catalogs.
- Distributed as a signed, notarized DMG on GitHub Releases (no Mac App Store, no auto-update).
