verified_sha: dd095908e75ccebe0f944290480687de82e4a430
fix_pass_sha: 6e882fca7eb2639cc800046a90fce21353a6092a

# Review: Phase 1c onboarding and study languages

**Verdict: not ready.** Two problems were confirmed by a probe:

- **F1** breaks a `## Must never` row ("Permissão no onboarding") and criterion 22.
- **F2** stores a study language the author did not choose.

The screens match their captures except for 21 small visual `differs` rows, listed below. `swift test` passed (271 tests in 38 suites). The Xcode Debug build succeeded (`** BUILD SUCCEEDED **`). `doan check` passed on the three edited canvases (`errors: 0, warnings: 0`).

## How it was checked

- I read the request (issue #7), every reply under `## Answers`, the criteria and every `## Must never` row against the code after a84abdc. Nothing was uncommitted.
- **Screens.** I did not launch the app, because the author's "Verbula Dev" is running. I rendered the screens off-screen instead. The scratch SwiftPM package `/tmp/v1c-review/Render` holds copies of every `Verbula/*.swift` file except `VerbulaApp.swift`, plus a `main.swift` that drives them:
  - The package links the repository's `VerbulaKit` and the `KeyboardShortcuts` 3.1.0 checkout.
  - It uses in-memory SwiftData (`HistoryStoreLocation.makeInMemoryContainer`), an in-memory `UserDefaults` subclass and a fake `LoginItemService`.
  - The language catalog is the real `LanguageAvailability().supportedLanguages` of this Mac.
  - The only edits to the copies are two `scratchWindow` helpers, which build the window without showing it, and the interface locale pinned to `pt-BR`. The app bundle has only `pt-BR.lproj`.
- **Stubbed states.** I stubbed some answers to reach the captured states:
  - **O3:** `LanguageCapabilities` answers en→pt `supported`, pt→en `installed`, with voices `en-US` and `pt-BR`. `languageModelOnThisMac` is `false`. OCR and lemma use the real sources.
  - **A2:** every direction is `installed`, there are no voices and the model is not on this Mac.
  - **A1:** the login item status is `.enabled`.
- **Rendering limit.** The windows render while not key. The traffic lights, the `.borderedProminent` buttons, the switch fill and the pop-up chevrons are therefore drawn grey or white instead of blue. The code uses `.borderedProminent`, `.switch` and `.menu`. These are rendering artifacts and are not counted.
- **P0.** I could not draw P0 (`NSMenu`) off-screen. Its rows come from a dump of the `NSMenu` that `StatusMenu.make` built: title, enabled, state, image and key.
- **Positions.** The captures have an 80 px outer margin at 2×. Positions were compared after removing it.

## Findings

### F1 — A minimized first-run onboarding lets shortcuts and Services through (Must never "Permissão no onboarding", criterion 22)

**Cause.** `OnboardingWindowController.isFirstRunOpen` and `currentStep` test `window?.isVisible` (`Verbula/Onboarding/OnboardingWindowController.swift:42,47`). The window is created `.miniaturizable` (`:123`), and a minimized window is not visible. While the first-run onboarding is minimized:

- `shortcutState` is `.closed`.
- `OnboardingShortcutRule.decide` returns `.passThrough` for every shortcut and for Services.

**Consequences.** The following happen before the onboarding is completed:

- ⌃⌥S reaches `Triggers.translateSelection` → `gate.decide(.accessibility)` → `prompts.show(.accessibility…)`, which is the P5 Accessibility request (`Verbula/Triggers/Triggers.swift:134-141`).
- ⌃⌥C reaches the Screen Recording request (`:162-166`). It is registered once O2 chose a pair.
- ⌃⌥T opens P1. Before O2, P1 uses the placeholder pair (system language → system language).
- Services translates the selection.

**Probe.** `/tmp/v1c-review/Render/.build/debug/Render /tmp/v1c-review/out minimize`. It does the following:

- Builds the copied `OnboardingWindowController` in `.firstRun` mode.
- Places the window off-screen and orders it in.
- Calls `miniaturize(nil)`.
- Asks the rule before and after.

Output:

```
open:      isVisible=true isFirstRunOpen=true state=open(firstRun: true, onShortcuts: false) ⌃⌥S→bringForward Services→bringForward
minimized: isMiniaturized=true isVisible=false isFirstRunOpen=false state=closed ⌃⌥S→passThrough Services→passThrough
```

### F2 — First-run O2: "Continuar", "Voltar", another study language, "Continuar" keeps both languages

**Cause.** `OnboardingModel.next()` saves the pair on every O2 "Continuar" (`languages.choose`). "Voltar" undoes nothing.

**Effect.** Suppose the author picks Espanhol, continues, goes back and picks Inglês. Both rows end up not archived, so both Espanhol and Inglês appear in P0, A2 and the window menu. The author chose one pair; S1 says "O1 and O2 pick the pair".

**Probe.** `… Render /tmp/v1c-review/out backforth`. It uses the copied `OnboardingModel` and `StudyLanguages` on an in-memory store, and every direction is `installed`. Steps: native pt-BR, study es, `next()`, `back()`, study en, `next()`.

Output:

```
after O2 es: step=features rows=["pt-BR/es archived=false"] active=es
after Voltar, O2 en: step=features rows=["pt-BR/es archived=false", "pt-BR/en archived=false"] active=en
P0/A2 list for pt-BR: ["es", "en"]
```

### `differs` rows (details in the tables below)

1. **O1:** the first tile's icon is the SF Symbol `translate` (two speech bubbles), not 文A.
2. **O1:** "as palavras que quer aprender" wraps as "as palavras que / quer aprender". The capture wraps "…que quer / aprender".
3. **O2:** the native pop-up is 160 pt wide. The capture is about 146 pt, hugging the text.
4. **O2:** the study pop-up is 160 pt wide, sized to the longest entry in the menu. The capture is about 73 pt, hugging "Inglês".
5. **O2:** the → in the pair line is light green (`.tertiary` of the green text). The capture has a grey arrow.
6. **O3:** the Tradução row icon is the `translate` bubbles, not 文A.
7. **O3:** the Apple Intelligence note wraps in 2 lines (about 404 pt wide). The capture uses 3 lines (about 385 pt).
8. **O4:** the header icon is SF `keyboard` with a full key grid. The capture is an outline with two key rows.
9. **O5:** the menu bar mock's Verbula item uses the `translate` bubbles, not 文A.
10. **O5:** the mock's date has two spaces ("Ter 16 dez  9:41"). The capture has one.
11. **O5:** the "Abrir ao iniciar a sessão" switch is about 26×14 pt (`.controlSize(.mini)`). The capture is about 32×18 pt.
12. **A1:** the toolbar items are packed (about 382 pt across seven tabs). The capture spreads them over about 486 pt.
13. **A1:** the switches are about 26×14 pt. The capture is about 32×18 pt.
14. **A1:** "Horário" is a small borderless field about 40 pt wide. The capture draws an 80 pt bordered box with the time centred.
15. **A1:** the window is 454 pt tall. The capture is about 462 pt.
16. **A2:** the toolbar items are packed, as in A1.
17. **A2:** the study language names ("Inglês", "Espanhol") are medium weight. The capture uses regular weight.
18. **A2:** the "Recursos" rows are about 35 pt tall. The capture's are about 41 pt.
19. **A2:** the window is 654 pt tall. The capture is about 710 pt. This follows from row 18, and everything fits.
20. **A2:** the native pop-up's chevron is plain. The capture's is a blue filled chevron (partly the inactive render).
21. **P0:** the visual layout was not compared because the menu cannot be drawn off-screen. Only its items were inventoried.

## Capture inventories

### O1 — `captures/o1-a.png` vs render `o1.png` (620×460)

| Drawn | Mark | Running screen |
| --- | --- | --- |
| Window 620×460, traffic lights, no title | same | 620×460. The lights are grey because the window is not key in the render. |
| App icon 96 pt, violet gradient, serif white "V", shadow | same | |
| "Boas-vindas ao Verbula", 22 pt bold, centred | same | |
| "Cada tradução vira material de estudo.", secondary | same | |
| Tile 1: tinted 40 pt square, 文A icon | differs | SF `translate` draws two speech bubbles |
| Tile 2: bookmark | same | |
| Tile 3: circular arrows | same | |
| "Traduza" / "o que você está lendo" | same | |
| "Guarde" / "as palavras que quer aprender" (wraps after "quer") | differs | wraps after "que" |
| "Revise" / "no momento certo" | same | |
| Lock + "Tudo roda no seu Mac, sem conta." | same | |
| "Voltar" disabled | same | |
| 6 step dots, the first dark | approved (AD-012) | 5 dots, the first dark |
| "Continuar" blue prominent | same | `.borderedProminent`; grey in the inactive render |
| Vertical spacing (icon → title → tiles → privacy line) | same | within ~5 pt |
| Everything fits | same | |

### O2 — `captures/o2-a.png` vs render `o2.png` (native pt-BR, study en)

| Drawn | Mark | Running screen |
| --- | --- | --- |
| Blue globe icon | same | |
| "Quais idiomas você usa?" | same | |
| "Você pode adicionar outros idiomas de estudo depois, em Ajustes." | same | |
| Grey rounded form, 340 pt inner width | same | |
| "Idioma nativo" + pop-up "Português (Brasil)" hugging the text (about 146 pt) | differs | 160 pt pop-up |
| "Idioma de estudo" + pop-up "Inglês" hugging the text (about 73 pt) | differs | 160 pt pop-up, sized to the longest entry |
| Blue chevrons in the pop-ups | same | the inactive render draws them plain |
| Divider over the pair line | same | |
| Green "Português → Inglês · par suportado pela tradução do macOS" | same | |
| Grey arrow in the pair line | differs | light green |
| Footnote "O idioma nativo começa com o idioma do sistema. A lista de estudo mostra só os pares que a tradução do macOS suporta." (2 lines) | same | |
| "Voltar" enabled | same | |
| 6 dots, the second dark | approved (AD-012) | 5 dots, the second dark |
| "Continuar" prominent | same | |
| Everything fits | same | |

### O3 — `captures/o3-a.png` vs render `o3.png` (stubbed: models to download, no AI)

| Drawn | Mark | Running screen |
| --- | --- | --- |
| "O que funciona em Português → Inglês" | same | |
| 440 pt bordered list of 5 rows, about 46 pt each | same | about 47 pt |
| Tradução icon 文A | differs | `translate` bubbles |
| "Tradução" / "Modelos Português ↔ Inglês" / orange "Precisa baixar" | same | |
| OCR viewfinder icon / "Captura da tela (OCR)" / green "Disponível" | same | |
| OCR caption "Reconhece texto em inglês" | approved (D6) | "Reconhece texto em inglês e português" |
| Book icon / "Forma de dicionário" / "Agrupa run, ran e running" / "Disponível" | same | |
| Sparkles / "Explicações com IA" / "Requer Apple Intelligence" / grey "Indisponível" | same | |
| Speaker / "Pronúncia" / "Vozes em inglês instaladas" / "Disponível" | same | |
| "Baixar modelos de tradução" (prominent, arrow.down.circle) + blue "Baixar depois" | same | grey prominent in the inactive render |
| Apple Intelligence note, 3 lines, tertiary, centred | differs | the same text in 2 lines |
| "Voltar", blue "Pular", "Continuar" | same | |
| Everything fits | same | |

### O4 — `captures/o4-a.png` vs render `o4.png` (after ⌃⌥T was tried)

| Drawn | Mark | Running screen |
| --- | --- | --- |
| Keyboard icon (outline, two key rows) | differs | SF `keyboard` with a full key grid |
| "Atalhos" | same | |
| "Use o Verbula sobre qualquer app. Clique em um atalho para trocá-lo." | same | |
| 400 pt box: "Abrir o painel de tradução", "Traduzir a seleção", "Capturar da tela" | same | |
| Shortcut fields "^⌥ T"/"^⌥ S"/"^⌥ C", left-aligned, no clear button | approved (AD-048, criterion 19) | `KeyboardShortcuts.Recorder`: centred "⌃⌥T" with × in a circle |
| "Experimente agora: pressione um atalho" box, tertiary | same | |
| Green check + "^⌥ T funcionou: o painel abriu" | same | "⌃⌥ T funcionou: o painel abriu" |
| 6 dots, the fourth dark | approved (AD-012) | 5 dots |
| "Voltar", "Pular", "Continuar" | same | |
| Everything fits | same | |

### O5 — `captures/o5-a.png` vs render `o5.png` (first run, release default)

| Drawn | Mark | Running screen |
| --- | --- | --- |
| "O Verbula fica na barra de menus" | same | |
| Menu bar mock 440×24, grey gradient | same | |
| Mock items: bubble, highlighted 文A "12", globe, "Ter 16 dez 9:41" | differs | the Verbula item uses `translate` bubbles; the date reads "Ter 16 dez  9:41" |
| Subtitle (3 lines) "O número ao lado do ícone…" | same | |
| 400 pt box: "Abrir ao iniciar a sessão", switch on | same | on (`LoginItemRule.defaultOn` is true off `.dev`); grey in the inactive render |
| Switch about 32×18 pt | differs | about 26×14 pt (`.mini`) |
| "Lembrete diário de revisão" + "Ao ligar, o macOS pede permissão para notificações.", switch off | approved (AD-013) | off and disabled |
| 6 dots, the fifth dark | approved (AD-012) | 5 dots, the last dark |
| "Continuar" | approved (AD-012) | "Concluir" |
| "Voltar", "Pular" | same | |
| Everything fits | same | |

### A1 — `captures/a1-a.png` vs render `a1.png` (560 wide)

| Drawn | Mark | Running screen |
| --- | --- | --- |
| Title "Geral" | same | |
| Toolbar: Geral (selected), Idiomas, Atalhos, Revisão, Privacidade, Dados, Sobre, with icons | same | same items and icons |
| Toolbar spread over about 486 pt | differs | packed, about 382 pt |
| Revisão, Dados and Sobre drawn as normal | approved (AD-013) | disabled |
| "Inicialização" / "Abrir ao iniciar a sessão", switch on | same | stub status `.enabled` → on |
| "Mostrar o contador no ícone" + caption, switch on | approved (AD-013) | on and disabled |
| "Lembrete de revisão" / "Lembrete diário" + caption, switch on | approved (AD-013) | off and disabled |
| "Horário" with an 80 pt bordered "19:00" box | differs | small borderless field about 40 pt wide, disabled "19:00" |
| Switch size about 32×18 pt | differs | about 26×14 pt |
| "Primeiros passos" / "Rever o onboarding" / "Mostra de novo os seis passos…" | approved (AD-052) | "…cinco passos da primeira abertura" |
| "Abrir…" button | same | |
| Row heights (40 / 50 pt) | same | |
| Window height about 462 pt | differs | 454 pt |

### A2 — `captures/a2-a.png` vs render `a2.png` (pt-BR with en active, es)

| Drawn | Mark | Running screen |
| --- | --- | --- |
| Title "Idiomas", toolbar with Idiomas selected | same | |
| Toolbar spacing | differs | packed, as in A1 |
| "Idioma nativo" box + "Português (Brasil)" pop-up | same | |
| Blue filled pop-up chevron | differs | plain chevron (partly the inactive render) |
| "Idiomas de estudo" heading | same | |
| Selected row filled with the accent: "Inglês" / "124 palavras · 18 para hoje" | approved (Q4) | "0 palavras · 0 para hoje" |
| Language name in regular weight | differs | medium weight |
| "Espanhol" / counts in tertiary | same | the counts are 0 (Q4) |
| Language row height about 45 pt | same | |
| "+", "−", "Arquivar" bar | same | |
| Footer "…ficam guardadas. Apagar de vez fica no menu do idioma e pede confirmação." | approved (AD-053) | the first sentence only |
| "Recursos: Português → Inglês" | same | |
| Rows "Tradução", "OCR (captura da tela)", "Lematização", "Explicações com IA", "Voz" | same | |
| States: green ✓ Disponível ×3, grey ⊖ "Indisponível neste Mac", orange ↓ "Precisa baixar" | same | stubbed to the same states |
| Feature row height about 41 pt | differs | about 35 pt |
| Footer "Recursos sem suporte não aparecem…" (2 lines) | same | |
| "Modelos de tradução" / "Baixados e gerenciados pelo sistema" / "Abrir Ajustes do Sistema" ↗ | same | |
| Window height about 710 pt | differs | 654 pt; everything fits |

### P0 — `captures/p0-a.png` vs the `StatusMenu.make` item dump (visual layout not drawable off-screen)

| Drawn | Mark | Running screen |
| --- | --- | --- |
| Status item "V 12" | approved (AD-013) | unchanged since 1b, no counter |
| "Traduzir…" ⌃⌥T, icon | same | enabled, image, ⌃⌥T |
| "Traduzir a seleção" ⌃⌥S, icon | same | |
| "Capturar da tela" ⌃⌥C, icon | same | |
| "Revisar (12)" ⌘R | approved (differences table) | "Revisar" disabled |
| "Vocabulário" ⌘2, "Escrever" ⌘3 | approved (AD-004, unchanged since 1a) | disabled |
| "Histórico" ⌘Y | same | |
| "Idioma de estudo: Inglês", globe, submenu | same | |
| Submenu: ✓ Inglês, Espanhol, separator, "Gerenciar idiomas…" | same | state on/off, `representedObject` = id |
| "Ajustes…" ⌘, and "Sair do Verbula" ⌘Q, without icons | same | |
| Visual layout of the menu | differs (not compared) | the system draws `NSMenu`; it cannot be rendered off-screen |

## Notes

- `swift test` passed: 271 tests in 38 suites. The Xcode Debug build succeeded. `doan check` on the three edited canvases returned `ok`. The `data-doan-implements` links and the "no código (fase 1c)" / "não está no código" notes are present.
- In review mode a minimized onboarding has the same `isVisible` blind spot as F1. A second "Abrir…" builds a new window, and closing the old minimized one later clears the new window's `window` and `model`.
- In review mode, Services on O4 passes through and translates the selection. Shortcuts on the other steps pass through too. Criterion 49 allows the shortcuts but says nothing about Services on O4. Compare Q3 "sem ler a tela".
- The O3 note "Este Mac não tem Apple Intelligence…" also shows when Apple Intelligence is off or the model is still downloading, because `languageModelOnThisMac` is false for any availability other than `.available`.
- The catalog read at launch reassigns `StudyLanguages.systemLanguage`, which fires `onActivePairChange` with the system variant (pt-BR → `pt`). `setPair` then records and empties a P1 that already holds a translation. This is a narrow window right after launch.
- `LoginItemRule.apply(true)` returns `false` without opening System Settings when `register()` succeeds but the status is `.notFound`. The switch silently turns back off.
- `StudyLanguages` keeps only `container.mainContext`. The app works because `HistoryStore` retains the container. In the scratch harness, a container that was not retained made SwiftData trap on the first `choose`.
- `changeNative` and the review O2 carry-over clear `archivedAt` on the target native's pairs. A language archived under pt-BR comes back when the author returns to pt-BR from a native whose list still has it.
- Q14 says "Os dois leem o estado real do macOS", but the first-run O5 shows the build default instead of the real status. Criterion 24 settles this.
- In A2, choosing a native for which no study language forms a supported pair changes nothing and gives no feedback. The pop-up snaps back.
- Criterion 58: if `activeID` points to an archived language and only other natives have languages, the app returns to O1 even though study languages exist.
- `LanguageCatalog.system` gives 20 entries on this Mac today. The plan measured 31 from 47 languages, and pt-PT is not among today's study options.
- The O2/A2 pop-up widths and the `.mini` switches come from AppKit sizing, so they look the same in the real app.
