# Stark Bar

App de barra de menus para macOS que mostra o estado dos seus agentes de código como pequenos hologramas: na **Touch Bar** do MacBook Pro, num **HUD flutuante** ou na **barra de menus** (nos Macs sem Touch Bar o app escolhe sozinho uma das duas últimas). Só forma e movimento, sem texto: você vê de relance se cada agente está pensando, trabalhando, esperando por você, terminou ou deu erro.

São cinco agentes, cada um com seu holograma e sua paleta:

| Agente | Holograma | Produto | Como integra | Eventos |
| --- | --- | --- | --- | --- |
| **JARVIS** (dourado, anéis e arcos; espera em azul gelo) | esfera dourada de anéis inclinados | **Claude Code** | HTTP hooks em `~/.claude/settings.json` | 13 |
| **ULTRON** (ciano, orgânico; espera em lilás) | membranas líquidas, teia e poeira | **Cursor** | command hooks em `~/.cursor/hooks.json` | 10 |
| **FRIDAY** (grafite e branco gelado; espera em rosa) | prisma hexagonal com anéis contra-rotativos | **Codex CLI** | command hooks em `~/.codex/hooks.json` ou, como alternativa, `notify` em `~/.codex/config.toml` (só fim de turno) | 10 |
| **EDITH** (violeta e azul; espera em âmbar) | estrela de quatro pontas com duas órbitas e partículas | **Gemini CLI** | command hooks em `~/.gemini/settings.json` | 7 |
| **Vision** (verde-azulado; espera em amarelo) | anel duplo, satélites e a pedra da mente | **GitHub Copilot CLI** | command hooks em `~/.copilot/hooks/starkbar.json` | 11 |

> **Aviso.** Projeto independente, sem afiliação, patrocínio ou aprovação da Marvel, da Anthropic, da Cursor (Anysphere), da OpenAI, do Google, da GitHub ou da Microsoft. JARVIS, ULTRON, FRIDAY, EDITH e Vision são personagens da Marvel; Claude Code, Cursor, Codex CLI, Gemini CLI e GitHub Copilot CLI são produtos dos respectivos donos.
>
> A apresentação na Touch Bar com outro app em primeiro plano usa **APIs privadas** do macOS (`DFRFoundation` e seletores de `NSTouchBar`). Elas não são documentadas, **podem quebrar a cada versão do macOS** e **não servem para a Mac App Store**. Sem elas, o app cai para o `NSTouchBar` público (só aparece com o app em primeiro plano) ou para o HUD e a barra de menus.

## Status do projeto

