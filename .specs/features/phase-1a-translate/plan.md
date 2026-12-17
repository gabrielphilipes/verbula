# Phase 1a - Traduzir pela barra de menus

**Approved**: 2026-12-17 - user: "Aprovado, pode atualizar a issue e começar a S1, trabalhando com sub-agents em paralelo, se possível"
**Settled mid-build:** 2026-12-17 - botões do detalhe do Histórico (critério 28) - user: "Como agora temos botões específicos para cada frase, vamos remover os botões “Copiar” e “Ouvir” do cabeçalho. Também vamos inserir labels de feedback nos botões “Copiar” e “Ouvir” de cada bloco, nos que foram recém-implementados. Pensei em usar, por exemplo, a label “Copiar” no botão “Copiar” e, ao clicar, mudar o texto para “Copiado”. No botão “Ouvir”, o texto seria “Ouvir” e, durante a reprodução, mudaria para “Pausar” ou “Parar”."; 2026-12-17 - ajustes depois do teste manual (critérios 15 e 28) - user: "1. Mude o rótulo do botão de “Ouvir” para “Ouvir tradução”. 2. Na janela de histórico, vamos adicionar os botões de copiar e ouvir a cada bloco original e à respectiva tradução. 3. Descobri um bug na janela de histórico: ao tocar no texto original ou na tradução, a formatação se perde. Precisamos manter a formatação original 4. Ainda na janela de histórico, ao tocar em uma área vazia da segunda coluna, onde é exibida a lista do histórico, a terceira coluna, onde aparecem os detalhes, se fecha. Gostaria que ela permanecesse aberta."; 2026-12-17 - histórico ao trocar o texto digitando (review, finding 1): vale o criterion 21 como está - user: "Manter como está — Só grava ao fechar, copiar, colar por cima ou sair; trocar digitando perde a anterior."; 2026-12-17 - par da 1a (AD-010, substitui AD-006) - user: "Sou nativo Brasileiro (português) estudando Inglês. O Mac está em Inglês, como forma de forçar o aprendizado. Durante o desenvolvimento, trataremos assim: inglês, português, inglês para português."
**Review:** sent at 060736b
**Fix pass:** done - finding 1 resolvido pelo usuário (critério 21 mantido, ver Settled mid-build); findings 2-21 corrigidos: J4 (botões com texto, lista branca sem separadores, linhas de 43 pt, selo EN na cor da marca, sem botão da barra lateral, quebra de linha do detalhe, janela 1000x640, atalho ⌃⌥C no vazio, texto em 2 linhas, botão regular) e P1/P0 (cores de rótulo, entrelinha 1,6, ícones ⇄ e copiar do canvas, pino em contorno, posição do esqueleto e do aviso de modelo, "Sair do Verbula" sem ícone); captura `p1-falha.png` re-exportada; notas da revisão não corrigidas
**Break the plan:** round 1 - critical: 2, high: 1 - (1) store no contêiner do sandbox seria abandonado quando a 1b tirar o sandbox: door 5 (sem App Sandbox desde a 1a, URL explícita do store) e door 6 (build Debug com bundle e store próprios), criterion 31 ampliado; (2) guardar a `TranslationSession` fora do `.translationTask` derruba o app ao reabrir o P1: Shape 3 reescrito (a sessão nunca sai do closure, cada pedido reexecuta o `.translationTask` na view visível), Must never "Tradução perdida/app cair", criteria 37-38, linha de External behavior; (3) traduções concluídas perdidas com o painel fixado ou ao sair: criteria 21 e 39, Must never "Losing the history" ampliado

## Problem

O autor traduz o que lê no Mac com um tradutor externo, que manda o texto para fora do Mac e não guarda nada do que foi traduzido. O Verbula ainda não tem app: o repositório só tem o PRD, os canvases e a sonda da fase 0. Cada dia sem app é um dia de traduções perdidas, que mais tarde seriam a matéria-prima do estudo (fase 2). O PRD define a fase 1 como "o autor usa o app no lugar do tradutor atual por uma semana" (`PRD.md`, Fases de entrega). A fase 0 mediu que a tradução no dispositivo responde em 170-250 ms por parágrafo dentro de um app, inclusive com a janela fechada e a partir de um painel flutuante (`spikes/phase-0/results/translation-host.md`, execução `--auto` de 2026-12-17).

Quando a 1a estiver pronta, o autor aperta ⌃⌥T em qualquer app, digita ou cola o texto, vê a tradução no painel P1, copia com ⌘↩ e volta ao que fazia. Cada tradução fica no Histórico (J4), onde pode ser buscada depois.

## Must never

