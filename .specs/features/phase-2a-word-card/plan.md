# Phase 2a - Card da palavra e salvar com contexto

**Approved**: 2026-12-18 - user: "Aprovado, pode abrir a issue da fase 2a"
**Issue:** #8
**Settled mid-build:** user: "Aprovado, pode abrir a issue da fase 2b e commitar" (plano da 2b, break round H1) - criterion 8: a explicação só é gravada no "Salvar" com a geração concluída, senão `nil` (AD-067); user (fix pass): "Igual ao P1 (Recomendado) — Mantém o código: todas as palavras do idioma de estudo ficam marcadas e clicáveis na imagem e no texto, coerente com P1 e J4. Registro uma AD e atualizo o frame p4-a para desenhar todas marcadas." - P4 marca todas as palavras do idioma de estudo (AD-097)
**Review:** sent at badfcdb
**Fix pass:** done - F1: `WordExplainer` asks for study-language examples with the word (instructions and `@Guide`) and keeps only those `ExampleCheck` (Lexicon, `NLLanguageRecognizer` limited to the pair + the word, a form or its lemma) accepts, retrying the examples once and otherwise ending without examples (real model, "backlog": 5 of 5 runs pass); F2/N8: a failed `Vocabulary.save` deletes only the word and context it inserted, and a failed `saveExplanation` restores only that field, instead of `context.rollback()`, so StudyLanguages and HistoryStore keep their pending changes and the failed context never reaches the store with its image; p1-b: `WordTextView` draws its own 1 pt dotted and 1.5 pt purple underlines below the descenders, unbroken and under the whole word; p2-a/p2-salva: black example bullets and "Salvar" drawn with the accent colour by a button style, independent of the key window; p4-a: image underlines narrowed to the word without its punctuation (`OCRWordBox`); p4-a function words underlined on the image and every word dotted in the recognized text kept by user decision (AD-097), frame `p4-a` updated to draw all words marked
**Break the plan:** round 1 - critical: 1 - (C1) a mesma classe `StudyLanguage` com `words` nas duas versões deixa V2 e V3 com o mesmo checksum e o app fecha com `NSException` ao abrir o store da 1c: door 1 congela `SchemaV2.StudyLanguage` e define `SchemaV3.StudyLanguage`, row em External behavior, criterion 19 grava o store com os tipos congelados; (H1) limite do Foundation Models em segundo plano: sonda de 25 pedidos num app accessory com painel não ativador, sem limite, row em External behavior, uma sessão por pedido (criteria 12, 14) e regenerar explicação ausente (Q18, criterion 20); (H2) "Salvar" confirmava sem gravar: Q17, criteria 43, 44 e mecanismo no Must never

## Problem

O autor traduz o dia inteiro pelo Verbula, mas nenhuma tradução vira estudo. As palavras do P1, do P4 e do J4 são texto puro, sem clique (AD-004, AD-013; `TranslationPanelView.swift:15`, `CapturePanelView.swift:20`). Para saber o que uma palavra quer dizer sozinha, a forma de dicionário, a classe, a pronúncia ou o registro, ele precisa sair do app. Nada fica guardado: a palavra nova de hoje volta amanhã como se fosse a primeira vez. O PRD diz que "aprender é o objetivo; a tradução é a porta de entrada" (princípio 3) e define a fase 2 como "Pronto quando: palavras salvas a partir de texto e de captura, com formas agrupadas por lema". A evidência é o código e o PRD (F4, F5.1–F5.3); o PRD não dá números de uso.

Quando a 2a estiver pronta, cada palavra do idioma de estudo no P1, no P4 (imagem e texto) e no detalhe do J4 abre o card P2. O card mostra o lema e a classe, a tradução isolada e o sentido na frase, a definição do dicionário, a explicação gerada no dispositivo e a pronúncia normal e lenta. Phrasal verbs em inglês abrem juntos, e arrastar sobre palavras abre o card de uma expressão. "Salvar" guarda a palavra no idioma de estudo do texto, com a frase, a tradução da frase, a data e, quando veio de captura, a imagem. Salvar outra forma da mesma palavra acrescenta um contexto ao mesmo card. As palavras já salvas aparecem sublinhadas no P1. A tela de vocabulário (J2), o O6 e o "Apagar de vez" do A2 ficam para a 2b (AD-057).

## Must never

| Must never | Mechanism | Criterion |
| --- | --- | --- |
| Palavra no idioma errado ("Uma palavra é salva no idioma de estudo errado (o par ativo mudou, ou a palavra era do idioma nativo).") | `WordTarget` (Lexicon) decide quais palavras são clicáveis: só as do lado cujo idioma é o idioma de estudo da direção do texto (origem quando `source == study`, tradução quando `target == study`); as do idioma nativo nunca abrem card. O pedido do card carrega o `StudyLanguage.id` do texto em que a palavra foi clicada (o par com que o P1/P4 traduziu, ou o do `TranslationRecord` no J4), e `Vocabulary.save` (Study) grava nesse id, nunca no "ativo agora". Trocar o idioma ativo fecha o card antes de esvaziar o painel (`TranslationController.setPair`, 1c) | 3, 4, 26, 27 |
| Perder vocabulário ("Palavras ou contextos somem ao atualizar o app (schema novo), ao salvar de novo a mesma palavra ou ao arquivar o idioma.") | Door 1: `SchemaV3` só acrescenta `WordEntry` e `Occurrence` e a relação inversa em `StudyLanguage`; estágio leve V2→V3; um teste grava um store V2 em disco, abre com o plano V3 e confere todos os `TranslationRecord` e `StudyLanguage`. `Vocabulary.save` grava (`context.save()`) antes de o card mudar de estado e não grava com o store em memória (`HistoryStore.isPersistent`, 1a); busca o `WordEntry` pela chave e acrescenta uma `Occurrence`; nunca insere um segundo `WordEntry` com a mesma chave (o `#Unique` do SwiftData faz upsert e sobrescreveria o existente). Nenhum caminho da 2a apaga `WordEntry` ou `Occurrence`; arquivar (1c) só marca `archivedAt`. Testes conferem contagens antes e depois de salvar de novo, salvar outra forma e arquivar | 19, 20, 21, 22, 25, 43, 44 |
| Imagem fora do lugar ("A imagem de uma captura fica no disco ou no banco sem o usuário ter salvo uma palavra dela, ou continua lá depois de apagada.") | A imagem da captura continua só na memória do P4 (mecanismo da 1b, `CaptureFlow`). `CaptureImageReduction` (Study) só é chamada por `Vocabulary.save` quando o pedido vem do P4, e a `Occurrence` guarda o PNG reduzido em `imageData` (`.externalStorage`, dentro da pasta do store, AD-008). Nenhum outro caminho escreve a imagem. Apagar palavra ou contexto não existe na 2a; a 2b, que traz o apagar, cuida da limpeza (Out of scope). Teste: salvar do P1 e do J4 grava `imageData == nil`; fechar o P4 sem salvar deixa o store sem nenhum `imageData` | 33, 34, 35 |
| Conteúdo gerado sem selo ("Algo escrito pelo modelo do dispositivo aparece sem o selo 'gerado no dispositivo' (inclui o sentido 'nesta frase' e o falso cognato).") | `WordCard` (Lexicon) monta o card como uma lista de seções; todo texto do modelo entra como `GeneratedText`, e uma seção com `GeneratedText` tem `showsGeneratedBadge == true` por construção (não há outro inicializador). A view só desenha texto gerado através de `GeneratedBadgeLabel`. Teste: para cada combinação de seções, toda seção com conteúdo do modelo tem o selo | 12, 14, 16 |
| (da 1a, 1b e 1c) Texto sair do Mac, ler sem o seu gesto, perder histórico | Mecanismos anteriores sem mudança; o modelo do dispositivo e o dicionário rodam no Mac; `NoNetworkTests` continua valendo | 40 |

