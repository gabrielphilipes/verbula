# Phase 3a - Revisão (F6.1–F6.3)

**Approved**: 2026-12-21 - user: "Aprovado, pode abrir a issue e vamos planejar a próxima etapa"
**Issue:** #10
**Settled mid-build:** (1) cards Aprendendo/Reaprendendo só entram na fila de hoje e nos contadores quando faltam até 20 min para vencer, e o dia fica concluído quando não sobra revisão, palavra nova nem card vencendo nos próximos 20 min - criteria 6, 14 - user: "Como o Anki (Recomendado)" (AD-124); (2) "< 1 min" vale até 60 s inclusive, porque o "Errei" de uma palavra nova dá 60 s e o `j1-b-verso` mostra "< 1 min" - criterion 12 - canvas vence (AD-125); (3) no O5 a permissão do lembrete é pedida ao concluir o onboarding, não ao ligar o interruptor - criterion 35 - user: "Concordo com a permissão no O5, pode registrar" (AD-126)
**Review:** 2026-12-21 - fresh sub-agent - critical: 0, high: 1, medium: 3, low: 6 - (H1) sessão abandonada sobrevivia ao fechar a janela e à meia-noite; (M1) intervalo do botão ≠ salvo (fuzz sorteado duas vezes); (M2) teclas do J1 paravam depois de selecionar o texto; (M3) O5 pede a permissão ao concluir, não ao ligar - mantido e aceito pelo autor (AD-126); (L1) fuso horário; (L2) lembrete religava após desligar durante o prompt; (L3) retenção do A4 não valia na sessão aberta; (L4–L6) guarda de posição, teclas com navegação por teclado completa, "Amanhã vencem" com sobras de hoje - mantidos
**Fix pass:** 2026-12-21 - H1, M1 6512ba9; M2 a887de0; L1 76bb507; L3 1043274; L2 8a17a0c - 585 testes passam, build Debug sem avisos
**Break the plan:** round 1 - critical: 0, high: 4 - (H1) o lembrete parava depois de 7 dias sem uso: o reagendamento passa a rodar também na abertura, na meia-noite e ao acordar (criterion 39, Must never); (H2) mudar o horário depois do aviso de hoje dava dois avisos no dia: `reminder.lastScheduledFire` (door 4) e criterion 40 com o exemplo; (H3) reagendamentos sobrepostos podiam deixar o aviso de hoje com 0 cards: o `ReminderScheduler` roda em série num ator e o último pedido vence (criterion 39, Must never); (H4) a situação do J2 ficava velha depois da meia-noite pelo cache do `Vocabulary.words`: o `VocabularyWord` guarda o `ReviewState`, a situação é calculada na hora com o `now` do `ReviewDay` (criterion 22, shared code)

## Problem

Depois da 2b, o autor salva palavras com contexto e as vê no J2, mas não tem como estudá-las. "Revisão" está desabilitada na barra lateral e no P0 (`Verbula/MainWindow/MainWindowView.swift:96`, `Verbula/AppShell/StatusMenu.swift:51`), o ícone da barra de menus não tem contador (`Verbula/AppShell/StatusItemController.swift:5`), o lembrete diário e o contador do A1 e do O5 estão desabilitados (AD-013; `Verbula/Settings/GeneralSettingsView.swift:45`, `Verbula/Onboarding/OnboardingMenuBarView.swift:39`), a aba Revisão (A4) não abre e o J2 e o A2 escondem tudo da revisão (AD-066). As palavras salvas ficam paradas: o ciclo do produto, "traduzir → entender → salvar → revisar", para no terceiro passo, e as métricas "Hábito de revisão" (5 de 7 dias) e "Retenção do vocabulário" (85%) do PRD não têm como existir. A evidência é o código, o PRD (F6.1–F6.3, telas J1, A1, A4, P0; Fases de entrega: fase 3 "Revisar e escrever", pronta quando houver "uma semana de revisões diárias sem perda de dados") e os frames do J1; o PRD não traz números de uso.

Quando a 3a estiver pronta, o autor vê no ícone da barra de menus quantos cards vencem hoje, abre "Revisar" (P0, ⌘R, barra lateral ou a notificação diária), revisa em modo foco vendo a palavra dentro da frase onde a salvou, revela o verso com Espaço, responde com 1 a 4 vendo o próximo intervalo e termina com um resumo. O FSRS agenda cada card no dispositivo; os limites diários e a retenção ficam no A4; o J2 e o A2 mostram a situação de cada palavra e quantas vencem hoje.

## Must never

| Must never | Mechanism | Criterion |
| --- | --- | --- |
| Perder dados ao atualizar ("Abrir a versão da 3a apaga ou esconde palavras, contextos, imagens ou o histórico salvos nas fases 1 e 2.") | SchemaV4 com migração leve V3 → V4 que só acrescenta `ReviewState`, `ReviewLog` e a relação opcional `WordEntry.review` (door 1); palavra sem `ReviewState` é "Nova", sem preenchimento retroativo (AD-003). Teste: um store V3 em disco com palavras, contextos com imagem e histórico abre na V4 com as mesmas contagens e os mesmos campos | 1, 2 |
| Resposta perdida ou contada duas vezes ("Uma resposta dada some, ou um toque duplo / tecla repetida grava duas respostas para o mesmo card.") | `ReviewSession.answer` (Study) grava `ReviewState` e `ReviewLog` num `save()` só, num `ModelContext` próprio (padrão AD-103), antes de mostrar o próximo card; enquanto grava, e depois, o mesmo card não aceita outra resposta (a sessão avança só no sucesso; teclas repetidas, `isARepeat`, são ignoradas). Testes: duas chamadas de `answer` para o mesmo card na mesma posição gravam 1 log; falha no `save()` não muda nada no disco e o card continua na tela | 14, 15, 16 |
| Agendamento errado ("Um card volta no dia errado, nunca volta ou some da revisão.") | `FSRSScheduler` (Study) portado do py-fsrs 6.3.4 com os 21 parâmetros padrão do FSRS-6 (door 3); testes comparam estabilidade, dificuldade, estado e vencimento com vetores gerados pelo py-fsrs 6.3.4 (fuzz desligado) para as quatro respostas em cada estado; com fuzz ligado, o intervalo fica dentro da faixa do py-fsrs. Todo `WordEntry` do idioma entra na fila: sem `ReviewState` = nova | 6, 7, 8, 9 |
| Notificação indevida ("Uma notificação chega sem eu ter ligado o lembrete, quando não há cards para revisar, mais de uma vez no mesmo dia, ou o macOS pede permissão sem eu ter ligado o interruptor.") | `ReminderPlan` (Study) calcula os avisos: só com `reminder.isOn`, um por dia (identificador `review-reminder-<yyyy-MM-dd>`, door 5), só nos dias com cards previstos > 0, e nunca de novo hoje se o aviso de hoje já passou (`reminder.lastScheduledFire`); `ReminderScheduler` (app) roda em série num ator, remove todos os pendentes do Verbula e agenda de novo, e reagenda na abertura, na meia-noite e ao acordar, então os 7 dias nunca se esgotam. `requestAuthorization` é chamado só pelo gesto de ligar o interruptor (O5 ou A1). Testes do `ReminderPlan` | 35, 37, 39, 40 |
| Contador errado ("O número do ícone, do P0, da barra lateral, do J1 e do A2 diverge, conta palavras de outro idioma ou fica velho depois da meia-noite.") | Uma regra só, `ReviewQueue.dueToday(studyLanguageID:now:)` (Study), usada pelos cinco leitores; recalculada a cada `revision` do `Vocabulary`, a cada resposta e num timer para a meia-noite local (e ao acordar o Mac). Testes da regra com o limite e a virada do dia | 18, 19, 20, 21, 22 |
| (da 1a à 2b) Texto sair do Mac, ler sem o seu gesto, perder histórico, apagar sem confirmar, imagem órfã | Mecanismos anteriores sem mudança; apagar palavra ou idioma leva o `ReviewState` e os `ReviewLog` pela cascata (door 1); `NoNetworkTests` continua valendo | 4, 60 |