| Must never | Mechanism | Criterion |
| --- | --- | --- |
| Texto sair do Mac ("Text leaving the Mac") | Nenhum alvo importa `Network` nem usa `URLSession`/`NWConnection`; um teste em `VerbulaKit` varre o código-fonte do app e do pacote e falha se aparecer um desses símbolos | 30 |
| Perder o histórico ("Losing the history") | `SchemaV1` como `VersionedSchema` e `VerbulaMigrationPlan` desde o primeiro commit (door 2, AD-003); store em URL explícita fora de qualquer contêiner de sandbox (door 5), que a 1b não muda; build Debug com store próprio (door 6); teste grava no V1, reabre o store pelo plano na mesma URL e lê os registros; tradução concluída gravada antes de ser substituída e ao sair do app | 21, 31, 39 |
| O app cair ao traduzir de novo ("Tradução perdida/app cair") | A `TranslationSession` nunca é guardada fora do closure do `.translationTask`; cada pedido reexecuta o `.translationTask` da view visível do P1 (nova `Configuration` ou `invalidate()`); um teste em `VerbulaKitTests` falha se um tipo do pacote tiver propriedade armazenada do tipo `TranslationSession` | 37, 38 |
| Tradução atrasada substituir a do texto atual ("Stale translation") | `TranslationController` numera cada pedido e descarta qualquer resposta cujo número não é o do último pedido; teste com provedor falso que responde fora de ordem | 6 |
| Painel roubar o foco ("Panel stealing focus") | P1 é um `NSPanel` com `.nonactivatingPanel`: o app anterior continua ativo enquanto o painel recebe o teclado; ⌘↩ só escreve no `NSPasteboard`, nunca envia eventos de colar | 12, 13 |

## External behavior

| Behavior relied on | Verified by | Evidence |
| --- | --- | --- |
| A `TranslationSession` só pode ser usada dentro do closure do `.translationTask` enquanto a view está visível; usá-la depois que a view sumiu é erro fatal | doc | Mensagem do próprio framework (dyld shared cache, macOS 27.2.1): "Attempted to use TranslationSession after the view it was attached to has disappeared, which is not supported. Instead of storing a TranslationSession instance outside of the .translationTask closure, trigger a .translationTask to run again on a visible view…"; fechar e reabrir o P1 não foi rodado: criterion 38 verifica no app |
| `.translationTask()` entrega uma sessão que traduz dentro de uma view hospedada em `NSPanel` (`NSHostingView`), com nenhuma janela SwiftUI aberta, a cada `invalidate()` da configuração | sandbox | 2026-12-17, `spikes/phase-0` `TranslationHost --auto`: "(c) host oculto en→pt-BR (janela aberta: false …): ok 170 ms" |
| Tradução de um parágrafo leva ~0,2 s depois da primeira chamada no processo | sandbox | 2026-12-17, mesma execução: (b1) 245 ms, (a) 178 ms, (d) painel visível 186 ms |
| `LanguageAvailability().status(from:to:)` distingue `installed`, `supported` (precisa baixar) e `unsupported` | sandbox | 2026-12-17, `spikes/phase-0/results/translation.md` e plano da fase 0 ("en → pt-BR: `supported` (modelos não instalados)") |
| `TranslationSession.prepareTranslation()` mostra o pedido de download do sistema e baixa os modelos do par | doc | https://developer.apple.com/documentation/translation/translationsession/preparetranslation() - não visto em execução (fase 0, "Muda no PRD" 11); a criterion 17 o verifica no app empacotado |
| `RegisterEventHotKey` registra ⌃⌥T sem permissão de Acessibilidade e o handler roda com o app em segundo plano | sandbox | 2026-12-17, `TranslationHost`: "RegisterEventHotKey ⌃⌥T: OSStatus 0" e "atalho ⌃⌥T disparado - janela aberta: false" |
| `NLLanguageRecognizer` restrito ao par acerta 18-20 de 20 frases; frases curtas com termos em inglês erram | sandbox | 2026-12-17, `spikes/phase-0/results/language-detection.md` |
| `AVSpeechSynthesizer` fala com as vozes instaladas por idioma (pt-BR: 9, en: 41) | sandbox | 2026-12-17, `spikes/phase-0/results/lexicon.md` |

## Shape

Reaproveita da sonda só o que `docs/phase-0-api-limits.md` manda copiar: a detecção restrita ao par, o mapeamento de idioma para `NLLanguage` e o `HotKey` da Carbon; o resto é escrito de novo. As regras que mudam um resultado (direção, debounce, descarte de resposta velha, gravação e deduplicação do histórico, busca, agrupamento por dia, contagem, status do par) ficam no pacote `VerbulaKit`, que roda com `swift test`; o alvo do app só liga as views do SwiftUI e do AppKit a essas regras (door 1).

