# Phase 3b - Dados (F6.4, A6)

**Approved**: 2026-12-21 - user: "Aprovado, pode abrir a issue e começar o build"
**Issue:** #11
**Settled mid-build:** alerta `a6-c` - user: "Canvas segue o nativo (Recomendado) — O código continua com o alerta do sistema (padrão macOS, princípio \"Native first\"). Atualizo o frame a6-c para o visual do macOS 27, registro um AD e listo a mudança em Differences from the source." (AD-136)
**Review:** sent at ef7ebc3 - not ready: 2 findings (export order, disabled buttons look enabled) + 5 `differs` rows in `a6-c` - review.md
**Fix pass:** done - Anki e CSV seguem a ordem do J2 (`VocabularyList.sorted` nos dois exportadores, testes `notesFollowTheJ2Order` e `rowsFollowTheJ2Order`); "Exportar…" desabilitado volta a ficar esmaecido (sem estilo explícito no rótulo); `a6-c`: o frame e a captura seguem o alerta nativo do macOS 27 (AD-136)
**Break the plan:** round 1 - critical: 0, high: 5 - (H1) depois de apagar, as palavras seguiam sublinhadas no P1/P4/J4 porque `Vocabulary.keysCache` não depende de `revision`: o `StoreEraser` esvazia o cache e o criterion 20 confere; (H2) `replaceItemAt` falha entre volumes ("Cross-device link", rodado pelo sub-agente num APFS montado) e o `.zip` do `.forUploading` some ao fim do bloco: a cópia vai, dentro do bloco, para uma pasta `itemReplacementDirectory` no volume do destino (criterion 15, External behavior); (H3) uma frase com aspas retas estragava o arquivo do Anki: toda `"` vira `&quot;` e nenhum campo leva aspas, tabulação ou quebra (criterion 4); (H4) campos que começam com `=`, `+`, `-` ou `@` viram fórmula no Excel/Numbers - Q10: `'` antes nos dois CSVs (criterion 10b); (H5) uma exportação interrompida deixava a pasta temporária com tudo, e o SQLite pode guardar páginas livres com texto apagado - pasta temporária própria limpa na abertura (criterion 17b) e Q13: checkpoint + `VACUUM` depois de apagar (criterion 20b)

## Problem

Depois da 3a, o autor salva, estuda e revisa palavras, mas tudo fica preso no banco do Verbula. A aba Dados (A6) aparece desabilitada (`Verbula/Settings/SettingsWindowController.swift:36`, AD-013), não há como levar o vocabulário para o Anki nem para uma planilha, e não há como apagar tudo antes de desinstalar. O PRD pede "exportação completa em CSV para o usuário nunca ficar preso ao app" (Requisitos não funcionais, Dados), "Ajustes > Dados (A6) oferece apagar tudo antes" (Instalação) e define a fase 3 como pronta quando a "exportação abre no Anki" (Fases de entrega). A evidência é o código, o PRD (F6.4, A6, Decisões: "Arquivo de texto com tabulações, importável no Anki; pacote `.apkg` fora do MVP") e os frames `a6-a` e `a6-c`; o PRD não traz números de uso.

Quando a 3b estiver pronta, o autor abre Ajustes > Dados e exporta o vocabulário do idioma ativo para um arquivo que o Anki importa (cards como o J1, que se atualizam numa reexportação), exporta as mesmas palavras para um CSV que abre numa planilha, baixa num `.zip` tudo o que o Verbula guarda (todos os idiomas, histórico, revisões e imagens das capturas) e, se quiser, apaga todos os dados com confirmação, deixando os idiomas de estudo e os Ajustes.

## Must never

| Must never | Mechanism | Criterion |
| --- | --- | --- |
| Apagar sem confirmar: só "Apagar tudo" no alerta apaga; Cancelar, Esc ou fechar o alerta não apagam nada | O `DataSettingsModel` só chama `StoreEraser.eraseAll` na ação destrutiva do alerta; teste do modelo com um apagador falso | 17, 18 |
| Exportação incompleta: um arquivo cortado ou com acentos quebrados nunca fica no disco como se estivesse certo | Todo arquivo é montado inteiro em memória ou numa pasta temporária e só então vai ao destino com escrita atômica (`.atomic` / `replaceItemAt`); falha mostra a linha de erro e deixa o destino como estava; teste com escritor que falha e teste de ida e volta UTF-8 | 6, 10, 15, 16 |
| Apagar deixa restos: nenhuma imagem de captura no disco, nenhum texto apagado recuperável no arquivo do banco, nenhum aviso de lembrete agendado, nenhum contador com número antigo | Apagar por objeto num `ModelContext` próprio (AD-103) leva o `.cascade` de `WordEntry` (contextos, imagens externas, `ReviewState`, `ReviewLog`); `Vocabulary.revision` sobe, `Vocabulary.keysCache` é esvaziado (H1) e `HistoryStore.reload()` roda; depois o `StoreCompactor` faz checkpoint e `VACUUM` do arquivo e, se falhar, marca `data.pendingCompaction` para tentar de novo na abertura (Q13); a pasta temporária de exportação é própria do app e limpa na abertura (H5); isso reagenda o lembrete (AD-123) e zera os contadores (`ReviewCenter`); teste com store em disco | 17b, 19, 20, 20b, 22 |
| Apagar demais: nada fora do Verbula muda, e um arquivo exportado nunca é apagado | O `StoreEraser` só apaga `WordEntry` e `TranslationRecord` do container do app; `StudyLanguage` e `UserDefaults` ficam; teste confere idiomas e um arquivo fora do store | 19, 21 |
| (herdado) Nenhuma chamada de rede | Só APIs locais (`NSSavePanel`, `FileManager`, `NSFileCoordinator`); `NoNetworkTests` cobre o pacote | 27 |

