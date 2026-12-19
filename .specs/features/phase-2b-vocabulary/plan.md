# Phase 2b - Vocabulário, O6 e apagar

**Approved**: 2026-12-18 - user: "Aprovado, pode abrir a issue da fase 2b e commitar"
**Issue:** #9
**Settled mid-build:** 2026-12-19 - user: "300 pt, como o critério — Mantém o código e atualiza os frames j2-b e j2-editar para 300 pt, com o contexto em duas linhas." (AD-108); "Texto com marcação (Recomendado) — O campo de edição mostra o Markdown cru, com asteriscos; o detalhe do J2 e o P2 mostram itálico. É simples e funciona no macOS 15. Atualizo o frame j2-editar e registro uma AD." (AD-109)
**Review:** sent at 98c168e
**Fix pass:** done - J2 capture thumbnails load in the detail and the edit (placeholder so the task runs); O6 concludes and enables "Concluir" when any word of the sentence is saved with it (`Vocabulary.hasSavedContext`); J2 list starts 36 pt under the chips; the Debug seed explanation has *how*, *why*, *what* in italics; the two canvas mismatches it raised (J2 list 290 pt vs 300 pt, raw Markdown in the edit field) were settled by AD-108 and AD-109 and the canvas synced
**Break the plan:** round 1 - critical: 0, high: 2 - (H1) o "Salvar" da 2a no meio do streaming gravava a explicação parcial, e com a regra "`ExplanationJobs` só grava se `explanation == nil`" a explicação ficava cortada para sempre: `Vocabulary.save` passa a gravar `explanation` só com a geração concluída (senão `nil`), linha em shared code, criterion 24 com o exemplo, mecanismo no Must never "Editar perde dados"; (H2) o dicionário devolve o verbete inglês de cognatos ("hospital", "reporter", "idea") e o J2 mostraria a pronúncia inglesa para palavras em es/fr/pt: criterion 8 exige a mesma validação de idioma da definição da 2a (criterion 13 da 2a), exemplos e linha em External behavior, AD-071 atualizado

## Problem

Depois da 2a, o autor salva palavras pelo card P2, mas não tem onde vê-las juntas. O item "Vocabulário" da barra lateral e do P0 continua desabilitado (AD-004, AD-013; `Verbula/MainWindow/MainWindowView.swift:42`, `Verbula/AppShell/StatusMenu.swift:39`). Para rever uma palavra, ele precisa achar de novo um texto que a contenha. Quando o modelo do dispositivo erra a explicação ou o `NLTagger` erra o lema, não há como corrigir: o PRD promete "permitir editar o card" como mitigação desse risco (Riscos, primeira linha). Também não há como apagar uma palavra, um contexto ou um idioma de estudo inteiro, e as imagens de captura ficam no disco para sempre. O A2 mostra "0 palavras" mesmo com palavras salvas (1c, Q4). O onboarding termina no O5, sem o O6 que ensina o caminho principal do produto, "traduzir → entender → salvar" (AD-012). A evidência é o código, o PRD (F5.4, telas J2 e O6, Fases de entrega: fase 2 "Entender e guardar") e os planos da 1c e da 2a; o PRD não traz números de uso.

Quando a 2b estiver pronta, o autor abre "Vocabulário" (barra lateral, P0 ou ⌘2) e vê as palavras do idioma ativo, com a do contexto mais recente primeiro. Ele pode buscar por palavra, tradução ou frase, filtrar por classe, origem e data, abrir o detalhe com todos os contextos (frase, tradução, data, origem e imagem da captura), corrigir lema, classe, tradução e explicação, remover contextos, apagar uma palavra e, no A2, apagar um idioma de vez, sempre com confirmação e sem deixar imagem no disco. Contagens reais aparecem na barra lateral, no J2 e no A2. Quem instala o app termina o onboarding no O6 salvando a primeira palavra.

## Must never

| Must never | Mechanism | Criterion |
| --- | --- | --- |
| Apagar sem confirmar ("Uma palavra, um idioma ou um contexto some sem o autor confirmar (ou sem ter clicado em Salvar na edição).") | Só três caminhos apagam, todos em `Vocabulary` (Study): `deleteWord(id:)` e `deleteStudyLanguage(id:)`, chamados apenas pelo botão destrutivo de um alerta de confirmação (`.alert` do SwiftUI no app: "Apagar" em `VocabularyView.swift` e "Apagar de vez" em `LanguagesSettingsView.swift`, com "Cancelar" como botão padrão e o Esc cancelando por `EscapeCancels`), e `apply(_ edit: WordEdit)`, que remove só as ocorrências marcadas no rascunho e só roda no "Salvar" da edição. "Cancelar", Esc e a troca de idioma descartam o rascunho sem tocar no store. Testes: rascunho com remoções descartado deixa as contagens iguais; `apply` com 0 marcadas não remove nada | 26, 27, 30, 31, 41, 42 |
| Apagar além do pedido ("Apagar uma palavra/idioma leva junto palavras de outro idioma, o histórico de traduções ou contextos de outra palavra.") | Apagar sempre por `id` de um `WordEntry`, de uma `Occurrence` ou de um `StudyLanguage`; a cascata só desce (`StudyLanguage.words` → `WordEntry.occurrences`, door 1 da 2a); `TranslationRecord` não tem relação com `StudyLanguage` (AD-049), então nada o alcança. Apagar um idioma remove só aquele par (nativo, estudo). Testes contam `WordEntry`, `Occurrence` e `TranslationRecord` de outras palavras, de outros idiomas e de outros pares do mesmo estudo antes e depois | 33, 43, 44 |
| Imagem órfã ("A imagem de uma captura continua no disco depois que o contexto, a palavra ou o idioma foi apagado.") | A imagem só existe em `Occurrence.imageData` (`.externalStorage`, door 3 da 2a, AD-060); o SwiftData apaga o arquivo externo quando a `Occurrence` é apagada, também em cascata (External behavior). Nenhum outro código guarda cópia da imagem (a miniatura do J2 é gerada na memória). Teste com store em disco: depois de remover o contexto, apagar a palavra e apagar o idioma, a pasta `_EXTERNAL_DATA` do store não tem arquivo dessas ocorrências | 32, 44 |
| Editar perde dados ("Editar e salvar uma palavra perde contextos, separa ou junta palavras sem o autor pedir, ou apaga a explicação.") | `WordEntry.key` nunca muda depois de criado (door 2, Q5): editar o lema não junta nem separa palavras. `Vocabulary.apply` grava num `save()` só lema, classe, tradução, a explicação apenas se o texto mudou desde que "Editar" abriu, e a remoção das ocorrências marcadas; a última ocorrência não pode ser marcada. `Vocabulary.save` (2a) grava `explanation` só quando a geração terminou (senão `nil`), e `ExplanationJobs` (2a) só grava se o `WordEntry` ainda existe e `explanation == nil`; explicação apagada pelo autor vira `""` e nunca é gerada de novo (door 1). Testes de cada caso | 22, 23, 24, 25, 28 |
| (da 1a, 1b, 1c e 2a) Texto sair do Mac, ler sem o seu gesto, perder histórico, palavra no idioma errado, conteúdo gerado sem selo | Mecanismos anteriores sem mudança; o O6 salva pelo mesmo `Vocabulary.save` com o `StudyLanguage.id` escolhido no O2; `NoNetworkTests` continua valendo | 48, 56 |