1. ⌃⌥T ou item "Traduzir…" do P0 -> `AppShell` (door 1) - registra o atalho, mostra o P1 centralizado na tela em uso, guarda a origem `typed`
2. texto digitado -> `TranslationController` (new) em `Translate` - espera 500 ms sem digitação (texto colado: na hora), detecta a direção pelo `DirectionDetector` (new) em `Translate` restrito ao par, numera o pedido
3. `TranslationController` -> `TranslationProvider` (new) em `Translate` - protocolo `translate(_ request) async throws -> String`; a implementação `AppleTranslationProvider` não guarda sessão: põe o pedido numa fila e muda a `Configuration` (nova direção) ou chama `invalidate()`; o `.translationTask` da view do P1 roda de novo, traduz os pedidos pendentes com a sessão do closure e devolve as respostas; se o P1 fechar antes, os pedidos pendentes são cancelados
4. `LanguageCapabilities` (new) em `Capabilities` - status da tradução do par (instalado, baixável, sem suporte) e se há voz para cada idioma; a view do P1 decide por ele entre resultado, "Baixar" e esconder "Ouvir"
5. resposta -> `TranslationController` - descarta se não é o último pedido; publica o resultado para o P1
6. fechar o P1, copiar, colar por cima de uma tradução concluída ou sair do app -> `HistoryStore` (new) em `Translate` - grava um `TranslationRecord` (door 2) se o texto não é igual ao último registro, no store da URL explícita (door 5)
7. P0 "Histórico" -> `MainWindow` (new) - J4 lê `HistoryStore`: busca, agrupamento por dia, contagem, detalhe

```mermaid
flowchart LR
    K["1. ⌃⌥T / P0<br/>AppShell (door 1)"] --> P["P1 panel"]
    P -- "2. texto" --> C["TranslationController (new)"]
    C -- "2. direção" --> D["DirectionDetector (new)"]
    C -- "3. traduzir" --> T["TranslationProvider (new)"]
    L["4. LanguageCapabilities (new)"] --> P
    T -- "5. resposta, descarta a velha" --> C --> P
    P -- "6. fechar / copiar" --> H["HistoryStore (new)"]
    H --> S[("TranslationRecord (door 2)")]
    M["7. MainWindow (new)"] --> H
```

**Changes underneath**

| Front | What changes |
| --- | --- |
| domain | nada - nenhum termo existente muda; "origem" de uma tradução passa a ter os valores `typed`, `selection` (e `capture`, reservado para a 1b) |
| stored data | nada a migrar - primeiro schema do app |
| readers | J4 é o único leitor do histórico na 1a |
| shared code | none - nothing existing changes (a sonda `spikes/phase-0` não é importada; o código copiado é reescrito dentro de `VerbulaKit`) |

```mermaid
erDiagram
    TranslationRecord
```

New: `TranslationRecord` (texto de origem, tradução, idioma de origem, idioma de destino, origem, nome do app de origem opcional, data). One-way constraints: schema versionado desde o V1 (door 2).

```mermaid
stateDiagram-v2
    [*] --> Vazio : ⌃⌥T / Traduzir…
    Vazio --> Traduzindo : 500 ms sem digitar / colar
    Traduzindo --> Resultado : resposta do último pedido
    Traduzindo --> Indicador : 300 ms sem resposta
    Indicador --> Resultado : resposta
    Traduzindo --> ModeloAusente : par com status supported
    ModeloAusente --> Traduzindo : Baixar concluído
    Resultado --> Traduzindo : texto editado / direção trocada
    Resultado --> [*] : Esc, clique fora (não fixado), ⌘↩
    ModeloAusente --> [*] : Esc, clique fora (não fixado)
```

## Surface

None - nothing consumed outside

## Landing

| One-way door | Literal shape | Alternative rejected |
| --- | --- | --- |
| 1. Estrutura do projeto (AD-002) | `Verbula.xcodeproj` com o alvo `Verbula` (pasta sincronizada `Verbula/`, `LSUIElement = YES`, macOS 15.0); pacote local `VerbulaKit/` com os alvos `Capabilities` e `Translate` (os demais módulos do PRD entram nas fases deles) e `VerbulaKitTests`; build: `xcodebuild -project Verbula.xcodeproj -scheme Verbula build`; regras: `swift test --package-path VerbulaKit` | XcodeGen ou Tuist: exige instalar outra ferramenta para abrir o projeto; SwiftPM puro: não gera `.app` com Info.plist, `NSServices` e catálogo de strings |
| 2. Schema SwiftData (AD-003) | `enum SchemaV1: VersionedSchema { static var versionIdentifier = Schema.Version(1, 0, 0) }` com `@Model final class TranslationRecord { var id: UUID; var sourceText: String; var translatedText: String; var sourceLanguage: String /* BCP-47 */; var targetLanguage: String; var origin: String /* typed, selection, capture */; var sourceAppName: String?; var createdAt: Date }`; `enum VerbulaMigrationPlan: SchemaMigrationPlan` com `schemas = [SchemaV1.self]`; store no local padrão do SwiftData dentro do contêiner do bundle | Modelo sem versão: a primeira mudança de schema sem migração leve apaga ou trava o store, o que viola "Losing the history" |
| 3. Bundle ID (AD-001) | `io.github.gabrielphilipes.verbula` | `app.verbula.Verbula`: depende de um domínio que o projeto não tem |
| 4. Mínimo do sistema | `MACOSX_DEPLOYMENT_TARGET = 15.0`; tradução só por `.translationTask()` (existe no 15 e no 26+), sem `TranslationSession(installedSource:target:)` | Subir para macOS 26: tira usuários do macOS 15, contra o PRD (Decisões, "Versão mínima") |