## External behavior

| Behavior relied on | Verified by | Evidence |
| --- | --- | --- |
| O Anki (2.1.54+) lê os cabeçalhos `#separator:`, `#html:`, `#deck:`, `#tags column:` e `#guid column:` no topo do arquivo; o arquivo tem de ser UTF-8; com HTML ligado `<b>`/`<br>` valem e `<`, `>`, `&` vão como `&lt;`, `&gt;`, `&amp;`; campo com separador, aspas ou quebra vai entre aspas com aspas dobradas | doc | https://docs.ankiweb.net/importing/text-files.html, lido em 2026-12-21: "Anki 2.1.54+ supports certain headers"; "The files must be in UTF-8 format" |
| Reimportar notas com o mesmo GUID atualiza as notas existentes no lugar, sem duplicar e mantendo o agendamento do Anki | doc | mesma página: "if a GUID is provided, and already exists in the collection, a duplicate will not be created"; "they will be updated in place (in their current decks)" |
| O arquivo do door 1 importa no Anki: cria o baralho `Verbula::Inglês`, usa o tipo Basic sem `#notetype`, guarda o GUID e a tag `verbula`, mostra `&quot;` como aspas; reimportar com o mesmo GUID atualiza a nota no lugar, sem duplicar e mantendo o intervalo do card | sandbox | 2026-12-21, pacote oficial `anki` 26.11 (o motor de importação do Anki) num venv em `/tmp/v3b-spike`: `import_csv` de 2 notas → "new 2", baralho "Verbula::Inglês", tipo "Basic"; card com intervalo 17 dias, reimportado com o verso mudado → "updated 1", 2 notas no total, intervalo 17; o app Anki para desktop é conferido também no build (Q14, criterion 28) |
| `NSFileCoordinator.coordinate(readingItemAt:options: .forUploading)` sobre uma pasta entrega um `.zip` temporário com o conteúdo, sem dependência nova; o zip não marca os nomes como UTF-8 (flag 0x8, sem 0x800), então nomes com acento chegam estragados fora do macOS | sandbox | 2026-12-21, `/tmp/v3b-spike/z.swift`: pasta com `words.csv` (BOM + "ação") e `images/x.png` virou `.zip`; `ditto -x -k` devolveu os nomes certos, `zipfile` do Python leu "ΓÇô exportac╠ºa╠âo"; o CSV dentro manteve o BOM e os acentos |
| `FileManager.replaceItemAt` entre volumes diferentes falha com `NSPOSIXErrorDomain 18` ("Cross-device link"); com a pasta de `url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: destino, create: true)` no mesmo volume do destino funciona; o `.zip` temporário do `.forUploading` deixa de existir quando o bloco do coordenador retorna | sandbox | 2026-12-21, rodado pelo sub-agente da break round com uma imagem APFS de 10 MB montada em `/Volumes/V3BT`: `replaceItemAt` falhou com destino novo e existente; no mesmo volume funcionou; `fileExists` do zip era `false` logo depois do bloco |
| O `NSSavePanel` pergunta antes de substituir um arquivo que já existe e devolve a URL escolhida; Cancelar devolve `.cancel` | doc | https://developer.apple.com/documentation/appkit/nssavepanel |
| Apagar linhas no SwiftData deixa o texto apagado em páginas livres do arquivo SQLite e no `-wal`; `PRAGMA wal_checkpoint(TRUNCATE)` e `VACUUM` por uma conexão `sqlite3` própria (biblioteca do sistema) com o `ModelContainer` aberto zeram esses restos e o container segue lendo e gravando | sandbox | 2026-12-21, `/tmp/v3b-spike/vac/v.swift`: 2000 linhas "SEGREDO-…" apagadas → 3044 ocorrências no `.store`/`-wal`; depois do checkpoint e do `VACUUM` → 0; inserir e ler pelo mesmo container depois funcionou |
| Apagar um `Occurrence` com `imageData` em `.externalStorage` e salvar remove o arquivo externo do disco | test | `VerbulaKit/Tests/VerbulaKitTests/WordDeleteTests.swift:183` (`removedContextsLeaveNoImageOnDisk`) |