## External behavior

| Behavior relied on | Verified by | Evidence |
| --- | --- | --- |
| Apagar um modelo com `@Attribute(.externalStorage)` e chamar `save()` remove o arquivo externo do disco na hora; o mesmo vale quando a remoção vem pela cascata de um pai (`deleteRule: .cascade`) e para `context.delete(model:)` em lote | sandbox | 2026-12-18, macOS 27.2, `/tmp/v2b-spike/ext.swift` (store em disco, 3 ocorrências de 300 KB): "after insert ext files: 3", "after delete one occ: 2", "after delete word cascade: 1", "after delete(model:) all: 0 ext: 0"; reabrir o store não traz arquivos de volta |
| `#Unique` do SwiftData faz upsert: inserir com a mesma chave sobrescreve o existente | doc | https://developer.apple.com/documentation/swiftdata/unique(_:) (2a); por isso o semear e o O6 passam por `Vocabulary.save`, que busca antes |
| `DCSCopyTextDefinition` devolve o verbete como texto puro: palavra de entrada, sílabas, a pronúncia entre duas barras verticais (variantes separadas por vírgula) e a classe, numa notação própria do dicionário (não IPA); para um phrasal devolve o verbete do verbo ("figure out" → verbete "figure"); o dicionário de português põe entre as barras uma nota de hiato ("e-u"); espanhol sem dicionário devolve `nil`; para cognatos de es/fr/pt ("hospital", "animal", "reporter", "idea", "table", "message") devolve o verbete inglês, com pronúncia inglesa | sandbox | 2026-12-18, rodada break (`/tmp/v2b-break/f.swift`): hospital → "ˈhäˌspid(ə)l", reporter → "rəˈpôrdər", idea → "īˈdēə"; `/tmp/v2b-spike/dcs.swift`: postpone → "post·pone, ˌpōs(t)ˈpōn, verb…"; figure out → verbete "figure", "ˈfiɡyər"; backlog → "ˈbakˌlôɡ, ˈbakˌläɡ"; run → "rən"; reunião → "e-u"; aplazar → `nil` |
| `NLTagger` (`.lemma`, `.lexicalClass`) dá lema e classe para as frases do O6 em en, es, fr e pt; em alemão e italiano devolve `OtherWord` e lema `nil` para todas as palavras | sandbox | 2026-12-18, `/tmp/v2b-spike/nl.swift`: "postponed/Verb/postpone", "aplazó/Verb/aplazar", "reportée/Verb/reporter", "adiada/Verb/adiar"; "verschoben/OtherWord/nil", "rinviata/OtherWord/nil". Por isso as frases de alemão e italiano destacam o infinitivo, que já é o lema |
| Uma `TranslationSession` só pode ser usada dentro do `.translationTask` de uma view visível | test | AD-009; o O6 traduz a frase e a palavra no `.translationTask` da própria view do onboarding |

## Shape

Reaproveita o vocabulário da 2a (`Vocabulary`, `WordEntry`, `Occurrence`, `ExplanationJobs`, `DictionaryLookup`, `SpeechController` com "Lento"), o card P2 e o `WordTarget` para o O6, o `OriginLabel` e o padrão de lista e detalhe do J4 (`HistoryView`, busca que ignora maiúsculas e acentos de `HistoryList.search`), o `StudyLanguages`, o A2 e o onboarding da 1c, e o item de semear da 2a. As regras que mudam um resultado ficam no `VerbulaKit` e rodam com `swift test` (AD-002): ordem, busca, filtros e contagens do J2 (`VocabularyList`, Study), o rascunho e a aplicação da edição (`WordEdit`, `Vocabulary.apply`), o apagar (`Vocabulary`), a pronúncia lida do dicionário (`DictionaryPronunciation`, Lexicon) e a escolha do O6 (`FirstTranslation`, Translate).

Depende da 1c e da 2a construídas (SchemaV3, `Vocabulary`, P2, A2, onboarding).

1. "Vocabulário" na barra lateral, no P0 ou ⌘2 -> `MainWindowView` (exists) mostra `VocabularyView` (new, app `Verbula/MainWindow/`) para o `StudyLanguage` ativo (1c)
2. `VocabularyView` lê os `WordEntry` do idioma ativo e passa por `VocabularyList` (new, Study): busca, filtros, ordem e contagem; mostra a lista e o detalhe; o detalhe pede a pronúncia a `DictionaryPronunciation` (new, Lexicon, sobre o `DictionaryLookup` da 2a) e fala com `SpeechController` (exists)
3. "Editar" -> `WordEdit` (new, Study) guarda o rascunho; "Salvar" -> `Vocabulary.apply` (2a, ganha o método) grava num `save()` só; `ExplanationJobs` (2a) respeita a regra da explicação apagada (door 1)
4. lixeira ou "Apagar palavra…" -> alerta -> `Vocabulary.deleteWord` apaga o `WordEntry`; a cascata apaga as `Occurrence` e o SwiftData apaga as imagens externas
5. A2 -> `LanguagesSettingsView` (1c) mostra as contagens de `VocabularyList.count`; menu de contexto "Apagar de vez…" -> alerta -> `Vocabulary.deleteStudyLanguage` e `StudyLanguages` (1c) ativa outro idioma se era o ativo
6. onboarding -> `FirstTranslation` (new, Translate) decide se há O6 para o idioma de estudo; `OnboardingWindowController` (1c) mostra o O6, que usa `WordTarget` e um card P2 compacto; "Salvar e concluir" -> `Vocabulary.save` e `OnboardingProgress` grava `completedVersion = 2`
7. out: a barra lateral, o J2, o A2, o P1 (sublinhado de `SavedWordMarks`, 2a) e o P2 refletem o store na próxima renderização