| 5. Sem App Sandbox, store em URL explícita | `ENABLE_APP_SANDBOX = NO` (hardened runtime ligado); `ModelConfiguration(url: ~/Library/Application Support/<AppSupportFolder>/Verbula.store)` | Sandbox na 1a: o store iria para `~/Library/Containers/<bundle>/…`, e a 1b precisa tirar o sandbox para a Acessibilidade (`PRD.md`, Riscos); o macOS não migra dados para fora de um contêiner, e o histórico sumiria. URL padrão do SwiftData sem sandbox: `~/Library/Application Support/default.store`, compartilhada com outros apps sem sandbox |
| 6. Build Debug separado | Configuração Debug com bundle ID `io.github.gabrielphilipes.verbula.dev`, nome "Verbula Dev" e `AppSupportFolder = "Verbula Dev"`; Release com `io.github.gabrielphilipes.verbula` e "Verbula" | Mesmo bundle e store em Debug: o desenvolvimento da 1b, com o schema mudando, rodaria contra o histórico real |

- Nothing else in this change is hard to reverse

## Criteria

### S1: ⌃⌥T traduz o texto digitado (P1)

O autor aperta ⌃⌥T em qualquer app, digita em inglês e vê a tradução em português no painel; Esc fecha.

**Acceptance Criteria**

1. WHEN o app abre THEN o sistema SHALL mostrar um ícone na barra de menus e nenhum ícone no Dock
2. WHEN o autor aperta ⌃⌥T em qualquer app THEN o sistema SHALL mostrar o P1 centralizado na tela que contém o ponteiro, com o campo de texto da coluna de origem em foco e a coluna da tradução em branco, como em `.specs/features/phase-1a-translate/captures/p1-vazio.png` (o layout com texto é o de `.specs/features/phase-1a-translate/captures/p1-b.png`)
3. WHILE o P1 está aberto, WHEN o autor para de digitar por 500 ms THEN o sistema SHALL traduzir o texto inteiro e mostrá-lo de uma vez na coluna de destino
   - "The rollout was delayed." digitado e 500 ms parado → um pedido; digitar "The rollout" e continuar antes de 500 ms → nenhum pedido
4. WHEN o autor cola texto no campo THEN o sistema SHALL traduzir sem esperar os 500 ms
5. WHILE uma tradução está em andamento há mais de 300 ms THE sistema SHALL mostrar as três linhas de esqueleto de `.specs/features/phase-1a-translate/captures/p1-carregando.png` na coluna de destino, com "Copiar tradução" desabilitado; antes de 300 ms, nenhum indicador
6. IF chega a resposta de um pedido que não é o último THEN o sistema SHALL descartá-la sem mudar a coluna de destino
   - pedido 1 "Hello" responde depois do pedido 2 "Hello world" → a coluna mostra só a tradução de "Hello world"
7. WHEN o texto chega THEN o `DirectionDetector` SHALL escolher a direção só entre os dois idiomas do par (nativo = português pt-BR, estudo = inglês, fixo, AD-010) e o P1 SHALL mostrar "detectado: <idioma>" em minúsculas
   - "Precisamos remarcar a reunião" → Português → Inglês, "detectado: português"; "We need to figure out why" → Inglês → Português; texto em francês → o idioma do par mais provável, nunca francês
8. IF o campo fica vazio THEN o sistema SHALL limpar a coluna de destino e não fazer pedido
9. WHEN o autor aperta Esc THEN o sistema SHALL fechar o P1
10. WHEN o autor aperta ⌃⌥T com o P1 aberto THEN o sistema SHALL manter o mesmo painel e o texto, com o campo em foco (não abre um segundo painel)

### S2: P1 completo - direção, copiar, ouvir, fixar, modelo ausente (P1)

O painel faz tudo o que `p1-b.png` e `p1-modelo.png` desenham, menos o que só existe na fase 2.

**Acceptance Criteria**