## External behavior

| Behavior relied on | Verified by | Evidence |
| --- | --- | --- |
| FSRS-6 (py-fsrs 6.3.4) com os padrões: 21 parâmetros `(0.212, 1.2931, 2.3065, 8.2956, 6.4133, 0.8334, 3.0194, 0.001, 1.8722, 0.1666, 0.796, 1.4835, 0.0614, 0.2629, 1.6483, 0.6014, 1.8729, 0.5425, 0.0912, 0.0658, 0.1542)`, retenção 0,9, passos de aprendizado 1 min e 10 min, reaprendizado 10 min, intervalo máximo 36500 dias, fuzz ligado | sandbox | 2026-12-19, `/tmp/v3a-spike/s.py` com `fsrs==6.3.4` num venv descartável: card novo → Errei 1 min (Learning, S 0,212, D 6,4133), Difícil 5 min 30 s, Bom 10 min, Fácil 8 dias (Review, S 8,2956, D 1,0); no passo 1 do aprendizado → 1 min / 10 min / 2 dias / 4 dias; depois de Bom → 10 min / 8 / 11 / 19 dias; depois → 10 min / 32 / 46 / 77 dias |
| O FSRS lida com revisão antes do vencimento (adiantar) e com revisão no mesmo dia (passos curtos): a fórmula usa o tempo real decorrido | doc | https://github.com/open-spaced-repetition/fsrs4anki/wiki/The-Algorithm (FSRS-6: "same-day review" com w17–w19; recuperabilidade pelo tempo decorrido); os vetores do py-fsrs cobrem os dois casos (criterion 8) |
| Um app sem sandbox assinado ad-hoc (o build Dev usa `CODE_SIGN_IDENTITY = -`, `Config/Verbula.xcconfig:15`) acessa o `UNUserNotificationCenter` | sandbox | 2026-12-19, `/tmp/v3a-spike/notif/Spike.app` (bundle `…spike3a`, `LSUIElement`, `codesign -s -`): `getNotificationSettings` → `authorizationStatus 0` (notDetermined), `getPendingNotificationRequests` → 0, sem erro nem crash. O pedido de permissão não foi disparado no spike (abriria o alerta do sistema) |
| `requestAuthorization(options:)` mostra o alerta do sistema só na primeira vez; depois devolve a decisão gravada sem alerta; com a permissão negada, só os Ajustes do Sistema reativam | doc | https://developer.apple.com/documentation/usernotifications/unusernotificationcenter/requestauthorization(options:completionhandler:) ("The first time your app makes this authorization request, the system prompts the user…"; "Subsequent requests don't prompt the user") |
| Um `UNCalendarNotificationTrigger` sem repetição é entregue pelo sistema mesmo com o app fechado; o limite é 64 pedidos pendentes por app; com o app na frente o aviso só aparece se o delegate devolver `.banner` em `willPresent` | doc | https://developer.apple.com/documentation/usernotifications/uncalendarnotificationtrigger ; https://developer.apple.com/documentation/usernotifications/unusernotificationcenter/add(_:withcompletionhandler:) ; https://developer.apple.com/documentation/usernotifications/unusernotificationcenterdelegate/usernotificationcenter(_:willpresent:withcompletionhandler:) . A entrega real é usada no build (criterion 41) |
| Migração leve do SwiftData que acrescenta entidades e uma relação opcional a uma entidade existente | test | `VerbulaKit/Tests/VerbulaKitTests/SchemaV3MigrationTests.swift` (V2 → V3 acrescentou `WordEntry`, `Occurrence` e `StudyLanguage.words`); a 3a acrescenta o teste V3 → V4 (criterion 1) |

## Shape

Reaproveita o vocabulário da 2b (`Vocabulary` e suas leituras com `revision`, `VocabularyWord`, `OriginLabel`, `DictionaryPronunciation`, `SpeechController` com "Lento", `GeneratedBadge`), o padrão de escrita num `ModelContext` próprio (AD-103), a seleção de seção da janela principal (`MainWindowNavigation`, AD-096), o `StatusItemController`/`StatusMenu` do P0, o A1 e o O5 da 1c e o item de semear da 2a. As regras que mudam um resultado ficam no `VerbulaKit` e rodam com `swift test` (AD-002): o agendamento (`FSRSScheduler`), a fila e as contagens "para hoje" com os limites (`ReviewQueue`), a sessão e o resumo (`ReviewSession`), a situação de cada palavra no J2 (`ReviewStatus`), o filtro "Vencem hoje" (`VocabularyList`), a escolha do contexto da frente (`ReviewFront`) os avisos a agendar (`ReminderPlan`) e as séries da J5 (`StudyStats`), todos em Study.

Depende da 2b construída (SchemaV3, `Vocabulary`, J2, A2, A1, O5). Nada traduz na hora: o verso mostra `Occurrence.sentenceTranslation`, já gravada, então a 3a não usa `TranslationSession`.

1. "Revisar" do P0, ⌘R, ⌘1, "Revisão" da barra lateral ou clique na notificação -> `MainWindowController` (exists) abre a janela na seção Revisão -> `ReviewView` (new, app `Verbula/MainWindow/`) para o `StudyLanguage` ativo
2. `ReviewView` pede a `ReviewQueue` (new, Study) os cards para hoje do idioma ativo: lê os `WordEntry` e os `ReviewState` pelo `Vocabulary` (exists) e os limites e a retenção de `ReviewSettings` (new, Study, `UserDefaults`, door 4); mostra o início
3. "Começar em foco" -> `ReviewSession` (new, Study) guarda a fila fixa da sessão; a frente vem de `ReviewFront` (new, Study); Espaço revela o verso (pronúncia por `DictionaryPronunciation`, exists); 1–4 -> `FSRSScheduler` (new, Study, door 3) calcula o próximo estado e `Vocabulary.answer` (new método) grava `ReviewState` + `ReviewLog` (door 1, door 2) num `save()` só e sobe `revision`
4. fim da fila -> `ReviewSession` (new) monta o resumo; "Revisar os <n> que errei" e "Adiantar a revisão de amanhã" abrem nova sessão com outra fila de `ReviewQueue`
5. a cada `revision`, meia-noite local e ao acordar o Mac -> `ReviewQueue.dueToday` alimenta o ícone (`StatusItemController`, exists), "Revisar (n)" (`StatusMenu`, exists), a barra lateral (`MainSidebar`, exists), o A2 (`LanguagesSettingsView`, exists) e o J2 (`ReviewStatus` new, Study, e `VocabularyList`, exists)
6. lembrete ligado (O5 ou A1) -> `ReminderScheduler` (new, app `Verbula/AppShell/`, um ator que roda os pedidos em série) pede a permissão; na abertura do app, na meia-noite, ao acordar e a cada mudança da fila, do horário ou do interruptor, `ReminderPlan` (new, Study) diz quais dias dos próximos 7 têm cards e o `ReminderScheduler` substitui os pedidos pendentes no `UNUserNotificationCenter` (door 5)
7. "Estatísticas" na barra lateral -> `StatsView` (new, app `Verbula/MainWindow/`, Swift Charts) pede a `StudyStats` (new, Study) as três séries do idioma e do período escolhidos, lidas de `WordEntry.createdAt` e `ReviewLog`
8. out: `ReviewState`/`ReviewLog` no store; avisos pendentes no sistema; os leitores do passo 5 na próxima renderização

