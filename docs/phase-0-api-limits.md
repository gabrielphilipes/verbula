# Fase 0: limites reais das APIs

Medições da prova técnica da fase 0 (issue #1, plano em `.specs/features/phase-0-api-spike/plan.md`). As sondas estão em `spikes/phase-0/` e podem ser rodadas de novo depois de uma atualização do macOS:

```bash
cd spikes/phase-0
swift test                                   # todas as suítes; dados brutos em results/
swift run TranslationHost -- --auto -ApplePersistenceIgnoreState YES   # caminhos de tradução no app (critério 2)
```

**Ambiente:** 17/12/2026, macOS 27.2.1 (26B131), Apple M1 Pro, Xcode 27.3, Swift 6.4.4. Pares: pt-BR ↔ en e pt-BR ↔ ja.

## Resumo

| API | Funciona nos dois pares? | Ponto principal |
| --- | --- | --- |
| Translation | Sim, com os modelos instalados | Funciona sem janela, por atalho, em ~0,2 s por parágrafo dentro do app |
| Detecção de idioma | Sim | Restringir ao par é obrigatório; ainda erra frases curtas com termos em inglês |
| OCR (Vision) | Sim | 98–100% de acerto, caixa por palavra, ~0,2–0,5 s; a primeira requisição depois do boot levou 60 s |
| `screencapture -i` | Sim (não depende do par) | Esc devolve saída 0, igual a uma captura: o app precisa checar se o arquivo existe |
| Lema e classe (NLTagger) | pt-BR e en sim; ja não | Japonês não tem lematização |
| Dicionário (DCS) | pt-BR e en sim; ja não | Não dá para escolher o dicionário; "saudade" voltou do dicionário de inglês |
| Voz (AVSpeech) | Sim | Só vozes básicas instaladas; a velocidade lenta alonga o áudio só ~20% |
| Foundation Models | Disponível | Erra falsos cognatos e, com prompt ingênuo, traduz em vez de corrigir |

## Translation

**Disponibilidade.** Os quatro sentidos (pt-BR→en, en→pt-BR, ja→pt-BR, pt-BR→ja) aparecem como `supported` até o download e como `installed` depois. Os modelos foram baixados por Ajustes do Sistema > Geral > Idioma e Região > Idiomas de Tradução. O botão do app de teste, que chama `prepareTranslation()`, não foi usado nesta rodada; por isso o fluxo de download pelo app (F1.3) não foi verificado.

**Caminhos.** `TranslationSession(installedSource:target:)` existe a partir do macOS 26 e funciona sem view, inclusive em um processo de teste sem `NSApplication`. No macOS 15 só existe `.translationTask()`.

| Caminho, dentro do `TranslationHost` (en→pt-BR, parágrafo de ~90 palavras) | Resultado |
| --- | --- |
| (b) sem view, janela aberta, primeira chamada do processo | ok, 236–1008 ms |
| (a) `.translationTask()`, janela aberta | ok, 175–179 ms |
| (b) sem view, janela aberta, chamadas seguintes | ok, 168–180 ms |
| (f) sem view, janela escondida com `orderOut` | ok, 301 ms |
| (b3) sem view, janela fechada | ok, 188–201 ms |
| (c) host oculto (`NSPanel` com alpha 0 e `.translationTask`), janela fechada | ok, 169–188 ms |
| (c) handler do atalho ⌃⌥T, janela fechada | ok, 320–328 ms |
| (d) painel flutuante visível, janela fechada | ok, 204–212 ms |
| (e) app que começa sem janela, primeira tradução do processo | ok, 254 ms |
| sem App Nap (`beginActivity`), janela fechada | ok, mesmos tempos |

Uma primeira rodada registrou que todos os caminhos travavam com a janela fechada. A revisão mostrou que era um defeito do próprio app de teste: o modo automático rodava dentro do `.task` da janela, e fechar a janela cancelava a tarefa. Os "tempos esgotados" saíam em milissegundos. Depois da correção (tarefa desvinculada da view), todos os caminhos funcionaram nas cinco variações (`--auto`, `--no-nap`, `--panel-first`, `--start-closed`, `--skip-a`). Lição para a fase 1: trabalho que precisa sobreviver ao fechamento de uma janela não pode rodar no `.task` dela.

Ao reabrir, o SwiftUI restaura o estado "janela fechada" da execução anterior. Por isso o modo automático precisa de `-ApplePersistenceIgnoreState YES`; sem isso, a janela não abre e nada roda.

O registro do atalho com `RegisterEventHotKey` devolveu `noErr`. No modo automático, o teste chamou o mesmo handler que o atalho dispara, sem pressionar a tecla. Na rodada manual, o autor pressionou ⌃⌥T três vezes com a janela aberta: o host oculto traduziu em 181–266 ms (208–292 ms do gatilho ao fim) e o caminho sem view, em 342–404 ms. A tecla física com a janela fechada não foi testada à mão; o handler, chamado pelo código, traduz nessa situação em 320–328 ms.

**Tempos no processo de teste (`swift test`).** Uma sessão nova levou 0,8–3,4 s por frase e 3,1–10,8 s por parágrafo. Na mesma sessão, o parágrafo levou 3,2–4,5 s; em lote, frase por frase, 3,7–5,0 s. Esses tempos são muito maiores que os do app (~0,2 s) e não representam o produto. O processo de teste provavelmente roda com prioridade menor; isso não foi medido.

**Qualidade.** As quatro traduções do parágrafo ficaram corretas e naturais. Pequenas variações de tempo verbal ("traduzi" em vez de "traduzia") não mudaram o sentido.

## Detecção de idioma (NLLanguageRecognizer)

| Par | Restrito ao par | Livre |
| --- | --- | --- |
| pt-BR ↔ en | 19/20 | 18/20 |
| pt-BR ↔ ja | 20/20 | 19/20 |

Erros:
- "bug no deploy" (português com termos em inglês) virou `en` 0,98 no par pt-BR ↔ en;
- "ok" sem restrição virou `pl`.

As outras frases com termos técnicos ("fazer o merge da branch", "o pipeline quebrou") foram detectadas certo. O japonês nunca é confundido.

## OCR (RecognizeTextRequest)

Parágrafo renderizado pelo próprio teste em 11, 15 e 24 pt, fundo claro e escuro, a 2×:

| Idioma | Acerto | Tempo por parágrafo | Caixa por palavra |
| --- | --- | --- | --- |
| pt-BR | 100% | 229–387 ms | sim, todas |
| en | 100% | 221–298 ms | sim, todas |
| ja | 98–99% | 363–480 ms | sim, todas |

Observações:
- **Primeira requisição:** a primeira depois do boot levou 60.427 ms; as seguintes, em processos novos, ficaram no tempo normal.
- **Japonês:** o erro típico é perder um caractere ("本格的に" → "本格に").
- **Caixas:** `boundingBox(for:)` devolve caixas por palavra, mais estreitas que a linha, o que basta para as palavras clicáveis de F3.3.
- **Idiomas:** são 33, entre eles `pt`, `en` e `ja`.

## `screencapture -i`

Rodado à mão pelo `TranslationHost` (botão "S2: screencapture -i"), com a Gravação de Tela concedida:

| Caso | Código de saída | Arquivo | Tempo até o retorno |
| --- | --- | --- | --- |
| Área marcada | 0 | criado, 10.710 bytes, 322×90 px (área pequena, a 2×) | 5.230 ms, incluindo o tempo de marcar |
| Esc | 0 | não criado | 12.934 ms, incluindo o tempo até o Esc |
| Permissão negada | não medido | - | - |

Observações:
- **Cancelar não muda o código de saída:** Esc devolve 0, como uma captura feita. O app só sabe que houve cancelamento verificando se o arquivo existe.
- **Permissão negada:** o caso não foi testado, porque o autor manteve a Gravação de Tela concedida. Fica para a fase 1, junto com a tela de pré-permissão P5.

## Lema e classe gramatical (NLTagger)

| Idioma | Esquemas | Resultado |
| --- | --- | --- |
| pt-BR | Lemma, LexicalClass | 5/5: "fui"→ir, "fiz"→fazer, "correndo"→correr, "casas"→casa |
| en | Lemma, LexicalClass | 6/7: "ran"→run, "went"→go, "children"→child; "better" ficou "better" (esperado: good); "give up" sai como verbo + `Particle` |
| ja | só Language, Script, TokenType | sem lema e sem classe (`OtherWord`); a tokenização separa "走り", "帰っ", "食べ" |

## Dicionário (DCSCopyTextDefinition)

- **pt-BR:** 4 de 5 palavras voltaram em português, com texto longo (340–2.645 caracteres). "saudade" voltou do dicionário de inglês.
- **en:** 5 de 5. "run" tem 20.313 caracteres. "give up" devolve o verbete inteiro de "give".
- **ja:** 0 de 5. Nenhum dicionário de japonês está ativo neste Mac.
- **Formato:** texto puro sem estrutura, com marcações como `|`, `<…>` e números de acepção misturados.

## Voz (AVSpeechSynthesizer)

| Idioma | Vozes | Qualidade | Normal | 0,6× |
| --- | --- | --- | --- | --- |
| pt-BR | 9 (Luciana + 8 Eloquence) | só `default` | 4,17 s | 5,00 s |
| en | 41 (várias variantes e vozes de efeito) | só `default` | 3,04 s | 3,64 s |
| ja | 9 (Kyoko + 8 Eloquence) | só `default` | 4,69 s | 5,63 s |

A taxa não é linear: 0,6× da taxa padrão deixou o áudio só ~20% mais longo. Gerar áudio para buffer (`write(_:toBufferCallback:)`) funciona sem tocar som.

## Foundation Models

Disponível depois de ativar o Apple Intelligence. O modelo suporta 24 idiomas, entre eles `pt`, `en` e `ja`.

**Explicação de palavra (F4.4, `@Generable`).**
- **Tempo:** primeiro token em 1,3–4,2 s; total de 3,2–7,6 s.
- **Falsos cognatos:**
  - "actually" (≠ atualmente) e "pretend" (≠ pretender) saíram sem alerta;
  - na pergunta direta, acertou "pretend" e "push" (confunde com "puxar");
  - errou "actually" (disse "agressivamente") e "library" (disse "livro", quando o comum é "livraria");
  - descreveu "eventually" com o sentido trocado.
- **Outros erros:**
  - registro "formal" para quase tudo;
  - inventou "deployou";
  - definiu "やばい" só como negativo;
  - escreveu exemplos de "pretend" em português.

**Correção (F7.1–F7.2).**
- **Prompt ingênuo:** nos 6 textos, o modelo traduziu para o português em vez de corrigir.
- **Prompt que proíbe traduzir:** o texto ficou no idioma original e 3 de 6 ficaram corretos:
  - "She doesn't know anything";
  - "学校に行きました";
  - "私の本です".
- **Erros que ficaram:** "I have 30 years", "explain me" e o tempo verbal com 明日. Neste último, o modelo piorou o texto.

**Concorrência no Swift 6.** `TranslationSession` não é `Sendable`. Chamar os métodos dele a partir da ação do `.translationTask()` (no main actor) não compila no modo estrito. As sondas usam `nonisolated(unsafe)` e `NonisolatedNonsendingByDefault`.

## Muda no PRD

1. **Risco "`TranslationSession` precisa de uma view SwiftUI ativa".** Não se confirma no macOS 26+: a sessão sem view traduz com o app sem nenhuma janela, a partir do handler do atalho. No macOS 15, a mitigação "view hospedeira permanente" funciona como está escrita: um `NSPanel` invisível com `.translationTask()` traduziu com a janela fechada.
2. **Requisitos não funcionais, Desempenho.** "Tradução de um parágrafo em cerca de um segundo" vale no app com a janela existente (~0,2 s depois da primeira chamada, ~1 s na primeira). A primeira requisição de OCR depois do boot pode levar ~60 s; a meta de ~1 s vale depois disso.
3. **F2.3 (detecção automática de direção).** Restringir ao par é obrigatório. Frases curtas com termos em inglês ("bug no deploy") vão para o lado errado, então o botão de inverter do P1 é essencial, não opcional.
4. **F4.1 e F5.3 (lema, agrupar formas).** Não funcionam em japonês. Para idiomas sem lema, `LanguageCapabilities` deve marcar lematização como indisponível e agrupar só pela forma exata.
5. **F4.3 (definição).** Japonês não tem dicionário ativo por padrão, e o idioma do dicionário não pode ser escolhido. Isso confirma o risco do PRD; a seção precisa validar o idioma do texto devolvido antes de mostrar.
6. **F4.4 (explicação com IA).** O alerta de falso cognato pelo modelo não é confiável; ele errou 3 de 5 na pergunta direta. É o "pior defeito em um app de estudo" listado nos riscos. Proposta: tirar o alerta de falso cognato do modelo, ou só mostrá-lo a partir de uma lista curada.
7. **F7 (modo de escrita).** Com o prompt certo, o modelo acerta só metade das correções simples. É preciso decidir se F7 entra no MVP como está, com aviso, ou se fica para depois.
8. **F4.5 (pronúncia lenta).** A velocidade lenta precisa de uma taxa bem menor que 0,6× da padrão para ser perceptível.
9. **Versão mínima (macOS 15).** O caminho sem view é macOS 26+. No macOS 15 só existe `.translationTask()`, que precisa da view hospedeira (painel invisível). Subir o mínimo para macOS 26 dispensa essa view e simplifica a camada de tradução, mas é uma decisão do autor. O caminho do macOS 15 só foi medido no macOS 27.
10. **F3.1 (cancelar a captura com Esc).** `screencapture -i` devolve 0 tanto na captura quanto no Esc; o cancelamento se detecta pela ausência do arquivo. O comportamento com a permissão negada ainda não foi medido.
11. **F1.3 (download pelo fluxo do sistema).** Não verificado: os modelos foram baixados por Ajustes do Sistema. Fica para a fase 1, já com o app empacotado como `.app`.

## O que levar para a fase 1

**Pode ser copiado, com revisão:**
- `LanguageDetectionProbe.detect(_:among:)`: a restrição ao par;
- o mapeamento de `Lang` para `NLLanguage`;
- a leitura das caixas por palavra em `OCRProbe.recognize`;
- `HotKey`, se a fase 1 não adotar `KeyboardShortcuts`.

**Deve ser reescrito:**
- `HostApp.swift` inteiro: modelo global, `nonisolated(unsafe)`, janela e painel improvisados, e o modo automático, que já teve um defeito de cancelamento;
- `Recorder` e os testes, que medem e não testam regras do app;
- os prompts do `LanguageModelProbe`, que só servem de ponto de partida.

**Deve ser verificado primeiro na fase 1:**
- tradução sem view a partir do atalho real (tecla física) com o app empacotado como `.app` e sem janela;
- o download de modelos pelo app empacotado.
- `screencapture -i` com a Gravação de Tela negada (critério 6 da fase 0, adiado por decisão do autor), junto com a tela de pré-permissão P5;
- a primeira requisição de OCR depois do boot (~60 s), issue #2.