## Shape

Reaproveita o `Vocabulary` (leituras com `revision`, apagar por objeto num `ModelContext` próprio, AD-103), o `HistoryStore`, o `ReviewStatus`/`ReviewDay` da 3a para a situação no CSV, o padrão de aba do `SettingsWindowController` (AD-040) e o padrão de linha de falha (AD-065). As regras que mudam um resultado ficam no `VerbulaKit` e rodam com `swift test` (AD-002): o texto do Anki (`AnkiExport`), o CSV (`CSVWriter` e `VocabularyCSV`), as tabelas da exportação completa (`FullExport`) e o que apagar (`StoreEraser`), todos em Study.

1. Ajustes > "Dados" -> `SettingsWindowController` (exists) abre a aba A6 -> `DataSettingsView` (new, app `Verbula/Settings/`) com o `DataSettingsModel` (new, app)
2. "Exportar…" do Anki -> `NSSavePanel` -> `AnkiExport` (new, Study) monta o texto do idioma ativo a partir de `Vocabulary.words` (exists) -> escrita atômica no destino (door 1)
3. "Exportar…" do CSV -> `NSSavePanel` -> `VocabularyCSV` (new, Study) monta as linhas com `CSVWriter` (new, Study) e `ReviewStatus` (exists) -> escrita atômica (door 2)
4. "Exportar…" da exportação completa -> `NSSavePanel` -> `FullExport` (new, Study) lê todos os idiomas, palavras, contextos, histórico, estados e respostas num `ModelContext` próprio e grava os CSVs e as imagens numa pasta temporária do app (door 3) -> `NSFileCoordinator` (`.forUploading`) gera o `.zip` e, dentro do bloco, ele é copiado para uma pasta `itemReplacementDirectory` no volume do destino -> `FileManager.replaceItemAt` leva ao destino -> as pastas temporárias saem
5. "Apagar…" -> alerta `a6-c` -> "Apagar tudo" -> `StoreEraser` (new, Study) apaga cada `WordEntry` e cada `TranslationRecord` num `ModelContext` próprio, um `save()` só -> sobe `Vocabulary.revision`, esvazia `keysCache` e chama `HistoryStore.reload()` (exists) -> `StoreCompactor` (new, Study) abre uma conexão `sqlite3` ao arquivo do store e roda `PRAGMA wal_checkpoint(TRUNCATE)` e `VACUUM`
6. out: arquivos no destino escolhido; depois de apagar, `ReviewCenter` (exists), `ReminderScheduler` (exists), J1, J2, J4, J5, P1 (marcas) e A2 leem o store vazio na próxima renderização

```mermaid
flowchart LR
    A["Ajustes · Dados"] -->|1| SW["SettingsWindowController (exists)"]
    SW -->|1| V["DataSettingsView + DataSettingsModel (new, app)"]
    V -->|"2. Anki"| AK["AnkiExport (new, Study) · door 1"]
    V -->|"3. CSV"| CS["VocabularyCSV + CSVWriter (new, Study) · door 2"]
    V -->|"4. Completa"| FE["FullExport (new, Study) · door 3"]
    AK -->|2| VO["Vocabulary (exists)"]
    CS -->|3| VO
    CS -->|3| RS["ReviewStatus (exists)"]
    FE -->|4| DB[("SwiftData SchemaV4 (exists)")]
    FE -->|"4. zip"| FC["NSFileCoordinator .forUploading (exists) · door 3"]
    AK -->|"2. escrita atômica"| F["Arquivo escolhido no NSSavePanel (exists) · doors 1–3"]
    CS -->|3| F
    FC -->|"4. replaceItemAt"| F
    V -->|"5. Apagar tudo"| ER["StoreEraser (new, Study)"]
    ER -->|"5. um save()"| DB
    ER -->|"5. checkpoint · VACUUM"| CP["StoreCompactor (new, Study)"]
    CP -->|5| DB
    ER -->|"5. revision · reload"| R["ReviewCenter · ReminderScheduler · HistoryStore · J1/J2/J4/J5 (exists)"]
```

**Changes underneath**

| Front | What changes |
| --- | --- |
| domain | nada muda de sentido; "apagar todos os dados" é novo e não toca `StudyLanguage` |
| stored data | nada a migrar; a exportação só lê; o apagar remove linhas existentes |
| readers | depois de apagar: `ReviewCenter` (contador do ícone, P0, barra lateral, J1, A2 - criterion 20), `ReminderScheduler` (sem avisos - 20), J2 vazio (`j2-b-vazio`), J4 vazio (`HistoryStore.reload`), J5 vazia (AD-119), P1/P4/J4 sem palavras sublinhadas (`SavedWordMarks`), A2 "0 palavras" (criterion 22); uma sessão J1 aberta termina (criterion 22) |
| shared code | `SettingsTab.isEnabled` passa a incluir `.data` - caller: `SettingsWindowController` (toolbar e `select`); `SettingsWindowController.init` ganha o que o A6 precisa (`vocabulary`, `history`, `languages`, `reviews`) - caller: `AppShell.init`; `HistoryStore.reload()` (exists) passa a ser chamado também depois de apagar - callers hoje: `HistoryStore.init`, J4; nenhum método existente muda de assinatura |

