# PRD: Verbula, app de tradução e aprendizado de idiomas para macOS

2026-12-16

## Resumo

Verbula é um app nativo para macOS, open-source e feito em SwiftUI, que traduz textos e transforma cada tradução em material de estudo. O usuário traduz o que está lendo (texto colado, selecionado ou capturado da tela), abre os detalhes de qualquer palavra, salva o que quer aprender e revisa depois com repetição espaçada.

Tudo roda no próprio Mac com APIs da Apple: sem chave de API, sem custo por uso e sem enviar texto para servidores. O app funciona com qualquer par de idiomas que o sistema suporte; o usuário escolhe o idioma nativo e o idioma de estudo.

O nome vem do latim *verbula*, “palavrinhas”, diminutivo de *verba*.

## Problema e oportunidade

Quem estuda um idioma traduz dezenas de frases por dia e esquece quase todas. Os tradutores entregam a resposta e descartam o contexto; os apps de aprendizado ensinam um vocabulário que não é o que a pessoa encontra no trabalho e nas leituras.

Ferramentas de tradução e de estudo costumam resolver partes separadas desse processo. O Verbula reúne o ciclo completo em um só lugar: traduzir → entender → guardar → revisar → escrever.

A oportunidade é um app nativo e gratuito em que o vocabulário de estudo nasce das traduções reais do usuário, com o contexto em que cada palavra apareceu.

## Objetivos e não-objetivos

**Objetivos do MVP**

- Traduzir texto colado, selecionado ou capturado da tela em poucos segundos, sem sair do app em uso.
- Mostrar, para qualquer palavra, o que ela significa, como se usa e como se pronuncia.
- Guardar palavras com a frase em que apareceram e trazê-las de volta para revisão no momento certo.
- Corrigir e explicar textos que o usuário escreve no idioma de estudo.
- Funcionar com qualquer par de idiomas suportado pelo sistema, informando com clareza o que cada par oferece.
- Funcionar offline e sem conta.

**Não-objetivos do MVP**

- Apps para iOS e iPadOS. A base em SwiftUI e SwiftData deixa o caminho aberto para depois.
- Serviços de tradução externos. A arquitetura permite adicionar provedores, mas o MVP usa só o que vem no sistema.
- Cursos, lições ou trilhas de conteúdo. O material de estudo é o que o usuário traduz.
- Tradução de fala ao vivo e de documentos inteiros.
- Gamificação (sequências, pontos, rankings).

## Público e casos de uso

O usuário principal é um adulto que já usa o idioma de estudo no dia a dia (trabalho, leitura técnica, mensagens) e quer melhorar sem reservar tempo para um curso. O primeiro usuário é o próprio autor, estudando inglês a partir do português.

| Situação | O que o usuário faz | O que o app entrega |
|---|---|---|
| Lendo documentação ou um artigo | Seleciona um trecho e aciona o atalho | Tradução com cada palavra clicável |
| Texto que não dá para selecionar (imagem, vídeo, PDF escaneado, app) | Aciona o atalho de captura e marca a área | OCR, tradução e a captura com as palavras clicáveis |
| Encontrou uma palavra que quer aprender | Clica na palavra e salva | Card com significado, exemplos e pronúncia, guardado com a frase de origem |
| Vai responder um e-mail no idioma de estudo | Escreve no modo de escrita | Versão corrigida e explicação de cada erro |
| Tem cinco minutos livres | Abre a revisão | Os cards que vencem hoje, em ordem de prioridade |

## Princípios do produto

1. **Nativo primeiro.** Toda função do MVP usa frameworks da Apple. Dependências externas só quando não há equivalente no sistema (atalhos globais).
2. **Privado e offline.** Nenhum texto, captura ou palavra salva sai do Mac. Não há conta, telemetria ou servidor.
3. **Aprender é o objetivo; traduzir é a porta de entrada.** Cada tela de tradução oferece um caminho de um clique para entender e salvar.
4. **Degradação suave.** Quando um recurso não existe para o par de idiomas ou para o hardware, a seção correspondente some. O app nunca mostra erro por falta de suporte.
5. **Fora do caminho.** O app vive na barra de menus, abre por atalho e fecha com Esc. Traduzir não pode custar mais que alguns segundos de atenção.

