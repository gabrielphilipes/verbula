# Phase 1b - Traduzir a seleção e a tela

**Approved**: 2026-12-17 - user: "Estados do P4 aprovados, plano aprovado, pode commitar"
**Settled mid-build:** 2026-12-17 - user: "aceito tudo" (Q21-Q24 and defaults D1-D7 in `## Answers`; they refine criteria 5, 7, 8, 9, 13, 14, 28, 31, 37, 40 and the build follows them)
**Review:** sent at 7b03a77
**Fix pass:** done - OCR reads side-by-side columns one after the other (a piece holding one row is not a column; going back up starts a paragraph), test from the review probe; P5 window sized without the title-bar safe area and footer padding 14 pt (heights 277/252/313/267 vs 280.5/250.5/315/265); P4 and P1 model banner opaque cream #FFF3E6 (both captures draw it); A5 button padded to the canvas `.btn` width so the Acessibilidade text wraps in 3 lines; P5 Acessibilidade mock draws the canvas `#i-access` figure (no SF Symbol matches). Finding 5 (A3 recorder look) left for the user's decision
**Break the plan:** round 1 - critical: 2, high: 6 - (C1) cópia do ⌘C depois de 300 ms perdia a área de transferência: criterion 5 observa mais 2 s e restaura; (C2) dois ⌃⌥S sobrepostos salvavam a seleção no lugar da área de transferência: criterion 38 ignora o segundo gatilho, e Debug e Release juntos viram pergunta; (H1) ⌃ segurado manda a captura para a área de transferência: criterion 36 espera soltar os modificadores e usa a imagem da memória; (H2) a restauração quebrava a limpeza automática de senhas: criterion 37 (sem ⌘C com `ConcealedType`, escrita com `TransientType`); (H3) assinatura ad-hoc revoga as permissões a cada rebuild: vira pergunta; (H4) o Serviços abrindo o app não tem app de origem: criteria 12 e 13 (`NSApp.hide`, origem vazia); (H5) o `Recorder` do pacote força alerta modal: vira pergunta, criterion 31 diz "sem opção de forçar"; (H6) AX num app travado congela o Verbula: criterion 39 (timeout de 0,25 s fora da main thread)

## Problem

Depois da 1a, o Verbula só traduz o que o autor digita ou cola no P1. Para traduzir um trecho que está lendo, o autor precisa selecionar, copiar, abrir o painel e colar. Isso troca o conteúdo da área de transferência e custa quatro gestos onde o PRD promete um (F2.2). Texto que não dá para selecionar (imagem, vídeo, PDF escaneado, apps que bloqueiam a seleção) não tem caminho nenhum (F3). Nessas situações, o autor continua usando o tradutor externo, que manda o texto para fora do Mac e não guarda nada. É o que impede a fase 1 de chegar ao "pronto quando" do PRD: "O autor usa o app no lugar do tradutor atual por uma semana" (`PRD.md`, Fases de entrega). Os atalhos também são fixos (⌃⌥T na 1a, AD-005) e não podem ser trocados se colidirem com outro app. A issue #2 (Handle the OCR cold start after boot) registra que a primeira leitura de OCR depois do boot levou 60 s na fase 0.

Quando a 1b estiver pronta, o autor seleciona um trecho em qualquer app e aperta ⌃⌥S, ou usa Serviços › "Traduzir com Verbula", e vê a tradução no P1. Aperta ⌃⌥C, marca uma área da tela e vê o texto reconhecido e a tradução no P4. Cada permissão é explicada (P5) antes do pedido do sistema. Os três atalhos podem ser trocados em Ajustes › Atalhos, e Ajustes › Privacidade mostra o estado das permissões.

## Must never

| Must never | Mechanism | Criterion |
| --- | --- | --- |
| Captura fica no disco ("A imagem da tela persiste em arquivo depois do OCR, ou sai do Mac") | `CaptureFlow` (Capture) grava a imagem só em `<temporaryDirectory>/Verbula-capture/<UUID>.png`, lê para a memória e apaga o arquivo em `defer`, em todo caminho (sucesso, sem texto, erro do OCR, Esc). Ao abrir, o app apaga o que sobrou na pasta. Com ⌃ segurado, a imagem que vai para a área de transferência é usada direto da memória (criterion 36). O schema não muda (só texto no histórico), e o teste de rede da 1a continua valendo. Os testes usam um executor falso e conferem a pasta vazia | 22, 23, 24, 36 |
| Ler sem o seu gesto ("O app lê a seleção ou a tela sem você ter apertado o atalho, usado o Serviços ou o menu") | `SelectionReader` e `CaptureFlow` só são chamados por `Triggers` (handlers dos três atalhos, provedor do Serviços e itens do P0). Um teste varre o código-fonte e falha se esses tipos forem referenciados fora de `Triggers.swift` e dos testes | 8 |
| Tecla no app errado ("O ⌘C simulado chega a outro app (o foco mudou) ou o app recebe teclas além do ⌘C") | `SelectionReader` guarda o pid do app da frente no gatilho e só envia o ⌘C se esse ainda for o app da frente. Envia por `CGEvent.postToPid(pid)` um par keyDown/keyUp com `flags == .maskCommand` exatamente (sem ⌃⌥ do atalho ainda pressionados) e nada mais. Teste com o emissor de eventos falso | 4, 5 |
| (da 1a) Texto sair do Mac, perder o histórico, tradução atrasada, painel roubar o foco | Mecanismos da 1a, sem mudança; o P4 usa o mesmo `NSPanel` não ativador e o mesmo `TranslationController` | 13, 25 |

## External behavior

