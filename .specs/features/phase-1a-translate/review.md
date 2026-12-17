verified_sha: 060736bf5cc8e3f8d22fca47773bf4bc9c009e29
fix_pass_sha: f70fd276ca90004f5034f2b0b794fe8b39929769

# Review - Phase 1a (feat/phase-1a-translate, ee615ab..060736b + uncommitted plan.md "Review" line)

## Verdict

Mostly built as asked, with one reply clause broken and visual drift on J4 and P1. S1, S2, S3 and S5 are all committed. Every rule criterion has code behind it. `swift test --package-path VerbulaKit` passes (81 tests), the Debug app builds, and `doan check` passes on both edited canvases. The five Must never rows hold on every path I read.

- **The reply clause.** Q7 says "Um registro por texto traduzido". A completed translation that is then typed over is never recorded (probe 1). Criterion 21 chose this ("não por digitação"), so the plan and Q7 disagree, and the user needs to decide.
- **Visual drift.** J4 is where the code differs most from the captures: icon-only toolbar buttons, a grey list column with separators and a sticky header band, the EN badge in accent blue instead of the brand colour, and the missing ⌃⌥C keycap. P1 differs in smaller ways: lighter header and footer labels, tighter line height, and the ⇄, copy and pin glyphs.
- **Not verified.** Criteria 13 and 38 need the running app and were not verified.

How the screens were checked: I did not launch the app, send input or take screen captures. I built a scratch executable outside the repo (`/tmp/verbula-review-scratch/render`) from a copy of `Verbula/` (everything except `VerbulaApp.swift`) and `VerbulaKit/`. I wrapped it in a `.app` that has the built app's `pt-BR.lproj`, so `preferredLocalizations == ["pt-BR"]`, as in the app. It hosts `TranslationPanelView` (800x284) and `MainWindowView` (in an `NSWindow` set up like `MainWindowController`, 1000x640 and 1000x440) off-screen with the aqua appearance, and renders them at 2x with `cacheDisplay`.

State was stubbed: a stub `TranslationProvider` (answers, hangs or throws), `LanguageCapabilities` stubbed to `installed` or `supported`, and an in-memory `HistoryStore` seeded with the capture's 7 rows. P0 was inventoried by dumping the `NSMenu` that `StatusMenu.make` builds.

Off-screen limits: the window is never key, so there is no caret, list selection is grey instead of accent, traffic lights and sidebar icons are grey, and `borderedProminent` is drawn white. `NSVisualEffectView` is not drawn, so the P1 panel background is not comparable. These are marked "n/c" (not comparable), not `differs`.

The `p1-falha.png` capture is corrupt: only the left 103 px of the panel is drawn and the rest is white. Its table compares against the `p1-falha` frame markup in `.doan/canvases/2-panels.html`.

Coordinates below are in points, measured from the top-left of the panel or window.

## Findings

1. **Q7 "Um registro por texto traduzido" is broken for typed-over text.** A translation that completed and was shown is lost when the author types a new text over it without pasting.
   - Probe: `/tmp/verbula-review-scratch/probe` (an executable linking a copy of `VerbulaKit`). `TranslationController` with an echo provider, debounce 20 ms, `HistoryRecorder` on an in-memory store. Input: `textChanged("The rollout was delayed.", pasted: false)`, wait. Then type "We need to figure out why the build keeps failing." character by character (`pasted: false`), wait, then `recordCurrent()` (P1 closes).
   - Returned: after A, `translation = PT(The rollout was delayed.)`. After B, `translation = PT(We need to figure out why the build keeps failing.)`. Records: `["We need to figure out why the build keeps failing."]`. A was never recorded.
   - The plan's criterion 21 approves exactly this ("substituída por texto colado (não por digitação)"). Q7 only excludes "o rascunho intermediário da digitação", and A was a finished translation, not a draft. The user needs to decide which one wins.
