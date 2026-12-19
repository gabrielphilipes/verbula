verified_sha: 8b15e989cbfc80876b3c8c752fa103f5d31dbe14
fix_pass_sha: c9284f18c5bfb1d98490560e2eeef366f53c8e6a

# Phase 2b review

**Verdict: not done.** Two findings need a fix:

- The J2 never shows a capture thumbnail, in the detail or in the edit (criteria 6 and 19).
- In O6, using "Salvar e concluir" on any word other than the highlighted one saves that word but does not end the onboarding (criteria 48 and 49).

The rest checks out:

- `swift test`: 447 tests in 64 suites pass.
- The Xcode Debug build succeeds.
- `doan check` passes on the three canvases (0 errors, 0 warnings).
- Every `## Must never` path I read holds: the delete paths, the edit path, the image cleanup and the explanation rules.

How the screens were checked:

- The app was not launched; the author's "Verbula Dev" was left alone.
- Screens were rendered off-screen from copies of the `Verbula/` view files, in real `NSWindow`s placed off-screen, at 2x, in light appearance. The scratch package is `/tmp/v2b-review/render`.
- Data came from throwaway on-disk stores in `/tmp/v2b-review/render/store`, seeded with `SampleVocabulary.seed` (English) plus three Spanish words.
- The renders are in `/tmp/v2b-review/shots/`.
- Stubs used in the copies:
  - hooks that select a word, open the edit or ask for the delete;
  - `interfaceLocale` forced to pt-BR;
  - a fake login-item service;
  - `WordCardModel.renderStub` for the O6 card on its own.
- The window cannot be smaller than 760×440: 388 pt of content plus the 52 pt toolbar.
- Toolbar buttons render without their final chrome, and the selected list row renders grey because the list is not focused. Those two are not counted.
- Probes are in `/tmp/v2b-review/probe`, a SwiftPM package on the repo's VerbulaKit with throwaway on-disk stores.

## Findings

### F1. The capture thumbnail never appears in the J2 detail or in the edit (criteria 6, 19; `j2-b`, `j2-editar`)

The bug is in `Verbula/MainWindow/VocabularyDetailView.swift:225-250`. `ContextThumbnail.body` is `Group { if let thumbnail { Image… } }.task(id: contextID) { … }`. While `thumbnail` is `nil`, the `Group` has no content, so SwiftUI never puts it on screen. Its `.task`, which is the only thing that loads the image, therefore never runs. The edit uses the same view, so it has the same problem.

**Probe 1, the data.**
- Input: `SampleVocabulary.seed` into a fresh on-disk store, then `Vocabulary.imageData(occurrenceID:)` for each context of "figure out".
- Returned:
  - the 15 dez typed context: `nil`;
  - the 14 dez selection context: `nil`;
  - the 9 dez capture context: **11,665 bytes**.
- So the image is stored and readable.

**Probe 2, the screen.**
- Input: `j2-list` and `j2-edit` rendered with the unchanged view, after waiting 2.5 s on the running main run loop.
- Returned: no thumbnail, and a log line inside the `.task` never printed for any of the 3 contexts.
- I then added `else { Color.clear.frame(width: 0, height: 0) }` to the `Group` in the scratch copy only. The task ran and the 64×42 thumbnail appeared in both views: `/tmp/v2b-review/diag/j2-list-placeholder-diag.png` and `/tmp/v2b-review/diag/j2-edit-placeholder-diag.png`.

### F2. O6: "Salvar e concluir" on a word other than the highlighted one saves it but does not conclude (criteria 48, 49)

The relevant code is in `Verbula/Onboarding/OnboardingFirstTranslationView.swift`:

- `FirstTranslationModel.open` opens the compact card for any dotted word of the sentence. That follows criterion 48 ("clica numa palavra da frase").
- `saveAndConclude()` saves the clicked word, then ends only if `contextSaved` is true.
- `contextSaved` checks only the highlighted word's key.
- `OnboardingModel.canContinue` on O6 reads the same `contextSaved`, so "Concluir" also stays disabled.

When the author clicks "meeting" and uses "Salvar e concluir":

