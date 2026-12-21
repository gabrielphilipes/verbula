verified_sha: ef7ebc39f80b92b2022d4f02886bb92b3587bf2f
fix_pass_sha: 5b72fe988e7858fb2a89bddcfae0b04605b8fd59

# Review - Phase 3b Dados (A6)

**Verdict: not ready - 2 problems confirmed plus the `a6-c` differences.** Erase, compaction, confirmation, file formats and the A6 layout match the spec. Two problems were confirmed: the Anki and CSV exports write the words oldest first, not in the J2 order (criteria 2 and 8), and with 0 words the disabled "Exportar…" buttons look the same as the enabled ones (criterion 7, frame `a6-vazio`). The running `a6-c` alert also differs from its capture in icon, alignment and button layout.

How it was checked: I read the request, every reply in `## Answers`, every criterion and every `## Must never` row against the diff `0dac966..HEAD` plus the uncommitted `plan.md`. I ran probes as throwaway Swift tests in a copy of `VerbulaKit` at `/tmp/v3b-review.jdNc/VerbulaKit/Tests/VerbulaKitTests/ReviewProbeTests.swift`. I built the Debug app into a temporary derived-data folder (since deleted) and ran it against a **throwaway copy of the database**: `CFFIXED_USER_HOME=/tmp/v3b-review.jdNc/home`, and `lsof` confirmed the process opened only the copy. I drove it with Orca (background) and System Events, and took screenshots with `screencapture -l`. The user's store in `~/Library/Application Support/Verbula Dev/` was never opened by my build; its mtimes are unchanged (Dec 19).

## Findings

1. **Anki and CSV exports are not in the J2 order (criteria 2, 8).** `DataSettingsModel.exportAnki`/`exportCSV` pass `vocabulary.words(studyLanguageID:)` straight to `AnkiExport.file`/`VocabularyCSV.file`. That read is documented "in no particular order (`VocabularyList.results` sorts)", and nothing calls `VocabularyList.sorted`.
   - Probe `ReviewProbe.exportOrder`: an on-disk store, with "alpha", "bravo", "charlie" saved on three days in a row (newest = charlie). Output:
     - `PROBE J2 order: ["Charlie", "bravo", "alpha"]`
     - `PROBE words() order: ["alpha", "bravo", "Charlie"]`
     - `PROBE anki lines: ["alpha<br", "bravo<br", "Charlie<"]`
     - `PROBE csv lemmas: ["alpha", "bravo", "Charlie"]`

     Both files come out oldest first, the reverse of the J2.
2. **With 0 words, "Exportar…" of Anki and CSV is disabled but drawn as enabled (criterion 7, frame `a6-vazio`).** `DataRow` sets `Text(button).foregroundStyle(... : .primary)` explicitly, which overrides the disabled dimming. On the throwaway copy after "Apagar tudo", the accessibility tree reports `button (disabled) Exportar para o Anki` / `Exportar CSV`. The pixels match the enabled state, though: the maximum brightness of the label text is 228 (disabled Anki button) against 229 (enabled "Exportação completa" button, and the Anki button before erasing). The canvas frame `a6-vazio` draws them as `btn disabled`.
3. The `differs` rows of the `a6-c` table below (5 rows).

### Capture `a6-a` - A6 at rest (560 x 409 pt, the same size as the capture)

The running app was in the system's dark appearance, on a 1x display, with the window not key (driven in background). The capture is light and 2x. Positions were compared in points.

| Drawn in capture | Running app | Mark |
| --- | --- | --- |
| Window 560 x 409 pt, title "Dados" | 560 x 409 pt, "Dados" | same |
| Toolbar tabs Geral, Idiomas, Atalhos, Revisão, Privacidade, Dados, Sobre with their icons | Same tabs, same icons | same |
| "Dados" tab selected (rounded highlight, icon in accent blue) | Rounded highlight; icon not in accent | not verified: window not key, so no accent is drawn |
| "Sobre" drawn like the other tabs | "Sobre" dimmed / disabled | differs - approved (A7 not built; AD-013; canvas header) - not counted |
| Heading "Exportar vocabulário" at y ~116 | y ~116 | same |
| Box: "Anki" / "Arquivo de texto com tabulações, importável no Anki" / "Exportar…" | Same texts, button at x 438-524 (capture 439-524) | same |
| Divider between Anki and CSV rows | Present | same |
| "CSV" / "Palavras do idioma de estudo ativo" / "Exportar…" | Same | same |
| Heading "Todos os dados" | Same | same |
| Box: "Exportação completa" / "Palavras, contextos, histórico e revisões em CSV" / "Exportar…" | Same | same |
| Box without heading: "Apagar todos os dados" in red / "Remove vocabulário, histórico e revisões deste Mac" in tertiary grey / "Apagar…" in red, button x 447-524 | Same, button x 446-524 | same |
| Row heights (~50 pt) and spacing between sections | Within 1 pt | same |
| Everything fits without scrolling (criterion 26) | Fits, box bottom at ~387 (capture ~388) | same |
| Light appearance | Dark (system setting) | not counted: appearance follows the system |

