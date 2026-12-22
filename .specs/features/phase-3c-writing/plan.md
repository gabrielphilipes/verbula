# Phase 3c - Writing mode (J3, F7)

**Approved**: 2026-12-22 - user: "Aprovado!"
**Settled mid-build:** 2026-12-22 - user: "Esconde as correções no j3-natural-falha, como no canvas" - depois de "Mais natural" falhar, nenhuma correção nem subtítulo aparecem até editar o texto ou pedir Mais natural de novo (criterion 27)
**Review:** sent at cae3162
**Fix pass:** done - ⌘Z do J3 usa a pilha do texto com o foco em qualquer lugar da janela (achado 1); parágrafos com o mesmo texto aplicam cada um a sua correção (achado 2); a correção nunca cria quebra de linha (achado 3); rodapé com o selo logo abaixo do texto, "Ignorar" só no card ativo, ✓ verde, aviso contornado, "Reescrevendo…" sem aparência desabilitada e sem correção ativa enquanto reescreve (linhas differs de j3-b, j3-carregando, j3-sem-erros, j3-falha, j3-outro-idioma, j3-longo, j3-natural); j3-natural-falha decidido pelo usuário (Settled mid-build)
**Break the plan:** round 1 - critical: 2, high: 6 - (C1) uma reescrita que chegava depois de trocar de idioma gravava o texto no rascunho do outro idioma: todo resultado (correção, explicação, reescrita) leva o idioma e o texto pedidos e é descartado se mudaram, e trocar de idioma cancela o que está em andamento (criteria 7b, 26); (C2) depois de "Apagar todos os dados" o ⌘Z ou um resultado atrasado devolvia o texto apagado: apagar cancela o trabalho em andamento e zera a pilha de undo (criterion 23); (H1) aplicar uma correção deslocava as faixas das outras do mesmo parágrafo: as outras são deslocadas pela diferença e Aplicar todas vai do fim para o começo (criteria 10, 19); (H2) o undo do editor não estava verificado: spike com `NSTextView` e um `UndoManager`/`NSTextStorage` do documento, digitação e trocas na mesma pilha, que sobrevive à troca de view (External behavior, criterion 22); (H3) explicações fixas em pt-BR: vão no idioma nativo do par, e as linhas citam o idioma de estudo (criteria 11, 13); (H4) "palavra por palavra" quebrava em japonês/chinês: palavras vêm do `NLTokenizer` do idioma de estudo (criterion 5); (H5) "Salvar" podia ficar pendurado sem `.translationTask`: o provedor do J3 vive na janela principal e, se ela fecha, o pedido é cancelado e o botão volta (criterion 31); (H6) pedidos em paralelo não verificados: spike de 6 em paralelo, sem erro, atendidos em fila; `rateLimited` (app em segundo plano) deixa o parágrafo pendente até o app voltar, sem linha de falha (External behavior, criterion 16b)
**Issue:** #13 (Build phase 3c — writing mode (F7, J3))

## Problem

O autor escreve e-mails e mensagens em inglês fora do Verbula e não tem onde conferir o texto: o J3 "Escrever" aparece desabilitado na barra lateral (`Verbula/MainWindow/MainWindowView.swift:135`, AD-004), então erros como "I didn't received" ou "send it until friday" saem no e-mail sem que ele saiba, e a palavra que faltava ("by") nunca entra no vocabulário. O PRD pede o modo na fase 3 (F7.1–F7.5, persona "Vai responder um e-mail no idioma de estudo | Escreve no modo de escrita | Versão corrigida e explicação de cada erro"). A evidência de qualidade é a fase 0 (`docs/phase-0-api-limits.md:140-158`: o modelo acerta metade das correções simples) e o spike desta fase (External behavior).

Quando a 3c estiver pronta, o autor abre Escrever, escreve em inglês e, a cada pausa, vê os trechos errados sublinhados, a lista de correções com uma explicação curta em português gerada no Mac, aplica ou ignora cada uma (ou todas), pede uma versão mais natural no tom formal ou casual, salva como card a palavra nova que a correção trouxe, e encontra o texto onde deixou ao voltar. Sem o modelo do dispositivo, Escrever não aparece.

## Must never