11. WHEN o autor clica em uma das duas direções do controle segmentado ("Inglês → Português", "Português → Inglês") ou no botão ⇄ THEN o sistema SHALL traduzir na direção escolhida, e a escolha SHALL valer até o P1 fechar ou o campo ficar vazio, sem a detecção trocá-la
12. WHEN o autor clica em "Copiar tradução" ou no ícone de copiar da coluna de destino THEN o sistema SHALL colocar a tradução no `NSPasteboard` geral e manter o P1 aberto; WHEN aperta ⌘↩ THEN o sistema SHALL copiar e fechar o P1; em nenhum dos casos o sistema SHALL colar no app anterior
13. WHEN o P1 fecha (Esc, ⌘↩ ou clique fora) THEN o app que estava ativo antes do ⌃⌥T SHALL continuar ativo e com o foco de teclado na mesma janela
14. WHEN o autor clica fora do P1 e ele não está fixado THEN o sistema SHALL fechá-lo; WHEN o autor clica em "Fixar" THEN o botão SHALL virar "Fixado" (estado de `p1-b.png`), o P1 SHALL ficar aberto ao clicar fora e poder ser arrastado; Esc fecha mesmo fixado; clicar em "Fixado" desfaz
15. WHEN o autor clica em "Ouvir tradução" THEN o sistema SHALL falar a tradução com a voz padrão do idioma dela (desabilitado sem tradução); WHEN clica no ícone de alto-falante da coluna de origem THEN SHALL falar o texto de origem; clicar de novo durante a fala SHALL parar
16. IF o `LanguageCapabilities` diz que não há voz para o idioma THEN o sistema SHALL esconder o botão e o ícone que falariam aquele idioma
17. IF o par tem status `supported` (modelos não baixados) THEN o P1 SHALL mostrar o estado de `.specs/features/phase-1a-translate/captures/p1-modelo.png`, com o texto "Os modelos de tradução Inglês ↔ Português ainda não foram baixados neste Mac.", o botão "Baixar", a linha "O download é feito pelo fluxo do sistema; o texto colado continua no painel." e "Copiar tradução" desabilitado; WHEN o autor clica em "Baixar" THEN o sistema SHALL pedir o download pelo `prepareTranslation()` e, ao concluir, traduzir o texto que está no campo
18. IF a tradução falha por outro motivo (erro do framework) THEN o sistema SHALL mostrar o estado de `.specs/features/phase-1a-translate/captures/p1-falha.png` (coluna de destino vazia, texto de origem mantido, "Copiar tradução" desabilitado) e registrar o erro no log do sistema (`os.Logger`), sem mensagem na tela; editar o texto SHALL tentar de novo
19. The P1 SHALL mostrar as palavras do texto de origem sem ação de clique, sem o sublinhado pontilhado e sem o sublinhado "já está no vocabulário", e o rodapé SHALL mostrar só "⌘↩ copiar e fechar" e "Esc fechar" (AD-004; a fase 2 habilita o card)
20. The P1 SHALL ser navegável por teclado (Tab entre campo, direções, ⇄, Fixar, Copiar tradução, Ouvir) e cada controle SHALL ter rótulo de VoiceOver

### S3: Histórico e menu da barra (J4, P0) (P1)

O autor fecha o painel e encontra a tradução no Histórico, aberto pelo menu da barra.

**Acceptance Criteria**

21. WHEN o P1 fecha, o autor copia, ou uma tradução concluída é substituída por texto colado (não por digitação) THEN o `HistoryStore` SHALL gravar um `TranslationRecord` com texto de origem, tradução, direção, origem (`typed` na 1a; `selection` e `capture` chegam na 1b), nome do app de origem (vazio na 1a) e data
    - fechar sem tradução concluída → nada gravado; P1 fixado, colar A, traduzir, colar B por cima → A gravado ao colar B, B gravado ao fechar; digitar "Hello", traduzir, continuar até "Hello world" → só "Hello world"; copiar e depois fechar o mesmo texto → um registro; fechar com o mesmo texto de origem e direção do último registro → nada gravado; mesmo texto com direção diferente → novo registro
22. WHEN o autor clica no ícone da barra de menus THEN o sistema SHALL mostrar o menu de `.specs/features/phase-1a-translate/captures/p0-a.png` com "Traduzir…" (⌃⌥T), "Histórico" (⌘Y) e "Sair do Verbula" (⌘Q) habilitados; "Capturar da tela", "Revisar", "Vocabulário", "Escrever" e "Ajustes…" desabilitados, "Revisar" sem contador; o submenu "Idioma de estudo: Inglês" SHALL listar só "Inglês", marcado, e "Gerenciar idiomas…" desabilitado (AD-004, AD-010)
23. The ícone da barra de menus SHALL mostrar só o "V", sem contador (o contador de cards entra na fase 3)
24. WHEN o autor escolhe "Histórico" THEN o sistema SHALL abrir a janela principal na seção Histórico no layout de `.specs/features/phase-1a-translate/captures/j4-b.png`, mostrar o app no Dock e no ⌘Tab enquanto a janela estiver aberta, e tirá-lo do Dock quando ela fechar
25. The lista do J4 SHALL ordenar do mais novo para o mais antigo e agrupar por dia com os títulos "Hoje", "Ontem" e, para os demais, dia da semana e data ("Segunda-feira, 14 dez"); cada linha mostra o ícone da origem, o texto de origem e a tradução em uma linha cada, truncados, e a hora
    - registro de 23:59 de ontem → grupo "Ontem"; 00:01 de hoje → "Hoje"; o dia segue o fuso do sistema
26. WHEN o autor digita em "Buscar no histórico" THEN a lista SHALL mostrar só os registros cujo texto de origem ou tradução contém o termo, sem diferenciar maiúsculas nem acentos
    - "reuniao" encontra "Preciso remarcar a reunião"; "BUILD" encontra "the build keeps failing"