- "meeting" is saved;
- the card turns to "Salva · este contexto já está guardado";
- the onboarding does not end, and "Concluir" stays disabled.

Only "Pular" is left. That breaks criterion 49 ("salvar … e só depois de o `save()` voltar sem erro concluir o onboarding").

**Probe 3.**
- Input: the English O6 sentence through `WordTarget.all` with the real `FirstTranslation`, `Vocabulary.save` of the "meeting" target with source `.typed` on an on-disk store, then the same check `contextSaved` makes.
- Returned:

```
A targets: ["The", "meeting", "was", "postponed", "until", "further", "notice"]
A saved: meeting card.saved != nil: true
A FirstTranslationModel.contextSaved (highlighted postpone): false -> onSaved() NOT called; O6 Concluir stays disabled
```

### Rows marked `differs` (from the tables below)

- `j2-b`: no thumbnail on the "9 dez · Captura de tela" context (F1).
- `j2-editar`: no thumbnail on the third context (F1).
- `j2-b`: the list starts about 10 pt lower under the chips: 46 pt from the chip row to the first row's text, against 36 pt in the capture.
- `j2-b`: "Explicação" shows "how, why, what" in roman, where the capture has them in italics. The seeded explanation has no emphasis markup; the view renders Markdown emphasis (`ExplanationParagraphs`).

## Screen inventory

### `captures/j2-b.png`

Rendered at a 1000×640 window, with "figure out" selected. The sample data has 10 words, against 248 in the capture.

| Element | Capture | Running screen | Result |
| --- | --- | --- | --- |
| Sidebar language block | "EN · Inglês · do português", chevron | same | same |
| Sidebar "Revisão" | count 12 | no count | differs, approved (AD-066) |
| Sidebar "Vocabulário" | selected, count 248 | selected, count 10 (real count) | same |
| Sidebar "Escrever", "Histórico", "Estatísticas" | icons and labels | same | same |
| Title / subtitle | "Vocabulário" / "248 palavras" | "Vocabulário" / "10 palavras" | same (data) |
| Search field | magnifier, "Buscar palavra ou frase", grey rounded fill, 300 pt column | same | same |
| Chips | "Todas" on (accent), "Vencem hoje", "Verbos", "Da captura", filter button; wrap to two lines | same; "Vencem hoje" dimmed (disabled) | same; disabled approved (AD-066) |
| Spacing from chips to the first row | ~36 pt | ~46 pt | **differs** |
| List row | lemma 13 semibold, translation 12 secondary, ~45 pt row, no separators | same, 46 pt | same |
| Row review state and dot ("Aprendendo", "Vence hoje"…) | shown | absent | differs, approved (AD-066) |
| Selected row fill | accent | grey (list not focused in the render) | not counted (render) |
| Order | figure out first | backlog, outage, skim, eventually, figure out… by newest context (criterion 4); the seed dates other words later | same (rule; data) |
| Toolbar | "Editar" button, red trash button (canvas `color:var(--red)`) | "Editar", red trash | same |
| Detail lemma | serif ~34 semibold "figure out" | same | same |
| Class tag | "phrasal verb" grey tag | same | same |
| Pronunciation | "/ˈfɪɡjər aʊt/" | none (dictionary returns "figure") | differs, approved (AD-071) |
| "Aprendendo · próxima em 2 dias" | shown | absent | differs, approved (AD-066) |
| Translation line + "Ouvir", "Lento" | inline, bordered buttons | same; at 760 pt the buttons wrap below | same |
| "Dicionário" / "Explicação" columns | side by side, "gerado no dispositivo" badge | same | same |
| Explanation emphasis | *how*, *why*, *what* in italics | roman | **differs** (seed text) |
| Divider, then "Ocorrências · 3 contextos" | yes | yes | same |
| Timeline | hollow accent dots, vertical line, "15 dez · Digitado", "14 dez · Seleção em Safari", "9 dez · Captura de tela" | same | same |
| Highlighted form | accent text on a tint, both parts of "figure … out" | same | same |
| Sentence translation | secondary, under each sentence | same | same |
| Capture thumbnail | 64×42 at the right of the 9 dez context | **absent** | **differs** (F1) |
| Fits at 760×440 | — | list keeps 300 pt; detail wraps and scrolls (`j2-list-760x388.png`) | same (criterion 14) |