| Behavior relied on | Verified by | Evidence |
| --- | --- | --- |
| O macOS aceita o mesmo atalho global registrado por dois processos ao mesmo tempo: `RegisterEventHotKey` devolve `noErr` nos dois, então conflito com outro app não é detectável | sandbox | 2026-12-17, `/tmp/v1b-spike/hk.swift`: processo A e B registram ⌃⌥K → "A RegisterEventHotKey ⌃⌥K: 0", "B RegisterEventHotKey ⌃⌥K: 0" |
| `KeyboardShortcuts` detecta só conflito com atalhos do sistema e com o menu do próprio app (`Shortcut#isTakenBySystem`, aviso do `Recorder`) | doc | README: "warning the user if the chosen keyboard shortcut is already used by the system or the app's main menu"; notas da 3.0.0: "Add `Shortcut#isTakenBySystem`" - https://github.com/sindresorhus/KeyboardShortcuts |
| O `Recorder` do `KeyboardShortcuts` 3.1.0 trata conflito com o sistema por um `NSAlert` modal com opção de forçar (`ConflictPolicy` padrão `systemShortcut: .warn`) e só chama `onChange` depois de gravar; não há gancho para recusar antes de gravar e mostrar uma faixa | doc | Código da tag 3.1.0 lido pelo break round: `ConflictPolicy.swift:54`, `RecorderCocoa.swift:483-521`, `:506-508` |
| `KeyboardShortcuts` 3.1.0 compila em Swift 6 e roda no macOS 15 | doc | Release 3.1.0 de 2026-09-11; `Package.swift`: `swift-tools-version:6.2`, `platforms: [.macOS(.v10_15)]` |
| Um app `LSUIElement`, com assinatura ad-hoc e fora de /Applications, declarado com `NSServices`, aparece no registro de Serviços e recebe o texto pelo `servicesProvider` | sandbox | 2026-12-17, `SvcProbe.app` em `/tmp`: `pbs -dump` lista "Traduzir com SvcProbe"; `NSPerformService` → `true`, provedor recebeu "The rollout was delayed." |
| Ao receber um serviço, o app provedor passa a ser o app da frente (o app de origem perde a ativação) | sandbox | 2026-12-17, mesmo teste: dentro do provedor, `NSWorkspace.frontmostApplication` = "SvcProbe" |
| A Acessibilidade não devolve o elemento em foco em apps Electron (erro `kAXErrorCannotComplete`, -25204) | sandbox | 2026-12-17, `/tmp/v1b-spike/ax.swift` com o Orca na frente: "focused err: -25204" |
| `kAXSelectedTextAttribute` do elemento em foco devolve o texto selecionado em apps Cocoa; campos de senha não devolvem texto | doc | https://developer.apple.com/documentation/applicationservices/kaxselectedtextattribute - o teste no TextEdit em segundo plano não achou janela pela AX (0 janelas); criterion 7 verifica no app |
| Um ⌘C enviado por `CGEvent.postToPid` faz o app copiar, e `NSPasteboard.changeCount` muda quando a cópia chega; enviar eventos exige Acessibilidade | doc | https://developer.apple.com/documentation/coregraphics/cgevent/posttopid(_:) e `changeCount` - não rodado; criterion 7 verifica no app |
| `AXIsProcessTrustedWithOptions(prompt: true)` põe o app na lista de Acessibilidade e mostra o pedido do sistema; `AXIsProcessTrusted()` passa a `true` sem reabrir o app | doc | https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions - criterion 10 verifica no app |
| `CGPreflightScreenCaptureAccess()` diz se o app tem Gravação de Tela sem pedir; `CGRequestScreenCaptureAccess()` mostra o pedido do sistema; a permissão concedida só vale depois de reabrir o app | doc | https://developer.apple.com/documentation/coregraphics/cgpreflightscreencaptureaccess() e o P5 aprovado ("Reabra o Verbula quando o macOS pedir") - criterion 19 verifica no app |
| No `screencapture -i`, segurar ⌃ ao marcar a área manda a imagem para a área de transferência em vez do arquivo (saída 0, sem arquivo) | doc | `man screencapture` ("-c force screen capture to go to the clipboard"; no modo interativo, ⌃ alterna para a área de transferência) - criterion 36 verifica no app |
| Com assinatura ad-hoc (`CODE_SIGN_IDENTITY = "-"`, `Verbula.xcodeproj/project.pbxproj`), cada rebuild muda a identidade do app: `AXIsProcessTrusted()` e `CGPreflightScreenCaptureAccess()` voltam a `false` enquanto Ajustes do Sistema ainda mostra a permissão ligada | doc | Comportamento do TCC com requisito de assinatura por hash (break round); decisão na pergunta "Assinatura do build de desenvolvimento" |
| `AXUIElementCopyAttributeValue` num app que não responde bloqueia até o timeout de mensagens (~6 s por padrão); `AXUIElementSetMessagingTimeout` encurta | doc | https://developer.apple.com/documentation/applicationservices/1462085-axuielementsetmessagingtimeout - criterion 39 |
| `screencapture -i -x <arquivo>` devolve 0 tanto na captura quanto no Esc; o Esc não cria arquivo | sandbox | 2026-12-17, fase 0: `docs/phase-0-api-limits.md`, `screencapture -i` |
| `RecognizeTextRequest` (Vision) devolve texto e caixa por palavra em ~0,2-0,5 s por parágrafo em pt-BR e en; a primeira requisição depois do boot levou 60 s | sandbox | 2026-12-17, fase 0: `docs/phase-0-api-limits.md`, OCR |

## Shape

Reaproveita o P1, o `TranslationController`, o `DirectionDetector`, o `LanguageCapabilities`, o `HistoryStore` e a janela principal da 1a. A seleção e o Serviços entram no P1 como texto colado. A captura usa o mesmo painel com o layout do P4. Copia da sonda só a leitura das caixas por palavra de `OCRProbe.recognize`. As regras que mudam um resultado ficam no pacote `VerbulaKit` e rodam com `swift test`: escolher entre AX e ⌘C, quando enviar o ⌘C, restaurar a área de transferência, decidir entre P5 e executar, tratar o código de saída do `screencapture`, apagar o arquivo, montar o texto do OCR, achar conflitos de atalho e montar os rótulos do histórico. Os alvos são `Capture` (novo módulo do PRD, como prevê a door 1 da 1a), `Translate` e `Capabilities`. O app só liga o AppKit a essas regras.

1. ⌃⌥S, ⌃⌥C ou ⌃⌥T (`KeyboardShortcuts`, door 1), Serviços › "Traduzir com Verbula" (door 2) ou item do P0 -> `Triggers` (new, alvo do app) - guarda o app da frente (pid e nome) no momento do gesto
2. ⌃⌥S -> `PermissionGate` (new) em `Capture` - sem Acessibilidade, mostra o P5 (variante Acessibilidade); com ela, segue
3. `SelectionReader` (new) em `Capture` - lê `kAXSelectedTextAttribute` do elemento em foco do pid guardado; sem texto, envia ⌘C só para esse pid, espera até 300 ms pela mudança do `changeCount`, lê o texto e restaura a área de transferência anterior (todos os itens e tipos)
4. Serviços -> o provedor recebe o texto do pasteboard do serviço; o app de origem é o último app ativo antes do Verbula, acompanhado por notificações de ativação do `NSWorkspace` enquanto o app roda (vazio quando o Serviços abre o app)
5. texto -> P1 (exists - fase 1a) - abre como texto colado: traduz na hora, com origem `selection` e o nome do app de origem; ao fechar, devolve a ativação ao app de origem
6. ⌃⌥C -> `PermissionGate` - sem Gravação de Tela, mostra o P5 (variante Gravação de Tela); com ela, `Triggers` esconde o painel (gravando a tradução concluída) e `CaptureFlow` (new) em `Capture` roda `screencapture -i -x` no arquivo temporário
7. `CaptureFlow` - arquivo ausente com saída 0 = Esc (nada acontece); senão, lê a imagem, apaga o arquivo e passa a imagem ao `TextRecognizer` (new) em `Capture`, que roda `RecognizeTextRequest` com os dois idiomas do par e devolve linhas e caixas por palavra
8. `PanelController.showCapture(_:source:)` abre o P4 (mesmo painel, layout de captura, AD-023), que mostra a imagem na hora; `CaptureRecognition` roda o OCR; texto reconhecido -> `TranslationController` (exists - fase 1a) como texto colado, com origem `capture`; captura com erro -> P4 sem imagem no estado "Nenhum texto"
9. fechar, copiar ou ⌘↩ -> `HistoryStore` (exists - fase 1a) grava o `TranslationRecord` com a origem e o app de origem; J4 mostra o ícone e o rótulo da origem
10. Ajustes… -> `SettingsWindow` (new): A3 lê e grava os atalhos pelo `KeyboardShortcuts` e mostra conflitos de `ShortcutConflicts` (new, `Capture`); A5 lê o estado das permissões pelo `PermissionGate`
11. abrir o app -> `Triggers.prepareCapture()`: `CaptureFlow.sweep()` apaga o que sobrou da pasta temporária e `TextRecognizer.supportsCapture` decide em segundo plano se o ⌃⌥C é registrado e se "Capturar da tela" aparece no P0 e no J4 (`CaptureAvailability`, AD-023); com suporte, `TextRecognizer.warmUp()` em segundo plano, com prioridade baixa