2. **J4 toolbar "Copiar" and "Ouvir" are icon-only.** The captures (`j4-b`, `j4-digitado`) draw bordered buttons with icon and text. The code puts `Label`s in a `ToolbarItemGroup`, which macOS draws icon-only (render: `doc.on.doc` and speaker glyphs, no text).
3. **J4 list column background.** The capture is white (#FFFEFF). The app is grey (#F7F7F7) with a white sticky section-header band ("Hoje").
4. **J4 list rows.** The app draws separator lines between rows; the capture has none.
5. **J4 row pitch and section spacing.** Rows are 47 pt in the app vs 43 pt in the capture. Section titles sit at y 110 / 262 / 451 vs 109 / 222 / 378. The last row ends at y 527 vs 446. Everything still fits in the window.
6. **J4 sidebar "EN" badge colour.** The capture uses the brand colour (purple, #6E65DE text on a lavender tint, `var(--brand)`). The app uses `Color.accentColor` (blue, #0086F6).
7. **J4 sidebar has an extra button.** The app shows a sidebar-toggle button next to the traffic lights; the capture has none.
8. **J4 detail "Tradução" wraps early.** In `j4-b` the app wraps after "build" at x 832 although the column runs to x 968; the capture wraps after "continua". This may be an off-screen layout artifact; "Original" in the same column uses the full width.
9. **J4 window is taller.** `setContentSize(1000x640)` with a 32 pt title bar gives a 1000x672 window (rendered 1000x472 for 440); the captures are 1000x640 and 1000x440 overall.
10. **J4 empty state: "Capturar da tela" lost its keycap.** The `j4-vazio` capture and the current canvas frame both draw "⌃⌥ C"; the code shows no keycap. The plan's Differences table does not approve this. The canvas note says "a captura ainda sem atalho", but the frame was not changed, so code and canvas still differ (AGENTS.md rule 2).
11. **J4 empty state: body text wraps to 3 lines instead of 2.** "depois." sits alone on the third line, because the text is wider at the same 360 pt max width.
12. **J4 empty state: "Traduzir…" button is 28.5 pt tall vs 23.5 pt** (`.controlSize(.large)`).
13. **P1 column headers and footer hint labels are lighter.** "INGLÊS", "PORTUGUÊS", "copiar e fechar" and "fechar" are #BCBCBC/#BFBFBF (`.tertiary`); the capture is #9B9B9F.
14. **P1 source text line height.** Line pitch is 23.5 pt in the app vs 25.5 pt in the capture (the comment says 1.6, the code uses `lineHeightMultiple = 1.3`).
15. **P1 target text line height and position.** Pitch is 24 pt vs 25.5 pt, and the first line sits at y 88 vs 92.
16. **P1 ⇄ glyph is mirrored.** The app draws `arrow.left.arrow.right` (top arrow left, slanted); the capture draws ⇄ (top arrow right).
17. **P1 copy glyph.** The app shows `doc.on.doc` (documents with a folded corner) in "Copiar tradução" and the column header; the capture shows two overlapping rounded squares.
18. **P1 pinned glyph.** "Fixado" uses `pin.fill`; the capture uses the outline pin in accent.
19. **P1 skeleton bars are 9 pt lower** (y 94 / 118 / 142 vs 85 / 109 / 133). Widths match.
20. **P1 model-missing notice is shorter.** The box is 79.5 pt tall vs 87.5 pt, and the "Baixar" button is 20 pt vs 23.5 pt tall. The footnote sits at y 175.5 vs 185.5.
21. **P0 "Sair do Verbula" has an icon.** The `NSMenuItem` reports an image (the system supplies one for `terminate:`); the capture has no icon on that row.

## p0-a (P0 menu; NSMenu dump plus code, the status item is not renderable off-screen)

| Thing drawn | Result | Running screen shows |
| --- | --- | --- |
| Menu bar "V" glyph, serif bold | same | `New York` bold 14 pt "V" |
| "12" counter next to V | differs, approved (AD-004) | no counter |
| Traduzir… + translate icon | same | enabled, `translate` symbol |
| Traduzir… shortcut "⌥ Espaço" | differs, approved (AD-005) | ⌃⌥T |
| Capturar da tela + icon + ⌥⇧C | same text, icon, shortcut; enabled differs, approved (AD-004) | disabled |
| separator | same | separator |
| Revisar (12) + icon + ⌘R | differs, approved (AD-004) | "Revisar", no counter, disabled |
| Vocabulário + icon + ⌘2 | enabled differs, approved | disabled |
| Escrever + icon + ⌘3 | enabled differs, approved | disabled |
| Histórico + clock icon + ⌘Y | same | enabled |
| separator | same | separator |
| Idioma de estudo: Inglês + globe + chevron | same | enabled, submenu |
| Submenu ✓ Inglês | same | state on, enabled |
| Submenu Espanhol | differs, approved (AD-010) | absent |
| Submenu separator | same | separator |
| Gerenciar idiomas… | enabled differs, approved (AD-004) | disabled |
| separator | same | separator |
| Ajustes… ⌘, (no icon) | enabled differs, approved (AD-004); no icon same | disabled |
| Sair do Verbula ⌘Q (no icon) | text/shortcut same; icon **differs** | item has an image (system-supplied for `terminate:`) |
| Highlighted row colour, menu material, fonts | same | system `NSMenu` |

## p1-vazio (800x284)

| Thing drawn | Result | Running screen shows |
| --- | --- | --- |
| Segmented "Inglês → Português" selected / "Português → Inglês" | same | same, default study → native selected |
| ⇄ button | **differs** | mirrored `arrow.left.arrow.right` |
| No "detectado" label | same | absent |
| "Fixar" bordered, outline pin, right | same | same |
| Top bar height 41 pt + divider | same | 40.5 pt + divider |
| "INGLÊS" header, grey | **differs** (colour) | #BCBCBC vs #9B9B9F |
| No source speaker icon | same | absent |
| Caret in source field (focus) | n/c | off-screen window not key; code calls `focus()` on open |
| "PORTUGUÊS" header | **differs** (colour) | as above |
| No target copy icon | same | absent |
| Target column lighter than source | same | #F7F7F7 vs #EFEFEF (capture #F9F9FB vs #F5F5F7); material n/c |
| Vertical divider between columns | same | same |
| Footer: "Copiar tradução" disabled, copy icon | text/state same; icon **differs** | `doc.on.doc` glyph |
| Footer: "Ouvir" disabled, speaker icon | same | same |
| Footer: "Esc fechar" only | same; label colour **differs** | #BFBFBF vs #9B9B9F |
| Footer height 40.5 pt | same | 40.5 pt |
| Panel corner radius / shadow / material | n/c | `NSVisualEffectView .popover`, not drawn off-screen |

## p1-b (800x284, pinned, translated)

| Thing drawn | Result | Running screen shows |
| --- | --- | --- |
| Segmented, ⇄ | segmented same; ⇄ **differs** | as p1-vazio |
| "detectado: inglês" small grey | same | #8C8C8C 11.5 pt |
| "Fixado" accent pill, accent text | same size (80x22 vs 79x24) and colours | same |
| Fixado pin glyph (outline) | **differs** | `pin.fill` |
| "INGLÊS" header colour | **differs** | lighter (tertiary) |
| Source speaker icon right of header | same | same position |
| Source text 16 pt, first line y 92 | same position | y 93.5 |
| Source line pitch 25.5 pt | **differs** | 23.5 pt |
| Dotted underlines, "backlog" highlight, "eventually" underline | differs, approved (AD-004, criterion 19) | plain text |
| "PORTUGUÊS" header + copy icon | header colour **differs**; icon **differs** | tertiary; `doc.on.doc` |
| Translation text 16 pt, 4 lines, wraps identical | same wrap | same words per line |
| Translation first line y 92, pitch 25.5 | **differs** | y 88, pitch 24 |
| "Copiar tradução" enabled + icon | state same; icon **differs** | `doc.on.doc` |
| "Ouvir" enabled + speaker | same | same |
| "sublinhado já está no vocabulário" legend | differs, approved (AD-004) | absent |
| "⌘↩ copiar e fechar", "Esc fechar" | same text; label colour **differs** | #BFBFBF vs #9B9B9F |
| Everything fits in 800x284 | same | fits |

## p1-carregando (800x284, >300 ms pending)

| Thing drawn | Result | Running screen shows |
| --- | --- | --- |
| Top bar with "detectado: inglês", "Fixar" | same (⇄ glyph differs as above) | same |
| Source text and speaker icon | same (line pitch differs as p1-b) | same |
| "PORTUGUÊS" header, no copy icon | same (colour differs) | same |
| Three skeleton bars 92/84/58 %, 10 pt tall, rounded, light grey | widths, height and colour same; position **differs** | 9 pt lower (y 94/118/142 vs 85/109/133) |
| "Copiar tradução" disabled | same | disabled |
| "Ouvir" enabled | same | enabled |
| Footer only "Esc fechar" | same | same |

## p1-falha (800x284; capture corrupt, compared with frame markup)

| Thing drawn | Result | Running screen shows |
| --- | --- | --- |
| Top bar with "detectado: inglês", "Fixar" | same | same |
| Source text kept + speaker icon | same | same |
| "PORTUGUÊS" header, empty column, no message | same | same; error goes to `os.Logger` |
| "Copiar tradução" disabled | same | disabled |
| "Ouvir" enabled | same | enabled |
| Footer only "Esc fechar" | same | same |

## p1-modelo (800x284, pair `supported`)

| Thing drawn | Result | Running screen shows |
| --- | --- | --- |
| Top bar with "detectado: inglês", "Fixar" | same | same |
| Source text + speaker icon | same | same |
| "PORTUGUÊS" header, no copy icon | same | same |
| Notice box: orange tint, rounded, top y 79 | same top; tint same hue | top y 79 |
| Notice box height 87.5 pt | **differs** | 79.5 pt |
| Orange ⚠ icon | same | `exclamationmark.triangle`, orange |
| "Os modelos de tradução Inglês ↔ Português ainda não foram baixados neste Mac." two lines | same | same wrap |
| "Baixar" blue prominent button, 23.5 pt tall | colour n/c (off-screen not key); size **differs** | 20 pt tall |
| "O download é feito pelo fluxo do sistema; o texto colado continua no painel." grey, two lines | text and wrap same; position **differs** | y 175.5 vs 185.5 |
| "Copiar tradução" disabled, "Ouvir" enabled | same | same |
| Footer only "Esc fechar" | same | same |

## j4-b (1000x640, first row selected)

| Thing drawn | Result | Running screen shows |
| --- | --- | --- |
| Traffic lights | n/c | grey (inactive off-screen window) |
| No sidebar toggle in title bar | **differs** | sidebar-toggle button next to the lights |
| Sidebar width 200 pt | same | 200 pt |
| Language block "EN / Inglês / do português" + chevron, 44.5 pt tall | layout same | 46 pt tall |
| "EN" badge in brand purple | **differs** | accent blue |
| "Estudo": Revisão 12, Vocabulário 248, Escrever | counters/enabled differ, approved (AD-004) | disabled, no counters |
| Sidebar row pitch 30 pt | same (28 pt) | |
| "Registro": Histórico selected, Estatísticas | same; Estatísticas disabled approved | |
| Sidebar icons in accent | n/c | grey (inactive + disabled) |
| Header "Histórico" bold + "312 traduções" over the list column | same position (x 210 vs 212); count is data | "7 traduções" for 7 seeded rows |
| Header height 52 pt + divider | same | 52.5 pt |
| Copiar / Ouvir toolbar buttons with text | **differs** | icon-only |
| List column 300 pt | same | 301.5 pt |
| Search field "Buscar no histórico", 27.5 pt | same | same |
| List column background white | **differs** | grey #F7F7F7, white sticky header band |
| Section titles "Hoje", "Ontem", "Segunda-feira, 14 dez" | text same; spacing **differs** | y 110 / 262 / 451 vs 109 / 222 / 378 |
| Row: origin icon, source, translation, time right | same content and truncation | same |
| Row pitch 43 pt | **differs** | 47 pt |
| Row separators | **differs** | lines between rows (capture none) |
| Selected row accent fill, white text | n/c | grey (inactive window) |
| Detail tag "Inglês → Português" accent on tint | same | same |
| "Seleção em Safari · Hoje, 10:42" | same | same |
| "Original" label | same | same |
| Original 20 pt with underlines and "keeps" highlight | text same; underlines differ, approved (AD-004) | plain |
| Divider | same | same |
| "Tradução" label + 18 pt secondary text | text same; wrap **differs** (possible off-screen artifact) | wraps after "build" |
| Note "Cada palavra do original é clicável…" | differs, approved (AD-004) | absent |
| Everything fits in the window | same | fits (window 32 pt taller, see Findings) |

## j4-digitado (1000x640, 09:15 typed row selected)

| Thing drawn | Result | Running screen shows |
| --- | --- | --- |
| Same chrome, sidebar, header, list as j4-b | same / differs as j4-b rows | as j4-b |
| Second row selected | same (selection grey n/c) | selected |
| Keyboard icon on typed rows | same | `keyboard` symbol |
| Tag "Português → Inglês" | same | same |
| "Digitado · Hoje, 09:15" | same | same |
| Original "Preciso remarcar a reunião de quinta." 20 pt one line | same | same |
| Tradução "I need to reschedule Thursday's meeting." 18 pt secondary | same | same |
| Copiar / Ouvir with text | **differs** | icon-only |

## j4-vazio (1000x440)

| Thing drawn | Result | Running screen shows |
| --- | --- | --- |
| Sidebar as j4-b, no counters | same (EN badge colour **differs**, toggle **differs** as j4-b) | |
| Header "Histórico / 0 traduções" | same | same |
| No search field and no list | same | same |
| Clock icon ~32 pt grey | same | 30 pt |
| "Nenhuma tradução ainda" semibold | same | same |
| Body text in 2 lines | **differs** | 3 lines ("depois." alone) |
| "Traduzir…" button + keycap | keycap ⌃⌥T differs, approved (AD-005); height **differs** | 28.5 vs 23.5 pt |
| "Traduzir a seleção" + icon + keycap | ⌃⌥S differs, approved (AD-005); disabled approved | same |
| "Capturar da tela" + camera + "⌃⌥ C" keycap | **differs** | no keycap (not approved; canvas frame still draws it) |
| "Atalhos ilustrativos…" orange line | differs, approved (AD-005) | absent |
| Fits in 1000x440 | same | fits (window 32 pt taller) |

## Notes

- Probe 2: a store written by a later schema (`SchemaV2`, plus one field, 3 rows) was opened by `HistoryStoreLocation.makeContainer`. It returned all 3 rows and the file was kept, so no loss on downgrade.
- If the store cannot be opened, `AppShell.makeHistoryContainer` silently falls back to an in-memory store. Every translation in that session is lost at quit, with only a log line.
- `HistoryStore.add` appends the entry to `entries` even when `context.save()` fails, so J4 can show a record that is not on disk.
- Criterion 20: SwiftUI buttons take Tab focus only with the system Keyboard navigation setting on. With the default setting, Tab from the field likely reaches none of the direction, ⇄, Fixar, Copiar or Ouvir controls. Not probed.
- Criteria 13 (focus stays in the previous app) and 38 (open, translate, close three times and swap mid-translation without crashing) need the running app and were not verified.
- If the latest request ever got `CancellationError` while P1 stays open, `finish` returns without clearing `pendingRequest` and the indicator, and the skeleton would stay up. I found no path where that happens.
- The P1 "Baixar" colour and the J4 selected-row and sidebar accent colours could not be compared off-screen.
- Landing door 2 still says "store no local padrão do SwiftData dentro do contêiner do bundle", which contradicts door 5 and the code (explicit URL, no sandbox).
- Door 6 names a build setting `AppSupportFolder = "Verbula Dev"`. The code derives the folder from a `.dev` bundle-id suffix instead (same outcome).
- `TranslationController.copyableTranslation` compares the text exactly, but `completedTranslation` ignores surrounding whitespace. A trailing space disables Copy until it is re-translated, yet the translation still records on close.
- J4 computes `now` at render time, so "Hoje"/"Ontem" do not roll over at midnight while the window stays open.
- `SourceTextField.paragraphStyle`'s comment says "canvas line height (1.6)" but the value is `lineHeightMultiple = 1.3`.
- The `p1-falha.png` capture is corrupt (only the left 103 px of the panel is drawn) and should be re-exported.
- The P0 canvas draws "Capturar da tela ⌥⇧ C" and the J4-vazio frame draws "⌃⌥ C" for the same action, so the canvases disagree with each other.
- J4 "Ouvir" ignores `LanguageCapabilities`, so it shows even with no English voice. Criterion 16 covers only P1.
- Every commit references #3 and follows Conventional Commits. No remote package and no `NSServices` were added (Q2, Q10, Q18).
- `plan.md` has an uncommitted change: the "Review:" line now says "sent at 060736b".