## External behavior

| Behavior relied on | Verified by | Evidence |
| --- | --- | --- |
| `NLTagger` (`.lexicalClass`, `.lemma`, inglês) marca a partícula de phrasal verbs como `Particle` quando vem logo depois do verbo ou depois de um pronome, e dá o lema do verbo; "to" de infinitivo também sai como `Particle`; com objeto no meio ("figure it out") ou com preposição ("ran into") não marca | sandbox | 2026-12-18, `/tmp/v2a-spike/nl.swift`: "gave/Verb/give up/Particle/up"; "took/Verb/take off/Particle/off"; "look/Verb/look it/Pronoun/it up/Particle/up"; "need/Verb/need to/Particle/to"; "figure/Verb/figure it/Pronoun/it out/Preposition/out"; "ran/Verb/run into/Preposition/into"; "scoped/Verb/scope it/Pronoun/it down/Adverb/down" |
| `NLTagger` dá lema e classe em pt-BR e en, e nada em japonês | sandbox | fase 0, `docs/phase-0-api-limits.md`, "Lema e classe gramatical"; "better" fica "better" |
| `DCSCopyTextDefinition` devolve texto puro no formato "palavra · pronúncia · classe definição: exemplo"; para um phrasal devolve o verbete inteiro do verbo, com a seção "PHRASAL VERBS" contendo o phrasal; não escolhe o dicionário e pode devolver outro idioma ("saudade" veio do inglês); japonês não tem dicionário | sandbox | 2026-12-18, `/tmp/v2a-spike/dcs.swift`: "backlog back·log \| ˈbakˌlôɡ \| noun an accumulation of something, especially uncompleted work…: the company took…"; "give up len 9616 has PHRASAL: true -> give up 1 cease making an effort…"; "take off len 225 has PHRASAL: false"; fase 0, "Dicionário" |
| `TranslationSession` traduz uma palavra solta (40–2000 ms), às vezes com inicial maiúscula ("Descobrir") ou mal para phrasal ("give up" → "Dar desistência") | sandbox | 2026-12-18, `/tmp/v2a-spike/tr.swift` no macOS 27.2.1: backlog → "trabalho em atraso", eventually → "por fim", postpone → "adiar", run → "correr", figure out → "Descobrir" |
| Uma `TranslationSession` só pode ser usada dentro do `.translationTask` de uma view visível (AD-009) | test | regra da 1a, `TranslationController.swift`; o card traduz a palavra e a frase no `.translationTask` da própria view |
| `SystemLanguageModel.default.availability` é `available` neste Mac; `LanguageModelSession.streamResponse(generating:)` com `@Generable` entrega a resposta parcial em sequência; primeiro token em 1,3–4,2 s, total 3,2–7,6 s; roda num processo de teste sem janela | sandbox + doc | fase 0, "Foundation Models"; https://developer.apple.com/documentation/foundationmodels/languagemodelsession/streamresponse(generating:includeschemainprompt:options:isolation:prompt:) |
| O modelo do dispositivo erra alertas de falso cognato (3 de 5 na pergunta direta) e marca quase tudo como "formal" | sandbox | fase 0, "Foundation Models"; mantido por decisão do autor (Q2), com o selo |
| `AVSpeechSynthesizer` com taxa menor quase não alonga a fala: 0,5 → 1,95 s; 0,35 → 2,34 s; 0,25 → 2,52 s ("postponed until further notice", voz en-US) | sandbox | 2026-12-18, `/tmp/v2a-spike/sp.swift` com `write(_:toBufferCallback:)` |
| `AVAudioUnitTimePitch.rate` (1/32 a 32) muda a velocidade sem mudar o tom; `AVSpeechSynthesizer.write(_:toBufferCallback:)` entrega buffers PCM sem tocar som | doc + sandbox | https://developer.apple.com/documentation/avfaudio/avaudiounittimepitch/rate; buffers: fase 0, "Voz" e `/tmp/v2a-spike/sp.swift` |
| `#Unique` do SwiftData faz upsert: inserir um modelo com a mesma chave única substitui os valores do existente em vez de falhar | doc | https://developer.apple.com/documentation/swiftdata/unique(_:) ("…SwiftData performs an upsert…"); por isso `Vocabulary.save` nunca insere sem buscar antes |
| `@Attribute(.externalStorage)` guarda dados grandes num arquivo ao lado do store, gerenciado pelo SwiftData | doc | https://developer.apple.com/documentation/swiftdata/schema/attribute/option/externalstorage; o que acontece com o arquivo ao apagar fica para a 2b, que traz o apagar |
| Duas versões cujo conjunto de entidades e atributos é igual geram o mesmo checksum; abrir o store lança `NSInvalidArgumentException: 'Duplicate version checksums detected.'`, que o `catch` do Swift não pega e fecha o app. Isso acontece se a mesma classe `StudyLanguage` (com `words`) for usada na `SchemaV2` e na `SchemaV3`, porque o `Schema` segue as relações | sandbox | 2026-12-18, rodada do break the plan em `/tmp`: `Schema(versionedSchema: V2.self).entities` = `["Lang", "Word"]`, igual ao V3; abrir o store V2 terminou com a exceção |
| `LanguageModelSession` responde num app `.accessory` com um `NSPanel` `.nonactivatingPanel` e outro app na frente, sem `rateLimited`, em 25 pedidos seguidos (uma sessão por pedido), 0,6–3,5 s cada; a doc diz que `rateLimited` só ocorre em segundo plano acima do limite do sistema, e `concurrentRequests` ocorre com dois pedidos na mesma sessão | sandbox + doc | 2026-12-18, `/tmp/v2a-spike/fm.swift`: "active: false front: Dia … ok 25 fail 0"; https://developer.apple.com/documentation/foundationmodels/languagemodelsession/generationerror |
| Migração leve do SwiftData acrescenta entidades novas e uma relação opcional sem perder linhas | doc + test | https://developer.apple.com/documentation/swiftdata/migrationstage/lightweight(fromversion:toversion:); criterion 19 testa com um store V2 real |