```mermaid
erDiagram
    StudyLanguage ||--o{ WordEntry : "owns (cascade)"
    WordEntry ||--|{ Occurrence : "has (cascade)"
    WordEntry ||--o| ReviewState : "review (cascade)"
    WordEntry ||--o{ ReviewLog : "reviewLogs (cascade)"
    Occurrence ||--o| ExternalImageFile : "imageData .externalStorage"
    StudyLanguage ||..o{ TranslationRecord : "by language tags, no relation (AD-049)"
```

New: nothing - a exportação só lê; o apagar remove `WordEntry` (com a cascata) e `TranslationRecord` e mantém `StudyLanguage`. One-way constraints: o GUID do Anki (door 1), os cabeçalhos dos CSVs (doors 2 e 3) e o layout do `.zip` (door 3).

States: none - nenhuma entidade externa; a exportação só lê o store e o apagar não toca nada fora dele. A aba A6: `Repouso --> Exportando` (qualquer "Exportar…" escolheu um destino; os três botões ficam desabilitados); `Exportando --> Repouso` (arquivo gravado, sem aviso); `Exportando --> Falhou` (linha "Não foi possível exportar. Tente de novo." na linha do item); `Falhou --> Exportando` (novo "Exportar…"); `Repouso --> Confirmando` ("Apagar…"); `Confirmando --> Repouso` (Cancelar, Esc, fechar); `Confirmando --> Apagando` ("Apagar tudo"); `Apagando --> Repouso` (apagou); `Apagando --> FalhouApagar` (linha "Não foi possível apagar os dados. Tente de novo.").

## Surface

None - nada consumido por outro sistema em tempo de execução; os formatos de arquivo são contratos de saída e estão em Landing.

## Landing

| One-way door | Literal shape | Alternative rejected |
| --- | --- | --- |
| 1. Arquivo do Anki | UTF-8 sem BOM, fim de linha `\n`, cabeçalhos nesta ordem: `#separator:tab`, `#html:true`, `#guid column:1`, `#tags column:4`, `#deck:Verbula::<idioma de estudo>` (nome em português, como o A2: "Verbula::Inglês"); depois uma linha por palavra com 4 campos: `verbula-<WordEntry.id em minúsculas>` · frente · verso · `verbula`. Frente = frase do contexto mais recente com as partes da forma em `<b>…</b>`; verso = lema, classe, tradução, tradução da frase e explicação, separados por `<br>`, cada um só quando existe. Sem `#notetype:` | Sem GUID (duplicaria os cards a cada reexportação); `#notetype:Basic` (o tipo se chama "Básico" num Anki em português e a importação falharia); pacote `.apkg` (fora do MVP pelo PRD) |
| 2. CSV do idioma ativo | UTF-8 com BOM, vírgula, aspas da RFC 4180, fim de linha `\r\n`, uma linha por palavra, cabeçalho `id,lemma,part_of_speech,translation,explanation,sentence,sentence_translation,contexts,saved_at,review_status,next_review` | Uma linha por contexto (Q6); ponto e vírgula e cabeçalho em português (Q8) |
| 3. Exportação completa | `.zip` com a pasta `verbula-export-<yyyy-MM-dd>/` contendo `languages.csv` (`id,native_language,study_language,created_at,archived_at`), `words.csv` (`id,study_language_id,key,lemma,part_of_speech,translation,definition,explanation,created_at`), `contexts.csv` (`id,word_id,sentence,sentence_translation,form,form_range,origin,source_app,created_at,image_file`), `history.csv` (`id,source_text,translated_text,source_language,target_language,origin,source_app,created_at`), `review_states.csv` (`word_id,state,step,stability,difficulty,due,last_review`), `review_logs.csv` (`id,word_id,study_language_id,rating,state_before,reviewed_at,counts_for_day,cleared_queue,duration_seconds`) e `images/<Occurrence.id>.png`; mesmo formato de CSV do door 2; nomes internos só em ASCII; `state`, `rating` e `state_before` com os valores do door 2 da 3a | Pasta solta (Q7: "Um arquivo .zip"); nomes com acento dentro do zip (o zip do sistema não marca UTF-8 - External behavior); um CSV único achatado (perde as ligações por id) |

- Nada mais nesta mudança é difícil de reverter

## Criteria

### S1: exportar para o Anki (P1)

O autor abre a aba Dados, exporta o idioma ativo para o Anki e o arquivo fica no lugar escolhido.

**Acceptance Criteria**