```mermaid
flowchart LR
    T["P0 Revisar · ⌘R · ⌘1 · barra lateral · notificação"] -->|1| MW["MainWindowController (exists)"]
    MW -->|1| RV["ReviewView (new, app)"]
    RV -->|2| Q["ReviewQueue (new, Study)"]
    Q -->|2| V["Vocabulary (exists) · WordEntry + ReviewState"]
    Q -->|2| RS["ReviewSettings (new, Study) · door 4"]
    RV -->|"3. Começar em foco"| S["ReviewSession (new, Study)"]
    S -->|3| F["ReviewFront (new, Study)"]
    S -->|"3. 1–4"| FS["FSRSScheduler (new, Study) · door 3"]
    S -->|"3. answer"| V
    V -->|"3. um save()"| DB[("SwiftData SchemaV4 · door 1, 2")]
    S -->|4| RV
    V -->|"5. revision · meia-noite"| C["Ícone · P0 · barra lateral · A2 · J2 (exists)"]
    C -->|5| Q
    O["O5 / A1 interruptor"] -->|6| RM["ReminderScheduler (new, app)"]
    RM -->|6| RP["ReminderPlan (new, Study)"]
    RP -->|6| Q
    RM -->|"6. door 5"| UN["UNUserNotificationCenter"]
    SB["Estatísticas (barra lateral)"] -->|7| SV["StatsView (new, app)"]
    SV -->|7| ST["StudyStats (new, Study)"]
    ST -->|7| V
```

**Changes underneath**

| Front | What changes |
| --- | --- |
| domain | "Palavra" passa a ser também "card": todo `WordEntry` é um card; sem `ReviewState` = "Nova". Quem lê `WordEntry` hoje: J2 (`Vocabulary+List`), P1/P4/J4 (`SavedWordMarks`), P2 (`WordCardModel`), O6 - só o J2 e o A2 passam a mostrar a situação (criteria 23–29) |
| stored data | SchemaV4: entidades novas `ReviewState` e `ReviewLog`, relação opcional `WordEntry.review` (cascade) e `WordEntry.reviewLogs` (cascade). Nada a preencher: palavra sem `ReviewState` é nova (door 1). `UserDefaults` ganha as chaves do door 4 |
| readers | J5 (criteria 49–57); ícone da barra de menus (criterion 18), "Revisar (n)" do P0 (19), barra lateral "Revisão <n>" (20), A2 "<n> para hoje" (21), J2 linha, detalhe, chip "Vencem hoje" e menu de filtro (27–33), O5 e A1 lembrete (38–46), A1 contador (18) |
| shared code | `Schema.swift`: SchemaV4 redefine `StudyLanguage`, `WordEntry` e `Occurrence` (as relações apontam para os tipos da V4) e congela a V3; os `typealias` passam para a V4 e o `MigrationPlan` ganha o estágio leve V3 → V4 - callers dos typealias (`grep -rn "WordEntry\|Occurrence\|StudyLanguage" VerbulaKit/Sources Verbula`): `Vocabulary*.swift`, `VocabularyList`, `SavedWordMarks`, `SampleVocabulary`, `StudyLanguages`, `HistoryStore` (container), testes - compilam iguais pelos typealias. `Vocabulary` ganha `answer`, `reviewStates(studyLanguageID:)` e as leituras da fila; `deleteWord` e `deleteStudyLanguage` (2b) apagam por objeto, então a cascata leva `ReviewState` e `ReviewLog` (criterion 4). `VocabularyWord` (2b) ganha uma cópia do `ReviewState` (estado e vencimento), nunca a situação já calculada; a situação sai de `ReviewStatus.of(_:now:)` na hora de mostrar, com o `now` do relógio do dia (`ReviewDay`, criterion 22) - callers: `VocabularyView`, `VocabularyDetailView`, `VocabularyList`. `VocabularyFilters` (2b) ganha `dueToday` e o grupo "Revisão" - callers: `VocabularyFilterBar`. `MainWindowNavigation.Section.review` e `.statistics` passam a ser selecionáveis; `MainWindowController` ganha ⌘1 - caller: `StatusItemController.onReview`. `StatusItemController` passa a mostrar o contador ao lado do "V" (`button.attributedTitle`). `StatusMenu` habilita "Revisar" com "(n)". `GeneralSettingsView` e `OnboardingMenuBarView` habilitam os interruptores - caller do O5: `OnboardingModel` (conclusão grava o lembrete, como faz com o login item). `SettingsTab.review` passa a `isEnabled`. `LanguagesSettingsView` lê "para hoje" de `ReviewQueue`. `SampleVocabulary` (Debug) ganha estados de revisão (criterion 49). `AppShell` cria `ReminderScheduler` e liga o delegate de notificações no início |

```mermaid
erDiagram
    StudyLanguage ||--o{ WordEntry : "owns (cascade)"
    WordEntry ||--|{ Occurrence : "has (cascade)"
    WordEntry ||--o| ReviewState : "review (cascade) · door 1"
    WordEntry ||--o{ ReviewLog : "reviewLogs (cascade) · door 2"
    Occurrence ||--o| ExternalImageFile : "imageData .externalStorage"
    StudyLanguage ||..o{ TranslationRecord : "by language tags, no relation (AD-049)"
```

New: `ReviewState` (um por `WordEntry`, opcional), `ReviewLog` (um por resposta) e as relações `WordEntry.review` e `WordEntry.reviewLogs`. One-way constraints: SchemaV4 congelada depois de lançada; ausência de `ReviewState` = nova (door 1); valores de `rating` e `state` (door 2); parâmetros do FSRS (door 3).

```mermaid
stateDiagram-v2
    [*] --> Nova : palavra salva (sem ReviewState)
    Nova --> Aprendendo : Errei, Difícil, Bom
    Nova --> EmRevisao : Fácil
    Aprendendo --> Aprendendo : Errei, Difícil, Bom antes do último passo
    Aprendendo --> EmRevisao : Bom no último passo, Fácil
    EmRevisao --> EmRevisao : Difícil, Bom, Fácil
    EmRevisao --> Reaprendendo : Errei
    Reaprendendo --> Reaprendendo : Errei, Difícil
    Reaprendendo --> EmRevisao : Bom, Fácil
    Nova --> [*] : palavra ou idioma apagado
    Aprendendo --> [*] : palavra ou idioma apagado
    EmRevisao --> [*] : palavra ou idioma apagado
    Reaprendendo --> [*] : palavra ou idioma apagado
```

A situação que o J2 mostra (`ReviewStatus`) é derivada: "Nova" (sem `ReviewState`), "Vence hoje" (vencimento antes da próxima meia-noite local), "Aprendendo" (Aprendendo ou Reaprendendo, sem vencer hoje), "Em dia" (Em revisão, sem vencer hoje).

O J1: `Inicio --> Sessao` ("Começar em foco", ↩); `Inicio --> EmDia` (0 cards para hoje); `Sessao: Frente --> Verso` (Espaço, "Mostrar resposta"); `Verso --> Frente` (1–4, gravou, há próximo); `Verso --> Verso` (gravação falhou); `Verso --> Fim` (último card); `Sessao --> Inicio` (Esc, "Sair do foco", idioma trocado); `Fim --> Sessao` ("Revisar os <n> que errei"); `Fim --> Inicio | EmDia` ("Concluir"); `EmDia --> Sessao` ("Adiantar a revisão de amanhã"); `EmDia --> J2` ("Ver vocabulário").