```mermaid
flowchart LR
    S["Barra lateral · P0 · ⌘2"] -->|1| M["MainWindowView (exists)"]
    M -->|1| V["VocabularyView (new, app)"]
    V -->|2| L["VocabularyList (new, Study) · busca, filtros, ordem, contagem"]
    V -->|2| P["DictionaryPronunciation (new, Lexicon)"]
    V -->|2| SP["SpeechController (exists)"]
    V -->|"3. Editar / Salvar"| E["WordEdit (new, Study)"]
    E -->|3| VO["Vocabulary (2a) · apply · deleteWord · deleteStudyLanguage"]
    V -->|"4. alerta"| VO
    A2["A2 (1c)"] -->|"5. contagens"| L
    A2 -->|"5. Apagar de vez + alerta"| VO
    VO -->|"3, 4, 5"| DB[("SwiftData SchemaV3 + _EXTERNAL_DATA")]
    J["ExplanationJobs (2a)"] -->|"3. só se existe e explanation == nil"| VO
    O["Onboarding O6 (1c + new)"] -->|"6. FirstTranslation (new, Translate)"| O
    O -->|"6. Salvar e concluir"| VO
    DB -->|7| R["Barra lateral · J2 · A2 · P1 · P2"]
```

**Changes underneath**

| Front | What changes |
| --- | --- |
| domain | `WordEntry.explanation`: `nil` continua "ainda não gerada" (AD-062 gera de novo ao abrir o card), e `""` passa a "apagada pelo autor" (nunca gera) - quem decide hoje: o P2 e o `ExplanationJobs` da 2a (criteria 23, 24). `WordEntry.lemma` passa a ser editável e deixa de andar junto com `key` - quem lê `key`: `Vocabulary.save` e `SavedWordMarks` (2a), que continuam pela chave (criterion 22) |
| domain | `onboarding.completedVersion` (1c, door 3): `2` = concluído na 2b; `1` e `2` contam como concluído (criterion 51) - quem lê: `AppShell` (1c) |
| stored data | nada a migrar: nenhum atributo novo; `""` em `explanation` só aparece depois que o autor apaga a explicação |
| readers | barra lateral: "Vocabulário" habilitado com contagem (criteria 1, 2); P0: item "Vocabulário" habilitado (criterion 1); A2: contagens reais (criterion 39); A1: "seis"/"cinco passos" (criterion 53); P1: o sublinhado some quando a palavra é apagada (criterion 31); P2 aberto sobre uma palavra apagada (criterion 31) |
| shared code | `Vocabulary` (2a) ganha `apply`, `deleteWord`, `deleteStudyLanguage` - callers de `save` (2a): `WordCardController`, semear; continuam iguais. `ExplanationJobs` (2a) ganha a checagem de existência e de `nil` - caller: `WordCardController`. `Vocabulary.save` (2a) passa a gravar `explanation` só com a geração concluída; com o streaming em curso grava `nil` e o `ExplanationJobs` completa depois - callers: `WordCardController`, semear, O6 (criterion 24). `DictionaryPronunciation` lê o texto cru por `DictionaryLookup.systemEntry` e `isWritten` (2a, já públicos), sem mudança no `DictionaryLookup` nem no P2. `Vocabulary` (2a) ganha as leituras do J2 em `Vocabulary+List.swift` (`words`, `wordCount`, `imageData`; AD-095) e a classe do J2 é `VocabularyClass` (AD-094). `MainSidebar` (`MainWindowView.swift`) habilita "Vocabulário" com a contagem e ganha seleção de seção (`MainWindowNavigation`, AD-096) - callers: `MainWindowController`; `StatusItemController` ganha `onVocabulary`. `Keycap` (J4 vazio) e `GeneratedBadge` (P2) deixam de ser privados para o J2. `StatusMenu` habilita "Vocabulário" (⌘2). `OnboardingWindowController`/`OnboardingProgress` (1c) ganham o O6 e o valor 2 - callers: `AppShell`, A1 "Rever o onboarding". `LanguagesSettingsView` (1c) ganha contagens e o menu de contexto. Semear da 2a (`#if DEBUG`) ganha os contextos do `j2-b` (criterion 54). `SavedWord.partOfSpeech` lê a classe por `VocabularyClass.cardPartOfSpeech`, então uma classe editada aparece no P2 como a 2a a nomeia (AD-102) - caller: `WordCardModel`. `GeneratedBadge` (P2) ganha `editable` ("gerado no dispositivo · editável", criterion 19). `apply` e `deleteWord` gravam num `ModelContext` próprio e não fazem `rollback()` do contexto principal (AD-103). `WordCardModel.saved` (P2) relê a palavra pela chave a cada uso, então um P2 aberto sobre uma palavra apagada no J2 volta a "Salvar" (criterion 31) |

```mermaid
erDiagram
    StudyLanguage ||--o{ WordEntry : "owns (cascade)"
    WordEntry ||--|{ Occurrence : "has (cascade)"
    Occurrence ||--o| ExternalImageFile : "imageData .externalStorage"
    StudyLanguage ||..o{ TranslationRecord : "by language tags, no relation (AD-049)"
```

New: nothing - nenhuma entidade nem relação nova. One-way constraints: `key` imutável depois de criado (door 2); `explanation == ""` = apagada pelo autor (door 1); `completedVersion = 2` (door 3).

```mermaid
stateDiagram-v2
    [*] --> Lista : abrir Vocabulário (idioma com palavras)
    [*] --> Vazio : abrir Vocabulário (0 palavras)
    Vazio --> Lista : uma palavra é salva
    Lista --> Editando : Editar
    Editando --> Lista : Salvar (save ok)
    Editando --> Editando : Salvar falhou (rollback + aviso)
    Editando --> Lista : Cancelar, Esc, idioma ativo trocou
    Lista --> ConfirmarApagar : lixeira da barra
    Editando --> ConfirmarApagar : Apagar palavra…
    ConfirmarApagar --> Lista : Apagar (sobram palavras)
    ConfirmarApagar --> Vazio : Apagar (era a última)
    ConfirmarApagar --> Lista : Cancelar, Esc
    Lista --> Vazio : idioma apagado de vez ou trocado para um sem palavras
```

O O6: `NaoClicado --> Card` (clique numa palavra) `--> Concluido` ("Salvar e concluir" com save ok); `Card --> Card` (salvar falhou); `NaoClicado | Card --> Concluido` ("Pular"); `--> O5` ("Voltar").

