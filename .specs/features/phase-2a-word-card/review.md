verified_sha: 22f38030ed2ff03e3de83735d3b024ed30845d9a
fix_pass_sha: 88ccf3b9a8b6b99646439b33e72e16faafd44d81

# Review - Phase 2a (card da palavra e salvar com contexto)

**Verdict:** the slices S1–S7 are built and the flow of the request works: clickable words in P1, P4 and J4, card P2 with sections and badge, save/group by lemma, phrasal and drag, in-memory and failed-save states, Dev seed. `swift test` passes (358 tests in 53 suites) and the Xcode Debug build succeeds; `doan check` on both canvases passes with no findings. Not done as is: two behavior findings were confirmed by a probe, and five captures have `differs` rows (listed in Findings).

How it was checked
- Read the issue, every `## Answers` reply and criteria 1–44 against the diff `main..HEAD` (57 files).
- Screens rendered off-screen from copies of the view files in a scratch package `/tmp/v2a-review/Render` (NSHostingView in a borderless window at x = -30000 → 2× bitmap), against throwaway SwiftData stores in `/tmp/v2a-review/stores` (one on disk, one in memory) and a fake `TranslationProvider` with fixed translations. Dictionary (DCS), NLTagger, Vision OCR (P4 on a synthetic slide) and the on-device model (Foundation Models) are the real ones. The author's running "Verbula Dev" and its data were not touched.
- Changes in the scratch copy only: `WordCardController.active` made settable, so the highlighted word could be set without an `NSPopover` on screen; one `print` on the "nesta frase" error path.
- Render limits: the process locale is English, so the 1c strings that follow the system language ("English → Portuguese", "18 dec") come out in English. The app shows them in Portuguese. These are not counted. The `NSPopover` chrome (arrow and anchor) cannot be drawn off-screen. The anchor is checked by reading the code (`popover.show(relativeTo: rect, of: view, preferredEdge: .maxY)`).
- Probes are in `/tmp/v2a-review/Probe`. Output is quoted below.

## Findings

### F1 - EXPLICAÇÃO examples come out in Portuguese and often lack the word (criterion 14)
Criterion 14 says "dois ou três exemplos no idioma de estudo", and the `@Guide` asks for examples "written in the study language, never translated, each containing the word". Across 5 generations for "backlog" in "The rollout was delayed because the backlog kept growing faster than we could ship fixes." (pair pt-BR/en, real model, `WordExplainer.explanation`), the examples were Portuguese in 4:
- Render run 1: "- O backlog de bugs está crescendo. - A equipe está trabalhando no backlog de atualizações. - O backlog de pedidos está atrasado."
- Render run 2 (`/tmp/v2a-review/out/p2-a-done.png`): "- As solicitações acumuladas cresceram rapidamente. - O tempo de resposta foi afetado pela quantidade de questões pendentes. - O planejamento atrasou-se pela quantidade de bugs não resolvidos." None of these contains the word.
- Probe rounds 2 and 3: Portuguese again. Round 3 example: "- As tarefas no backlog estão aumentando."
- Probe round 1: English ("- The backlog is getting longer.").

The meaning paragraph also embeds extra Portuguese "Exemplo: '…'" sentences. The badge is present, so the Must never row holds. What is not met is the "exemplos no idioma de estudo" content of criterion 14, and this text is what "Salvar" stores in `WordEntry.explanation`.

### F2 - A failed "Salvar" rolls back the shared main context and drops StudyLanguages' kept changes; later saves are refused
`Vocabulary.save` calls `context.rollback()` on `container.mainContext` (`VerbulaKit/Sources/Study/Vocabulary.swift:193`, also `:215`). `HistoryStore` and `StudyLanguages` use that same context. `StudyLanguages.save()` deliberately keeps a failed change in the context, per its comment: "A failed save is logged and the change stays in the context, so this session keeps working" (`StudyLanguages.swift:~285`). The 2a rollback breaks that rule.
- Probe (`/tmp/v2a-review/Probe`, `@testable import Study`, in-memory container passed as persistent):
  - Setup: "en" is saved. Then "es" is inserted and "en" is archived, both unsaved (a failed StudyLanguages save). A `Vocabulary` save that throws once is run for "reunión" in "La reunión fue cancelada." into the "es" id.
  - Output:
    ```
    before: languages in context = ["en archived=true", "es archived=false"]
    save 1 threw: … Code=640 "…there isn’t enough space."
    after failed save: languages in context = ["en archived=false"]
    save 2 (disk ok now) threw: unknownStudyLanguage
    ```