## Shape

Reaproveita o `TranslationController` e o `.translationTask` da 1a (AD-009), o `OCRResult` com caixas por palavra da 1b, o `SpeechController`, o `LanguageCapabilities`/`PairFeatures` (1c) para esconder o que o par não tem, e o `StudyLanguage` e o par ativo da 1c (AD-049, AD-056). As regras que mudam um resultado ficam no `VerbulaKit` e rodam com `swift test` (AD-002): quais palavras são clicáveis, a junção de phrasal verbs e da seleção arrastada, a chave de agrupamento, o recorte da frase, a limpeza da definição, as seções do card e o selo, salvar e acrescentar contexto, a redução da imagem e quais palavras aparecem sublinhadas. Dois alvos novos no pacote seguem os módulos do PRD: `Lexicon` (card) e `Study` (vocabulário).

Depende da 1c construída (SchemaV2, `StudyLanguages`, `PairFeatures`, par ativo).

1. clique numa palavra (P1, P4 imagem ou texto, detalhe do J4) -> `WordTarget` (new, Lexicon) separa o texto em palavras com `NLTokenizer`, decide quais são clicáveis (idioma de estudo) e junta verbo + partícula em inglês; arrastar sobre palavras vira uma expressão. Entrega `WordLookup` (forma, faixa, frase, idioma, `StudyLanguage.id`, origem, app, imagem opcional)
2. `WordCardController` (new, app `Verbula/WordCard/`) abre o popover ancorado na palavra e pergunta a `Vocabulary` (new, Study) se a chave já existe
3. `Lexicon` (new): `LemmaReader` (NLTagger) dá lema e classe; `DictionaryLookup` (DCS) dá a primeira acepção, validada no idioma de estudo; o `.translationTask` do card traduz a palavra e a frase (AD-009); `WordExplainer` (Foundation Models, macOS 26+) gera em streaming o sentido na frase e a explicação. `WordCard` monta as seções e o selo; o que `PairFeatures` não tem some
4. "Ouvir"/"Lento" -> `SpeechController` (exists) fala o lema; "Lento" toca o mesmo áudio a 0,6× por `AVAudioUnitTimePitch`
5. "Salvar" -> `Vocabulary.save` (new, Study) busca o `WordEntry` pela chave no `StudyLanguage` do texto; cria se não existe e acrescenta uma `Occurrence` (frase, tradução da frase, forma, origem, app, data, imagem reduzida só do P4), persiste no SwiftData (door 1). A explicação em geração continua num `ExplanationJobs` (new, app) e é gravada no `WordEntry` quando termina
6. out: o card vira `p2-salva`; `SavedWordMarks` (new, Study) devolve as faixas sublinhadas do texto do P1 na próxima renderização

```mermaid
flowchart LR
    U["P1 · P4 · J4 detalhe"] -->|"1. clique / arrastar"| T["WordTarget (new, Lexicon)"]
    T -->|"2. WordLookup"| C["WordCardController (new, app)"]
    C -->|2| V["Vocabulary (new, Study)"]
    C -->|3| L["LemmaReader · DictionaryLookup · WordExplainer (new, Lexicon)"]
    C -->|"3. .translationTask (AD-009)"| TR["Translation"]
    L --> W["WordCard (new, Lexicon) · seções + selo"]
    C -->|4| S["SpeechController (exists)"]
    C -->|"5. Salvar"| V
    V -->|"5. door 1"| DB[("SwiftData SchemaV3")]
    C -->|5| J["ExplanationJobs (new, app)"]
    J -->|"5. explicação ao terminar"| V
    V -->|"6. SavedWordMarks"| U
```

**Changes underneath**