## Surface

None - nada consumido fora do app; Serviços e atalhos não mudam.

## Landing

| One-way door | Literal shape | Alternative rejected |
| --- | --- | --- |
| 1. Explicação apagada | `WordEntry.explanation`: `nil` = ainda não gerada (o P2 gera e grava, AD-062); `""` = o autor apagou na edição (nenhuma tela gera de novo; o detalhe e o P2 escondem a seção). `ExplanationJobs` grava só se `explanation == nil` | Atributo novo `explanationCleared: Bool`: exige SchemaV4 e migração só para isso; gravar `nil` ao apagar: a explicação voltaria a ser gerada na próxima abertura do card |
| 2. Chave fixa | `WordEntry.key` é escrita só por `Vocabulary.save` na criação e nunca por `apply`; o lema editado é só o que aparece (Q5) | Chave segue o lema: separa as formas já agrupadas e cria colisões com outra palavra (Q5) |
| 3. Fim do onboarding na 2b | `onboarding.completedVersion = 2` ao concluir no O6 ou no O5 (quando não há O6); `1` e `2` contam como concluído e nenhuma das duas mostra o O6 depois (Q7) | Mostrar só o O6 para quem tem `1`: o autor já usa o app (Q7) |
| 4. Classes da edição | `WordEntry.partOfSpeech` guarda, além dos valores da 2a, `"phrasalVerb"`, `"expression"` (AD-094) e `"plainVerb"` ("verbo" numa chave de mais de uma palavra); a edição grava só quando a classe muda (AD-102) | Atributo novo para a classe do J2: exige SchemaV4 e migração só para isso |

- Nada mais nesta mudança é difícil de reverter

## Criteria

### S1: abrir o vocabulário, ver a lista e o detalhe (P1)

O autor abre "Vocabulário", vê as palavras do idioma ativo, busca e abre o detalhe com todos os contextos.

**Acceptance Criteria**

1. WHEN o autor usa "Vocabulário" na barra lateral, o item "Vocabulário" do P0 ou ⌘2 THEN o sistema SHALL abrir a janela principal na seção Vocabulário e mostrar `.specs/features/phase-2b-vocabulary/captures/j2-b.png`: título "Vocabulário", subtítulo "<n> palavras", busca "Buscar palavra ou frase", chips, lista e o detalhe da primeira palavra selecionada; o item "Vocabulário" fica habilitado na barra lateral e no P0
2. The contagem SHALL ser o número de `WordEntry` do `StudyLanguage` ativo, igual no subtítulo do J2 e na linha "Vocabulário" da barra lateral (a da barra some com 0, como em `captures/j2-b-vazio.png`); "Revisão" continua sem contador (Q1)
   - 0 → "0 palavras" e nada na barra; 1 → "1 palavra"; 248 → "248 palavras" e "248"; palavras de outro idioma ou de outro nativo não contam
3. WHILE o idioma ativo não tem palavras THE J2 SHALL mostrar `captures/j2-b-vazio.png` ("Nenhuma palavra salva ainda", "Clique em uma palavra traduzida e salve-a para vê-la aqui.") com "Traduzir…" e o atalho atual do A3 para abrir o P1; o botão faz o mesmo que o "Traduzir…" do J4 vazio, e o atalho some quando foi limpo no A3
4. The lista SHALL ordenar pela data da `Occurrence` mais recente de cada palavra, mais nova primeiro; empate pelo lema em ordem alfabética (Q3)
   - "deploy" salvo ontem e "backlog" salvo há um mês com um contexto novo agora → "backlog" primeiro; salvar de novo uma palavra do fim da lista a leva para o topo
5. The linha da lista SHALL mostrar o lema em negrito e a tradução abaixo, sem o estado de revisão nem a bolinha colorida (Q1, AD-066)
6. WHEN o autor seleciona uma palavra (clique ou ↑/↓ na lista) THEN o detalhe SHALL mostrar, como em `captures/j2-b.png` sem os elementos da revisão: o lema na fonte serifada do frame, a classe em etiqueta, a pronúncia (criterion 8), a tradução, "Ouvir" e "Lento", "Dicionário", "Explicação" com o selo "gerado no dispositivo" e "Ocorrências · <n> contextos" com cada contexto do mais novo ao mais antigo: "<dia mês> · <origem>" (`OriginLabel`: "Digitado", "Seleção em <app>", "Captura de tela"), a frase com a forma realçada (as duas partes quando a forma é separada, `formRange` com 4 números), a tradução da frase e a miniatura quando o contexto tem imagem
   - "1 contexto" no singular
7. IF um dado não existe THEN a seção SHALL sumir sem aviso: sem `definition` some "Dicionário"; com `explanation` `nil` ou `""` some "Explicação"; sem voz para o idioma de estudo (`PairFeatures`) somem "Ouvir" e "Lento"; sem classe some a etiqueta
8. WHERE o dicionário do sistema devolve um verbete que passa na validação de idioma da definição da 2a (`NLLanguageRecognizer` dá o idioma de estudo, criterion 13 da 2a) e cuja palavra de entrada é o lema (sem diferenciar maiúsculas) THE detalhe SHALL mostrar entre barras a primeira pronúncia que o verbete traz entre as duas barras verticais (até a primeira vírgula), desde que ela tenha ao menos um caractere fora do ASCII; nos outros casos a pronúncia some (Q10, AD-071)
   - "postpone" → "/ˌpōs(t)ˈpōn/"; "backlog" → "/ˈbakˌlôɡ/"; "run" → "/rən/"; "figure out" (o dicionário devolve "figure") → nada; "reunião" ("e-u") → nada; "aplazar" (sem dicionário) → nada; "hospital" estudado em espanhol (o dicionário devolve o verbete inglês "ˈhäˌspid(ə)l") → nada
9. WHEN o autor usa "Ouvir" ou "Lento" THEN o sistema SHALL falar o lema no idioma de estudo, "Lento" a 0,6× (AD-061), como no P2
10. The miniatura de um contexto SHALL não ter ação (o frame não desenha o que o clique faz)
11. WHEN o autor digita na busca THEN a lista SHALL mostrar só as palavras cujo lema, alguma forma encontrada, a tradução, alguma frase de contexto ou a tradução dela contém o texto, sem diferenciar maiúsculas e acentos (Q11); busca vazia mostra tudo; sem resultado, a lista e o detalhe ficam vazios, como na busca do J4
    - "reuniao" acha a palavra com o contexto "A reunião foi adiada…"; "FIGURED" acha "figure out" pela forma "figured"; "descobrir" acha pela tradução