```mermaid
flowchart LR
    T["1. Triggers (new)<br/>⌃⌥S ⌃⌥C ⌃⌥T · Serviços · P0"] -- "2. ⌃⌥S" --> G["PermissionGate (new)"]
    G -- "sem AX" --> P5["P5"]
    G -- "3. com AX" --> R["SelectionReader (new)<br/>AX → ⌘C + restaurar"]
    T -- "4. Serviços" --> P1
    R -- "5. texto" --> P1["P1 (exists - 1a)"]
    T -- "6. ⌃⌥C" --> G
    G -- "6. com Gravação" --> C["CaptureFlow (new)<br/>screencapture -i -x"]
    C -- "7. imagem, arquivo apagado" --> O["TextRecognizer (new)<br/>Vision"]
    O -- "8. texto" --> P4["P4 (painel do P1)"]
    P1 --> TC["TranslationController (exists - 1a)"]
    P4 --> TC
    P1 -- "9." --> H["HistoryStore (exists - 1a)"]
    P4 -- "9." --> H
    S["10. SettingsWindow (new)<br/>A3 · A5"] --> K[("KeyboardShortcuts (door 1)")]
```

**Changes underneath**

| Front | What changes |
| --- | --- |
| domain | `origin` do `TranslationRecord` passa a receber `selection` e `capture` além de `typed` (os três valores já estão no schema da 1a); `sourceAppName` deixa de ficar sempre vazio |
| stored data | nada a migrar - `SchemaV1` não muda (Q6: só texto). Atalhos passam a viver no `UserDefaults` pelas chaves do `KeyboardShortcuts` (door 1); a 1a não guardava atalho |
| readers | J4 lista e detalhe (ícone e rótulo da origem, criterion 26); P0 (itens habilitados e atalhos atuais, criterion 27); J4 vazio (criterion 28) |
| shared code | registro Carbon `HotKey` do `AppShell` da 1a (door 1 da 1a, AD-007) sai e vira `KeyboardShortcuts` - chamadores: o handler do ⌃⌥T e o item "Traduzir…" do P0 (criteria 1, 27); a abertura do P1 ganha "abrir com texto e origem", e o P1 por ⌃⌥T continua igual (criterion 13); o `HistoryRecorder` passa a gravar a origem e o app de `HistoryRecorder.source` (`RecordSource`, AD-021) em vez de `.typed`/vazio fixos - chamadores da 1a: fechar/copiar do P1 e colar por cima de uma tradução (criterion 25). O código da 1a ainda está em construção: o build confere esses nomes no `VerbulaKit` antes da S1 |

```mermaid
erDiagram
    TranslationRecord
```

New: nothing - `TranslationRecord` ganha valores novos em campos que já existem. One-way constraints: nomes das chaves de atalho (door 1).

```mermaid
stateDiagram-v2
    [*] --> Gatilho : ⌃⌥C / P0 Capturar da tela
    Gatilho --> PrePermissao : sem Gravação de Tela
    PrePermissao --> [*] : Agora não / Fechar
    PrePermissao --> AjustesDoSistema : Abrir Ajustes do Sistema
    Gatilho --> Marcando : com Gravação de Tela
    Marcando --> [*] : Esc (sem arquivo)
    Marcando --> Reconhecendo : área marcada (arquivo lido e apagado)
    Reconhecendo --> SemTexto : OCR vazio ou erro
    Reconhecendo --> Traduzindo : texto reconhecido
    SemTexto --> Marcando : Capturar de novo
    Traduzindo --> Resultado : resposta
    Traduzindo --> ModeloAusente : par com status supported
    Traduzindo --> Falha : erro do framework
    ModeloAusente --> Traduzindo : Baixar concluído
    Falha --> Traduzindo : ⇄
    Resultado --> [*] : Esc, clique fora, ⌘↩ (grava no histórico)
    SemTexto --> [*] : Esc
```

## Surface

None - nothing consumed outside: a entrada no menu Serviços não devolve nada ao app que a chama; o nome e a mensagem dela são a door 2

## Landing

| One-way door | Literal shape | Alternative rejected |
| --- | --- | --- |
| 1. Dependência `KeyboardShortcuts` e nomes dos atalhos (AD-015) | Pacote `https://github.com/sindresorhus/KeyboardShortcuts` com regra `.exact("3.1.0")` no alvo do app; `extension KeyboardShortcuts.Name { static let openPanel = Self("openPanel", initial: .init(.t, modifiers: [.control, .option])); static let translateSelection = Self("translateSelection", initial: .init(.s, modifiers: [.control, .option])); static let captureScreen = Self("captureScreen", initial: .init(.c, modifiers: [.control, .option])) }` | Ficar no Carbon: o gravador de atalho e a persistência seriam escritos à mão (Q10). Renomear uma chave depois apaga o atalho que o autor escolheu |
| 2. Entrada no menu Serviços | `Config/Info.plist` do alvo `Verbula` (AD-030, mesclado ao Info.plist gerado; D1: "Verbula Dev" no Debug, "Verbula" no Release): `NSServices = [{ NSMenuItem = { default = "Traduzir com Verbula" }; NSMessage = "translateSelection"; NSPortName = "$(PRODUCT_NAME)"; NSSendTypes = ["public.utf8-plain-text"]; NSRequiredContext = {} }]` | Título ou mensagem que mudem depois: o atalho que o usuário der ao serviço em Ajustes do Sistema › Teclado se perde |

- Nothing else in this change is hard to reverse

## Criteria

### S1: ⌃⌥S traduz a seleção (P1)

O autor seleciona texto em qualquer app, aperta ⌃⌥S e vê a tradução no P1. Na primeira vez sem permissão, vê o P5 de Acessibilidade.

**Acceptance Criteria**