| Front | What changes |
| --- | --- |
| domain | `StudyLanguage` (1c) passa a ser dono de `WordEntry` (F1.4: cada idioma tem seu conjunto de palavras) - quem lê: `StudyLanguages` (1c) e o A2 (contagem na 2b) |
| stored data | SchemaV3 acrescenta `WordEntry` e `Occurrence` e a relação `StudyLanguage.words`; estágio leve V2→V3; nada a preencher (vocabulário começa vazio) |
| readers | P1: palavras clicáveis, sublinhado e legenda (criterion 28); P4: palavras clicáveis na imagem e no texto e a linha "Clique numa palavra da imagem para abrir o card" (criterion 31); J4 detalhe: palavras clicáveis (criterion 36) |
| shared code | `TranslationPanelView` (1a, criterion 19 da 1a "sem clique" deixa de valer) - usado só por `TranslationPanel.swift`; `CapturePanelView` - usado por `PanelController.swift`; `HistoryDetailView` - usado por `HistoryView.swift`; `SpeechController.speak` ganha a variante lenta - callers (`grep -rn "SpeechController\|speech\." Verbula`): `TranslationPanelView.swift`, `CapturePanelView.swift`, `HistorySpeaker.swift`, continuam na velocidade normal; `VerbulaMigrationPlan.schemas`/`stages` (1a, 1c) ganham V3 - caller: `HistoryStore.swift`; `TranslationController.setPair` (1c) ganha o fechamento do card antes de esvaziar - callers: `StudyLanguages` (1c); `Package.swift` ganha os alvos `Lexicon` e `Study` (AD-083); `SourceTextField` (`PasteAwareTextView` passa a herdar de `WordTextView`, TextKit 1) e a coluna de tradução do `TranslationPanelView` em `WordReadingText` (AD-084); `TranslationController.onWillEmptyForNewPair` (AD-084); `SpeechRequest` ganha `init` público; `WordTextView` expõe cada palavra clicável como elemento de acessibilidade com a ação "Abrir card" (criterion 42), em P1, P4 e J4; `DictionaryLookup` (AD-086); `ExplanationJobs` e `Vocabulary.saveExplanation` (AD-087) |

```mermaid
erDiagram
    StudyLanguage ||--o{ WordEntry : "owns"
    WordEntry ||--|{ Occurrence : "has"
    StudyLanguage ||..o{ TranslationRecord : "by language tags, no relation (AD-049)"
```

New: `WordEntry`, `Occurrence`, `StudyLanguage.words` (cascade). One-way constraints: `WordEntry` único por (`studyLanguageID`, `key`) (door 1); `key` normalizado (door 2).

```mermaid
stateDiagram-v2
    [*] --> Aberto : clique na palavra
    Aberto --> Carregando : lema, tradução, dicionário, explicação
    Carregando --> Pronto : tradução da palavra e da frase chegaram
    Pronto --> Salvando : Salvar
    Salvando --> JaSalva : Occurrence gravada
    [*] --> JaSalva : clique numa palavra cuja chave existe
    JaSalva --> Salvando : "Salva · adicionar este contexto"
    JaSalva --> ContextoGuardado : a frase já é uma ocorrência
    Aberto --> [*] : Esc, clique fora, painel fechou, idioma ativo trocou
    Pronto --> [*] : Esc, clique fora, painel fechou, idioma ativo trocou
    JaSalva --> [*] : Esc, clique fora, painel fechou, idioma ativo trocou
```

A explicação de uma palavra salva cedo continua depois do card fechar: `Gerando --> Gravada` quando termina, `Gerando --> Ausente` se falha ou o app fecha.

## Surface

None - nada consumido fora do app; o Serviços e os atalhos da 1b não mudam.

## Landing

| One-way door | Literal shape | Alternative rejected |
| --- | --- | --- |
| 1. Schema V3 com `WordEntry` e `Occurrence` | `enum SchemaV3: VersionedSchema { versionIdentifier = Schema.Version(3, 0, 0); models = [TranslationRecord.self, StudyLanguage.self, WordEntry.self, Occurrence.self] }`; `@Model final class WordEntry { #Unique<WordEntry>([\.studyLanguageID, \.key]); var id: UUID; var studyLanguageID: UUID; var studyLanguage: StudyLanguage?; var key: String; var lemma: String; var partOfSpeech: String?; var translation: String; var definition: String?; var explanation: String?; var createdAt: Date; @Relationship(deleteRule: .cascade, inverse: \Occurrence.word) var occurrences: [Occurrence] }`; `@Model final class Occurrence { var id: UUID; var word: WordEntry?; var sentence: String; var sentenceTranslation: String; var form: String; var formRange: [Int] /* [início, comprimento] em UTF-16 na frase; uma expressão separada tem 4 */; var origin: String; var sourceAppName: String?; var createdAt: Date; @Attribute(.externalStorage) var imageData: Data? }`; a forma da 1c fica congelada como `SchemaV2.StudyLanguage` (tipo aninhado sem `words`, como a door 1 da 1c já define) e `SchemaV3.StudyLanguage` repete os atributos e acrescenta `@Relationship(deleteRule: .cascade, inverse: \WordEntry.studyLanguage) var words: [WordEntry]`; `typealias StudyLanguage = SchemaV3.StudyLanguage`; `VerbulaMigrationPlan.stages += [.lightweight(fromVersion: SchemaV2.self, toVersion: SchemaV3.self)]`. `explanation` é texto com Markdown simples (parágrafos e lista "- " dos exemplos), para a 2b editar como texto (`j2-editar`). Sem `ReviewState`: entra na fase 3 | Uma classe `StudyLanguage` só para V2 e V3: as duas versões ficam com o mesmo checksum e o app fecha ao abrir o store (break round, C1); `#Unique` só na relação `studyLanguage`: o SwiftData não aceita relação em `#Unique`; guardar a explicação estruturada (JSON por campo): a 2b edita a explicação como um texto só |
| 2. Chave de agrupamento | `key = lemas em minúsculas, unidos por " "` ("ran" → `run`, "gave … up" → `give up`, "Backlog" → `backlog`); sem lema no idioma (japonês) ou lema igual a `nil`: a forma encontrada em minúsculas, com `folding(options: [.caseInsensitive, .widthInsensitive])`; classe gramatical fora da chave (Q7) | Lema + classe: duplica cards quando o `NLTagger` erra a classe (Q7) |
| 3. Imagem da ocorrência | PNG com o lado maior até 800 px (sem aumentar imagem menor), em `Occurrence.imageData` com `.externalStorage` dentro da pasta do store (AD-008); só gravada no salvar a partir do P4 | Captura inteira (Q3); arquivo próprio em Application Support: dois lugares para limpar ao apagar |

- Nada mais nesta mudança é difícil de reverter

## Criteria

### S1: clicar numa palavra do P1, ver o card e salvar (P1)