12. WHEN o idioma ativo muda (P0 ou seletor da barra lateral) THEN o J2 SHALL mostrar as palavras do novo idioma, com a busca e os filtros limpos e a primeira palavra selecionada
13. WHEN uma palavra é salva pelo P2 com o J2 aberto THEN a lista, a contagem e o detalhe SHALL se atualizar sem reabrir a janela
14. The J2 SHALL funcionar de 760×388 (mínimo atual da janela) a tela cheia: a lista mantém 300 pt de largura e rola, o detalhe rola sozinho e quebra o texto; em 1080×720 fica como `captures/j2-b.png`

### S2: filtrar

**Acceptance Criteria**

15. The faixa de filtros SHALL mostrar os chips "Todas", "Vencem hoje", "Verbos", "Da captura" e o botão de filtro, como em `captures/j2-b.png`; "Vencem hoje" fica desabilitado até a fase 3 (Q1, AD-013)
16. WHEN o autor usa o botão de filtro THEN o sistema SHALL abrir um menu do sistema com três grupos marcáveis: "Classe" (só as classes que existem nas palavras do idioma ativo, com os rótulos da 2a), "Origem" ("Digitado", "Seleção", "Captura") e "Data" ("Últimos 7 dias", "Últimos 30 dias") (Q2)
17. The regra dos filtros (`VocabularyList`) SHALL ser: dentro de um grupo, qualquer item marcado serve (OU); entre grupos e com a busca, todos valem (E); "Verbos" é o mesmo que marcar "verbo" e "phrasal verb" em Classe, e "Da captura" o mesmo que marcar "Captura" em Origem, com os chips e o menu sempre mostrando o mesmo estado; "Todas" fica selecionado só sem nenhum filtro, e usá-lo desmarca todos os filtros (a busca fica)
    - Origem "Captura": a palavra entra se ao menos um contexto veio de captura; "Últimos 7 dias": se ao menos um contexto tem data de hoje ou dos 6 dias anteriores, no fuso do sistema; "Verbos" + "Da captura" → só verbos com contexto de captura; Classe "substantivo" + "adjetivo" → os dois
18. WHEN o autor marca um chip ou um item do menu THEN a lista SHALL se filtrar na hora e a seleção SHALL ir para a primeira palavra do resultado (nenhuma, se vazio)

### S3: editar o card

**Acceptance Criteria**

19. WHEN o autor usa "Editar" no detalhe THEN o sistema SHALL mostrar `captures/j2-editar.png`: título "Editando" e o lema embaixo, "Cancelar" e "Salvar" na barra, os campos "Palavra (forma de dicionário)", "Classe", "Tradução", "Explicação" com o selo "gerado no dispositivo · editável", a nota "A definição do dicionário vem do sistema e não é editável.", "Ocorrências · <n> contextos" com uma lixeira por contexto e "Apagar palavra…" com "Remove a palavra, os contextos e a fila de revisão dela, com confirmação."; a lista e a busca ficam esmaecidas e sem ação
20. The campo "Classe" SHALL listar as classes da 2a ("substantivo", "verbo", "adjetivo", "advérbio", "pronome", "preposição", "conjunção", "interjeição", "determinante", "numeral"), "phrasal verb", "expressão" e "Sem classe" (Assumptions)
21. IF o lema ou a tradução ficam vazios (só espaços contam como vazio) THEN "Salvar" SHALL ficar desabilitado
22. WHEN o autor usa "Salvar" THEN `Vocabulary.apply` SHALL gravar num `save()` só o lema, a classe e a tradução sem espaços nas pontas, a explicação (criterion 24) e a remoção dos contextos marcados, sem mudar `key`, `definition`, `createdAt` nem os outros contextos; o detalhe volta com os valores novos e a lista se reordena (Q5, door 2)
    - lema "figure out" → "Figure out": a chave continua `figure out`, e clicar depois em "figured out" no P1 abre e acrescenta contexto a essa mesma palavra; lema editado para o lema de outra palavra salva → as duas continuam separadas
23. WHEN o autor apaga todo o texto da explicação e salva THEN o sistema SHALL gravar `explanation = ""`, esconder a seção "Explicação" no J2 e no P2 e nunca gerar a explicação de novo (door 1)
24. The "Salvar" SHALL gravar a explicação só se o texto do campo for diferente do que havia quando "Editar" abriu; `ExplanationJobs` SHALL gravar só se o `WordEntry` ainda existe e `explanation == nil`
    - "Salvar" no P2 no meio do streaming → `explanation == nil` até a geração terminar, e então o texto completo; a geração falha → continua `nil` e o P2 gera de novo ao reabrir (AD-062); a geração termina durante a edição e o campo não foi tocado → fica o texto gerado; o autor escreveu uma explicação e a geração termina depois → fica a do autor; a palavra foi apagada antes da geração terminar → nada é gravado e nada falha
25. WHEN o autor usa a lixeira de um contexto THEN o contexto SHALL aparecer riscado e só sair ao "Salvar"; usar a lixeira de novo o desmarca; a lixeira do único contexto que sobra sem marca SHALL ficar desabilitada (Q8, AD-072)
26. WHEN o autor usa "Cancelar" ou Esc THEN o sistema SHALL descartar o rascunho e voltar ao detalhe sem gravar nada
27. WHEN o idioma ativo muda durante a edição THEN o sistema SHALL descartar o rascunho como em "Cancelar" (Assumptions)
28. IF o `save()` da edição falha THEN o sistema SHALL desfazer as mudanças no contexto (rollback), continuar em "Editando" com o rascunho e mostrar a linha "Não foi possível salvar. Tente de novo." (AD-065, Assumptions)

### S4: apagar uma palavra

**Acceptance Criteria**