| Must never | Mechanism | Criterion |
| --- | --- | --- |
| Mudar o texto sem pedir: o texto só muda por Aplicar, Aplicar todas ou Mais natural, e o ⌘Z desfaz (Q4) | `WritingDocument` (Writing) é o único dono do texto, do `NSTextStorage` e do `UndoManager` de cada idioma; todo resultado leva o idioma e o texto pedidos e é descartado se mudaram; correções e reescritas chegam como propostas e só `apply`, `applyAll` e `replaceWithRewrite` mudam o texto, cada um numa ação de undo; teste: receber correções não muda o texto | 7b, 8, 10, 22, 23, 26 |
| Perder o que escrevi: trocar de seção, de idioma ou fechar a janela não apaga o texto (Q4); sair do app também não (Q6) | `WritingDrafts` grava o rascunho por idioma de estudo a cada mudança, antes de trocar de idioma e ao sair do app; o modelo do J3 vive no `MainWindowController`, não na view; uma reescrita ou correção de outro idioma nunca chega ao rascunho atual; teste de ida e volta e de troca de idioma | 7b, 21, 22, 26 |
| Sublinhar o lugar errado: nenhuma correção aponta trecho fora do texto, troca que não muda nada, ou correção velha depois de uma edição (Q4) | Aplicar uma correção desloca as faixas das outras do mesmo parágrafo pela diferença; os trechos saem do diff (`WritingDiff`) entre o parágrafo enviado e o corrigido, nunca de posições ditas pelo modelo; `CorrectionFilter` descarta trocas vazias e sobrepostas; cada resultado carrega o texto do parágrafo pedido e é descartado se o parágrafo mudou; editar um parágrafo tira na hora as correções dele | 5, 6, 7, 9, 10, 19 |
| Traduzir em vez de corrigir: se o modelo devolver o parágrafo em outro idioma, nada vira correção (Q4) | `ParagraphLanguage` (NaturalLanguage restrito ao par, como `DirectionDetector`) confere o parágrafo enviado e o devolvido; fora do idioma de estudo, o parágrafo fica sem correções | 11, 12 |
| (herdado da 3b) Apagar deixa restos: depois de "Apagar todos os dados" nenhum texto do J3 volta, nem por ⌘Z nem por resultado atrasado | `WritingDocument.erase()` cancela o trabalho em andamento, zera textos e pilhas de undo de todos os idiomas, e `WritingDrafts` apaga as chaves; teste | 23 |
| (herdado) Nenhuma chamada de rede; o texto não sai do Mac | Só FoundationModels, NaturalLanguage e Translation locais; `NoNetworkTests` cobre o pacote | 33 |

## External behavior

| Behavior relied on | Verified by | Evidence |
| --- | --- | --- |
| `LanguageModelSession.respond(to:generating:)` com um `@Generable` de um campo ("the same paragraph with only its mistakes fixed") devolve o parágrafo corrigido com poucas mudanças, em 0,7–3,8 s por parágrafo, e devolve igual um parágrafo correto ou em português | sandbox | 2026-12-21, macOS 27.2.1, pacote em `/tmp/v3c-spike`: "didn't received"→"didn't receive", "friday"→"Friday", "go/talk"→"went/talked", "doesn't knows nothing"→"doesn't know anything"; "I have 30 years", "explain me", "until friday", "am needing" passaram sem correção; "Eu quero saber…" voltou igual |
| Corrigir o texto inteiro de uma vez junta os parágrafos numa linha (quebras perdidas); a reescrita do e-mail inteiro também | sandbox | 2026-12-21, mesmo spike: o e-mail de 4 parágrafos voltou numa linha só nas duas chamadas; por isso tudo roda por parágrafo (Q11) |
| Pedir a lista de correções ao modelo devolve trocas vazias ("30 years → 30 years"), sobrepostas ("Yesterday I → Yesterday I went" junto com "go → went") e leva 2–7 s | sandbox | 2026-12-21, primeira rodada do spike; por isso o diff (Q2) |
| A explicação de uma troca em pt-BR (sessão própria, uma frase) sai em ~1,5–1,9 s; 2 de 5 boas, 2 vagas, 1 errada ("A preposição *de* deve vir antes…") | sandbox | 2026-12-21; risco aceito na Q1, com o selo "gerado no dispositivo" |
| "Mais natural" (reescrita com tom na instrução) deu formal "Dear Sarah… I require it…" e casual "Hey Sarah… Thanks a bunch" sem traduzir | sandbox | 2026-12-21 |
| Um texto acima da janela de contexto falha com `LanguageModelSession.GenerationError` ("Content contains 8169 tokens, which exceeds the maximum allowed context size of 4096") | sandbox | 2026-12-21; o parágrafo fica sem correções com a linha do `j3-longo` (Q11) |
| Cancelar a `Task` de uma geração termina com `CancellationError` | sandbox | 2026-12-21; uma edição no meio cancela a correção em andamento (Q3) |
| Duas requisições na mesma sessão falham com `concurrentRequests`; cada pedido usa uma sessão própria | test | fase 2a, `WordExplainer` (`VerbulaKit/Sources/Lexicon/WordExplainer.swift:7`) |
| Um pedido pode falhar por `guardrailViolation` (conteúdo sensível); tratado como falha do parágrafo | doc | https://developer.apple.com/documentation/foundationmodels/languagemodelsession/generationerror |
| Seis sessões em paralelo, cada uma com um pedido, terminam todas sem erro; o modelo as atende uma de cada vez (~0,6 s cada; a última em 5,6 s) | sandbox | 2026-12-21, `withTaskGroup` com 6 `LanguageModelSession` no spike |
| Um `NSTextView` com `allowsUndo` e um `UndoManager` dado pelo delegado (`undoManager(for:)`) põe a digitação e as trocas feitas por código (`shouldChangeText`/`replaceCharacters`/`didChangeText`) numa só pilha: ⌘Z desfaz na ordem; um `NSTextView` novo sobre o mesmo `NSTextStorage` e o mesmo `UndoManager` continua desfazendo | sandbox | 2026-12-21, spike: "digita, troca, digita" → undo tirou " today", depois a troca; uma view nova desfez a digitação |
| Com o app em segundo plano o sistema pode limitar pedidos com `GenerationError.rateLimited` | doc | https://developer.apple.com/documentation/foundationmodels/languagemodelsession/generationerror/ratelimited(_:) |
| `SystemLanguageModel.default.availability` e `supportsLocale(_:)` dizem se o modelo roda e se fala um idioma | test | `WordExplainer.isAvailable(for:)` (`WordExplainer.swift:12`), em uso desde a 2a |
| A tradução da palavra e da frase precisa de uma view visível com `.translationTask` (AD-009) | test | fase 2a/2b, `WordCardController`/`HistoryWords` (`Verbula/MainWindow/HistoryWords.swift:22`) |