Do P1 traduzido, o autor clica numa palavra em inglês, vê lema, classe, tradução e pronúncia, salva, e a palavra aparece sublinhada.

**Acceptance Criteria**

1. WHILE o P1 mostra uma tradução concluída THE sistema SHALL mostrar cada palavra do lado no idioma de estudo com o sublinhado pontilhado de `.specs/features/phase-2a-word-card/captures/p1-b.png` e cursor de mão; as do lado nativo continuam texto puro
   - Inglês → Português: palavras da coluna de origem; Português → Inglês: palavras da coluna de tradução; números, pontuação e espaços nunca são clicáveis
2. WHILE a tradução não terminou (traduzindo, falha, modelo não baixado) THE sistema SHALL mostrar as palavras sem sublinhado e sem clique
3. WHEN o autor clica numa palavra clicável THEN o sistema SHALL abrir o P2 ancorado nela, como em `captures/p2-a.png`, com a palavra realçada no texto enquanto o card está aberto
4. IF o idioma de um texto não é o de estudo do par com que foi traduzido THEN nenhuma palavra dele SHALL ser clicável
   - P1 em Português → Inglês: "reunião" (origem) não abre card; "meeting" (tradução) abre
5. WHEN o P2 abre THEN o título SHALL ser o lema e, ao lado, a classe gramatical em português ("substantivo", "verbo", "adjetivo", "advérbio", "pronome", "preposição", "conjunção", "interjeição", "determinante", "numeral")
   - "ran" → "run" verbo; "children" → "child" substantivo; "better" → "better" (o tagger não dá "good"); idioma sem lema (japonês) → a forma encontrada, sem classe
6. WHEN o P2 abre THEN a primeira linha abaixo do título SHALL ser a tradução isolada da palavra pelo tradutor do sistema, com a inicial em minúscula quando a palavra de origem é minúscula, sem "· nesta frase" (AD-058)
   - "figure out" → "descobrir" (o tradutor devolveu "Descobrir")
7. WHERE o idioma de estudo tem voz instalada THE P2 SHALL mostrar "Ouvir" e "Lento"; "Ouvir" fala o lema na voz do idioma de estudo e "Lento" fala o mesmo áudio a 0,6× sem mudar o tom (Q10)
   - a duração de "Lento" é pelo menos 1,5× a de "Ouvir"; sem voz para o idioma → os dois botões não aparecem
8. WHEN o autor clica em "Salvar" num card cuja chave não existe no `StudyLanguage` do texto THEN o sistema SHALL gravar um `WordEntry` (lema, classe, tradução isolada, definição que já chegaram e a explicação só se a geração já terminou; com o streaming em curso, `explanation = nil` e o `ExplanationJobs` grava o texto completo quando termina, AD-067) e uma `Occurrence` com a frase que contém a palavra, a tradução dessa frase feita à parte pelo tradutor do sistema (Q13), a forma encontrada, a origem e o app do texto e a data do clique; o card passa a `captures/p2-salva.png` com "No vocabulário desde <dia mês> · 1 contexto"
   - parágrafo de três frases, clique na palavra da segunda → `sentence` = só a segunda frase
9. WHILE a tradução da palavra ou a da frase não chegou THE "Salvar" SHALL ficar desabilitado; um indicador aparece no botão só depois de 300 ms
10. WHEN o autor fecha o P2 (Esc, clique fora do card) THEN o sistema SHALL fechar só o card e manter o P1 aberto; o próximo Esc fecha o P1 como hoje
11. WHEN o P1 fecha ou troca para o P4 com o card aberto THEN o card SHALL fechar junto, sem gravar nada que não foi salvo

### S2: dicionário e explicação gerada

O card completo de `p2-a`, com as seções que o par e o Mac oferecem.

**Acceptance Criteria**

12. WHERE o modelo do dispositivo está disponível e suporta o idioma nativo THE P2 SHALL mostrar, abaixo da tradução isolada, a linha menor e cinza "nesta frase: <sentido>" gerada pelo modelo a partir da frase, com o selo "gerado no dispositivo" (AD-058), numa `LanguageModelSession` própria, separada da explicação
13. WHERE `DictionaryLookup` devolve uma definição cujo idioma (`NLLanguageRecognizer`) é o idioma de estudo THE P2 SHALL mostrar a seção "DICIONÁRIO" com só a primeira acepção, sem pronúncia, separadores `|`, marcações `<…>` e números de acepção, e sem o exemplo depois de ":"
    - "backlog" → "an accumulation of something, especially uncompleted work or matters that need to be dealt with"; "saudade" com definição em inglês num par pt-BR → seção some; japonês → seção some
14. WHERE o modelo do dispositivo está disponível THE P2 SHALL mostrar a seção "EXPLICAÇÃO" com o selo "gerado no dispositivo", escrita no idioma nativo e chegando em streaming numa `LanguageModelSession` própria: significados, dois ou três exemplos no idioma de estudo, registro, combinações comuns e o alerta de falso cognato quando o modelo der um (Q2)
15. IF o modelo não está disponível, não suporta o idioma nativo ou a geração falha THEN a linha "nesta frase" e a seção "EXPLICAÇÃO" SHALL não aparecer, sem mensagem de erro (princípio 4, F4.7)
16. The P2 SHALL nunca mostrar texto do modelo sem o selo "gerado no dispositivo" ao lado (Must never)
17. WHEN o autor clica em "Salvar" antes de a explicação terminar THEN o sistema SHALL gravar a palavra na hora e gravar a explicação no `WordEntry` quando ela terminar, mesmo que o card ou o painel tenham fechado (Q12)
    - geração falha ou o app fecha antes → `explanation == nil`; a palavra e o contexto continuam gravados
18. The rodapé do P2 SHALL não mostrar "Exemplo ilustrativo de saída do modelo" (nota do canvas, não do produto)

### S3: salvar de novo agrupa pelo lema

**Acceptance Criteria**

19. WHEN o app abre um store gravado pelos tipos congelados da `SchemaV2` THEN o sistema SHALL migrar para a `SchemaV3` sem exceção, mantendo todos os `TranslationRecord` e `StudyLanguage` (com `archivedAt`), com vocabulário vazio
    - store V2 com 3 registros e 2 idiomas, um arquivado → abre com 3 e 2, o arquivado continua arquivado; `SchemaV2` e `SchemaV3` têm entidades diferentes