27. The cabeçalho do J4 SHALL mostrar "Histórico" e "<n> traduções", em que n é o total de registros do par ativo, não o filtrado pela busca ("1 tradução" no singular)
28. WHEN o autor seleciona um registro THEN o detalhe SHALL mostrar a direção ("Inglês → Português"), a origem e a data ("Seleção em Safari · Hoje, 10:42"; digitado: "Digitado · Hoje, 09:15", como em `.specs/features/phase-1a-translate/captures/j4-digitado.png`), "Original" com o texto de origem sem ação de clique (AD-004), "Tradução", sem botões no cabeçalho; cada bloco ("Original" e "Tradução") SHALL ter os botões "Copiar" (vira "Copiado" por 1,5 s após copiar aquele texto) e "Ouvir" (vira "Parar" enquanto fala aquele texto), o texto SHALL manter fonte, tamanho e cor ao ser clicado ou selecionado, e clicar em área vazia da lista SHALL manter o registro selecionado e o detalhe aberto
29. IF não há nenhum registro THEN o J4 SHALL mostrar o estado de `.specs/features/phase-1a-translate/captures/j4-vazio.png` com "Traduzir…" e "⌃⌥T" (o botão abre o P1), "Traduzir a seleção" com "⌃⌥S" e "Capturar da tela" desabilitados (AD-004, AD-005), e sem a linha "Atalhos ilustrativos: os padrões ainda estão em aberto no PRD."
30. The código de `Verbula/` e `VerbulaKit/` SHALL não importar `Network` nem usar `URLSession` ou `NWConnection`, verificado por um teste em `VerbulaKitTests`
31. WHEN um store gravado com `SchemaV1` é aberto de novo pelo `VerbulaMigrationPlan` na mesma URL THEN todos os registros SHALL continuar lá, verificado por um teste; the app SHALL abrir o store em `~/Library/Application Support/Verbula/Verbula.store` (Release) e `~/Library/Application Support/Verbula Dev/Verbula.store` (Debug), nunca na URL padrão do SwiftData
32. The barra lateral do J4 SHALL mostrar o seletor de idioma "Inglês / do português" sem lista para escolher, "Revisão", "Vocabulário", "Escrever" e "Estatísticas" desabilitados e sem contadores, e "Histórico" selecionado (AD-004)
33. IF a busca não encontra nada THEN a lista SHALL mostrar o estado vazio de busca padrão do sistema (`ContentUnavailableView.search`) com o termo buscado

37. The `AppleTranslationProvider` SHALL não guardar `TranslationSession` fora do closure do `.translationTask`, verificado por um teste que falha se um tipo de `VerbulaKit` tiver propriedade armazenada desse tipo
38. WHEN o autor abre o P1, traduz, fecha com Esc, abre de novo com ⌃⌥T e traduz outro texto, três vezes seguidas, e também troca a direção com uma tradução em andamento THEN o app SHALL traduzir todas as vezes sem cair (verificado no app)
39. WHEN o autor escolhe "Sair do Verbula" ou a sessão do macOS termina com o P1 mostrando uma tradução concluída THEN o sistema SHALL gravar o registro antes de encerrar

### S5: Canvas sincronizado com o código (P1)

O que a 1a mudou em relação aos canvases fica desenhado neles.

**Acceptance Criteria**

36. WHEN a 1a termina THEN os frames `p0-a`, `p1-b`, `p1-modelo`, `j4-b` e `j4-vazio` SHALL mostrar os atalhos de AD-005 (⌃⌥T e ⌃⌥S) e SHALL ter `data-doan-implements` apontando para a view SwiftUI de cada tela, e `doan check` SHALL passar nos canvases editados

## Out of scope

| Excluded | Why |
| --- | --- |
| Traduzir a seleção: menu Serviços "Traduzir com Verbula", atalho ⌃⌥S, permissão de Acessibilidade, P5 | Fase 1b (respostas Q2 e Q18); criteria 34 e 35 saíram desta fase |
| Captura de tela, OCR, P3, P4 | Fase 1b |
| Onboarding O1-O6, Ajustes A1/A2/A3/A5, escolher ou adicionar idiomas | Fase 1b (AD-010) |
| `KeyboardShortcuts`, editar atalhos, aviso de conflito | Fase 1b com a A3 (AD-007) |
| Card da palavra (P2), palavras clicáveis, vocabulário | Fase 2 (AD-004) |
| Apagar ou editar registros do histórico | O canvas não desenha; nenhuma fase do PRD pede |
| Testar no macOS 15 | Só há um Mac com macOS 27; ver Assumptions |
| String Catalog em inglês | Fase 4 (interface em português e inglês no lançamento); a 1a já usa String Catalog, só com português |
| Assinatura, notarização, DMG | Fase 4 |
| Apagar `spikes/phase-0` | Fica até a fase 1b copiar o que precisa (OCR) |

## Assumptions