## Requisitos funcionais do MVP

O MVP tem sete blocos. Cada requisito tem um identificador para referência em issues e commits.

### F1. Idiomas e configuração inicial

- **F1.1** Na primeira abertura, o usuário escolhe o idioma nativo e um idioma de estudo. O seletor lista só os pares que a tradução do sistema suporta.
- **F1.2** Ao escolher o par, o app mostra o que funciona nele: tradução, OCR, lematização, explicações com IA, pronúncia.
- **F1.3** Se os modelos de tradução do par não estão instalados, o app conduz o download pelo fluxo do sistema.
- **F1.4** O usuário pode adicionar outros idiomas de estudo. Cada um tem seu próprio conjunto de palavras e sua fila de revisão.
- **F1.5** O idioma de estudo ativo pode ser trocado na barra de menus.

### F2. Traduzir texto

- **F2.1** Um atalho global abre o painel de tradução com o campo de texto em foco.
- **F2.2** Um segundo atalho traduz o texto selecionado em qualquer app. O app também se registra no menu Serviços do macOS.
- **F2.3** A direção é detectada automaticamente: texto no idioma de estudo vai para o nativo, e o contrário.
- **F2.4** No resultado, cada palavra do texto no idioma de estudo é clicável e abre o card da palavra (F4).
- **F2.5** Botões para copiar a tradução e ouvir o texto no idioma de estudo.
- **F2.6** As traduções recentes ficam em um histórico local pesquisável.

### F3. Capturar da tela (OCR)

- **F3.1** Um atalho global inicia a seleção de uma área da tela. Esc cancela.
- **F3.2** O texto da área é reconhecido no dispositivo e segue para o mesmo fluxo de F2.
- **F3.3** O resultado mostra a captura com as palavras reconhecidas clicáveis na posição original, ao lado da tradução.
- **F3.4** Na primeira captura, uma tela explica a permissão de Gravação de Tela antes do pedido do sistema.
- **F3.5** Se o idioma de estudo não tem OCR, o atalho de captura fica desabilitado para aquele par, com a explicação nas preferências.

### F4. Card da palavra

- **F4.1** O card mostra a palavra na forma de dicionário (lema) e a classe gramatical.
- **F4.2** Tradução da palavra para o idioma nativo, considerando a frase em que apareceu.
- **F4.3** Definição do dicionário do sistema, quando existe para o idioma.
- **F4.4** Explicação gerada no dispositivo, escrita no idioma nativo: significados, dois ou três exemplos, registro (formal, informal, gíria), combinações comuns e alerta de falso cognato entre os dois idiomas.
- **F4.5** Pronúncia em voz do sistema, com velocidade normal e lenta.
- **F4.6** O card também funciona para expressões de várias palavras selecionadas pelo usuário.
- **F4.7** Seções sem suporte no par ou no hardware não aparecem.

### F5. Salvar com contexto

- **F5.1** Um clique no card salva a palavra no conjunto do idioma de estudo ativo.
- **F5.2** Junto com a palavra ficam a frase de origem, a tradução da frase, a data e, se veio de captura, a imagem.
- **F5.3** Formas diferentes da mesma palavra (run, ran, running) caem no mesmo card; cada nova ocorrência acrescenta um contexto.
- **F5.4** Uma tela de vocabulário lista, busca e filtra as palavras salvas, e permite editar ou apagar.

### F6. Revisar

- **F6.1** Revisão por repetição espaçada com quatro respostas: errei, difícil, bom, fácil.
- **F6.2** A frente do card mostra a palavra dentro da frase de origem; o verso mostra significado, tradução e pronúncia.
- **F6.3** O ícone na barra de menus indica quantos cards vencem hoje. Uma notificação diária opcional lembra da revisão.
- **F6.4** Exportação do vocabulário para o Anki (arquivo de texto importável) e para CSV.

