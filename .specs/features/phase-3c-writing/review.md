verified_sha: cae316291691d86d1bf6c24700ec061d2339bdbd
fix_pass_sha: 9e02ae2beb21aa6efa543ab11043a4737bde44ad

# Review: phase 3c, writing mode (J3, F7)

**Verdict: not ready.** Most of the plan is built as the spec says: the paragraph-by-paragraph diff, the filters, stale results being dropped, the 7b cancel and drop, erase, drafts, tone, "Salvar" and the `writing` origin. Three problems are confirmed by probes:

1. ⌘Z does not undo when keyboard focus is off the editor (Q4, criterion 35).
2. When two paragraphs are identical, "Aplicar" on the second card changes the first paragraph.
3. A correction whose replacement contains a line break adds a paragraph break (Q11).

The captures also differ from the build in 13 places (see the tables).

**How this was checked.** I could not run the app beside "Verbula Dev" without touching its data:

- The Debug build has the bundle id `io.github.gabrielphilipes.verbula.dev`. That is the same UserDefaults domain and the same `~/Library/Application Support/Verbula Dev/Verbula.store` as PID 98220.
- With a bundle id that does not end in `.dev`, the build opens `~/Library/Application Support/Verbula/` instead. That folder exists and holds the Release data.
- Setting `HOME` does not redirect anything. Probe: `FileManager.default.homeDirectoryForCurrentUser` with `HOME=/tmp/v3c-review/fakehome` printed `/Users/gabrielphilipes`.

So I inventoried the captures from the code (`WritingView.swift`, `WritingEditor.swift`, `VocabularyFilterBar.swift`) and the canvas (`.doan/canvases/3-main-window.html`). Behaviour was probed with a throwaway executable in `/tmp/v3c-review/probe`. It depends on `VerbulaKit` by path and uses a stubbed `WritingModel`, with no UserDefaults and no store. I did not run the repository's test suite (no test grading), and nothing in the repository was changed apart from this file.

## Findings

### F1: ⌘Z does not reach the J3 undo stack when focus is on an inspector control (Q4 "o ⌘Z desfaz", criteria 10, 19, 22, 35)

The document's `UndoManager` is reachable only through `NSTextView.undoManager` → `undoManager(for:)`. `MainWindowController` has no `windowWillReturnUndoManager`, so any other first responder resolves to the window's own `UndoManager`. Criterion 35 makes Tab leave the editor for the inspector (`WritingEditor.Coordinator.textView(_:doCommandBy:)`). A keyboard user who tabs to "Aplicar" or "Aplicar todas", presses Space and then ⌘Z gets nothing undone.

**Probe** (`/tmp/v3c-review/probe/Sources/Probe/main.swift`, part P3):

- Setup: an `NSWindow` with an `NSTextView` (`allowsUndo = true`, delegate returning the `WritingDocument.undoManager`) and an `NSButton`. One undo action is registered on the document's manager.
- With the text view as first responder: `firstResponder.undoManager is document's: true`.
- After `makeFirstResponder(button)`: `undoManager is document's: false`. Then `tryToPerform(undo:)` gave `handled=true documentActionUndone=false canUndo(document)=true`. The window's manager took the command and the document's action stayed on its stack.

### F2: identical paragraphs share one correction, and "Aplicar" on the second changes the first (Must never "Sublinhar o lugar errado" and "Mudar o texto sem pedir", criterion 10)

`WritingDocument.results` is keyed by paragraph text. Two equal paragraphs therefore produce two `Correction`s with the same `id`, which also gives SwiftUI `ForEach` a duplicate id. `locate(_:)` always returns the first paragraph with that text.

**Probe** (P1):

- Text `"I am needing it now.\nI am needing it now."`, stub correction `"I need it now."`.
- Two corrections arrived: `BC6EBBA6 {2, 10}` and `BC6EBBA6 {23, 10}`, with the same id.
- `apply` on the one at `{23, 10}` (paragraph 2) returned the text `"I need it now.\nI am needing it now."`. Paragraph 1 changed instead of paragraph 2.

### F3: a correction can add a paragraph break (Q11 "As quebras de linha nunca mudam")