- Result: the new language row and the archive mark are gone from the context, while `StudyLanguages.entries` and `active` still list them. Every "Salvar" in that active language is then refused (`unknownStudyLanguage`) for the rest of the session. It only happens after a StudyLanguages save failed first (for example, a full disk). The same rollback would also discard any other pending change on the shared context.

### Differs rows (tables below)
- **p1-b:**
  - dotted underline position and pattern;
  - the saved purple underline stops at a descender ("eventually" is underlined only under "eventual").
- **p2-a:**
  - example bullets are small and grey instead of black;
  - "Salvar" is drawn white and bordered, not the blue filled button.
- **p2-salva:** example bullet, as in p2-a.
- **p4-a:**
  - on the image, function words ("the", "but", "when", "are") are underlined;
  - underlines on the image include trailing punctuation ("path,", "shared.");
  - in the recognized text every word is dotted, while the capture (and the canvas `p4a-ocr`) dots only the open word.

## Capture inventories

Renders are in `/tmp/v2a-review/out/`: `p1-b.png`, `p1-translating.png`, `p2-a-t0.5.png`, `p2-a-stream-12.png`, `p2-a-done.png`, `p2-salva.png`, `p2-phrasal.png`, `p2-inmemory.png`, `p4-a.png`, `j4-detail.png`, `j4-detail-saved.png`.

### p1-b (800 × 284 pt; pinned, "backlog" card open, "eventually" saved)
| Drawn in capture | Result | Running screen |
| --- | --- | --- |
| Segmented "Inglês → Português / Português → Inglês", swap button, "detectado: inglês" | same | same (English names only from the render locale) |
| "Fixado" pin, accent tint | same | same |
| "INGLÊS" + speaker icon, "PORTUGUÊS" + copy icon | same | same |
| Source 16 pt, 3 lines with the same wraps | same | same wraps |
| Dotted underline only on some words (delayed, ship, scoped) | same (approved) | every word dotted. Criterion 1 says "cada palavra" |
| Dotted underline: fine grey dots below the descenders, unbroken | differs | AppKit `patternDot` at the normal underline offset, broken at descenders (p, g, y) |
| Active "backlog": blue text, light blue fill, blue dots | same | same |
| Saved "eventually": solid purple ~1.5 pt under the whole word | differs | thick purple underline that stops before the "y" descender, so "eventual" is underlined and "ly" is not |
| Translation column 16 pt, 4 lines, plain | same | same |
| "Copiar tradução", "Ouvir tradução" | same | same |
| Legend "sublinhado já está no vocabulário", purple underline under "sublinhado" | same | same. Disappears when the text has no saved word, and during translation (`p1-translating.png`) |
| "⌘↩ copiar e fechar", "Esc fechar" | same | same |
| Everything fits in 800 × 284 | same | same |

### p2-a (card 340 pt wide; new word, explanation streaming)
| Drawn in capture | Result | Running screen |
| --- | --- | --- |
| Popover arrow anchored under the highlighted word | not renderable | system `NSPopover` anchored on the word rect (code) |
| Title "backlog", serif semibold ~26 pt | same | same |
| "substantivo", italic grey, beside the title | same | same |
| "acúmulo de pendências · nesta frase" on one line | same (approved, AD-058) | "acúmulo de pendências" alone. The "nesta frase: …" line with badge comes later, see note N1 |
| "Ouvir" (speaker) and "Lento" (turtle) bordered buttons | same | same (SF `tortoise`) |
| Dividers between sections | same | same |
| "DICIONÁRIO" 11 pt semibold grey | same | same |
| Definition "An accumulation of uncompleted work…" | same (approved) | "an accumulation of something, especially uncompleted work or matters that need to be dealt with", as criterion 13 gives it |
| "EXPLICAÇÃO" + purple "gerado no dispositivo" badge on tint | same | same |
| Paragraph 12.5 pt with line spacing | same | same |
| Examples: black "•" bullets, italic grey English text | differs | small grey bullets; text in Portuguese (F1) |
| Brand caret at the end of the streaming text | same | same |
| Two skeleton lines (long, short) while streaming | same | same, after 300 ms (`p2-a-t0.5.png`) |
| Footer "Exemplo ilustrativo de saída do modelo" | same (approved) | absent (criterion 18) |
| "+ Salvar" blue filled button, right | differs | white bordered button with "+" (off-screen inactive window; see N2) |
| Card height fits its content | same | grows with the stream (299 → 517 pt) |