## Surface

None - nada consumido fora do app; a notificação é local e não tem ação além de abrir o J1.

## Landing

| One-way door | Literal shape | Alternative rejected |
| --- | --- | --- |
| 1. SchemaV4 e o estado do card | `SchemaV4` (versão 4.0.0) com `ReviewState { wordID: UUID (#Unique), word: WordEntry?, state: Int, step: Int?, stability: Double?, difficulty: Double?, due: Date, lastReview: Date? }` e `WordEntry.review: ReviewState?` com `deleteRule: .cascade`. Sem `ReviewState` = "Nova", vence hoje; o primeiro `answer` cria o `ReviewState`. `.lightweight(fromVersion: SchemaV3.self, toVersion: SchemaV4.self)` | Atributos FSRS direto no `WordEntry`: cada mudança do agendamento mexe na entidade mais lida e junta dois assuntos; criar `ReviewState` para toda palavra na migração: exige estágio custom e não muda o resultado |
| 2. Registro de respostas | `ReviewLog { id: UUID, word: WordEntry?, studyLanguageID: UUID, rating: Int (1 Errei, 2 Difícil, 3 Bom, 4 Fácil), stateBefore: Int (0 Nova, 1 Aprendendo, 2 Em revisão, 3 Reaprendendo), reviewedAt: Date, countsForDay: Date (meia-noite local do dia cujo limite e cuja fila a resposta consome: hoje, ou amanhã ao adiantar), clearedQueue: Bool (esta resposta zerou a fila de `countsForDay`), durationSeconds: Double? }`; `WordEntry.reviewLogs` com cascade. Os valores são os do py-fsrs (`Rating`, `State`) com 0 para Nova | Guardar só o `ReviewState`: o limite de cards novos por dia, "Você revisou em 5 dos últimos 7 dias", a taxa de acerto e a J5 precisam do histórico; sem `countsForDay`, adiantar consumiria o limite de hoje (Q13, AD-118); sem `clearedQueue`, "dia com revisão concluída" não se reconstrói depois que a fila muda (AD-114); sem ele o otimizador do FSRS nunca poderá rodar |
| 3. Algoritmo | `FSRSScheduler` em Swift, porta do py-fsrs 6.3.4 (FSRS-6) com os 21 parâmetros padrão fixos, passos de aprendizado `[60 s, 600 s]`, reaprendizado `[600 s]`, intervalo máximo 36500 dias e fuzz ligado com gerador injetável; a retenção vem do A4 | Pacote externo de FSRS: o PRD só admite dependência sem equivalente no sistema; FSRS-4.5/5: mais antigos, e o py-fsrs atual é a referência dos testes; otimizar parâmetros por usuário: precisa de centenas de respostas (fora do MVP) |
| 4. Ajustes da revisão | `UserDefaults`: `review.newCardsPerDay` (Int, 20), `review.reviewsPerDay` (Int, 200), `review.desiredRetention` (Double, 0.90, 0.70…0.97), `menuBar.showsCounter` (Bool, true), `reminder.isOn` (Bool, false), `reminder.minutes` (Int, minutos desde 0:00, 1140 = 19:00), `reminder.lastScheduledFire` (Date, data e hora do último aviso agendado para o próprio dia). Valem para todos os idiomas de estudo | Por idioma de estudo: o A4 e o A1 desenhados não têm seletor de idioma |
| 5. Avisos | Pedidos `UNNotificationRequest` com identificador `review-reminder-<yyyy-MM-dd>` e `UNCalendarNotificationTrigger` sem repetição, para os próximos 7 dias com cards; o `ReminderScheduler` remove todo pedido com o prefixo `review-reminder-` antes de agendar | Um gatilho diário com repetição: o sistema avisaria também nos dias sem cards, o que o A1 desenha que não acontece ("quando há cards para revisar") |
| 6. Virada do dia | "Hoje" é o dia do calendário local (`Calendar.current`), da meia-noite à meia-noite; um card "vence hoje" quando `due` < próxima meia-noite | Virada às 4h (Anki): Q12 (AD-121) |

- Nada mais nesta mudança é difícil de reverter

## Criteria

### S1: revisar uma sessão do começo ao fim (P1)

O autor abre a Revisão, começa em foco, revela cada card, responde com 1–4 e vê o resumo; cada resposta fica gravada.

**Acceptance Criteria**

1. WHEN o app da 3a abre um store da 2b THEN a migração V3 → V4 SHALL manter todas as palavras, contextos (com imagens), idiomas e o histórico de traduções; um teste com store V3 em disco confere contagens e campos depois de abrir na V4
2. The palavra sem `ReviewState` SHALL contar como "Nova"; nenhuma migração cria `ReviewState` (door 1)
3. WHEN o autor usa "Revisar" no P0, ⌘R (com o menu aberto ou a janela principal na frente), ⌘1 ou "Revisão" na barra lateral THEN o sistema SHALL abrir a janela principal na seção Revisão do idioma ativo e mostrar `.specs/features/phase-3a-review/captures/j1-b-inicio.png`: "Revisão", a data de hoje ("Terça, 17 dez"), "<n> cards para hoje", os três números "revisões", "palavras novas" e "minutos" (Assumptions), os três próximos cards com tradução e situação, "e mais <n>", "Começar em foco" com "↩" e a linha "Espaço revela · 1 a 4 respondem · Esc sai do foco"; "Revisão" fica habilitada na barra lateral e no P0
4. The apagar uma palavra ou um idioma (2b) SHALL apagar também o `ReviewState` e os `ReviewLog` dela; um teste confere que não sobra nenhum
5. WHEN o autor usa "Começar em foco" ou ↩ THEN o sistema SHALL recolher a barra lateral e mostrar `captures/j1-b.png`: "Revisão · <idioma>", "Modo foco", "<i> de <n>", "Sair do foco", a frase do contexto escolhido (criterion 10) com a forma realçada (as duas partes quando separada), "<origem> · <dia mês>" (`OriginLabel`), "Mostrar resposta" com "Espaço" e "Depois de revelar: 1 Errei · 2 Difícil · 3 Bom · 4 Fácil"; uma palavra nova mostra o selo "Palavra nova" (`captures/j1-b-captura.png`)
6. The fila de hoje (`ReviewQueue`) SHALL ser, nesta ordem: os cards Aprendendo e Reaprendendo que vencem em até 20 minutos a partir de agora (vencimento mais cedo primeiro; AD-124, como o Anki), depois os Em revisão que vencem hoje (vencimento mais antigo primeiro) até o limite de revisões do dia, depois as Novas (a palavra mais antiga primeiro, `createdAt`) até o limite de novas do dia (Assumptions)
   - limite de novas 20, 3 já começadas hoje, 40 palavras novas → 17 novas na fila; limite de revisões 200, 198 respondidas hoje, 10 vencidas → 2; Aprendendo/Reaprendendo não contam no limite (Assumptions); vencida há 5 dias conta como "vence hoje"
7. WHEN o autor responde THEN `FSRSScheduler` SHALL calcular o próximo `ReviewState` como o py-fsrs 6.3.4 com os padrões do door 3 e a retenção do A4; testes com vetores do py-fsrs (fuzz desligado) para as quatro respostas a partir de Nova, Aprendendo (passo 0 e 1), Em revisão e Reaprendendo
   - Nova + Errei → Aprendendo, vence em 1 min, S 0,212, D 6,4133; Nova + Fácil → Em revisão, 8 dias, S 8,2956, D 1,0; Em revisão (depois de Bom, Bom) + Bom → 46 dias
