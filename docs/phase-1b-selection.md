# Fase 1b: traduzir a seleção (⌃⌥S) por app

Resultado do ⌃⌥S com texto selecionado em cada app (plano `.specs/features/phase-1b-select-capture/plan.md`, criterion 7; issue #4). O `SelectionReader` tenta primeiro a Acessibilidade (`kAXSelectedTextAttribute`) e, se ela não devolve texto, envia ⌘C ao app e restaura a área de transferência. A coluna "Caminho" diz qual dos dois trouxe o texto, quando dá para saber (por exemplo, a área de transferência muda de `changeCount` só no caminho do ⌘C).

**Ambiente:** a preencher (data, versão do macOS, build do Verbula Dev assinado com "Apple Development").

| App | Texto aparece no P1? | Caminho (AX ou ⌘C) | Área de transferência restaurada? | Observações |
| --- | --- | --- | --- | --- |
| Safari | pendente | pendente | pendente | |
| TextEdit | pendente | pendente | pendente | |
| Mail | pendente | pendente | pendente | |
| Notas | pendente | pendente | pendente | |
| Terminal | pendente | pendente | pendente | |
| Orca (Electron, no lugar de VS Code e Slack, Q23) | pendente | pendente | pendente | A AX falhou no Orca nos testes do plano (-25204); espera-se o ⌘C |
| VS Code | não verificado — app ausente neste Mac | | | Q23 |
| Slack | não verificado — app ausente neste Mac | | | Q23 |

## Como testar cada app

1. Copie algo conhecido para a área de transferência (por exemplo, uma imagem e depois um texto no TextEdit, para ter dois itens).
2. Selecione um trecho no app e aperte ⌃⌥S.
3. Confira: o P1 abre com o trecho e traduz na hora; o app continua ativo; ⌘V em outro lugar cola o que estava antes (não o trecho).
4. Feche o P1 (Esc) e confira no Histórico (J4) a origem "Seleção" e o nome do app.

## Serviços

Serviços › "Traduzir com Verbula" (plano 1b, criteria 12-14, door 2). A entrada vem de `Config/Info.plist` (`NSServices`, mesclado ao Info.plist gerado); `NSPortName` é `$(PRODUCT_NAME)`: "Verbula Dev" no Debug, "Verbula" no Release (D1). Não pede Acessibilidade: o texto chega pelo pasteboard do serviço.

- **Registro:** o build do Xcode já registra o app no LaunchServices, e o app chama `NSUpdateDynamicServices()` ao abrir. Conferir com `/System/Library/CoreServices/pbs -dump | grep -A12 "Verbula Dev"`. Em 2026-12-17 (macOS 27.2, Debug em `/tmp/vb-s2-dd`), a entrada apareceu logo depois do build, e `NSPerformService("Traduzir com Verbula", …)` devolveu `true` e abriu o P1.
- **Se o item não aparecer no menu:** rodar `/System/Library/CoreServices/pbs -update` e reabrir o app de origem (Safari e TextEdit leem a lista de Serviços ao abrir). Ajustes do Sistema › Teclado › Atalhos de Teclado › Serviços › Texto precisa estar com "Traduzir com Verbula" marcado.
- **Debug e Release juntos:** com os dois builds registrados, aparecem dois itens com o mesmo título e o sistema escolhe um deles (num teste, o `NSPerformService` abriu o Release). Para testar o Debug, apague o `Verbula.app` de Release que estiver fora de uso e rode `pbs -update`.
- **App de origem:** o Verbula guarda o último app ativo antes dele enquanto roda. Se o Serviços abrir o Verbula (app fechado), o registro fica sem app ("Seleção · <data>").

### Roteiro manual S2

1. Rodar o Debug ("Verbula Dev"). No Safari, selecionar um trecho › menu Safari › Serviços › "Traduzir com Verbula": o P1 abre com o trecho e traduz na hora (criterion 12). Nenhum pedido de Acessibilidade.
2. Esc: o Safari volta a ficar ativo, com o foco na mesma janela (criterion 13). Repetir fechando com ⌘↩ e com clique fora.
3. Histórico (J4): o registro mostra "Seleção · Safari".
4. Com o P1 aberto com uma tradução, usar o Serviços de novo no TextEdit: a tradução anterior vai para o histórico e o P1 troca o texto (D5).
5. Com a janela principal (J4) aberta, usar o Serviços e fechar o P1: o Verbula não se esconde (a janela continua visível).
6. ⌃⌥T e ⌃⌥S, Esc: o foco volta como na 1a (o app continua ativo, sem esconder).
7. Sair do Verbula; no TextEdit, Serviços › "Traduzir com Verbula": o app abre, mostra o P1, e o Esc devolve o TextEdit; o registro fica "Seleção · <data>" sem app.
8. Depois de um Esc pelo Serviços, ⌃⌥T: o P1 aparece normalmente (o app escondido é reexibido sem ativar).