20. WHEN o autor clica numa palavra cuja chave já existe no `StudyLanguage` do texto THEN o P2 SHALL mostrar `captures/p2-salva.png`: tradução, definição e explicação vindas do `WordEntry` salvo (sem gerar de novo; se `explanation == nil`, gera em streaming e grava quando termina, Q18), a linha "nesta frase" gerada para a frase atual, "No vocabulário desde <dia mês> · <n> contextos" e o botão "Salva · adicionar este contexto" (Q11)
21. WHEN o autor usa "Salva · adicionar este contexto" THEN o sistema SHALL acrescentar uma `Occurrence` ao mesmo `WordEntry`, sem mudar lema, classe, tradução, definição nem explicação, e a contagem de contextos SHALL subir 1
    - salvo "run" em "I run daily"; clique em "ran" em "She ran home" → mesmo card, 2 contextos; "Run" no início de frase → mesmo card
22. IF a frase atual já é uma `Occurrence` do `WordEntry` (mesma frase, sem diferenciar espaços nas pontas) THEN o botão SHALL ser "Salva · este contexto já está guardado", desabilitado (Q11)
23. WHERE o idioma não tem lema (japonês) THE chave SHALL ser a forma encontrada em minúsculas e sem diferença de largura; formas diferentes viram cards diferentes
24. The classe mostrada para um `WordEntry` SHALL ser a da primeira vez que foi salvo; "run" substantivo salvo depois de "run" verbo cai no mesmo card, que continua "verbo" (Q7)
25. WHEN o autor arquiva o idioma de estudo (A2, 1c) e o traz de volta com "+" THEN todas as palavras e contextos dele SHALL continuar lá
26. WHEN o idioma ativo troca com o card aberto THEN o card SHALL fechar antes de o painel esvaziar e nada SHALL ser gravado no novo idioma
27. The `Occurrence` e o `WordEntry` SHALL ser gravados no `StudyLanguage` com que o texto foi traduzido; num histórico do J4 do mesmo par isso é o idioma ativo, e o card nunca grava num idioma de outro par
28. WHILE o P1 mostra um texto com palavras cuja chave existe no `StudyLanguage` do texto THE sistema SHALL sublinhar essas palavras com o traço contínuo roxo de `captures/p1-b.png` ("eventually") e mostrar no rodapé "sublinhado já está no vocabulário"; sem nenhuma palavra salva no texto, a legenda some
    - salvo "run": em "She ran home", "ran" sublinhado; salvo "give up": "gave" e "up" sublinhados em "I gave up"

### S4: expressões e phrasal verbs

**Acceptance Criteria**

29. WHERE o idioma de estudo é inglês THE `WordTarget` SHALL juntar num alvo só um verbo seguido de `Particle`, direto ou com um pronome no meio, exceto quando a partícula é "to"; verbo e partícula ficam sublinhados juntos e clicar em qualquer um abre o card do phrasal (Q6, Q9)
    - "I gave up smoking" → "give up"; "Please look it up" → "look up" (forma "look … up"); "The plane took off" → "take off"; "We need to fix it" → "need" sozinho; "figure it out" → "figure" e "out" separados (o tagger dá `Preposition`)
30. WHEN o card de um phrasal está aberto THEN ele SHALL mostrar a linha "Ver só “<verbo>”", que troca o card para o verbo sozinho (AD-059)
31. WHEN o autor arrasta sobre duas a oito palavras clicáveis vizinhas da mesma frase (ou clica numa e ⇧-clica noutra) THEN o sistema SHALL abrir o card da expressão: título com os lemas unidos, sem classe gramatical, tradução isolada da expressão, dicionário pela seção "PHRASAL VERBS" do verbete do primeiro verbo quando ela contém a expressão (senão a seção some) e explicação do modelo
    - arrastar "on the same page" → card "on the same page"; arrastar por duas frases → só a parte da primeira frase; nove palavras → só as oito primeiras

### S5: palavras da captura e do histórico

**Acceptance Criteria**

32. WHILE o P4 mostra um texto reconhecido no idioma de estudo com a tradução concluída THE sistema SHALL mostrar as palavras clicáveis na imagem, na posição da caixa de cada palavra, e no texto reconhecido, com a linha "Clique numa palavra da imagem para abrir o card" abaixo da imagem, como em `captures/p4-a.png`; a palavra do card aberto se acende nos dois lados
33. WHEN o autor salva uma palavra a partir do P4 THEN a `Occurrence` SHALL guardar a captura reduzida (PNG, lado maior até 800 px) em `imageData`, com origem "capture" e o app da captura (Q3)
34. WHEN o autor salva a partir do P1 ou do J4 THEN `imageData` SHALL ficar `nil`
35. IF o autor fecha o P4 sem salvar nenhuma palavra THEN nada da captura SHALL ficar no store nem em disco (mecanismo da 1b, `Verbula-capture` vazia)
36. WHEN o autor abre uma tradução no J4 THEN as palavras do bloco no idioma de estudo SHALL ser clicáveis como no P1 e abrir o mesmo P2; com o mesmo pontilhado e o mesmo sublinhado roxo do P1 só no bloco do idioma de estudo (AD-064); salvar grava a origem, o app e a data do registro (Q16)
37. WHILE o card está aberto no P4 ou no J4 THE Esc SHALL fechar só o card

### S6: salvar que falha

43. IF o histórico está só na memória (`HistoryStore.isPersistent == false`) THEN "Salvar" SHALL ficar desabilitado e o card SHALL mostrar a linha "O vocabulário não está sendo salvo neste Mac." (Q17, AD-065)
44. IF a gravação falha THEN o card SHALL continuar com "Salvar", sem sublinhado novo no P1, e mostrar a linha "Não foi possível salvar. Tente de novo."; o card só passa a `p2-salva` depois de `context.save()` voltar sem erro (Q17, AD-065)
    - `save()` lança → nenhum `WordEntry`/`Occurrence` novo no contexto (rollback) e a linha aparece; tentar de novo com sucesso → `p2-salva` com 1 contexto

