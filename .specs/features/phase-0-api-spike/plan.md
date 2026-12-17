# Phase 0 - API technical spike

**Approved**: 2026-12-17 - user: "aprovado, pode começar"
**Settled mid-build:** criterion 6, denied Screen Recording case - user: "Vamos para a fase 1, mas deixe isso registrado para validarmos em breve"; OCR cold start - user: "Abra uma issue para tratarmos isso no futuro" (#2)
**Review:** sent at 4ee51c8
**Fix pass:** done - F1: autoRun moved out of the window `.task` (closing the window cancelled it), all five --auto variants rerun, translation findings and PRD items 1 and 9 corrected in docs/phase-0-api-limits.md; F2 (denied Screen Recording case) left open for the user
**Break the plan:** not owed - no write to a third-party system and no one-way door: the spike is disposable code under `spikes/phase-0/` plus one findings document; nothing persisted, no consumed contract, no dependency added

## Problem

O PRD apoia o MVP inteiro em sete APIs da Apple (Translation, Vision, NaturalLanguage, Dictionary Services, Foundation Models, AVFoundation, `screencapture`) cujos limites reais ninguém mediu. Os riscos do PRD já apontam três suposições não verificadas: que `TranslationSession` exige uma view SwiftUI ativa, que o modelo do dispositivo explica bem em mais de um idioma e que o Dictionary Services devolve algo utilizável. Se uma delas estiver errada, o erro aparece no meio da fase 1 ou 2, depois que a arquitetura (`LanguageCapabilities`, `TranslationProvider`, a view hospedeira) já foi escrita em cima dela. Quem paga é o autor, refazendo a arquitetura de um projeto de uma pessoa. O PRD não traz medições; a única evidência é a tabela "Limite conhecido", escrita a partir da documentação.

Evidência levantada ao escrever este plano (2026-12-17, macOS 27.2.1, M1 Pro, Xcode 27.3):
- o SDK tem `TranslationSession(installedSource:target:)`, sem view, marcado `@available(macOS 26.0)`; no macOS 15 só existe o caminho por `.translationTask()`;
- `LanguageAvailability().status(from: en, to: pt-BR)` devolve `supported` (modelos não instalados);
- `SystemLanguageModel.default.availability` devolve `unavailable(modelNotReady)`;
- `RecognizeTextRequest().supportedRecognitionLanguages` lista 33 idiomas, entre eles `en`, `pt`, `es`, `ja`.

Quando a fase 0 termina, o autor começa a fase 1 sabendo, para cada API e para os pares escolhidos, o que funciona, o que falha, quanto tempo leva e o que isso muda no PRD, com um documento no repositório e sondas que podem ser rodadas de novo depois de uma atualização do macOS.

## Must never

| Must never | Mechanism | Criterion |
| --- | --- | --- |
| O código da sonda faz uma chamada de rede própria (princípio 2 do PRD) | Nenhuma sonda importa `URLSession`/`Network`; a busca no código é um passo da revisão | 12 |
| Uma captura de tela com conteúdo pessoal do autor vai para o repositório | As sondas de OCR usam imagens geradas pelo próprio código (texto renderizado), nunca capturas reais; `spikes/phase-0/.gitignore` ignora `*.png` fora de `Fixtures/` | 4, 12 |
| O código da sonda vira base da fase 1 sem revisão | Fica isolado em `spikes/phase-0/`, fora de qualquer alvo do app; o documento diz o que deve ser reescrito | 13 |

## External behavior

O objeto desta fase é justamente medir o comportamento das APIs; cada linha abaixo é o que o plano precisa para rodar, não o resultado.

| Behavior relied on | Verified by | Evidence |
| --- | --- | --- |
| O SDK do Xcode 27.3 expõe Translation, Vision, NaturalLanguage, FoundationModels, AVFoundation e CoreServices (`DCSCopyTextDefinition`) para macOS | sandbox | 2026-12-17: script Swift importando Translation, Vision e FoundationModels compilou e rodou |
| `TranslationSession(installedSource:target:)` existe a partir do macOS 26 | doc | swiftinterface do SDK, `Translation.swiftmodule/arm64e-apple-macos.swiftinterface`: `@available(iOS 26.0, macOS 26.0, *) convenience public init(installedSource:target:)` |
| Baixar modelos de tradução é feito pelo sistema, com confirmação do usuário, e não pelo app | doc | https://developer.apple.com/documentation/translation/translationsession/preparetranslation() - o download é pedido pelo sistema; o autor confirma na hora (ver Assumptions) |
| O modelo do dispositivo fica disponível depois que o Apple Intelligence termina de baixá-lo | sandbox | 2026-12-17: `availability` = `unavailable(modelNotReady)` neste Mac; a pergunta Q5 decide o que fazer se continuar assim |

## Shape

Reaproveita só o PRD e as APIs do sistema; não há código do app para reaproveitar. As regras desta fase (as afirmações sobre cada API) rodam como testes `swift test` de um pacote SwiftPM, que é a camada que o repositório consegue rodar de novo.

1. `swift test` no pacote `spikes/phase-0` (new) - uma suíte por API, com o par de idiomas e os textos de amostra como parâmetros; cada teste afirma uma propriedade observada e imprime as medições
2. `TranslationHost` (new) - app SwiftUI mínimo, rodado à mão, que traduz pelo `.translationTask()` (caminho do macOS 15), pelo `TranslationSession(installedSource:target:)` sem view e a partir de um atalho com a janela fechada
3. out: `docs/phase-0-api-limits.md` - tabela por API e por par: suportado, limite medido, tempo, o que muda no PRD

```mermaid
flowchart LR
    T["1. swift test<br/>spikes/phase-0"] --> R["3. docs/phase-0-api-limits.md"]
    H["2. TranslationHost<br/>rodado à mão"] --> R
    R -. "propõe mudanças" .-> P["PRD.md"]
```

**Changes underneath**

| Front | What changes |
| --- | --- |
| domain | nada - nenhum termo existente muda |
| stored data | nada - nada é persistido |
| readers | `PRD.md`: as mudanças que o documento propõe são listadas, não aplicadas, nesta fase (critério 11) |
| shared code | none - nothing existing changes (o repositório ainda não tem código) |

Data: none - a sonda não guarda nada.

States: none - nada se move entre estados.

## Surface

None - nothing consumed outside

## Landing

None - o pacote de sondas é descartável e não define o formato do app; o projeto Xcode do app, o bundle id e a estrutura de módulos são decididos na fase 1

- Nothing else in this change is hard to reverse

## Criteria

### S1: tradução medida nos dois caminhos (P1)

O autor roda as sondas e vê, para pt-BR ↔ en e pt-BR ↔ ja, se a tradução funciona, quanto leva e se precisa de view.

**Acceptance Criteria**

1. WHEN o autor roda `swift test` em `spikes/phase-0` THEN a suíte de tradução SHALL registrar, para cada direção dos pares (pt-BR→en, en→pt-BR e ja→pt-BR, pt-BR→ja), o `LanguageAvailability.Status`, o texto traduzido de uma frase e de um parágrafo de ~80 palavras e o tempo de cada um em milissegundos
   - modelo instalado → status `installed` e tempo medido; modelo não instalado → status `supported` e o teste registra "precisa baixar" sem falhar
2. WHEN o autor abre `TranslationHost` THEN o app SHALL traduzir o mesmo parágrafo pelos três caminhos (`.translationTask()` com a janela aberta, `TranslationSession(installedSource:target:)` sem view, e a partir de um atalho com a janela fechada) e mostrar, para cada um, sucesso ou o erro devolvido e o tempo
3. WHEN a detecção de direção recebe uma frase THEN `NLLanguageRecognizer` SHALL ter seu acerto registrado em 10 frases por idioma do par, incluindo 3 frases curtas (≤ 3 palavras) e 2 com termos técnicos em inglês dentro de português
   - "bug no deploy" (pt com termos en) → idioma registrado, certo ou errado; "ok" → idioma registrado

### S2: OCR medido (P1)

4. WHEN a suíte de OCR roda THEN `RecognizeTextRequest` SHALL ser aplicado a imagens geradas pelo próprio teste (texto renderizado em 3 tamanhos de fonte, fundo claro e escuro) em cada idioma de estudo, e o teste SHALL registrar o texto reconhecido, a taxa de acerto por palavra e o tempo
5. WHEN o OCR devolve observações THEN o teste SHALL afirmar que cada palavra tem uma caixa delimitadora e registrar se a caixa é por palavra ou só por linha (necessário para F3.3)
6. WHEN o autor roda `screencapture -i` a partir do `TranslationHost` THEN o documento SHALL registrar o código de saída e o arquivo resultante para: área marcada, Esc e permissão de Gravação de Tela negada

### S3: palavra - lema, definição e pronúncia (P1)

7. WHEN a suíte de léxico roda THEN `NLTagger` SHALL ter registrados o lema e a classe gramatical de uma lista fixa por idioma, que inclui verbos irregulares ("ran", "went", "fui", "fiz") e um phrasal verb ("give up")
   - "ran" → lema esperado "run"; idioma sem lematização → o teste registra "sem lema" sem falhar
8. WHEN a suíte de léxico roda THEN `DCSCopyTextDefinition` SHALL ter registrado, para 5 palavras por idioma, se devolve texto, de qual idioma é o texto e os primeiros 200 caracteres
9. WHEN a suíte de voz roda THEN `AVSpeechSynthesisVoice.speechVoices()` SHALL ter registradas as vozes instaladas por idioma e a qualidade de cada uma; e uma frase SHALL ser falada nas velocidades normal e lenta sem erro

### S4: modelo do dispositivo (P2)

10. WHERE `SystemLanguageModel.default.availability` é `available` THE suíte de IA SHALL gerar, para 5 palavras por par, a explicação de F4.4 com `@Generable` (significados, 2-3 exemplos, registro, combinações, falso cognato) escrita no idioma nativo, e corrigir 3 textos com erros conhecidos (F7.1-F7.2), registrando o tempo até o primeiro token, o tempo total e a saída completa
    - IF a disponibilidade não é `available` THEN a suíte SHALL registrar o motivo devolvido e terminar sem falhar

### S5: documento de limites (P1)

11. WHEN as suítes terminam THEN `docs/phase-0-api-limits.md` SHALL conter uma seção por API com: data, versão do macOS e hardware; o que funciona e o que não funciona em cada par; os tempos medidos; e uma lista "Muda no PRD" com cada suposição do PRD que a medição contradiz, citando a seção ou o requisito (ex.: risco "`TranslationSession` precisa de uma view"; F3.3)
12. The `spikes/phase-0` package SHALL não importar `Network` nem usar `URLSession`, e SHALL não conter nenhum arquivo de imagem além dos gerados em tempo de teste
13. The `docs/phase-0-api-limits.md` SHALL terminar com uma seção "O que levar para a fase 1" listando o que do código da sonda deve ser reescrito e o que pode ser copiado

## Out of scope

| Excluded | Why |
| --- | --- |
| Projeto Xcode do app, barra de menus, telas | Fase 1 |
| `KeyboardShortcuts` | Fase 1; o atalho do critério 2 usa `NSEvent` local, sem dependência |
| ScreenCaptureKit | O PRD fixa `screencapture -i` no MVP |
| Aplicar as mudanças ao PRD | O documento as propõe; o autor decide depois de ler |
| Testar em macOS 15 | Este Mac roda macOS 27; o caminho do macOS 15 é medido pelo `.translationTask()`, que existe no 27 |

## Assumptions

| Assumption | Chosen default | Rationale | Confirmed? |
| --- | --- | --- | --- |
| Escopo desta feature | Só a fase 0; a fase 1 é a próxima feature, planejada depois de ler o documento | O PRD põe a fase 0 antes para mudar o que vem depois | y |
| Terceiro par | pt-BR ↔ ja | Escrita não latina e sem espaços estressa OCR, tokenização, lema e detecção, onde as APIs mais falham | y |
| Onde fica a sonda | `spikes/phase-0/` no `main`, apagado quando a fase 1 copiar o que precisa | Fica no histórico e pode ser rodada de novo após uma atualização | y |
| Idioma do documento de limites | Português, como o PRD | O documento propõe mudanças ao PRD | y |
| Modelo do dispositivo `modelNotReady` | O autor confere Ajustes do Sistema > Apple Intelligence e deixa o modelo baixar; S4 roda por último | Sem o modelo, S4 só registra o motivo | y |
| Download dos modelos de tradução | O autor confirma os downloads quando o sistema pedir | O download é do sistema, não do app | y |
| Issue no GitHub | Abrir uma issue "Run phase 0 API spike" e citá-la nos commits | O projeto usa issues como lista de tarefas | y |

**Open questions:** none - all resolved or logged above.

## Answers

- Q1-Q8 (escopo, terceiro par, local da sonda, idioma do documento, modelo do dispositivo, downloads de tradução, issue no GitHub, o que nunca pode acontecer), respondidas juntas em 2026-12-17: "Pode seguir com todas as recomendações" - Assumptions (todas as linhas `y`); Must never (as três linhas, criterios 4, 12, 13); criterios 1, 3, 4, 7, 8, 9, 10 usam pt-BR ↔ ja como terceiro par

## Differences from the source

None - the product matches the source (esta fase não tem tela; os canvases do `.doan/` não se aplicam)

## Sources

- `PRD.md` - binding - seções "Fases de entrega" (fase 0), "APIs por função", "Riscos e mitigação"
- `.doan/canvases/*` - not applicable - nenhuma tela é construída nesta fase
- https://github.com/gabrielphilipes/verbula/issues/1 - tracking - issue "Run phase 0 API spike"; commits reference it