Versão **0.3.0**, em desenvolvimento ativo e **experimental**. Só roda no macOS (não há versão para Linux nem Windows). No ambiente de referência só o Claude Code está instalado; **Codex CLI, Gemini CLI e Copilot CLI foram validados apenas com fixtures** baseadas na documentação oficial, não com as CLIs reais. Veja [Status de validação em hardware](#status-de-validação-em-hardware), [Limitações](#limitações) e o [roadmap](Documentation/ROADMAP.md).

## O que cada animação significa

Só aparecem os agentes com atividade (ou, se você preferir, os ociosos esmaecidos). Sem trabalho em andamento, a Touch Bar nativa volta.

| O que você vê | Significa |
| --- | --- |
| Anéis girando devagar, núcleo "respirando" (na cor ativa do agente) | **Pensando**: o agente está raciocinando |
| Anéis rápidos e uma onda curta a cada ferramenta | **Trabalhando**: executando ferramentas |
| Anéis parados e ondas saindo do núcleo, na cor de espera do agente | **Esperando você**: pede permissão ou resposta |
| Ondas mais rápidas, halo mais forte e um anel extra de escalada, em dois degraus (a partir de 15 s e de 45 s) | **Urgência da espera**: você está demorando a responder |
| Anel que se fecha, brilho e um check verde | **Concluído** (some depois de ~4 s) |
| Anéis tremendo, núcleo piscando e um X vermelho | **Erro** no turno (some depois de ~5 s) |
| Tremor curto com clarão vermelho/âmbar, e o holograma volta ao que era | **Falha de ferramenta**: uma ferramenta falhou, mas o turno continua |
| Pontos luminosos orbitando, um por subagente ativo (até 4; com mais, o quarto fica maior) | **Satélites de subagentes** |
| Nenhum holograma; a Touch Bar normal | **Inativo**: nada acontecendo |

Com vários agentes ativos, os efeitos multiagente ajudam a ver quem importa: o agente ativo ganha destaque e os ociosos esmaecem, quem está esperando ou deu erro ganha um halo de alerta pulsante, uma transição de estado solta um pulso, um selo numérico aparece quando há várias sessões ou subagentes, e um arco de energia liga hologramas vizinhos ativos. A intensidade é ajustável (0 a 100%). Com *Reduzir Movimento* ligado no macOS, os efeitos viram fades e as cores continuam dizendo o estado. Detalhes em [Documentation/TOUCHBAR.md](Documentation/TOUCHBAR.md).

## Requisitos

- **macOS 13 ou superior**. A Touch Bar é opcional: Mac com Touch Bar (MacBook Pro 2016 a 2022) usa a barra; os demais usam o HUD flutuante ou a barra de menus.
- Pelo menos um dos agentes: **Claude Code**, **Cursor**, **Codex CLI**, **Gemini CLI** ou **GitHub Copilot CLI**.
- Só para compilar: Xcode 16 ou superior (ou as Command Line Tools) com Swift 6 (veja [Desenvolvimento](#desenvolvimento)).
- Os encaminhadores de eventos usam `/usr/bin/python3` e `/usr/bin/curl`, que já vêm no macOS.

Ambiente de referência: MacBook Pro Intel com Touch Bar, macOS 26, SIP habilitado.

## Instalação

1. Baixe o `StarkBar-<versão>.dmg` (ou o `.zip`) na página de [Releases](https://github.com/juliomonteiiro/starkBar/releases) do repositório, abra e arraste **StarkBar.app** para **Aplicativos**. Ainda não há release publicada: até lá, compile pelo código (veja [Desenvolvimento](#desenvolvimento)).
2. Abra o app. Ele vive na barra de menus e o **Guia de início** abre sozinho.
3. Siga o guia: instale os hooks dos agentes que você usa e, se quiser, ligue **Abrir ao iniciar sessão**. Tudo é feito pelo app, com a sua confirmação.

Não há script para rodar: instalar hooks, abrir ao iniciar sessão, diagnóstico e desinstalação ficam dentro do app.

### Primeira abertura (app não notarizado)

O pacote **não é assinado com Developer ID nem notarizado**, então o macOS bloqueia o app baixado na primeira abertura. Libere uma vez, de um destes jeitos:

- clique com o botão direito no app > **Abrir** > **Abrir**; ou
- no macOS 15 ou superior, tente abrir e vá em **Ajustes do Sistema > Privacidade e Segurança > Abrir Mesmo Assim**; ou
- no Terminal: `xattr -dr com.apple.quarantine /Applications/StarkBar.app`

A notarização é um passo futuro ([Documentation/RELEASING.md](Documentation/RELEASING.md)). Confira o checksum com `shasum -a 256 -c StarkBar-<versão>.dmg.sha256`.

### Desenvolvimento

Só para quem compila (Xcode 16 ou superior, ou as Command Line Tools, com Swift 6). Um único script:

```bash
git clone https://github.com/juliomonteiiro/starkBar.git && cd starkBar
Scripts/dev.sh build       # monta build/StarkBar.app
Scripts/dev.sh run         # compila (debug) e abre o app
Scripts/dev.sh package     # build/StarkBar-<versão>.dmg e .zip, com .sha256
Scripts/dev.sh simulate codex PermissionRequest
Scripts/dev.sh renders     # capturas de conferência (opt-in)
Scripts/dev.sh check       # política de código sem comentários
```

`Scripts/dev.sh --help` lista as opções. Detalhes em [CONTRIBUTING.md](CONTRIBUTING.md).

## Primeiros passos

1. **Abra o Stark Bar.** Ele vive na barra de menus (ícone com um anel dourado e um ponto azul) e não aparece no Dock.
2. Na primeira abertura o **Guia de início** abre sozinho (depois: ícone da barra de menus > **Guia de início…**). Ele mostra o estado ao vivo da Touch Bar (ou do HUD, se o Mac não tiver Touch Bar) e dos hooks, com **Instalar…** para cada agente: você vê o que será alterado e confirma; uma cópia dos arquivos é salva antes. Há também uma demonstração com todos os estados.
3. **Reinicie as sessões abertas** dos agentes. Elas só passam a enviar eventos depois de reiniciar.
4. **Codex CLI:** abra o Codex e rode `/hooks` para confiar nos hooks do Stark Bar. O Codex só executa hooks revisados e aprovados, e pede nova aprovação sempre que eles mudam (por exemplo, ao trocar a porta). O Stark Bar nunca usa `--dangerously-bypass-hook-trust`.
5. Trabalhe normalmente: o holograma aparece quando o agente começa a agir.

Nada é instalado sem a sua confirmação. O ícone ganha um pontinho laranja e o menu oferece **Instalar hooks…** quando os hooks faltam ou estão desatualizados (porta, encaminhador ou `notify` do Codex), e um pontinho vermelho com **Mudar porta…** se o servidor local não conseguiu subir.

## Configuração por agente

Cada agente tem seu **modo de integração** (Preferências), para você escolher como ele envia eventos ao Stark Bar:

| Modo | O que faz | Disponível para |
| --- | --- | --- |
| **Hooks da CLI** (padrão) | instala os hooks oficiais do agente | todos |
| **Comando alternativo** | o Codex usa a chave `notify` do `config.toml` (só avisa o fim de cada turno: sem ferramentas, permissões nem subagentes) | Codex |
| **Extensão de IDE** | ponto de extensão; ainda sem instalador | nenhum agente hoje |
| **Manual (desligado)** | remove o que o Stark Bar instalou; você mesmo envia os eventos, se quiser | todos |

Detalhes que valem a pena saber:

- **Claude Code:** HTTP hooks locais; o `Interrupt` (Esc) exige o Claude Code 2.1.335 ou superior.
- **Cursor:** command hooks; o subagente de saída não traz identificador.
- **Codex CLI:** `~/.codex/hooks.json` com command hooks. Confiar neles em `/hooks` é obrigatório. No modo `notify`, o Stark Bar **nunca sobrescreve** um `notify` de terceiros: se já houver um, ele avisa e não grava nada.
- **Gemini CLI:** `~/.gemini/settings.json`; o stdout do hook é só JSON (`{}`), como o Gemini exige. Um `settings.json` com comentários não é JSON estrito, e a instalação aborta sem alterá-lo.
- **Copilot CLI:** só handlers `command`, num arquivo próprio (`~/.copilot/hooks/starkbar.json`); nunca toca em `.github/hooks`, `settings.json` do Copilot nem em arquivos de outros hooks.

Hooks de terceiros são preservados, e cada arquivo editado recebe um backup antes. Os formatos, eventos e limitações de cada CLI estão em [Documentation/REFERENCE.md](Documentation/REFERENCE.md).

## Onde os hologramas aparecem

Preferências > Comportamento > **Onde mostrar**:

| Superfície | Como é |
| --- | --- |
| **Touch Bar** | a barra global, com o Control Strip preservado |
| **HUD flutuante** | painel pequeno que não rouba o foco, em todos os Spaces, arrastável; posição (seis âncoras) e tamanho (pequeno, médio, grande) ajustáveis; botão direito > **Ocultar HUD** |
| **Barra de menus** | um item com um ponto por agente e a contagem de ativos; o menu lista cada agente, seu estado e as ações |
| **Automático** (padrão) | Touch Bar se o Mac a tiver e a integração global estiver disponível; senão, o HUD flutuante |

Se você pedir a Touch Bar e ela não estiver utilizável, o app cai para o HUD, e o Diagnóstico mostra o motivo. O item **Ocultar HUD** / **Mostrar HUD** do menu do ícone (⌥⌘H) alterna a visibilidade do HUD.

Com cinco agentes ativos ao mesmo tempo, a Touch Bar comprime os hologramas para caber (slots de 26,5 pt). Na aba Comportamento você escolhe se aparecem **todos** ou só os **N** mais importantes (1 a 8), por **urgência** (espera, erro, trabalho, recente), **ordem fixa** ou **mais recente**, **fixa** agentes na barra e decide se os ociosos ficam esmaecidos ou ocultos.

## Ações ao tocar

Tocar num holograma (Touch Bar) ou clicar nele (HUD e barra de menus) faz o que você configurar **para cada agente** (Preferências > Toque):

| Ação | O que faz |
| --- | --- |
| Focar o app do agente | ativa o app escolhido (padrão: Cursor para o ULTRON, Terminal para os demais); abre se estiver fechado |
| Abrir a pasta da sessão | abre no app escolhido a pasta (`cwd`) da sessão mais recente; sem pasta conhecida, só foca o app |
| Abrir as Preferências do agente | vai direto ao painel Assistentes |
| Abrir o Diagnóstico | abre a janela de diagnóstico |
| Copiar resumo | copia uma linha com o estado do agente |
| Silenciar ou reativar avisos | alterna os alertas daquele agente |
| Pausar ou retomar o agente | enquanto pausado, os eventos do agente são ignorados |
| Abrir um endereço | abre uma URL `http` ou `https` |
| Rodar um atalho | executa um atalho do app Atalhos pelo nome |

O padrão é não fazer nada.

## Como saber se está funcionando

- Menu do ícone > **Demonstrar assistentes** toca todos os estados dos agentes ligados.
- Menu do ícone > **Abrir diagnóstico** mostra o estado geral em uma frase, a superfície ativa, o servidor, os hooks dos cinco agentes e os últimos eventos recebidos (só metadados). Se algo estiver errado, ele diz a causa provável e a ação sugerida.
- No Terminal: `curl -s http://127.0.0.1:53777/health` responde se o servidor local está no ar, e o próprio app mostra o relatório em **Abrir diagnóstico** (com **Copiar relatório**).
- Para simular um evento de qualquer agente: `Scripts/dev.sh simulate codex PermissionRequest` (aceita `claude`, `cursor`, `codex`, `gemini` e `copilot`).

## Solução de problemas

| Problema | O que fazer |
| --- | --- |
| Nada aparece | O holograma só aparece enquanto um agente está ativo. Rode **Demonstrar assistentes**; se aparecer, falta instalar os hooks ou reiniciar as sessões. Veja o **Diagnóstico** |
| O Codex não reage | Abra o Codex e confie nos hooks com `/hooks` (de novo depois de trocar a porta ou reinstalar) |
| Toquei no **X** da Touch Bar e ela sumiu | O app a reapresenta em poucos segundos. Para trazê-la na hora: menu do ícone > **Mostrar na Touch Bar** (⌘T). O X é do sistema e o app não consegue escondê-lo |
| Os eventos não chegam | Reinstale os hooks (Guia de início ou Preferências > Hooks), reinicie as sessões do agente e confira o **Diagnóstico**. Para simular: `Scripts/dev.sh simulate claude Stop` |
| Porta ocupada | O menu mostra a causa e **Mudar porta…** (Preferências > Avançado). Depois de mudar a porta, reinstale os hooks (e confie neles de novo no Codex) |
| "Não é possível abrir, desenvolvedor não verificado" | Gatekeeper: veja [Primeira abertura](#primeira-abertura-app-não-notarizado) |
| **Abrir ao iniciar sessão** não pega | Confira em Ajustes do Sistema > Geral > Itens de Início e Extensões. Com assinatura ad hoc o macOS pode pedir aprovação ali |
| Pontinho laranja no ícone | Hooks ausentes ou desatualizados: menu > **Instalar hooks…** (ou **Reinstalar hooks…**) |
| Pontinho vermelho no ícone | O servidor local não subiu (em geral, porta ocupada): menu > **Mudar porta…** |

## Configurações

Menu do ícone > **Preferências…** (⌘,). As mudanças valem na hora.

| Painel | O que ajusta |
| --- | --- |
| Assistentes | liga ou desliga cada agente, nome, cor de destaque, avisos e modo de integração |
| Aparência | brilho, tamanho e ordem dos hologramas |
| Comportamento | feedback de concluído (4,2 s) e de erro (5 s), limiares de urgência (15 s e 45 s), movimento, barra e prioridade, intensidade dos efeitos, onde mostrar (superfície, posição e tamanho do HUD) e a recuperação da Touch Bar |
| Toque | a ação de cada agente (veja acima), o app, o endereço ou o atalho que ela usa e "abrir se fechado" |
| Hooks | instalar, reinstalar ou remover por agente, com pré-visualização |
| Avançado | porta do servidor (53777), tempos de sessão, abrir ao iniciar sessão, log, exportar e importar, restaurar padrões e **Desinstalar…** |

Detalhes e padrões em [Documentation/REFERENCE.md](Documentation/REFERENCE.md).

## Privacidade e segurança

- Tudo roda no seu Mac. O servidor escuta **só em `127.0.0.1`** (localhost); nada sai da máquina, não há conta nem telemetria.
- O app recebe **só metadados** dos agentes (evento, sessão, nome da ferramenta, tipo de falha e a pasta da sessão, só o caminho). O encaminhador usa uma lista fechada de campos: **nunca envia prompt, resposta, comando nem `tool_input`/`tool_response`**. O app não lê terminal, prompt nem arquivos.
- Os hooks são os oficiais de cada agente e só são instalados com a sua confirmação, com backup antes de qualquer alteração. Hooks e `notify` de terceiros nunca são sobrescritos.
- Atalhos e endereços de toque não passam por shell: o atalho roda `/usr/bin/shortcuts run <nome>` sem interpolação.

Modelo de ameaça completo e como reportar problemas: [SECURITY.md](SECURITY.md).

## Status de validação em hardware

O ambiente de referência é um MacBook Pro Intel com Touch Bar, macOS 26 e SIP ligado, e só o Claude Code está instalado nele.

- **Validado na máquina de referência:** JARVIS e ULTRON na Touch Bar (estados, glitch, urgência, satélites, Reduzir Movimento, recuperação da barra).
- **Ainda não validado em hardware** (testes automáticos cobrem a lógica, mas não substituem a barra real): os hologramas definitivos de FRIDAY, EDITH e Vision; cinco agentes juntos na largura da Touch Bar; os efeitos multiagente; o toque por agente na barra global; o HUD e a barra de menus em Mac sem Touch Bar; e os hooks reais de Codex, Gemini e Copilot (os adaptadores foram feitos contra a documentação oficial e fixtures, não contra as CLIs instaladas). A lista de conferência está em [Documentation/TOUCHBAR.md](Documentation/TOUCHBAR.md).

## Desinstalar

Pelo próprio app: ícone da barra de menus > **Desinstalar Stark Bar…** (ou Preferências > Avançado > **Desinstalar…**). O app mostra o que será removido e pede confirmação:

- os hooks do Stark Bar de Claude Code, Cursor, Codex CLI (inclui a chave `notify`, só se for do Stark Bar), Gemini CLI e Copilot CLI, com backup antes; hooks de terceiros são preservados;
- o item **Abrir ao iniciar sessão**;
- as preferências (há a opção **Manter minhas preferências**) e os logs.

No fim o app se despede e encerra. Depois, arraste **StarkBar.app** de Aplicativos para o Lixo (a despedida tem **Mostrar no Finder**). Os backups dos hooks ficam em `~/Library/Application Support/StarkBar/backups` e podem ser apagados à mão.

Para remover só os hooks, mantendo o app: Preferências > Hooks > **Remover…**.

## Para quem quer contribuir

Veja o [CONTRIBUTING.md](CONTRIBUTING.md) (compilar, testar, regras do código e como adicionar um agente) e a pasta [Documentation/](Documentation/): [referência de uso](Documentation/REFERENCE.md), [arquitetura](Documentation/ARCHITECTURE.md), [Touch Bar](Documentation/TOUCHBAR.md), [roadmap](Documentation/ROADMAP.md) e [releasing](Documentation/RELEASING.md). Também: [Changelog](CHANGELOG.md), [Segurança](SECURITY.md) e [Código de conduta](CODE_OF_CONDUCT.md).

## Limitações

- Touch Bar global por APIs privadas: experimental e sujeita a quebra a cada versão do macOS. O **X** do sistema fecha a barra e não dá para escondê-lo (a função que o controlaria é vazia no macOS de referência); a reapresentação automática cobre isso.
- Só macOS. O núcleo (estado, sessões, parser, catálogo de agentes) só usa Foundation e o contato com a plataforma fica atrás de interfaces pequenas, mas **não há versão para Linux nem Windows**.
- Outros agentes (Aider, Windsurf) e extensões de IDE estão no [roadmap](Documentation/ROADMAP.md), não no app.
- A interface do app está em português do Brasil.
- `build/` e `.build/` contêm caminhos absolutos da máquina de compilação; distribua só os pacotes gerados por `Scripts/dev.sh package`.
- Sem assinatura Developer ID nem notarização por enquanto.

## Licença

A definir. Enquanto isso, nenhuma licença de uso, cópia ou redistribuição é concedida.
