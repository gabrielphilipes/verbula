verified_sha: d497d3931b80d0cd34b916cc9d11357ee5a5e263
fix_pass_sha: 62022f8c4b9e8fe77bc33cae7168e2d4d99ff251

# Review - Phase 1b (select and capture)

**Verdict: the behaviour holds, with fixes needed.** The selection, Services, capture, history origin, settings and canvas rules do what the request, the plan, its `## Answers` (Q1-Q24, D1-D7) and every `## Must never` row ask, on every path I read. One probe confirmed a text-assembly problem: OCR text from two side-by-side columns is interleaved. Five rows of the visual inventory differ from the captures. The P5 window being 21-26 pt too tall in all four states is the most visible.

How it was checked:
- `cd VerbulaKit && swift test`: 194 tests in 27 suites passed.
- `xcodebuild … Debug` built. The Debug app is signed "Apple Development", team from the git-ignored `Config/Local.xcconfig`. Release resolves to `CODE_SIGN_IDENTITY = -` with no team. `NSPortName = "Verbula Dev"` is in the built Info.plist, and `pbs -dump` lists "Traduzir com Verbula".
- The screen was locked (`screencapture` returned a black frame), so the app was not launched. The author's store and defaults were not touched.
- Every screen was rendered off-screen (NSHostingView → bitmap) from copies of the app's view files in a scratch package (`/tmp/vb-review-scratch/render`).
  - J4: in-memory SwiftData stores.
  - P4: the real `CaptureRecognition` and `TranslationController`, driven by a fake `TextRecognitionEngine` (returns lines, hangs, or returns nothing) and a fake provider (succeeds or throws), with capabilities `.installed` or `.supported`.
  - P5: the real `PermissionPromptController`.
  - A3 and A5: the real `SettingsWindowController` with a fake gate (Screen Recording granted, Accessibility missing).
  - P0: a dump of the `NSMenuItem` attributes `StatusMenu.make` builds.
  - P3: read from the code only.
- Render limits, not counted: windows are never key when the screen is locked, so prominent buttons draw white, and `NSVisualEffectView` draws flat.
- Probes live in `/tmp/vb-review-scratch/`. No process is left running.

## Findings