29. WHEN o autor usa a lixeira da barra do detalhe (`captures/j2-b.png`) ou "Apagar palavra…" na edição THEN o sistema SHALL mostrar um alerta com o título "Apagar “<lema>”?", o texto "A palavra e os <n> contextos dela serão removidos deste Mac. Não dá para desfazer." ("o 1 contexto dela será removido" no singular), "Apagar" em vermelho e "Cancelar" como padrão (Q9, AD-070)
30. WHEN o autor usa "Cancelar" ou Esc no alerta THEN nada SHALL ser apagado e a tela volta como estava (na edição, com o rascunho)
31. WHEN o autor usa "Apagar" THEN `Vocabulary.deleteWord` SHALL apagar o `WordEntry` e suas `Occurrence`; a seleção vai para a palavra seguinte da lista (ou a anterior, se era a última; o estado vazio, se era a única); as contagens caem 1; o P1 deixa de sublinhar a palavra na próxima tradução; um P2 aberto com essa palavra volta ao estado de palavra não salva, e salvar ali cria a palavra de novo
32. The apagar SHALL remover do disco a imagem de cada contexto apagado (pela palavra ou pela lixeira da edição); um teste com store em disco confere que a pasta `_EXTERNAL_DATA` não tem mais esses arquivos
33. The apagar uma palavra SHALL manter intactas as outras palavras, os contextos delas e todo o histórico; um teste confere as contagens de `WordEntry`, `Occurrence` e `TranslationRecord` antes e depois
34. IF o `save()` do apagar falha THEN o sistema SHALL fazer rollback, manter a palavra e mostrar um alerta "Não foi possível apagar. Tente de novo." com "OK" (Assumptions)

### S5: contagens e "Apagar de vez" no A2

**Acceptance Criteria**

35. WHEN o autor abre Ajustes › Idiomas THEN cada idioma de estudo SHALL mostrar "<n> palavras · 0 para hoje" com o número real de `WordEntry` daquele par, como em `captures/a2-a.png` ("1 palavra" no singular; "para hoje" continua 0 até a fase 3)
36. WHEN o autor abre o menu de contexto (clique secundário) de uma linha de idioma de estudo no A2 THEN o sistema SHALL mostrar o item "Apagar de vez…", desabilitado quando é o único idioma da lista (Q6, AD-068)
37. WHEN o autor usa "Apagar de vez…" THEN o sistema SHALL mostrar um alerta com o título "Apagar <idioma> de vez?", o texto "As <n> palavras de <idioma>, com contextos e imagens, serão removidas deste Mac. O histórico de traduções fica. Não dá para desfazer." ("A 1 palavra … será removida" no singular), "Apagar de vez" em vermelho e "Cancelar" como padrão (Q9, AD-070); com 0 palavras o texto é "<idioma> será removido deste Mac. O histórico de traduções fica. Não dá para desfazer." (Assumptions)
38. WHEN o autor usa "Cancelar" ou Esc nesse alerta THEN nada SHALL ser apagado
39. WHEN o autor usa "Apagar de vez" THEN `Vocabulary.deleteStudyLanguage` SHALL apagar aquele `StudyLanguage` (só o par com o nativo atual) com as palavras, os contextos e as imagens; o idioma some do A2, do P0 e da barra lateral; se era o ativo, o primeiro da lista vira o ativo (regra do arquivar, AD-053) e o J2 mostra as palavras dele
40. WHEN o autor adiciona de novo pelo "+" um idioma apagado de vez THEN o sistema SHALL criar um par novo, com 0 palavras
41. The menu de contexto e o alerta SHALL ser o único caminho que apaga um idioma; "−" e "Arquivar" continuam só arquivando (AD-053)
42. IF o `save()` falha THEN o sistema SHALL fazer rollback, manter o idioma e mostrar "Não foi possível apagar. Tente de novo." (Assumptions)
43. The apagar um idioma SHALL manter intactos os `TranslationRecord` (todos), os outros idiomas de estudo e os pares do mesmo idioma de estudo com outro nativo; um teste confere as contagens antes e depois
44. The apagar um idioma SHALL remover do disco as imagens de todos os contextos dele; um teste com store em disco confere a pasta `_EXTERNAL_DATA`

### S6: O6, a primeira tradução

**Acceptance Criteria**

45. The `FirstTranslation` SHALL ter uma frase para cada idioma de estudo abaixo, com a palavra destacada; para qualquer outro idioma, não há O6 (Q7, AD-069)
    - `en` "The meeting was postponed until further notice." → "postponed"; `es` "La reunión se aplazó hasta nuevo aviso." → "aplazó"; `fr` "La réunion a été reportée jusqu'à nouvel ordre." → "reportée"; `de` "Wir müssen das Treffen verschieben." → "verschieben"; `it` "Dobbiamo rinviare la riunione." → "rinviare"; `pt-BR` e `pt-PT` "A reunião foi adiada até segunda ordem." → "adiada"; `ja` → sem O6
46. WHILE o idioma escolhido no O2 tem frase no O6 THE onboarding SHALL ter 6 indicadores de passo e o botão do O5 SHALL ser "Continuar"; sem frase, ou quando a tradução do par não está "Disponível" no O3, SHALL ter 5 indicadores e "Concluir" no O5, como na 1c (Assumptions); no O1, antes da escolha, vale o idioma pré-selecionado no O2
47. WHEN o autor usa "Continuar" no O5 com O6 THEN o sistema SHALL mostrar o O6 com o título "Sua primeira tradução", o subtítulo "Clique na palavra destacada para ver o card dela.", a linha "<estudo> → <nativo>", a frase com as palavras pontilhadas e a destacada com borda, a tradução da frase para o nativo feita na hora pelo tradutor do sistema, a linha "Salve a palavra no card para concluir. Ela será a primeira do seu vocabulário." e "Voltar", "Pular" e "Concluir" (desabilitado), como `captures/o6-a.png` sem o card
48. WHEN o autor clica numa palavra da frase THEN o sistema SHALL abrir o card compacto de `captures/o6-a.png` ancorado nela: lema e classe, tradução, "Ouvir" e "Lento", a primeira acepção do dicionário quando existe e o botão "Salvar e concluir"; sem explicação gerada nem "nesta frase" (nota do frame); as regras de lema, classe, dicionário e voz são as do P2 (2a)
49. WHEN o autor usa "Salvar e concluir" THEN o sistema SHALL salvar pela `Vocabulary.save` no `StudyLanguage` escolhido no O2, com a frase, a tradução da frase, a forma, a origem `typed` ("Digitado", Assumptions) e a data, e só depois de o `save()` voltar sem erro concluir o onboarding (criterion 51); se o store está na memória ou a gravação falha, valem as linhas do AD-065 e "Pular" continua disponível
50. WHEN o autor usa "Pular" no O6 THEN o sistema SHALL concluir sem salvar; WHEN usa "Voltar" THEN SHALL voltar ao O5
51. WHEN o onboarding é concluído (no O6, ou no O5 quando não há O6) THEN o sistema SHALL gravar `onboarding.completedVersion = 2` (door 3), fechar a janela e iniciar o app como na 1c; IF o app abre com `completedVersion` 1 ou 2 THEN o onboarding SHALL não aparecer (Q7)
52. WHILE o onboarding é revisto pelo A1 e a palavra do card já está salva com essa frase THE card SHALL mostrar "Salva · este contexto já está guardado" desabilitado (AD-062) e "Concluir" SHALL ficar habilitado; concluir no modo rever só fecha a janela (AD-050)
53. The linha "Rever o onboarding" do A1 (`captures/a1-a.png`) SHALL dizer "Mostra de novo os seis passos da primeira abertura" quando o idioma de estudo ativo tem O6 e "…os cinco passos…" quando não tem (AD-052, Assumptions)