| Assumption | Chosen default | Rationale | Confirmed? |
| --- | --- | --- | --- |
| Par na 1a | Nativo = português (pt-BR), estudo = inglês, fixo; direção padrão inglês → português | Resposta Q1, revista no build (AD-010) | y |
| Seleção na 1a | Nenhuma: Serviços e atalho vão para a 1b | Respostas Q2 e Q18 | y |
| O que ainda não existe | Aparece desabilitado | Resposta Q3 (AD-004) | y |
| Atalhos | P1 ⌃⌥T; seleção reservada ⌃⌥S | Respostas Q4 e Q5 (AD-005) | y |
| Quando traduzir | 500 ms sem digitar (colar: na hora), resultado inteiro de uma vez, indicador após 300 ms | Respostas Q6 e Q8 | y |
| O que vira histórico | O último texto, ao fechar ou copiar, sem repetir o último registro | Resposta Q7 | y |
| Dependência de atalhos | Carbon na 1a, `KeyboardShortcuts` na 1b | Resposta Q10 (AD-007) | y |
| Bundle ID | `io.github.gabrielphilipes.verbula` | Resposta Q11 (AD-001) | y |
| Sistema em inglês | Não muda o par: o par da 1a é fixo (AD-010); a regra da Q12 sai | Resposta Q12, substituída no build (AD-010) | y |
| ⌃⌥T já usado por outro app | O registro falha em silêncio; "Traduzir…" no P0 continua funcionando; o aviso de conflito chega com a A3 | Resposta Q14 | y |
| Rótulo da origem digitada no J4 | "Digitado · Hoje, 09:15" e ícone de teclado; desenhado no frame `j4-digitado` | Resposta Q15 | y |
| Estados do P1 | Frames `p1-vazio`, `p1-carregando` e `p1-falha` aprovados em `.doan/canvases/2-panels.html` | Respostas Q16 e Q19 | y |
| macOS 15 | Mínimo 15.0, mas só testado no macOS 27; a tradução usa só `.translationTask()`, que existe no 15 | Resposta Q20 | y |
| Issue no GitHub | #3 "Build phase 1a: translate from the menu bar", citada em cada commit; padrão do projeto para toda fase | Resposta Q17 | y |

**Open questions:** none - all resolved or logged above.

## Answers

- Q1 idiomas na 1a: "Padrão fixo (Recomendado) — Nativo = idioma do sistema; estudo = inglês. O submenu 'Idioma de estudo' do P0 já lista os idiomas, mas escolher/adicionar chega na 1b com O2/A2." - criteria 7, 22; AD-006, substituída por AD-010
- Q2 seleção: "Só menu Serviços (Recomendado) — 'Traduzir com Verbula' no menu Serviços abre o P1 com o texto, sem permissão. O atalho de seleção + Acessibilidade + P5 vão para a 1b." - Out of scope (substituída pela Q18)
- Q3 o que ainda não existe: "Mostrar desabilitado — Itens aparecem acinzentados, como no canvas, mas sem ação." - criteria 19, 22, 28, 29, 32; AD-004
- Q4 atalho do P1: "⌃⌥T — Alinha com '⌃⌥ T' do estado vazio do J4; exige atualizar o canvas." - criteria 2, 22, 29, 36; AD-005
- Q5 ⌃⌥T no J4 vazio: "Seleção vira ⌃⌥S — Já reserva ⌃⌥S para a seleção e mostra desabilitado." - criteria 29, 36; AD-005
- Q6 quando traduzir (primeira resposta): "Ao pausar, frase a frase (Recomendado) — Traduz ~500 ms depois que você para de digitar (e na hora ao colar ou vir do Serviços); cada frase aparece assim que fica pronta; indicador só após 300 ms." - substituída por Q8 quanto a "frase a frase"; o resto vale: criteria 3, 4, 5
- Q7 histórico: "Último texto ao fechar/copiar (Recomendado) — Um registro por texto traduzido, gravado quando o painel fecha ou ao copiar; o rascunho intermediário da digitação não entra. Texto igual ao último registro não duplica." - criterion 21
- Q8 streaming, depois da correção da medida: "Simplify: all at once (Recommended) — Translates ~500 ms after you stop typing and shows the full result; indicator only after 300 ms. Less code; the 'sentence by sentence' answer is replaced." - criteria 3, 5
- Q9 must never: "Text leaving the Mac … Losing the history … Stale translation … Panel stealing focus" (as quatro marcadas) - Must never; criteria 6, 12, 13, 30, 31
- Q10 dependência de atalhos: "Only in 1b (Recommended) — 1a uses Carbon's RegisterEventHotKey (validated in the spike, no dependency). KeyboardShortcuts comes in 1b with A3, pinned to an exact version you approve." - AD-007; Out of scope
- Q12 Mac em inglês: "Ok" - Assumptions (Sistema em inglês)
- Q13 Serviços pelo build do Xcode: "Não entendi" - Out of scope (reexplicada; resolvida pela Q18)
- Q14 ⌃⌥T ocupado: "OK" - Assumptions (⌃⌥T já usado por outro app)
- Q15 origem digitada no J4: "Ok, de acordo. Atualize o canvas" - criterion 28; frame `j4-digitado` em `.doan/canvases/3-main-window.html`
- Q16 P1 vazio: "Desenhe os estados no Doan" - frames `p1-vazio`, `p1-carregando`, `p1-falha`; criteria 2, 5, 18; Open questions
- Q17 issue no GitHub: "Sim, vamos definir esse padrão para o projeto." - issue #3; Assumptions (Issue no GitHub)
- Q18 Serviços na 1a (reexplicada): "> se não aparecer, traduzir a seleção fica todo para a 1b, junto com o atalho ⌃⌥S. Vamos partir para esse já." - Out of scope (Serviços vai todo para a 1b; S4 e criteria 34, 35 saem do plano); Shape 1, 2, 6
- Q19 estados do P1: "Aprovados!" - criteria 2, 5, 18; frames `p1-vazio`, `p1-carregando`, `p1-falha` marcados como aprovados; Assumptions (Estados do P1)
- Q20 macOS 15: "Ok, de acordo" - Landing 4; Assumptions (macOS 15)
- Q11 bundle ID: "io.github.gabrielphilipes.verbula — Tied to the public GitHub repo; needs no domain." - AD-001; Landing 3