1. WHEN o autor escolhe "Dados" na barra da janela de Ajustes THEN o sistema SHALL mostrar `.specs/features/phase-3b-data/captures/a6-a.png`: "Exportar vocabulário" com "Anki" / "Arquivo de texto com tabulações, importável no Anki" / "Exportar…" e "CSV" / "Palavras do idioma de estudo ativo" / "Exportar…"; "Todos os dados" com "Exportação completa" / "Palavras, contextos, histórico e revisões em CSV" / "Exportar…"; e "Apagar todos os dados" / "Remove vocabulário, histórico e revisões deste Mac" / "Apagar…" em vermelho; a aba deixa de estar desabilitada (AD-013 deixa de valer para ela)
2. WHEN o autor usa "Exportar…" do Anki THEN o sistema SHALL abrir o painel de salvar com o nome `Verbula – <idioma de estudo> – <yyyy-MM-dd>.txt` (por exemplo `Verbula – Inglês – 2026-12-21.txt`) e, ao confirmar, gravar o arquivo do door 1 com as palavras do idioma ativo, na ordem do J2 (contexto mais recente primeiro); Cancelar não grava nada
3. The frente de cada card SHALL ser a frase do contexto mais recente com cada parte da forma em `<b>…</b>` (as duas partes quando separada), e o verso SHALL ser lema, classe (como o J2 a mostra), tradução, tradução da frase e explicação, separados por `<br>`, omitindo o que não existe (Q2, AD-127)
   - "I need to figure it out before the call." com as partes "figure" e "out" → `I need to <b>figure</b> it <b>out</b> before the call.`; palavra sem explicação → verso termina na tradução da frase
4. The texto de cada campo SHALL ter `&`, `<`, `>` e `"` escritos como `&amp;`, `&lt;`, `&gt;` e `&quot;`, quebras de linha como `<br>` e tabulações como espaço, para que nenhum campo tenha aspas, tabulação ou quebra e cada palavra seja uma linha de 4 campos (H3)
   - frase "R&D < 5" → `R&amp;D &lt; 5`; explicação com duas linhas → uma linha com `<br>`; frase `"I need to figure it out.` (aspa sem par) → `&quot;I need to <b>figure</b> it <b>out</b>.`
5. The GUID de cada nota SHALL ser `verbula-<WordEntry.id em minúsculas>`, igual em toda exportação, para que importar de novo atualize os cards no Anki em vez de duplicar (Q2, door 1)
6. IF a gravação falha (sem permissão, disco cheio) THEN o sistema SHALL deixar o destino como estava e mostrar na linha do Anki "Não foi possível exportar. Tente de novo." (padrão AD-065, Q9); a linha some no próximo "Exportar…" que der certo
7. WHILE o idioma ativo tem 0 palavras the "Exportar…" do Anki e do CSV SHALL ficar desabilitados; o da exportação completa continua habilitado (Q9, AD-133)

### S2: exportar CSV do idioma ativo

O autor exporta as palavras do idioma ativo para uma planilha.

**Acceptance Criteria**

8. WHEN o autor usa "Exportar…" do CSV THEN o sistema SHALL abrir o painel de salvar com `Verbula – <idioma de estudo> – <yyyy-MM-dd>.csv` e gravar o arquivo do door 2: uma linha por palavra do idioma ativo, na ordem do J2, com `id`, `lemma`, `part_of_speech` (valor guardado, vazio sem classe), `translation`, `explanation`, `sentence` e `sentence_translation` do contexto mais recente, `contexts` (número de contextos), `saved_at` (`createdAt`), `review_status` e `next_review` (Q6, AD-130)
9. The `review_status` SHALL ser `new`, `due_today`, `learning` ou `up_to_date` pela regra `ReviewStatus.of` no momento da exportação, e `next_review` SHALL ser o vencimento do `ReviewState` em ISO 8601, vazio para uma palavra nova (Assumptions)
10. The CSV SHALL começar com o BOM UTF-8, separar por vírgula, pôr entre aspas todo campo com vírgula, aspas, `\r` ou `\n` e dobrar as aspas de dentro, e terminar cada linha com `\r\n` (Q8, AD-132)
    - `a, b` → `"a, b"`; `diz "oi"` → `"diz ""oi"""`; duas linhas → entre aspas com a quebra dentro; "ação" → os bytes UTF-8 de "ação" depois do BOM
10b. IF um campo de texto de qualquer CSV (o do idioma ativo e os da exportação completa) começa com `=`, `+`, `-` ou `@` THEN o sistema SHALL escrever um `'` antes dele, para que o Excel e o Numbers o mostrem como texto e não como fórmula (H4, Q10, AD-134); números e datas gerados pelo app não ganham o `'`
    - explicação "- informal" → `'- informal`; histórico `=HYPERLINK("x")` → `"'=HYPERLINK(""x"")"`; `stability` 2.3 → `2.3`