1. The app SHALL registrar os três atalhos globais pelo `KeyboardShortcuts` 3.1.0 (door 1), com os padrões ⌃⌥T (abrir o painel), ⌃⌥S (traduzir a seleção) e ⌃⌥C (capturar da tela) (AD-014), e SHALL não registrar nenhum atalho pela Carbon
2. WHEN o autor aperta ⌃⌥S com texto selecionado no app da frente e o Verbula tem Acessibilidade THEN o sistema SHALL abrir o P1 com o texto selecionado no campo, no layout de `.specs/features/phase-1b-select-capture/captures/p1-b.png` (com o botão Fixar como "Fixar", sem os sublinhados, AD-004), traduzir na hora (como texto colado) e manter ativo o app de origem
3. WHEN o `SelectionReader` lê a seleção THEN ele SHALL tentar primeiro `kAXSelectedTextAttribute` do elemento em foco do app da frente e, só se não vier texto (erro, atributo ausente ou texto vazio), enviar ⌘C
   - AX devolve "the build keeps failing" → nenhum ⌘C; AX devolve erro -25204 → ⌘C; AX devolve "" → ⌘C
4. WHEN o ⌘C é enviado THEN o sistema SHALL enviá-lo só ao pid do app que estava na frente no momento do ⌃⌥S, como um par keyDown/keyUp da tecla C com `flags` exatamente `.maskCommand`; IF o app da frente mudou entre o gatilho e o envio THEN o sistema SHALL não enviar nada e abrir o P1 vazio
5. WHEN o ⌘C muda o `changeCount` da área de transferência em até 300 ms THEN o sistema SHALL ler o texto e restaurar a área de transferência anterior com todos os itens e tipos; IF o `changeCount` não muda em 300 ms THEN o sistema SHALL abrir o P1 vazio e continuar observando por mais 2 s: se a cópia chegar nesse intervalo, SHALL restaurar a área de transferência anterior e descartar o texto copiado
   - área de transferência com uma imagem e um texto → depois do ⌃⌥S, os mesmos dois itens com os mesmos tipos e dados; área de transferência vazia → vazia de novo; cópia que chega aos 400 ms → P1 vazio e área de transferência anterior restaurada; cópia aos 2,5 s → nada restaurado (fica a cópia do app)
6. IF não há texto selecionado (AX e ⌘C sem texto) THEN o sistema SHALL abrir o P1 vazio, no estado de `.specs/features/phase-1a-translate/captures/p1-vazio.png`, com o campo em foco
7. WHEN o autor usa ⌃⌥S com texto selecionado no Safari, TextEdit, Mail, Notas, Terminal, VS Code e Slack THEN o P1 SHALL abrir com o texto selecionado nos sete (verificado no app; o resultado por app vai para `docs/phase-1b-selection.md`)
8. The `SelectionReader` e o `CaptureFlow` SHALL ser chamados só a partir de `Triggers` (atalhos, Serviços, itens do P0), verificado por um teste que varre o código-fonte
9. IF o autor aperta ⌃⌥S e o Verbula não tem Acessibilidade THEN o sistema SHALL mostrar o P5 de Acessibilidade de `.specs/features/phase-1b-select-capture/captures/p5-b.png`: na primeira vez, o estado "Primeiro uso do atalho de seleção"; nas seguintes, enquanto a permissão faltar, o estado "Permissão negada", com a etapa 1 marcada como feita
10. WHEN o autor clica em "Abrir Ajustes do Sistema" no P5 de Acessibilidade THEN o sistema SHALL chamar `AXIsProcessTrustedWithOptions` com o pedido do sistema e abrir Ajustes do Sistema › Privacidade e Segurança › Acessibilidade; WHEN o autor clica em "Agora não" ou "Fechar" THEN o P5 SHALL fechar sem outra ação; WHEN o autor liga a permissão e aperta ⌃⌥S de novo THEN o sistema SHALL ler a seleção sem pedir para reabrir o app (verificado no app)
11. WHEN o P1 aberto por ⌃⌥S grava a tradução THEN o `TranslationRecord` SHALL ter origem `selection` e `sourceAppName` igual ao nome do app de origem
    - ⌃⌥S no Safari, traduzir e fechar → origem `selection`, app "Safari"
37. IF a área de transferência atual tem o tipo `org.nspasteboard.ConcealedType` (senha copiada de um gerenciador de senhas) THEN o `SelectionReader` SHALL não usar o ⌘C, e a área de transferência SHALL ficar intocada; WHEN o sistema restaura a área de transferência THEN SHALL incluir o tipo `org.nspasteboard.TransientType` na escrita do texto copiado e na restauração, para gerenciadores de área de transferência não guardarem a seleção
   - senha do 1Password na área de transferência + ⌃⌥S no Slack (AX falha) → P1 vazio, `changeCount` igual ao de antes
38. WHILE uma leitura de seleção está em andamento (do ⌃⌥S até a restauração da área de transferência e o fim da janela de 2 s do criterion 5), WHEN o autor aperta ⌃⌥S de novo THEN o sistema SHALL ignorar o segundo gatilho
39. The `SelectionReader` SHALL ler a Acessibilidade fora da main thread com `AXUIElementSetMessagingTimeout` de 0,25 s; IF o app da frente não responde nesse tempo THEN SHALL seguir para o ⌘C, e o ⌃⌥T e o menu do P0 SHALL continuar respondendo enquanto isso

40. The build Debug SHALL ser assinado com o certificado "Apple Development" do autor (AD-018), com `DEVELOPMENT_TEAM` só num `Local.xcconfig` listado no `.gitignore` e incluído por `#include?` a partir de um xcconfig versionado (sem o arquivo, o build continua ad-hoc e compila), e WHEN o autor recompila e abre o app THEN a Acessibilidade e a Gravação de Tela concedidas antes SHALL continuar valendo (`AXIsProcessTrusted()` e `CGPreflightScreenCaptureAccess()` verdadeiros, verificado no app)

### S2: Serviços › "Traduzir com Verbula" (P1)

O autor seleciona texto, abre o menu do app › Serviços › "Traduzir com Verbula" e vê o P1 com o texto, sem nenhuma permissão.

**Acceptance Criteria**

12. WHEN o autor escolhe Serviços › "Traduzir com Verbula" com texto selecionado THEN o sistema SHALL abrir o P1 com esse texto e traduzir na hora, com origem `selection` e `sourceAppName` igual ao último app ativo antes do Verbula, ou vazio se o Serviços abriu o Verbula (não há app anterior conhecido), sem pedir Acessibilidade (door 2)
13. WHEN o P1 aberto pelo Serviços fecha (Esc, ⌘↩ ou clique fora) e nenhuma janela do Verbula está aberta THEN o sistema SHALL devolver a ativação com `NSApp.hide(nil)`, para o macOS reativar o app anterior com o foco na mesma janela, porque o Serviços ativa o Verbula ao entregar o texto (External behavior); WHEN o P1 abre por ⌃⌥T ou ⌃⌥S THEN o comportamento de foco da 1a SHALL continuar igual
    - Verbula já aberto, Serviços no Safari, Esc → Safari ativo; Verbula fechado, Serviços abre o app pela primeira vez, Esc → o app anterior ativo e o registro com `sourceAppName` vazio ("Seleção · <data>", criterion 26)
