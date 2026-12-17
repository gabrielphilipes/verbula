verified_sha: 4ee51c84cfad4c4e92fd7d3ab26aca9bffdf0326
fix_pass_sha: 1289451e3d653ddf387105ce423fe71cccd534be

# Review - Phase 0 API spike

**Verdict: not done.** Most of the spike does what the plan asks (criteria 1, 3, 4, 5, 7, 8, 10, 12 and 13, and all three `## Must never` rows). But the headline finding comes from a bug in the test harness. `docs/phase-0-api-limits.md` says that translation inside the app "trava" (hangs) once the SwiftUI window is closed, and change 1 in "Muda no PRD" is built on that. A probe shows the opposite: with the window closed, every path translates in 180-350 ms. Criterion 6 is also incomplete, because the denied-permission case was never recorded.

Scope checked: commits `b078dc4..4ee51c8` (after `5f867e2`), plus the uncommitted one-line change to `plan.md` (`**Review:** sent at 4ee51c8`). I ignored `.specs/features/phase-1a-translate/` as instructed.

## Findings

### F1 - The "translation hangs with the window closed" result is a harness artifact (criterion 2, criterion 11, "Muda no PRD" 1 and 9)

`HostView` starts `autoRun` from its `.task { ... }` (`spikes/phase-0/Sources/TranslationHost/HostApp.swift:261`). When `autoRun` closes the window, SwiftUI cancels that `.task`. After that:
- every `try? await Task.sleep(...)` returns at once;
- `waitFor` runs its 200 iterations in about 10 ms and logs "tempo esgotado (20 s)";
- `(d)` gets `CancellationError`;
- the app calls `NSApp.terminate` about 60 ms after the window closes.

So no window-closed path ever had time to answer. The paths were cut off, not hung. The `--start-closed` and `--no-nap` runs close the window the same way, so they have the same defect. The `--hide` run (`orderOut`) is the only one that "worked", because hiding the window does not cancel the view's `.task`.

**Probe** (scratch copy of the package at `/tmp/verbula-review/pkg`; the repository was not touched):
1. Unmodified copy, `TranslationHost --auto`, with per-line timestamps. Output:
   - `1.79 auto: janela fechada`
   - `1.80 auto: tempo esgotado (20 s) esperando (b3)`
   - `1.82 ... (c) host oculto`
   - `1.84 (d) painel visível en→pt-BR sem view: erro - CancellationError()`
   - `1.85 auto: fim`

   The whole run took 2 s. The document reports "sem resposta em 20 s".
2. Same copy with one change: `autoRun` runs in an unstructured `Task { @MainActor in ... }`, so closing the window does not cancel it. `TranslationHost --auto` returned, all with `janela aberta: false`:
   - `(b3) janela fechada ... sem view: ok 180 ms`
   - `(c) host oculto ... ok 237 ms`
   - `(c) atalho → ... sem view: ok 347 ms`, plus the hidden host `ok 181 ms`
   - `(d) painel visível ... ok 202 ms`
3. Same changed copy, `--auto --start-closed`. It returned `(e) sem janela desde o início ... sem view: ok 252 ms`.

**Consequences in `docs/phase-0-api-limits.md`**
- These are wrong:
  - the "Resumo" row for Translation;
  - the six "trava" rows of the paths table and the "A causa não foi identificada" list;
  - "Muda no PRD" item 1 (the risk is "confirmado e mais restrito"; "um `NSPanel` com `NSHostingView` não bastou");
  - the clause in item 9 saying `.translationTask()` "também depende da janela SwiftUI";
  - "Deve ser verificado primeiro: a janela SwiftUI escondida como host permanente".
- What was actually measured: the view-less `TranslationSession` and an invisible `NSPanel` hosting `.translationTask()` both translate with no window open. So the PRD's mitigation ("view hospedeira permanente") works as written.
- Criterion 2 asks the app to show, for the shortcut path with the window closed, "sucesso ou o erro devolvido e o tempo". The spike never obtained that result.

### F2 - Criterion 6: the denied Screen Recording permission was not recorded