## Shape

Reusa `WordExplainer.isAvailable`/sessões por pedido (Lexicon), `WordTarget`/`WordLookup`/`Vocabulary.save`/`ExplanationJobs` para salvar como no P4, `AppleTranslationProvider` para as traduções e `DirectionDetector` como base da verificação de idioma; as regras que mudam o resultado (separar parágrafos, diff, filtros, correção velha, idioma, quando há "Salvar", contagem, rascunho) ficam no novo alvo `Writing` do VerbulaKit e rodam com `swift test` (AD-002).

1. o autor digita no editor do J3 -> `WritingView` (new) entrega o texto ao `WritingDocument` (door 3), que separa parágrafos (`Paragraphs`) e, depois de 1,5 s sem digitar, pede os parágrafos mudados
2. `WritingDocument` -> `WritingModel` (door 3) - uma sessão do modelo por parágrafo devolve o parágrafo corrigido; `ParagraphLanguage` confere idioma da entrada e da saída
3. `WritingDiff` (door 3) - compara palavra por palavra e devolve as trocas com faixas no parágrafo; `CorrectionFilter` tira vazias e sobrepostas; resultado velho é descartado
4. `WritingModel` (door 3) - uma sessão por troca gera a explicação em pt-BR, que chega depois
5. o autor usa Aplicar/Ignorar/Aplicar todas/Mais natural -> `WritingDocument` muda o texto numa ação de undo; `WritingDrafts` (door 2) grava o rascunho
6. "Salvar “by”" -> `WordTarget` (exists) acha a palavra na frase corrigida, `AppleTranslationProvider` (exists) traduz palavra e frase, `Vocabulary.save` (exists) grava `WordEntry` + `Occurrence` com origem `writing` (door 1), `ExplanationJobs` (exists) gera a explicação
7. out: J2, J1 e a exportação completa leem a origem `writing` ("Escrita"); `StoreEraser` (exists) e `WritingDrafts` (door 2) apagam os rascunhos em "Apagar todos os dados"

```mermaid
flowchart LR
    V["WritingView (new)"] -->|1. texto| D["WritingDocument (door 3)"]
    D -->|2. parágrafo mudado, após 1,5 s| M["WritingModel (door 3)"]
    M -->|2. corrigido + idioma| L["ParagraphLanguage (door 3)"]
    M -->|3. original x corrigido| F["WritingDiff + CorrectionFilter (door 3)"]
    F -->|3. trocas| D
    M -->|4. explicação por troca| D
    V -->|5. Aplicar / Mais natural| D
    D -->|5. rascunho| R[("WritingDrafts (door 2)")]
    V -->|6. Salvar| S["WordTarget + AppleTranslationProvider + Vocabulary.save (exists)"]
    S -->|6. explicação| X["ExplanationJobs (exists)"]
    S -->|7. Occurrence origin writing| J["J2 / J1 / FullExport (exists)"]
    E["StoreEraser (exists)"] -->|7. apaga| R
```

**Changes underneath**

