# Phase 1c - Onboarding e idiomas de estudo

**Approved**: 2026-12-18 - user: "plano aprovado, pode abrir a issue e commitar"
**Settled mid-build:** user: "Ajuste o plano da 1c para aninhar StudyLanguage em SchemaV2" - door 1: `StudyLanguage` aninhado em `SchemaV2` (AD-049); user: "Manter o nativo (Recomendado) — Fica o visual padrão do macOS (princípio 'standard macOS look'). Registro uma AD, listo nas Differences from the source e atualizo os frames o2-a, a1-a e a2-a para desenhar os controles nativos." - pop-ups, barra dos Ajustes e chevron nativos (AD-093)
**Review:** sent at 6db2688
**Fix pass:** done - F1: the onboarding counts as open for its window's whole life (`OnboardingWindowPresence`, Capture), not `isVisible`, so a minimized first run still only comes forward (deminiaturized) for shortcuts and Services, a second A1 "Abrir…" brings the open window forward and an older window's close clears nothing; F2: first-run O2 "Continuar" goes through `StudyLanguages.choose(native:study:picks:)`, which archives the rows this onboarding created and then replaced and gives rows that existed before their own `archivedAt` back (6 tests reproduce both probes); visual rows fixed: 文A glyph from the canvas in O1, O3 and the O5 mock and the two-row keyboard glyph in O4 (`OnboardingGlyph`), O1 line break, grey O2 arrow, O3 note at 400 pt, one space in the O5 date, switches `.small` (32×18) in O5 and A1, A1 "Horário" as an 80 pt bordered centred field, A2 study names in regular weight and Recursos rows 41 pt (A2 window 654 → 684). The rows left for the author's decision (native AppKit sizing): O2 pop-up widths (rows 3, 4), the Settings toolbar spacing (rows 12, 16) and the remaining A1/A2 height it causes (rows 15, 19), the A2 pop-up chevron (row 20), were settled by AD-093 (keep the native controls; canvas synced: `o2-a`, `a1-a`, `a2-a` draw them); P0 layout (row 21) still cannot be drawn off-screen
**Break the plan:** round 1 - critical: 0, high: 3 - (H1) store do SwiftData falhando ou apagado deixava o onboarding concluído sem `StudyLanguage` e sem caminho de volta: criterion 58 volta ao O1 quando não há idioma ativo válido, e o Must never "Perder dados" cita o caso; (H2) a tag gravada dependia do formato de `supportedLanguages`, que muda entre versões do macOS (só verificado no 27.2.1), e o `bcp47Tag` descarta a escrita (zh simplificado e tradicional colidiriam): a door 2 passa a ser `LanguageTag.canonical`, uma regra fixa que não depende da lista do sistema e é usada também ao gravar e filtrar o histórico (criteria 6, 59); (H3) "Pular" no O5 aplicava o interruptor ligado e registrava o login: "Pular" conclui sem tocar no item de login (criteria 25, 27). Também entrou `HistoryStoreLocation` (usa `SchemaV1`) em shared code

## Problem

O Verbula só traduz um par fixo no código: nativo português (pt-BR), estudo inglês (AD-010, `LanguagePair.phase1a`, usado em `AppShell.swift:28`, `AppShell.swift:53`, `StatusItemController.swift:48` e `Triggers.swift:20`). Quem estuda outro idioma, ou fala outro idioma nativo, não consegue usar o app. Ninguém consegue estudar dois idiomas ao mesmo tempo (F1.4). O submenu "Idioma de estudo" do P0 lista só Inglês e "Gerenciar idiomas…" não faz nada. O seletor no topo da janela principal tem uma seta sem ação. Na primeira abertura não há boas-vindas, nem escolha de idioma, nem explicação do que funciona no par (F1.1–F1.3). Os atalhos só aparecem em Ajustes › Atalhos, e "abrir ao iniciar a sessão" não existe. As abas Geral (A1) e Idiomas (A2) estão desabilitadas (AD-013). É o que falta para a fase 1 cumprir o F1 do PRD. A evidência é o próprio código e o PRD (`PRD.md`, F1 e Onboarding). O PRD não dá números de uso.

Quando a 1c estiver pronta, a primeira abertura mostra o onboarding O1–O5. Nele o autor escolhe o idioma nativo e o de estudo entre os pares que o macOS traduz, vê o que funciona no par, baixa os modelos, testa os atalhos e escolhe abrir ao iniciar a sessão. Depois disso, P1, P4, OCR e histórico usam o par escolhido. Em Ajustes › Idiomas ele troca o nativo, adiciona e arquiva idiomas de estudo e vê os recursos de cada par. No P0 e na janela principal, troca o idioma ativo. Em Ajustes › Geral, liga ou desliga a abertura no login e revê o onboarding.

## Must never

| Must never | Mechanism | Criterion |
| --- | --- | --- |
| Perder dados ("Histórico ou idiomas de estudo somem ao atualizar o app (schema novo do SwiftData), ao trocar o nativo, ao arquivar ou ao rever o onboarding.") | Door 1: `SchemaV2` só acrescenta a entidade `StudyLanguage`; `VerbulaMigrationPlan` ganha um estágio leve V1→V2 e o `TranslationRecord` não muda. Um teste grava um store com `SchemaV1` em disco, abre com o plano V2 e confere todos os registros. As regras de `StudyLanguages` (Translate) só criam ou marcam `archivedAt`; nenhum caminho apaga `StudyLanguage` ou `TranslationRecord`. Testes de troca de nativo, arquivar, desarquivar e rever o onboarding conferem as contagens antes e depois. Se o store não abre ou volta vazio, `OnboardingProgress` não considera o onboarding concluído sem um `StudyLanguage` ativo válido, e o app volta ao O1 (criterion 58) | 3, 4, 10, 38, 41, 51, 55, 58 |
| Permissão no onboarding ("O onboarding pede Acessibilidade, Gravação de Tela ou notificações, ou lê a tela/seleção (no O4 inclusive).") | `OnboardingShortcutRule` (Capture) decide o que cada atalho faz enquanto o onboarding está aberto: `.openPanel` → abrir o P1 no O4 e nada nos outros passos; `.translateSelection` e `.captureScreen` → só confirmar. `Triggers` consulta a regra antes do `PermissionGate`. O teste de varredura de código (AD-020, `GestureOnlyTests`) passa a proibir também `PermissionGate`, `UNUserNotificationCenter` e `requestAuthorization` nos arquivos `Verbula/Onboarding/` | 20, 21, 22, 26 |
| Iniciar sozinho sem querer ("O app fica registrado para abrir ao iniciar a sessão com o interruptor desligado, ou o build de desenvolvimento e o de lançamento se registram juntos sem você ver.") | `LoginItemRule` (Capture) recebe o estado do sistema por protocolo (`LoginItemService`, com `SMAppService.mainApp` no app). Só chama `register()` quando o interruptor está ligado no "Concluir" do O5 ou quando é ligado no A1. "Pular" no O5 não chama nada. Interruptor desligado chama `unregister()`. O padrão do O5 sai de `LoginItemRule.defaultOn(isDevelopmentBuild:)`: `false` no bundle `.dev`. Os interruptores mostram o `status` do sistema (ligado só em `.enabled`) | 24, 27, 28, 29, 47 |
| Traduzir no par errado ("Depois de trocar o idioma ativo, o P1/P4 ou o histórico ainda usam o par anterior (tradução, OCR ou registro gravado no par errado).") | O par ativo tem uma fonte só, `StudyLanguages.activePair`. A troca passa por `TranslationController.setPair(_:)`, que primeiro chama o gancho de gravação (o `HistoryRecorder` grava a tradução concluída com a direção em que foi feita), depois descarta respostas em voo e esvazia o painel. `CaptureRecognition` lê o par do controller na hora de reconhecer. `Triggers` refaz `CaptureAvailability` e o registro do ⌃⌥C. O J4 filtra por `activePair`. Teste com tradução concluída, troca e resposta atrasada | 33, 34, 35, 36 |
| (da 1a e 1b) Texto sair do Mac, ler sem o seu gesto, captura no disco | Mecanismos da 1a e da 1b, sem mudança; nenhuma chamada de rede nova (`NoNetworkTests` continua valendo) | 57 |