## Differences from the source

| Source shows | Product shows | Confirmed |
| --- | --- | --- |
| P0 e J4 vazio: "Traduzir…" com ⌥ Espaço | ⌃⌥T | y - AD-005 |
| J4 vazio: "Traduzir a seleção" com ⌃⌥T | ⌃⌥S, desabilitado | y - AD-005, AD-004 |
| J4 vazio: linha "Atalhos ilustrativos: os padrões ainda estão em aberto no PRD." | Nada (nota de design resolvida por AD-005) | y - AD-005 |
| P0: "Capturar da tela", "Revisar (12)", "Vocabulário", "Escrever", "Ajustes…" habilitados | Desabilitados; "Revisar" sem contador | y - AD-004 |
| P0: ícone "V 12" | "V" sem contador | y - AD-004 |
| P0: submenu com "Inglês", "Espanhol" e "Gerenciar idiomas…" | Só "Inglês" marcado; "Gerenciar idiomas…" desabilitado | y - AD-010, AD-004 |
| P1: palavras com sublinhado pontilhado e clicáveis; "backlog" destacado; "eventually" com sublinhado de vocabulário; legenda "sublinhado já está no vocabulário" | Texto sem sublinhados nem ação; sem a legenda | y - AD-004 |
| J4: barra lateral com "Revisão 12", "Vocabulário 248", "Escrever", "Estatísticas" habilitados; seletor de idioma com lista | Desabilitados e sem contadores; seletor sem lista | y - AD-004, AD-010 |
| J4: palavras do "Original" sublinhadas e clicáveis; nota "Cada palavra do original é clicável e abre o card, como no painel de tradução (P1)." | Texto sem ação; sem a nota | y - AD-004 |

## Sources

- GitHub issue #3 "Build phase 1a: translate from the menu bar" - binding - escopo e critérios de aceite da fase
- `PRD.md` - binding - F1.5, F2.1-F2.6, P0, P1, J4, Estados comuns, Decisões
- `docs/phase-0-api-limits.md` e `spikes/phase-0/results/` - binding - limites medidos das APIs
- ![P0 · Proposta A · NSMenu padrão](captures/p0-a.png) - binding - `.doan/canvases/2-panels.html` frame `p0-a`, exportado 2026-12-17
- ![P1 · Proposta B · Duas colunas com fixar](captures/p1-b.png) - binding - `.doan/canvases/2-panels.html` frame `p1-b`, exportado 2026-12-17
- ![P1 · Modelo de tradução não baixado](captures/p1-modelo.png) - binding - `.doan/canvases/2-panels.html` frame `p1-modelo`, exportado 2026-12-17
- ![J4 · Proposta B · Três colunas e foco](captures/j4-b.png) - binding - `.doan/canvases/3-main-window.html` frame `j4-b`, exportado 2026-12-17
- ![J4 · Histórico vazio](captures/j4-vazio.png) - binding - `.doan/canvases/3-main-window.html` frame `j4-vazio`, exportado 2026-12-17
- ![P1 · Painel vazio](captures/p1-vazio.png) - binding - aprovado 2026-12-17 (Q19) - `.doan/canvases/2-panels.html` frame `p1-vazio`, desenhado 2026-12-17
- ![P1 · Traduzindo](captures/p1-carregando.png) - binding - aprovado 2026-12-17 (Q19) - frame `p1-carregando`, desenhado 2026-12-17
- ![P1 · Tradução falhou](captures/p1-falha.png) - binding - aprovado 2026-12-17 (Q19) - frame `p1-falha`, desenhado 2026-12-17
- ![J4 · Tradução digitada aberta](captures/j4-digitado.png) - binding - `.doan/canvases/3-main-window.html` frame `j4-digitado`, desenhado e aprovado 2026-12-17 (Q15)