### F7. Escrever no idioma de estudo

- **F7.1** O usuário escreve um texto e recebe a versão corrigida, com as diferenças destacadas.
- **F7.2** Cada correção traz uma explicação curta no idioma nativo.
- **F7.3** O usuário pode pedir uma versão mais natural e escolher o tom (formal ou casual).
- **F7.4** Palavras sugeridas nas correções podem ser salvas como cards.
- **F7.5** Este modo depende do modelo de linguagem do dispositivo. Sem ele, o modo não aparece.

## Telas e fluxos

O Verbula tem três superfícies: a barra de menus com painéis flutuantes para traduzir, uma janela principal para estudar e a janela de Ajustes. Antes delas vêm o instalador e um onboarding de seis passos. Cada tela tem um identificador (I, O, P, J, A) para referência em issues e commits, e a coluna Fase indica quando ela entra.

Traduzir acontece nos painéis, sem abrir janela; estudar acontece na janela principal. Permissões do sistema não fazem parte do onboarding: cada uma é pedida no primeiro uso do recurso, como define F3.4.

### Mapa de navegação

```mermaid
flowchart LR
  I["Instalação<br/>I1 DMG · I2 Mover"] --> O["Onboarding<br/>O1–O6 · só na 1ª abertura"] --> B["Barra de menus<br/>P0 · ícone, contador e menu"]
  B -- "pelo menu; os painéis também abrem por atalho global" --> P
  B --> J
  B --> A
  subgraph P["Painéis flutuantes · por atalho, fecham com Esc"]
    P1["P1 Painel de tradução"]; P2["P2 Card da palavra"]; P3["P3 Seleção de área"]; P4["P4 Resultado da captura"]; P5["P5 Pré-permissão"]
  end
  subgraph J["Janela principal · no Dock enquanto aberta"]
    J1["J1 Revisão"]; J2["J2 Vocabulário"]; J3["J3 Escrever"]; J4["J4 Histórico"]; J5["J5 Estatísticas"]
  end
  subgraph A["Ajustes · Cmd+, ou menu Ajustes…"]
    A1["A1 Geral"]; A2["A2 Idiomas"]; A3["A3 Atalhos"]; A4["A4 Revisão"]; A5["A5 Privacidade"]; A6["A6 Dados"]; A7["A7 Sobre"]
  end
```

*mapa de navegação · 26 telas em 6 grupos*

O ciclo de estudo atravessa os grupos: uma palavra salva no card (P2) aparece no Vocabulário (J2) e entra na fila da Revisão (J1).

### Instalação

O app é distribuído como DMG assinado e notarizado no GitHub Releases, para que o Gatekeeper abra sem o aviso de desenvolvedor não identificado.

| ID | Tela | O que mostra | Fase |
|---|---|---|---|
| I1 | Janela do DMG | Ícone do Verbula, seta e atalho para a pasta Aplicativos; fundo com uma linha: “Arraste para Aplicativos” | 4 |
| I2 | Mover para Aplicativos | Alerta na primeira abertura quando o app roda fora de /Applications (de dentro do DMG ou de Downloads), com os botões Mover e Agora não | 4 |

Depois da I2 o app segue direto para o onboarding (O1). Nas fases 1 a 3 o autor roda o app pelo Xcode, então I1 e I2 só entram no lançamento.

Desinstalar é arrastar o app para o Lixo. Os dados ficam em Application Support; o README explica onde, e Ajustes > Dados (A6) oferece apagar tudo antes.

### Onboarding

O onboarding é uma janela própria de seis passos, com Voltar e Continuar, que roda só na primeira abertura e entra na fase 1. Apenas o passo 2 é obrigatório; os outros têm valores padrão e podem ser pulados.

