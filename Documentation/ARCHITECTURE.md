# Arquitetura

O Stark Bar recebe eventos dos hooks oficiais de cinco agentes (Claude Code, Cursor, Codex CLI, Gemini CLI e Copilot CLI) num servidor HTTP local, mantém uma máquina de estados por sessão e desenha um holograma em Core Animation por agente (JARVIS, ULTRON, FRIDAY, EDITH e Vision) na Touch Bar, no HUD flutuante ou na barra de menus. Este documento descreve o fluxo, as peças e as convenções do código; o significado visual de cada animação está em [TOUCHBAR.md](TOUCHBAR.md) e as regras para contribuir, em [CONTRIBUTING.md](../CONTRIBUTING.md).

## Princípios

- Só hooks oficiais. O app nunca lê prompt, comando ou terminal; encaminha apenas metadados fechados (evento, sessão, ferramenta, tipo de notificação, tipo de falha, interrupção, identificador opaco de subagente).
- O servidor HTTP escuta só em `127.0.0.1`.
- O SIP continua ligado e nenhuma área protegida do sistema é alterada. O Control Strip é preservado.
- As APIs privadas da Touch Bar ficam isoladas em `Sources/StarkBarCore/Integration`.
- Antes de alterar a configuração de qualquer agente (`~/.claude`, `~/.cursor`, `~/.codex`, `~/.gemini`, `~/.copilot`) há backup, nada é sobrescrito em silêncio e a instalação só acontece por ação explícita do usuário.
- A Touch Bar mostra só forma e movimento, sem texto de estado, e respeita Reduzir Movimento.
- Valores configuráveis ficam em `StarkBarPreferences`, sem números mágicos espalhados.
- Textos da interface em português do Brasil, centralizados em `Strings`.
- O núcleo (estado, sessões, hooks, catálogo e preferências) só importa `Foundation`; AppKit, Network e as APIs privadas ficam na camada de plataforma (veja [Portabilidade](#portabilidade)).
- O código não tem comentários (veja [Convenções do código](#convenções-do-código)).

## Módulos

```text
Sources/StarkBar/main.swift
Sources/StarkBarCore/
  App/                 ciclo de vida, coordenação, janela de preferências (`App/Preferences/`, `App/UI/`) e painel de diagnóstico (`App/Diagnostics/`)
  Agents/              `AgentCatalog` (um `AgentDefinition` por agente), `AgentAdapter`, `IntegrationMode`, `AgentModeInstaller` e `Adapters/` (Claude Code, Cursor, Codex, Gemini, Copilot, simulador e o instalador do `notify` do Codex)
  Core/                configuração, preferências persistentes (inclui `StatsPreferences`) e logs
  Stats/               núcleo portável das estatísticas: `SystemMetric`, `MetricReading`, `MetricsSnapshot`, `MetricsHistory`, `ThresholdPolicy`, formatação (só Foundation)
  Diagnostics/         ambiente, disponibilidade da Touch Bar (`TouchBarAvailability`, `PresentationMode`) e relatório de compatibilidade
  TouchBar/            hologramas por agente (`JarvisRig`, `UltronRig`, `FridayRig`, `EdithRig`, `VisionRig`), faixas por agente, `BarSlotLayout`, efeitos multiagente, NSTouchBar público e fallback; `Stats/` com os medidores (anéis e barras) e o item de estatísticas
  Integration/         ponte isolada de APIs privadas e abertura no login (SMAppService); `Metrics/` com os amostradores macOS e o hub `SystemMetricsSampler`
  Server/              HTTP em 127.0.0.1
  Session/             sessões e prioridade de exibição
  State/               máquina de estados
  Hooks/               pré-visualização, instalação, remoção, modos de integração e parser de eventos
Tests/StarkBarTests/   testes; TestSupport/ com dublês e helpers
```

## Fluxo

```text
Claude Code HTTP hook ──────────────┐
Cursor, Codex, Gemini, Copilot      ├─> LocalHTTPServer (/v1/hooks/<agente>)
  command hook ─> encaminhador ─────┘         │
                                              v
                                       HookEventParser (AgentAdapter)
                                              │
                                              v
                                SessionManager ── StateMachine
                                              │ uma faixa por agente (cinco)
                                              v
                                 AssistantCoordinator ── LaneSelector
                                              │
                                              v
                                  PresentationRouter
                                              │
              ┌───────────────────────────────┼───────────────────────────────┐
              v                               v                               v
      TouchBarSurface                FloatingHUDController            MenuBarPresenter
 (NSTouchBar + ponte global)      (NSPanel flutuante)             (item de status e menu)
```

Só o Claude Code oferece HTTP hooks no formato que o app consome. Para os outros quatro, um único script local (`Resources/starkbar-forward-event.sh <agente>`) lê o JSON do hook, descarta prompt, comando e respostas, e posta só metadados da lista fechada na rota do agente. O Codex também pode entregar o fim de turno pelo `notify` (`--notify <json>`).

## Servidor

O listener usa Network.framework e fica restrito a `127.0.0.1:53777`.

- `GET /health`
- `POST /v1/hooks/claude`
- `POST /v1/hooks/cursor`
- `POST /v1/hooks/codex`
- `POST /v1/hooks/gemini`
- `POST /v1/hooks/copilot`
- `POST /v1/events` (simulador de desenvolvimento; exige os mesmos cabeçalhos dos hooks)

Validação (`HTTPRequest` e `RequestValidator`), nesta ordem: análise HTTP, método, caminho, `Origin`, `Host`, cabeçalho do hook, `Content-Type`, tamanho e JSON.

- Análise: cabeçalho de no máximo 8 KB (431); `Content-Length` negativo, não numérico, duplicado ou com `Transfer-Encoding` (400); `POST` sem `Content-Length` (411); corpo acima de 2 MB (413). Nenhum valor inválido chega a formar um intervalo de bytes.
- Qualquer `Origin` presente é rejeitado (403), o que bloqueia requisições vindas de páginas web.
- `Host` precisa ser `127.0.0.1:<porta>` ou `localhost:<porta>` (403), contra DNS rebinding.
- Os `POST` exigem `X-StarkBar-Hook: starkbar` (403) e `Content-Type: application/json` (415). O corpo precisa ser um objeto JSON (400).
- Método fora do esperado responde 405 e caminho desconhecido 404.
- Conexão que não completa a requisição em 2 s (prazo total, não reiniciado a cada byte) recebe 408 e é encerrada; acima de 32 conexões simultâneas a nova recebe 503.

`LocalHTTPServer` protege `listener`, estado e callbacks com lock, expõe `state` (`stopped`, `starting`, `running`, `failed`) e o callback `onStateChange`. Se o bind falhar, tenta uma segunda vez depois de 1 s e então publica `failed`; o `AssistantCoordinator` expõe `serverState` e o diagnóstico mostra o motivo.

Compatibilidade: o cabeçalho `X-StarkBar-Hook` é obrigatório. Uma cópia antiga do encaminhador (por exemplo em `~/.cursor/hooks/`) não o envia, então o agente deixa de alimentar o holograma até reinstalar os hooks pela aba Hooks. A pré-visualização e o diagnóstico avisam "instalação desatualizada" quando a cópia do encaminhador, a porta ou os comandos instalados não correspondem aos esperados.

O parser não depende do texto do prompt. `session_id`, `tool_name` e `notification_type` passam por `identifier()` (até 80 caracteres de `A-Z a-z 0-9 - _ . :`); `session_id` inválido rejeita o evento (`invalidSessionID`), os outros dois são descartados, e o nome de evento desconhecido que chega ao log é trocado por `invalid` se tiver caracteres fora do conjunto, o que impede quebras de linha em logs. `Interrupt` e `PostToolUseFailure`/`postToolUseFailure` com `is_interrupt` viram `turnAborted` (idle); `StopFailure` continua `turnFailed`; `afterAgentThought` do Cursor vira `thinkingTick`. Eventos duplicados na mesma janela curta são ignorados. Cada agente forma uma faixa. Dentro da faixa, a sessão em espera tem prioridade, depois o feedback de fim ou erro, depois o trabalho em andamento. Sessão encerrada não esconde outra sessão ainda ativa.

## Sinais por movimento

```text
hook -> HookEventParser -> AssistantEvent (toolFailed, subagentStarted/Stopped, subagentID)
     -> SessionManager -> AgentSession (waitingSince, SubagentTracker)
     -> LaneBuilder -> AgentLane (subagentCount, urgency)
     -> TouchBarStatusView -> HologramView (apply(state:urgency:), apply(subagentCount:), glitch())
```

- `toolFailed` é pulso: `StateMachine` mantém o estado (waiting vira thinking). O `AssistantCoordinator` chama `glitchFailure(for:)`; o desenho fica em `GlitchEffect`.
- `AgentSession.waitingSince` guarda o início da espera (o mais antigo vence). `LaneBuilder` converte o tempo, injetado por `now`, em `WaitUrgency` usando `WaitUrgencyThresholds` (de `StarkBarPreferences`). `UrgencyClock` agenda a próxima mudança de degrau (`SessionManager.secondsUntilNextUrgencyChange`). Agendamentos usam `DelayedTask` (`Task` + `Task.sleep`, token de geração e `Task.isCancelled`), então um disparo já em voo não executa depois de `cancel()` ou de um novo `schedule`.
- `SubagentTracker` guarda identificadores (idempotente) e um contador anônimo, limitado, nunca negativo. Stop sem identificador só conta na sessão do evento e remove primeiro o contador anônimo, depois o identificador iniciado há mais tempo (ordem determinística). Eventos de subagente com identificador são deduplicados por (agente, sessão, tipo, identificador) na janela curta; os anônimos não, porque não se distinguem de paralelos reais. Zera no fim do turno, da sessão e por expiração.
- `SatelliteField` (`@MainActor`) desenha até 4 satélites em órbita própria, com o ponto desenhado uma vez e escalado; `MascotAnimationProfile+Urgency` ajusta ondas, pulso e halo por degrau; `HologramAnimations` reúne as animações Core Animation reutilizáveis.
- `DemoScript` descreve a demonstração do menu, com espera simulada por eventos com horário no passado.

## Sessões e expiração

Ciclo de vida de uma sessão (estados de `AssistantState`; os rótulos são os sinais de `AssistantEventKind` e os tempos, os padrões):

```mermaid
stateDiagram-v2
  [*] --> inactive
  inactive --> idle: sessionStart
  inactive --> thinking: promptSubmitted
  idle --> thinking: promptSubmitted
  thinking --> working: toolStarted
  working --> thinking: toolFinished
  thinking --> waiting: permissionRequested
  working --> waiting: permissionRequested
  waiting --> thinking: toolFinished ou toolFailed
  thinking --> completed: turnCompleted
  working --> completed: turnCompleted
  thinking --> error: turnFailed
  working --> error: turnFailed
  thinking --> idle: turnAborted
  working --> idle: turnAborted
  waiting --> idle: turnAborted
  completed --> idle: feedback de 4,2 s
  error --> idle: feedback de 5 s
  thinking --> idle: sem sinal por 10 min
  working --> idle: sem sinal por 10 min
  waiting --> idle: pedido órfão por 5 min
  idle --> inactive: sem sinal por 30 min
  idle --> inactive: sessionEnded
  inactive --> [*]: removida após 5 min
```

- `StateMachine.accepts(_:in:)` decide se um evento vale para o estado atual da sessão (regras de eventos tardios em `TOUCHBAR.md`); `nextState` calcula o novo estado. Uma sessão ausente conta como inativa.
- `SessionTimeouts` reúne os tempos que não são preferência: janela de deduplicação (0,35 s), timeout do `waiting` órfão (5 min), janela da ferramenta em curso (30 min), retenção de sessões inativas (5 min), limite de sessões (64) e intervalo de conferência (20 s). Inatividade (30 min) e trabalho parado (10 min) continuam em `StarkBarPreferences`.
- `AgentSession.toolInFlight` fica verdadeiro de `toolStarted` até `toolFinished`, `toolFailed`, novo prompt ou fim do turno, e amplia as janelas de trabalho e de inatividade.
- `SessionManager` expira sessões a cada leitura. Como leituras como `snapshot(now:)` não atualizam a UI, ele guarda que houve expiração ainda não informada; `reconcileExpirations(now:)` devolve um snapshot uma única vez quando algo mudou, e o `AssistantCoordinator` (timer de 20 s) faz `refreshPresentation` e `onChange`.
- A poda remove sessões inativas depois da retenção (`AgentSession.inactiveSince`) e, acima de 64 sessões, descarta primeiro as de menor prioridade e mais antigas. A ordenação do snapshot desempata pela chave `fonte:sessão`.

## Catálogo de agentes

`AgentCatalog` (`Agents/`) é a fonte única do que é um agente. `MascotKind` (`jarvis`, `ultron`, `friday`, `edith`, `vision`, nessa ordem padrão) e `AgentSource` (`claudeCode`, `cursor`, `codex`, `gemini`, `copilot`, `simulator`) são enums fechados, ligados por `MascotKind.source` e `AgentSource.mascot`. Cada `AgentDefinition` traz fonte, mascote, nome, produto ("Claude Code", "Cursor", "Codex CLI", "Gemini CLI", "Copilot CLI"), rota HTTP (`/v1/hooks/<id>`; `claude` e `cursor` preservadas), versão testada declarada, `AgentPalette` (ativo, espera e satélite), símbolo SF e o `AgentAdapter`.

`AgentAdapter` (protocolo) concentra o que muda por agente: `eventKind(from:)` (nome do evento para `AssistantEventKind`), `installedEvents`, `installation(in:)` e `installation(for:in:)` (`AgentInstallation`: arquivo de configuração, `HookTarget`, encaminhador, raiz e texto da pré-visualização), `supportedModes` e `refinedKind(_:in:)` (ajuste por payload, por exemplo o Copilot com `recoverable` e o Gemini com `tool_failed`). Os cinco adaptadores reais são `ClaudeCodeAdapter`, `CursorAdapter`, `CodexAdapter`, `GeminiAdapter` e `CopilotAdapter`; `SimulatorAdapter` atende `/v1/events`. Um agente novo entra como mais um adaptador real no `AgentCatalog`; o protocolo `PendingAgentAdapter` foi removido por não ter uso.

Modos de integração: `IntegrationMode` (`cliHooks`, `alternativeCommand`, `ideExtension`, `manual`) é escolhido por agente em `AgentPreferences.integrationMode` e limitado por `supportedModes` do adaptador. `AgentModeInstaller` e `ModeInstallerProviding` permitem a um adaptador trazer o próprio instalador de um modo; hoje só o `CodexAdapter` o faz (`CodexNotifyInstaller` e `CodexNotifyDocument`, que editam `notify` em `~/.codex/config.toml` com o marcador `# starkbar:notify`, recusam sobrescrever um `notify` de terceiros e fazem backup). `ideExtension` é só um ponto de extensão: nenhum adaptador o oferece e o app responde "em breve". `HookConfigurationManager+Modes` ativa, desativa e pré-visualiza por modo (`activate(_:for:)`, `integrationSummary`).

Consumidores: `RequestValidator` resolve a rota por `AgentCatalog.source(forRoute:)` (rota desconhecida é 404); `HookEventParser` delega `eventKind` ao adaptador e lê o `cwd` do payload como caminho validado (`workingDirectory`, que alimenta a ação "abrir pasta da sessão"); `HookConfigurationManager`, `HookInstallPreview` e `HookTargetStatus` trabalham por `AgentSource` (`install`/`uninstall`/`status`; o padrão é `AgentCatalog.installableSourceSet`; quem não tem instalador lança `HookConfigurationError.notSupportedYet` antes de gravar qualquer coisa). As listas da interface (Assistentes, Aparência, prévia, simulador, Diagnóstico, guia, aba Hooks) derivam de `MascotKind.allCases` e do catálogo.

Seleção de faixas: `LaneBuilder` produz cinco lanes (com `lastActivityAt`). `LaneSelector` (`State/`, puro) aplica `BarPreferences` por `BarSelectionPolicy`: modo (`todos` ou `limitar` de 1 a 8), critério (urgência, ordem fixa ou mais recente), agentes fixados e ociosos esmaecidos ou ocultos; no critério de urgência a ordem é espera, erro, trabalhando, pensando e o resto, depois atividade mais recente e a ordem escolhida. `BarSlotLayout` calcula lado e espaço dos hologramas a partir da contagem (orçamento de 150 pt: cinco agentes ficam em slots de 26,5 pt e largura de 148,5 pt) e `TouchBarStatusView` apresenta só os escolhidos, com `invalidateIntrinsicContentSize` a cada mudança. A barra global é reafirmada a cada `refreshPresentation` (`present` vira `reassert`, com o limitador de 0,18 s), sem dispensar e reapresentar, então não há piscada. `DemoScript.steps(for:)` toca todos os agentes ligados.

Fluxo da seleção de faixas (`LaneSelector.select(lanes:policy:)`):

```mermaid
flowchart TD
  L["Cinco faixas, uma por agente"] --> EN{"Agente ligado?"}
  EN -- "não" --> H1["Oculta: desligado"]
  EN -- "sim" --> EL{"Ativo, fixado ou ociosos esmaecidos?"}
  EL -- "não" --> H2["Oculta: ocioso"]
  EL -- "sim" --> MD{"Modo da barra"}
  MD -- "todos" --> ALL["Mostra todas as elegíveis"]
  MD -- "limitar" --> PIN["Fixados entram primeiro"]
  PIN --> RK["Ordena as demais pelo critério: urgência, ordem fixa ou mais recente"]
  RK --> CUT["Preenche os slots que sobram: limite menos fixados"]
  CUT --> OVER["Excedentes ficam ocultos"]
  ALL --> LAY["Reordena pela ordem das Preferências"]
  CUT --> LAY
  LAY --> BSL["BarSlotLayout calcula lado e espaço dos slots"]
```

Efeitos multiagente: `MultiAgentEffectsPlan` (`TouchBar/`, puro) recebe as faixas, a intensidade (`BarPreferences.effectsIntensityPercent`) e Reduzir Movimento e devolve o plano: agente ativo (escala e halo), ociosos esmaecidos, alerta de espera (âmbar) ou de erro (vermelho) com período por urgência, selo de contagem, arcos de energia entre vizinhos ativos e pulso de transição. `MultiAgentEffectsLayer`, `AgentAlertLayers` e `EnergyLinkLayers` o desenham por cima dos hologramas; intensidade 0 desliga tudo e Reduzir Movimento troca pulsos por brilho estático.

## Hooks

A instalação é explícita. Eventos instalados (fonte única: `HookEntryCatalog`):

- Claude Code (13, HTTP hooks): `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PostToolUseFailure`, `SubagentStart`, `SubagentStop`, `PermissionRequest`, `Notification`, `Stop`, `StopFailure`, `Interrupt`, `SessionEnd`.
- Cursor (10, command hooks): `sessionStart`, `sessionEnd`, `beforeSubmitPrompt`, `preToolUse`, `postToolUse`, `postToolUseFailure`, `subagentStart`, `subagentStop`, `stop`, `afterAgentThought`.
- Codex CLI (10, command hooks em `~/.codex/hooks.json`): `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PermissionRequest`, `PostToolUse`, `Stop`, `Interrupt`, `SubagentStart`, `SubagentStop`, `SessionEnd`. No modo `alternativeCommand`, só o `notify` de `config.toml` (fim de turno).
- Gemini CLI (7, command hooks em `~/.gemini/settings.json`): `SessionStart`, `BeforeAgent`, `BeforeTool`, `AfterTool`, `AfterAgent`, `Notification`, `SessionEnd`.
- Copilot CLI (11, command hooks em `~/.copilot/hooks/starkbar.json`): `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PostToolUseFailure`, `Stop`, `SubagentStart`, `SubagentStop`, `ErrorOccurred`, `Notification`, `SessionEnd`.

Os adaptadores de command hook (Cursor, Codex, Gemini, Copilot) gravam só handlers `command` (o Copilot, só em arquivo próprio, sem tocar em hooks de terceiros). O Codex só executa hooks depois de o usuário os aprovar em `/hooks`, e o Stark Bar nunca usa `--dangerously-bypass-hook-trust`; o Gemini exige stdout só com JSON, por isso o encaminhador responde `{}`.

O gerenciador (`HookConfigurationManager`, com `HookTarget`, `HookEntryCatalog` e `HookBackupStore`):

- pré-visualiza os arquivos;
- lê todos os arquivos dos agentes selecionados antes de qualquer gravação: arquivo ausente vale `{}`, mas erro de leitura ou JSON inválido (`HookConfigurationError.invalidJSON`) aborta tudo sem alterar nada, e `hooks` ou `hooks[evento]` com tipo inesperado também aborta a instalação;
- resolve symlinks e grava no arquivo de destino, preservando as permissões;
- só faz backup e só grava se o conteúdo mudou; o backup tem nome único (data com milissegundos mais UUID curto), permissão 0600, e ficam os 10 mais recentes por arquivo;
- usa `.sortedKeys` na saída porque `[String: Any]` não preserva a ordem das chaves do usuário, e `.withoutEscapingSlashes` para manter as URLs legíveis;
- se um alvo falhar depois de outro já gravado, restaura os anteriores a partir do backup (e o script do encaminhador);
- identifica as próprias entradas pelo cabeçalho/URL exatos no Claude Code e pelo comando exato nos agentes de command hook, e na remoção tira só os handlers próprios de dentro do grupo, apagando o grupo apenas se ficar vazio;
- considera "instalado" só com todos os eventos esperados presentes (incluindo `Interrupt` no Claude Code) e, nos agentes de command hook, com o script existente e executável;
- falha se o encaminhador empacotado não existir (o caminho relativo ao diretório atual só vale em builds de debug).

`Interrupt` (Claude Code 2.1.335 ou superior): registrado em `HookEntryCatalog.claudeEvents` como os demais (grupo com handler HTTP, `timeout: 2`, cabeçalho `X-StarkBar-Hook`). A documentação oficial (https://code.claude.com/docs/en/hooks) confirma o evento ("quando uma interrupção encerra o turno da conversa principal", por exemplo `Esc`), o suporte a hooks `http` e que a saída e o código de saída são ignorados. Como a instalação só conta como completa com todos os eventos, uma instalação feita antes de o `Interrupt` existir aparece como "não instalado" até ser reinstalada: **é preciso reinstalar os hooks (aba Hooks) para o Claude Code passar a enviar o Esc**. A pré-visualização lista os eventos e a versão mínima (`HookEntryCatalog.claudeInterruptMinimumVersion`). O Cursor não tem esse evento.

Porta customizada: o comando dos agentes de command hook é gravado com o prefixo `STARKBAR_PORT=<porta>` (por exemplo `STARKBAR_PORT=<porta> ./hooks/starkbar-forward-event.sh cursor`; sem o prefixo na porta padrão 53777) e o script lê essa variável. Ao mudar a porta nas Preferências, `AssistantCoordinator.apply` recria o `HookConfigurationManager`; `needsReinstall` fica verdadeiro até o usuário reinstalar. Não há instalação automática.

Encaminhador (`Resources/starkbar-forward-event.sh <agente> [--notify <json>]`, copiado para `hooks/` de cada agente de command hook): sempre sai com 0 e imprime JSON. A interface e a lista fechada de metadados estão em [REFERENCE.md](REFERENCE.md#encaminhador-de-eventos); o `cwd` sai só como caminho absoluto sanitizado (até 512 caracteres, sem controles nem `..`), repassado desde a versão 2 do encaminhador. Uma única chamada ao Python valida que a entrada é um objeto JSON e filtra os metadados fechados; `PORT` (1024 a 65535) e `SOURCE` (`cursor`, `claude`, `codex`, `gemini` ou `copilot`) são validados, e o corpo segue por stdin (`--data-binary @-`) com `--connect-timeout 0.3`, `--max-time 0.8` e erros do `curl` descartados. A resposta é `{}` para Codex, Gemini e Copilot; ao Cursor (e ao Claude, se o script for usado por ele) é `{}` na maioria dos eventos. Os hooks de permissão (`preToolUse`, `subagentStart`, `beforeShellExecution`, `beforeMCPExecution`, `beforeReadFile`, `beforeTabFileRead`) respondem `{"permission":"allow"}` e `beforeSubmitPrompt` responde `{"continue":true}`, porque a documentação oficial do Cursor (https://cursor.com/docs/hooks) lista `permission` e `continue` como campos do esquema de saída desses eventos e diz que resposta que não corresponde ao esquema bloqueia a ação. A troca por `{}` nesses eventos continua pendente do teste real descrito no `ROADMAP.md`. Se a entrada não for um objeto JSON válido, a resposta de segurança é `{"continue":true,"permission":"allow"}` para nunca bloquear o agente.

## APIs privadas

`DFRFoundation` e os seletores `presentSystemModalTouchBar` / `dismissSystemModalTouchBar` ficam em `Integration/NativeTouchBarBridge.swift`.

A apresentação global usa `presentSystemModalTouchBar:placement:systemTrayItemIdentifier:` com placement 0, para o holograma conviver com o Control Strip. O macOS retira o modal em algumas trocas de app, então o agente reapresenta a barra quando outro aplicativo fica ativo. Também se recupera do fechamento pelo X do sistema, mas nunca interrompe o uso: o `NativeTouchBarBridge` só reapresenta quando `NSTouchBar.isVisible` é falso, então um controle do sistema aberto sobre a barra (brilho, volume) não é fechado por uma reapresentação. O `RecoveryWatcher` marca o instante em que a barra saiu da tela (`GlobalTouchBarPresenting.isOnScreen`) e só reapresenta depois de `TouchBarPreferences.recoverySeconds` (3 s por padrão, 1 a 30 s) contados desse instante e da última apresentação (`TouchBarRecoveryPolicy`), enquanto houver agente visível; se a barra volta sozinha, a espera é cancelada. `recoveryEnabled = false` desliga a recuperação, e o `RecoveryWatcher` nem cria o timer. O item de menu "Mostrar na Touch Bar" chama `AssistantCoordinator.forcePresent()`, que ignora `isPresenting` e usa `GlobalTouchBarPresenting.forcePresent`. `GlobalTouchBarPresenting` é o protocolo que o `NativeTouchBarBridge` implementa e que os testes substituem por um dublê. `SystemCloseBoxControl` (`@MainActor`) só informa, para o diagnóstico, se `DFRSystemModalShowsCloseBoxWhenFrontMost` é uma função vazia; a ponte não chama mais essa função. `PrivateTouchBarSelectors` é a lista única de seletores: a ponte usa a variante com `placement:` (ou a simples) e `dismiss`, e o probe de `PrivateAPIAvailability` exige exatamente isso. Sem nenhuma faixa com trabalho em andamento, o modal é dispensado e a Touch Bar nativa volta. O app roda como agente da barra de menus e não depende da janela de diagnóstico.

## Preferências

`StarkBarPreferences` (`Core/`) é um `Codable` com os valores padrão iguais ao comportamento original. Os campos antigos continuam planos (tempos, limiares de espera, porta, movimento reduzido, `enabledMascots`) e os novos ficam em grupos aninhados `Codable, Equatable, Sendable`, cada um com `Defaults`, `Limits` e `sanitized()` próprios:

```text
StarkBarPreferences            schemaVersion (atual 6; JSON antigo ou sem versão = 1) + campos planos; hasCompletedOnboarding (false numa instalação nova)
  appearance: AppearancePreferences   glowIntensity 0.5...1.5 (1.0), hologramScale 0.8...1.0 (1.0), agentOrder
  agents: [MascotKind: AgentPreferences]   displayName? (até 24 caracteres, sem controles), accentColor? (AccentColor, "#RRGGBB"),
                                     glitchOnFailure, urgencyEscalation, subagentSatellites (todos true),
                                     integrationMode (padrão cliHooks), tapAction (padrão none), focusBundleIdentifier?, tapURL?, shortcutName?,
                                     isMuted, isPaused
  tap: TapPreferences                legado global (action, focusBundleIdentifier, launchIfClosed), aplicado a todos os agentes na migração para o schema 5
  touchBar: TouchBarPreferences      recoverySeconds 1...30 (3), recoveryEnabled (true), showsIdleAgents (false)
  bar: BarPreferences                mode (todos | limitar), limit 1...8 (4), criterion (urgencia | ordemFixa | recente), pinned, idleStyle (esmaecidos | ocultos),
                                     effectsIntensityPercent 0...100 (100)
  presentation: PresentationPreferences   surface (automatico | touchBar | hudFlutuante | barraDeMenus), hudPosition (bottomCenter), hudSize (small | medium | large)
  stats: StatsPreferences            isEnabled (true), metrics [MetricSelection] (ordem e liga/desliga; CPU, RAM, GPU, armazenamento e temperatura ligadas), style (aneis | barras),
                                     refreshSeconds 1 | 2 | 5 (2), temperatureUnit (celsius | fahrenheit), showsLabels (true), compactAutomatically (true),
                                     thresholds [SystemMetric: MetricThresholds] (atenção e crítico; padrões em `MetricThresholds.defaults(for:)`)
```

- Decodificação tolerante: `decodeIfPresent` em tudo, agente ou ação desconhecidos são ignorados (ação vira `none`), cor inválida vira `nil`. `sanitized()` fixa `schemaVersion` no atual, limita todos os campos (não finito vira o padrão nos novos), valida o bundle id (`PreferencesValidation.isValidBundleIdentifier`: ASCII `A-Z a-z 0-9 - .`, dois rótulos ou mais, até 155 bytes; senão volta ao padrão) e limpa o nome (remove controles, separadores e caracteres de formatação, inclusive bidirecionais, apara e limita).
- `agentOrder` é sempre uma permutação de `MascotKind.allCases`: duplicados caem, ausentes entram no fim, desconhecidos são ignorados; um `didSet` mantém a regra mesmo em atribuição direta. `agents` sempre tem uma entrada por agente (`subscript(agent:)`, `displayName(for:)`, `orderedMascots`).
- Reset por seção: `reset(_:includingServerPort:)` com `PreferencesSection` (`assistants`: agentes habilitados e as configurações de assistente de cada agente, incluindo o modo de integração; `appearance`: `appearance`; `behavior`: feedback, limiares de espera, movimento reduzido, `bar` e `presentation`; `touch`: `tap`, `touchBar` e a ação de cada agente; `stats`: `stats` inteiro; `advanced`: inatividade e trabalho parado). A porta só volta ao padrão em `.advanced` com `includingServerPort: true`. `resetAll()` mantém a porta, como o "Restaurar padrões" sempre fez.
- Exportar e importar: `PreferencesArchive.encode(_:)` gera JSON legível (chaves ordenadas, `schemaVersion`, `exportedBy: "Stark Bar"`, `exportedAt` ISO 8601, `preferences`), sem caminhos nem dados do usuário. `decode(_:)` rejeita arquivo acima de 256 KB, origem diferente, versão ausente ou futura (`futureSchema`, mensagem pedindo atualização) e formato inválido (`PreferencesArchiveError`, textos em `Strings.Archive`), e sempre devolve `sanitized()`. A importação traz também a porta; quem importar na interface deve confirmar antes de aplicar uma porta diferente.

`PreferencesStore` grava o JSON no `UserDefaults` (suíte `com.starkbar.app.preferences`, chaves ordenadas), valida e limita os valores ao carregar e ao salvar, lê o formato antigo sem perder nada (a próxima gravação já sai no schema atual) e cai nos padrões se o dado estiver ausente ou corrompido. Os testes sempre injetam uma suíte descartável (`TestDefaults`).

O `AppDelegate` carrega as preferências e as injeta no `AssistantCoordinator`, que repassa os tempos ao `SessionManager` e usa os tempos de feedback ao agendar o retorno para idle. Alterações na janela de Preferências chegam por `PreferencesHost` (implementado por `CoordinatorPreferencesHost`), são gravadas e aplicadas ao vivo: tempos, agentes exibidos (a faixa de um agente desligado fica oculta), reduzir movimento e porta (o servidor é recriado na nova porta).

`MotionPolicy` (`TouchBar/`) combina "reduzir movimento forçado" com o ajuste de acessibilidade do sistema; por baixo está `SystemMotionPreference`, atrás do protocolo `MotionPreferenceProviding`, que `HologramEnvironment` injeta nas views (testes usam um falso). `TouchBarController` observa `NSWorkspace.accessibilityDisplayOptionsDidChangeNotification` (o centro de notificações é injetável) e chama `refreshMotion`; o valor é lido uma vez por `apply` e repassado às views (detalhes em `TOUCHBAR.md`). As views de status criadas por `makeItemForIdentifier` ficam numa `NSHashTable` fraca, então não vazam a cada criação de item.

Migrações: o schema 4 liga os três agentes novos (FRIDAY, EDITH e Vision) e os põe no fim da ordem; o schema 5 traz `bar`, `presentation` e os campos por agente (modo de integração, ação ao tocar, mudo, pausa), e aplica o `tap` antigo (ação e app de foco) a todos os agentes; o schema 6 traz `stats`, e quem vem de um schema menor recebe `StatsPreferences()` (estatísticas ligadas, com as cinco métricas padrão) sem perder nada. Migração do guia de início (schema 3): `hasCompletedOnboarding` é `false` por padrão, mas `PreferencesStore.load` o marca `true` quando as preferências gravadas são de um formato anterior ao 3, porque quem já tinha configurações usa o app e não deve ver o guia de novo. `resetAll` e a importação de configurações (`keepingOnboarding(of:)`) preservam o valor atual; ele vai no arquivo exportado, mas a importação não o aplica.

`PreferencesStore.load` nunca descarta dado em silêncio: se a decodificação falha (ou o valor salvo não é um bloco de dados), registra `Logger.warning`, guarda a cópia em `preferences.corrupted` (`PreferencesStore.corruptedStorageKey`) e devolve os padrões (um `schemaVersion` maior que o suportado, por exemplo depois de voltar a uma versão antiga do app, também guarda a cópia, mas usa o que foi possível ler); a próxima gravação substitui a chave principal e preserva a cópia.

## Janela de Preferências

`PreferencesWindowController` é uma janela estilo Configurações do Sistema: um `NSSplitViewController` com a barra lateral à esquerda (`PreferencesSidebarViewController`, `NSTableView` em `.sourceList`, ícone colorido em SF Symbols com lista de alternativas para o macOS 13) e, à direita, `PreferencesDetailViewController`, uma `NSScrollView` que mostra um painel por vez. Sem abas na barra de ferramentas; título invisível e `fullSizeContentView`. Tamanho padrão 760 × 560, mínimo 700 × 480 (`PreferencesStyle.Metrics`). Os painéis vêm do enum `PreferencesPane` (`assistants`, `appearance`, `behavior`, `touch`, `stats`, `hooks`, `advanced`), que define título, subtítulo, símbolos, cor do ícone, a fábrica e `restore(_:)`. Para acrescentar um painel: um caso novo, seus textos em `Strings.Panes` e uma subclasse de `PreferencesPaneViewController`.

```text
App/UI/                                design system, reutilizado pelo Diagnóstico
  PreferencesStyle                     tokens únicos: Spacing, Radius, Metrics, Typography, Colors (dinâmicas, claro e escuro) e fábricas de controles
  PreferencesSectionView / GroupView   seção com cabeçalho, cartão arredondado com divisores e rodapé
  PreferencesRowView                   linha: ícone opcional, título, apoio e controle à direita
  PreferencesControls                  DurationControl, StatusBadgeView, AgentBadgeView, SymbolTileView
App/Preferences/
  PreferencesPaneViewController        base: cabeçalho, prévia opcional, seções, "Restaurar esta seção" e o único caminho de escrita commit(_:)
    Assistants / Appearance / Behavior / Touch / Hooks / Advanced PreferencesViewController
  HologramPreviewStrip                 faixa ao vivo com os `HologramView` reais dos agentes e o seletor de estado (PreviewScenario, compartilhado entre painéis)
  AccentColorControl                   amostras + NSColorWell + "Padrão"
  PreferencesHost / PreferencesPanels  o que a janela precisa do app; os painéis (NSOpenPanel, NSSavePanel, alertas) ficam atrás de protocolo, e os testes entregam um falso
  PreferencesTransfer                  exportar/importar sobre PreferencesArchive, sem nenhum painel
PreferenceDurationField                campo de duração orientado a dados (KeyPath, unidade, incremento, faixa; o urgente depende da atenção; recuperação da Touch Bar)
Strings                                textos em português do Brasil (Panes, Preview, Accent, Assistants, Appearance, Behavior, Touch, Hooks, Advanced…)
```

Painéis:

- **Assistentes**: por agente, exibir na barra, nome, cor de destaque, avisos (estalo de falha, urgência na espera, satélites), modo de integração e a ação ao tocar. Prévia ao vivo no topo.
- **Aparência**: brilho, tamanho e ordem dos agentes (botões subir e descer). Prévia ao vivo no topo.
- **Comportamento**: feedback, limiares de espera, Reduzir Movimento, **barra e prioridade** (`BarPreferences`), **efeitos** (intensidade), **onde mostrar** (`PresentationPreferences`) e a seção Touch Bar (recuperação automática com intervalo, mostrar assistentes ociosos).
- **Toque**: por agente, a ação ao tocar com seus parâmetros (app a focar por `NSOpenPanel` só com `.app`, com o identificador lido do `Info.plist` por `ApplicationReference.read`; endereço; atalho) e "abrir se fechado".
- **Estatísticas** (`StatsPreferencesViewController`): chave geral, onde as estatísticas aparecem agora, lista de métricas com liga/desliga e setas de ordem (cada linha mostra a leitura real ou o motivo da indisponibilidade), estilo, intervalo, unidade, rótulos, modo compacto e limites de atenção e crítico. A prévia ao vivo (`StatsLivePreviewView`) usa o mesmo `SystemStatsStripView` e entra no hub como superfície `preferencesPreview` só enquanto o painel está visível.
- **Hooks**: por agente, selo de estado, caminho, versão do encaminhador (Cursor) e aviso de desatualizado; instalar, remover e pré-visualizar por agente via `HookActionsPresenter` e `HookConfigurationManager.install(targets:)`/`uninstall(targets:)`, com o mesmo backup, rollback e remoção segura de sempre.
- **Avançado**: porta (com confirmação), sessões, abrir no login, nível de log, exportar e importar, restaurar tudo.

Restaurar: todo painel (menos Hooks) tem "Restaurar esta seção…", que chama `PreferencesPane.restore(_:)` sobre `reset(_:includingServerPort:)`. Como Comportamento mostra a Touch Bar e Toque mostra a ação, cada um preserva o que não exibe da seção `touch` do modelo; Avançado também devolve a porta ao padrão, e a mensagem de confirmação avisa. "Restaurar tudo" (Avançado) usa `resetAll()` e mantém a porta.

Exportar e importar: a janela só escolhe a URL (`PreferencesPanels`). `PreferencesTransfer.export/load` usam `PreferencesArchive`; a importação confirma antes de substituir e a mensagem destaca uma porta diferente (`portChange`). Arquivo inválido ou acima de 256 KB vira alerta e não muda nada.

Nível de log: `StarkBarPreferences.logLevel` (`info`, `warning`, `error`) é gravado com as demais preferências e aplicado a `Logger.minimumLevel` na inicialização (a variável `STARKBAR_LOG_LEVEL`, se definida, vence só no lançamento) e a cada mudança, pelo `AssistantCoordinator`.

Prévia ao vivo: `HologramPreviewStrip.apply(_:)` lê só `StarkBarPreferences`. O ponto único em que as preferências chegam ao holograma da prévia é `PreviewAgentCell.apply(preferences:scenario:)`: já vale ligado ou desligado, nome, cor do ponto, tamanho (escala da view) e Reduzir Movimento. Brilho (`HologramStyle`) e cor de destaque chegam ao holograma da prévia por `hologram.apply(style:)`, o mesmo caminho da Touch Bar.

Hooks por agente: `AgentSource` (via `AgentCatalog`) e `HookTargetStatus` (instalado, desatualizado, disponível, caminhos, versões do encaminhador). O script do encaminhador carrega `# starkbar-forwarder-version: N`; `HookEntryCatalog.forwarderVersion(in:)` lê a linha e uma cópia diferente da embutida conta como desatualizada (a versão 2 passou a repassar o `cwd`, então cópias da versão 1 pedem reinstalação). `needsReinstall` (no gerenciador e na pré-visualização) também fica verdadeiro quando o `notify` do Codex instalado está desatualizado (porta ou encaminhador), porque `status(for:)` incorpora o estado do `CodexNotifyInstaller`.

Os limiares de espera ficam em `StarkBarPreferences`: `setAttentionAfter` empurra o urgente para frente quando necessário e `setUrgentAfter` nunca deixa o urgente abaixo da atenção mais 5 s; `sanitized()` repara valores salvos invertidos. O degrau do `Stepper` de urgência acompanha essa faixa.

Reduzir Movimento (sistema ou preferência) vale para a prévia; a janela não anima a troca de painel.

Recarregamento: `commit(_:)` sanitiza, grava por `PreferencesHost.preferencesWindow(didChange:)` e avisa `onPreferencesCommitted`; `PreferencesWindowController` então recarrega todos os painéis (`reloadContent`), e é o único caminho de escrita. O que vive fora do app (arquivos de hooks, login item) é relido em `refreshFromSystem`, ao abrir a janela, ao voltar a ela e ao trocar de painel. As mensagens de resultado de um painel somem em `paneDidAppear`.

## Menu principal e linha de comando

`StarkBarRuntime.run` instala um menu principal mínimo (`MainMenuBuilder`, textos em `MainMenuStrings`): App (Sobre, Encerrar ⌘Q), Editar (Desfazer ⌘Z, Refazer ⇧⌘Z, Recortar, Copiar, Colar, Selecionar Tudo) e Janela (Minimizar ⌘M, Fechar ⌘W, que também é a `windowsMenu`). Os itens usam ações de cadeia de resposta (`target` nulo), então ⌘C/⌘V/⌘A funcionam no campo de porta e no texto do diagnóstico e ⌘W fecha a janela ativa. O app continua `.accessory` (sem ícone no Dock; a barra de menus do sistema só mostra esse menu enquanto ele estiver ativo). O remendo de ⌘W em `PreferencesWindow` foi removido.

CLI de hooks: `HookCommandLine` (`Hooks/`) executa `--preview-hooks`, `--install-hooks` e `--uninstall-hooks` e devolve `Result` com `status`, linhas de stdout e linhas de stderr. Sucesso sai com 0; erro sai com 1 e uma única mensagem em stderr (`Falha na configuração de hooks: ...`, sem passar pelo `Logger`), sem a linha de sucesso. `AppDelegate.runHookCommands` só imprime e sai com o status (`exit` em erro, `NSApp.terminate` em sucesso), então quem chama o binário (com `set -e`) falha de verdade. `--uninstall-hooks` usa `uninstallEverything`, que também remove o `notify` do Codex. `STARKBAR_HOME` (pasta absoluta existente, lida em `AppConfiguration.parse`) troca o HOME só desses três comandos (`HookCommandLine.manager(for:port:fallback:)`); no uso normal é ignorada.

Timers: `CommonModeTimer.schedule` cria o `Timer` e o adiciona a `RunLoop.main` em `.common`. Vale para a conferência de expiração (20 s), a recuperação da Touch Bar (1 s) e o refresh do diagnóstico (2 s), que continuam rodando com menu da barra de menus, alerta modal ou rastreamento de mouse abertos. A coleta das estatísticas usa `DelayedTask` (não `CommonModeTimer`); que ela continue ativa com o menu aberto é um item a verificar em hardware ([TOUCHBAR.md](TOUCHBAR.md#checklist-para-a-touch-bar-física)).

Argumentos de execução para desenvolvimento: `--show-preferences`, `--preferences-pane=assistants|appearance|behavior|touch|stats|hooks|advanced` e `--appearance=light|dark`. Capturas de conferência saem de `CaptureGenerationTests`, que renderiza cada painel inteiro e a janela montada (barra lateral e painel, sobre o fundo da janela) fora da tela nos dois modos; só roda por `Scripts/dev.sh renders [--output pasta]` (equivale a `STARKBAR_CAPTURE_DIR=<pasta> swift test --filter CaptureGenerationTests`). O destino padrão é um diretório temporário fora do repositório; as imagens não são versionadas. Fora da tela a janela não é a principal, então interruptores e o item selecionado da barra lateral aparecem sem a cor de destaque: é artefato da renderização, não da interface.

`LoginItemService` (`Integration/`) encapsula `SMAppService.mainApp` e expõe os estados habilitado, requer aprovação, desabilitado e indisponível; é usado pelo guia de início, por Preferências > Avançado e pelo desinstalador, sempre por `LoginItemControlling` (injetável nos testes).

Desinstalação: `UninstallService` (`App/`) recebe HOME, `HookConfigurationManager`, `LoginItemControlling` e `PreferencesStore` por injeção. `run(keepPreferences:)` remove os hooks de cada agente (`uninstallEverything`, inclui o `notify` do Codex, com backup); se algum falhar, devolve `hookFailures` e não toca em mais nada. Depois desliga o item de login (falha vira aviso), apaga `~/Library/Logs/StarkBar` e, salvo `keepPreferences`, as preferências (`PreferencesStore.erase`). Os backups de hooks são mantidos. `UninstallPresenter` faz a confirmação (`NSAlert` com a caixa **Manter minhas preferências**), a despedida (**Mostrar no Finder** revela o `.app`, que nunca é apagado) e o encerramento; todos os efeitos de UI são fechamentos injetáveis. `applicationWillTerminate` chama `finalize()` para apagar de novo preferências regravadas durante o encerramento. Entrada: item **Desinstalar Stark Bar…** do menu da barra (`StatusItemController.Actions.uninstall`) e botão em Preferências > Avançado.

O assistente de hooks lê `HookConfigurationManager.preview()` e só chama `install()` ou `uninstall()` depois da confirmação, informando o diretório de backup. Nada é instalado na inicialização.

## Preferências aplicadas ao comportamento

`AssistantCoordinator.apply(preferences:)` é o único ponto de entrada: reconfigura o `RecoveryWatcher` se o intervalo mudou, manda `TouchBarController.apply(preferences:)` (que atualiza as views e o `customizationLabel` de cada item) e refaz a apresentação, sem reiniciar nada. Valores padrão geram exatamente o visual de antes.

- `HologramStyle` (`TouchBar/`): brilho (limitado e quantizado em passos de 0,05, para o cache de `AppliedConfiguration` não oscilar), cor de destaque (`AccentColor?`) e `restsWhenIdle`. `HologramLayerStack.applyColors(glow:)` multiplica os alfas do halo e do brilho do núcleo (com teto) e a opacidade das sombras dos traços; 1,0 reproduz os números originais.
- `TouchBarAppearance` (`TouchBar/`): valor puro com `order`, `scale`, estilo por agente e `AgentNames`. `TouchBarStatusView` lê ele: o holograma fica com lado `30 * escala`, centralizado no slot de 30 pt, e o passo (pitch) e a largura do item não mudam, então escalas menores nunca quebram o layout. A ordem define a sequência dos slots.
- `AccentPalette`: deriva uma `MascotPalette` de uma `AccentColor` (cache com lock). Saturação limitada a 0,55...0,92 e piso de luminância (núcleo 0,30, anel 0,22, destaque 0,55; cinza e preto viram neutro claro), para nunca sumir sobre o preto. Só pensando, trabalhando e ocioso usam o destaque (ocioso compartilha o visual "ativo"); aguardando, concluído, erro e inativo mantêm cores semânticas.
- Avisos por agente: `StarkBarPreferences.presentedLanes(from:)` zera `subagentCount` sem satélites e fixa `urgency = .calm` sem escalonamento (o estado continua `waiting`); o glitch de falha é decidido no coordenador por `glitchOnFailure`; o `UrgencyClock` nem agenda se nenhum agente escala.
- `showsIdleAgents`: `AgentLane.presentsWhenIdle` torna a faixa visível em idle ou inativo. As views usam `restsWhenIdle`, que dá o perfil estático (sem animação contínua, custo ~zero em repouso). Agentes desligados continuam ocultos; se nenhum agente estiver ligado a Touch Bar nativa permanece. A barra global é apresentada, reapresentada (ativação de app, recuperação periódica, "Mostrar na Touch Bar") e dispensada pelos mesmos caminhos de antes.
- Nomes: `AgentNames` (nome personalizado ou o padrão) alimenta o menu, o status e a dica do ícone da barra de menus (`StatusItemController.update(appearance:lanes:)` só troca textos), o diagnóstico, o `customizationLabel` e a acessibilidade e a dica de cada holograma.
- Toque: `TouchBarStatusView` instala um `NSClickGestureRecognizer` (`.direct`) e mapeia o ponto ao agente apresentado (`mascot(at:)`); o toque chega ao `AssistantCoordinator` e daí ao `AgentTapActionRunner`, que executa a `TapAction` do agente (`focusApp`, `openProject`, `openPreferences`, `openDiagnostics`, `copyStatus`, `toggleMute`, `togglePause`, `openURL`, `runShortcut`) por serviços injetáveis (`TapActionSystem`; a pasta vem do `cwd` da sessão mais recente do agente). `AppFocusService.perform` valida o bundle id, ativa o app em execução (`NSRunningApplication`), faz fallback para abrir pela URL se a ativação falhar e, com o app fechado, só abre se `launchIfClosed`. O app de foco padrão é o Cursor para o ULTRON e o Terminal para os outros. O atalho roda `/usr/bin/shortcuts run` com o nome como argumento, sem shell nem interpolação. O reconhecimento de toque na barra global e o clique do mouse no HUD são as partes que precisam de validação no hardware (veja [TOUCHBAR.md](TOUCHBAR.md#checklist-para-a-touch-bar-física)).

## Guia de início e sinais do menu

`App/Onboarding/` reaproveita `PreferencesStyle` e os componentes de `App/UI/` (`PreferencesSectionView`, `PreferencesRowView`, `StatusBadgeView`, `SymbolTileView`, `AgentBadgeView`).

```text
OnboardingEnvironment            protocolo: integração global, estado do servidor, hookActions, sonda do hardware (async), demonstração e "concluir"
  CoordinatorOnboardingEnvironment  implementação sobre o AssistantCoordinator (hardware por EnvironmentDiagnostic em Task.detached)
OnboardingViewModel              puro: Touch Bar (checking, ready, integrationUnavailable, noHardware), linhas de hooks por agente (HookTargetStatus),
                                 demonstração feita, login item opcional, progresso "N de 3 passos prontos"; sem nenhuma view
OnboardingViewController         cabeçalho e três cartões (Touch Bar, Hooks com "Instalar…" por agente, Testar + abrir ao iniciar sessão) e "Concluir"
OnboardingWindowController       janela de largura fixa (700 pt) que acompanha a altura do conteúdo, limitada à área visível da tela (o conteúdo fica numa `NSScrollView`, pois cinco agentes passam de 900 pt); fechar por qualquer caminho chama `finish()`
```

- Nada é instalado sozinho: "Instalar…" chama `HookActionsPresenter.install(targets:)`, o mesmo caminho da aba Hooks, com a pré-visualização e a confirmação. Cancelar não altera nada. O guia mostra só uma mensagem curta de resultado (o diálogo de confirmação já traz o backup).
- A sonda do hardware (`ioreg`) roda uma vez por janela, fora da main; os arquivos de hooks são relidos ao abrir, ao voltar à janela e depois de instalar; o estado do servidor é só redesenhado a cada `onChange` do coordenador.
- Abertura: o `AppDelegate` mostra o guia quando `hasCompletedOnboarding` é falso (ou com `--show-onboarding`); fechar a janela, com "Concluir" ou pelo botão da janela, grava a preferência por `CoordinatorPreferencesHost.preferencesWindow(didChange:)`. O item **Guia de início…** do menu o reabre sempre.
- `HooksHealth` (`Hooks/`) resume `HookTargetStatus` em `ready` (algum agente instalado, nenhum desatualizado), `notInstalled` e `outdated`; o guia e o menu usam o mesmo critério. Quem usa um agente só não é avisado do outro.
- Sinais do menu e do ícone: `StatusItemHealth` (hooks, estado do servidor e porta). Servidor `failed` mostra a causa (`Strings.serverFailureCause` traduz "porta em uso") e **Mudar porta…** (abre Preferências > Avançado) e põe um ponto vermelho no ícone; hooks ausentes ou desatualizados mostram **Instalar hooks…** ou **Reinstalar hooks…** (instala direto, com a confirmação) e um ponto laranja. O estado dos hooks é guardado e relido no lançamento, ao ativar o app, quando a porta muda, ao abrir o menu e depois de instalar; o do servidor vem do `serverState` a cada mudança.

## Painel de diagnóstico

`App/Diagnostics/` reaproveita o design system de `App/UI/` num tema escuro de HUD (`DiagnosticWindowController` força `darkAqua`; as cores continuam dinâmicas e se resolvem pela aparência efetiva).

```text
DiagnosticsInput           tudo o que a tela mostra, já coletado (ambiente, Touch Bar, servidor, hooks, sessões, eventos, pasta pessoal, fuso)
DiagnosticsViewModel       puro e Equatable, nasce só do input: Status (ok, atenção, erro, desconhecido), Banner (estado geral em uma frase),
  +Cards                   cartões Touch Bar, Servidor, Hooks, Ambiente e Sessões; +Stats: cartão Estatísticas do sistema (métricas ativas, sensores com leitura, motivo de cada indisponível, intervalo, estado do hub, superfícies visíveis, amostras e custo médio); linhas rótulo/valor/selo e, em problema, causa e ação
DiagnosticsReportBuilder   texto exportável; estado geral, problemas e ambiente vêm do view model, o resto são as leituras brutas
DiagnosticsFormat          formatação pura: IDs abreviados (`abcd…wxyz`), `~` no lugar do home, hora, nome de arquivo
RecentEventLog             anel de 50 eventos; sessão e ferramenta só entram se passam por `HookEventParser.validatedIdentifier`
DiagnosticsViewController  cabeçalho (selo, frase e os dois hologramas reais, com nome, cor e brilho das preferências),
                           NSScrollView com a grade responsiva (1 ou 2 colunas, ponto de quebra de 700 pt), cartão do simulador,
                           feed em NSTableView com filtro por agente e a barra de ações (que desce para duas linhas em janela estreita)
```

- Regra do estado geral: vale o pior problema (erro antes de atenção); empatando, a ordem de `DiagnosticsViewModel.Issue`. `unknown` ("não verificado") nunca pesa. Sem hardware, `TouchBarServer` e `ControlStrip` ficam `unknown` em vez de empilhar erros. Quem usa um agente só não é avisado dos hooks do outro.
- O texto exportável passa por `redactingPersonalPaths` (o home e qualquer `/Users/<nome>` viram `~`) e só leva IDs de sessão abreviados; `DiagnosticsReportTests` garante os dois pontos.
- O feed guarda metadados e nada mais: `RecentEvent` não tem prompt, comando, saída, tipo de notificação nem ID de subagente (um teste de reflexão trava campos novos). O `AssistantCoordinator` registra em `apply(_:)` e avisa por `onRecentEventsChange`; com a janela na tela a tabela atualiza na hora, e o resto do painel espera a próxima coleta.
- Nada é reatribuído sem mudança: cada view compara o valor anterior (`DiagnosticsContent` é `Equatable`; cartões e linhas atualizam no lugar; a tabela preserva a seleção por id e compensa a rolagem quando entram eventos no topo).
- Testes: `DiagnosticsFactory` (TestSupport) monta o input; `DiagnosticsViewModelTests`, `RecentEventLogTests`, `DiagnosticsFormatTests`, `DiagnosticsReportTests`, `DiagnosticsPresenterTests` (pasteboard nomeado, destino de salvar e sonda injetados, `$HOME` temporário) e `DiagnosticsWindowTests` (renderização fora da tela em claro e escuro, grade, acessibilidade, contraste). As imagens de conferência saem só de `CaptureGenerationTests` (opt-in, `STARKBAR_CAPTURE_DIR`).

## Camada App

```text
AppDelegate                  só compõe e liga as peças
  StatusItemController       item e menu da barra de menus (Actions por closure; makeMenu testável); `update(health:)` sinaliza hooks e servidor
                             (itens escondidos no menu, selo laranja ou vermelho no ícone, dica); `menuWillOpen` pede a releitura dos hooks
  OnboardingWindowController guia de início (App/Onboarding/); `OnboardingViewModel` puro, `OnboardingEnvironment` injetável
  DiagnosticsPresenter       painel de diagnóstico (App/Diagnostics/); coleta fora da main (Task.detached), sonda em cache de 1,5 s
                             (injetável, para os testes não executarem ioreg/pgrep/csrutil), timer de 2 s só com a janela visível;
                             copiar e salvar (NSPasteboard, NSSavePanel) usam o texto de DiagnosticsReportBuilder
  HookActionsPresenter       instalar/remover hooks com confirmação injetável; compartilhado com o painel Hooks (instalar e remover por agente)
  LaunchOptionsApplier       --appearance, --preferences-pane, --show-preferences, --probe-global-touchbar (e --show-onboarding, tratado no AppDelegate)
  CoordinatorPreferencesHost implementa PreferencesHost (fachada que os painéis enxergam)
AssistantCoordinator         estado + wiring; refreshAll() único; stop() zera tudo
  RecentEventLog             anel dos últimos 50 eventos (hora, agente, tipo, sessão abreviada; sem payload); onRecentEventsChange
  DemoRunner                 demonstração em uma única Task com ContinuousClock
  FeedbackScheduler          retorno ao idle por sessão (DelayedTask por chave)
  RecoveryWatcher            reapresentação periódica (CommonModeTimer de 1 s + TouchBarRecoveryPolicy); intervalo vindo das preferências, `configure(interval:)` ao vivo, `nil` = sem timer
  AppFocusService            toque na barra: foca ou abre o app configurado (WorkspaceControlling injetável; SystemWorkspace usa NSWorkspace)
Core: DelayedTask, ObserverToken (remove o observador no deinit), CommonModeTimer
```

- O hop servidor → main usa `DispatchQueue.main.async`, que é FIFO: a ordem dos eventos de uma mesma conexão é preservada. Não troque por `Task { @MainActor }` (sem garantia de ordem). `handle` ignora eventos quando o coordenador não foi iniciado (`hasStarted`), e `stop()` cancela demonstração, feedbacks, dispensa, urgência, recuperação e conferência de expiração.
- `Logger` tem níveis (`info`, `warning`, `error`) que de fato filtram; o mínimo vem de `STARKBAR_LOG_LEVEL`. A escrita em stderr não lança exceção.
- `EnvironmentDiagnostic.run` encerra o processo no timeout (3 s) e devolve `nil`. `TouchBarAvailability.evaluate` e `PrivateAPIAvailability.probe` rodam fora da main e publicam o resultado; o diagnóstico não bloqueia a interface (a pré-visualização dos hooks, que lê arquivos pequenos, ainda roda na main).
- `LoginItemService`: `.notFound` virou `.unavailable`, `setEnabled` valida a disponibilidade (fora de um `.app` lança `LoginItemError.unavailable`) e `.requiresApproval` abre os Ajustes do Sistema. `AppActivation.bringToFront` usa `NSApp.activate()` no macOS 14 ou superior e `activate(ignoringOtherApps:)` antes disso.
- O filtro de metadados dos agentes de command hook existe só no script `starkbar-forward-event.sh` (coberto em `ForwarderScriptTests`); o Swift não tem uma segunda cópia dele. O parser aceita apenas eventos que o instalador registra.

## Renderização dos hologramas

`HologramView` é uma fachada `final`; quem faz o trabalho são três peças (`TouchBar/`):

- `HologramLayerStack`: árvore de camadas, layout, cores e marca. Camadas de geometria nascem de `LayerSpec` (caminho, traço, tinta, giro, decoração, contorno do brilho). Os caminhos são desenhados uma vez numa grade de 30 pt (`HologramMetrics.grid`) dentro de `unitLayer`; o layout só aplica `transform = scale(lado/30)`, então redimensionar não recria nada. `layout(in:)` só mexe se os bounds mudaram.
- `HologramAnimator`: liga e desliga animações a partir do `MascotAnimationProfile` (a matriz estado → animação está na seção seguinte). `restart` preserva o ângulo atual das peças que giram; `stop(keepingRotation:)` serve à pausa.
- `HologramPresentation`: aparecer e sumir. A ocultação ao fim da saída é um `DelayedTask` único, cancelado por qualquer nova apresentação, então um prazo velho não esconde um holograma que voltou.

Mascotes são declarativos: `MascotRig` (protocolo) com `JarvisRig`, `UltronRig`, `FridayRig`, `EdithRig` e `VisionRig` listam `LayerSpec`; não há herança nem ganchos. `MascotAnimationProfile` usa opcionais (`nil` = não faz), presets por estado, `staticVariant` (fonte única do Reduzir Movimento) e `UrgencyTuning` em tabela. `MascotPalette` guarda `PaletteColor` (sRGB) em tabela, com cache de `CGColor`; `palette(for:mascot:accent:)` troca só o tom-base dos estados ativos por `AccentPalette`. Constantes ficam em `HologramMetrics`, `HologramTiming` e `HologramTuning`; chaves de animação em `AnimationKey` (cada chave é única por camada; antes `ping` e `flash` colidiam).

Matriz estado → animação (`MascotAnimationProfile`, sem Reduzir Movimento; campo `nil` significa "não faz", nunca `0` como sentinela):

| estado    | giro   | varredura | geometria viva | morph (ULTRON) | pulso  | ondas | extra                        |
|-----------|--------|-----------|----------------|----------------|--------|-------|------------------------------|
| idle      | lento  | não       | sim            | não            | 2,6 s  | não   |                              |
| thinking  | médio  | sim       | sim            | sim            | 1,9 s  | não   |                              |
| working   | rápido | sim       | sim            | sim            | 0,55 s | não   |                              |
| waiting   | não    | não       | não            | não            | 0,9 s  | 1,5 s | urgência acelera pulso e ondas |
| completed | lento  | não       | sim            | não            | 1,6 s  | não   | anel, rajada e check         |
| error     | não    | não       | não            | não            | 0,42 s | não   | cintilar, tremor e X         |
| inactive  | lento  | não       | sim            | não            | 3,4 s  | não   |                              |

`HologramView.apply` é idempotente: a chave `AppliedConfiguration(state, urgency, reducesMotion, rests, style)` evita refazer cores e animações para o mesmo valor. `refreshMotion` funciona porque `reducesMotion` está na chave.

Pausa por visibilidade (`HologramVisibilityMonitor`): janela oculta ou oclusa (`NSWindow.didChangeOcclusionStateNotification`), telas dormindo e sistema dormindo (`NSWorkspace`) removem as animações e as retomam ao voltar. Só reage a notificações; sem elas, nada pausa. `HologramEnvironment` reúne o que a view lê do sistema (preferência de movimento, centros de notificação, visibilidade) para os testes injetarem.

Desempenho: o brilho dos traços usa `shadowPath` (contorno do traço calculado uma vez em `LayerSpec`), sem sombra por conteúdo; as membranas do ULTRON têm contorno próprio (`MascotGeometry.blobOutline`) porque o contorno do sistema muda de estrutura e não interpola, e animam `path` e `shadowPath` juntos. O morph só roda em thinking e working. O núcleo não tem sombra.

API só de teste (`isAnimating`, `spinners`, `infiniteAnimationKeys`...) fica em `Tests/StarkBarTests/HologramView+Testing.swift`.

## Superfícies de apresentação

`PresentationSurfaceController` (`App/Presentation/`) é a fronteira entre o modelo de lanes e o lugar onde os hologramas aparecem: `show`, `hide`, `recover`, `update(lanes:)`, `apply(preferences:)`, `refreshMotion` e os efeitos (`pulseActivity`, `glitchFailure`). Há três implementações: `TouchBarSurface` (adapta `TouchBarController`, a ponte global e o `RecoveryWatcher`), `FloatingHUDController` (`NSPanel` não ativável, em todos os Spaces, que hospeda a mesma `TouchBarStatusView`, com zoom `HUDLayout.baseZoom × hudSize.scale`, posição por `hudPosition` sobre o `visibleFrame` da tela e arraste opcional) e `MenuBarPresenter` (item de status com bolinhas por agente e contagem de ativos; menu com cada agente, estado e ações).

`PresentationRouter` escolhe a superfície com `PresentationResolution.resolve(requested:touchBarUsable:)`: `automatico` usa a Touch Bar quando ela é utilizável (hardware, TouchBarServer e ponte global) e o HUD caso contrário; `touchBar` sem Touch Bar utilizável cai no HUD, e o motivo aparece no Diagnóstico (linha "Superfície ativa"). A troca ao mudar a preferência é imediata: a superfície anterior some, a nova recebe preferências e lanes e aparece se houver agente visível. A disponibilidade só é sondada de novo quando a superfície pedida muda. As superfícies secundárias são criadas sob demanda. Toque num holograma (HUD) e a ação principal do menu usam o mesmo `AgentTapActionRunner`; as demais ações do menu passam por `AssistantCoordinator.handleSurfaceAction`.

## Estatísticas do sistema

A feature mostra leituras reais do Mac (CPU, RAM, GPU, armazenamento, temperatura, rede, bateria e ventoinha) na Touch Bar, no HUD e no menu. Ela se divide em um núcleo portável (só `Foundation`) e uma camada macOS que lê os sensores e desenha.

```mermaid
flowchart LR
  subgraph MAC["Camada macOS: Integration/Metrics"]
    CPU["CPUUsageSampler: host_processor_info"]
    MEM["MemoryUsageSampler: host_statistics64"]
    GPU["GPUUsageSampler: IORegistry"]
    STO["StorageUsageSampler: volume"]
    NET["NetworkRateSampler: getifaddrs"]
    BAT["BatterySampler: IOKit"]
    THM["ThermalSampler: SMC Intel"]
    MAC1["MacMetricsSampler: despacha por métrica"]
  end
  CPU --> MAC1
  MEM --> MAC1
  GPU --> MAC1
  STO --> MAC1
  NET --> MAC1
  BAT --> MAC1
  THM --> MAC1
  MAC1 -->|"MetricsSampling.sample"| HUB["SystemMetricsSampler (hub, MainActor)"]
  PREF["StatsPreferences"] -->|"apply(stats:)"| HUB
  VIS["setVisible(_:forSurface:)"] --> HUB
  HUB -->|"Task.detached utility"| MAC1
  HUB --> HIS["MetricsHistory: anel de 60 pontos por métrica"]
  HUB -->|"suaviza CPU e GPU em 3 amostras"| SNAP["MetricsSnapshot"]
  SNAP --> TP["ThresholdPolicy: calmo, atenção ou crítico"]
  SNAP --> STRIP["SystemStatsStripView: RingGaugeLayer ou SegmentBarLayer"]
  TP --> STRIP
  STRIP --> TB["Touch Bar: item com.starkbar.app.stats"]
  STRIP --> HUDV["HUD: faixa de 260 pt"]
  STRIP --> MENU["Menu da barra: submenu Estatísticas"]
  STRIP --> PRV["Preferências: prévia ao vivo"]
```

Fluxo e regras:

- `SystemMetricsProviding` (`Integration/`, `@MainActor`) é o que o `AssistantCoordinator` conhece: `apply(stats:)`, `setVisible(_:forSurface:)`, `latestSnapshot`, `onSnapshot` e `runtimeStatus`. O `SystemMetricsSampler` é a implementação real; `IdleMetricsProvider` e os dublês de teste (`FakeMetricsSampler`, `FakeSystemMetricsProvider`, `FakeMetricReaders`) a substituem. `MetricsSampling` (`Stats/`, `Sendable`) é a fronteira para os amostradores.
- **Pausa sem superfície visível:** o hub só coleta com `isEnabled`, ao menos uma métrica ligada e ao menos uma superfície visível (`touchBar`, `hud`, `menuBar` ou `preferencesPreview`, ids de `StatsSurfaceID`). Cada `StatsPresentingSurface` avisa por `onStatsVisibilityChange`; a Touch Bar reporta visível só com a ponte global disponível, o HUD enquanto está presente e não foi ocultado pelo usuário, a prévia das Preferências enquanto o painel Estatísticas está na tela e a barra de menus só enquanto o menu está aberto. Ao pausar, o timer é cancelado, a geração é incrementada (o resultado de uma coleta em voo é descartado) e nada fica agendado.
- **Coleta fora da main:** a cada tick o hub cria uma `Task.detached(priority: .utility)` que chama `sampleAll`; no máximo uma coleta em voo (tick durante uma coleta é ignorado). Mudar as métricas ligadas reinicia a coleta; mudar só o intervalo reagenda. Depois do primeiro resultado, métricas que dependem de duas leituras (CPU e rede, `notYetSampled`) ganham uma segunda coleta em até 0,5 s.
- **Suavização e histórico:** `MetricsHistory` é um anel por métrica (60 pontos). Só CPU e GPU são suavizadas (média móvel de 3 amostras no valor normalizado); o valor bruto mostrado continua o da leitura.
- **Limiares:** `ThresholdPolicy` (derivada de `StatsPreferences.thresholds`, saneada em `MetricThresholds.sanitized(for:)`) devolve `calm`, `attention` ou `critical` por leitura; só CPU, RAM, GPU, armazenamento e temperatura têm limites (a temperatura sempre em °C, a unidade só muda a exibição).
- **Nada inventado:** cada amostrador devolve `MetricReading.available` ou `.unavailable(metric, MetricUnavailableReason)`. Valores não finitos ou implausíveis (temperatura fora de 0...130 °C, RPM fora de 0...20 000) viram indisponíveis. A tira omite as indisponíveis e o Diagnóstico mostra o motivo (`MetricsRuntimeStatus.unavailable`).
- **Layout:** `StatsStripLayout` é puro. Orçamento de 800 pt na Touch Bar e 260 pt no HUD; passos de compactação (`ringSteps` e `barSteps`) tiram rótulos, reduzem medidores e espaços e, só no fim, escondem as métricas do final da lista (`hidden`). Sem métricas visíveis o tamanho é zero e o `TouchBarController` tira o item da barra (`itemIdentifiers(includingStats:)`) em vez de deixar espaço.
- **Apple Silicon:** `ThermalSampler` lê as chaves SMC de Intel (`TC0P`, `TG0P`, `F0Ac` e afins); em Apple Silicon devolve `notSupportedOnThisMac`. Os sensores HID privados ainda não existem (pendência no [ROADMAP.md](ROADMAP.md)).

Núcleo portável (`Stats/*` e `Core/StatsPreferences.swift`, só `Foundation`; `App/Strings+Stats.swift` também não importa nada além de `Foundation`): modelo de métricas, histórico, limiares, formatação, motivos de indisponibilidade e o protocolo `MetricsSampling`. Camada macOS: `Integration/Metrics/*` (`host_processor_info`, `host_statistics64`, IORegistry, `URLResourceKey`, `getifaddrs`, IOKit e `AppleSMC`), `SystemMetricsSampler`, `TouchBar/Stats/*` (Core Animation), `App/Presentation/StatsPresenting.swift` e os painéis. `PortableCoreImportsTests` lista os arquivos portáveis.

Testes: `StatsCoreTests` (modelo, histórico, limiares, formatação), `MetricSamplersTests` e `SystemMetricsSamplerTests` (leitores falsos e relógio injetado), `StatsStripLayoutTests`, `SystemStatsStripViewTests`, `StatsPresentationTests`, `StatsMetricsObserversTests`, `StatsPreferencesTests`, `StatsPreferencesPaneTests`, `StatsDiagnosticsTests` e `RealSensorsSmokeTests` (leitura real, sem asserir valores).

## Portabilidade

Núcleo portável: estado (`State/`), sessões (`Session/`), parser e catálogo de hooks (`Hooks/`), adaptadores e catálogo de agentes (`Agents/`), preferências (`Core/*Preferences*`), estatísticas (`Stats/`, `Core/StatsPreferences.swift`), seleção de lanes e `PresentationResolution`/`MenuBarModel`. Esses arquivos só importam `Foundation`; `PortableCoreImportsTests` mantém uma lista explícita deles e falha se algum importar `AppKit`, `Network`, `SwiftUI` ou outro framework de plataforma (e varre `Agents/`, `State/`, `Session/` e `Hooks/` mesmo para arquivos fora da lista).

```mermaid
flowchart TB
  subgraph PORT["Núcleo portável: só Foundation"]
    ST["State e Session"]
    HK["Hooks: parser e catálogo de eventos"]
    AG["Agents: catálogo e adaptadores"]
    PF["Preferências"]
    SS["Stats: métricas, histórico, limiares e formatação"]
    SEL["LaneSelector, PresentationResolution e MenuBarModel"]
  end
  CT["PlatformServices: LocalEventServing, ExternalOpening, ApplicationFocusing, PreferencesPersisting, PresentationSurfaceController"]
  subgraph PLAT["Camada de plataforma: macOS hoje"]
    SRV["LocalHTTPServer com Network"]
    UI["TouchBar, HUD, barra de menus e janelas com AppKit"]
    STO["PreferencesStore com UserDefaults"]
    MET["Amostradores de métricas e SystemMetricsSampler"]
    FOC["Foco de apps e abertura de URLs"]
    PRIV["Integration: APIs privadas e item de login"]
  end
  PORT --- CT
  CT --- PLAT
```

Camada de plataforma (macOS hoje): apresentação (`TouchBar/`, `App/Presentation/`, janelas), servidor HTTP (`LocalHTTPServer`, `Network`), foco e abertura de apps/URLs (`WorkspaceControlling`, `TapActionSystem`), armazenamento de preferências (`PreferencesStore`, `UserDefaults`) e APIs privadas (`Integration/`). Os contratos pequenos que um porte Linux ou Windows implementaria ficam em `App/Presentation/PlatformServices.swift`: `LocalEventServing` (servidor local), `ExternalOpening` (abrir URL e copiar), `ApplicationFocusing` (focar app), `PreferencesPersisting` (armazenamento) e `PresentationSurfaceController` (apresentação), reunidos em `PlatformServices`. Nenhum porte está implementado; o coordenador ainda não recebe um `PlatformServices` e usa as implementações macOS diretamente (pendência no `ROADMAP.md`). A sondagem de Touch Bar do roteador (`TouchBarCapability.liveProbe`) guarda o resultado por 30 s; a primeira consulta, na abertura do app, ainda roda `ioreg` e `pgrep` na thread principal.

## Testes

Estrutura: `Tests/StarkBarTests` (alvo `StarkBarTests`, depende só de `StarkBarCore`, `@testable import`) e `TestSupport/` com os helpers compartilhados. Há um único construtor de `AssistantEvent` (`EventFactory`).

Hermeticidade: `AssistantCoordinator` recebe `globalBridge`, `hookManager`/`hookManagerFactory`, `server`/`serverFactory` e `time`, todos com padrão de produção. Os testes usam `CoordinatorFixture` (HOME temporário via `TempHome`, `FakeGlobalBridge`, `FakeLoginItem`, suíte de `UserDefaults` descartável por teste). Nenhum teste lê ou grava `~/.claude`, `~/.cursor`, `~/.codex`, `~/.gemini`, `~/.copilot`, `UserDefaults.standard` ou a DFRFoundation real; `HermeticityTests` e `RealStateFingerprint` verificam isso no fim da suíte.

Tempo: `TimeSource` (`now`, `sleep`) é injetado em `DelayedTask`, `UrgencyClock`, `FeedbackScheduler`, `RecoveryWatcher` e `DemoRunner`. `TestClock` avança o relógio manualmente e acorda quem dorme; as esperas de teste usam `Eventually` ou expectations. Os eventos de teste ficam numa época fixa e `SessionManager.applying(_:)` (só em testes) aplica com `now` igual à hora do evento, sem depender do calendário.

Intermitência do servidor (corrigida): `LocalHTTPServerRobustnessTests` afirmava que a porta recusava conexão logo depois de `stop()`, mas `NWListener.cancel()` é assíncrono e o fechamento do socket vem depois; o teste agora espera `RawHTTP.refusesConnections(port:)` por `waitUntil`, sem depender de tempo fixo. A segunda causa era `RawHTTP.occupyPort()` abrir uma porta efêmera que outro processo podia reaproveitar; ela agora ocupa uma porta fora da faixa efêmera (`20_000...45_000`).

Servidor: `LocalHTTPServer` aceita porta 0 (efêmera) e expõe `listenEndpoint`, `activeConnectionCount` e `idleTimeout` configurável; escuta só em loopback.

Ambiente: `CompatibilityTests` é a única suíte que lê o ambiente real (modelo, TouchBarServer, DFRFoundation, seletores privados) e pode ser excluída com `swift test --skip CompatibilityTests`. Testes gráficos usam `GraphicalSession.require()` e pulam sem sessão. A geração de capturas é opt-in (`CaptureGenerationTests` com `STARKBAR_CAPTURE_DIR`, via `Scripts/dev.sh renders`).

Pacote: um só produto (`StarkBar`); o produto `.library(StarkBarCore)` foi removido por não ter consumidor externo (o alvo continua existindo e é o que os testes importam). Os frameworks de sistema são vinculados por `import`, sem `linkerSettings`. Modo de linguagem Swift 6 com concorrência estrita.

Scripts: só `Scripts/dev.sh` (zsh, `build`, `run`, `package`, `simulate`, `renders`, `capture`, `check`; aceita `--help` e valida argumentos). Ele reúne a verificação de pré-requisitos de compilação (macOS 13+, Command Line Tools, Swift 6), a montagem e a conferência do bundle em `build/StarkBar.app` (inclui o encaminhador), o empacotamento (zip e `.dmg` com `.sha256`) e a política de comentários. Instalar, desinstalar, diagnosticar e prever hooks são do app e têm testes com HOME temporário (`UninstallServiceTests`, `HookConfigurationTests`); nenhum teste roda o script de empacotamento nem toca em `/Applications`.

Guia de início e menu: `OnboardingViewModelTests` (modelo, com `FakeOnboardingEnvironment` e `$HOME` temporário), `OnboardingWindowTests` (janela fora da tela, sem gravar imagens), `OnboardingPreferencesTests` (schema 3 e migração), `StatusItemHealthTests` e `HooksHealthTests`. `CaptureGenerationTests` ganhou as capturas do guia (opt-in).

## Contexto que o código não carrega

- `MascotPalette`: os valores sRGB são os antigos `calibratedRed` convertidos pelo ColorSync (a reinterpretação direta mudaria até 0,11 por canal), então a tela é a mesma de antes da migração.
- `MascotRig`: `.still` não gira, mas continua sendo corpo rígido (recebe o tremor do erro e o balanço do glitch e preserva o ângulo ao reiniciar); é assim que membranas, poeira e raios do ULTRON participam dos efeitos. FRIDAY (prisma hexagonal), EDITH (estrelas e órbitas) e Vision (anéis, satélites e pedra da mente) têm rig próprio e participam dos mesmos efeitos.
- `HologramPresentation`: um `CATransaction` completion não serve para ocultar ao fim da saída, porque numa janela sem renderização ele nunca dispara; por isso a ocultação é um `DelayedTask`.
- `HologramView.apply(reducesMotion:)`: `nil` lê a preferência atual uma única vez; mudar o ajuste troca o perfil e reinicia as animações sem fingir mudança de estado, e repetir o valor não reinicia nada.
- `HologramVisibilityMonitor`: janelas da Touch Bar podem não reportar oclusão; sem notificação o estado continua "visível", o lado seguro.
- `DelayedTask`: `Task.sleep` só reage ao cancelamento de forma cooperativa; a ação confere `Task.isCancelled` e a geração antes de rodar, o que fecha a corrida com um novo `schedule` ou `cancel`.
- `Logger`: estado compartilhado entre threads (servidor, main, testes); o `NSLock` serializa o formatter e o nível. O destino das linhas é injetável para os testes conferirem que nada sensível é registrado.
- `SystemCloseBoxControl`: só informa se `DFRSystemModalShowsCloseBoxWhenFrontMost` existe e se é uma função vazia (no macOS de referência é); o app nunca a chama, e a recuperação periódica cobre o X do sistema.
- `HookEntryCatalog`: a primeira linha do encaminhador instalado é `# starkbar-forwarder-version: N` (única exceção de comentário, exigida pelo instalador); cópias antigas não têm a linha. O cabeçalho `X-Jarvis-Hook` vem de quando o projeto se chamava JarvisClaude: existe só para migração (instalar e remover reconhecem essas entradas como nossas, sem duplicar) e nunca é gravado de novo.
- `HookConfigurationManager`: `[String: Any]` não preserva a ordem das chaves do usuário; `.sortedKeys` mantém a saída estável e idempotente. A instalação lê todos os arquivos antes de gravar e volta ao backup se algo falhar depois da primeira gravação.
- `PreferencesStore`: preferências gravadas antes do guia de início existir vêm de quem já usa o app, então o guia não reabre para elas.
- Testes: `SessionManager+Testing` aplica o evento com `now` igual ao horário dele, porque o relógio real faria eventos de horário fixo expirarem; `RawHTTP` usa porta fixa fora da faixa efêmera do macOS (49152 a 65535) para o ocupante de porta, pois uma efêmera liberada pode ser tomada por qualquer conexão de saída; `LocalHTTPServer.stop()` não espera o cancelamento do `NWListener`, então o fechamento da porta se aguarda com `waitUntil`.

## Convenções do código

- Swift 6 com concorrência estrita (`swiftLanguageModes: [.v6]`); tipos de interface são `@MainActor`. Agendamentos da interface e da coordenação usam `DelayedTask` (`Task` + `Task.sleep`), nunca `DispatchWorkItem` nem `asyncAfter` (exceção: o `LocalHTTPServer` agenda o timeout ocioso e a nova tentativa na própria fila serial), e recebem o relógio por `TimeSource` para os testes controlarem o tempo.
- `@unchecked Sendable` só aparece nestes tipos de `Sources/`, cada um com a sincronização que sustenta a promessa: `SessionManager` (todo o estado mutável atrás de um `NSLock`; é chamado pela fila do servidor e pela main); `LocalHTTPServer` (listener, estado e geração atrás de um `NSLock`; contadores de conexão e `ConnectionHandler` só são tocados na fila serial do servidor); `PreferencesStore` (guarda só um `UserDefaults`, que é seguro entre threads, e não tem estado mutável); `Logger.Sink`, `AccentPalette.Cache` e `CGColorCache` (dicionários e saída atrás de um `NSLock`); `PipeReader` (leitura numa fila global, resultado atrás de `NSLock` e `DispatchSemaphore`); `ObserverToken` (só propriedades imutáveis; remove o observador no `deinit`). Tipos novos com essa marca precisam entrar nesta lista com a justificativa.
- Sem comentários no código, exceto o exigido por linguagem ou ferramenta (shebang, `// swift-tools-version:`, diretivas de ferramenta, a linha de versão do encaminhador): o código se explica pelos nomes e o porquê mora nestes documentos. Sem `MARK`, `TODO` nem `FIXME` (pendências vão para o [ROADMAP.md](ROADMAP.md)). `Scripts/dev.sh check` e `NoCommentsPolicyTests` garantem a regra; exceções só na lista explícita do script.
- Arquivos pequenos e coesos; um tipo principal por arquivo.
- Strings de interface em `Strings` (por namespace), nunca literais espalhados; limites e tempos de `StarkBarPreferences.Limits`/`Defaults` ou `SessionTimeouts`.
- Dependências externas (arquivos do usuário, `UserDefaults`, a DFRFoundation, o servidor, o relógio) entram por injeção com padrão de produção, para o teste substituir por dublês.

## Gotchas de Core Animation e APIs privadas

- **Não defina `frame` numa `CALayer` cujo `transform` não seja a identidade.** O `frame` é derivado do `transform` e a posição sai errada. Defina `bounds` e `position`. É por isso que o layout dos hologramas só aplica `scale` num `unitLayer` e deixa as camadas filhas na grade de 30 pt.
- Animações de `path` só interpolam se os dois caminhos têm a mesma estrutura de elementos; por isso as membranas do ULTRON usam `MascotGeometry.blobOutline` e animam `path` e `shadowPath` juntos.
- Brilho por sombra de conteúdo é caro numa camada que anima; use `shadowPath` calculado uma vez.
- Animações infinitas precisam ser removidas quando a lane some, a janela é oculta ou o sistema dorme (`HologramVisibilityMonitor`); caso contrário a CPU sobe sem nada visível.
- `Timer` na main só dispara com o menu aberto se estiver em `.common` (`CommonModeTimer`).
- O salto servidor → main usa `DispatchQueue.main.async` (FIFO) para preservar a ordem dos eventos; `Task { @MainActor }` não garante ordem.
- O macOS retira a barra modal em algumas trocas de app e pelo X do sistema; a reapresentação periódica e o item "Mostrar na Touch Bar" existem por isso. Os seletores privados (`presentSystemModalTouchBar:placement:systemTrayItemIdentifier:` e `dismissSystemModalTouchBar:`) e os símbolos da `DFRFoundation` podem mudar a cada versão do macOS; só `Integration/` os conhece e `PrivateAPIAvailability` verifica a presença antes de usar.

## Evolução

O planejamento e a pesquisa sobre hooks de outros agentes estão em [ROADMAP.md](ROADMAP.md).