## External behavior

| Behavior relied on | Verified by | Evidence |
| --- | --- | --- |
| `LanguageAvailability().supportedLanguages` devolve 47 idiomas com variantes regionais (`en`, `en-AU`, `en-GB`…, `es`, `es-MX`…, `pt`, `pt-PT`, `zh`, `zh-HK`, `zh-TW`, `ar-AE`, `ar-SA`…). O português do Brasil vem como `pt`, sem região | sandbox | 2026-12-18, `/tmp/v1c-spike/caps.swift` no macOS 27.2.1: "supportedLanguages: 47 ar-AE,ar-SA,da,de,de-AT,de-CH,en,en-AU,…,pt,pt-PT,…,zh,zh-HK,zh-TW" |
| `status(from:to:)` dá `unsupported` entre variantes do mesmo idioma (`en`→`en-GB`); de `pt-BR` para os outros 46 deu `installed` neste Mac | sandbox | mesmo teste: "en->en-GB: unsupported"; "from pt-BR: … en=installed … ja=installed" |
| `supportedLanguages` não responde se a thread principal estiver bloqueada (a sonda com `DispatchSemaphore` travou por mais de 2 min; com `dispatchMain()` respondeu na hora) | sandbox | mesmo teste, duas rodadas em 2026-12-18; no app, a leitura é `async` com o run loop principal livre |
| `RecognizeTextRequest().supportedRecognitionLanguages` lê 33 idiomas (en, fr, it, de, es, pt, zh, zh-TW, ko, ja, ru, uk, th, ar-SA, tr, id, cs, da, nl, no, nb, ms, pl, ro, sv, fi, hi…) | sandbox | mesmo teste, linha "vision:" |
| `NLTagger.availableTagSchemes(for: .word, language:)` inclui `.lemma` só para en, pt, es e fr entre en, pt, es, ja, ko, de, it, fr, zh-Hans, ru, nl, sv, ar, hi | sandbox | mesmo teste, linhas "lemma …" |
| `SystemLanguageModel.default.availability` = `available` neste Mac; `supportsLocale` = true para en, pt-BR, es, ja, nl, sv | sandbox | mesmo teste, linhas "FM …"; o app checa em tempo de execução (macOS 26+) |
| `AVSpeechSynthesisVoice.speechVoices()` lista só vozes instaladas (39 idiomas neste Mac); não há API para saber se um idioma tem voz para baixar | sandbox + doc | mesmo teste, linha "voices:"; https://developer.apple.com/documentation/avfaudio/avspeechsynthesisvoice/speechvoices() |
| `open "x-apple.systempreferences:com.apple.Localization-Settings.extension"` abre Ajustes do Sistema em "Idioma e Região", onde fica o botão dos idiomas de tradução | sandbox | 2026-12-18: `open` devolveu 0 e a janela aberta foi "Language & Region"; o app foi fechado depois |
| `SMAppService.mainApp.register()`/`unregister()` liga e desliga a abertura no login de um app fora da App Store; `status` dá `.enabled`, `.notRegistered`, `.requiresApproval` (desligado pelo usuário em Ajustes do Sistema › Itens de Início) ou `.notFound`. Registrar faz o macOS mostrar a notificação de itens em segundo plano adicionados | doc | https://developer.apple.com/documentation/servicemanagement/smappservice e `…/smappservice/status-swift.enum`; numa ferramenta de linha de comando, `status` = 3 (`.notFound`). Criterion 27 verifica no app |
| `TranslationSession.prepareTranslation()` mostra o pedido de download do sistema para o par (F1.3) | doc | https://developer.apple.com/documentation/translation/translationsession/preparetranslation() - é o mesmo caminho do "Baixar" do P1 (1a, criterion 17, `TranslationController.swift:173`); criterion 15 verifica no O3 |
| Atalhos do `KeyboardShortcuts` 3.1.0 disparam com uma janela do próprio app em foco, e o `Recorder` pausa os atalhos enquanto grava | doc | README do pacote, https://github.com/sindresorhus/KeyboardShortcuts; o A3 da 1b já usa o `Recorder` (AD-017, AD-048) |

## Shape

Reaproveita o `TranslationController`, o `HistoryStore` e o `VerbulaMigrationPlan` (door 2 da 1a). Também reaproveita o `LanguageCapabilities`, o `TextRecognizer.supportsCapture`, o `KeyboardShortcuts.Recorder` do A3, a janela de Ajustes da AD-040 e o "Baixar" do P1. Nada disso é duplicado. As regras que mudam um resultado ficam no `VerbulaKit` e rodam com `swift test` (AD-002): a lista de idiomas (Q13), os pares oferecidos, criar, arquivar e desarquivar, a troca de nativo, o par ativo, o estado de cada recurso, o fluxo do onboarding, o que os atalhos fazem durante o onboarding e o item de login. O app só liga AppKit e SwiftUI a essas regras.