1. **O1. Boas-vindas.** Nome, ícone e o ciclo do app em três linhas: traduza, guarde, revise. Uma linha de privacidade: tudo roda no seu Mac, sem conta.
2. **O2. Idiomas.** Idioma nativo (padrão: o idioma do sistema) e idioma de estudo. O seletor lista só os pares que a tradução do sistema suporta (F1.1).
3. **O3. Recursos do par.** Lista do que funciona no par escolhido: tradução, OCR, lematização, explicações com IA e voz, cada item com o estado disponível, precisa baixar ou indisponível (F1.2). Se os modelos de tradução faltam, o botão Baixar abre o fluxo do sistema (F1.3); Baixar depois também é aceito. Sem Apple Intelligence, uma linha explica o que fica de fora.
4. **O4. Atalhos.** Os três atalhos globais com valores padrão e editáveis: abrir o painel, traduzir a seleção e capturar da tela. Cada um tem um campo “experimente agora” que confirma quando o atalho funciona.
5. **O5. Barra de menus.** Mostra onde o ícone fica e o que o contador significa. Duas opções: abrir ao iniciar a sessão (ligada) e lembrete diário de revisão (desligado; ligar pede a permissão de notificações nesse momento).
6. **O6. Primeira tradução.** Uma frase de exemplo no idioma de estudo já traduzida, com uma palavra destacada para clicar. O clique abre o card (P2) e o botão Salvar conclui o onboarding com a primeira palavra no vocabulário.

O usuário pode rever o onboarding em Ajustes > Geral (A1). Idiomas adicionais (F1.4) são adicionados em Ajustes > Idiomas (A2), não aqui.

### Uso diário: barra de menus e painéis

O uso diário acontece em painéis flutuantes que abrem por atalho sobre qualquer app e fecham com Esc. O app não aparece no Dock enquanto só os painéis estão abertos.

| ID | Tela | O que mostra | Requisitos | Fase |
|---|---|---|---|---|
| P0 | Menu da barra | Ícone com o número de cards que vencem hoje. Menu: Traduzir…, Capturar da tela, Revisar (n), Vocabulário, Escrever, Histórico, submenu do idioma de estudo ativo, Ajustes…, Sair. Cada item mostra seu atalho | F1.5, F6.3 | 1 |
| P1 | Painel de tradução | Painel centralizado, no estilo do Spotlight. Campo de texto em foco, indicador de direção (PT → EN) com botão para inverter, resultado com cada palavra do idioma de estudo clicável, botões Copiar e Ouvir. Esc fecha; Cmd+Enter copia a tradução e fecha | F2.1–F2.5 | 1 |
| P2 | Card da palavra | Popover ancorado na palavra clicada. De cima para baixo: lema e classe gramatical, tradução no contexto, botões de pronúncia normal e lenta, definição do dicionário, explicação gerada (em streaming, com o selo “gerado no dispositivo”) e o botão Salvar. Se a palavra já está salva, o botão vira “Salva · adicionar este contexto” | F4.1–F4.7, F5.1–F5.3 | 2 |
| P3 | Seleção de área | Sobreposição do sistema (screencapture -i) para marcar a área; Esc cancela. Não tem design próprio no MVP | F3.1 | 1 |
| P4 | Resultado da captura | Mesmo painel de P1 com duas colunas: a imagem capturada com as palavras reconhecidas clicáveis na posição original e, ao lado, o texto reconhecido e a tradução | F3.2, F3.3 | 1 |
| P5 | Pré-permissão | Tela que explica uma permissão antes do pedido do sistema. Duas variantes: Gravação de Tela (primeira captura) e Acessibilidade (primeiro uso do atalho de seleção). Mostra por que o app precisa, o botão Abrir Ajustes do Sistema e, se a permissão foi negada, como ligar depois | F3.4, F2.2 | 1 |

O item “Traduzir com Verbula” no menu Serviços do macOS abre o P1 já com o texto selecionado; ele não tem tela própria.

### Janela principal