### S7: dados de exemplo no build Dev

**Acceptance Criteria**

38. WHERE o build é Debug (bundle `.dev`) THE P0 SHALL ter o item "Semear vocabulário de exemplo", que grava no `StudyLanguage` ativo as palavras dos frames (backlog, eventually, figure out, deploy, thorough, outage, rely on, bottleneck, on the same page, skim) com seus contextos, pulando as que já existem (Q14)
39. The build Release SHALL não ter o item nem o código de semear (`#if DEBUG`)

### Transversal

40. The app SHALL não fazer nenhuma chamada de rede nova; `NoNetworkTests` passa com os alvos `Lexicon` e `Study`
41. WHEN o card fica pronto THEN o canvas `.doan/canvases/2-panels.html` SHALL ter `p2-a` e `p2-salva` com a tradução isolada e a linha "nesta frase" (AD-058), a linha "Ver só" num estado de phrasal (AD-059), os estados de salvar que falha (AD-065), o `j4-digitado` com palavras clicáveis (AD-064), `data-doan-implements` nos frames e as notas de `p1-b`, `p4-a` e `j4-digitado` sem "não está no código" para as palavras clicáveis; `doan check` passa
42. The P2 SHALL ter navegação por teclado e VoiceOver: Tab passa por Ouvir, Lento, "Ver só" e Salvar; cada palavra clicável é um elemento de acessibilidade com a ação "Abrir card"

## Out of scope

| Excluded | Why |
| --- | --- |
| Tela de vocabulário J2 (lista, busca, filtros, detalhe, editar, apagar palavra e contexto) | Fase 2b (AD-057) |
| O6 "Sua primeira tradução", A1 com "seis passos", `onboarding.completedVersion` 2 | Fase 2b (AD-057, AD-012, AD-052) |
| Contagens "<n> palavras" no A2 e na barra lateral, "Apagar de vez" um idioma | Fase 2b (AD-057, AD-053) |
| Limpeza da imagem e do arquivo `.externalStorage` ao apagar | Fase 2b, que traz o apagar |
| Editar o card no P2 | J2 "Editar" na 2b (`j2-editar`) |
| `ReviewState`, "Vencem hoje", contador no ícone | Fase 3 |
| Lista curada de falsos cognatos | Autor escolheu manter o alerta do modelo (Q2) |
| Detectar expressões fora de phrasal verbs em inglês (idioms, "figure it out") | Q6: só phrasal com `Particle`; o resto por arrastar |
| Item "Vocabulário" do P0 e da barra lateral habilitados | Abrem o J2, que é da 2b; continuam desabilitados (AD-013) |
| Textos novos no `Localizable.xcstrings` | Fase 4 (AD-045) |
| Issue #2 (OCR lento depois do boot) | Não muda com o card |

## Assumptions

| Assumption | Chosen default | Rationale | Confirmed? |
| --- | --- | --- | --- |
| Visual das palavras clicáveis no J4 (o frame `j4-digitado` desenha texto puro) | O mesmo pontilhado e o mesmo sublinhado roxo do P1, e o canvas é atualizado | Q15 | y |
| Data da `Occurrence` salva a partir do J4 | A data do registro no histórico | Q16 | y |
| Phrasal só em inglês | A junção de verbo + partícula vale só quando o idioma de estudo é `en` | O spike só mediu inglês; em alemão a "partícula" separável funciona diferente | y - Q6 escolheu a opção que diz "funciona só em inglês" |
| Lento a 0,6× | `AVAudioUnitTimePitch.rate = 0.6` | Q10: "a ~0,6× da velocidade" | y |
| Imagem até 800 px | PNG, lado maior até 800 px | Q3: "reduzida, ex.: até 800 px" | y |
| Item de semear no P0 | Último bloco do P0, só no Debug | Q14: "Um item de menu só no Debug" | y |

**Open questions:** none - all resolved or logged above.

## Answers