### p2-salva (saved word, 2 contexts)
| Drawn in capture | Result | Running screen |
| --- | --- | --- |
| "eventually" + "advérbio" | same | same |
| "no fim, por fim · nesta frase" | same (approved, AD-058) | "no fim, por fim", then "nesta frase: finalmente" with badge |
| Ouvir / Lento | same | same |
| DICIONÁRIO "In the end, especially after a long delay or series of problems." | same | same (saved definition) |
| EXPLICAÇÃO + badge, false-cognate paragraph | same | same (saved text, not generated again) |
| One example, black bullet, italic | differs | grey small bullet |
| "✓ No vocabulário desde 9 dez · 2 contextos", green check | same | same pattern ("18 dec" only because of the render locale) |
| "✓ Salva · adicionar este contexto" green on green tint, right | same | same |
| Width 340 pt, everything fits | same | same |

### p4-a (840 pt wide; "caveats" open)
| Drawn in capture | Result | Running screen |
| --- | --- | --- |
| "Captura" icon, "EN → PT" capsules, swap button | same | same |
| Capture image with rounded corners, left column | same | same |
| Light-blue underline under content words only | differs | every word underlined, including "the", "but", "when", "are" |
| Underline ends at the word | differs | Vision boxes include punctuation, so "path," and "shared." are underlined with the comma and period |
| "caveats" on the image: blue fill + 2 pt ring | same | same |
| "Clique numa palavra da imagem para abrir o card" with image icon, tertiary, under the image | same | same |
| "TEXTO RECONHECIDO" 14 pt `--label-2` | same | same |
| Recognized text: no dots except "caveats" | differs | every word dotted |
| "caveats" in the text: blue, light fill, blue dots | same | same |
| Divider, "TRADUÇÃO", translation 4 lines | same | same |
| Footer "Copiar", "Ouvir", "⌘↩ copiar e fechar", "Esc fechar" | same | same |
| Panel fits its content | same | 338 pt for this synthetic capture (the OCR text keeps the title on its own line; data, not layout) |

### j4-digitado (detail column 500 × 588 pt of the 1000 × 640 window)
| Drawn in capture | Result | Running screen |
| --- | --- | --- |
| Sidebar and list column | not rendered | unchanged by 2a (only `words.close()` hooks added in `HistoryView`) |
| Tag "Português → Inglês" on blue tint, "Digitado · Hoje, 09:15" | same | same |
| "Original" + Copiar / Ouvir | same | same |
| Original 20 pt plain (native language) | same | same, no marks |
| Divider, "Tradução" + Copiar / Ouvir | same | same |
| Translation 18 pt grey, plain text | same (approved, AD-064) | dotted under each word. Purple under "meeting" once saved (`j4-detail-saved.png`) |

## Notes
- N1: Foundation Models handles one request at a time: in a probe run with timestamps, the explanation ran 3.0–6.2 s and the "nesta frase" line arrived only at 6.7 s. So the line under the translation shows up after the whole explanation; in the p2-a render it was still absent when the explanation finished.
- N2: `.borderedProminent` "Salvar" was drawn white in an inactive off-screen window. The card's popover belongs to a non-activating panel of an inactive app, so the running app probably looks the same. Not confirmed on screen.
- N3: The "nesta frase" line for "eventually" once gave "eventualmente" (the false cognate). This is model quality; Q2 accepted it with the badge.
- N4: Manual direction lets native text count as study text. With "Inglês → Português" chosen on Portuguese text, the source words become clickable and save into the English study language. The plan treats the direction as the text's language; not probed.
- N5: In P1's editable source field, a plain click on a word opens the card instead of placing the caret (once a translation is complete).
- N6: Q13 says "traduz essa frase sozinha … ao salvar". The sentence is translated when the card opens, not on Save, so it is one extra translation per opening; behavior is otherwise equal.
- N7: When the OCR text has no period between the title line and the body, the saved `sentence` from P4 can include the title (one NLTokenizer sentence).
- N8: A failed save with a P4 image may leave the `.externalStorage` file that SwiftData wrote before the failure. Not probed.
- N9: Criterion 42 (Tab through Ouvir, Lento, "Ver só", Salvar) was not checked on screen. The word accessibility elements with "Abrir card" exist in `WordTextView` and `CaptureWordsView`.
- N10: The "Ver só “give”" link, the phrasal dictionary sense ("cease making an effort; resign oneself to failure") and the in-memory line "O vocabulário não está sendo salvo neste Mac." with "Salvar" disabled render as specified (`p2-phrasal.png`, `p2-inmemory.png`).
- N11: The Release-build exclusion (criterion 39) was checked by reading the code only: `SampleVocabulary` and the menu item are under `#if DEBUG`. No Release build was run.