A janela principal reúne o que pede tempo e atenção: revisar, consultar o vocabulário e escrever. Ela usa barra lateral com uma seção por tela e o seletor do idioma de estudo no topo; enquanto está aberta, o app aparece no Dock e no Cmd+Tab.

| ID | Tela | O que mostra | Requisitos | Fase |
|---|---|---|---|---|
| J1 | Revisão | Início com o número de cards de hoje e o botão Começar. Na sessão, a frente mostra a frase de origem com a palavra destacada; Espaço revela o verso (significado, tradução, pronúncia). Os quatro botões (errei, difícil, bom, fácil) mostram o próximo intervalo e respondem às teclas 1 a 4. No fim, um resumo da sessão | F6.1, F6.2 | 3 |
| J2 | Vocabulário | Lista com busca e filtros (classe gramatical, origem, data, situação na revisão). O detalhe da palavra mostra o card completo e todas as ocorrências, cada uma com frase, tradução, data e, quando veio de captura, a imagem. Editar e Apagar ficam no detalhe | F5.2–F5.4 | 2 |
| J3 | Escrever | Editor à esquerda e resultado à direita: texto corrigido com as diferenças destacadas e a lista de correções, cada uma com a explicação no idioma nativo e o botão Salvar palavra. Acima do resultado, Mais natural e o seletor de tom. A seção some da barra lateral quando o modelo do dispositivo não está disponível | F7.1–F7.5 | 3 |
| J4 | Histórico | Lista pesquisável das traduções, com origem (digitado, seleção, captura) e data. Abrir uma tradução a mostra com as palavras clicáveis, como em P1 | F2.6 | 1 |
| J5 | Estatísticas | Palavras salvas por semana, dias com revisão concluída e taxa de acerto, as métricas locais da seção Métricas de sucesso | — | 3 |

### Ajustes

Ajustes é a janela padrão do macOS (Cmd+,), com uma aba por tema. As abas aparecem na fase em que o recurso que controlam entra.

| ID | Aba | O que controla | Requisitos | Fase |
|---|---|---|---|---|
| A1 | Geral | Abrir ao iniciar a sessão, mostrar o contador no ícone, lembrete diário e horário, rever o onboarding | F6.3 | 1 |
| A2 | Idiomas | Idioma nativo, lista de idiomas de estudo (adicionar e remover), os recursos de cada par como em O3 e o atalho para os modelos de tradução nos Ajustes do Sistema | F1.2–F1.5 | 1 |
| A3 | Atalhos | Os três atalhos globais, editáveis, com aviso quando um conflita com outro app | F2.1, F2.2, F3.1 | 1 |
| A4 | Revisão | Limite de cards novos por dia, limite de revisões por dia e retenção desejada do FSRS | F6.1 | 3 |
| A5 | Privacidade | Estado das permissões de Gravação de Tela e Acessibilidade com o botão para abrir os Ajustes do Sistema, e a frase “nenhum texto sai deste Mac” | F2.2, F3.4 | 1 |
| A6 | Dados | Exportar para o Anki e para CSV, exportação completa e Apagar todos os dados, com confirmação | F6.4 | 3 |
| A7 | Sobre | Versão, licença GPL-3.0, link para as Releases (o app não verifica atualizações), link do repositório e para abrir uma issue | — | 4 |

### Estados comuns

Toda tela trata os mesmos quatro estados da mesma forma, para que nenhum caso termine em tela em branco ou em mensagem de erro genérica.

| Estado | Quando acontece | O que o usuário vê |
|---|---|---|
| Vazio | Vocabulário, histórico ou revisão sem itens | Uma frase que ensina o próximo passo, como “Clique em uma palavra traduzida e salve-a para vê-la aqui”, e o atalho correspondente |
| Carregando | Tradução, OCR ou explicação em andamento | O conteúdo aparece assim que chega; a explicação gerada chega em streaming. Um indicador só aparece depois de cerca de 300 ms |
| Sem suporte | O par ou o Mac não oferece um recurso | A seção ou o atalho não aparece (princípio 4). A explicação fica em Ajustes > Idiomas, nunca na tela de uso |
| Ação pendente | Modelo de tradução não baixado ou permissão negada | Uma linha com a causa e um botão que resolve: Baixar, ou Abrir Ajustes do Sistema |