11. The datas SHALL ir em ISO 8601 com o fuso local (`2026-12-21T14:52:00-03:00`); campo sem valor vai vazio; booleanos como `true`/`false`; números com ponto decimal
12. IF a gravação falha THEN o sistema SHALL deixar o destino como estava e mostrar na linha do CSV "Não foi possível exportar. Tente de novo."

### S3: exportação completa em .zip

O autor baixa tudo o que o Verbula guarda num arquivo só.

**Acceptance Criteria**

13. WHEN o autor usa "Exportar…" da exportação completa THEN o sistema SHALL abrir o painel de salvar com `Verbula – exportação <yyyy-MM-dd>.zip` e gravar o `.zip` do door 3 com todos os idiomas de estudo (arquivados também), todas as palavras, contextos, histórico de traduções, estados de revisão e respostas, e uma imagem em `images/` com o id do contexto e extensão png para cada contexto com captura, citada em `contexts.image_file` (Q7, AD-131)
14. The CSVs da exportação completa SHALL ter uma linha por registro com os ids que os ligam (`word_id`, `study_language_id`) e os valores guardados sem tradução (`state` 1–3, `rating` 1–4, `state_before` 0–3, `origin` como guardado, `form_range` como os números guardados separados por espaço), no formato dos criteria 10 e 11; com o store vazio, cada CSV tem só o cabeçalho
15. The exportação completa SHALL montar a pasta numa pasta temporária do app, gerar o `.zip` pelo `NSFileCoordinator`, copiá-lo dentro do bloco do coordenador para uma pasta `itemReplacementDirectory` no volume do destino e só então levá-lo ao destino com `replaceItemAt`; as pastas temporárias saem em sucesso e em falha (H2)
    - destino no mesmo volume → arquivo gravado; destino num pendrive ou HD externo → arquivo gravado; destino sem permissão → linha de falha e nada no destino
16. IF qualquer passo falha (ler o store, gravar um CSV ou imagem, gerar o zip, levar ao destino) THEN o sistema SHALL deixar o destino como estava e mostrar na linha da exportação completa "Não foi possível exportar. Tente de novo."
17. WHILE uma exportação está em andamento the três "Exportar…" e o "Apagar…" SHALL ficar desabilitados, e a leitura e a gravação SHALL rodar fora da thread principal, para a janela não travar com muitas imagens
17b. WHEN o app abre THEN o sistema SHALL apagar o que tiver sobrado da pasta temporária de exportação do app (uma exportação interrompida por fechar ou travar o app), para que nenhuma cópia dos dados fique fora do store (H5)

### S4: apagar todos os dados

O autor apaga tudo com confirmação e o app continua funcionando vazio.

**Acceptance Criteria**

18. WHEN o autor usa "Apagar…" THEN o sistema SHALL mostrar `.specs/features/phase-3b-data/captures/a6-c.png`: "Apagar todos os dados do Verbula?", "Vocabulário, contextos, histórico e revisões de todos os idiomas serão removidos deste Mac. Não dá para desfazer.", "Antes, você pode fazer a exportação completa.", "Apagar tudo" em vermelho e "Cancelar"; Cancelar, Esc ou fechar o alerta não apagam nada (Must never)
19. WHEN o autor usa "Apagar tudo" THEN o `StoreEraser` SHALL apagar, num `ModelContext` próprio e num `save()` só, cada `WordEntry` (com contextos, imagens, `ReviewState` e `ReviewLog` pela cascata) e cada `TranslationRecord`; os `StudyLanguage` (arquivados também), o idioma ativo e todos os `UserDefaults` (Ajustes, atalhos, limites, lembrete, onboarding concluído) ficam (Q4, AD-129); um teste confere as contagens antes e depois
20. WHEN o apagar termina THEN o sistema SHALL subir `Vocabulary.revision`, esvaziar `Vocabulary.keysCache` de todos os idiomas e chamar `HistoryStore.reload()`, para que nenhuma palavra fique sublinhada no P1, P4 e J4 (H1), o contador do ícone, o "Revisar (n)" do P0, a barra lateral, o J1, o A2 e a J5 mostrem zero, o J2 e o J4 mostrem o estado vazio, e o `ReminderScheduler` fique sem nenhum aviso pendente (`review-reminder-*`)
20b. WHEN o apagar salvou THEN o `StoreCompactor` SHALL rodar `PRAGMA wal_checkpoint(TRUNCATE)` e `VACUUM` no arquivo do store por uma conexão `sqlite3` própria, para que nenhum texto apagado fique em páginas livres do `.store` nem no `-wal` (H5, Q13, AD-135); um teste com store em disco procura um texto apagado nos bytes dos arquivos e não acha
    - IF a compactação falha (banco ocupado depois de 2 s, erro de disco) THEN os dados já apagados continuam apagados, nenhuma linha de erro aparece, `data.pendingCompaction` fica `true` e a compactação roda de novo na próxima abertura do app antes de qualquer leitura, até dar certo