8. The FSRS SHALL usar o tempo real decorrido desde a última resposta, também quando o card é respondido antes de vencer (adiantar, revisar os que errei) e no mesmo dia; testes com vetores do py-fsrs para esses dois casos
9. WHERE o fuzz está ligado THE intervalo de Em revisão SHALL cair na faixa do py-fsrs 6.3.4 para aquele intervalo; o gerador é injetável e os testes fixam a semente
10. The frente (`ReviewFront`) SHALL mostrar o contexto mais recente da palavra na primeira revisão e, em cada revisão seguinte, o contexto seguinte do mais novo ao mais antigo, voltando ao primeiro (Q14, AD-122)
    - 3 contextos: revisões 1, 2, 3, 4 → contextos 1, 2, 3, 1; um contexto novo salvo entra na rotação na próxima volta
11. WHEN o autor usa Espaço ou "Mostrar resposta" THEN o sistema SHALL mostrar `captures/j1-b-verso.png`: lema, classe, pronúncia do dicionário (regra do criterion 8 da 2b; some sem ela), "Ouvir" e "Lento", "Significado" com a tradução da palavra (`WordEntry.translation`, Q2, AD-116), "Tradução da frase" com `Occurrence.sentenceTranslation`, e os quatro botões "Errei", "Difícil", "Bom", "Fácil" com o próximo intervalo e a tecla ("< 1 min · 1", "6 min · 2", "1 dia · 3", "4 dias · 4")
12. The intervalo mostrado nos botões SHALL ser o que o `FSRSScheduler` daria àquela resposta agora, formatado: até 1 minuto → "< 1 min" (AD-125); minutos → "<n> min"; horas → "<n> h"; dias → "1 dia"/"<n> dias"; 30 dias ou mais → "<n> mês"/"<n> meses" (1 decimal abaixo de 10, como "1,5 mês"); 365 dias ou mais → "<n> ano(s)" (Assumptions)
    - 330 s → "6 min"; 2 dias → "2 dias"; 46 dias → "1,5 mês"; 400 dias → "1,1 ano"
13. WHEN o autor usa 1, 2, 3, 4 ou um dos botões com o verso à mostra THEN o sistema SHALL gravar a resposta e mostrar o próximo card na frente; com a frente à mostra, 1–4 não fazem nada
14. The `Vocabulary.answer` SHALL gravar o `ReviewState` novo e um `ReviewLog` (rating, estado anterior, data, `countsForDay`, `clearedQueue` = a fila daquele dia ficou com 0 depois desta resposta, duração desde que o card apareceu) num `save()` só, num `ModelContext` próprio (AD-103), antes de a tela avançar
15. IF chegam duas respostas para o mesmo card da mesma posição da sessão (clique duplo, tecla repetida, tecla durante a gravação) THEN o sistema SHALL gravar só a primeira; um teste confere 1 `ReviewLog`
16. IF o `save()` da resposta falha THEN nada SHALL mudar no disco; o verso fica na tela com a linha "Não foi possível salvar a resposta. Tente de novo." e os botões continuam ativos (padrão AD-065, Assumptions)
17. WHEN o último card da fila é respondido THEN o sistema SHALL mostrar `captures/j1-b-fim.png`: "Sessão concluída", "<n> de <n>", "<n> cards revisados", a contagem de cada resposta, "<p>% de acerto · <m> min · Amanhã vencem <k> cards", "Revisar os <e> que errei" (só com e > 0) e "Concluir" com "↩"; acerto = respostas diferentes de "Errei" / total, arredondado (Q5, AD-113: "Difícil" conta como acerto); min = duração da sessão arredondada, mínimo 1; amanhã = `ReviewQueue` para amanhã com os limites

### S2: contadores

**Acceptance Criteria**

18. WHILE "Mostrar o contador no ícone" está ligado no A1 (padrão: ligado) e o idioma ativo tem cards para hoje THE ícone SHALL mostrar o número ao lado do "V", como em `captures/p0-a.png`; com 0, ou com o interruptor desligado, só o "V"; o interruptor do A1 passa a funcionar
19. The item "Revisar" do P0 SHALL ficar habilitado e mostrar "Revisar (<n>)" com n > 0 e "Revisar" com 0, como em `captures/p0-a.png`, com ⌘R
20. The linha "Revisão" da barra lateral SHALL mostrar o mesmo número como contador (some com 0), como "Revisão 12" em `captures/j1-b-inicio.png`
21. The A2 SHALL mostrar "<n> palavras · <k> para hoje" com k de `ReviewQueue` daquele idioma, como em `captures/a2-a.png`
22. The ícone, o P0, a barra lateral, o J1, o A2 e a situação do J2 (criteria 23–26) SHALL usar a mesma regra (`ReviewQueue.dueToday` e `ReviewStatus.of`, com o `now` de um relógio do dia só, `ReviewDay`) e mudar juntos: depois de cada resposta, de salvar ou apagar uma palavra, de mudar os limites no A4, de trocar o idioma ativo, na meia-noite local e ao acordar o Mac; um teste da regra cobre a virada do dia
    - 23:59 com 0 para hoje e 5 vencendo amanhã → 00:00 mostra 5 no ícone, e o J2 aberto passa essas 5 de "Em dia" para "Vence hoje" e as mostra no chip "Vencem hoje", sem nova gravação

### S3: estados no vocabulário

**Acceptance Criteria**

23. The linha do J2 SHALL mostrar a situação da palavra ("Nova", "Vence hoje", "Aprendendo", "Em dia") com a bolinha colorida do frame, como em `captures/j2-b.png` (regra da situação em Shape)
24. The detalhe do J2 SHALL mostrar "<situação> · próxima em <intervalo>" (`captures/j2-b.png`: "Aprendendo · próxima em 2 dias"), com o intervalo do criterion 12 até o vencimento; "Nova" e "Vence hoje" sem "· próxima em…" (Assumptions)
25. The chip "Vencem hoje" SHALL ficar habilitado e filtrar as palavras cuja situação é "Vence hoje"; combina com os outros filtros pela regra da 2b (E entre grupos)
26. The menu de filtro do J2 SHALL ganhar o grupo "Revisão" com "Nova", "Vence hoje", "Aprendendo" e "Em dia" (OU dentro do grupo); "Vencem hoje" e o item "Vence hoje" são o mesmo estado (2b Q2: "situação só na fase 3")
27. WHEN o autor responde um card com o J2 aberto em outra janela/sessão THEN a situação e o "próxima em" SHALL se atualizar sem reabrir
28. The texto da edição "Remove a palavra, os contextos e a fila de revisão dela, com confirmação." (2b) SHALL continuar verdadeiro (criterion 4)
29. The J2 SHALL continuar como na 2b em todo o resto; os testes da 2b continuam passando

### S4: A4 Revisão

**Acceptance Criteria**

30. WHEN o autor usa a aba "Revisão" dos Ajustes THEN o sistema SHALL mostrar `captures/a4-a.png`: "Limites diários" com "Cards novos por dia" (20) e "Revisões por dia" (200), "Agendamento (FSRS)" com "Retenção desejada", "Chance de lembrar cada card no dia em que ele volta", o controle de 70% a 97% com o valor (90%) e a nota "Retenção mais alta traz os cards de volta mais cedo e aumenta as revisões do dia."; a aba fica habilitada
31. The campos de limite SHALL aceitar inteiros de 0 a 9999 (Assumptions); 0 em novas = nenhuma nova entra na fila; um valor fora da faixa volta ao último válido ao sair do campo
32. The retenção SHALL andar de 1 em 1 ponto entre 70% e 97% e valer para as próximas respostas; cards já agendados não mudam (door 3)
33. WHEN um limite muda THEN as contagens do S2 e a fila do J1 (início) SHALL refletir o novo limite na hora; uma sessão em andamento mantém a fila com que começou