| Front | What changes |
| --- | --- |
| domain | `RecordOrigin` ganha `writing` ("Escrita"); hoje só `typed`, `selection`, `capture` - quem decide por ela: `OriginLabel` (`VerbulaKit/Sources/Translate/History/OriginLabel.swift:16`), `HistoryFormatting.originAndDate/originName/symbol` (`Verbula/MainWindow/HistoryFormatting.swift:29,44,53`), `VocabularyFormatting.dateAndOrigin` (`Verbula/MainWindow/VocabularyFormatting.swift:55`), `ReviewFormatting.originAndDate` (`Verbula/MainWindow/ReviewFormatting.swift:52`), `VocabularyFilterBar` (`Verbula/MainWindow/VocabularyFilterBar.swift:47`), `VocabularyFilters` (`VerbulaKit/Sources/Study/VocabularyList.swift:216,256,270,325`) |
| stored data | nada a migrar: `Occurrence.origin` já é texto; leitores antigos caem em `.typed` para valores desconhecidos (`VocabularyList.swift:109`, `HistoryEntry.swift:73`), e a 3c ensina o valor novo antes de gravá-lo. Rascunhos novos em `UserDefaults` |
| readers | J2 (linha de origem e filtro), J1 (linha de origem do card), exportação completa (`contexts.csv`, coluna `origin`), J4 nunca recebe `writing` (o histórico não grava escritas) |
| shared code | `RecordOrigin` (`VerbulaKit/Sources/Translate/History/HistoryEntry.swift:5`) - callers: os da linha domain, mais `FullExport.swift:117,134` (grava o valor cru) e `Vocabulary.swift:214`; `MainSidebar.row` (`MainWindowView.swift:148`) deixa de servir ao Escrever; `MainWindowController.dataWasErased` (`Verbula/MainWindow/MainWindowController.swift:84`) passa a limpar o J3; `AppShell` (`Verbula/AppShell/AppShell.swift:122`) chama `dataWasErased`, que apaga os rascunhos (`WritingDocuments.eraseAll`) |

```mermaid
erDiagram
    StudyLanguage ||--o{ WordEntry : "tem"
    WordEntry ||--o{ Occurrence : "contextos"
    StudyLanguage ||--o| WritingDraft : "rascunho (UserDefaults)"
```

New: `Occurrence.origin = "writing"` (door 1); `WritingDraft` por idioma de estudo em `UserDefaults` (door 2), não no SwiftData. One-way constraints: o valor `writing` (door 1); as chaves `writing.draft.<id>` e `writing.tone` (door 2).

```mermaid
stateDiagram-v2
    [*] --> Vazio
    Vazio --> Esperando : digita
    Esperando --> Corrigindo : 1,5 s sem digitar
    Corrigindo --> Esperando : edita o parágrafo (cancela)
    Corrigindo --> ComCorrecoes : trocas válidas
    Corrigindo --> SemCorrecoes : nenhuma troca
    Corrigindo --> Falha : erro do modelo
    Corrigindo --> OutroIdioma : parágrafo fora do idioma de estudo
    Corrigindo --> Longo : passa da janela de contexto
    ComCorrecoes --> Esperando : Aplicar / Ignorar / edita
    Falha --> Corrigindo : Tentar de novo
    ComCorrecoes --> Reescrevendo : Mais natural
    SemCorrecoes --> Reescrevendo : Mais natural
    Reescrevendo --> Esperando : texto trocado (⌘Z desfaz)
    Reescrevendo --> FalhaReescrita : erro do modelo
```

Os estados são por parágrafo; o inspetor mostra a soma (`j3-carregando` enquanto algum parágrafo corrige).

## Surface

None - nothing consumed outside: o J3 é uma tela local, sem rota nem API.

## Landing

| One-way door | Literal shape | Alternative rejected |
| --- | --- | --- |
| 1. Origem de contexto gravada | `RecordOrigin.writing`, valor `"writing"` em `Occurrence.origin` e na coluna `origin` do `contexts.csv`; rótulo "Escrita"; sem `sourceAppName` (Q8) | reusar `typed`: o J2 não distingue o que veio do J3 (Q8) |
| 2. Rascunho e tom em `UserDefaults` | `writing.draft.<studyLanguageID uuid minúsculo>` = texto (String); `writing.tone` = `"formal"` ou `"casual"`, ausente = formal (Q6, Q12) | entidade SwiftData: muda o schema (AD-003), entra na exportação completa, que a Q6 exclui |
| 3. Módulo novo `Writing` no VerbulaKit | `.target(name: "Writing", dependencies: ["Capabilities", "Translate", "Lexicon"])`, produto `Writing`, no teste `VerbulaKitTests`; o PRD já nomeia o módulo | regras no app ou em `Lexicon`: o app não roda com `swift test` (AD-002) e `Lexicon` é sobre palavras, não textos |

- Nothing else in this change is hard to reverse

## Criteria

### S1: Escrever e ver a primeira correção (P1)

O autor abre Escrever, escreve um parágrafo com erro, para de digitar e vê o trecho sublinhado e a correção no inspetor, e aplica.

**Acceptance Criteria**

1. WHERE o modelo do dispositivo roda no Mac e suporta o idioma nativo e o de estudo do par ativo, a barra lateral SHALL mostrar "Escrever" habilitado; IF não, THEN o item SHALL sumir da barra lateral (F7.5, Q12-1)
   - macOS 15 → some; modelo `.available` e suporta pt-BR e en → aparece; suporta pt-BR mas não o idioma de estudo → some
2. IF o J3 está aberto e o par ativo muda para um sem suporte THEN a janela SHALL ir para Vocabulário do idioma novo, e o rascunho do anterior fica guardado (Q14)
3. WHEN o autor abre Escrever sem texto THEN a tela SHALL ser a de `.specs/features/phase-3c-writing/captures/j3-vazio.png`
4. WHEN o autor para de digitar por 1,5 s THEN cada parágrafo que mudou desde o último pedido SHALL ser enviado ao modelo numa sessão própria; parágrafo vazio ou só com espaços não é enviado (Q3, Q11)
   - edita só o 2º de 3 parágrafos → 1 pedido; digita de novo antes de 1,5 s → nenhum pedido