21. The apagar SHALL deixar intacto todo arquivo fora do store do app, inclusive arquivos exportados; um teste com store em disco confere que nenhum arquivo de imagem externa sobra e que um arquivo numa pasta vizinha continua lá
22. IF uma sessão em foco do J1 ou uma edição do J2 está aberta quando os dados são apagados THEN o sistema SHALL encerrar a sessão (volta ao início do J1, que mostra o estado vazio, AD-117) e fechar a edição sem gravar; o A2 mostra "0 palavras · 0 para hoje"
23. IF o `save()` do apagar falha THEN nada SHALL mudar no disco e o sistema SHALL mostrar na linha "Apagar todos os dados" "Não foi possível apagar os dados. Tente de novo." (Assumptions)

### S5: canvas

24. WHEN a A6 fica pronta THEN o canvas `.doan/canvases/4-settings.html` SHALL ter `data-doan-implements` em `a6-a` e `a6-c`, sem as notas "não está no código", com frames novos para a linha de falha da exportação e do apagar e para os botões de exportar desabilitados com 0 palavras; `doan check` passa

### Transversal

25. The aba A6 SHALL funcionar só com teclado (Tab entre os botões, Esc fecha o alerta, Return no alerta não aciona "Apagar tudo") e com VoiceOver (cada botão "Exportar…" anuncia o item - "Exportar para o Anki", "Exportar CSV", "Exportação completa" - e "Apagar…" anuncia "Apagar todos os dados")
26. The aba SHALL caber na janela de Ajustes no tamanho dos frames (`a6-a`, `a6-c`) sem rolar
27. The 3b SHALL não fazer nenhuma chamada de rede
28. WHEN a 3b está pronta THEN um arquivo exportado pelo app (dados de exemplo do build Dev) SHALL ser importado no Anki para desktop instalado neste Mac a partir do site oficial (apps.ankiweb.net), criando o baralho `Verbula::Inglês` com os cards como o J1, e uma segunda importação SHALL atualizar sem duplicar (Q14; critério da fase 3 no PRD)

## Out of scope

| Excluded | Why |
| --- | --- |
| Pacote `.apkg` do Anki | PRD, Decisões: fora do MVP |
| Importar dados (de CSV, do Anki ou de uma exportação completa) | Não pedido nem desenhado |
| Exportar o agendamento para o Anki | O formato de texto do Anki não leva agendamento (door 1) |
| Exportar o Anki ou o CSV de outro idioma sem trocar o ativo | Q3: só o idioma ativo (AD-128) |
| Apagar os idiomas de estudo ou voltar os Ajustes ao padrão | Q4: os dois ficam (AD-129) |
| Mostrar o arquivo no Finder depois de exportar | Q9: sem retorno (AD-133) |
| Textos novos no `Localizable.xcstrings` | Fase 4 (AD-045) |
| J3 Escrever | Fase 3c (F7) |

## Assumptions

| Assumption | Chosen default | Rationale | Confirmed? |
| --- | --- | --- | --- |
| Valores de `review_status` no CSV | `new`, `due_today`, `learning`, `up_to_date` | Cabeçalhos em inglês e estáveis para scripts (Q8); são as quatro situações do J2 |y |
| Classe no verso do Anki | O nome que o J2 mostra ("verbo", "substantivo"…); sem classe, nada | O card segue o J1 (Q2) |y |
| Tags do Anki | Só `verbula` em cada nota | Deixa achar e apagar os cards do Verbula no Anki; o baralho já separa por idioma |y |
| Nome do baralho | `Verbula::<idioma de estudo>` com o nome em português do A2 ("Verbula::Inglês") | Q3 cita "Verbula::Inglês" |y |
| Falha ao apagar | Linha "Não foi possível apagar os dados. Tente de novo." na linha do apagar; nada apagado | Padrão AD-065, como a falha de exportar (Q9) |y |
| Nomes sugeridos no painel de salvar | `Verbula – Inglês – 2026-12-21.txt` / `.csv`; `Verbula – exportação 2026-12-21.zip` | Data no nome para várias exportações não se substituírem |y |
| Store só na memória | A exportação e o apagar funcionam com o que está na memória; sem arquivo, a compactação não roda | Não há o que perder no disco; a A6 não tem frame para esse estado | y |

**Open questions:** none - as Assumptions foram confirmadas (Q11) e a importação no Anki foi verificada com o motor oficial (External behavior)

## Answers