`WritingDiff.changes` takes the replacement as the substring of the corrected text between the changed words. Unlike `rewrite`, `correct`'s output is not cleaned of newlines. If the model puts a line break between two changed words, "Aplicar" inserts it.

**Probe** (P2):

- Paragraph `"Yesterday I go too school."`, stub correction `"Yesterday I went\nto school."`.
- Correction shown: `{12, 6} "go too" -> "went\nto"`.
- After `apply`, the text was `"Yesterday I went\nto school."`, which is 2 paragraphs where there was 1.
- This happens only if the model returns a newline. The `@Generable` asks for one paragraph, but nothing in the code rules it out.

### Capture differences (inventoried from code)

Window 1000×640 in every capture. ✓ means the code matches the capture. **Differs** rows are counted. "Differs (approved)" rows are covered by `## Differences from the source` and not counted.

#### j3-b

| Capture draws | Result | Code shows instead |
| --- | --- | --- |
| Title "Escrever", subtitle "3 sugestões" | ✓ | |
| Toolbar: Formal/Casual segmented, "✦ Mais natural", "Aplicar todas" filled blue | ✓ | |
| Sidebar: EN Inglês do português; Revisão 12, Vocabulário 248, Escrever (pencil, selected); Histórico, Estatísticas | ✓ | |
| Editor 14.5 pt, about 1.8 line height, gap between paragraphs, inset 36/28 | ✓ | 32+5 inset, `lineHeightMultiple` 1.45 |
| Red wavy underline under each correction; red tint on the active one | ✓ | |
| Footer "Correções aparecem sublinhadas…" + badge "gerado no dispositivo" directly below the text, text wrapping, badge on the right | **differs** | Pinned to the bottom of the editor (`.overlay(alignment: .bottomLeading)`), badge right after the text, not right-aligned. With long text it is drawn over the text |
| Inspector 290 pt, header "Correções" 11 pt semibold tertiary | ✓ | |
| Active card: white background, 1.5 pt accent border, "Aplicar" filled + "Ignorar" | ✓ | |
| Card 2: "Aplicar" + "＋ Salvar “by”", no "Ignorar" | **differs** | "Aplicar" + "Ignorar" + "＋ Salvar “by”": every card shows "Ignorar". Three buttons in about 234 pt may also not fit |
| Card 3: "Aplicar" only | **differs** | "Aplicar" + "Ignorar" (+ "Salvar “need”", which is approved) |
| "am needing → need" without "Salvar" | differs (approved) | "Salvar “need”" (AD-140) |
| "didn't received → haven't received" without "Salvar" | differs (approved) | "Salvar “haven't”" (AD-140) |
| Strikethrough red original, green replacement on tints, → arrow, 12.5 semibold | ✓ | |
| Explanation 12 pt secondary with *italic* study words | ✓ | Markdown inline |

#### j3-vazio

| Capture draws | Result | Code shows instead |
| --- | --- | --- |
| No subtitle | ✓ | |
| Placeholder "Escreva em inglês. As correções aparecem enquanto você escreve." tertiary at the caret | ✓ | |
| No footer | ✓ | |
| "Mais natural" and "Aplicar todas" disabled | ✓ | |
| Inspector "As correções aparecem aqui." | ✓ | |

#### j3-carregando

| Capture draws | Result | Code shows instead |
| --- | --- | --- |
| No subtitle, text without underlines | ✓ | |
| "Corrigindo…" with a small spinner, 11.5 secondary | ✓ | Shown after 300 ms |
| "Mais natural" enabled, "Aplicar todas" disabled | ✓ | |
| Footer under the text | **differs** | At the bottom of the editor (as in j3-b) |

#### j3-sem-erros

| Capture draws | Result | Code shows instead |
| --- | --- | --- |
| Subtitle "Nenhuma sugestão" | ✓ | |
| "✓ Nenhuma correção neste texto." with a **green** check | **differs** | `Label(..., systemImage: "checkmark")` with `.foregroundStyle(.secondary)`: the check is grey |
| Footer under the text | **differs** | At the bottom of the editor |

#### j3-falha