### S5: lembrete diário

**Acceptance Criteria**

34. The interruptores "Lembrete diário" (A1) e "Lembrete diário de revisão" (O5) e o campo "Horário" (A1, padrão 19:00) SHALL ficar habilitados, como em `captures/a1-a.png` e no `o5-a`
35. WHEN o autor liga o lembrete (O5 ou A1) THEN o sistema SHALL pedir a permissão de notificações nesse momento; só esse gesto pede a permissão (PRD, O5)
36. IF a permissão é negada (agora ou antes) THEN o interruptor SHALL voltar a desligado e o A1 SHALL mostrar a linha "As notificações do Verbula estão desligadas nos Ajustes do Sistema." com o botão "Abrir Ajustes do Sistema", que abre o painel de notificações dos Ajustes do Sistema, como as permissões do A5 (Q10, AD-120)
37. WHILE o lembrete está ligado e permitido THE `ReminderPlan` SHALL agendar um aviso no horário do A1 em cada um dos próximos 7 dias (hoje incluído, se o horário ainda não passou) em que o idioma ativo terá cards para aquele dia (só o idioma ativo, Q11, AD-112), e nenhum nos outros dias
    - 19:00, hoje 12 para hoje e 18:00 agora → aviso hoje; 20:00 agora → nada hoje; amanhã 0 previstos → nada amanhã
38. The previsão de cada dia SHALL ser `ReviewQueue` para aquele dia sem contar respostas futuras, com os limites; um teste confere 7 dias
39. WHEN o app abre, chega a meia-noite local, o Mac acorda, ou muda a fila (resposta, salvar, apagar, limites), o horário, o idioma ativo ou o interruptor THEN o `ReminderScheduler` SHALL remover os pedidos com prefixo `review-reminder-` e agendar os do `ReminderPlan` de novo; desligar remove todos. Os reagendamentos rodam em série num único ator (`ReminderScheduler`): cada um espera o anterior terminar (remover e adicionar), e um pedido que chega durante outro só roda depois, com a fila daquele momento; o último pedido sempre vence
40. The aviso SHALL ter o título "Hora de revisar" e o texto "<n> cards de <idioma> para hoje." ("1 card" no singular; idioma ativo; Q9, AD-120) e no máximo um por dia: o `ReminderPlan` recebe a data e hora do aviso de hoje que foi agendado por último (`reminder.lastScheduledFire`, door 4) e não agenda hoje se ela já passou, mesmo que o horário mude para mais tarde (identificador por dia, door 5)
    - aviso das 19:00 entregue, às 19:30 o horário vira 21:00 → nada hoje, amanhã às 21:00; às 18:00 o horário vira 21:00 → hoje às 21:00 (o das 19:00 sai)
41. WHEN o autor clica no aviso THEN o sistema SHALL abrir a janela principal na Revisão do idioma ativo (criterion 3); com o Verbula na frente, o aviso aparece como banner
42. The O5 SHALL gravar o lembrete ao concluir o onboarding, como faz com "Abrir ao iniciar a sessão" (1c); "Pular" no O5 deixa o lembrete desligado

### S6: fim de sessão, em dia, foco e casos de borda

**Acceptance Criteria**

43. WHEN o autor usa "Revisar os <e> que errei" THEN o sistema SHALL começar uma sessão com os cards respondidos com "Errei" nessa sessão, na ordem em que foram respondidos, mesmo antes do vencimento; as respostas gravam normalmente (criterion 8) e contam para hoje; os cards errados nunca voltam dentro da mesma sessão (Q3, AD-115)
44. WHILE o idioma ativo não tem cards para hoje e tem palavras THE J1 SHALL mostrar `captures/j1-b-em-dia.png`: "Tudo revisado por hoje", "Amanhã vencem <k> cards. Você revisou em <d> dos últimos 7 dias.", "Ver vocabulário" e "Adiantar a revisão de amanhã"; d = dias do calendário local entre hoje e os 6 anteriores com revisão concluída no idioma (algum `ReviewLog` com `countsForDay` naquele dia e `clearedQueue`, Q6, AD-114); com a fila de amanhã vazia, "Adiantar…" fica desabilitado
45. WHEN o autor usa "Adiantar a revisão de amanhã" THEN o sistema SHALL começar uma sessão com a fila de amanhã (`ReviewQueue` para amanhã, criterion 6), com as palavras novas que entrariam amanhã; cada resposta grava `countsForDay` = amanhã e consome o limite de amanhã, não o de hoje (Q13, AD-118); "Ver vocabulário" abre o J2
    - limite de novas 20, adiantar com 5 novas → amanhã entram até 15 novas; uma resposta de adiantar que zera a fila de amanhã marca amanhã como concluído
46. WHILE o idioma ativo não tem palavras THE J1 SHALL mostrar o título "Nenhuma palavra para revisar ainda", o texto "Salve palavras pelo card da tradução para revisá-las aqui." e "Traduzir…" com o atalho atual do A3, no padrão do `j2-b-vazio` (o botão faz o mesmo que o do J2 vazio; o atalho some quando foi limpo no A3) (Q8, AD-117)
47. WHEN o autor usa Esc, "Sair do foco" ou troca o idioma ativo no meio da sessão THEN o sistema SHALL sair do foco, mostrar a barra lateral e voltar ao início do J1 com as contagens atualizadas; as respostas dadas ficam gravadas (Assumptions)
48. IF o store está na memória (AD-065) THEN "Começar em foco" SHALL ficar desabilitado com a linha "O vocabulário não está sendo salvo neste Mac." (Assumptions); IF uma palavra da sessão é apagada no J2 durante a sessão THEN a sessão SHALL pulá-la

### S7: J5 Estatísticas

**Acceptance Criteria**

49. WHEN o autor usa "Estatísticas" na barra lateral THEN o sistema SHALL mostrar `captures/j5-a.png`: "Estatísticas", "Calculadas só neste Mac", o menu de período ("Últimas 8 semanas"), o menu do idioma de estudo (o ativo, com os outros idiomas da lista), e os três painéis "Palavras salvas por semana", "Dias com revisão concluída" e "Taxa de acerto nas revisões", com o alvo como linha tracejada e o valor atual rotulado; "Estatísticas" fica habilitada na barra lateral (Q4, AD-119)
50. The menu de período SHALL ter "Últimas 4 semanas", "Últimas 8 semanas" (padrão), "Últimas 12 semanas" e "Últimos 6 meses" (26 semanas); a semana começa na segunda-feira, no fuso do sistema, e a semana atual é a última, mesmo incompleta (Q7, AD-119)
51. The "Palavras salvas por semana" (`StudyStats`, Study) SHALL contar os `WordEntry` do idioma com `createdAt` em cada semana, com o rótulo "<n> nesta semana · alvo 15" e a linha do alvo em 15 (PRD, Métricas de sucesso) (Assumptions)
    - palavra salva domingo 23:59 → semana que termina nesse domingo; um contexto novo de uma palavra antiga não conta