### Decisões de interface em aberto

Um ponto ainda precisa de decisão. A recomendação só vale depois de aprovada.

| Tema | Opções | Recomendação |
|---|---|---|
| Atalhos padrão | Combinações com ⌥ ou ⌃⌥, ou Cmd+C duas vezes | Testar candidatos na fase 1 contra os atalhos do sistema e de apps comuns (Raycast, Alfred) antes de fixar |

## Requisitos não funcionais

| Área | Requisito |
|---|---|
| Plataforma | macOS 15 ou mais recente para tradução, OCR, dicionário, lematização e pronúncia |
| Recursos de IA | Explicações (F4.4) e modo de escrita (F7) exigem macOS 26 em um Mac compatível com Apple Intelligence; o app verifica a disponibilidade em tempo de execução |
| Privacidade | Nenhuma chamada de rede feita pelo app; os únicos downloads são os modelos de idioma, feitos pelo sistema |
| Permissões | Gravação de Tela (captura) e Acessibilidade (ler o texto selecionado em outros apps), cada uma pedida só no primeiro uso do recurso |
| Desempenho | Painel visível logo após o atalho; tradução de um parágrafo e OCR de uma captura em cerca de um segundo com os modelos instalados; explicações de IA exibidas em streaming |
| Dados | Armazenamento local com SwiftData; exportação completa em CSV para o usuário nunca ficar preso ao app |
| Acessibilidade | VoiceOver, navegação completa por teclado, respeito ao tamanho de texto e ao contraste do sistema |
| Idioma da interface | Português e inglês no lançamento, com String Catalogs para a comunidade adicionar outros |
| Código | Swift 6, SwiftUI, sem dependência de serviço pago; build com um comando a partir do repositório |

As metas de desempenho são alvos de projeto, a confirmar com medições no protótipo.

## Arquitetura técnica

O app é um executável SwiftUI de barra de menus em que três entradas (texto digitado, seleção, captura) convergem para um único fluxo de tradução, e cada palavra do resultado pode virar um card salvo e revisado.

```mermaid
flowchart LR
  D["Texto digitado"] --> T
  S["Texto selecionado"] --> T
  C["Captura + OCR"] --> T
  T["Traduzir<br/>Translation"] --> E["Entender<br/>card da palavra"] --> G["Guardar<br/>com contexto"] --> R["Revisar<br/>repetição espaçada"]
  W["Escrever<br/>correção com IA"] -- "palavras sugeridas" --> G
  L["LanguageCapabilities: define, por par de idiomas, o que cada etapa mostra"]
```

*fluxo do app · 3 entradas, 4 etapas, modo de escrita*

O modo de escrita é uma entrada paralela: as palavras sugeridas nas correções entram no mesmo vocabulário salvo.

### APIs por função