### S7: dados de exemplo e canvas

**Acceptance Criteria**

54. WHERE o build é Debug THE item "Semear vocabulário de exemplo" da 2a SHALL também gravar os três contextos de "figure out" do `j2-b` (15 dez Digitado, 14 dez Seleção em Safari, 9 dez Captura de tela com uma imagem de exemplo gerada na hora) e um contexto para cada outra palavra, pelo `Vocabulary.save`, pulando o que já existe; o build Release continua sem o item (Q12)
55. WHEN o J2, o O6 e o A2 ficam prontos THEN os canvases SHALL ter `data-doan-implements` em `j2-b`, `j2-b-vazio`, `j2-editar`, `o6-a` e `a2-a`; dois frames novos com os alertas de apagar palavra e apagar idioma de vez (AD-070); os estados de falha ao salvar a edição e ao apagar (Q16); notas dizendo que o estado de revisão, "próxima em…", "Vencem hoje" e os contadores de revisão "não estão no código (fase 3)" (AD-066), que a pronúncia vem do dicionário (AD-071) e as frases do O6 por idioma (AD-069); a nota do `a2-a` com o menu de contexto; `doan check` passa

### Transversal

56. The app SHALL não fazer nenhuma chamada de rede nova; `NoNetworkTests` passa
57. The J2 e os alertas SHALL ter navegação por teclado e VoiceOver: ↑/↓ na lista, Tab pelos chips, busca, botões e campos; os chips anunciam se estão marcados; as lixeiras têm os rótulos "Apagar palavra" e "Remover contexto"/"Manter contexto"; Esc cancela a edição e os alertas

## Out of scope

| Excluded | Why |
| --- | --- |
| Estado de revisão na lista e no detalhe, "próxima em…", filtro "Vencem hoje", contadores "Revisão <n>" e "<n> para hoje" reais | Fase 3, com o `ReviewState` (Q1, AD-066) |
| A6 Dados (exportar, apagar todos os dados) | Fase 3 (F6.4) |
| Ação ao clicar na miniatura da captura (ampliar, Quick Look) | O frame não desenha; criterion 10 |
| Lista de idiomas arquivados no A2 e apagar um arquivado | Não desenhada (1c, Q5); "+" traz um arquivado de volta |
| Desfazer (⌘Z) depois de apagar | Não desenhado; a confirmação é a proteção (Must never) |
| Juntar duas palavras ou mover um contexto para outra palavra | Q5: a chave é fixa; não desenhado |
| Mostrar o O6 a quem já concluiu o onboarding | Q7 |
| Textos novos no `Localizable.xcstrings` | Fase 4 (AD-045) |
| Editar a definição do dicionário | Nota do `j2-editar`: "não é editável" |

## Assumptions

| Assumption | Chosen default | Rationale | Confirmed? |
| --- | --- | --- | --- |
| Origem do contexto salvo no O6 | `typed`, que aparece como "Digitado" | Q13 | y |
| A1 com idioma sem O6 | "cinco passos" quando o idioma ativo não tem O6, "seis" quando tem | Q14 | y |
| O6 sem tradução instalada | Sem O6 (O5 conclui) quando a tradução do par não está "Disponível" no O3 | Q15 | y |
| Falha ao gravar a edição ou o apagar | Rollback e "Não foi possível salvar. Tente de novo." na edição; alerta "Não foi possível apagar. Tente de novo." com "OK" ao apagar | Q16; os estados entram no canvas (criterion 55) | y |
| Trocar o idioma ativo durante a edição | Descarta o rascunho, como "Cancelar" | Q17 | y |
| Opções do campo "Classe" | As 10 classes da 2a, "phrasal verb", "expressão" e "Sem classe" | Q18 | y |
| Texto do alerta de apagar idioma com 0 palavras | "<idioma> será removido deste Mac. O histórico de traduções fica. Não dá para desfazer." | Q19 | y |
| Chips com o menu de filtro | Chips e menu são o mesmo estado; "Todas" limpa os filtros mas não a busca | Q2: "Combina com os chips" | y |
| Data do filtro | "Últimos 7 dias" = hoje e os 6 dias anteriores, pela data de qualquer contexto, no fuso do sistema | Q2 lista os dois períodos; a data de um contexto é a única que a palavra tem por contexto | y - Q2 |

**Open questions:** none - all resolved or logged above.

## Answers