5. WHEN o parágrafo corrigido chega THEN `WritingDiff` SHALL comparar as palavras do `NLTokenizer` (unidade `.word`) do idioma de estudo e devolver cada troca como palavras seguidas do original (com faixa no parágrafo) e o texto que as substitui; trocas separadas por uma palavra igual são duas (Q2)
   - "I didn't received the report" / "I didn't receive the report" → 1 troca "received"→"receive"; "send it until friday?" / "send it by Friday?" → 1 troca "until friday"→"by Friday"; quebras e espaços duplicados no original não viram troca; ja "昨日学校に行きます" / "昨日学校に行きました" → 1 troca só nas palavras mudadas, não no parágrafo inteiro
6. The `CorrectionFilter` SHALL descartar troca cujo original e substituto são iguais e troca que se sobrepõe a outra; nenhuma faixa SHALL cair fora do parágrafo (Q1, Q4)
   - "years"→"years" → descartada; faixa no fim exato do parágrafo → aceita
7. IF o parágrafo foi editado depois do pedido THEN a resposta SHALL ser descartada, e editar um parágrafo SHALL tirar na hora os sublinhados e as correções dele e cancelar o pedido em andamento (Q3, Q4)
7b. WHEN o idioma de estudo ativo muda ou o texto pedido mudou THEN toda correção, explicação ou reescrita em andamento daquele pedido SHALL ser cancelada ou descartada ao chegar, sem mudar o texto nem o rascunho de nenhum idioma
   - "Mais natural" em Inglês, troca para Espanhol antes de terminar → rascunho de Espanhol igual, rascunho de Inglês igual ao de antes
8. WHEN correções chegam THEN o texto do editor SHALL continuar igual, caractere por caractere (Q4)
9. WHEN há correções THEN o editor SHALL sublinhar cada trecho e o inspetor SHALL listar "original → correção" na ordem do texto, como em `.specs/features/phase-3c-writing/captures/j3-b.png`
10. WHEN o autor usa "Aplicar" numa correção THEN o trecho SHALL ser trocado pela correção, só essa correção sai da lista, as outras do mesmo parágrafo SHALL continuar apontando os mesmos trechos (faixas deslocadas pela diferença de tamanho) e ⌘Z SHALL desfazer a troca (Q4)
   - aplica "received"→"receive" e "until friday" continua sublinhado em "until friday"

### S2: Correções completas e estados do J3 (P1)

**Acceptance Criteria**

11. IF o parágrafo enviado não está no idioma de estudo THEN ele SHALL ficar sem correções e o inspetor SHALL mostrar "1 parágrafo não está em <idioma de estudo, minúsculo> e ficou sem correções." (plural: "<n> parágrafos não estão em <idioma> e ficaram sem correções."); o placeholder do vazio também usa o idioma ("Escreva em espanhol. …"), como em `.specs/features/phase-3c-writing/captures/j3-outro-idioma.png` (Q4)
   - a verificação usa NaturalLanguage restrito ao par e só marca outro idioma com o idioma nativo à frente e 4 palavras ou mais; "Hi Sarah," e "Gabriel" → tratados como idioma de estudo
12. IF o parágrafo devolvido pelo modelo não está no idioma de estudo THEN nenhuma troca dele SHALL ser mostrada (Q4)
13. WHEN uma correção é mostrada THEN a explicação no idioma nativo do par SHALL ser gerada numa sessão própria e aparecer sob a troca quando chegar, e o editor SHALL mostrar o selo "gerado no dispositivo" (F7.2, Q1)
14. WHILE algum parágrafo está sendo corrigido há mais de 300 ms o inspetor SHALL mostrar "Corrigindo…", como em `.specs/features/phase-3c-writing/captures/j3-carregando.png`; as correções dos outros parágrafos ficam
15. WHEN o texto tem parágrafos corrigidos e nenhuma correção visível THEN a tela SHALL ser a de `.specs/features/phase-3c-writing/captures/j3-sem-erros.png` ("Nenhuma sugestão", "Nenhuma correção neste texto.")
16. IF a correção de um parágrafo falha (erro do modelo, `guardrailViolation`) THEN o inspetor SHALL mostrar "Não foi possível corrigir. Tente de novo." com "Tentar de novo", como em `.specs/features/phase-3c-writing/captures/j3-falha.png`; "Tentar de novo" pede de novo só os parágrafos que falharam
16b. IF um pedido falha com `rateLimited` THEN o parágrafo SHALL ficar pendente, sem linha de falha, e ser pedido de novo quando o app voltar a ficar ativo
17. IF um parágrafo passa da janela de contexto do modelo THEN ele SHALL ficar sem correções e o inspetor SHALL mostrar "1 parágrafo é longo demais para corrigir. Divida-o em partes menores.", como em `.specs/features/phase-3c-writing/captures/j3-longo.png` (Q11)
18. WHEN o autor usa "Ignorar" THEN a correção SHALL sumir do editor e da lista até o parágrafo dela mudar (Q12-3)
19. WHEN o autor usa "Aplicar todas" THEN todas as correções visíveis SHALL ser aplicadas do fim do texto para o começo, numa só ação que um ⌘Z desfaz; sem correções visíveis o botão fica desabilitado (Q12-4)
20. The J3 SHALL mostrar no subtítulo "<n> sugestões" ("1 sugestão") contando as correções visíveis, e nenhum subtítulo com 0 enquanto nada foi corrigido (Q12-5)