| Função | API | Requisito | Limite conhecido |
|---|---|---|---|
| Tradução | [Translation](https://developer.apple.com/documentation/translation) (`TranslationSession`, `LanguageAvailability`) | macOS 15 | A sessão é obtida por `.translationTask()` em uma view; modelos baixados por par |
| OCR | Vision (`RecognizeTextRequest`) | macOS 15 | Reconhece menos idiomas do que a tradução cobre |
| Captura de área | `screencapture -i` no MVP; ScreenCaptureKit depois | Permissão de Gravação de Tela | A versão com `screencapture` não permite personalizar a seleção |
| Lema e classe gramatical | NaturalLanguage (`NLTagger`, `NLLanguageRecognizer`) | macOS 15 | Lematização não existe para todos os idiomas |
| Definição | [Dictionary Services](https://nshipster.com/dictionary-services/) (`DCSCopyTextDefinition`) | macOS 15 | Retorna texto puro; não há API pública para escolher ou listar dicionários |
| Explicações e correção | [Foundation Models](https://developer.apple.com/documentation/foundationmodels) (`LanguageModelSession`, `@Generable`) | macOS 26 e Apple Intelligence | Modelo pequeno; a saída pode mudar a cada atualização do sistema |
| Pronúncia | AVFoundation (`AVSpeechSynthesizer`) | macOS 15 | A qualidade depende das vozes instaladas |
| Atalhos globais | Pacote [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) | — | Única dependência externa prevista |
| Persistência | SwiftData | macOS 15 | — |

### Camada de capacidades por idioma

`LanguageCapabilities` é o serviço que responde, para um par de idiomas, o que está disponível: tradução (instalada, baixável ou não suportada), OCR, lematização, IA e vozes. Ele consulta cada framework uma vez por par, guarda o resultado em cache e é a única fonte que a interface usa para mostrar ou esconder recursos (princípio 4).

### Módulos

- **Capture**: atalhos, leitura da seleção, captura de tela e OCR. Entrega texto e, quando há imagem, a posição de cada palavra.
- **Translate**: detecção de direção, sessão de tradução, histórico.
- **Lexicon**: lema, definição, explicação gerada e pronúncia; monta o card da palavra.
- **Study**: vocabulário salvo, agendamento da repetição espaçada (FSRS), exportação.
- **Writing**: correção e reescrita com o modelo do dispositivo.
- **Capabilities**: o serviço descrito acima, usado por todos os outros.

A tradução fica atrás de um protocolo `TranslationProvider` com uma única implementação no MVP (Apple). Isso mantém aberta a adição de outros provedores sem prometer nenhum.

### Modelo de dados

| Entidade | Campos principais | Observação |
|---|---|---|
| `StudyLanguage` | idioma nativo, idioma de estudo, data de criação | Um por idioma de estudo; dono das palavras e da fila de revisão |
| `WordEntry` | lema, classe gramatical, tradução, definição, explicação gerada (opcional) | Único por lema dentro de um `StudyLanguage` |
| `Occurrence` | frase de origem, tradução da frase, forma encontrada, data, imagem (opcional) | Vários por `WordEntry`; guarda o contexto |
| `ReviewState` | estabilidade, dificuldade, próxima revisão, histórico de respostas | Um por `WordEntry`; estado do FSRS |
| `TranslationRecord` | texto de origem, tradução, direção, origem (digitado, seleção, captura), data | Histórico pesquisável |

## Fases de entrega

O MVP sai em quatro fases, cada uma utilizável sozinha. A ordem coloca primeiro o que valida as APIs de maior risco técnico.

| Fase | Escopo | Requisitos | Pronto quando |
|---|---|---|---|
| 0. Prova técnica | Protótipo descartável de cada API: tradução, OCR, dicionário, lematização, modelo do dispositivo, com português e inglês e mais um par | — | Limites reais de cada API documentados no repositório |
| 1. Traduzir | App de barra de menus, configuração de idiomas, `LanguageCapabilities`, tradução de texto digitado e selecionado, captura com OCR, histórico | F1, F2, F3 | O autor usa o app no lugar do tradutor atual por uma semana |
| 2. Entender e guardar | Card da palavra, salvar com contexto, tela de vocabulário | F4, F5 | Palavras salvas a partir de texto e de captura, com formas agrupadas por lema |
| 3. Revisar e escrever | Repetição espaçada, indicador na barra de menus, exportação, modo de escrita | F6, F7 | Uma semana de revisões diárias sem perda de dados; exportação abre no Anki |
| 4. Lançamento público | README, guia de contribuição, licença, build assinado e notarizado, interface em português e inglês | — | Versão 1.0 publicada no GitHub |

## Métricas de sucesso

O app não coleta telemetria, então o sucesso é medido pelo uso do próprio autor (estatísticas locais, visíveis em uma tela do app) e por sinais públicos do repositório. Os alvos abaixo são propostas iniciais.

| Métrica | Como medir | Alvo proposto |
|---|---|---|
| Substituição do tradutor atual | Uso diário do autor | O app é o único tradutor usado no Mac após a fase 1 |
| Tradução vira estudo | Palavras salvas por semana (estatística local) | Pelo menos 15 por semana |
| Hábito de revisão | Dias com revisão concluída (estatística local) | 5 de cada 7 dias |
| Retenção do vocabulário | Taxa de acerto nas revisões (estatística local) | 85% ou mais |
| Interesse da comunidade | Issues e pull requests de terceiros | Primeira contribuição externa em até 3 meses do lançamento |
| Cobertura multi-idioma | Pares testados por usuários, relatados em issues | Pelo menos 3 pares além de português e inglês confirmados |

## Riscos e mitigação

| Risco | Impacto | Mitigação |
|---|---|---|
| O modelo do dispositivo explica mal ou erra em alguns idiomas | Cards com informação errada, o pior defeito em um app de estudo | Validar na fase 0; marcar o conteúdo como gerado; manter tradução e definição do dicionário como fontes primárias; permitir editar o card |
| Recursos de IA exigem macOS 26 e hardware recente | Parte dos usuários fica sem explicações e sem modo de escrita | App útil sem IA (tradução, OCR, dicionário, revisão); aviso claro na configuração |
| `TranslationSession` precisa de uma view SwiftUI ativa | Dificulta traduzir a partir de atalhos em um app de barra de menus | Manter uma view hospedeira permanente; validar na fase 0 |
| Ler o texto selecionado em outros apps exige Acessibilidade e é incompatível com o sandbox | Restringe a distribuição pela Mac App Store | Distribuir fora da loja no MVP; alternativa via menu Serviços e área de transferência |
| Dictionary Services devolve texto sem estrutura e sem escolha de dicionário | Definições mal formatadas ou do dicionário errado | Exibir como texto simples; não depender dele quando a explicação de IA existe |
| Cobertura desigual entre idiomas (OCR, lematização, vozes) | Experiência inconsistente entre pares | `LanguageCapabilities` e degradação suave; tabela de suporte por idioma no README |
| Escopo grande para um projeto de uma pessoa | MVP não termina | Fases utilizáveis sozinhas; a fase 1 já substitui o tradutor atual |

## Decisões

| Tema | Decisão |
|---|---|
| Nome | Verbula |
| Licença | GPL-3.0 |
| Distribuição | GitHub Releases; Mac App Store fora do escopo por enquanto |
| Versão mínima | macOS 15, com os recursos de IA opcionais (macOS 26 e Apple Intelligence) |
| Sincronização | Sem sync; armazenamento só local até existir app para iPhone |
| Algoritmo de revisão | FSRS |
| Idiomas da interface | Português e inglês no lançamento |
| Exportação | Arquivo de texto com tabulações, importável no Anki; pacote `.apkg` fora do MVP |
| Atualizações | Sem verificação nem atualização automática; o usuário baixa novas versões pelo link para as Releases em Ajustes > Sobre (A7). Mantém o requisito de nenhuma chamada de rede |
| Painel de tradução | Painel flutuante centralizado, no estilo do Spotlight, que abre na tela em uso; não é um popover preso ao ícone da barra de menus |
| Fechamento do painel | Fecha com Esc e ao clicar fora; o botão Fixar o mantém aberto ao lado do texto que o usuário está lendo |
| Remover um idioma de estudo | Arquiva por padrão, mantendo as palavras e a fila de revisão; Apagar é uma ação separada, com confirmação |
| Identidade visual | Visual padrão do macOS (SF Pro, materiais e cor de destaque do sistema); só o ícone e uma cor de marca são próprios |

## Próximos passos

- [ ] Iniciar a fase 0: prova técnica das APIs.