52. The "Dias com revisão concluída" SHALL marcar cada dia do período como "revisão concluída" (algum `ReviewLog` do idioma com `countsForDay` naquele dia e `clearedQueue`), "sem revisão" (dia passado sem isso, inclusive os dias sem nada a revisar) ou "a vir" (dias depois de hoje na semana atual), em linhas por semana de S a D, com o rótulo "<c> de <d> dias nesta semana até agora · alvo 5 de 7" (d = dias da semana atual até hoje, inclusive) (Q6, AD-114)
53. The "Taxa de acerto nas revisões" SHALL ser, por semana, as respostas diferentes de "Errei" / todas as respostas do idioma com `reviewedAt` na semana, com o rótulo "<p>% nesta semana · alvo 85% · <regra do AD-113>" e a linha do alvo em 85%; semana sem respostas mostra "—" e fica sem ponto (Q5, Q16, AD-113)
54. WHILE o idioma não tem palavras nem respostas no período THE J5 SHALL mostrar os três painéis com zeros e as linhas do alvo, "—" na taxa de acerto e a linha "Os gráficos se enchem conforme você salva e revisa palavras." no topo (Q16, AD-119)
55. The gráficos SHALL usar Swift Charts e ser legíveis por VoiceOver: cada barra, dia e ponto anuncia data e valor ("Semana de 15 dez, 18 palavras"; "17 dez, revisão concluída"; "Semana de 15 dez, 87%")
56. The J5 SHALL funcionar de 760×388 a tela cheia: os painéis rolam juntos e os gráficos se ajustam à largura; em 1080×720 fica como `captures/j5-a.png`
57. WHEN o autor troca o período ou o idioma no menu da J5 THEN os três painéis SHALL se recalcular na hora; trocar o idioma da J5 não muda o idioma ativo do app (Assumptions)

### S8: dados de exemplo e canvas

**Acceptance Criteria**

58. WHERE o build é Debug THE item "Semear vocabulário de exemplo" SHALL também gravar estados e respostas de revisão para que o J1 abra como `captures/j1-b-inicio.png` (cards para hoje com revisões e novas, e "figure out" Aprendendo com próxima em 2 dias), o J2 mostre as quatro situações e a J5 tenha 8 semanas de dados, passando por `Vocabulary`, pulando o que já existe; o build Release continua sem o item (Q15)
59. WHEN o J1, o A4, a J5, o contador e o lembrete ficam prontos THEN os canvases SHALL ter `data-doan-implements` em `j1-b-inicio`, `j1-b`, `j1-b-verso`, `j1-b-captura`, `j1-b-fim`, `j1-b-em-dia`, `j5-a` e `a4-a`; as notas "não está no código (fase 3)" de `j2-b`, `a1-a`, `a2-a`, `o5-a` e `j5-a` saem; a nota da J5 passa a dizer que só "Errei" conta como erro (AD-113); entram os frames novos dos estados aprovados (J1 vazio, falha ao gravar a resposta, permissão negada no A1, J5 vazia, menu de período da J5) e o que `## Differences from the source` lista; `doan check` passa

### Transversal

60. The app SHALL não fazer nenhuma chamada de rede nova; `NoNetworkTests` passa; o lembrete é local
61. The J1 SHALL ter navegação por teclado e VoiceOver: ↩ começa, Espaço revela, 1–4 respondem, Esc sai do foco; os botões de resposta anunciam a resposta e o intervalo ("Bom, 1 dia"); o "<i> de <n>" é anunciado a cada card
62. The J1 SHALL funcionar de 760×388 (mínimo da janela) a tela cheia; em 1080×720 fica como as capturas; frase e verso quebram linha e rolam

## Out of scope

| Excluded | Why |
| --- | --- |
| A6 Dados (exportar para o Anki e CSV, apagar todos os dados) | Fase 3b (F6.4) |
| J3 Escrever e "Escrever" ⌘3 do P0 | Fase 3c (F7) |
| Desfazer a última resposta | Não desenhado |
| Editar ou apagar a palavra de dentro da sessão | Não desenhado; o J2 faz isso |
| Otimizar os parâmetros do FSRS com o histórico do autor | Door 3; precisa de muitas respostas |
| Contador e lembrete somando todos os idiomas de estudo | Q11: só o idioma ativo (AD-112) |
| Dica ao passar o mouse e visão em tabela na J5 | O frame omite; o VoiceOver lê cada marca (criterion 57) |
| Textos novos no `Localizable.xcstrings` | Fase 4 (AD-045) |

## Assumptions

| Assumption | Chosen default | Rationale | Confirmed? |
| --- | --- | --- | --- |
| Ordem da fila | Aprendendo/Reaprendendo, depois revisões (mais atrasada primeiro), depois novas (mais antiga primeiro) | Padrão do Anki; termina o que está em andamento antes de abrir novas | y |
| Limites e cards em aprendizado | Aprendendo e Reaprendendo não contam no limite de revisões; o limite de novas conta palavras cujo primeiro `ReviewLog` tem `countsForDay` no dia | Padrão do Anki; um card em aprendizado não pode ficar preso | y |
| Adiantar e o limite de revisões | Além das novas (Q13), as revisões adiantadas também consomem o limite de revisões de amanhã | Mesma regra de Q13 para os dois limites; senão amanhã traria mais revisões que o limite | y |
| Formato do intervalo | "< 1 min", "<n> min", "<n> h", "1 dia"/"<n> dias", "<n> mês/meses" com 1 decimal abaixo de 10, "<n> ano(s)" | Os frames mostram "< 1 min", "6 min", "1 dia", "4 dias"; o resto segue o mesmo estilo | y |
| "~<n> minutos" do início | cards × 25 s, arredondado para cima, mínimo 1 | O frame mostra 12 cards ≈ "~5" minutos | y |
| "Próxima em…" para Nova e Vence hoje | Só a situação, sem "· próxima em…" | Não há próxima data a mostrar | y |
| Faixa dos limites | 0 a 9999 | O frame não limita; 0 desliga as novas | y |
| Esc e "Sair do foco" no meio da sessão | Saem do foco e voltam ao início do J1 com as contagens atualizadas; as respostas dadas ficam | O frame diz "Esc sai do foco"; o início já mostra o que falta | y |
| Falha ao gravar a resposta | Verso fica, linha "Não foi possível salvar a resposta. Tente de novo." | Padrão AD-065 | y |
| Store na memória | "Começar em foco" desabilitado com "O vocabulário não está sendo salvo neste Mac." | Padrão AD-065; responder sem gravar perderia a resposta | y |
| "Palavras salvas" na J5 | `WordEntry` criados na semana; contexto novo de palavra antiga não conta | É o que cresce o vocabulário; o PRD mede "palavras salvas por semana" | y |
| Idioma da J5 | O menu da J5 só muda o que a J5 mostra; abre no idioma ativo | A J5 é uma consulta; trocar o idioma do app por ela surpreenderia | y |
**Open questions:** none - as 12 linhas de Assumptions foram confirmadas em 2026-12-21 (user: "De acordo com os padrões propostos")

## Answers