- Q1 revisão no J2: "Ocultar e desabilitar (Recomendado) — Estado e "próxima em…" não aparecem até a fase 3; o chip "Vencem hoje" aparece desabilitado (AD-013); Revisão sem contador." - criteria 2, 5, 6, 15; AD-066; Out of scope
- Q2 filtros: "Menu Classe/Origem/Data (Recomendado) — Menu do sistema com três grupos: Classe (as presentes no vocabulário), Origem (Digitado, Seleção, Captura) e Data (Últimos 7 dias, Últimos 30 dias). Combina com os chips; situação só na fase 3." - criteria 16, 17; Assumptions
- Q3 ordem: "Contexto mais recente (Recomendado) — A palavra que ganhou o contexto mais recente vem primeiro; salvar de novo a traz para o topo." - criterion 4
- Q4 must never: "Apagar sem confirmar — Uma palavra, um idioma ou um contexto some sem o autor confirmar (ou sem ter clicado em Salvar na edição).,Apagar além do pedido — Apagar uma palavra/idioma leva junto palavras de outro idioma, o histórico de traduções ou contextos de outra palavra.,Imagem órfã — A imagem de uma captura continua no disco depois que o contexto, a palavra ou o idioma foi apagado.,Editar perde dados — Editar e salvar uma palavra perde contextos, separa ou junta palavras sem o autor pedir, ou apaga a explicação." - Must never; criteria 22–34, 38–44
- Q5 editar lema: "Chave fixa (Recomendado) — O lema editado só muda o que aparece; novas formas continuam caindo no mesmo card. Nunca junta nem separa palavras." - criterion 22; door 2; AD-067
- Q6 apagar idioma: "Menu de contexto, histórico fica (Recomendado) — Clique direito na linha do idioma → "Apagar de vez…" com confirmação. Apaga o idioma, palavras, contextos e imagens; o histórico de traduções fica. Desabilitado se é o único idioma." - criteria 36, 37, 39, 43, 44; AD-068
- Q7 O6: "Frases prontas; sem frase, pula (Recomendado) — Frases fixas para en, es, fr, de, it, pt; a tradução para o nativo é feita na hora. Outro idioma: o O6 não aparece (5 passos). Instalação que já concluiu não vê o O6." - criteria 45, 46, 47, 51; door 3; AD-069
- Q8 contextos na edição: "Sai ao Salvar; último travado (Recomendado) — A lixeira risca o contexto; só sai ao clicar Salvar, Cancelar desfaz. A lixeira do último contexto fica desabilitada (para isso existe "Apagar palavra…")." - criteria 25, 26; AD-072
- Q9 confirmações: "Aprovar e desenhar (Recomendado) — Uso esses textos (botão destrutivo em vermelho, Cancelar padrão) e acrescento os dois alertas aos canvases J2 e A2 no build." - criteria 29, 37, 55; AD-070
- Q10 pronúncia: "A do dicionário, quando houver (Recomendado) — Mostra a transcrição que o dicionário do sistema devolve para o lema, entre barras; sem dicionário ou sem transcrição, a linha não aparece." - criterion 8; AD-071
- Q11 busca: "Palavra, tradução e frases (Recomendado) — Lema, formas encontradas, tradução e as frases dos contextos (e suas traduções), sem diferenciar maiúsculas e acentos." - criterion 11
- Q13 origem do O6: "\"Digitado\" (Recomendado) — Usa a origem que já existe; sem valor novo gravado nem texto novo." - criterion 49; Assumptions
- Q14 A1 passos: "Cinco ou seis conforme o idioma (Recomendado) — \"seis\" quando o idioma ativo tem O6, \"cinco\" quando não tem." - criterion 53; Assumptions
- Q15 O6 sem modelo: "Pula o O6 (Recomendado) — O onboarding termina no O5 com 5 passos, como quando o idioma não tem frase." - criterion 46; Assumptions
- Q16 falhas: "Aprovar (Recomendado) — Mesmo padrão do AD-065 da 2a; os estados entram no canvas." - criteria 28, 34, 42, 55; Assumptions
- Q17 troca de idioma na edição: "Descarta, como Cancelar (Recomendado) — O rascunho some; nada gravado muda. Sem alerta novo." - criterion 27; Assumptions
- Q18 classe: "Classes da 2a + extras (Recomendado) — substantivo, verbo, adjetivo, advérbio, pronome, preposição, conjunção, interjeição, determinante, numeral, phrasal verb, expressão e \"Sem classe\"." - criterion 20; Assumptions
- Q19 alerta com 0 palavras: "Aprovar (Recomendado) — Usa esse texto quando o idioma não tem palavras." - criterion 37; Assumptions
- Q12 dados de exemplo: "Só no build Dev — Um item de menu no build Dev cria palavras de exemplo no store "Verbula Dev"." - criterion 54

## Differences from the source

| Source shows | Product shows | Confirmed |
| --- | --- | --- |
| `j2-b`, `j2-editar`: estado de revisão em cada linha ("Aprendendo", "Vence hoje", "Nova", "Em dia") e "Aprendendo · próxima em 2 dias" no detalhe | Nada até a fase 3 | y - AD-066 |
| `j2-b`: "Revisão 12" na barra lateral | "Revisão" sem contador | y - AD-066 |
| `j2-b`: chip "Vencem hoje" ativo | Desabilitado até a fase 3 | y - AD-066 |
| `j2-b`: pronúncia em IPA "/ˈfɪɡjər aʊt/" | A pronúncia do dicionário do sistema, na notação dele ("/ˌpōs(t)ˈpōn/"); nada para phrasal verbs e quando o dicionário não traz | y - AD-071 |
| `a2-a`: "124 palavras · 18 para hoje" | "<n> palavras · 0 para hoje" até a fase 3 | y - AD-066 |
| `a2-a`: nota "Apagar de vez fica no menu do idioma" sem o menu desenhado | Menu de contexto da linha com "Apagar de vez…" e o alerta de Q9 | y - AD-068 |
| `o6-a`: só a frase em inglês | Uma frase por idioma (en, es, fr, de, it, pt); outros idiomas não têm O6 | y - AD-069 |
| `j2-b`, `j2-editar`: coluna da lista com 290 pt | 300 pt (criterion 14); o terceiro contexto do `j2-editar`, com a miniatura, quebra em duas linhas (frames sincronizados) | y - AD-108 |
| `j2-editar`: "*how*, *why*, *what*" em itálico no campo da explicação | O campo mostra o Markdown cru, com asteriscos; o detalhe do J2 e o P2 mostram itálico (frame sincronizado) | y - AD-109 |

## Sources

- `PRD.md`, F5.4, telas J2 e O6, A2, Riscos ("permitir editar o card"), Decisões ("Remover um idioma de estudo") - binding
- Issue #9 - Build phase 2b: vocabulary, O6 and delete
- `.specs/features/phase-1c-onboarding-languages/plan.md` e `.specs/features/phase-2a-word-card/plan.md` - Out of scope que passou para a 2b (AD-057); doors que esta fase usa
- Canvas `.doan/canvases/3-main-window.html`, frames `j2-b`, `j2-b-vazio`, `j2-editar`; `.doan/canvases/1-installation-onboarding.html`, frame `o6-a`; `.doan/canvases/4-settings.html`, frames `a2-a`, `a1-a` - binding - exportados em 2026-12-18 com `doan render`
- ![j2-b](captures/j2-b.png) - binding - lista, chips, detalhe e ocorrências
- ![j2-b-vazio](captures/j2-b-vazio.png) - binding - vocabulário vazio
- ![j2-editar](captures/j2-editar.png) - binding - edição do card
- ![o6-a](captures/o6-a.png) - binding - O6 com o card compacto
- ![a2-a](captures/a2-a.png) - binding - contagens no A2
- ![a1-a](captures/a1-a.png) - binding - linha "Rever o onboarding"