1. abrir o app -> `AppShell` (exists) lê `OnboardingProgress` (new, Translate; `UserDefaults`, door 3). Se o onboarding nunca foi concluído, abre `OnboardingWindowController` (new, `Verbula/Onboarding/`) no O1. Nesse caso, o P0, os atalhos fora do O4 e o Serviços só trazem a janela do onboarding para a frente
2. O2 -> `LanguageCatalog` (new, Capabilities) monta a lista de idiomas a partir de `supportedLanguages` (Q13). O nativo começa no idioma do sistema e a lista de estudo mostra só os pares que `LanguageCapabilities` não dá como `unsupported`
3. O2 "Continuar" -> `StudyLanguages` (new, Translate) busca ou cria o `StudyLanguage` (nativo, estudo), desarquiva se preciso e grava como ativo (door 1, door 3)
4. O3 -> `PairFeatures` (new, Capabilities) junta o estado de tradução, OCR, lematização, IA e voz do par ativo. "Baixar modelos de tradução" chama `prepareTranslation()` por um `.translationTask` da própria view (AD-009)
5. O4 -> `Triggers` (exists) recebe os atalhos e pergunta a `OnboardingShortcutRule` (new, Capture). O ⌃⌥T abre o P1, e o ⌃⌥S e o ⌃⌥C só mostram a confirmação
6. O5 "Concluir" -> `LoginItemRule` (new, Capture) registra ou tira o item de login, e `OnboardingProgress` marca o onboarding como concluído. O app passa a funcionar como na 1b, com o par ativo
7. trocar o idioma ativo (submenu do P0, seletor da janela principal) -> `StudyLanguages` (new). O `TranslationController.setPair` grava a tradução concluída e esvazia o painel. `Triggers` refaz a `CaptureAvailability` e o ⌃⌥C, o J4 filtra pelo novo par e o P0 refaz o submenu
8. A2 -> nativo, "+", "−"/"Arquivar" e recursos -> `StudyLanguages` (new) e `PairFeatures` (new). "Abrir Ajustes do Sistema" abre "Idioma e Região"
9. A1 -> interruptor de login -> `LoginItemRule` (new). "Abrir…" -> `OnboardingWindowController` no modo rever (fechar não sai do app)

```mermaid
flowchart LR
    A["1. AppShell (exists)"] -->|nunca concluído| O["1. OnboardingWindowController (new)"]
    A -->|concluído| U["uso diário da 1b"]
    O --> O2["2. O2 · LanguageCatalog (new)"]
    O2 -->|3. Continuar| S["StudyLanguages (new) · SwiftData door 1 · ativo door 3"]
    O --> O3["4. O3 · PairFeatures (new)"]
    O --> O4["5. O4 · Triggers (exists) + OnboardingShortcutRule (new)"]
    O --> O5["6. O5 · LoginItemRule (new)"]
    O5 -->|Concluir| U
    P0["7. P0 / janela principal"] -->|trocar ativo| S
    S -->|7. activePair| T["TranslationController.setPair (exists)"]
    S -->|7.| C["Triggers · CaptureAvailability (exists)"]
    S -->|7.| J["J4 · HistoryList (exists)"]
    A2["8. A2"] --> S
    A1["9. A1"] --> O5
    A1 -->|Abrir…| O
```

**Changes underneath**

| Front | What changes |
| --- | --- |
| domain | `LanguagePair` era uma constante (`LanguagePair.phase1a`, AD-010); agora vem do `StudyLanguage` ativo e muda em tempo de execução. Quem lê hoje: `AppShell.swift:28`, `:53`, `StatusItemController.swift:48`, `Triggers.swift:20`, `PanelController.swift:45` (`CaptureRecognition`), `TranslationPanelView.swift:52-53, 206`, `CapturePanelView.swift:293`, `MainWindowView.swift`, `HistoryView.swift`, `HistoryFormatting.swift:62`, `StatusMenu.swift:14` |
| stored data | `SchemaV2` acrescenta `StudyLanguage` com migração leve. O `TranslationRecord` não muda e nada precisa de backfill. O histórico existente aparece quando o par ativo for Português (Brasil) → Inglês, porque as tags gravadas são `pt-BR` e `en` (criterion 38) |
| readers | P1 e P4 (direção, banner do modelo, OCR), J4 (filtro e bloco do idioma), P0 (título e submenu), `CaptureAvailability` (item "Capturar da tela" e ⌃⌥C) |
| shared code | `TranslationController.pair`: de `let` para `private(set) var` com `setPair(_:)`. Quem chama (`grep -rn "controller.pair\|\.pair\b" Verbula VerbulaKit/Sources`): `TranslationPanelView.swift`, `CapturePanelView.swift`, `PanelController.swift:45`, `TranslationController` (direção e detector) - criteria 33, 34. `CaptureRecognition.init(pair:)` passa a ler o par do controller (`PanelController.swift:45`) - criterion 35. `StatusMenu.make(pair:…)` passa a receber a lista e o ativo (`StatusItemController.swift:48`) - criterion 30. `MainWindowController.init(pair:)`/`MainWindowView`/`HistoryView` passam a observar o par ativo (`AppShell.swift:53`) - criterion 36. `SettingsTab.isEnabled` habilita `.general` e `.languages` (`SettingsWindowController.swift:34`) - criteria 42, 49. `SettingsWindowController.show()` passa a aceitar a aba (`AppShell.showSettings`, `VerbulaApp.swift` ⌘,) - criterion 50. `GestureOnlyTests` ganha a varredura do onboarding - criterion 26. `HistoryStoreLocation.makeContainer`/`makeInMemoryContainer` usam `Schema(versionedSchema: SchemaV1.self)` (`HistoryStoreLocation.swift:30,40`) e passam para `SchemaV2` (`AppShell.makeHistoryContainer`, `HistoryStoreTests`, `SessionStorageTests`) - criterion 3. `HistoryRecorder.record` grava `LanguageTag.canonical` no lugar de `bcp47Tag`, e `HistoryList.entries(in:)` e `HistoryRule` comparam pela tag canônica (`HistoryRecordingTests`, `HistoryListTests`); `Locale.Language.bcp47Tag` sai - criterion 59. `Triggers` ganha `intercept` e `updateCapture(for:)` (o ⌃⌥C passa a ser registrado com o primeiro par, não no início), `StatusItemController` ganha `setMode(.settingUp/.ready)`, e o par ativo chega a eles só por `AppShell.use(_:)` (AD-074, AD-075). A ordem da lista de idiomas é a de adição (AD-073). Na primeira abertura, o par do O2 vai para o `TranslationController` e o `Triggers.updateCapture` antes do O5, para o O4 (AD-076). A validação do `KeyboardShortcuts.Recorder` do A3 vira `ShortcutAction.validate(_:)`, usada também pelo O4 (`ShortcutsSettingsView.swift`) - criterion 19. Trocar o par com o painel aberto passa por `PanelController.activePairChanged()`, o ⌃⌥C de um par sem OCR sai com `KeyboardShortcuts.disable` e o `CaptureRecognition` lê o par a cada reconhecimento (AD-080); `StudyLanguages.changeNative(to:pairSupported:)` e `add(native:study:)` (AD-081); o P0 e o seletor da janela saem do mesmo `StudyMenu`, e o `AppShell` observa `StudyLanguages` (AD-082) |

```mermaid
erDiagram
    StudyLanguage ||..o{ TranslationRecord : "mesmo par de tags (sem relação gravada)"
```

New: a entidade `StudyLanguage`, sem relação gravada com `TranslationRecord`; o histórico continua filtrado pelas tags do par. One-way constraints: (`nativeLanguage`, `studyLanguage`) único (door 1).