14. WHEN o Verbula, rodando pelo build do Xcode, abre pela primeira vez THEN "Traduzir com Verbula" SHALL aparecer no menu Serviços do Safari e do TextEdit (verificado no app; se precisar de `NSUpdateDynamicServices()` ou de reabrir o app de origem, o passo vai para `docs/phase-1b-selection.md`)

### S3: ⌃⌥C captura, reconhece e traduz (P1)

O autor aperta ⌃⌥C, marca uma área e vê a imagem, o texto reconhecido e a tradução no P4.

**Acceptance Criteria**

15. WHEN o autor aperta ⌃⌥C ou escolhe "Capturar da tela" no P0, com Gravação de Tela concedida, THEN o sistema SHALL esconder o P1/P4 se estiver aberto e iniciar a seleção de área do sistema (`screencapture -i -x`, P3, `.specs/features/phase-1b-select-capture/captures/p3.png`); IF o P1 tinha uma tradução concluída THEN ela SHALL ser gravada no histórico antes
16. IF o `screencapture` termina com código 0 e sem arquivo (Esc) THEN o sistema SHALL não mostrar nada, e o app que estava ativo SHALL continuar ativo
36. WHEN o autor aperta ⌃⌥C THEN o `CaptureFlow` SHALL esperar ⌃, ⌥ e ⌘ serem soltos (até 1 s) antes de iniciar o `screencapture`; IF a área de transferência muda durante a captura e traz uma imagem (⌃ segurado ao marcar a área) THEN o sistema SHALL usar essa imagem como a captura, abrir o P4 e não guardá-la em arquivo
17. WHEN o autor marca uma área THEN o sistema SHALL mostrar o P4 de `.specs/features/phase-1b-select-capture/captures/p4-a.png` com a imagem na coluna da esquerda (encolhida para caber, sem cortar), o texto reconhecido e a tradução à direita, Copiar, Ouvir, ⇄, "⌘↩ copiar e fechar" e "Esc fechar", com as palavras sem sublinhado nem ação de clique e sem a linha "Clique numa palavra da imagem para abrir o card" (AD-013); Copiar, ⌘↩, Ouvir e ⇄ SHALL fazer o mesmo que no P1
18. IF o Verbula não tem Gravação de Tela (`CGPreflightScreenCaptureAccess() == false`) THEN o sistema SHALL não executar o `screencapture` e SHALL mostrar o P5 de Gravação de Tela de `.specs/features/phase-1b-select-capture/captures/p5-gravacao.png`: "Primeira captura" na primeira vez, "Permissão negada" nas seguintes
19. WHEN o autor clica em "Abrir Ajustes do Sistema" no P5 de Gravação de Tela THEN o sistema SHALL chamar `CGRequestScreenCaptureAccess()` e abrir Ajustes do Sistema › Privacidade e Segurança › Gravação de Tela; depois de o autor ligar a permissão e reabrir o app quando o macOS pedir, ⌃⌥C SHALL capturar (verificado no app)
20. WHILE o OCR não terminou há mais de 300 ms THE P4 SHALL mostrar o estado de `.specs/features/phase-1b-select-capture/captures/p4-reconhecendo.png` (imagem visível, esqueleto em "Texto reconhecido", Copiar e Ouvir desabilitados, sem os chips de direção); antes de 300 ms, só a imagem
21. WHEN o app abre THEN o `TextRecognizer` SHALL rodar uma requisição de OCR numa imagem pequena em segundo plano (prioridade `.utility`), sem atrasar a abertura do app nem o primeiro ⌃⌥T; o autor SHALL medir a primeira captura depois de um reboot limpo, e a causa e o tempo medido SHALL ir para `docs/phase-0-api-limits.md` (fecha a issue #2). O plano não pressupõe que o aquecimento resolva: o criterion 20 garante que o P4 nunca pareça travado
22. IF o OCR não reconhece texto ou falha THEN o P4 SHALL mostrar o estado de `.specs/features/phase-1b-select-capture/captures/p4-sem-texto.png` ("Nenhum texto encontrado na área marcada.", "Marque uma área com texto mais nítido ou maior.", "Capturar de novo"), registrar o erro no `os.Logger` quando houver e não gravar nada no histórico; WHEN o autor clica em "Capturar de novo" THEN o sistema SHALL fechar o P4 e iniciar outra seleção de área
23. WHEN o `CaptureFlow` termina, por qualquer caminho (texto, sem texto, erro do OCR, erro de leitura da imagem) THEN o arquivo da captura SHALL não existir mais, e a imagem SHALL existir só na memória do P4 até ele fechar; verificado por testes com um executor de `screencapture` falso, um por caminho
24. WHEN o app abre THEN o `CaptureFlow` SHALL apagar todos os arquivos de `<temporaryDirectory>/Verbula-capture/`
25. IF o par tem status `supported` ou a tradução falha THEN o P4 SHALL mostrar o estado de `.specs/features/phase-1b-select-capture/captures/p4-modelo.png` ou de `.specs/features/phase-1b-select-capture/captures/p4-falha.png`, com as mesmas regras dos criteria 17 e 18 da 1a; WHEN o P4 fecha com tradução concluída THEN o `HistoryStore` SHALL gravar o texto reconhecido e a tradução com origem `capture` e o nome do app que estava ativo no ⌃⌥C, sem imagem (Q6)
    - ⌃⌥C sobre o QuickTime, traduzir, Esc → origem `capture`, app "QuickTime Player"; Esc com o estado "Nenhum texto" → nada gravado
26. The J4 SHALL mostrar, na lista, o ícone de seleção para `selection` e o de câmera para `capture`, como em `.specs/features/phase-1b-select-capture/captures/j4-b.png`, e no detalhe "Seleção em <app> · <data>" e "Captura em <app> · <data>"; IF `sourceAppName` está vazio THEN SHALL mostrar só "Seleção · <data>" ou "Captura · <data>"
27. WHEN o autor abre o menu do P0 THEN "Traduzir…", "Capturar da tela" e "Ajustes…" SHALL estar habilitados e mostrar os atalhos atuais (o que o autor gravou no A3, ou nada se ele limpou o atalho); "Revisar", "Vocabulário" e "Escrever" continuam desabilitados (AD-013); IF o OCR não suporta nenhum dos dois idiomas do par THEN "Capturar da tela" SHALL não aparecer e o ⌃⌥C SHALL não ser registrado (F3.5, pelo `LanguageCapabilities`)
28. IF o histórico está vazio THEN o J4 SHALL mostrar o estado de `.specs/features/phase-1b-select-capture/captures/j4-vazio.png` com "Traduzir…", "Traduzir a seleção" e "Capturar da tela" habilitados, cada um com o atalho atual; cada botão SHALL fazer o mesmo que o atalho

### S4: Ajustes › Atalhos e Privacidade (P1)

O autor abre Ajustes…, troca um atalho e confere o estado das permissões.

**Acceptance Criteria**

29. WHEN o autor escolhe "Ajustes…" no P0 ou aperta ⌘, com a janela principal ativa THEN o sistema SHALL abrir a janela de Ajustes na aba Atalhos, com a barra de abas de `.specs/features/phase-1b-select-capture/captures/a3-a.png`; Atalhos e Privacidade SHALL estar habilitadas e Geral, Idiomas, Revisão, Dados e Sobre desabilitadas (AD-013)
30. WHEN o autor clica no campo de um atalho no A3 e pressiona uma combinação THEN o sistema SHALL gravar o novo atalho, passar a responder a ele na hora e deixar de responder ao anterior; WHEN clica no × THEN o atalho SHALL ficar vazio, sem resposta, e o item correspondente do P0 SHALL ficar sem atalho
31. WHEN o autor grava no A3 uma combinação usada pelo sistema THEN o `KeyboardShortcuts.Recorder` SHALL mostrar o alerta modal do próprio pacote, com a opção de usar mesmo assim (AD-017); IF a combinação já é outro atalho do Verbula THEN o `Recorder` SHALL recusá-la pela validação do pacote (`.disallow`, alerta do pacote) e manter o atalho anterior
    - ⌘Espaço (Spotlight) → alerta do pacote; ⌃⌥S no campo de captura → recusado, captura continua ⌃⌥C; ⌃⌥K → gravado
32. The A3 SHALL mostrar os rótulos e as descrições de `a3-a.png` ("Abrir o painel de tradução", "Traduzir a seleção", "Capturar da tela" e as linhas de baixo), sem a faixa de aviso (o aviso é o alerta do pacote, AD-017), e, no rodapé, só "Clique em um campo e pressione a nova combinação."
33. WHEN o autor abre a aba Privacidade THEN o A5 SHALL mostrar `.specs/features/phase-1b-select-capture/captures/a5-a.png` com o estado atual de cada permissão: "Permitida" (selo verde) quando concedida; quando não, o ícone de alerta, a descrição e o botão "Abrir Ajustes do Sistema", que abre o painel daquela permissão; o estado SHALL ser lido de novo cada vez que a janela de Ajustes volta a ficar ativa
34. The janela de Ajustes, o P4 e o P5 SHALL ser navegáveis por teclado, e cada controle SHALL ter rótulo de VoiceOver

### S5: Canvas sincronizado com o código (P1)

O que a 1b mudou em relação aos canvases fica desenhado neles.

**Acceptance Criteria**

35. WHEN a 1b termina THEN os frames `o4-a`, `a3-a`, `p0-a` e `j4-vazio` SHALL mostrar ⌃⌥T, ⌃⌥S e ⌃⌥C (AD-014); `a3-a` SHALL mostrar o A3 sem a faixa de aviso, com uma nota de que o conflito usa o alerta do `KeyboardShortcuts`, e o rodapé sem "Valores padrão ainda em aberto…"; os frames `p4-a`, `p4-reconhecendo`, `p4-sem-texto`, `p4-modelo`, `p4-falha`, `p5-b`, `p5-gravacao`, `a3-a` e `a5-a` SHALL ter `data-doan-implements` apontando para a view SwiftUI de cada tela; e `doan check` SHALL passar nos canvases editados

## Out of scope

| Excluded | Why |
| --- | --- |
| Onboarding O1-O5, Ajustes A1 (Geral) e A2 (Idiomas), escolher ou adicionar idiomas de estudo | Fase 1c (Q1, AD-011) |
| O6 "Sua primeira tradução" | Fase 2 (Q2, AD-012) |
| Card da palavra (P2), palavras clicáveis no P1, P4 e J4, contador e lembrete | Fase 2 e 3 (AD-004, AD-013) |
| Guardar a imagem da captura no histórico | Q6: só o texto |
| Detectar conflito de atalho com outro app | O macOS aceita o mesmo atalho em dois apps (External behavior); o aviso cobre o sistema e os atalhos do Verbula |
| Seleção de área própria (ScreenCaptureKit) | PRD: depois do MVP; P3 não tem design próprio |
| Debug e Release disputando os mesmos atalhos | Q16: "Nada — Você evita abrir os dois juntos." |
| Medir o `screencapture` com a Gravação de Tela negada | O app nunca o executa sem a permissão (criterion 18) |
| Área de transferência perdida como "must never" | Q8: a opção não foi marcada; a restauração continua obrigatória pelo criterion 5 |
| String Catalog em inglês, assinatura, notarização, DMG | Fase 4 |
| Apagar `spikes/phase-0` | Pode sair ao fim da 1b, depois de copiar a leitura de caixas do `OCRProbe` |

## Assumptions

| Assumption | Chosen default | Rationale | Confirmed? |
| --- | --- | --- | --- |
| Escopo da 1b | Seleção, Serviços, captura com OCR, P5, A3, A5 e `KeyboardShortcuts` | Q1 (AD-011) | y |
| O que é de fases futuras | Aparece desabilitado | Q3 (AD-013) | y |
| Atalhos padrão | ⌃⌥T, ⌃⌥S, ⌃⌥C | Q4 (AD-014), AD-005 | y |
| Como ler a seleção | AX primeiro; sem texto, ⌘C e restauração | Q5 | y |
| Histórico da captura | Só texto, sem imagem | Q6 | y |
| Aviso de conflito | Alerta do `KeyboardShortcuts` | Q7, Q9, Q14 (AD-017) | y |
| `KeyboardShortcuts` | 3.1.0 exata | Q10 (AD-015) | y |
| Estados do P4 | Frames `p4-reconhecendo`, `p4-sem-texto`, `p4-modelo`, `p4-falha` em `.doan/canvases/2-panels.html`, aprovados | Q11, Q20 | y |
| Issue #2 | Entra na 1b: aquecimento ao abrir + estado "reconhecendo" + medição depois de um reboot | Q12 | y |
| ⌃⌥S sem nada selecionado | Abre o P1 vazio, com o campo em foco | O P1 vazio já é o estado aprovado; o autor pode colar ou digitar (Q18) | y |
| Qual P5 mostrar | Primeira vez: "Primeiro uso"/"Primeira captura"; depois, enquanto faltar a permissão: "Permissão negada" | Os dois estados de cada variante estão desenhados; a ordem não está (Q18) | y |
| Rótulo da captura no J4 | "Captura em <app> · Hoje, 10:42", com o ícone de câmera; sem app, "Captura · Hoje, 10:42" | O canvas só desenha "Seleção em Safari"; o ícone de câmera já está na lista do J4 (Q18) | y |
| ⌃⌥C com o P1 aberto | Grava a tradução concluída do P1 e troca o painel pela captura | Um painel só, como o PRD descreve ("Mesmo painel de P1") (Q18) | y |
| Ajustes abre em qual aba | Atalhos, enquanto Geral está desabilitada | Primeira aba habilitada (Q18) | y |
| Issue no GitHub | #4 "Build phase 1b: translate the selection and the screen", citada em cada commit; fecha a #2 | Padrão do projeto (memória issue-per-phase) (Q19) | y |
| Gravador de atalho do A3 | `KeyboardShortcuts.Recorder` com o alerta do pacote | Q14 (AD-017) | y |
| Assinatura do build de desenvolvimento | Certificado "Apple Development" do autor | Q15 (AD-018) | y |
| Onde fica o Team ID | Num `Local.xcconfig` fora do Git (`.gitignore`), incluído por `#include?` a partir de um xcconfig versionado; sem ele, o build cai no ad-hoc | O repositório é público; o Team ID é um dado pessoal (Q17) | y |

**Open questions:** none - all resolved or logged above.

## Answers

- Q1 escopo: "Dividir em 1b e 1c (Recomendado) — 1b = seleção + captura/OCR + permissões (P5, A5) + atalhos editáveis (A3, KeyboardShortcuts). 1c = onboarding + Geral (A1) + Idiomas (A2) + vários idiomas de estudo. Cada uma tem seu plano e sua issue; a 1b já te dá o uso diário completo." - AD-011; Out of scope
- Q2 O6: "O6 só na fase 2 (Recomendado) — O onboarding termina no O5 ("Continuar" vira "Concluir", 5 bolinhas). A fase 2 acrescenta o O6 e volta às 6. Exige ajustar o canvas e registrar como diferença." - AD-012 (vale para a 1c); Out of scope
- Q3 o que é de fases futuras: "Desabilitado, como AD-004 — Mesma regra da 1a: aparecem acinzentados, sem ação. Fica fiel ao desenho, mas a janela de Ajustes mostra 3 abas mortas." - AD-013; criteria 17, 27, 29
- Q4 atalho da captura: "⌃⌥C (Recomendado) — Como no O4; "C" de captura; não colide com atalhos do sistema." - AD-014; criteria 1, 35
- Q5 ler a seleção: "AX e, se falhar, ⌘C (Recomendado) — Tenta a Acessibilidade; se não vier texto, simula ⌘C no app da frente, lê a cópia e restaura a área de transferência anterior (todos os tipos). Funciona em Electron/VS Code/Slack." - criteria 3, 4, 5, 7
- Q6 imagem da captura: "Só o texto (Recomendado) — Histórico guarda texto reconhecido + tradução, como os outros. A imagem existe só enquanto o P4 está aberto e o arquivo temporário é apagado logo após o OCR. Sem mudança de schema." - criteria 23, 25; Out of scope
- Q7 conflito de atalho: "Aviso genérico (Recomendado) — Quando o atalho é do sistema ou o registro falha: "Este atalho já é usado pelo sistema ou por outro app. Escolha outro." Mesmo visual do frame; o texto muda no canvas." - criteria 31, 35; Differences from the source
- Q8 must never: "Captura fica no disco — A imagem da tela persiste em arquivo depois do OCR, ou sai do Mac.,Ler sem o seu gesto — O app lê a seleção ou a tela sem você ter apertado o atalho, usado o Serviços ou o menu.,Tecla no app errado — O ⌘C simulado chega a outro app (o foco mudou) ou o app recebe teclas além do ⌘C." - Must never; criteria 4, 8, 23, 24 (a opção "Área de transf. perdida" não foi marcada; a restauração continua pelo criterion 5)
- Q9 conflito, depois do teste (⌃⌥K aceito em dois processos): "Manter o texto genérico — "…pelo sistema ou por outro app. Escolha outro." Aparece nos mesmos casos, mas promete detectar outro app, o que não acontece." - criterion 31; External behavior; Differences from the source
- Q10 versão do KeyboardShortcuts: "3.1.0 exata (Recomendado) — Fixada em .exact("3.1.0") no Xcode; os três atalhos (⌃⌥T, ⌃⌥S, ⌃⌥C) passam a usar o pacote e o Carbon da 1a sai." - criterion 1; Landing 1; AD-015
- Q11 estados do P4: "Desenhar no Doan (Recomendado) — Eu desenho os 4 estados no canvas de painéis, ao lado do p4-a, seguindo os estados aprovados do P1; você aprova antes do plano fechar." - frames `p4-reconhecendo`, `p4-sem-texto`, `p4-modelo`, `p4-falha`; criteria 20, 22, 25; Assumptions (aprovação pendente)
- Q12 issue #2: "Entra na 1b (Recomendado) — Aquecimento do OCR em segundo plano ao abrir o app + estado "reconhecendo" do P4. Você mede depois de um reboot; a 1b fecha a #2." - criteria 20, 21
- Q13 estados do P4 (aprovação): "Quero ver no Doan antes — Abro o canvas na worktree para você revisar e depois responde." - Assumptions (Estados do P4, aprovação pendente); canvas aberto no frame `p4-reconhecendo`
- Q14 gravador de atalho: "Alerta do pacote — Usa o Recorder pronto; o aviso vira um alerta modal com opção de forçar. Diverge do canvas (registro como diferença)." - criterion 31; AD-017; Differences from the source
- Q15 assinatura: "Apple Development (Recomendado) — Assinar com seu certificado Apple Development (time pessoal gratuito serve). As permissões sobrevivem aos rebuilds. Preciso do seu Team ID ou que você selecione o time no Xcode." - criterion 40; AD-018
- Q16 Debug e Release juntos: "Nada — Você evita abrir os dois juntos." - Out of scope
- Q17 Team ID: "Local.xcconfig fora do Git (Recomendado) — Arquivo ignorado pelo Git, incluído por #include? num xcconfig versionado. Quem clonar sem ele compila ad-hoc. O Team ID não vai para o GitHub." - criterion 40; Assumptions (Onde fica o Team ID); AD-018
- Q18 cinco padrões: "Aceito os cinco — Viram regras do plano." - criteria 6, 9, 18, 26, 15, 29; Assumptions
- Q19 issue da fase: "Sim, abrir (Recomendado) — Busco duplicadas antes, crio com o label enhancement e ponho o número no plano." - Assumptions (Issue no GitHub); Sources
- Q20 estados do P4 e plano: "Estados do P4 aprovados, plano aprovado, pode commitar" - Assumptions (Estados do P4); criteria 20, 22, 25; frames marcados como aprovados
- Q21 "Traduzir a seleção" no J4 vazio (criterion 28): "aceito tudo" - recomendação aceita: o botão reativa o último app ativo antes do Verbula e lê a seleção dele; sem app anterior, abre o P1 vazio. Os botões do J4 vazio entram na lista de gestos de `Triggers` (Must never "Ler sem o seu gesto", criterion 8) - AD-020
- Q22 texto do alerta de atalho repetido (criterion 31): "aceito tudo" - "Este atalho já é usado pelo Verbula em “<nome da ação>”. Escolha outro." (via `.disallow(reason:)` do pacote)
- Q23 VS Code e Slack ausentes neste Mac (criterion 7): "aceito tudo" - verificar no Orca (Electron, onde a AX falhou nos testes) e registrar VS Code e Slack como não verificados em `docs/phase-1b-selection.md`
- Q24 verificações que dependem do autor (permissões, reboot): "aceito tudo" - o build roda S1-S5, review e fix pass sem parar e entrega um roteiro único de testes manuais no fim; a #2 fica aberta até a medição depois do reboot - criteria 7, 10, 19, 21, 40
- D1 `NSPortName = "$(PRODUCT_NAME)"` em vez de `"Verbula"` (o Debug se chama "Verbula Dev"); no Release o valor continua "Verbula" (door 2 sem mudança no Release) - "aceito tudo" - criteria 12, 14; Landing 2
- D2 assinatura (criterion 40): remover `CODE_SIGN_IDENTITY = "-"` e `DEVELOPMENT_TEAM = ""` do alvo, mover para xcconfig versionado com `#include? "Local.xcconfig"`; o `Local.xcconfig` do autor fica fora do Git; Release continua ad-hoc - "aceito tudo" - criterion 40; AD-019
- D3 janela de 2 s do criterion 5: a observação para quando o Verbula escreve na área de transferência (Copiar/⌘↩), quando o P1 fecha ou quando o app da frente muda - "aceito tudo" - criterion 5
- D4 `TransientType` (criterion 37): só a escrita de restauração recebe o tipo; a cópia feita pelo outro app não é controlável - "aceito tudo" - criterion 37
- D5 painel já aberto: ⌃⌥S, Serviços ou ⌃⌥T sobre o P4 (ou ⌃⌥S/Serviços sobre o P1) gravam a tradução concluída e trocam o conteúdo - "aceito tudo" - criteria 2, 12, 15
- D6 ⌃ segurado na captura (criterion 36): usa a imagem e restaura a área de transferência anterior - "aceito tudo" - criterion 36
- D7 P5 "Permissão negada" só depois de o autor ter clicado "Abrir Ajustes do Sistema" ao menos uma vez (persistido em `UserDefaults`); antes disso, o estado "Primeiro uso"/"Primeira captura" - "aceito tudo" - criteria 9, 18

## Differences from the source

| Source shows | Product shows | Confirmed |
| --- | --- | --- |
| A3: "Abrir o painel de tradução" com ⌥ Espaço, "Traduzir a seleção" com ⌃⌥T, "Capturar da tela" com ⌃⌥S | ⌃⌥T, ⌃⌥S, ⌃⌥C | y - AD-014, AD-005 |
| O4: ⌥ Espaço e ⌃⌥T | ⌃⌥T e ⌃⌥S (o O4 é construído na 1c) | y - AD-014, AD-005 |
| A3: faixa "Este atalho já é usado pelo Raycast. Escolha outro ou mude no outro app." e campo destacado | Sem faixa; conflito com o sistema mostra o alerta modal do `KeyboardShortcuts` (com "usar mesmo assim"); atalho repetido do Verbula é recusado pelo alerta do pacote | y - AD-017 |
| A3: rodapé "Valores padrão ainda em aberto: os mostrados aqui são ilustrativos." | Só "Clique em um campo e pressione a nova combinação." | y - AD-014 |
| A3/A5: abas Geral, Idiomas, Revisão, Dados e Sobre habilitadas | Desabilitadas | y - AD-013 |
| P0: "Revisar (12)", "Vocabulário", "Escrever" habilitados; ícone "V 12" | Desabilitados, sem contador (como na 1a) | y - AD-013, AD-004 |
| P4: palavras sublinhadas e clicáveis na imagem e no texto, "caveats" destacado, linha "Clique numa palavra da imagem para abrir o card" | Sem sublinhado, sem destaque, sem a linha | y - AD-013 |

## Sources

- GitHub issue #4 "Build phase 1b: translate the selection and the screen" - binding - escopo e critérios de aceite da fase
- GitHub issue #2 "Handle the OCR cold start after boot" - binding - fechada por esta fase (criteria 20, 21)
- `PRD.md` - binding - F2.2, F3.1-F3.5, P3, P4, P5, A3, A5, Estados comuns, Riscos (Acessibilidade e sandbox)
- `.specs/features/phase-1a-translate/plan.md` - binding - P1, histórico, Must never e doors da 1a, que esta fase reaproveita
- `docs/phase-0-api-limits.md` - binding - limites medidos do OCR e do `screencapture`
- Testes de 2026-12-17 em `/tmp/v1b-spike` (hk.swift, SvcProbe.app, ax.swift) - binding - External behavior
- ![P0 · Proposta A · NSMenu padrão](captures/p0-a.png) - binding - `.doan/canvases/2-panels.html` frame `p0-a`, exportado 2026-12-17
- ![P1 · Proposta B · Duas colunas com fixar](captures/p1-b.png) - binding - frame `p1-b`, exportado 2026-12-17
- ![P3 · Seleção de área](captures/p3.png) - binding - frame `p3` (nota: sem design próprio), exportado 2026-12-17
- ![P4 · Proposta A · Imagem e texto em colunas](captures/p4-a.png) - binding - frame `p4-a`, exportado 2026-12-17
- ![P4 · Reconhecendo o texto](captures/p4-reconhecendo.png) - binding - aprovado 2026-12-17 (Q20) - frame `p4-reconhecendo`, desenhado 2026-12-17 (Q11)
- ![P4 · Nenhum texto encontrado](captures/p4-sem-texto.png) - binding - aprovado 2026-12-17 (Q20) - frame `p4-sem-texto`, desenhado 2026-12-17 (Q11)
- ![P4 · Modelo de tradução não baixado](captures/p4-modelo.png) - binding - aprovado 2026-12-17 (Q20) - frame `p4-modelo`, desenhado 2026-12-17 (Q11)
- ![P4 · Tradução falhou](captures/p4-falha.png) - binding - aprovado 2026-12-17 (Q20) - frame `p4-falha`, desenhado 2026-12-17 (Q11)
- ![P5 · Proposta B · Acessibilidade](captures/p5-b.png) - binding - frame `p5-b`, exportado 2026-12-17
- ![P5 · Gravação de Tela](captures/p5-gravacao.png) - binding - frame `p5-gravacao`, exportado 2026-12-17
- ![A3 · Atalhos](captures/a3-a.png) - binding - `.doan/canvases/4-settings.html` frame `a3-a`, exportado 2026-12-17
- ![A5 · Privacidade](captures/a5-a.png) - binding - `.doan/canvases/4-settings.html` frame `a5-a`, exportado 2026-12-17
- ![J4 · Histórico](captures/j4-b.png) - binding - `.doan/canvases/3-main-window.html` frame `j4-b` (cópia da captura da 1a)
- ![J4 · Histórico vazio](captures/j4-vazio.png) - binding - frame `j4-vazio` (cópia da captura da 1a)