### `captures/j2-b-vazio.png`

Rendered at a 1000×440 window, with a study language that has 0 words.

| Element | Capture | Running screen | Result |
| --- | --- | --- | --- |
| Title / subtitle | "Vocabulário" / "0 palavras" | same | same |
| Sidebar "Vocabulário" | selected, no count | selected (accent, window key), no count | same |
| Book icon | outline, secondary | same | same |
| Title | "Nenhuma palavra salva ainda" 17 semibold | same | same |
| Text | "Clique em uma palavra traduzida e salve-a para vê-la aqui." | same | same |
| "Traduzir…" + key cap "⌃⌥T" | yes | yes | same |
| Centred in the detail, white background | yes | yes | same |

### `captures/j2-editar.png`

Rendered at a 1000×640 window, editing "figure out".

| Element | Capture | Running screen | Result |
| --- | --- | --- | --- |
| Title bar | "Editando" / "figure out" over the detail column | same | same |
| "Cancelar", "Salvar" | bordered / prominent blue | both present; the render does not draw the prominent fill | same (render chrome not counted) |
| List, search and chips dimmed | yes | yes | same |
| "Palavra (forma de dicionário)" field, 15 semibold, focused | yes | yes | same |
| "Classe" popup "phrasal verb" | yes | yes | same |
| "Tradução" field | yes | yes | same |
| "Explicação" + "gerado no dispositivo · editável" badge, multi-line editor | yes | yes (italics: see j2-b) | same |
| Note "A definição do dicionário vem do sistema e não é editável." | yes | yes | same |
| Divider, "Ocorrências · 3 contextos" | yes | yes | same |
| Context row: sentence with marked form, "date · origin" below, bordered red trash at the right, dividers | yes | yes | same |
| Thumbnail on the third context | yes | **absent** | **differs** (F1) |
| Review state in the list | shown | absent | differs, approved (AD-066) |
| Footer: "Apagar palavra…" in red with trash + "Remove a palavra, os contextos e a fila de revisão dela, com confirmação." | yes | yes | same |

### `captures/o6-a.png`

Rendered at 620×460 on O6, en → pt-BR; the card was rendered on its own.

| Element | Capture | Running screen | Result |
| --- | --- | --- | --- |
| Title "Sua primeira tradução" | yes | yes | same |
| Subtitle "Clique na palavra destacada para ver o card dela." | yes | yes | same |
| Box: "Inglês → Português", 440 pt, grey rounded fill | yes | yes | same |
| Sentence, 17 pt, every word dotted, "postponed" in accent with a rounded accent border | yes | yes | same |
| Divider + live translation "A reunião foi adiada até segunda ordem." | yes | yes (the real system translator ran) | same |
| Line "Salve a palavra no card para concluir. Ela será a primeira do seu vocabulário." | yes | yes | same |
| Footer "Voltar", 6 dots (6th current), "Pular", "Concluir" disabled | yes | yes | same |
| Card: "postpone" serif + "verbo" tag | yes | yes | same |
| Card: "adiar" | yes | yes | same |
| Card: "Ouvir" (speaker), "Lento" (clock) | yes | yes | same |
| Card: definition "to arrange for something to happen at a later time" | yes | yes | same |
| Card: full-width blue "Salvar e concluir" with a bookmark | yes | yes | same |
| No explanation, no "nesta frase" | yes | yes | same |

### `captures/a2-a.png`

Rendered at a 560 pt window on the Idiomas tab.