1. **Two-column OCR text is interleaved (probe-confirmed).** This misstates the text sent to translation and stored in the history.
   - Cause: `OCRTextAssembly.readingOrder` puts lines whose boxes overlap vertically in the same row and reads each row left to right (`VerbulaKit/Sources/Capture/OCRText.swift:47-63`). Side-by-side columns therefore merge line by line.
   - Probe (`/tmp/vb-review-scratch/probe-kit`, built against the repo's `Capture` module): four `OCRLine`s, left column x 0.05-0.45 ("The rollout was" / "delayed by a week."), right column x 0.55-0.95 ("Prices rose in" / "every region."), rows at the same y.
   - `OCRResult(lines:).text` returned `The rollout was Prices rose in delayed by a week. every region.`
   - No criterion names columns, so this breaks the meaning of F3.2 ("O texto da área é reconhecido… e segue para o mesmo fluxo") rather than a written clause.
2. **differs: the P5 window is too tall in all four states** (`p5-b` and `p5-gravacao`). The window carries an empty band below the buttons:

   | State | Capture | Rendered |
   | --- | --- | --- |
   | Acessibilidade, first use | 280 pt, 12 pt below the buttons | 301 pt, 38 pt below the buttons |
   | Acessibilidade, denied | 250.5 pt | 276 pt |
   | Gravação de Tela, first use | 315 pt | 337 pt |
   | Gravação de Tela, denied | 265 pt | 291 pt |

   Likely cause: `window.setContentSize(hosting.fittingSize)` in `Verbula/Permissions/PermissionPromptController.swift:42` counts the title-bar safe area on top of a view that already pads for it.
3. **differs: the P4 model-missing banner colour** (`p4-modelo`). It renders pink and darker (`Color.orange.opacity(0.12)`, about #F7E2D7) where the frame draws cream (#FFF3E6, `--orange-tint`). P1 uses the same code (`TranslationPanelView.swift:226`).
4. **differs: the A5 Acessibilidade description width** (`a5-a`). The text wraps at about 290 pt in 2 lines instead of about 250 pt in 3, so the window is 378 pt tall instead of 404.
5. **differs: the A3 shortcut field look** (`a3-a`). The capture draws left-aligned keys and a light ×, 135 × 21 pt. The `KeyboardShortcuts.Recorder` draws centred keys and a filled ⊗, 128 × 20 pt. This follows from AD-017 (package recorder), but the look is not listed in `## Differences from the source`.
6. **differs (minor): the P5 Acessibilidade mock header icon** (`p5-b`). It is a circled accessibility symbol where the frame draws the standing-figure glyph.

## Visual inventory

### p4-a (OCR returned 3 lines, translation succeeded)
| Element | Capture | Running screen | Result |
|---|---|---|---|
| Panel width | 840 pt | 840 | same |
| Top bar | 40 pt: capture icon, "Captura", EN → PT chips, bordered ⇄ on the right | same, 40 pt | same |
| Hairlines under the bar and above the footer | yes | yes | same |
| Image column | 16 pt inset, 388 pt wide, rounded, scaled to fit without cropping | 16 pt inset, 388 pt, radius 6 | same |
| Underlined clickable words, "caveats" highlight, "Clique numa palavra…" line | drawn | absent | approved diff (AD-013, criterion 17) |
| "TEXTO RECONHECIDO" header | 11.5 semibold, secondary, top ≈64 pt | ≈63 pt | same |
| Recognised text | 14 pt, grey 0.72 | same | same |
| Divider, then "TRADUÇÃO" | yes | yes | same |
| Translation | 15 pt, primary | same | same |
| Footer | Copiar, Ouvir, "⌘↩ copiar e fechar", "Esc fechar", 40 pt | same | same |
| Panel height | 316.5 pt (2-line OCR) | 338 (3-line input) | same rule, grows with the content |

### p4-reconhecendo (engine hangs, rendered after 600 ms)
| Element | Capture | Running screen | Result |
|---|---|---|---|
| Bar | "Captura", no chips, ⇄ | same | same |
| Image | visible | visible | same |
| Skeleton | "TEXTO RECONHECIDO" + 3 bars (92/84/58 %) | same | same |
| "TRADUÇÃO" header, empty | yes | yes | same |
| Copiar and Ouvir | disabled | disabled | same |
| Footer hints | only "Esc fechar" | same | same |
| Height | 246 pt | 246 | same |
| Before 300 ms | (criterion 20: only the image) | only the image | same |

### p4-sem-texto (engine returned no lines)
| Element | Capture | Running screen | Result |
|---|---|---|---|
| Image kept on the left | yes | yes | same |
| "Nenhum texto encontrado na área marcada." | 15 semibold, ≈94 pt from the top | ≈95 | same |
| "Marque uma área com texto mais nítido ou maior." | 12.5, secondary | same | same |
| "Capturar de novo" | filled blue, capture icon | bordered prominent, capture icon | same (renders white off-screen) |
| Copiar/Ouvir disabled, "Esc fechar" | yes | yes | same |
| Height | 246 | 246 | same |

### p4-modelo (capabilities `.supported`)
| Element | Capture | Running screen | Result |
|---|---|---|---|
| EN → PT chips | yes | yes | same |
| Recognised text | shown | shown | same |
| Warning triangle | orange | orange | same |
| "Os modelos de tradução Inglês ↔ Português ainda não foram baixados neste Mac." | 2 lines | 2 lines | same |
| Banner background | #FFF3E6 cream | ≈#F7E2D7 pink (`Color.orange.opacity(0.12)`) | **differs** |
| "Baixar" | filled blue | prominent | same (render limit) |
| "O download é feito pelo fluxo do sistema; a captura continua no painel." | 11.5, secondary | same | same |
| Copiar disabled, Ouvir enabled | yes | yes | same |
| No ⌘↩ hint, "Esc fechar" | yes | yes | same |
| Height | 338 | 358 (3-line input) | same rule |

### p4-falha (provider throws)
| Element | Capture | Running screen | Result |
|---|---|---|---|
| Chips, recognised text, empty "TRADUÇÃO" | yes | yes | same |
| Copiar disabled, Ouvir enabled | yes | yes | same |
| No ⌘↩, "Esc fechar" | yes | yes | same |
| Height | 246 | 246 | same |

### p1-b (field set as `show(text:source:)` sets it, then `textChanged(pasted: true)`)
| Element | Capture | Running screen | Result |
|---|---|---|---|
| Segmented "Inglês → Português \| Português → Inglês", ⇄, "detectado: inglês" | yes | yes | same |
| Pin button | "Fixado" (blue) | "Fixar" | approved diff (criterion 2) |
| "INGLÊS" column (speaker), "PORTUGUÊS" column (copy), divider | yes | yes | same |
| Selected text in the field, translated at once | yes | yes | same |
| Word underlines and highlight, "sublinhado já está no vocabulário" legend | drawn | absent | approved diff (AD-004) |
| "Copiar tradução" | yes | yes | same |
| Listen button | "Ouvir" | "Ouvir tradução" | approved diff (1a) |
| "⌘↩ copiar e fechar", "Esc fechar" | yes | yes | same |
| Panel size | 800 × 284 | 800 × 284 | same |

### p5-b, Acessibilidade (real `PermissionPromptController`)
| Element | Capture | Running screen | Result |
|---|---|---|---|
| Window width | 540 | 540 | same |
| First use: "Traduzir o que você seleciona em qualquer app" | 17 bold, 2 lines | same | same |
| First use: "O macOS só deixa o Verbula ler a seleção com a permissão de Acessibilidade." | secondary, 2 lines | same | same |
| First use: steps 1-3, blue numbered circles, "Ative **Verbula** na lista" | yes | yes | same |
| First use: System Settings mock with header, "Outro app" on, "Verbula" off, blue outline | yes | yes | same |
| Mock header icon | standing-figure glyph | circled accessibility symbol | **differs (minor)** |
| First use: "Nenhum texto sai deste Mac" with lock, "Agora não", "Abrir Ajustes do Sistema" | yes | yes | same |
| First use: window height and space below the buttons | 280 pt, 12 pt | 301 pt, 38 pt | **differs** |
| Denied: "A seleção ainda não está liberada" | yes | yes | same |
| Denied: green check "Ajustes do Sistema abertos"; steps 2 and 3 grey | yes | yes | same |
| Denied: "Sem a permissão, copie o texto e use o menu Serviços › Traduzir com Verbula." in a box | 1 line | 1 line | same |
| Denied: "Fechar", "Abrir Ajustes do Sistema" | yes | yes | same |
| Denied: window height | 250.5 | 276 | **differs** |

### p5-gravacao, Gravação de Tela
| Element | Capture | Running screen | Result |
|---|---|---|---|
| "Traduzir o que aparece na tela", reason text in 4 lines | yes | yes | same |
| Step 3 line break | "…quando o macOS / pedir" | "…quando o / macOS pedir" | same (wrap only) |
| "Gravação de Tela" mock with monitor icon | yes | yes | same |
| "Nenhuma captura sai deste Mac" | yes | yes | same |
| First use: window height | 315 | 337 | **differs** |
| Denied: "A captura da tela ainda não está liberada", steps, fallback "…ainda pode ser traduzido com Traduzir…" | yes | yes (wraps one word earlier) | same |
| Denied: window height | 265 | 291 | **differs** |

### a3-a (real `SettingsWindowController`, Atalhos tab)
| Element | Capture | Running screen | Result |
|---|---|---|---|
| Width 560, title "Atalhos" | yes | yes | same |
| 7 tabs with the same symbols, Atalhos selected | yes | yes | same |
| Geral, Idiomas, Revisão, Dados, Sobre | enabled | disabled | approved diff (AD-013) |
| Toolbar bottom edge | 87 pt | 81 pt (system `.preference` chrome) | same (system chrome) |
| "Atalhos globais" | yes | yes | same |
| Row titles and descriptions | "Abrir o painel de tradução" / "Traduzir a seleção" / "Capturar da tela" + descriptions | same copy | same |
| Row height | 50.5 pt | 50 pt | same |
| Values | ⌥Espaço / ⌃⌥T / ⌃⌥S | ⌃⌥T / ⌃⌥S / ⌃⌥C | approved diff (AD-014) |
| Recorder field | left-aligned keys, light ×, 135 × 21 | centred keys, filled ⊗, 128 × 20 | **differs** |
| Orange-outlined field and warning strip | drawn | absent | approved diff (AD-017) |
| Footer | 2 lines with "Valores padrão…" | only "Clique em um campo e pressione a nova combinação." | approved diff |

### a5-a (Privacidade; Screen Recording granted, Accessibility missing)
| Element | Capture | Running screen | Result |
|---|---|---|---|
| Privacidade tab selected, title "Privacidade" | yes | yes | same |
| Card: blue lock, "Nenhum texto sai deste Mac.", 2-line body | yes | yes | same |
| "Permissões" header | yes | yes | same |
| Gravação de Tela row: green check, "Usada para capturar da tela (OCR)", green "Permitida" badge | yes | yes | same |
| Acessibilidade row: orange triangle, description, "Abrir Ajustes do Sistema" | yes | yes | same |
| Acessibilidade description wrap | ≈250 pt, 3 lines | ≈290 pt, 2 lines | **differs** |
| Window height | 404 pt | 378 pt | **differs** (follows from the wrap) |
| Button size | 172 × 23.5 | 166 × 22 | same (system control) |
| "Cada permissão é pedida só no primeiro uso do recurso." | yes | yes | same |

### j4-b (origin icons and labels; in-memory store)
| Element | Capture | Running screen | Result |
|---|---|---|---|
| List icon, selection | text-lines | text-lines | same |
| List icon, capture | camera | camera | same |
| List icon, typed | keyboard | keyboard | same |
| Detail "Seleção em Safari · Hoje, HH:MM" | yes | yes | same |
| "Captura em QuickTime Player · …", "Captura · …", "Seleção · …" (criterion 26, not drawn) | n/a | rendered as the criterion says | same |
| Header Copiar/Ouvir, sidebar counters, underlines | drawn | as in the 1a build | approved diff (1a) |
| Selected row colour | blue | grey | same (inactive window off-screen) |

### j4-vazio (in-memory empty store)
| Element | Capture | Running screen | Result |
|---|---|---|---|
| Window | 1000 × 440 | same | same |
| Clock icon, "Nenhuma tradução ainda", 2-line body | yes | yes | same |
| "Traduzir…" + key cap | ⌥ Espaço | ⌃⌥T | approved diff (AD-014) |
| "Traduzir a seleção" + key cap | ⌃⌥T | ⌃⌥S | approved diff (AD-014) |
| "Capturar da tela" + key cap | ⌃⌥C | ⌃⌥C | same |
| Row text colour | dark grey | primary at 0.72 | same |
| Orange "Atalhos ilustrativos…" note | drawn | absent | approved (design note) |

### p0-a (`StatusMenu.make` item attributes)
| Element | Capture | Running screen | Result |
|---|---|---|---|
| "Traduzir…" with translate icon | ⌥ Espaço | ⌃⌥T, enabled | approved diff |
| "Capturar da tela" with viewfinder icon | ⌥⇧C | ⌃⌥C, enabled | approved diff |
| Separators | yes | yes | same |
| "Revisar (12)" ⌘R, "Vocabulário" ⌘2, "Escrever" ⌘3 | enabled | disabled, no counter | approved diff (AD-013) |
| "Histórico" ⌘Y | enabled | enabled | same |
| "Idioma de estudo: Inglês" submenu | ✓ Inglês, Espanhol, "Gerenciar idiomas…" | ✓ Inglês, "Gerenciar idiomas…" disabled | approved diff (AD-010) |
| "Ajustes…" ⌘, | enabled | enabled | same |
| "Sair do Verbula" ⌘Q | yes | yes | same |
| Menu bar glyph | "V 12" | "V" | approved diff (AD-004) |

### p3
| Element | Capture | Running screen | Result |
|---|---|---|---|
| System `screencapture -i` overlay, no design of its own | note only | `/usr/sbin/screencapture -i -x <tmp>/Verbula-capture/<UUID>.png` | same |

## Notes

- The Must never rows hold on every path read:
  - The capture file is removed in a `defer` on every path, and swept at launch.
  - ⌃-held captures are taken from memory and the pasteboard is restored.
  - Only `Triggers` references `SelectionReader`/`CaptureFlow`.
  - ⌘C goes only to the pid that was in front at the gesture, after re-checking it is still in front, as one keyDown/keyUp with flags exactly `.maskCommand`.
- Probe that did not confirm a suspicion: `/tmp/vb-review-scratch/probe-hidden`. An accessory app's non-activating `NSPanel` ordered front after `NSApp.hide` reported `isHidden=false`, `onscreen=true`. So `openCapture` not calling `unhideWithoutActivation` (unlike `open()`) does not hide P4 after a Services close.
- Criterion 17 vs the frames: P4 "Ouvir" reads the recognised text, while P1's footer "Ouvir tradução" reads the translation. The approved `p4-modelo` and `p4-falha` frames show Ouvir enabled with no translation, which supports the code. The criterion says "faz o mesmo que no P1".
- A capture that fails outright (no image) shows "Nenhum texto…" across the full width. No frame draws this case (Shape step 8 asks for it).
- Criterion 29: ⌘, through `CommandGroup(replacing: .appSettings)` with the main window active was not verified in the app (screen locked).
- Criterion 28: the J4-empty key caps read `KeyboardShortcuts.getShortcut` when the body renders. A shortcut changed in A3 while J4-empty is on screen may show the old key until the view re-renders.
- Criterion 11: P1 opened by ⌃⌥S keeps origin `selection` even if the author deletes the text and types new text. Only a paste switches the origin to `typed`. This matches the criterion's literal wording.
- Criterion 5 path: when `changeCount` changes inside 300 ms, the text is read at once. An app that clears first and writes a moment later could yield an empty P1. No data is lost, because the restore follows.
- `sweep()` runs detached at launch. A ⌃⌥C pressed in the first instant could have its file removed and be read as Esc (edge case).
- AX reads use two calls with a 0.25 s timeout each (focused element, then selected text), so a hung app can delay the ⌘C fallback by up to about 0.5 s.
- AD-043: A5's "Abrir Ajustes do Sistema" does not set the D7 memory. D7's wording is about P5, so this is consistent.
- Pending by Q24 and not verifiable here: criteria 7 (per-app table in `docs/phase-1b-selection.md` is all "pendente"), 10, 14 (menu), 19, 21 (post-reboot measurement in `docs/phase-0-api-limits.md`) and 40 (permissions surviving a rebuild).
- Criterion 35: `doan check` on the four canvases passed with 0 findings. All nine listed frames carry `data-doan-implements`.
- Q22's alert text matches exactly. The `KeyboardShortcuts` pin is `exactVersion` 3.1.0 (`Package.resolved` revision 772133d).