```mermaid
stateDiagram-v2
    [*] --> Primeira: app aberto, onboarding nunca concluído
    Primeira --> Primeira: O1..O5, Voltar/Continuar/Pular
    Primeira --> [*]: fechar a janela ou ⌘Q (sai do app)
    Primeira --> Concluido: Concluir (aplica o login) ou Pular (não toca no login) no O5
    Concluido --> Primeira: abrir sem StudyLanguage ativo válido (store falhou ou foi apagado)
    Concluido --> Revendo: A1 "Abrir…"
    Revendo --> Concluido: fechar a janela ou Concluir
    state StudyLanguage {
        [*] --> Ativo: O2 Continuar / "+" no A2
        Ativo --> NaLista: outro idioma ativado
        NaLista --> Ativo: P0 / seletor da janela
        NaLista --> Arquivado: "−" ou "Arquivar"
        Ativo --> Arquivado: "−" ou "Arquivar" (o primeiro da lista vira ativo)
        Arquivado --> NaLista: "+" no A2
        Arquivado --> Ativo: O2 no modo rever
        NaLista --> Oculto: nativo trocado
        Ativo --> Oculto: nativo trocado
        Oculto --> NaLista: nativo volta
    }
```

## Surface

None - nothing consumed outside. O item "Traduzir com Verbula" do Serviços (1b) não muda de assinatura.

## Landing

| One-way door | Literal shape | Alternative rejected |
| --- | --- | --- |
| 1. Schema V2 com `StudyLanguage` | `enum SchemaV2: VersionedSchema { versionIdentifier = Schema.Version(2, 0, 0); models = [TranslationRecord.self, StudyLanguage.self] }`; `StudyLanguage` aninhado no enum, como `SchemaV1.TranslationRecord`: `enum SchemaV2 { @Model public final class StudyLanguage { #Unique<StudyLanguage>([\.nativeLanguage, \.studyLanguage]); var id: UUID; var nativeLanguage: String; var studyLanguage: String; var createdAt: Date; var archivedAt: Date? } }` e `public typealias StudyLanguage = SchemaV2.StudyLanguage`; a classe aninhada nunca muda depois de lançada: a fase 2a define `SchemaV3.StudyLanguage` com a relação `words` (AD-063), senão V2 e V3 ficam com o mesmo checksum e o app fecha ao abrir o store, com as tags de `LanguageCatalog` (door 2). `VerbulaMigrationPlan.schemas = [SchemaV1.self, SchemaV2.self]`, `stages = [.lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self)]`. `TranslationRecord` sem mudança e sem relação | Lista de idiomas em `UserDefaults`: a fase 2 precisa relacionar `WordEntry` a `StudyLanguage` no SwiftData (PRD, Modelo de dados). Relação `TranslationRecord → StudyLanguage`: exige backfill e ligaria o histórico a um par arquivado ou oculto |
| 2. Tag gravada de cada idioma | `LanguageTag.canonical(_ language: Locale.Language) -> String` (Capabilities), uma regra fixa que não lê a lista do sistema: o código do idioma; para `pt`, `pt-BR`, ou `pt-PT` quando a região é PT; para `zh`, `zh-Hans`, ou `zh-Hant` quando a escrita (ou a região TW, HK ou MO) é tradicional. Ex.: `en`, `en-US`, `en_GB` → `en`; `pt`, `pt-BR`, `pt_BR` → `pt-BR`; `pt-PT` → `pt-PT`; `zh`, `zh_CN`, `zh-Hans` → `zh-Hans`; `zh-TW`, `zh-HK`, `zh-Hant` → `zh-Hant`; `ar-AE`, `ar-SA`, `ar` → `ar`. `StudyLanguage` grava essa tag; o `HistoryRecorder` passa a gravar a mesma tag nos registros novos (igual ao `bcp47Tag` de hoje para `en` e `pt-BR`) e o `HistoryList` compara pela tag canônica. As APIs do sistema recebem a variante da lista atual que tem essa tag (`LanguageCatalog.systemLanguage(for:)`) | Gravar `bcp47Tag` ou `minimalIdentifier` da variante da lista: depende do formato de `supportedLanguages`, que muda entre versões do macOS (break round, H2). A tag gravada mudaria com uma atualização, duplicaria pares e dividiria o histórico. O `bcp47Tag` também descarta a escrita, e os dois chineses colidiriam |
| 3. Preferências em `UserDefaults` | `studyLanguage.activeID` (UUID em texto) e `onboarding.completedVersion` (Int, `1` ao concluir; a fase 2 pode usar `2` para mostrar só o O6) | Guardar o ativo no SwiftData: ficaria uma flag `isActive` em todas as linhas, que precisa ser mantida única sem constraint |

- Nothing else in this change is hard to reverse

## Criteria

### S1: Primeira abertura escolhe o par (P1)

Numa instalação sem onboarding concluído, o O1 e o O2 escolhem o par, e o P1 e o J4 passam a usar esse par.

**Acceptance Criteria**

1. WHEN o app abre e `onboarding.completedVersion` não existe THEN o sistema SHALL mostrar o O1 numa janela fixa de 620×460, centralizada e em foco, como em `.specs/features/phase-1c-onboarding-languages/captures/o1-a.png`, com 5 indicadores de passo (AD-012). "Voltar" fica desabilitado no O1
2. WHILE o onboarding da primeira abertura não foi concluído, WHEN o autor fecha a janela (botão vermelho, ⌘W) ou usa ⌘Q THEN o sistema SHALL encerrar o app sem marcar o onboarding como concluído, e a próxima abertura SHALL mostrar o O1 de novo (Q2)
3. WHEN o app abre com um store gravado pela `SchemaV1` THEN o sistema SHALL migrar para a `SchemaV2` mantendo cada `TranslationRecord` com todos os campos iguais
   - store V1 com 3 registros (`en`→`pt-BR`, `pt-BR`→`en`, origem `capture` com app) → os 3 registros iguais depois de abrir; store vazio → abre sem erro e sem idiomas