- Q1 dividir a fase 2: "2a e 2b (Recomendado) — 2a = card P2 + salvar + palavras clicáveis em P1/P4/J4 + sublinhado 'já no vocabulário'. 2b = J2 completo (lista, busca, filtros, editar, apagar) + O6 + contagens e 'Apagar de vez' no A2. Cada uma com plano e issue próprios, como AD-011." - AD-057; Out of scope
- Q2 falso cognato: "Manter do modelo — Pede o alerta ao modelo como o PRD diz, confiando no selo 'gerado no dispositivo'." - criteria 14, 16; Out of scope
- Q3 imagem: "Guardar recorte ao salvar (Recomendado) — Só ao clicar Salvar numa palavra do P4, o app guarda a imagem da captura (reduzida, ex.: até 800 px) junto da ocorrência, dentro do banco do Verbula. Sem salvar, nada fica, como hoje. Apagar a palavra/ocorrência apaga a imagem." - criteria 33, 34, 35; door 3; AD-060; a parte "Apagar… apaga a imagem" vai para a 2b (Out of scope)
- Q4 tradução da palavra: "Os dois — Mostra a tradução isolada e, abaixo, o sentido na frase vindo do modelo." - criteria 6, 12; AD-058
- Q5 layout das duas traduções: "Isolada + linha 'nesta frase' (Recomendado) — 1ª linha: tradução isolada do sistema, sem marca. 2ª linha, menor e cinza: "nesta frase: <sentido do modelo>" com o selo 'gerado no dispositivo'; some sem o modelo. Atualizo p2-a e p2-salva e registro como AD." - criteria 6, 12, 41; AD-058
- Q6 expressões: "Detectar phrasal verbs — Além de arrastar, o app junta verbo + partícula que o NLTagger marca (ex.: "give up") num clique só. A fase 0 mostrou que funciona só em inglês e não pega "figure it out"." - criteria 29, 31; Assumptions
- Q7 agrupar: "Um card por lema (Recomendado) — Como o PRD: "run" verbo e "run" substantivo caem no mesmo card; a classe mostrada é a da primeira vez que foi salva. Idiomas sem lema (japonês) agrupam pela forma exata, sem diferenciar maiúsculas." - criteria 21, 23, 24; door 2
- Q8 must never: "Palavra no idioma errado — Uma palavra é salva no idioma de estudo errado (o par ativo mudou, ou a palavra era do idioma nativo).,Perder vocabulário — Palavras ou contextos somem ao atualizar o app (schema novo), ao salvar de novo a mesma palavra ou ao arquivar o idioma.,Imagem fora do lugar — A imagem de uma captura fica no disco ou no banco sem o usuário ter salvo uma palavra dela, ou continua lá depois de apagada.,Conteúdo gerado sem selo — Algo escrito pelo modelo do dispositivo aparece sem o selo 'gerado no dispositivo' (inclui o sentido 'nesta frase' e o falso cognato)." - Must never; criteria 3, 4, 16, 19–27, 33–35
- Q9 clique no phrasal: "Abre o phrasal (Recomendado) — Verbo e partícula ficam sublinhados juntos; clicar em qualquer um abre "give up". Para ver só "give", o card tem a linha "Ver só 'give'". Arrastar continua servindo para outras expressões." - criteria 29, 30, 31; AD-059
- Q10 voz lenta: "Esticar o áudio (Recomendado) — Gera a fala e toca com AVAudioUnitTimePitch a ~0,6× da velocidade, mesmo tom. 'Lento' dura pelo menos 1,5× o 'Ouvir'." - criterion 7; AD-061
- Q11 palavra já salva: "O que foi salvo (Recomendado) — Tradução, definição e explicação vêm do vocabulário (sem gerar de novo); só o 'nesta frase' é gerado para a frase atual. Se essa mesma frase já é um contexto salvo, o botão vira "Salva · este contexto já está guardado" desabilitado." - criteria 20, 22; AD-062
- Q12 salvar cedo: "Salva e completa depois (Recomendado) — Salva na hora; a explicação entra na palavra quando terminar, mesmo se o card fechar. Se a geração falhar, a palavra fica sem explicação." - criterion 17
- Q13 contexto: "Só a frase, traduzida à parte (Recomendado) — Guarda a frase que contém a palavra e traduz essa frase sozinha pelo sistema ao salvar (como no J2: uma frase e a tradução dela). Uma tradução a mais por salvamento, ~0,2 s." - criteria 8, 9
- Q15 J4: "Igual ao P1 (Recomendado) — Mesmo pontilhado e mesmo sublinhado roxo de palavra salva do P1, só no bloco do idioma de estudo. Atualizo o frame j4-digitado e registro como AD." - criteria 36, 41; AD-064
- Q16 data no J4: "Data da tradução (Recomendado) — O contexto mostra quando você leu aquela frase (a data do registro no histórico), igual a salvar na hora." - criterion 36
- Q17 salvar que falha: "Não finge salvar (Recomendado) — Grava antes de mudar o card. Se falhar, o botão volta a 'Salvar' e aparece a linha "Não foi possível salvar. Tente de novo." Com o banco só na memória, 'Salvar' fica desabilitado com "O vocabulário não está sendo salvo neste Mac." Desenho o estado no canvas." - criteria 41, 43, 44; AD-065
- Q18 explicação ausente: "Gera e grava (Recomendado) — Se a palavra salva não tem explicação, o card gera de novo em streaming e grava quando termina. Palavras com explicação continuam sem gerar de novo." - criterion 20; AD-062
- Q14 dados de exemplo: "Só no build Dev — Um item de menu só no Debug semeia as palavras dos frames no banco 'Verbula Dev'." - criteria 38, 39

## Differences from the source

| Source shows | Product shows | Confirmed |
| --- | --- | --- |
| `p2-a`/`p2-salva`: uma linha "acúmulo de pendências · nesta frase" | Tradução isolada sem marca e, abaixo, "nesta frase: <sentido>" menor e cinza com o selo; a linha some sem o modelo | y - AD-058 |
| Nenhum frame desenha o card de um phrasal | Linha "Ver só “<verbo>”" no card do phrasal | y - AD-059 |
| `p2-salva`: só "Salva · adicionar este contexto" | Também "Salva · este contexto já está guardado", desabilitado, quando a frase já é um contexto | y - AD-062 |
| `p2-a`: rodapé "Exemplo ilustrativo de saída do modelo" | Sem essa linha (é nota do canvas sobre os dados de exemplo) | y - AD-058 |
| `j4-digitado`: texto puro no detalhe | Palavras clicáveis com o visual do P1 no bloco do idioma de estudo | y - AD-064 |
| `p4-a`: na imagem, sublinhado só nas palavras de conteúdo (sem "the", "but", "when", "are") | Todas as palavras do idioma de estudo sublinhadas na imagem, como no P1 | y - AD-097 |
| `p4-a`: no texto reconhecido, pontilhado só na palavra aberta | Todas as palavras do idioma de estudo pontilhadas, como no P1 (criterion 1) | y - AD-097 |
| Nenhum frame desenha salvar que falha | "Salvar" desabilitado com "O vocabulário não está sendo salvo neste Mac."; depois de uma falha, "Não foi possível salvar. Tente de novo." | y - AD-065 |

## Sources

- `PRD.md`, F4, F5.1–F5.3, telas P2, P1, P4, J4, Fases de entrega - binding
- `docs/phase-0-api-limits.md` - limites medidos de NLTagger, DCS, voz e Foundation Models
- Canvas `.doan/canvases/2-panels.html`, frames `p2-a`, `p2-salva`, `p1-b`, `p4-a`; `.doan/canvases/3-main-window.html`, frame `j4-digitado` - binding - exportados em 2026-12-18 com `doan render`
- ![p2-a](captures/p2-a.png) - binding - card da palavra, seções em sequência com streaming
- ![p2-salva](captures/p2-salva.png) - binding - card de palavra já salva
- ![p1-b](captures/p1-b.png) - binding - palavras clicáveis, sublinhado de vocabulário e legenda no P1
- ![p4-a](captures/p4-a.png) - binding - palavras clicáveis na imagem e no texto do P4
- ![j4-digitado](captures/j4-digitado.png) - binding - detalhe do histórico