| Element | Capture | Running screen | Result |
| --- | --- | --- | --- |
| Tabs | 7 tabs, Idiomas selected | same; Revisão, Dados and Sobre are dimmed | same for 2b (those tabs were disabled before this change) |
| "Idioma nativo" + "Português (Brasil)" popup | yes | yes | same |
| "Idiomas de estudo" | yes | yes | same |
| Selected row "Inglês", accent fill | "124 palavras · 18 para hoje" | "10 palavras · 0 para hoje" | same; "para hoje" 0 approved (AD-066) |
| Row "Espanhol" | "31 palavras · 4 para hoje" | "3 palavras · 0 para hoje" | same (real count) |
| "+", "−", "Arquivar" bar | yes | yes | same |
| Footer "Remover arquiva … Apagar de vez fica no menu do idioma e pede confirmação." | yes | yes | same |
| Context menu "Apagar de vez…" | not drawn (note) | present; enabled with 2 languages (read from code and model) | same, approved (AD-068) |
| Recursos section + "Modelos de tradução" | yes | yes (states follow this Mac) | same |

### `captures/a1-a.png`

Rendered at a 560 pt window, with English active.

| Element | Capture | Running screen | Result |
| --- | --- | --- | --- |
| "Primeiros passos" › "Rever o onboarding" | "Mostra de novo os seis passos da primeira abertura", "Abrir…" | same | same |
| Other rows (Inicialização, Lembrete) | as drawn | same rows; the toggle states follow the stubs and phase 1c | same (not 2b) |

### Delete alert (`j2-d`; text from AD-070)

The render shows the title "Apagar “figure out”?" and the message "A palavra e os 3 contextos dela serão removidos deste Mac. Não dá para desfazer.". "Apagar" is destructive and red; "Cancelar" is the default (blue). It matches.

## Notes

- Answers Q1–Q19, read clause by clause against the code:
  - Q2: chips and menu share one state, and "Todas" keeps the search.
  - Q5: the key is never written by `apply`.
  - Q6: the item lives in the context menu, history is kept, and it is disabled for the only language.
  - Q7: there are sentences for en/es/fr/de/it/pt, and `completedVersion` 1 or 2 counts as completed.
  - Q8: removal happens on "Salvar", and the last context is locked.
  - Q9, Q13–Q19: honoured.
  - Q10 (pronunciation): probed through the renderer. postpone `/ˌpōs(t)ˈpōn/`, backlog `/ˈbakˌlôɡ/`, run `/rən/`, figure out `nil`, hospital in es `nil`.
  - The only reply broken is the O6 flow in F2.
- Must never "Editar perde dados": an on-disk probe applied the author's explanation in the scratch context, then ran `saveExplanation` on the main context. It returned `false`, and "Minha explicação." stayed. The author's text wins.
- When the explanation was never generated (`nil`) and the author types only spaces in the field, saving writes `""` and the explanation is never generated again. The author did touch the field, so this is minor.
- The filter menu lists only the classes present. A class marked and then made absent (by editing or deleting the word) stays active with no menu item to unmark it; only "Todas" clears it.
- "Verbos" shows off when only "verbo" is marked in the menu (it needs "verbo" and "phrasal verb"). This matches criterion 17's definition, but may surprise.
- `deleteWord` clears `keysCache` but not `wordsCache` for that language. Correctness holds because `wordsCache` is keyed by `revision`, which the write bumps.
- `apply`, `deleteWord` and `deleteStudyLanguage` write in their own `ModelContext` and rely on the main context merging the change. That holds in the in-memory tests and in my on-disk probe.
- O5 "Pular" followed by O6 "Salvar e concluir" ends as `.skipped`, so the login item is not applied. This is consistent with O5's "Pular", but not written in the plan.
- Debug seed (criterion 54): the 3 "figure out" contexts are dated 15, 14 and 9 dez, and the capture context holds a generated image of 11.6 KB. Because of the seed dates, "figure out" is fifth in the list, not first as in `j2-b`.
- The delete-word message in the singular is "A palavra e o 1 contexto dela será removido deste Mac." This is literally what criterion 29 asks for.
- `data-doan-implements` is present on `j2-b`, `j2-b-vazio`, `j2-editar`, `o6-a` and `a2-a`; the delete alerts and their failure frames (`a2-d`, `a2-df`, `j2-d`, `j2-df`, `j2-ef`) are drawn. Once F1 is fixed, the canvases still match.
- No process started for this review is still running. The scratch files stay under `/tmp/v2b-review/`.