- Q1 must never: "Perder dados ao atualizar — Abrir a versão da 3a apaga ou esconde palavras, contextos, imagens ou o histórico salvos nas fases 1 e 2.,Resposta perdida ou dupla — Uma resposta dada some, ou um toque duplo / tecla repetida grava duas respostas para o mesmo card.,Notificação indevida — Aviso sem o lembrete ligado, sem cards para revisar, mais de um por dia, ou pedido de permissão sem eu ligar o interruptor.,Contador errado — O número do ícone, do P0, da barra lateral, do J1 e do A2 diverge, conta outro idioma ou fica velho depois da meia-noite." - Must never; criteria 1, 2, 14–16, 18–22, 35, 37, 39, 40
- Q2 significado no verso: "Tradução da palavra (Recomendado) — Mostra a tradução salva (ex.: "descobrir, entender"). Sempre existe, é editável no J2 e não depende de IA." - criterion 11; AD-116
- Q3 cards com Errei: "Só pelo botão do fim (Recomendado) — A sessão tem fila fixa; quem errou não volta nela. No fim, "Revisar os <n> que errei" abre uma rodada só com eles, gravando normalmente." - criteria 17, 43; AD-115
- Q4 J5 na 3a: "Entra na 3a — A 3a fica maior: inclui a tela J5 com as três métricas." - criteria 49–57, 59; AD-119
- Q5 acerto: "Tudo menos Errei (Recomendado) — Difícil também é acerto (você lembrou). É o que o FSRS chama de lembrar e o que o J1 mostra; corrijo a nota da J5 no canvas." - criteria 17, 55, 59; AD-113
- Q6 dia com revisão concluída: "Fila do dia zerada (Recomendado) — O dia conta quando os cards para hoje chegaram a 0 depois de ao menos uma resposta. Um dia sem nada a revisar não conta nem quebra a sequência (aparece como "sem revisão")." - criteria 14, 44, 54; door 2; AD-114
- Q7 período da J5: "4, 8, 12 e 26 semanas (Recomendado) — "Últimas 4 semanas", "Últimas 8 semanas" (padrão), "Últimas 12 semanas", "Últimos 6 meses". Semana começa na segunda, como o frame (S T Q Q S S D)." - criterion 50; AD-119
- Q8 J1 vazio: "Padrão do J2 vazio (Recomendado) — "Nenhuma palavra para revisar ainda" / "Salve palavras pelo card da tradução para revisá-las aqui." e o botão "Traduzir…" com o atalho atual, como o j2-b-vazio." - criteria 46, 59; AD-117
- Q9 texto do aviso: "Hora de revisar (Recomendado) — Título "Hora de revisar"; texto "<n> cards de <idioma> para hoje." ("1 card" no singular). Clicar abre a Revisão." - criteria 40, 41; AD-120
- Q10 permissão negada: "Linha + Ajustes (Recomendado) — "As notificações do Verbula estão desligadas nos Ajustes do Sistema." com o botão "Abrir Ajustes do Sistema", como as permissões do A5." - criteria 36, 59; AD-120
- Q11 idiomas: "Só o idioma ativo (Recomendado) — Tudo segue o idioma ativo, como o J1 e o J2. O A2 mostra o "para hoje" de cada idioma." - criteria 18–22, 37; AD-112; Out of scope
- Q12 virada do dia: "Meia-noite (Recomendado) — O dia do calendário do Mac. Simples e igual à data que o J1 mostra ("Terça, 17 dez")." - criterion 22; door 6; AD-121
- Q13 adiantar: "Inclui novas de amanhã — Também traz as palavras novas que entrariam amanhã, consumindo o limite de novas de amanhã." - criterion 45; door 2 (`countsForDay`); AD-118
- Q14 frase da frente: "Alterna os contextos (Recomendado) — 1ª revisão: o contexto mais recente; cada revisão seguinte usa o próximo, voltando ao primeiro. Evita decorar uma frase só." - criterion 10; AD-122
- Q15 dados de exemplo: "Sim, só no build Dev (Recomendado) — Grava estados e respostas de exemplo no store "Verbula Dev", pulando o que já existe. O Release não tem o item." - criterion 58
- Q16 J5 vazia: "Gráficos com zeros + linha (Recomendado) — Os três painéis aparecem com a linha do alvo e valores 0; a taxa de acerto mostra "—" nas semanas sem respostas, e uma linha no topo diz "Os gráficos se enchem conforme você salva e revisa palavras."" - criteria 55, 56, 59; AD-119

## Differences from the source

| Source shows | Product shows | Confirmed |
| --- | --- | --- |
| `j1-b-verso`, `j2-b`: pronúncia em IPA "/ˈfɪɡjər aʊt/" | A pronúncia do dicionário do sistema, na notação dele; nada para phrasal verbs e quando o dicionário não traz | y - AD-071 |
| `j1-b-verso`: "Significado" com uma glosa longa ("Descobrir, entender algo depois de pensar ou investigar.") | A tradução da palavra salva (`WordEntry.translation`) | y - AD-116 |
| `j5`: nota "“bom” e “fácil” contam como acerto" | Tudo menos "Errei" conta como acerto, como o "83%" do `j1-b-fim`; a nota do canvas é corrigida | y - AD-113 |
| `j5-a`: menu "Últimas 8 semanas" sem opções desenhadas | Menu com 4, 8 (padrão), 12 semanas e 6 meses; frame novo com o menu aberto | y - AD-119 |
| `j5`: estado vazio omitido | Painéis com zeros, "—" e a linha "Os gráficos se enchem conforme você salva e revisa palavras."; frame novo | y - AD-119 |
| J1 sem palavras: não desenhado | "Nenhuma palavra para revisar ainda" no padrão do `j2-b-vazio`; frame novo | y - AD-117 |
| `a1-a`: permissão de notificações negada não desenhada | Linha "As notificações do Verbula estão desligadas nos Ajustes do Sistema." com "Abrir Ajustes do Sistema"; frame novo | y - AD-120 |

## Sources

- `PRD.md`, F6.1–F6.3, telas J1, J5, P0, A1, A2, A4, O5; Métricas de sucesso (alvos 15/semana, 5 de 7 dias, 85%); Fases de entrega (fase 3); Modelo de dados (`ReviewState`); Decisões (FSRS) - binding
- `.specs/features/phase-2b-vocabulary/plan.md` - AD-066 e o que passou para a fase 3
- Canvas `.doan/canvases/3-main-window.html`, frames `j1-b-inicio`, `j1-b`, `j1-b-verso`, `j1-b-captura`, `j1-b-fim`, `j1-b-em-dia`, `j2-b`, `j5-a`; `.doan/canvases/4-settings.html`, frames `a1-a`, `a2-a`, `a4-a`; `.doan/canvases/2-panels.html`, frame `p0-a`; `.doan/canvases/1-installation-onboarding.html`, frame `o5-a` - binding - texto lido em 2026-12-19; os PNG saem com `doan render` quando o Doan estiver aberto (blocks)
- ![j1-b-inicio](captures/j1-b-inicio.png) - binding - início da revisão
- ![j1-b](captures/j1-b.png) - binding - frente em foco
- ![j1-b-verso](captures/j1-b-verso.png) - binding - verso revelado com os quatro botões
- ![j1-b-captura](captures/j1-b-captura.png) - binding - palavra nova vinda de captura
- ![j1-b-fim](captures/j1-b-fim.png) - binding - sessão concluída
- ![j1-b-em-dia](captures/j1-b-em-dia.png) - binding - nada para revisar hoje
- ![j2-b](captures/j2-b.png) - binding - situação e "próxima em…" no vocabulário
- ![a1-a](captures/a1-a.png) - binding - contador e lembrete
- ![a2-a](captures/a2-a.png) - binding - "para hoje" por idioma
- ![a4-a](captures/a4-a.png) - binding - limites e retenção
- ![p0-a](captures/p0-a.png) - binding - "Revisar (12)" e contador no ícone
- ![o5-a](captures/o5-a.png) - binding - lembrete no onboarding
- ![j5-a](captures/j5-a.png) - binding - estatísticas (frame `j5-a`, nota do `j5`)
- py-fsrs 6.3.4 (https://github.com/open-spaced-repetition/py-fsrs) - referência dos testes do `FSRSScheduler`; não entra no app