### S3: O texto não se perde (P1)

**Acceptance Criteria**

21. WHEN o texto muda THEN o rascunho do idioma de estudo ativo SHALL ser gravado em `writing.draft.<id>`; WHEN o J3 abre, o idioma muda ou o app reabre THEN o editor SHALL mostrar o rascunho daquele idioma (Q4, Q6)
   - escreve em Inglês, troca para Espanhol (vazio), volta → texto em inglês; sai do app e reabre → mesmo texto
22. WHEN o autor troca de seção ou fecha a janela THEN o texto, as correções e o undo SHALL continuar ao voltar, enquanto o app está aberto: o editor é um `NSTextView` sobre o `NSTextStorage` e o `UndoManager` do `WritingDocument` daquele idioma, e digitação, Aplicar, Aplicar todas e Mais natural entram na mesma pilha (Q4)
23. WHEN "Apagar todos os dados" termina THEN todo trabalho do modelo em andamento SHALL ser cancelado, todos os rascunhos SHALL ser apagados, as pilhas de undo de todos os idiomas SHALL ficar vazias (⌘Z não devolve nada) e o J3 SHALL ficar vazio; a exportação completa SHALL não incluir rascunhos (Q6)
24. The tom SHALL começar em Formal e o app SHALL lembrar a última escolha em `writing.tone` (Q12-2)

### S4: Mais natural (P2)

**Acceptance Criteria**

25. WHEN o autor usa "Mais natural" THEN cada parágrafo não vazio SHALL ser reescrito numa sessão própria no tom escolhido, sem traduzir, e o J3 SHALL mostrar `.specs/features/phase-3c-writing/captures/j3-natural.png` enquanto reescreve (F7.3, Q5)
26. WHEN todas as reescritas chegam, com o mesmo idioma e o mesmo texto do pedido (7b), THEN o texto do editor SHALL virar o texto reescrito, com as mesmas quebras de parágrafo, numa só ação que um ⌘Z desfaz, e as correções SHALL rodar de novo no texto novo (Q5)
27. IF uma reescrita falha ou volta fora do idioma de estudo THEN o texto SHALL continuar como estava e o inspetor SHALL mostrar "Não foi possível reescrever. Tente de novo." com "Tentar de novo", como em `.specs/features/phase-3c-writing/captures/j3-natural-falha.png` (Q13)
28. WHILE reescreve, o editor, Aplicar, Ignorar e Aplicar todas SHALL ficar desabilitados

### S5: Salvar a palavra nova (P2)

**Acceptance Criteria**

29. WHEN uma troca traz exatamente uma palavra que não está escrita no trecho original (ignorando maiúsculas) e cujo `GroupingKey` ainda não está salvo no idioma ativo THEN a correção SHALL mostrar "Salvar “<palavra>”" (F7.4, Q7, Q7b)
   - "until friday"→"by Friday" → Salvar “by”; "go"→"went" → Salvar “went”; "am needing"→"need" → Salvar “need”; "received"→"receive" → Salvar “receive”; "friday"→"Friday" → nada; "talk with"→"talked to" (2 palavras novas) → nada; "by" já salvo → nada
30. WHEN o autor usa "Salvar “by”" THEN o app SHALL gravar como no P4: a palavra pelo lema de `WordTarget` na frase corrigida, a tradução isolada e a tradução da frase (Translation), e um contexto com a frase corrigida, a forma marcada e origem `writing`, sem app de origem; a explicação SHALL ser gerada como no P4 (Q7, Q8)
31. WHEN a gravação termina THEN o botão SHALL sumir dessa correção e de outras com a mesma palavra; IF falha THEN a correção SHALL mostrar "Não foi possível salvar. Tente de novo." e o botão fica (AD-065); o J3 usa um `AppleTranslationProvider` próprio com `.translationTask` na janela principal (vale em qualquer seção); IF a janela fecha antes das traduções THEN o pedido SHALL ser cancelado (`cancelPending`), nada é gravado e o botão volta a "Salvar"
32. WHEN um contexto tem origem `writing` THEN o J2 e o J1 SHALL mostrar "Escrita" na linha de origem, o menu de filtros do J2 SHALL ter "Escrita" depois de "Captura" (como em `.specs/features/phase-3c-writing/captures/j2-filtro.png`) filtrando esses contextos, e o `contexts.csv` da exportação completa SHALL ter `writing` (Q8, Q9)