Criterion 6 requires the exit code and the resulting file for three cases: area marked, Esc, and permission denied. The document's `screencapture -i` table says "Permissão negada | não medido". The commit `4ee51c8` also says "The denied-permission case was not run." I did not probe this: running it would mean revoking a system permission, which is outside what this review may change. The gap is stated in the document itself.

## Screens

No capture tables. `.specs/features/phase-0-api-spike/captures/` does not exist. The plan says the phase has no screen ("Differences from the source: None ... esta fase não tem tela"; `.doan/` is marked not applicable). `TranslationHost` is a throwaway measuring tool with no drawn design.

## Notes

- **Request:** "Analise o PRD e use a skill /tlc-spec-lean para iniciarmos". Done: phase 0 has a plan, slices and a review. Phase 0's "pronto quando" in the PRD is "Limites reais de cada API documentados no repositório". It is met except for the Translation section (F1).
- **Answers reply** ("Pode seguir com todas as recomendações"), one line per bound clause:
  - pt-BR ↔ ja is the third pair in criteria 1, 3, 4, 7, 8, 9 and 10: kept.
  - The spike is in `spikes/phase-0/` on `main`: kept.
  - The document is in Portuguese: kept.
  - S4 ran last, after the model was ready: kept.
  - Issue #1 ("Run phase 0 API spike") exists and every commit says `Refs #1`: kept.
- **Reply clause "O autor confirma os downloads quando o sistema pedir":** the models were downloaded through System Settings instead. The app's `prepareTranslation()` path (F1.3) was never exercised. The document says so.
- **Must never, network:** no `URLSession`, `Network`, `URLRequest` or `NWConnection` anywhere in `spikes/phase-0/Sources` or `Tests` (grep).
- **Must never, captures:** the only tracked files under `spikes/` are `.swift` files and `.gitignore`. `runScreencapture` writes the image to the temp directory and deletes it after reading its size.
- **Must never, spike code reused unreviewed:** the code stays isolated in `spikes/phase-0/`. The document ends with "O que levar para a fase 1" (criterion 13).
- **Criterion 1:** the paragraph is meant to be "~80 palavras". The en sample has 90 words and pt-BR has 83. The document says "~90".
- **Criterion 3:** the test requires 3 pt-BR cases with English terms, against the criterion's 2. "bug no deploy" counts as both short and technical, so it is harmless.
- **Criterion 9:** says the sentence "SHALL ser falada". It was synthesized to buffers (`write`) rather than spoken (`speak`), so audio output itself was not exercised.
- **Criterion 11:** asks for date, macOS and hardware "em cada seção por API". The document gives them once, in a single "Ambiente" line at the top.
- **Criterion 11, per pair:** in-app timings were measured only for en→pt-BR. The `swift test` timings are given as ranges, not per direction.
- **`Recorder`** overwrites `results/<suite>.md` on every run. The raw data behind the "trava" table is gone: `results/translation-host.md` now holds only the last manual run.
- **Raw results checked against the document:** language detection 19/20 and 20/20; OCR 98-100% with every word boxed; lemmas pt-BR 5/5, en 6/7, ja without lemma; DCS ja 0/5 and "saudade" in English; false-cognate question wrong on 3 of 5; strict correction 3 of 6 right. All match. The voice durations in the raw file (4.26/5.10 s for pt-BR) are from a later run than the document's (4.17/5.00 s).
- **Hotkey:** the physical ⌃⌥T press with the window closed was never tried by hand. In the manual run, the handler-created `Task` is not tied to the view, so it should not have hit the F1 artifact.
- **Swift 6:** `nonisolated(unsafe)` around `TranslationSession` in `HostApp.swift` is accepted spike code, and the document lists it as "deve ser reescrito".
- **Commits:** all are Conventional Commits in English, with no `Co-Authored-By` trailer.
- **Processes:** every process I started has exited (`pgrep` checked). PID 64817 was already gone when I checked it, and I did not touch it. Unrelated `TranslationHost --auto` processes (PIDs 66539/66540) from another shell were running and were left alone.
- **Scratch:** probe code and its build are in `/tmp/verbula-review/pkg`. The only change there is the `Task { @MainActor in ... }` wrapper at `HostApp.swift:261`.