| Capture draws | Result | Code shows instead |
| --- | --- | --- |
| Outlined orange warning triangle + "Não foi possível corrigir. Tente de novo." | **differs** | `exclamationmark.triangle.fill` (filled), the app's AD-065 pattern elsewhere, while `#i-warn` in the canvas is an outline |
| "Tentar de novo" bordered button | ✓ | |
| No subtitle, no underlines | ✓ | |

#### j3-outro-idioma

| Capture draws | Result | Code shows instead |
| --- | --- | --- |
| "1 parágrafo não está em inglês e ficou sem correções." above the cards | ✓ (text) / **differs** (icon) | Filled triangle (as j3-falha) |
| pt paragraph left without underline; 3 cards; "3 sugestões" | ✓ | |

#### j3-longo

| Capture draws | Result | Code shows instead |
| --- | --- | --- |
| "1 parágrafo é longo demais para corrigir. Divida-o em partes menores." | ✓ (text) / icon differs, counted with j3-outro-idioma | Filled triangle |
| No footer in the editor | **differs** | Footer + badge shown whenever there is text |
| 3 cards, "3 sugestões" | ✓ | |

#### j3-natural

| Capture draws | Result | Code shows instead |
| --- | --- | --- |
| Toolbar button "◌ Reescrevendo…" looking enabled (black text, white) | **differs** | `.disabled(document.isRewriting …)`: drawn as a disabled button |
| "Aplicar todas" disabled | ✓ | |
| Editor at 50 % opacity, underlines kept | ✓ | |
| No red tint on "didn't received" (no active span) | **differs** | The active correction keeps its red tint |
| First card without the accent border or white background (`fix`, not `fix on`) | **differs** | The active card keeps its border and background at 50 % opacity |
| Cards at 50 % opacity | ✓ | |
| Subtitle "3 sugestões" | ✓ | |

#### j3-natural-falha

| Capture draws | Result | Code shows instead |
| --- | --- | --- |
| "Não foi possível reescrever. Tente de novo." + "Tentar de novo" | ✓ (text) / icon filled, as j3-falha | |
| No subtitle, no cards, no underlines | **differs** | A failed rewrite leaves the corrections, so "3 sugestões", the three cards and the underlines stay under the failure line |

#### j2-filtro

| Capture draws | Result | Code shows instead |
| --- | --- | --- |
| Origem: Digitado, Seleção, Captura, Escrita (after Captura) | ✓ | |
| Classe, Data and Revisão sections unchanged | ✓ | |

## Notes

- **Must never and 7b, checked in code:** results carry paragraph text plus a token, a rewrite carries `requested` and checks `suspended`, and `erase()` cancels everything, clears the stacks and empties the text. No problem found.
- **Request:** "Pode apagar a branch": only `main` and `feat/phase-3c-writing` remain locally, so the previous branch is gone.
- **Criterion 34:** all ten frames have `data-doan-implements` and `badge-approved`, and `doan check` passes. "O canvas SHALL bater com o código" does not hold, because of the differences above.
- **Criterion 16b:** `retryRateLimited` runs only from `WritingView.onReceive(didBecomeActive)`. If the J3 is not on screen when the app becomes active, the limited paragraph stays silent until it is edited.
- **Criterion 1:** the sidebar hides "Escrever" when the model becomes unavailable, but an already selected `.writing` section stays. Only a language change redirects (criterion 2).
- `WritingDocuments.document(studyLanguageID:pair:)` replaces a document whose pair differs without `suspend()`. The orphan's in-flight rewrite could still call `textDidChange` and overwrite that language's draft. This is unlikely, because the native language seems fixed per study language. Not probed.
- Undoing "Aplicar" restores the paragraph text, but its results were dropped. The model is asked again after 1.5 s, and the corrections come back with new ids and newly generated explanations.
- ⌘Z while "Mais natural" runs (editor not editable, focus still in it) may still undo typing. The rewrite is then dropped silently, without the failure line. Not verified.
- `erase()` clears the stack under a live `NSTextView` without `breakUndoCoalescing`, so typing right after an erase may not be undoable. Nothing comes back. Not verified.
- Q8 "writing nos CSVs": only `contexts.csv` has an `origin` column. `VocabularyCSV` and the Anki export have none, which matches criterion 32.
- Failed explanations are never asked again (by design, in the comment).
- The Tab key cannot insert a tab in the editor (criterion 35 choice).