### S6: Canvas e fechamento (P2)

**Acceptance Criteria**

33. The pacote SHALL continuar sem chamadas de rede (`NoNetworkTests`) e as regras do `Writing` SHALL ter testes no `VerbulaKitTests`
34. WHEN a 3c está pronta THEN os frames `j3-b`, `j3-vazio`, `j3-carregando`, `j3-sem-erros`, `j3-falha`, `j3-outro-idioma`, `j3-longo`, `j3-natural`, `j3-natural-falha` e `j2-filtro` SHALL ter `data-doan-implements` e o selo de aprovado, e o canvas SHALL bater com o código
35. The J3 SHALL ter navegação completa por teclado e rótulos de VoiceOver em cada correção ("<original> para <correção>"), Aplicar, Ignorar e Salvar

## Out of scope

| Excluded | Why |
| --- | --- |
| Histórico de textos escritos (J4 ou outro) | O PRD não pede; a Q6 guarda só o último rascunho por idioma |
| Corrigir no P1 ou em outros apps | F7 é só o J3 |
| Escolher o modelo ou melhorar as explicações com lista curada | Q1 aceita a qualidade do modelo com o selo; melhorar fica para depois |
| Tons além de Formal e Casual | O canvas e F7.3 têm só os dois |
| Escrever no idioma nativo e traduzir | O modo é para escrever no idioma de estudo |
| O fix da #12 (Fix crash when retrying the delete of a reviewed word) | Issue própria |

## Assumptions

| Assumption | Chosen default | Rationale | Confirmed? |
| --- | --- | --- | --- |
| Quando o J3 aparece | Modelo roda e suporta os dois idiomas do par | Q12-1 | y |
| Tom inicial e memória | Formal; lembra a última escolha | Q12-2 | y |
| Ignorar | Esconde até o parágrafo mudar | Q12-3 | y |
| Aplicar todas | Corrigidas visíveis, uma ação de undo | Q12-4 | y |
| Contador | Correções visíveis | Q12-5 | y |
| Falha de Mais natural | Linha "Não foi possível reescrever. Tente de novo." no inspetor, no estilo do `j3-falha`, com "Tentar de novo"; frame `j3-natural-falha` | Q13 | y |
| J3 aberto e o par muda para um sem suporte | A janela vai para Vocabulário do idioma novo; o rascunho do anterior fica | Q14 | y |

**Open questions:** none - all resolved or logged above.

## Answers


