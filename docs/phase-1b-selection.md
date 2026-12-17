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