- Q1 Must never: "Apagar sem confirmar — "Apagar todos os dados" só apaga depois de "Apagar tudo" no alerta. Cancelar, Esc ou fechar o alerta não apagam nada.,Exportação incompleta — Um arquivo cortado ou com acentos quebrados nunca fica no disco como se estivesse certo. A escrita é atômica e, se falhar, aparece uma linha de erro.,Apagar deixa restos — Depois de apagar, não sobram imagens das capturas no disco, avisos de lembrete agendados nem contadores mostrando números antigos.,Apagar demais — "Apagar todos os dados" não mexe em nada fora do Verbula, e um arquivo exportado nunca é apagado." - Must never; criteria 6, 10, 12, 15, 16, 18, 19, 20, 21
- Q2 Card Anki: "Como o J1 (Recomendado) — Frente: a frase do contexto mais recente, com a palavra em negrito. Verso: lema, classe, tradução, tradução da frase e explicação. Reexportar atualiza os cards que já existem no Anki, porque cada nota leva o id da palavra." - criteria 3, 5; door 1; AD-127
- Q3 Idioma Anki: "Só o idioma ativo (Recomendado) — Como o CSV, exporta só o idioma de estudo ativo. O baralho se chama "Verbula::Inglês"." - criterion 2; door 1; AD-128
- Q4 Apagar tudo: "Dados; mantém idiomas e ajustes (Recomendado) — Apaga vocabulário, contextos, imagens, histórico e revisões de todos os idiomas. Os idiomas de estudo e os Ajustes ficam, e o app continua funcionando vazio, sem refazer o onboarding." - criteria 19, 20, 22; AD-129
- Q6 CSV: "Uma por palavra (Recomendado) — Colunas: lema, classe, tradução, explicação, frase e tradução do contexto mais recente, número de contextos, data em que foi salva, situação da revisão e próxima revisão. Abre bem numa planilha." - criteria 8, 9; door 2; AD-130
- Q7 Completa: "Um arquivo .zip — O mesmo conteúdo, compactado num arquivo só." - criteria 13–16; door 3; AD-131
- Q8 Formato CSV: "UTF-8 com BOM, vírgula (Recomendado) — O Excel e o Numbers abrem com os acentos certos. Os cabeçalhos ficam em inglês (`lemma`, `translation`), estáveis para scripts, e as datas em ISO 8601." - criteria 10, 11; doors 2, 3; AD-132
- Q10 Fórmulas CSV: "Proteger os dois — Todos os CSVs ganham o ' na frente desses campos. Fica seguro em qualquer planilha, mas o backup deixa de ser o texto exato." - criterion 10b; doors 2, 3; AD-134
- Q11 Padrões: "Aceito todos (Recomendado) — Os 7 entram como confirmados." - Assumptions (7 linhas `y`); criteria 2, 3, 8, 9, 13, 23
- Q12 SQLite: "Recriar o banco do zero — Depois de apagar, o app fecha o banco, apaga os arquivos e cria um novo só com os idiomas de estudo. Não sobra rastro, mas é bem mais complexo e arriscado: tudo que usa o banco precisa ser reaberto." - superado por Q13 (AD-135)
- Q13 Sem rastro: "Compactar no lugar (Recomendado) — Depois de apagar, o app compacta o banco: grava o diário pendente e reescreve o arquivo sem as áreas livres. O resultado é o mesmo que recriar, sem rastro, e o app segue aberto. Se a compactação falhar, os dados já foram apagados; ela é tentada de novo na próxima abertura." - criterion 20b; Must never; AD-135
- Q14 Teste Anki: "Instale o Anki aqui — Eu instalo o Anki neste Mac (baixando do site oficial) e testo a importação eu mesmo." - External behavior (motor oficial `anki` 26.11 já rodado); criterion 28
- Q9 Retorno: "Silêncio + desabilita vazio (Recomendado) — O painel de salvar fecha e pronto. Se der erro, aparece na linha a frase "Não foi possível exportar. Tente de novo.". Anki e CSV ficam desabilitados com 0 palavras no idioma ativo. A completa sempre pode exportar." - criteria 6, 7, 12, 16; AD-133

## Differences from the source

| Source shows | Product shows | Confirmed |
| --- | --- | --- |
| `a6-a`: falha ao exportar não desenhada | Linha "Não foi possível exportar. Tente de novo." na linha do item; frame novo | y - AD-133 |
| `a6-a`: botões com 0 palavras não desenhados | "Exportar…" do Anki e do CSV desabilitados; frame novo | y - AD-133 |
| `a6-c`: ícone do app, texto centralizado, segundo parágrafo menor e cinza, botões empilhados com Apagar tudo vermelho sólido | Alerta nativo do macOS 27: sem ícone, texto à esquerda, parágrafos iguais, botões lado a lado; frame e captura atualizados | y - AD-136 |

## Sources

- `PRD.md`, F6.4, tela A6, Requisitos não funcionais (Dados), Instalação (apagar antes de desinstalar), Decisões (Exportação), Fases de entrega (fase 3: "exportação abre no Anki") - binding
- Canvas `.doan/canvases/4-settings.html`, frames `a6-a` e `a6-c` - binding - exportados em 2026-12-21 com `doan render`
- ![a6-a](captures/a6-a.png) - binding - aba Dados em repouso
- ![a6-c](captures/a6-c.png) - binding - confirmação de apagar todos os dados
- Anki, "Text Files" (https://docs.ankiweb.net/importing/text-files.html) - referência do formato do door 1