- Q1 Qualidade: "Entra com filtros (Recomendado) — Entra agora, com o selo "gerado no dispositivo" do canvas. Regras testadas descartam correções vazias (A → A), fora do texto ou sobrepostas. A explicação é curta e só cita a troca. Vale como ajuda, não como professor." - criteria 6, 13; AD-137
- Q2 Abordagem: "Texto corrigido + diff (Recomendado) — O modelo devolve o texto com o mínimo de mudanças, e uma regra testada no VerbulaKit compara palavra por palavra para achar cada troca. Depois o modelo explica cada troca. Os sublinhados nunca caem fora do texto. No teste, devolveu o texto em ~1 s." - criteria 5, 6; AD-139
- Q3 Gatilho: "Pausa de 1,5 s (Recomendado) — Corrige sozinho quando você para de digitar por 1,5 s, como o canvas diz. Uma edição no meio cancela a correção em andamento e espera a próxima pausa." - criteria 4, 7; AD-139
- Q4 Must never: "Mudar o texto sem pedir — O texto só muda por Aplicar, Aplicar todas ou Mais natural, e o ⌘Z desfaz.,Perder o que escrevi — Trocar de seção, de idioma ou fechar a janela não apaga o texto.,Sublinhar o lugar errado — Uma correção nunca aponta um trecho que não está no texto, nem uma troca que não muda nada, nem uma correção que ficou velha depois de você editar.,Traduzir em vez de corrigir — Se o modelo devolver o texto em outro idioma, nada é mostrado como correção." - Must never; criteria 7, 8, 10, 11, 12, 21, 22
- Q5 Mais natural: "Troca o texto, ⌘Z desfaz (Recomendado) — O texto do editor vira a versão reescrita no tom escolhido, numa só ação que o ⌘Z desfaz. Depois as correções rodam de novo no texto novo. Eu desenho esse estado no canvas antes do build." - criteria 25, 26
- Q6 Rascunho: "Guarda o último texto (Recomendado) — Um rascunho por idioma de estudo, guardado só neste Mac. Volta ao reabrir o app ou trocar de idioma. "Apagar todos os dados" apaga o rascunho, e a exportação completa não o inclui." - criteria 21, 23; AD-141
- Q7 Salvar palavra: "Palavra nova não salva (Recomendado) — Aparece quando a troca traz exatamente uma palavra que não estava no trecho original (by, went, need) e que ainda não está no vocabulário. Erros de forma ou maiúsculas não têm o botão. Salva como no P4: o lema, a tradução da palavra e, como contexto, a frase corrigida." - criteria 29, 30; AD-140
- Q8 Origem: "Nova origem "Escrita" (Recomendado) — Valor gravado `writing`, rótulo "Escrita" no J2/J1 e `writing` nos CSVs. Sem app de origem." - criteria 30, 32; AD-138
- Q9 Filtro J2: "Sim, ganha "Escrita" (Recomendado) — Um quarto item no menu, que filtra os contextos salvos pelo J3. Atualizo o frame j2-filtro e o AD." - criterion 32; AD-138
- Q10 Estados: "Desenho e você aprova (Recomendado) — Desenho os frames no canvas 3-main-window com textos propostos, seguindo os padrões do app (estado vazio que ensina, linha de falha do AD-065), e eles vão junto com o plano para você aprovar." - criteria 3, 14-17, 25, 34; Open questions
- Q11 Texto longo: "Parágrafo por parágrafo (Recomendado) — Cada parágrafo é corrigido à parte, e uma edição só refaz o parágrafo editado. As quebras de linha nunca mudam, e um parágrafo grande demais para o modelo fica sem correções, com uma linha avisando." - criteria 4, 17; AD-139
- Q12 Padrões: "Aceito todos (Recomendado) — (1) O J3 aparece só quando o modelo roda no Mac e suporta os dois idiomas do par. (2) O tom começa em Formal e o app lembra a última escolha. (3) Ignorar esconde a correção até o parágrafo mudar. (4) Aplicar todas aplica as correções visíveis numa só ação de ⌘Z. (5) "3 sugestões" conta as correções visíveis." - criteria 1, 18, 19, 20, 24; Assumptions
- Q7b Salvar (regra): "Palavra diferente — O botão aparece quando a palavra nova não está escrita no trecho original, ignorando maiúsculas: by, went, need e receive têm. Só friday → Friday não tem. Mais botões, inclusive para formas de verbos." - criterion 29; AD-140
- Q13 Falha de Mais natural: "Linha de falha (Recomendado) — "Não foi possível reescrever. Tente de novo." com "Tentar de novo", no mesmo estilo do frame j3-falha. Eu desenho no canvas antes do build." - criterion 27; Assumptions
- Q14 Par sem J3: "Vocabulário (Recomendado) — Abre o J2 do idioma novo. O rascunho do idioma anterior fica guardado." - criterion 2; Assumptions
- Q15 Frames 3c: "Aprovo os frames — Os frames passam a valer como desenho do J3 (o selo de aprovado entra no build)." - criteria 3, 14-17, 25, 32, 34; Sources

## Differences from the source

| Source shows | Product shows | Confirmed |
| --- | --- | --- |
| `j3-b`: "am needing → need" sem "Salvar" | "Salvar “need”" (palavra nova não escrita no trecho) | y - AD-140 |
| `j3-b`: "didn't received → haven't received" sem "Salvar" (exemplo do canvas) | Com a regra da Q7b, uma troca que traz uma palavra nova não salva mostra "Salvar"; o exemplo do canvas ganharia "Salvar “haven't”" | y - AD-140 |
| `j2-filtro`: Origem com Digitado, Seleção, Captura | Mais "Escrita" | y - AD-138 |
| `j3-b`: o editor corrige o texto inteiro | Corrige parágrafo por parágrafo; o desenho não muda | y - AD-139 |

## Sources

- PRD F7.1–F7.5 e tela J3 (`PRD.md:113-119`, `PRD.md:199`) - binding - escopo
- `.doan/canvases/3-main-window.html`, frame `j3-b` - binding - layout aprovado do J3
- ![j3-b](captures/j3-b.png) - binding - editor, sublinhados, inspetor de correções, tom, Mais natural, Aplicar todas, Salvar
- ![j3-vazio](captures/j3-vazio.png) - binding (Q10, aprovado na Q15) - nada escrito
- ![j3-carregando](captures/j3-carregando.png) - binding (Q10, aprovado na Q15) - corrigindo
- ![j3-sem-erros](captures/j3-sem-erros.png) - binding (Q10, aprovado na Q15) - sem correções
- ![j3-falha](captures/j3-falha.png) - binding (Q10, aprovado na Q15) - falha
- ![j3-outro-idioma](captures/j3-outro-idioma.png) - binding (Q10, aprovado na Q15) - parágrafo em outro idioma
- ![j3-longo](captures/j3-longo.png) - binding (Q10, aprovado na Q15) - parágrafo longo demais
- ![j3-natural](captures/j3-natural.png) - binding (Q10, aprovado na Q15) - Mais natural em andamento
- ![j2-filtro](captures/j2-filtro.png) - binding (Q9, aprovado na Q15) - filtro "Escrita"
- ![j3-natural-falha](captures/j3-natural-falha.png) - binding (Q13) - falha de Mais natural
- `docs/phase-0-api-limits.md:140-158` - evidência - qualidade do modelo na correção