4. IF a migração falhar THEN o sistema SHALL manter o comportamento da 1a (histórico em memória e registro no log, issue #5), sem apagar o arquivo do store
5. WHEN o autor usa "Continuar" no O1 THEN o sistema SHALL mostrar o O2 como em `captures/o2-a.png`, com o idioma nativo no idioma do sistema e o idioma de estudo em "Escolha…". "Continuar" fica desabilitado e a linha verde do par fica oculta até haver um idioma de estudo (Q8)
6. The `LanguageCatalog` SHALL montar uma entrada por tag canônica (door 2) a partir de `supportedLanguages`, em ordem alfabética do nome no idioma da interface (Q13). Só ficam separadas Português (Brasil)/Português (Portugal) e Chinês (simplificado)/Chinês (tradicional). A variante do sistema usada nas APIs é a sem região; sem ela, a da região padrão do idioma, ou a primeira em ordem alfabética
   - `en, en-AU, en-GB, en-IN` → "Inglês" `en` (sistema `en`); `pt, pt-PT` → "Português (Brasil)" `pt-BR` (sistema `pt`) e "Português (Portugal)" `pt-PT`; `zh, zh-HK, zh-TW` → "Chinês (simplificado)" `zh-Hans` e "Chinês (tradicional)" `zh-Hant` (sistema `zh-TW`); `ar-AE, ar-SA` → "Árabe" `ar` (sistema `ar-AE`); o formato com região `en_US, en_GB, pt_BR, zh_CN, zh_TW` → as mesmas tags `en`, `pt-BR`, `zh-Hans`, `zh-Hant`; os 47 do teste de 2026-12-18 → 31 entradas
7. The O2 SHALL listar como idioma de estudo só as entradas diferentes do nativo cujo par não é `unsupported` em nenhuma direção (F1.1)
   - nativo Português (Brasil): Inglês aparece, Português (Portugal) aparece se o par for suportado e Português (Brasil) não aparece; estado `unsupported` numa das direções → não aparece
8. WHEN o idioma do sistema não está no `LanguageCatalog` THEN o O2 SHALL começar com o nativo também em "Escolha…", e "Continuar" SHALL ficar desabilitado até os dois estarem escolhidos
   - sistema `en-BR` → nativo "Inglês"; sistema `pt-BR` → "Português (Brasil)"; sistema `pt-PT` → "Português (Portugal)"; sistema `ca` (fora da lista) → "Escolha…"
9. WHEN o autor troca o nativo no O2 para o idioma de estudo escolhido THEN o sistema SHALL voltar o idioma de estudo para "Escolha…"
10. WHEN o autor usa "Continuar" no O2 com o par escolhido THEN o sistema SHALL buscar ou criar o `StudyLanguage` (nativo, estudo), tirar o `archivedAt` se houver, gravá-lo como ativo e mostrar o O3
    - par novo → 1 linha criada; mesmo par uma segunda vez → nenhuma linha nova; par arquivado → a mesma linha volta sem `archivedAt`
11. WHILE o par ativo é Português (Brasil) → Inglês THEN o P1, o P4 e o J4 SHALL funcionar como na 1b, e o histórico gravado antes da 1c SHALL aparecer no J4 (Q9; supersede AD-010)
12. WHEN o autor usa "Voltar" num passo THEN o sistema SHALL mostrar o passo anterior com as escolhas feitas

### S2: Onboarding completo O3–O5

O onboarding mostra o que funciona no par, baixa os modelos, testa os atalhos e configura o login, e termina no O5.

**Acceptance Criteria**

13. WHEN o autor chega ao O3 THEN o sistema SHALL mostrar o título "O que funciona em <nativo> → <estudo>" e as cinco linhas de `captures/o3-a.png`, cada uma com o estado de `PairFeatures` para o par ativo
14. The `PairFeatures` SHALL dar um estado para cada recurso:
    - Tradução: "Disponível" se as duas direções são `installed`; "Precisa baixar" se alguma é `supported`
    - Captura da tela (OCR): "Disponível" se `TextRecognizer.supportsCapture(for:)` é verdadeiro (a mesma regra do ⌃⌥C, 1b criterion 27); senão "Indisponível"
    - Forma de dicionário: "Disponível" se o `NLTagger` tem `.lemma` para o idioma de estudo; senão "Indisponível". Ex.: inglês → Disponível; alemão → Indisponível (teste de 2026-12-18)
    - Explicações com IA: "Disponível" no macOS 26+ com `SystemLanguageModel.default.availability == .available` e `supportsLocale` para o nativo e o estudo; "Indisponível" nos outros casos (macOS 15, Mac sem Apple Intelligence, idioma sem suporte)
    - Pronúncia: "Disponível" se `LanguageCapabilities.hasVoice(for: estudo)`; senão "Precisa baixar"
15. WHEN o autor usa "Baixar modelos de tradução" no O3 THEN o sistema SHALL pedir o download do par pelo fluxo do sistema (`prepareTranslation()`, F1.3). Quando o fluxo termina, o sistema SHALL ler o estado de novo e mostrar "Disponível" se os modelos foram instalados
16. WHILE a Tradução do par está "Disponível" THEN o O3 SHALL esconder "Baixar modelos de tradução" e "Baixar depois"
17. WHEN o autor usa "Baixar depois", "Pular" ou "Continuar" no O3 THEN o sistema SHALL mostrar o O4 sem baixar nada
18. WHILE "Explicações com IA" está "Indisponível" porque o Mac não tem Apple Intelligence ou o macOS é anterior ao 26 THEN o O3 SHALL mostrar a nota "Este Mac não tem Apple Intelligence: as explicações geradas e o modo Escrever ficam de fora. Tradução, captura, dicionário e revisão funcionam."; nos outros casos a nota não aparece
19. WHEN o autor chega ao O4 THEN o sistema SHALL mostrar `captures/o4-a.png`: os três atalhos atuais em `KeyboardShortcuts.Recorder`, com o mesmo comportamento do A3 (conflitos pelo alerta do pacote, AD-017, AD-048), e a área "Experimente agora: pressione um atalho"
20. WHILE o O4 está visível, WHEN o autor aperta o atalho de abrir o painel THEN o sistema SHALL abrir o P1 e mostrar na área "<atalho> funcionou: o painel abriu" (Q3)
21. WHILE o O4 está visível, WHEN o autor aperta o atalho de traduzir a seleção ou o de capturar da tela THEN o sistema SHALL mostrar "<atalho> funcionou: traduz o texto selecionado" ou "<atalho> funcionou: captura uma área da tela", sem ler a seleção, sem capturar a tela e sem mostrar o P5 nem pedido do sistema (Q3)
22. WHILE o onboarding da primeira abertura está aberto e o passo não é o O4, WHEN o autor aperta qualquer atalho do Verbula, usa o Serviços "Traduzir com Verbula" ou abre o P0 THEN o sistema SHALL trazer a janela do onboarding para a frente e não fazer mais nada. O P0 mostra só o item "Continuar a configuração…" e "Sair do Verbula"
23. WHEN o autor chega ao O5 THEN o sistema SHALL mostrar `captures/o5-a.png` com "Concluir" no lugar de "Continuar" (AD-012). "Lembrete diário de revisão" fica desabilitado e desligado (AD-013)
24. WHEN o O5 aparece na primeira abertura THEN "Abrir ao iniciar a sessão" SHALL começar ligado no build de lançamento e desligado no build Dev (Q14). No modo rever, começa no estado real do sistema (ligado só com `status == .enabled`)
25. WHEN o autor usa "Concluir" no O5 THEN o sistema SHALL aplicar o interruptor (criterion 27); WHEN usa "Pular" no O5 THEN SHALL deixar o item de login como está, sem `register()` nem `unregister()`. Nos dois casos o sistema SHALL gravar `onboarding.completedVersion = 1`, fechar a janela e iniciar o app como na 1b com o par ativo: P0 completo, atalhos e Serviços
26. The sistema SHALL ter um teste de varredura que falha se um arquivo de `Verbula/Onboarding/` citar `PermissionGate`, `PermissionPromptController`, `SelectionReader`, `CaptureFlow`, `UNUserNotificationCenter` ou `requestAuthorization`
27. WHEN o interruptor "Abrir ao iniciar a sessão" é aplicado ligado THEN o sistema SHALL chamar `register()`; WHEN é aplicado desligado THEN SHALL chamar `unregister()`. Com ele desligado, `register()` nunca é chamado
    - O5 ligado + Concluir → `register()` uma vez; O5 desligado + Concluir → `unregister()`, nenhum `register()`; O5 ligado + Pular → nenhuma chamada; fechar o modo rever sem Concluir → nenhuma chamada
28. IF `register()` falha ou devolve `.requiresApproval` THEN o sistema SHALL mostrar o interruptor desligado e abrir Ajustes do Sistema › Itens de Início (`SMAppService.openSystemSettingsLoginItems()`)
29. The `LoginItemRule.defaultOn` SHALL ser `false` quando o bundle termina em `.dev` e `true` nos outros casos

### S3: Vários idiomas de estudo e troca do ativo

O A2 gerencia os idiomas de estudo, e o P0 e a janela principal trocam o idioma ativo. Tudo o que traduz passa a usar o novo par.

**Acceptance Criteria**

30. The submenu "Idioma de estudo: <ativo>" do P0 SHALL listar os idiomas de estudo não arquivados do nativo atual, com ✓ no ativo, um separador e "Gerenciar idiomas…", como em `captures/p0-a.png` (F1.5)
31. WHEN o autor escolhe outro idioma no submenu do P0 ou no seletor da janela principal THEN o sistema SHALL torná-lo o ativo e atualizar o título do P0, o bloco da barra lateral e o J4
32. WHEN o autor clica no bloco do idioma no topo da barra lateral da janela principal THEN o sistema SHALL abrir um menu com os mesmos itens do submenu do P0 (Q7)
33. WHEN o idioma ativo muda com uma tradução concluída no P1 ou no P4 THEN o sistema SHALL gravar essa tradução no histórico com as línguas em que foi feita, antes de trocar o par
34. WHEN o idioma ativo muda THEN o P1 e o P4 SHALL esvaziar, descartar respostas em voo e usar o novo par na próxima tradução e no banner do modelo
    - resposta do par antigo que chega depois da troca → descartada, não aparece nem é gravada
35. WHEN o idioma ativo muda THEN o sistema SHALL decidir de novo se o OCR lê o par. Sem suporte, "Capturar da tela" sai do P0 e do J4 e o ⌃⌥C deixa de responder; com suporte, os dois voltam. O OCR SHALL reconhecer com as línguas do novo par
36. The J4 SHALL mostrar só os registros do par ativo, em qualquer direção (a regra `HistoryList.entries(in:)` da 1a), e trocar a lista quando o ativo muda
37. WHEN o autor abre Ajustes › Idiomas THEN o sistema SHALL mostrar `captures/a2-a.png`: o nativo atual, a lista de idiomas de estudo não arquivados desse nativo, cada um com "<n> palavras · <n> para hoje" (0 e 0 na 1c, Q4), e a seção "Recursos: <nativo> → <estudo>" do idioma selecionado com os estados de `PairFeatures`. Os rótulos são "Disponível", "Precisa baixar", "Indisponível neste Mac" (IA indisponível por causa do Mac ou do macOS) e "Indisponível" (idioma sem suporte)
38. WHEN o autor troca o idioma nativo no A2 THEN o sistema SHALL, para cada idioma de estudo não arquivado do nativo anterior, buscar ou criar o par (novo nativo, estudo), pulando o estudo igual ao novo nativo e os pares sem suporte. O ativo passa a ser o par do mesmo estudo, ou o primeiro da lista. Os pares do nativo anterior ficam guardados sem mudança (Q1)
    - pt-BR com [en, es] → en com [es] (en pulado), ativo es; voltar a pt-BR → [en, es] de novo, as mesmas linhas, com o ativo de antes da volta se ainda existir; nenhuma linha apagada
39. The seletor de nativo do A2 SHALL desabilitar o idioma que é o único estudo da lista, para a troca nunca deixar a lista vazia
40. WHEN o autor usa "+" no A2 THEN o sistema SHALL abrir um menu com as entradas do `LanguageCatalog` que formam par suportado com o nativo, sem as que já estão na lista. Escolher uma adiciona o idioma, ou desarquiva se ele estiver arquivado, e o seleciona na lista sem torná-lo ativo (Q5)
41. WHEN o autor usa "−" ou "Arquivar" com um idioma selecionado THEN o sistema SHALL gravar `archivedAt` e tirar o idioma do A2, do P0 e do seletor da janela. O histórico fica guardado. Se ele era o ativo, o primeiro da lista vira ativo (Q6)
42. WHILE a lista tem um idioma só THEN "−" e "Arquivar" SHALL ficar desabilitados
43. WHEN o autor seleciona uma linha da lista do A2 THEN o sistema SHALL trocar só a seção "Recursos" para esse par, sem mudar o idioma ativo (Q5)
44. WHEN o autor usa "Abrir Ajustes do Sistema" em "Modelos de tradução" THEN o sistema SHALL abrir Ajustes do Sistema em Idioma e Região (`x-apple.systempreferences:com.apple.Localization-Settings.extension`)
45. WHEN o autor usa "Gerenciar idiomas…" no P0 ou no seletor da janela THEN o sistema SHALL abrir os Ajustes na aba Idiomas

### S4: Ajustes › Geral e rever o onboarding

O A1 liga e desliga a abertura no login e reabre o onboarding sem tirar nada.

**Acceptance Criteria**

46. WHEN o autor abre Ajustes › Geral THEN o sistema SHALL mostrar `captures/a1-a.png`. "Mostrar o contador no ícone", "Lembrete diário" e "Horário" ficam desabilitados (AD-013), com os padrões do PRD: contador ligado, lembrete desligado, 19:00. O texto de "Rever o onboarding" é "Mostra de novo os cinco passos da primeira abertura" (Q11)
47. WHEN o autor muda "Abrir ao iniciar a sessão" no A1 THEN o sistema SHALL aplicar na hora (criterion 27). WHEN a janela de Ajustes volta a ficar ativa THEN SHALL ler o `status` de novo
48. WHEN o autor usa "Abrir…" em "Rever o onboarding" THEN o sistema SHALL abrir o O1 com os valores atuais: no O2, o nativo e o idioma de estudo ativo; no O4, os atalhos atuais; no O5, o estado real do login (Q10)
49. WHILE o onboarding está no modo rever, WHEN o autor fecha a janela THEN o sistema SHALL só fechá-la, sem sair do app e sem aplicar o O5. Os atalhos e o P0 continuam funcionando, e no O4 valem os criteria 20 e 21
50. WHEN o autor usa "Ajustes…" no P0 ou ⌘, THEN o sistema SHALL abrir os Ajustes na aba Geral (substitui o "sempre em Atalhos" da 1b, criterion 29)
51. WHILE o onboarding está no modo rever, WHEN o autor muda o O2 e usa "Continuar" THEN o sistema SHALL fazer o mesmo que o criterion 10 e, se o nativo mudou, o mesmo que o criterion 38. Nada é arquivado nem apagado (Q10)

### S5: Canvas e código iguais

Os frames da 1c batem com o código e apontam para as views.

**Acceptance Criteria**

52. The frames `o1-a` a `o5-a` SHALL desenhar 5 indicadores, e o `o5-a` SHALL desenhar "Concluir" (AD-012). O `a1-a` SHALL dizer "Mostra de novo os cinco passos da primeira abertura" (AD-052). As notas do `o4-a` SHALL citar os textos novos do ⌃⌥S e do ⌃⌥C (Q3)
53. The frames `o1-a`…`o5-a`, `a1-a` e `a2-a` SHALL ter `data-doan-implements` com a view SwiftUI de cada um, e as notas SHALL dizer "no código (fase 1c)". O que continua fora (contador, lembrete, "Apagar de vez") SHALL ficar marcado como "não está no código"
54. The `doan check` SHALL passar nos canvases editados

### Cross-cutting

55. The sistema SHALL ter testes de `StudyLanguages` que conferem, depois de trocar o nativo, arquivar, desarquivar e rever o onboarding, que o número de `StudyLanguage` e de `TranslationRecord` nunca diminui
56. The textos novos da 1c SHALL entrar no `Localizable.xcstrings` só na tradução da fase 4 (como a AD-045)
57. The `swift test`, o build do Xcode (Debug) e o `NoNetworkTests` SHALL passar
58. IF o app abre com `onboarding.completedVersion` gravado mas sem um `StudyLanguage` não arquivado para `studyLanguage.activeID` THEN o sistema SHALL ativar o primeiro idioma não arquivado do nativo desse par; sem nenhum, SHALL tratar o onboarding como não concluído e mostrar o O1 (criteria 1, 2)
    - `activeID` aponta para um idioma arquivado e há outro → o outro vira ativo; store vazio (falhou e caiu para a memória, ou a pasta foi apagada) → O1; `activeID` ausente e um idioma na lista → ele vira ativo
59. The `HistoryRecorder` SHALL gravar `sourceLanguage` e `targetLanguage` com `LanguageTag.canonical`, e o `HistoryList.entries(in:)` SHALL comparar pela tag canônica
    - tradução feita com o sistema `pt` (Português (Brasil)) → registro `pt-BR`, como na 1a/1b; registro antigo `en`/`pt-BR` → aparece no par Português (Brasil) → Inglês; Chinês (tradicional) e (simplificado) → registros `zh-Hant` e `zh-Hans`, que não se misturam

## Out of scope

| Excluded | Why |
| --- | --- |
| O6 (primeira tradução com card da palavra) | Fase 2 (AD-012) |
| "Apagar de vez" um idioma de estudo | Fase 2, quando há palavras para apagar (Q6, AD-053) |
| Contador no ícone, lembrete diário, horário e pedido de notificações | Fase 3 (AD-013) |
| Baixar vozes pelo app | Não há API pública; o estado "Precisa baixar" só informa |
| Lista de idiomas arquivados no A2 | Não desenhada; "+" traz um arquivado de volta (Q5) |
| Abas Revisão, Dados e Sobre | Fases 3 e 4 (AD-013) |
| I1 e I2 (DMG e mover para Aplicativos) | Fase 4 |

## Assumptions

| Assumption | Chosen default | Rationale | Confirmed? |
| --- | --- | --- | --- |
| D1 O que o app faz antes de concluir o onboarding | O P0 mostra só "Continuar a configuração…" e "Sair do Verbula"; atalhos fora do O4 e o Serviços só trazem a janela para a frente (criterion 22) | Sem O2 concluído não há par; com Q2, fechar sai do app | y |
| D2 Trocar o idioma ativo com o P1 aberto e fixado | Grava a tradução concluída e esvazia o painel (criteria 33, 34) | É o que o fechamento do P1 já faz; traduzir de novo o mesmo texto noutro par pode não fazer sentido | y |
| D3 Seletor de nativo no A2 | Desabilita o idioma que é o único estudo da lista (criterion 39) | A troca nunca deixa a lista vazia | y |
| D4 Legenda da linha "Forma de dicionário" no O3 para outros idiomas | Inglês: "Agrupa run, ran e running" (canvas); outros: "Agrupa as formas de uma palavra" | O exemplo do canvas só vale para o inglês | y |
| D5 Legenda de "Pronúncia" sem voz instalada | "Nenhuma voz em <estudo> instalada" com "Precisa baixar" | O texto do canvas ("Vozes em inglês instaladas") seria falso | y |
| D6 Linha OCR no O3 e no A2 | Mesma regra do ⌃⌥C da 1b (lê um idioma do par), e a legenda cita os idiomas que lê: "Reconhece texto em inglês e português" | Um estado só para o mesmo recurso nos três lugares | y |
| D7 Aba ao abrir Ajustes | Geral (criterion 50); "Gerenciar idiomas…" abre Idiomas | Com Geral habilitada, é o padrão do macOS | y |
| D8 Strings novas | Entram no `Localizable.xcstrings` na fase 4 (criterion 56) | Como a AD-045 da 1b | y |

**Open questions:** none - all resolved or logged above.

## Answers

- Q1 idioma nativo no A2: "Par por nativo (Recomendado) — Cada idioma de estudo é um par (nativo, estudo), como no PRD. Ao trocar o nativo, os idiomas de estudo atuais são recriados para o novo nativo, sem palavras. Os pares antigos ficam guardados e voltam se você voltar ao nativo anterior. O histórico mostra só o par ativo." - criteria 36, 38, 55; AD-049
- Q2 fechar o onboarding antes do fim / instalação atual: "Fechar = sair do app — Fechar a janela antes de concluir encerra o Verbula; ele abre de novo no onboarding." - criterion 2; AD-050
- Q3 O4 Experimente agora: "T abre, S e C só confirmam (Recomendado) — ⌃⌥T abre o P1 de verdade, como no canvas. ⌃⌥S e ⌃⌥C só confirmam, sem ler a tela nem pedir permissão, com os textos novos '⌃⌥ S funcionou: traduz o texto selecionado' e '⌃⌥ C funcionou: captura uma área da tela'." - criteria 20, 21, 26, 52; AD-051
- Q4 contagens no A2: "Números reais, 0 (Recomendado) — Mostra '0 palavras · 0 para hoje', que é verdade hoje; a fase 2 e a 3 passam a contar de verdade. Igual ao canvas, sem diferença a registrar." - criterion 37
- Q5 "+" do A2 e seleção na lista: "Menu + linha só mostra recursos (Recomendado) — '+' abre um menu nativo com os idiomas que a tradução do macOS suporta a partir do seu nativo (sem os já adicionados; arquivados voltam com as palavras). O idioma adicionado fica selecionado na lista, mas não vira o ativo. Selecionar uma linha só troca a seção 'Recursos: …'; o ativo muda no P0 e na janela principal." - criteria 40, 43
- Q6 "−", "Arquivar" e apagar: "− e Arquivar fazem o mesmo (Recomendado) — '−' e 'Arquivar' arquivam o idioma selecionado (some do A2, do P0 e da janela; o histórico fica guardado; '+' traz de volta). Desabilitados quando só resta um idioma. Arquivar o ativo ativa o primeiro da lista. 'Apagar de vez' fica para a fase 2, quando há palavras para apagar." - criteria 41, 42; Out of scope; AD-053
- Q7 seletor da janela principal: "Sim, menu igual ao do P0 (Recomendado) — O clique abre um menu com os idiomas de estudo (✓ no ativo), separador e 'Gerenciar idiomas…', como o submenu do P0. Trocar ali troca o histórico mostrado." - criteria 31, 32, 45
- Q8 O2 inicial: "Estudo vazio (Recomendado) — Nativo = idioma do sistema; idioma de estudo começa em 'Escolha…' e Continuar fica desabilitado até você escolher. A linha verde do par só aparece depois da escolha." - criteria 5, 8
- Q9 instalação atual: "Aparece uma vez (Recomendado) — Igual a uma instalação nova: o O2 começa com o idioma do sistema (o seu Mac está em inglês, então você escolhe Português e Inglês). Ao escolher Português → Inglês, o histórico atual aparece de novo no J4. A AD-010 (par fixo) é substituída." - criteria 1, 11; door 2; AD-056
- Q10 rever o onboarding pelo A1: "Rever não tira nada (Recomendado) — Abre no O1 com os valores atuais (nativo e idioma de estudo ativo no O2, atalhos atuais no O4). Fechar a janela só fecha o onboarding, sem sair do app. Mudar o O2 e continuar faz o mesmo que o A2: um idioma de estudo novo é adicionado (ou desarquivado) e vira o ativo; nada é removido." - criteria 48, 49, 51
- Q11 "seis passos" no A1: "'cinco passos' até a fase 2 (Recomendado) — A 1c mostra 'Mostra de novo os cinco passos da primeira abertura'; a fase 2 volta para 'seis', junto com o O6. O canvas é atualizado e a diferença registrada como AD." - criteria 46, 52; AD-052
- Q12 must never: "Perder dados — Histórico ou idiomas de estudo somem ao atualizar o app (schema novo do SwiftData), ao trocar o nativo, ao arquivar ou ao rever o onboarding.,Permissão no onboarding — O onboarding pede Acessibilidade, Gravação de Tela ou notificações, ou lê a tela/seleção (no O4 inclusive).,Iniciar sozinho sem querer — O app fica registrado para abrir ao iniciar a sessão com o interruptor desligado, ou o build de desenvolvimento e o de lançamento se registram juntos sem você ver.,Traduzir no par errado — Depois de trocar o idioma ativo, o P1/P4 ou o histórico ainda usam o par anterior (tradução, OCR ou registro gravado no par errado)." - Must never; criteria 3, 4, 10, 20-29, 33-36, 38, 41, 47, 51, 55
- Q13 variantes regionais nos seletores: "Um por idioma + escritas distintas (Recomendado) — Uma entrada por idioma ('Inglês', 'Espanhol', 'Francês'), usando a variante padrão do sistema. Ficam separadas só as que mudam a escrita: 'Português (Brasil)' e 'Português (Portugal)', 'Chinês (simplificado)' e 'Chinês (tradicional)'. Cerca de 30 entradas, em ordem alfabética." - criterion 6; door 2; AD-054
- Q14 padrão de "Abrir ao iniciar a sessão": "Ligado só no lançamento (Recomendado) — No build de lançamento, o O5 vem ligado, como no frame. No build Dev, vem desligado, para o Xcode não deixar um 'Verbula Dev' abrindo no login. Os dois leem o estado real do macOS (se você desligar em Ajustes do Sistema, o O5 e o A1 mostram desligado)." - criteria 24, 29, 47; AD-055
- Q15 defaults D1-D8: "aceito as recomendações D1 a D8" - Assumptions D1-D8; criteria 22, 33, 34, 39, 13, 14, 37, 50, 56

## Differences from the source

| Source shows | Product shows | Confirmed |
| --- | --- | --- |
| O1–O5: 6 indicadores de passo; O5: "Continuar" | 5 indicadores; O5: "Concluir" | y - AD-012 |
| A1: "Mostra de novo os seis passos da primeira abertura" | "Mostra de novo os cinco passos da primeira abertura" | y - AD-052 |
| A1: "Mostrar o contador no ícone", "Lembrete diário" (ligado) e "Horário" ativos | Desabilitados, com contador ligado, lembrete desligado e 19:00 | y - AD-013 |
| O5: "Lembrete diário de revisão" ativo | Desabilitado e desligado | y - AD-013 |
| A2, nota: "Apagar de vez fica no menu do idioma e pede confirmação" | Sem "Apagar de vez" até a fase 2 | y - AD-053 |
| P0: "Revisar (12)" e contador "12" no ícone | Como na 1b: "Revisar" desabilitado, sem contador | y - AD-013 |
| O2: seletores de idioma justos ao texto (~146 pt o nativo, ~73 pt o de estudo) | Pop-ups nativos da largura do item mais longo (160 pt) | y - AD-093 |
| A1/A2: abas da barra espalhadas em ~486 pt; janelas A1 ~462 pt e A2 ~710 pt | Abas agrupadas como na barra nativa de preferências (~382 pt); janelas até ~26 pt mais baixas | y - AD-093 |
| A2: seletor do nativo com chevron azul preenchido | Chevron simples do pop-up nativo | y - AD-093 |

## Sources

- `PRD.md` (2026-12-16) - binding - F1.1–F1.5, Onboarding O1–O6, A1, A2, Decisões ("Remover um idioma de estudo")
- `.specs/STATE.md` AD-011, AD-012, AD-013, AD-014, AD-017, AD-040, AD-045, AD-048 - binding - escopo da 1c, O5 sem O6, itens de fases futuras desabilitados
- Canvas `.doan/canvases/1-installation-onboarding.html`, frames `o1-a`…`o5-a`, e `.doan/canvases/4-settings.html`, frames `a1-a`, `a2-a`; `.doan/canvases/2-panels.html`, frame `p0-a` - binding - exportados em 2026-12-18 com `doan render`
- ![o1-a](captures/o1-a.png) - binding - O1 Boas-vindas
- ![o2-a](captures/o2-a.png) - binding - O2 Idiomas
- ![o3-a](captures/o3-a.png) - binding - O3 Recursos do par
- ![o4-a](captures/o4-a.png) - binding - O4 Atalhos com "Experimente agora"
- ![o5-a](captures/o5-a.png) - binding - O5 Barra de menus
- ![a1-a](captures/a1-a.png) - binding - A1 Geral
- ![a2-a](captures/a2-a.png) - binding - A2 Idiomas
- ![p0-a](captures/p0-a.png) - binding - P0 com o submenu do idioma de estudo
- Sonda de 2026-12-18, `/tmp/v1c-spike/caps.swift` (descartável) - fatos de `## External behavior`
- GitHub issue #7 (Build phase 1c: onboarding and study languages) - cited in every commit of this work