### Capture `a6-c` - confirmation of "Apagar todos os dados" (window 560 x 409 pt)

| Drawn in capture | Running app | Mark |
| --- | --- | --- |
| Window dimmed behind the alert | Dimmed | same |
| App icon (52 pt) at the top of the alert | No icon | **differs** |
| Title "Apagar todos os dados do Verbula?", bold, centred | Same text, bold, **left-aligned** | **differs** |
| Message "Vocabulário, contextos, histórico e revisões de todos os idiomas serão removidos deste Mac. Não dá para desfazer.", centred | Same text, left-aligned | **differs** (alignment; same row cause as the title) |
| "Antes, você pode fazer a exportação completa." as its own smaller grey paragraph | Same text, same size and colour as the message, after a blank line | **differs** - the canvas note added in this build calls it a "Diferença no código", but the plan's `## Differences from the source` does not approve it |
| Buttons stacked full-width: "Apagar tudo" on top, filled red with white text; "Cancelar" below, neutral | Side by side: "Cancelar" left (grey), "Apagar tudo" right (dark red fill, red text) | **differs** |
| Alert width ~292 pt | ~284 pt | same (within system metrics) |
| Rows of the tab visible beside the alert | Visible | same |

## Notes

- Esc and Return on the alert close it without erasing (throwaway copy: 1 word / 14 history records before and after each). Return triggers "Cancelar" (criteria 18, 25; Must never "Apagar sem confirmar").
- "Apagar tudo" from the GUI on the throwaway copy resulted in 0 words, 0 contexts, 0 history and 1 study language kept. The `-wal` was truncated to 0 bytes, and the old lemma ("postpone") and history text ("Hello world") were not found in the store files. `data.pendingCompaction` was not set, and the user's defaults were not otherwise changed (criteria 19, 20b, 21).
- Probe `eraseLeavesWordText`: after erasing and compacting, a unique key/lemma, a translation and a sentence were not found in `.store`/`-wal`/`-shm` → no leftover. This also covers the `#Unique` key that the shipped test does not search for.
- Probe `appKeepsWorkingAfterErase`: a reviewed word loaded into the main context, then erase + compact. After that, re-saving the same key, answering it and deleting it all work, and the counts are correct (no crash related to #12).
- Save-panel names verified in the running app: `Verbula – Inglês – 2026-12-21.txt`, `… .csv`, `Verbula – exportação 2026-12-21.zip`. Cancel wrote nothing (Documents was checked).
- The export file writes and `FullExport.export` (coordinator → `itemReplacementDirectory` → `replaceItemAt`) were checked by reading the code only. The save panel could not be pointed at the scratch folder without the foreground, so no GUI export was written.
- Criterion 28 (import into Anki desktop, re-import without duplicates) was not verified here; Q14 assigns it to the user.
- Criterion 25: Tab navigation and VoiceOver announcements were not exercised. The accessibility labels are present ("Exportar para o Anki", "Exportar CSV", "Exportação completa", "Apagar todos os dados").
- Criterion 22: the J2 edit is dropped only through `VocabularyView.onChange(of: results.map(\.id))`, so it relies on the view being alive. This was not exercised.
- `CSVWriter.number(Double)` uses `String(Double)`, which writes scientific notation for very small or large values (e.g. `1e-05`). Criterion 11 says "números com ponto decimal"; typical FSRS values are not affected.
- Formula protection covers `= + - @` as specified; a leading tab or CR (also flagged by OWASP) is not prefixed. This is beyond the spec.
- `doan check .doan/canvases/4-settings.html` passes. `a6-a`, `a6-c` and the new frames `a6-falha`, `a6-falha-apagar` and `a6-vazio` carry `data-doan-implements` (criterion 24).
- No network API appears in the diff (grep for URLSession / NWConnection / http).
- `swift test` on the scratch copy: 606 of 608 pass. The 2 failures (`NoNetworkTests`, `GestureOnlyTests`) come from the copy lacking `../Verbula` sources, not from this change.
- The request's "Pode apagar a branch" is done: only `main` and `feat/phase-3b-data` exist locally.
- Environment: a Verbula Dev instance (PID 98220, started Dec 19 from `build/DerivedData`) was already running, contrary to the brief. I left it untouched and ran my build only against the throwaway copy.
- My save-panel use added `NSOSPLastRootDirectory` to the Dev defaults domain. I removed it, and the domain now matches the pre-run export exactly.
