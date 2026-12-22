# Roadmap do Stark Bar

Documento de pesquisa e planejamento, iniciado em 20/12/2026 e atualizado em 21/12/2026. As seções 1 a 3 e 5 registram a pesquisa e as decisões da época; para o comportamento atual do app, a fonte é [ARCHITECTURE.md](ARCHITECTURE.md).

## Estado atual das fases

| Fase | Assunto | Estado |
| --- | --- | --- |
| A | Base (preferências, abrir ao iniciar sessão, guia de início, diagnóstico) | Implementada |
| B | Informação por movimento (urgência, satélites, falha de ferramenta) | Implementada |
| D | Toque para focar o app do agente | Implementada (ações por agente; validação do toque na barra global em hardware pendente) |
| F0 a F3 | Catálogo de agentes, Codex CLI, Gemini CLI e Copilot CLI | Implementadas e validadas só com fixtures de payload; nenhuma dessas CLIs foi exercitada de verdade |
| E | Anel de uso de contexto do JARVIS (`statusLine`) | Planejada, sem código |
| C | Personalidade (modo ambiente, sons) | Planejada, sem código |
| G | Aprovação automática de ferramentas de baixo risco | Planejada, sem código; exige auditoria de segurança dedicada |
| F4 e F5 | Aider e Windsurf | Planejadas, sem código |
| Estatísticas | Estatísticas do sistema na Touch Bar, no HUD e no menu | Implementada em Macs Intel; temperatura e ventoinha em Apple Silicon pendentes; validação na Touch Bar física pendente |
| Linux e Windows | Outras plataformas | Não existem; só a fronteira portável do núcleo |

O que ficou NÃO CONFIRMADO depende de teste no hardware ou no aplicativo real e está listado como tarefa de verificação nas fases. O texto das fases abaixo descreve o plano original e pode citar arquivos e nomes que não existem no código atual.

Legenda das verificações:

- CONFIRMADO: descrito na documentação oficial consultada ou visto no ambiente local.
- NÃO CONFIRMADO: não há fonte oficial suficiente; exige teste no hardware real antes de depender do comportamento.
- INEXISTENTE: a documentação oficial mostra que o recurso não existe.

## 0. Estado na época da pesquisa (histórico)

Resumo do código lido em 20/12/2026, antes das ondas de revisão. Vários itens abaixo já mudaram; para o estado atual, veja [ARCHITECTURE.md](ARCHITECTURE.md).

Fluxo: hook do agente, `LocalHTTPServer` (127.0.0.1:53777), `RequestValidator`, `HookEventParser`, `SessionManager` + `StateMachine`, `AssistantCoordinator`, `TouchBarViewController`, `TouchBarStatusView`, `HologramView` (JARVIS e ULTRON), `NativeTouchBarBridge` (APIs privadas, placement 0).

Pontos do código que condicionam o roadmap:

- `AssistantEventKind` tem 10 casos e `AssistantState` tem 7. Não há representação de falha de ferramenta, subagente, compactação, uso de contexto ou decisão de permissão.
- `AgentSource` e `MascotKind` são enums fechados. Há `switch` exaustivos e `MascotKind.allCases` em `AssistantState.swift`, `MascotPalette.swift`, `RequestValidator.swift`, `HookEventParser.swift`, `SessionManager.swift` (criação das lanes) e `TouchBarStatusView.swift` (largura fixa pelo número de mascotes). Adicionar agentes exige tocar todos esses pontos.
- `LocalHTTPServer` responde `200` vazio imediatamente após validar. Não há corpo de resposta por rota; a Fase G precisa dele apenas para a aprovação automática, que é imediata (não existe resposta adiada).
- Na época, `HookConfigurationManager` instalava nove eventos do Claude Code com `timeout: 2` e oito do Cursor; hoje são 13 e 10 (`HookEntryCatalog`). Não conhece `statusLine`.
- Constantes fixas em `AssistantCoordinator` (`completedHold` 4,2 s, `errorHold` 5 s, `staleCheckInterval` 20 s) e em `SessionManager` (30 min e 10 min). `AppConfiguration` só lê argumentos de linha de comando.
- O holograma ocupa um slot de 30 x 30 pt (`TouchBarStatusView.slotSide`). O raio externo desenhado é 12,15 pt, sobrando cerca de 2,8 pt até a borda do slot.

Nota de sincronização: este roadmap foi escrito a partir do código lido no início da pesquisa. Ao concluí-lo (20/12/2026, por volta de 08:57), a árvore já continha alterações feitas por outro agente, posteriores à leitura e não feitas por esta pesquisa: `toolFailed`, `subagentStarted` e `subagentStopped` em `AssistantEventKind`, `Session/SubagentTracker.swift`, `Session/AgentSession.swift`, `Session/LaneBuilder.swift`, `State/AgentLane.swift`, `State/WaitUrgency.swift`, `App/UrgencyClock.swift`, `App/DemoScript.swift`, `Core/StarkBarPreferences.swift`, `TouchBar/GlitchEffect.swift`, `TouchBar/SatelliteField.swift`, `TouchBar/HologramAnimations.swift` e testes `*Signals*`, `WaitUrgencyTests` e `SignalRenderTests`. Ou seja, grande parte da Fase B e parte da Fase A (preferências, contrato de eventos de falha e subagente) já existe em forma própria, com nomes diferentes dos propostos aqui. Quem implementar a seguir deve: (1) tratar os itens correspondentes das Fases A e B como "reconciliar e completar", não como trabalho novo; (2) usar os tipos já existentes (`StarkBarPreferences`, `AgentLane`, `SubagentTracker`) no lugar de `AppSettings` e dos nomes de arquivo sugeridos; (3) conferir o que ainda falta: `PreCompact`, `PostCompact`, `PermissionDenied`, `Interrupt` (correção do mapeamento), `contextFraction`, assistente de hooks por versão, login item, janela de preferências e a sonda de toque.

Defeitos e riscos encontrados durante a pesquisa (devem entrar na Fase A, salvo se a árvore atual já os corrigiu; conferir):

1. CORRIGIDO (Onda 1, item 6): `Interrupt` e `PostToolUseFailure` com `is_interrupt` agora viram `turnAborted` (idle), não erro. A documentação oficial define `Interrupt` como interrupção do turno (Esc); o evento existe desde o Claude Code 2.1.335 e o `Stop` não roda nesse caso. `TOUCHBAR.md` foi corrigido (antes dizia que o Esc não gera hook). O instalador agora grava `Interrupt` em `HookEntryCatalog.claudeEvents` (é preciso reinstalar os hooks); a checagem automática da versão do Claude Code continua pendente (a pré-visualização apenas informa a versão mínima 2.1.335).
2. O `starkbar-forward-event.sh` responde `{"permission":"allow"}` para `preToolUse`, `beforeShellExecution`, `beforeMCPExecution` e `subagentStart`. Só `preToolUse` está instalado hoje, mas a resposta explícita de allow pode ser interpretada como decisão e suprimir o pedido de aprovação do Cursor. Isso não está documentado (ver item 3.5). Precisa de teste e, se confirmado, a resposta deve ser neutra. Decisão do usuário (resolvida): trocar o `allow` explícito por uma resposta neutra depois do teste real.
3. A deduplicação do `SessionManager` usa evento, ferramenta e notificação, mas não identifica subagente. Com `SubagentStart` e `SubagentStop` simultâneos será preciso incluir `agent_id` na impressão digital.
4. Quando o usuário nega um pedido de permissão no diálogo, o Claude Code não dispara `PostToolUse` nem `PermissionDenied` (este só existe para negações do modo auto). O JARVIS fica em `waiting` até `Stop` ou `Interrupt`. O evento `Interrupt` com `reason: "permission_denied"` resolve isso, mas só depois que for instalado.
5. O Cursor nunca entra em `waiting`: nenhum evento do Cursor sinaliza pedido de aprovação sem que o próprio hook decida (ver item 3.5).
6. Os payloads HTTP do Claude Code chegam inteiros ao servidor, inclusive campos sensíveis (`tool_input`, `last_assistant_message`, `error`, `compact_summary`, `transcript_path`). Hooks HTTP não permitem filtrar na origem. Regra mantida: o servidor extrai apenas uma lista fechada de campos, não grava nem registra o corpo, e descarta o restante da memória. Falta um teste automatizado que garanta isso (Fase A).

## 1. Tabela de verificação

### 1.1 Claude Code: hooks (ponto 1)

Fonte principal: [Hooks reference](https://code.claude.com/docs/en/hooks), consultada em 20/12/2026. Versão local: Claude Code 2.1.353. `~/.claude/settings.json` local: hooks do Stark Bar instalados (nove eventos, tipo `http`, `timeout: 2`), sem `statusLine`.

| Item | Situação | Detalhes e fonte |
| --- | --- | --- |
| `SubagentStart` | CONFIRMADO | Dispara ao criar ou retomar subagente. Campos além dos comuns: `agent_id`, `agent_type`. Matcher por tipo de agente. Não bloqueia a criação. Seção SubagentStart da referência. |
| `SubagentStop` | CONFIRMADO | Campos: `agent_id`, `agent_type`, `stop_hook_active`, `agent_transcript_path`, `last_assistant_message` (sensível), `background_tasks`, `session_crons`. O Stark Bar só deve ler `agent_id` e `agent_type`. |
| Eventos dentro de subagentes | CONFIRMADO | Hooks de ferramenta também disparam dentro do subagente e trazem `agent_id` e `agent_type` nos campos comuns. Permite saber que o trabalho vem de um subagente. |
| `PreCompact` | CONFIRMADO | Campos: `trigger` (`manual` ou `auto`), `custom_instructions` (sensível no modo manual). Pode bloquear a compactação por exit 2 ou `decision: "block"`; o Stark Bar nunca deve bloquear (resposta `200` vazia). |
| `PostCompact` | CONFIRMADO | Campos: `trigger`, `compact_summary` (sensível). Sem controle de decisão. |
| `StopFailure` | CONFIRMADO | Já instalado. Campos: `error` (`rate_limit`, `authentication_failed`, `billing_error`, `server_error`, `max_output_tokens`, `unknown` e outros), `error_details`, `last_assistant_message` (texto do erro de API). Saída ignorada. Só `error` é útil e seguro. |
| `Interrupt` | CONFIRMADO | Requer 2.1.335 ou superior. Campos: `source` (`user`, `session`, `system`), `reason` (`stop`, `permission_denied`, `rewind`, `other`), `via`. Timeout padrão de 30 s. O parser o mapeia para `turnAborted` e o instalador o grava (`HookEntryCatalog.claudeEvents`). |
| `PostToolUseFailure` | CONFIRMADO | Campos: `tool_name`, `tool_use_id`, `error` (sensível), `is_interrupt`, `duration_ms`. Não dispara para ferramentas rejeitadas antes de executar nem para negações de permissão. Não está instalado hoje no Claude Code. |
| `PermissionRequest` | CONFIRMADO | Já instalado. Dispara quando o Claude Code está prestes a pedir permissão, antes do diálogo (imediato, ao contrário de `Notification` com `permission_prompt`, que espera cerca de 6 s). Campos: `tool_name`, `tool_input` (sensível), `permission_suggestions`, `mcp_server` para MCP. Não dispara para pedidos de rede de comando em sandbox. |
| `PermissionDenied` | CONFIRMADO, escopo estreito | Só dispara quando o classificador do modo auto nega. Não dispara quando o usuário nega no diálogo, nem por regra `deny`, nem por hook `PreToolUse`. Campos: `tool_name`, `tool_input`, `tool_use_id`, `reason`. Útil para animação, não substitui `Interrupt`. |
| `Notification` | CONFIRMADO | Já instalado. Tipos incluem `permission_prompt`, `idle_prompt`, `elicitation_dialog`, `elicitation_url_dialog`, `agent_needs_input`, `agent_completed`, `quota_auto_resume_*`. `idle_prompt` chega cerca de 60 s depois do fim da resposta. |
| Hook HTTP devolve decisão de permissão | CONFIRMADO, com limites | Corpo `2xx` com JSON `{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}` ou `"deny"` (com `message` e `interrupt` opcionais). Valores válidos do evento: somente `allow` e `deny`. O valor `ask` existe apenas em `PreToolUse` (`permissionDecision`: allow, deny, ask, defer). Para devolver a decisão ao diálogo normal basta responder `2xx` vazio, `2xx` sem `decision`, ou falhar. Seções PermissionRequest decision control e HTTP response handling. |
| Timeout máximo e padrão | CONFIRMADO | Padrão de 600 s para `command`, `http` e `mcp_tool`; configurável por `timeout` (segundos). Na instalação atual o Stark Bar usa 2 s. `SessionEnd` tem orçamento de 1,5 s por padrão. Seção Timeouts. |
| Servidor não responde, erro de conexão, status não-2xx, corpo inválido | CONFIRMADO | Todos são erro não bloqueante: a ação segue o fluxo normal (no caso de permissão, o diálogo aparece). Timeout cancela o hook e descarta a saída; na maioria dos eventos nenhuma decisão é aplicada. Seção HTTP response handling. |
| `onFailure: "block"` | CONFIRMADO, proibido para o Stark Bar | Em `PermissionRequest`, falha ou timeout com `onFailure: "block"` passa a negar o pedido. O Stark Bar nunca deve definir esse campo. |
| Terminal mostra o diálogo enquanto o hook HTTP espera | NÃO CONFIRMADO, sem impacto no desenho atual | A documentação só diz que, em hospedeiros do SDK (`canUseTool`, VS Code, Desktop), o hook roda em paralelo ao diálogo e vale quem decidir primeiro. Para o terminal nada é dito. Como a Fase G passou a responder de imediato (aprovação automática por nome da ferramenta, sem espera por toque), o atraso do diálogo deixou de ser um risco da fase. O teste fica apenas como informação. |
| Restrições de política | CONFIRMADO | `allowedHttpHookUrls` pode bloquear a URL local; com sandbox do Bash ligado a origem `127.0.0.1` precisa estar em `sandbox.network.allowedDomains`; `allowManagedHooksOnly` desliga hooks do usuário. O assistente de hooks deve detectar e avisar. |
| Desconhecimento de eventos novos por versões antigas | NÃO CONFIRMADO | Não há garantia documentada de como versões antigas tratam um nome de evento desconhecido em `settings.json`. O assistente deve ler `claude --version` e instalar apenas eventos suportados (`Interrupt` a partir de 2.1.335). |

### 1.2 Claude Code: statusLine (ponto 2)

Fonte: [Customize your status line](https://code.claude.com/docs/en/statusline). `~/.claude/settings.json` local não tem `statusLine` (verificado apenas pela estrutura de chaves).

| Item | Situação | Detalhes |
| --- | --- | --- |
| Formato da entrada | CONFIRMADO | JSON em stdin com, entre outros: `model.id`, `model.display_name`, `context_window.used_percentage`, `context_window.remaining_percentage`, `context_window.context_window_size`, `context_window.total_input_tokens`, `context_window.current_usage`, `cost.total_cost_usd`, `cost.total_duration_ms`, `rate_limits.five_hour.used_percentage` (só assinantes), `session_id`, `cwd`, `workspace.*`, `transcript_path`, `version`. |
| Uso de contexto | CONFIRMADO | `used_percentage` é o total de tokens de entrada como percentual da janela de auto-compactação (a partir da v2.1.336) ou de `context_window_size` se a auto-compactação estiver desligada. Pode ser `null` no começo da sessão e após `/compact` até a próxima chamada. Para percentual da janela inteira: `total_input_tokens * 100 / context_window_size`. Na prática 100 % significa compactação iminente, semântica adequada ao anel. |
| Campos sensíveis na mesma entrada | CONFIRMADO | `cwd`, `workspace.*`, `transcript_path`, `session_name`, `pr.url`. O encaminhador deve usar lista fechada: `session_id`, `context_window.used_percentage`, `context_window.context_window_size`, opcionalmente `model.display_name` e `cost.total_cost_usd`. |
| Frequência | CONFIRMADO | Executa uma vez ao iniciar ou retomar a sessão e depois a cada mensagem do assistente, fim de `/compact`, mudança do modo de permissão, alternância do modo vim, mudança do comando, e ao expirar `refreshInterval` (opcional, mínimo 1 s). Atualizações são agrupadas em 300 ms; execução em andamento é cancelada por uma nova. A statusline fica oculta temporariamente durante diálogos de permissão. |
| Contrato da saída | CONFIRMADO | O Claude Code só mostra a saída se o script terminar com exit 0 e imprimir algo; saída vazia ou exit diferente de zero deixa a linha em branco. Scripts lentos bloqueiam a atualização. |
| Configuração | CONFIRMADO | Objeto único `statusLine` com `type: "command"`, `command`, `padding` e `refreshInterval` em `~/.claude/settings.json` (usuário) ou no projeto. Só existe um comando: não há lista nem encadeamento nativo. Configuração de projeto prevalece sobre a do usuário. Exige confiança no diretório de trabalho (workspace trust). `allowManagedHooksOnly` e `disableAllHooks` desativam a statusline do usuário. |
| Não sobrescrever statusLine existente | Procedimento proposto, não é recurso oficial | Se `statusLine` não existir: instalar o script do Stark Bar. Se existir: instalar um wrapper que lê stdin uma vez, envia a lista fechada ao servidor em segundo plano (limite de 0,5 s) e executa o comando original com o mesmo stdin e devolve sua saída intacta; o comando original e os campos `padding` e `refreshInterval` ficam salvos em um manifesto do Stark Bar para restauração exata na desinstalação. Exige confirmação explícita, backup e pré-visualização. Se o usuário recusar, o anel de contexto fica desligado. Decisão do usuário (resolvida): o modo encadeado com a `statusLine` já existente é aceito. |
| statusLine em IDE e app Desktop | NÃO CONFIRMADO, agora relevante | A página de statusline não detalha se extensões de IDE e o app Desktop executam o comando. As páginas da extensão do VS Code ([uso](https://code.claude.com/docs/en/vs-code), [configurações](https://code.claude.com/docs/en/vs-code-settings)) dizem que `~/.claude/settings.json` é compartilhado com a CLI (hooks incluídos), mas não mencionam `statusLine`. Como o Claude Code do usuário roda no VS Code (decisão da Fase D), tratar o anel como disponível apenas quando o `claude` roda como CLI no terminal integrado até teste real no painel da extensão (ver Fase E). |
| Variáveis de ambiente do processo do Claude Code no comando | NÃO CONFIRMADO, sem uso previsto | Seria útil para sugerir o aplicativo hospedeiro, mas a Fase D já usa o VS Code como padrão (decisão do usuário), então o encaminhamento de `__CFBundleIdentifier` e `TERM_PROGRAM` saiu do escopo. |

### 1.3 Cursor hooks (ponto 3)

Fonte: [cursor.com/docs/hooks](https://cursor.com/docs/hooks), consultada em 20/12/2026. Aviso de confiabilidade: a página devolvida pela ferramenta de consulta chegou com marca "Agents Window hooks / SpaceXSI Docs / Grok Build" no lugar de "Cursor" em vários trechos (provável espelho com substituição de nomes). O esquema (`~/.cursor/hooks.json`, `version: 1`, eventos em camelCase, variáveis `CURSOR_*`) é o do Cursor, mas a confirmação final deve vir de uma captura real dos payloads no Cursor instalado (tarefa da Fase A). O instalador grava dez eventos do Cursor (`HookEntryCatalog.cursorEvents`), sem `timeout`.

| Item | Situação | Detalhes |
| --- | --- | --- |
| Lista de eventos de agente | CONFIRMADO | `sessionStart`, `sessionEnd`, `preToolUse`, `postToolUse`, `postToolUseFailure`, `subagentStart`, `subagentStop`, `beforeShellExecution`, `afterShellExecution`, `beforeMCPExecution`, `afterMCPExecution`, `beforeReadFile`, `afterFileEdit`, `beforeSubmitPrompt`, `preCompact`, `stop`, `afterAgentResponse`, `afterAgentThought`. Eventos de Tab: `beforeTabFileRead`, `afterTabFileEdit`. Evento de aplicativo: `workspaceOpen`. |
| Campos comuns | CONFIRMADO | `conversation_id`, `generation_id`, `model`, `model_id`, `model_params`, `hook_event_name`, `cursor_version`, `workspace_roots`, `user_email` (sensível), `transcript_path`. |
| `subagentStart` | CONFIRMADO | Entrada: `subagent_id`, `subagent_type` (`generalPurpose`, `explore`, `shell`), `task` (sensível), `parent_conversation_id`, `tool_call_id`, `subagent_model`, `is_parallel_worker`, `git_branch`. Saída: `permission` allow ou deny (`ask` é tratado como deny). Encaminhar só `subagent_id`, `subagent_type`, `is_parallel_worker`. |
| `subagentStop` | CONFIRMADO | Entrada: `subagent_type`, `status` (`completed`, `error`, `aborted`), `duration_ms`, `tool_call_count`, `modified_files` (sensível), `summary` (sensível), `task`. Encaminhar só `subagent_type`, `status`, `duration_ms`. Observação: não traz `subagent_id` na tabela de entrada consultada; a contagem de satélites do ULTRON deve ser por contador, não por identificador. |
| `postToolUseFailure` | CONFIRMADO | Entrada: `tool_name`, `error_message` (sensível), `failure_type` (`error`, `timeout`, `permission_denied`), `duration`, `is_interrupt`. Encaminhar só `tool_name`, `failure_type`, `is_interrupt`. Já instalado, hoje tratado como fim normal de ferramenta. |
| `preCompact` | CONFIRMADO | Entrada: `trigger`, `context_usage_percent`, `context_tokens`, `context_window_size`, `message_count`, `is_first_compaction`. Observacional. É a única medida de uso de contexto do Cursor e só existe na hora da compactação; anel contínuo do ULTRON não é possível. |
| `afterFileEdit` | CONFIRMADO | Entrada: `file_path`, `edits[].old_string/new_string`. Altamente sensível; se usado, encaminhar somente o evento (sem caminho nem conteúdo). Sem uso previsto no roadmap. |
| `beforeMCPExecution` e `beforeShellExecution` | CONFIRMADO | Entrada inclui `command`, `cwd` (shell) ou `tool_name`, `tool_input`, `mcp_server_name` (MCP). Saída: `permission` allow, deny ou ask, com `user_message` e `agent_message`. |
| Algum hook responde permissão ou ask | CONFIRMADO, com limites | `beforeShellExecution` e `beforeMCPExecution` aceitam `ask` e `deny`. `preToolUse` aceita `allow` e `deny`; `ask` é aceito pelo esquema mas não é aplicado hoje. `subagentStart` só allow ou deny. Com várias fontes, `deny` vence `ask`, que vence `allow`. |
| Evento que sinaliza pedido de aprovação do Cursor | INEXISTENTE | Não há equivalente a `PermissionRequest` ou `Notification`. O único sinal seria o próprio hook devolver `ask`, o que muda o comportamento do Cursor. Por isso o ULTRON não tem estado `waiting` por observação. |
| Falhas e timeouts | CONFIRMADO | Para hooks de permissão, JSON inválido ou fora do esquema bloqueia a ação. Crash, timeout e exit diferente de 0 ou 2 liberam a ação, salvo `failClosed: true`. `timeout` em segundos, padrão da plataforma (não documentado). |
| Resposta `allow` do encaminhador atual suprime o pedido do Cursor | NÃO CONFIRMADO | O Cursor diz apenas que decisões são mescladas. Não diz se `allow` explícito de um hook em `preToolUse` dispensa o diálogo nativo. Testar com um comando que normalmente pede aprovação. Também testar se a resposta `{}` é aceita como esquema válido em hooks de permissão. |
| Saída com `status` do `stop` | CONFIRMADO | `status`: `completed`, `aborted`, `error`; o parser atual já usa. |

### 1.4 Outros agentes (ponto 4)

Resumo: três agentes têm hooks de ciclo de vida oficiais e utilizáveis (Codex CLI, Gemini CLI, GitHub Copilot CLI); Aider só tem comando de notificação; o Windsurf passou por mudança de produto e precisa de verificação adicional.

| Agente | Mecanismo oficial | Situação | Formato, eventos e limites |
| --- | --- | --- | --- |
| Codex CLI | `hooks.json` em `~/.codex/hooks.json` (ou `$CODEX_HOME`) e `.codex/hooks.json` de projeto confiável, ou bloco `[hooks]` em `config.toml` | CONFIRMADO ([Codex hooks](https://developers.openai.com/codex/hooks)) | Mesmo desenho do Claude Code: evento, grupo de matcher, lista de handlers. Eventos: `SessionStart`, `SessionEnd`, `SubagentStart`, `SubagentStop`, `PreToolUse`, `PermissionRequest`, `PostToolUse`, `PreCompact`, `PostCompact`, `UserPromptSubmit`, `Stop`, `Interrupt`, `PreModelRequest`, `PostModelRequest`. Handlers `command` e `mcp_tool` (prompt e agent são ignorados). Não há handler HTTP documentado. Entrada comum: `session_id`, `transcript_path`, `cwd`, `hook_event_name`, `model`, `turn_id`, `permission_mode`. `PermissionRequest` aceita `allow` ou `deny` ou nenhuma decisão (fluxo normal). Hooks não gerenciados exigem revisão e confiança por hash via `/hooks`; qualquer alteração exige nova revisão, então a instalação automática não basta: o usuário precisa confiar. Timeout padrão 600 s; `SessionEnd` e `Interrupt`, 1 s (máximo 3 s). Parece não existir erro de turno separado (`StopFailure`). |
| Gemini CLI | `hooks` em `settings.json` (`~/.gemini/settings.json`, projeto ou sistema) | CONFIRMADO ([Gemini CLI hooks](https://geminicli.com/docs/hooks/) e [referência](https://geminicli.com/docs/hooks/reference/)) | Eventos: `SessionStart`, `SessionEnd`, `BeforeAgent`, `AfterAgent`, `BeforeModel`, `AfterModel`, `BeforeToolSelection`, `BeforeTool`, `AfterTool`, `PreCompress`, `Notification`. Apenas handler `command`; timeout em milissegundos (padrão 60000). Stdout deve conter somente o JSON final; texto extra quebra a leitura. Exit 2 bloqueia. Entrada comum: `session_id`, `transcript_path`, `cwd`, `hook_event_name`, `timestamp`. `Notification` só tem o tipo `ToolPermission` e é apenas observacional: sem resposta de permissão. `AfterTool` traz `tool_response.error` opcional (falha de ferramenta). |
| Aider | Sem hooks. Apenas `--notifications` e `--notifications-command` (também `notifications_command` no YAML e `AIDER_NOTIFICATIONS_COMMAND`) | CONFIRMADO para notificação; hooks INEXISTENTE ([Notifications](https://aider.chat/docs/usage/notifications.html)) | O comando roda quando o LLM terminou e aguarda o usuário. Não há payload JSON documentado, sessão, ferramenta nem evento de início. Só dá para sinalizar "aguardando você". |
| GitHub Copilot CLI | Arquivos JSON em `~/.copilot/hooks/*.json` (ou `$COPILOT_HOME/hooks/`) e `.github/hooks/*.json`, bloco `hooks` em `~/.copilot/settings.json`; também lê `.claude/settings.json` do repositório | CONFIRMADO ([Hooks reference](https://docs.github.com/en/copilot/reference/hooks-configuration)) | Formato `{"version":1,"hooks":{...}}`. Eventos: `sessionStart`, `sessionEnd`, `userPromptSubmitted`, `userPromptTransformed`, `preToolUse`, `postToolUse`, `postToolUseFailure`, `agentStop`, `subagentStart`, `subagentStop`, `errorOccurred`, `preCompact`, `permissionRequest` (resposta `behavior` allow ou deny, vazio ou `{}` devolve ao fluxo normal) e `notification` (fire-and-forget; `notification_type`: `permission_prompt`, `elicitation_dialog`, `agent_idle`, `agent_completed`, `shell_completed`). Handlers: comando, HTTP e prompt. HTTP exige `https://`; `http://127.*` só funciona com `COPILOT_HOOK_ALLOW_LOCALHOST=1`, e para `preToolUse` e `permissionRequest` HTTPS é obrigatório. Conclusão: o adaptador deve usar handler de comando, não HTTP. Timeout padrão 30 s. Campos do evento em PascalCase seguem o formato do Claude. |
| Windsurf (hoje Devin Desktop) | Hooks do Devin: `.devin/hooks.v1.json` (projeto), chave `hooks` em `~/.config/devin/config.json` (usuário); também lê `.claude/settings.json` do projeto | CONFIRMADO, com ressalva de fonte ([Devin Docs: hooks](https://docs.devin.ai/cli/extensibility/hooks/overview), [lifecycle hooks](https://docs.devin.ai/cli/extensibility/hooks/lifecycle-hooks)) | A página de hooks do Cascade (`docs.windsurf.com/windsurf/cascade/hooks`) agora redireciona para a documentação do Devin. Os eventos antigos do Cascade (`pre_run_command` e semelhantes) não estão mais documentados. Eventos atuais: `PreToolUse`, `PostToolUse`, `PermissionRequest`, `UserPromptSubmit`, `Stop`, `PreCompact`, `PostCompaction`, `SessionStart`, `SessionTitle`, `SessionEnd`. Handlers `command` e `prompt`; `timeout` em segundos; matcher por regex em `tool_name`. Entrada comum: `session_id`, `prompt_id`, `hook_event_name`, `tool_name`, `tool_input`, `tool_response` (`success`, `output`, `error`). Hooks não rodam em Modo Restrito. A lista completa de eventos veio de página oficial de busca e de duas fontes secundárias; conferir o esquema de cada evento no produto instalado antes de implementar. O produto não está instalado neste Mac. |
| Codex `notify` (legado) | `notify = ["programa", "args"]` em `~/.codex/config.toml` (apenas configuração do usuário; ignorado em `.codex/config.toml` de projeto) | CONFIRMADO ([config.md do Codex](https://github.com/openai/codex/blob/31588d061137b8e7499b14846b69cbb3b622e08a/docs/config.md)) | O Codex passa um único JSON como último argumento (não por stdin): `type: "agent-turn-complete"`, `thread-id`, `turn-id`, `cwd`, `client`, `input-messages` (sensível), `last-assistant-message` (sensível). É o único evento. Substituído na prática pelos hooks; só serve de fallback para versões sem hooks. `tui.notifications` (escape de terminal) também emite `approval-requested`, mas não chega a um programa externo. |

### 1.5 Touch Bar: gestos em barra modal do sistema (ponto 5)

Não existe documentação da Apple para `presentSystemModalTouchBar:placement:systemTrayItemIdentifier:` (API privada). As afirmações abaixo vêm de inspeção do código local e de projetos de terceiros que usam a mesma API; nada foi testado no hardware desta máquina.

Fontes: [claude-usage-touchbar, main.m](https://github.com/tpklo/claude-usage-touchbar/blob/main/main.m) (usa `placement: 0` e recebe toque com `touchesBeganWithEvent:`); [MTMR, TouchBarController.swift](https://github.com/Toxblh/MTMR/blob/master/MTMR/TouchBarController.swift) (botão `NSButton` com target e action, `placement: 1`); [Stack Overflow, Touch Bar Control Strip](https://stackoverflow.com/questions/47988940/adding-button-to-nstouchbar-control-strip) (assinaturas, atualização do macOS 10.14); [Pock, integração com a Touch Bar](https://deepwiki.com/pock/pock/2.2-touch-bar-integration).

| Item | Situação | Detalhes |
| --- | --- | --- |
| Placement 0 convive com o Control Strip; placement 1 cobre tudo | CONFIRMADO por fontes de terceiros | Comentário no código de claude-usage-touchbar e texto de Martin Pham: "placement 0 shares the bar with the Control Strip; placement 1 covers it". Coerente com o que o Stark Bar já faz. |
| `NSButton` com target e action recebem toque em barra modal do sistema | CONFIRMADO por fontes de terceiros, NÃO CONFIRMADO neste Mac | MTMR usa `NSButton(image:target:action:)` em itens de barra apresentada pelo mesmo seletor. Em placement 0, o claude-usage-touchbar recebe toques por `touchesBeganWithEvent:`. |
| `NSClickGestureRecognizer` em view de barra modal | NÃO CONFIRMADO | Nenhuma fonte consultada testa reconhecedores de gesto. A Fase A deve provar `NSButton` (caminho mais seguro) e, depois, o reconhecedor. Se o reconhecedor falhar, usar `NSButton` transparente sobre cada holograma. |
| View precisa aceitar toques diretos | CONFIRMADO por fonte de terceiros | O autor do claude-usage-touchbar relata que, sem optar por toques diretos (`allowedTouchTypes` contendo `.direct`), a view recebia toques apenas de forma esporádica ("cost four rounds of testing"). A Fase A deve configurar `allowedTouchTypes = [.direct]` nas views de toque e medir a taxa de acerto. Para toques diretos, `locationInView:` já devolve ponto real na view. |
| Toque cruzar com o Control Strip | NÃO CONFIRMADO | O Control Strip permanece à direita, mas o hit-testing de borda entre a barra do app e o Control Strip não está documentado. Medir na Fase A. |
| Tecla Esc | NÃO CONFIRMADO | Barra apresentada cobre a barra do sistema; o claude-usage-touchbar define `escapeKeyReplacementItemIdentifier` para manter o Esc. Conferir se a barra atual do Stark Bar deixa o Esc do sistema acessível; senão, adicionar item de Esc (relevante para o usuário). |
| Riscos conhecidos | CONFIRMADO como risco, a testar | O sistema retira o modal em trocas de app (o código já reapresenta); o botão de fechar do sistema (X) não pode ser ocultado pelo app no macOS 26, porque `DFRSystemModalShowsCloseBoxWhenFrontMost` é uma função vazia (conferido por disassembly em 21/12/2026); por isso o código reapresenta a barra a cada 3 s com agente visível e oferece "Mostrar na Touch Bar" no menu (NÃO VALIDADO no hardware); área de toque pequena (30 pt de altura) e toques acidentais; `reassert` redesenha a barra e pode cancelar um toque em andamento (evitar reapresentar durante toque); mudanças da API privada em versões novas do macOS 26. |

### 1.6 Ativar o app do agente por toque (ponto 6)

| Item | Situação | Detalhes |
| --- | --- | --- |
| API pública para ativar por bundle id | CONFIRMADO | `NSRunningApplication.runningApplications(withBundleIdentifier:)` e `activate(options:)`; ou `NSWorkspace.openApplication(at:configuration:)` com `activates = true`. Fonte: [Passing control from one app to another with cooperative activation](https://developer.apple.com/documentation/appkit/passing-control-from-one-app-to-another-with-cooperative-activation). |
| Aplicativo em segundo plano (`LSUIElement`) trazer outro app à frente no macOS 14 ou superior | NÃO CONFIRMADO, com risco documentado | No macOS 14 `activate` é apenas um pedido; só o app ativo pode ceder a ativação (`yieldActivation(to:)`); `activateIgnoringOtherApps` está obsoleto e é ignorado. O Stark Bar normalmente não é o app ativo, então `NSRunningApplication.activate()` pode ser recusado. A mesma página afirma que "`NSWorkspace` automatically handles this for you when opening URLs or applications", logo `NSWorkspace.openApplication(at:configuration:)` é o caminho principal; `activate(from:options:)` devolve `Bool` indicando se o sistema aceitou e serve de diagnóstico. Testar no macOS 26.7 com toque real. |
| Privacidade | CONFIRMADO por projeto | Só o bundle id do app é usado. Sem Acessibilidade, sem AppleScript, sem títulos de janela. |
| Bundle ids instalados neste Mac | CONFIRMADO (lidos do `Info.plist`) | Cursor 3.32.4: `com.todesktop.230313mzl4w4u92`. Terminal: `com.apple.Terminal`. Visual Studio Code 1.150.0: `com.microsoft.VSCode`. Claude (app Desktop) 19.39161.4: `com.anthropic.claudefordesktop`. iTerm2, Warp e Ghostty não estão instalados; seus ids ficam como opções configuráveis sem valor embutido até verificação. Os ids devem ser lidos em tempo de execução do aplicativo instalado quando possível. |
| Agentes instalados neste Mac | CONFIRMADO | Só `claude` (em `~/.local/bin/claude`). `codex`, `gemini`, `aider` e `copilot` não estão no PATH: os testes físicos da Fase F exigem instalá-los. |
| Host do Claude Code | RESOLVIDO por decisão do usuário | O Claude Code é usado no VS Code (`com.microsoft.VSCode`, confirmado neste Mac). Não é preciso descobrir o host por ambiente: o padrão é fixo e continua configurável nas preferências (por exemplo VS Code Insiders ou outro editor). |
| URI `vscode://anthropic.claude-code/open` | CONFIRMADO ([Use Claude Code in VS Code](https://code.claude.com/docs/en/vs-code), [configurações da extensão](https://code.claude.com/docs/en/vs-code-settings)) | A extensão registra o manipulador (desde o Claude Code 2.1.72). Abre uma NOVA aba do Claude Code na janela do VS Code que estiver em foco e inicia o VS Code se ele não estiver aberto. Parâmetros opcionais: `prompt` (preenche sem enviar) e `session` (retoma uma sessão da pasta aberta; se não existir, começa conversa nova). Por abrir aba nova, não serve para apenas focar a conversa existente. |
| Focar a janela, o painel ou o terminal integrado exato do Claude Code por API pública | INEXISTENTE para o Stark Bar | Sem Acessibilidade, AppleScript ou leitura de títulos (regra do projeto), o Stark Bar só ativa o aplicativo `com.microsoft.VSCode`; o VS Code decide qual janela vem à frente (em geral a última ativa). A extensão tem comandos próprios (`Focus Input`, `Cmd+Esc`, `Focus Last Message`), mas eles são do VS Code e não são acionáveis de fora sem automação proibida pelo projeto. |
| Extensão em modo painel ou modo terminal | CONFIRMADO | O painel gráfico é o padrão; `claudeCode.useTerminal` troca para a CLI no terminal. A CLI também roda no terminal integrado e se conecta à extensão. Os hooks vêm de `~/.claude/settings.json`, compartilhado entre extensão e CLI. Se o painel e o terminal integrado emitem o mesmo conjunto de hooks é NÃO CONFIRMADO e entra no teste da Fase D e da Fase E. |

## 2. Decisões de arquitetura que valem para todas as fases

1. Contrato de eventos único, definido na Fase A. O enum `AssistantEventKind`, o parser e os campos de sessão são estendidos uma vez só, com todos os casos que as fases seguintes precisam (falha de ferramenta, subagente iniciado e encerrado, compactação, uso de contexto, pedido de permissão e aprovação automática). As fases B a G apenas consomem esses casos. Isso evita que agentes diferentes editem `AssistantState.swift`, `HookEventParser.swift`, `StateMachine.swift` e `SessionManager.swift` ao mesmo tempo.
2. Lanes com mais informação que o estado. `AgentLane` passa a carregar um valor imutável de apresentação: estado, contagem de subagentes ativos, instante de início da espera, falha recente de ferramenta, e fração de contexto. As views só leem esse valor.
3. Efeitos visuais em camadas isoladas. Cada efeito novo (glitch, satélites, anel de contexto, urgência) é uma subclasse ou um objeto auxiliar em `TouchBar/Effects/`, adicionado como sublayer de `HologramView`. Assim `HologramView.swift` ganha apenas pontos de extensão na Fase A.
4. Configuração central. Um `AppSettings` (UserDefaults) substitui as constantes do `AssistantCoordinator` e do `SessionManager`. Todas as fases adicionam chaves nesse tipo, nunca constantes novas.
5. Privacidade por lista fechada. O Cursor continua passando pelo encaminhador (que descarta prompt e comando). No Claude Code, a lista fechada é aplicada no parser. Nenhum corpo é registrado, persistido ou repassado.
6. APIs privadas continuam só em `Sources/StarkBarCore/Integration`. Gestos, ativação de app e efeitos usam apenas APIs públicas; o que tocar em `NativeTouchBarBridge` fica na Fase A (probe) e na Fase D.
7. Hooks e configs do Claude e do Cursor: toda alteração passa por pré-visualização, backup (`~/Library/Application Support/StarkBar/backups`) e identificação das entradas próprias por marcador. Toda desinstalação restaura o estado anterior.
8. Nenhum commit, nenhum comentário no código (exceto shebang, `swift-tools-version` e diretivas de ferramenta; veja `Scripts/dev.sh check`), documentação em português do Brasil.

## 3. Roadmap em fases

Ordem recomendada: A, B, D, E, C, F, G.

Justificativa da ordem em relação às fases candidatas:

- A vem primeiro e é maior que o proposto: além de preferências, login e assistente, ela concentra o contrato de eventos, o ponto de extensão de efeitos e o experimento de toque. Isso desbloqueia todo o resto sem conflito.
- D (toque para focar) sobe antes de C (personalidade) porque depende do experimento de toque feito em A, e é pequena. Sua ativação por toque também serve de caminho para o usuário responder, no VS Code, aos pedidos que a Fase G não aprova.
- E (anel de contexto) só depende de A e fica independente das animações B, C.
- C vem depois de B, porque as duas editam o motor de animação de `HologramView`.
- F (novos agentes) depende de A (contrato) e ocupa a hierarquia de enums; precisa ser feita sem outras fases em paralelo no mesmo código.
- G é a última por ser a de maior sensibilidade de segurança (exige auditoria dedicada). Depende apenas de A (servidor com corpo de resposta por rota e configuração). Não depende mais de D nem do teste do diálogo, porque não há aprovação por toque.

### Grafo de dependências

```text
A  Base e contrato
├── B  Informação por movimento
│   └── C  Personalidade
├── D  Toque para focar o app
├── E  Anel de contexto (statusLine)
├── F  Adaptadores para novos agentes
└── G  Aprovação automática de ferramentas de baixo risco (depende só de A)
```

Fases que podem ser implementadas em paralelo, se as regras de arquivos abaixo forem respeitadas: B e D, B e E, D e E. As fases C, F e G devem ser serializadas.

### Matriz de arquivos por fase

Legenda: C = cria arquivo novo, M = modifica arquivo existente, L = só lê.

| Arquivo | A | B | C | D | E | F | G |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `State/AssistantState.swift` | M | L | L | L | L | M | L |
| `State/StateMachine.swift` | M | L | L | L | L | M | L |
| `Session/SessionManager.swift` | M | L | L | L | L | M | M |
| `Hooks/HookEventParser.swift` | M | L | L | L | L | M | M |
| `Hooks/HookConfigurationManager.swift` | M | L | L | L | L | M | L |
| `Hooks/StatusLineManager.swift` | | | | | C | | |
| `Server/LocalHTTPServer.swift` | M | | | | L | | M |
| `Server/RequestValidator.swift` | M | | | | M | M | L |
| `Permission/PermissionPolicy.swift` | | | | | | | C |
| `App/AssistantCoordinator.swift` | M | L | M | M | M | M | M |
| `App/AppDelegate.swift` | M | | | M | | M | |
| `App/DiagnosticWindowController.swift` | M | | | | | | |
| `App/Preferences*` | C | | M | M | M | M | M |
| `Core/AppSettings.swift` | C | M | M | M | M | M | M |
| `TouchBar/HologramView.swift` | M | L | M | M | L | M | L |
| `TouchBar/TouchBarStatusView.swift` | M | | M | M | | M | |
| `TouchBar/TouchBarViewController.swift` | M | | | M | | | |
| `TouchBar/MascotAnimationProfile.swift` | M | M | M | | | | |
| `TouchBar/MascotPalette.swift` | | M | | | M | M | |
| `TouchBar/Effects/*` | C | C | C | C | C | C | C |
| `TouchBar/JarvisHologramView.swift` | | M | M | | M | | |
| `TouchBar/UltronHologramView.swift` | | M | M | | | | |
| `Integration/NativeTouchBarBridge.swift` | M | | | M | | | |
| `Integration/AppActivator.swift` | | | | C | | | |
| `Resources/starkbar-forward-event.sh` | M | | | | | M | M |
| `Resources/starkbar-statusline.sh` | | | | | C | | |
| `Scripts/dev.sh` | M | | | | M | M | |

Regra para agentes em sequência: ao final de cada fase, `swift test` deve passar inteiro, e a fase seguinte parte do estado deixado. As linhas com M simultâneo em fases paralelas (por exemplo `Core/AppSettings.swift`) só devem ser editadas adicionando chaves novas em blocos separados, nunca reordenando nem reformatando.

---

### Fase A. Base

Objetivo: preferências, abrir no login, assistente de hooks, configuração central, correção dos defeitos da seção 0 e contrato de eventos para todo o roadmap.

Arquivos e módulos:

- `Core/AppSettings.swift` (novo): chaves tipadas (tempos de feedback, tempos de expiração, abrir no login, porta, agentes habilitados, flags de recursos opcionais, todas com padrão seguro).
- `App/PreferencesWindowController.swift` (novo; redesenhado em 21/12/2026 como janela em estilo Configurações do Sistema, com abas Assistentes, Comportamento, Hooks e Avançado, via `PreferencesPane` e `PreferencesPaneViewController`; as Fases C, D, E, F e G acrescentam abas ou seções nesse mesmo mecanismo: som e ambiente na Fase C, app a focar na Fase D, anel de contexto na Fase E, novos agentes na Fase F, lista de aprovação automática na Fase G): janela de preferências em AppKit. `AppDelegate` ganha o item "Preferências" no menu da barra.
- `App/LoginItemController.swift` (novo): `SMAppService.mainApp` (macOS 13 ou superior), com estado e erro visíveis.
- `Hooks/HookConfigurationManager.swift`: separado em plano de instalação (`HookInstallPlan`) e execução. O plano lista, por agente, cada evento a adicionar ou remover, com versão mínima do agente. Detecção de `claude --version`.
- `Hooks/HookEventParser.swift`, `State/AssistantState.swift`, `State/StateMachine.swift`, `Session/SessionManager.swift`: contrato de eventos (ver abaixo).
- `Server/RequestValidator.swift`, `Server/LocalHTTPServer.swift`: rotas e limites; preparar a estrutura de manipulador de requisição para devolver um corpo de resposta por rota (usado na Fase G; a resposta é sempre imediata, sem espera).
- `TouchBar/HologramView.swift`: pontos de extensão para efeitos (camada de efeitos acima da geometria, API `playEffect`) sem mudar o desenho atual.
- `Integration/NativeTouchBarBridge.swift` e `TouchBar/TouchBarStatusView.swift`: experimento de toque (flag `--probe-touch`).
- `Resources/starkbar-forward-event.sh`: lista fechada ampliada (`subagent_id`, `subagent_type`, `failure_type`, `is_parallel_worker`, `trigger`, `context_usage_percent`); resposta neutra nos hooks de permissão após o teste do item 1.3 (troca do `allow` explícito já decidida pelo usuário; a execução depende do resultado do teste real).

Eventos necessários:

- Claude Code: acrescentar `SubagentStart`, `SubagentStop`, `PreCompact`, `PostCompact`, `PostToolUseFailure`, `Interrupt` (a partir da 2.1.335), `PermissionDenied`. Todos com `timeout: 2` e nunca `onFailure`.
- Cursor: acrescentar `subagentStart`, `subagentStop`, `preCompact`. Manter os oito atuais.

Contrato de eventos (novos casos em `AssistantEventKind`): `toolFailed`, `subagentStarted`, `subagentStopped`, `compactionStarted`, `compactionFinished`, `contextUsageReported`, `permissionDenied`, e (reservado, só usado na Fase G) `permissionAutoApproved`. Novos campos em `AssistantEvent`: `agentID`, `failureKind`, `contextFraction`. Novos campos em `AgentSession` e `AgentLane`: `activeSubagents`, `waitingSince`, `lastFailureAt`, `contextFraction`. `Interrupt` passa a significar `turnAborted`. `PostToolUseFailure` e `postToolUseFailure` passam a `toolFailed` (que na máquina de estados continua levando a `thinking`, como `toolFinished`).

Desenho da animação: nenhum desenho novo. O único efeito é de diagnóstico (probe de toque): um anel que acende durante o toque.

Testes automatizados:

- `AppSettingsTests`: padrões, persistência, valores inválidos.
- `HookEventParserTests`: cada novo evento do Claude Code e do Cursor mapeado, `Interrupt` vira `turnAborted`, campos sensíveis jamais aparecem em `AssistantEvent`, corpo desconhecido é ignorado.
- `HookConfigurationTests`: instalação e desinstalação preservam hooks de terceiros; versões antigas do Claude não recebem `Interrupt`; backup criado; idempotência.
- `SessionManagerTests`: deduplicação com `agentID`; `activeSubagents` nunca fica negativo; `Stop` zera subagentes pendentes.
- Teste de privacidade: parser e servidor processam um payload com `tool_input`, `error`, `last_assistant_message` e confirmam que nenhuma string desses campos chega ao log (`Logger` injetável).
- Testes do encaminhador do Cursor com `zsh` e payloads de exemplo (saída JSON e lista fechada).

Verificação na Touch Bar física:

1. Probe de toque: com placement 0, tocar em um `NSButton` e em uma view com `NSClickGestureRecognizer` dentro da barra modal, com e sem `allowedTouchTypes = [.direct]`; registrar se o evento chega, a taxa de acerto, se o Control Strip interfere e se o Esc do sistema continua acessível.
2. Com outro app em primeiro plano, repetir; depois trocar de app e verificar o `reassert` durante e depois do toque.
3. Medir o toque sobre um slot de 30 x 30 pt e sobre uma área de 44 x 30 pt.
4. Teste do Cursor: comando que pede aprovação com resposta `allow` do encaminhador versus `{}`; registrar qual o Cursor aceita sem suprimir o diálogo.
5. Abrir no login: reiniciar a sessão e conferir que o item aparece em Ajustes do Sistema e o app sobe sozinho.
6. Capturas com `Scripts/dev.sh capture` para o histórico.

Riscos:

- Login item de app não notarizado com assinatura ad hoc pode falhar em `SMAppService` (NÃO CONFIRMADO); plano B: atalho em Itens de Início manual com instrução, sem LaunchAgent escrito à mão. Decisão do usuário (resolvida): se o `SMAppService` falhar com a assinatura ad hoc, o plano B manual é aceito, sem investir em certificado de desenvolvedor.
- Adicionar eventos pode gerar ruído se uma versão antiga não aceitar o nome; mitigado pela checagem de versão.
- Mudança de contrato quebra testes existentes; atualizar na mesma fase.

Critério de aceite: `swift test` verde; probe de toque documentado em `TOUCHBAR.md` com resultado real (toque funciona ou não); preferências persistem entre execuções; abrir no login funciona ou o plano B está implementado; o assistente instala, atualiza e remove os novos eventos sem tocar hooks de terceiros; o `Interrupt` do Claude Code leva o JARVIS a idle sem acusar erro; nenhum corpo de hook aparece em log.

---

### Fase B. Informação por movimento

Objetivo: falha de ferramenta como glitch, urgência crescente na espera, satélites para subagentes. Sem texto.

Arquivos e módulos: `TouchBar/Effects/GlitchEffect.swift`, `UrgencyEffect.swift`, `SatelliteEffect.swift` (novos); `TouchBar/HologramView.swift` (ligação dos efeitos); `TouchBar/MascotAnimationProfile.swift` (parâmetros por estado, incluindo urgência); `TouchBar/JarvisHologramView.swift` e `UltronHologramView.swift` (cada mascote define sua versão do glitch); `TouchBar/TouchBarStatusView.swift` e `TouchBarViewController.swift` (repasse da lane estendida); `App/AssistantCoordinator.swift` (disparo de efeitos e relógio de urgência).

Eventos necessários: `toolFailed` (Claude `PostToolUseFailure`, Cursor `postToolUseFailure`), `subagentStarted`, `subagentStopped` (Claude `SubagentStart/Stop`, Cursor `subagentStart/Stop`), `waitingSince` derivado de `permissionRequested` e `notification`.

Desenho da animação:

- Falha de ferramenta (glitch): o estado de fundo não muda. Durante 0,45 s os anéis externos deslocam-se em saltos discretos de rotação (três quadros de 80 ms, sentidos alternados), um clarão vermelho curto no halo e uma duplicação do arco de varredura deslocada em vermelho, que se funde de volta. O núcleo mantém a cor do estado. JARVIS usa saltos angulares secos; ULTRON deforma as membranas com ruído e rasga um filamento. Falhas em sequência são limitadas a um glitch a cada 0,6 s.
- Urgência crescente na espera: o intervalo entre ondas que saem do núcleo cai de 1,5 s (início) para 0,6 s aos 60 s; a opacidade do halo sobe de 0,9 para 1,0 e o brilho do núcleo ganha um segundo pulso. Aos 120 s entra uma segunda onda defasada. Com Reduzir Movimento, só o brilho sobe em degraus (nenhum movimento). Limite superior fixo para não distrair.
- Satélites para subagentes: pontos de 1,5 pt em órbita inclinada fora do anel externo (raio cerca de 13,4 pt, ainda dentro dos 15 pt do slot). Um ponto por subagente ativo, até quatro; acima disso, o quinto ponto fica mais fraco e deixa de crescer. Nascimento: o ponto sai do núcleo e sobe para a órbita em 0,3 s. Fim: volta ao núcleo e dispara um micro ping. A velocidade orbital acompanha o estado do pai (mais rápida em working).

Testes automatizados: `MascotAnimationProfileTests` com perfis de urgência por tempo de espera (monótono, com teto) e com Reduzir Movimento; `GlitchEffectTests` (a camada é criada e removida, a duração e a limitação de taxa funcionam, nenhuma animação permanece depois do fim); `SatelliteEffectTests` (número de pontos = min(contagem, 4), contagem nunca negativa, nascimento e retorno mudam o número); `MascotRenderTests` ampliado com renderização offscreen de cada efeito; teste de `SessionManager` para contagem de subagentes ao receber `Stop`.

Verificação na Touch Bar física: provocar uma falha de ferramenta (comando inexistente) e ver o glitch sem mudar o estado; deixar um pedido de permissão aberto por 2 minutos e conferir a aceleração gradual e o teto; disparar duas tarefas com subagentes e contar os satélites; repetir com Reduzir Movimento ligado; capturar quadros com `screencapture -b`.

Riscos: custo de renderização com muitas animações em 30 pt (medir uso de CPU do app, meta abaixo de 5 por cento em working); o glitch confundir-se com o estado `error` (por isso o vermelho é parcial e curto, enquanto `error` mantém X e tremor contínuo); Cursor não traz `subagent_id` no `subagentStop`, então a contagem pode divergir se um evento se perder (reconciliar com `Stop`).

Critério de aceite: cada efeito legível a 30 pt sem texto; sem vazamento de animações; testes verdes; CPU dentro da meta; Reduzir Movimento respeitado.

---

### Fase D. Toque para focar o app do agente

Objetivo: tocar no holograma traz o aplicativo do agente à frente. O ULTRON foca o Cursor e o JARVIS foca o VS Code (host do Claude Code, decisão do usuário em 20/12/2026).

Arquivos e módulos: `Integration/AppActivator.swift` (novo, protocolo `AppActivating` com implementação por `NSWorkspace` e dublê de teste); `TouchBar/TouchBarStatusView.swift` (reconhecedor de clique por holograma, retorno visual); `TouchBar/Effects/PressEffect.swift` (novo); `TouchBar/TouchBarViewController.swift` (encaminha a ação); `App/PreferencesWindowController.swift` e `Core/AppSettings.swift` (escolha do aplicativo do JARVIS); `App/AssistantCoordinator.swift` (resolve qual app focar); `Integration/NativeTouchBarBridge.swift` somente se o probe da Fase A pedir ajuste.

Eventos necessários: nenhum novo. A sugestão automática do host por variáveis de ambiente (antes prevista via script da Fase E) foi removida do escopo.

Resolução do app por agente:

- ULTRON: bundle id do Cursor (`com.todesktop.230313mzl4w4u92` neste Mac, ver 1.6), com localização do app por `NSWorkspace.urlForApplication(withBundleIdentifier:)`.
- JARVIS: padrão fixo no Visual Studio Code (`com.microsoft.VSCode`, confirmado neste Mac). A janela de preferências mantém a escolha manual entre os aplicativos instalados detectados (VS Code Insiders `com.microsoft.VSCodeInsiders`, Cursor, Terminal `com.apple.Terminal`, Claude Desktop `com.anthropic.claudefordesktop` e outros, se instalados), para quem usa outro editor; o valor inicial é sempre o VS Code. Se o VS Code não estiver instalado, o toque não faz nada e o holograma apenas pulsa.
- Caminho de ativação: `NSWorkspace.openApplication(at:configuration:)` com `activates = true`, que também abre o VS Code se ele estiver fechado; `NSRunningApplication.activate(from:options:)` só como diagnóstico, por ser recusável no macOS 14 ou superior.
- Nunca ler título de janela nem usar Acessibilidade ou AppleScript.
- URI `vscode://anthropic.claude-code/open`: NÃO usar como ação padrão do toque, porque abre uma nova aba (nova conversa) do Claude Code na janela em foco, em vez de focar a conversa em andamento. Pode existir como ação opcional, desligada por padrão, "abrir nova aba do Claude Code no VS Code" (sem os parâmetros `prompt` e `session`; o `session` ficaria como experimento, pois retomar uma sessão em andamento em outra aba é NÃO CONFIRMADO).

Limitações conhecidas (registradas como aceitas pelo usuário ao escolher o VS Code como host):

- O toque ativa o aplicativo VS Code como um todo. Com várias janelas, vem à frente a que o VS Code considerar ativa, que pode não ser a da sessão do Claude Code; o Stark Bar não sabe qual janela hospeda a sessão (isso exigiria ler `cwd` ou títulos de janela, proibido).
- Não é possível focar o terminal integrado específico nem o painel da extensão do Claude Code: o foco de teclado dentro do VS Code continua onde o usuário o deixou (o atalho `Cmd+Esc` da extensão alterna o foco para o Claude depois que o VS Code está à frente).
- O toque não responde a pedidos de permissão dentro do VS Code; apenas leva o usuário ao diálogo, que continua sendo respondido no VS Code.
- Em outro Space ou com o VS Code em tela cheia, o comportamento da ativação depende do macOS (NÃO CONFIRMADO); testar.

Desenho da animação: sem texto. Ao toque, o holograma encolhe a 0,92 e uma onda de confirmação sai do núcleo (reaproveita `rippleLayer`); se não houver app configurado, duas oscilações curtas laterais (negação silenciosa). Se o app alvo não estiver em execução, o toque o abre (decisão do usuário, resolvida: o toque na barra global abre o app se ele estiver fechado).

Testes automatizados: `AppActivatorTests` com dublê de `NSWorkspace` (app em execução é ativado, ausente abre, bundle inválido devolve resultado de falha); `PreferencesTests` (persistência do alvo do JARVIS; valor inicial `com.microsoft.VSCode`); teste de `TouchBarStatusView` que dispara o reconhecedor de clique programaticamente e verifica a chamada correta por mascote; teste de que nenhuma API de Acessibilidade é importada (verificação por busca no código).

Verificação na Touch Bar física: com Cursor em segundo plano, tocar no ULTRON e confirmar que vem à frente; repetir com o terminal escolhido para o JARVIS; tocar durante troca de app; tocar quando o Cursor está fechado; tocar no JARVIS com o VS Code em segundo plano, minimizado, fechado, com duas janelas abertas e em tela cheia, anotando qual janela vem à frente; conferir se o foco de teclado dentro do VS Code permanece onde estava; testar se o painel da extensão e o terminal integrado emitem os mesmos hooks (item 1.6); conferir que o modal não some depois do toque; medir acertos no slot de 30 pt e, se necessário, aumentar a área de toque sem alterar o desenho.

Riscos: ativação cooperativa do macOS 14 ou superior pode impedir `activate` a partir de app em segundo plano (NÃO CONFIRMADO); usar `openApplication(at:configuration:)` como caminho principal; toque acidental ao rolar a barra; VS Code com várias janelas ou sem como focar o terminal integrado (limitações acima).

Critério de aceite: toque confiável no ULTRON (Cursor) e no JARVIS (VS Code por padrão); limitações do VS Code documentadas em `TOUCHBAR.md`; nenhuma permissão de Acessibilidade solicitada; resultado do teste de ativação documentado.

---

### Fase E. Anel de uso de contexto do JARVIS (statusLine)

Objetivo: anel fino ao redor do JARVIS mostrando o uso do contexto do Claude Code.

Arquivos e módulos: `Resources/starkbar-statusline.sh` (novo); `Hooks/StatusLineManager.swift` (novo: instalação, encadeamento, desinstalação, manifesto); `Server/RequestValidator.swift` (rota `/v1/statusline/claude`, mesmo limite de corpo); `Hooks/HookEventParser.swift` (somente a decodificação da rota, em função separada); `Session/SessionManager.swift` (campo `contextFraction` já existe desde a Fase A); `TouchBar/Effects/ContextRingEffect.swift` (novo); `TouchBar/JarvisHologramView.swift` (ligação do anel); `App/PreferencesWindowController.swift` (liga e desliga); o painel Hooks (opção para statusLine).

Eventos necessários: `contextUsageReported` vindo do script de statusLine; `PreCompact` e `PostCompact` do Claude Code como marcos visuais (já instalados na Fase A).

Desenho da animação: arco de 1,2 pt de espessura em raio 13,8 pt (cabe nos 15 pt do slot), partindo das 12 horas e crescendo no sentido horário. Cor: dourado até 60 por cento, âmbar de 60 a 85, laranja avermelhado acima de 85. Atualização com interpolação de 0,6 s. Acima de 95 por cento, o arco pulsa lentamente. Em `PreCompact` o arco treme e esmaece; em `PostCompact` encolhe suavemente até o novo valor. O anel só aparece quando há sessão do Claude ativa e dado de contexto recente; sem dado novo por 2 minutos, apaga em fade. Valor `null` não desenha nada. Com Reduzir Movimento, o anel muda sem animação.

Instalação sem sobrescrever (procedimento descrito em 1.2; o modo encadeado foi aceito pelo usuário, em vez de limitar o anel a quem não tem `statusLine`): detectar `statusLine`; backup; pré-visualização; modo direto se ausente; modo encadeado se presente; manifesto com o comando original; restauração exata na desinstalação; aviso de que `statusLine` em `.claude/settings.json` de projeto sobrepõe a do usuário e desliga o anel naquele projeto.

Testes automatizados: `StatusLineManagerTests` (sem statusLine, com statusLine simples, com padding e refreshInterval, desinstalação restaura byte a byte o JSON anterior ignorando a ordem de chaves, backup criado, idempotência, projeto vazio); testes do script com `zsh` e entradas de exemplo (saída do comando original preservada, lista fechada, falha do servidor não altera a saída, tempo limite); `HookEventParserTests` para a rota de statusLine com campos ausentes e `null`; `ContextRingEffectTests` (faixas de cor, interpolação, apagamento por inatividade, nenhum acúmulo de animação).

Verificação na Touch Bar física: antes de implementar, descobrir se o Claude Code hospedado no VS Code executa a `statusLine` (painel da extensão e CLI no terminal integrado, separadamente); se só a CLI no terminal integrado executar, o anel fica documentado como disponível apenas nesse modo; em sessão real do Claude Code, ver o anel crescer com o uso; forçar `/compact` e ver o recuo; com statusLine pré-existente, conferir que a linha de status do usuário continua idêntica; desinstalar e comparar o `settings.json` com o backup; testar sem o Stark Bar aberto (a statusline do usuário não pode atrasar nem quebrar).

Riscos: statusLine é de uso único (conflito com o usuário), por isso o encadeamento e a confirmação; script lento atrasa a interface do Claude Code (limite de 0,5 s e envio em segundo plano); `used_percentage` é relativo à janela de auto-compactação, e não ao modelo inteiro (explicado na interface das preferências); possível ausência de statusLine no painel da extensão do VS Code e no Desktop (NÃO CONFIRMADO, e relevante porque o host é o VS Code); política gerenciada pode desativar.

Critério de aceite: anel correto em sessão real; statusLine original intocada em modo encadeado; desinstalação restaura exatamente; nenhum campo fora da lista fechada chega ao servidor.

---

### Fase C. Personalidade

Objetivo: entrada do dia, reação entre os dois, modo ambiente, sons opcionais.

Arquivos e módulos: `TouchBar/Effects/BootEffect.swift`, `ReactionEffect.swift`, `AmbientEffect.swift` (novos); `TouchBar/HologramView.swift` e `TouchBarStatusView.swift` (coordenação entre hologramas vizinhos); `TouchBar/MascotAnimationProfile.swift` (perfil ambiente); `TouchBar/JarvisHologramView.swift` e `UltronHologramView.swift` (variações por mascote); `App/SoundPlayer.swift` (novo, `NSSound`); `Core/AppSettings.swift` e `App/PreferencesWindowController.swift` (opções); `App/AssistantCoordinator.swift` (data do último boot, regras de reação, ambiente).

Eventos necessários: nenhum novo. Usa transições de estado das lanes e o primeiro evento do dia.

Desenho da animação:

- Entrada do dia (opcional, desligada por padrão, decisão do usuário): no primeiro evento de cada dia local, com a opção ligada, o holograma se monta: os segmentos dos anéis chegam das bordas do slot em 0,9 s, uma varredura completa passa e o núcleo acende. A data fica salva em preferências (só a data, não o conteúdo).
- Reação entre os dois: quando um agente conclui enquanto o outro trabalha, uma onda atravessa os 4 pt entre os slots e o núcleo do vizinho pisca uma vez; quando ambos concluem juntos, pulsam em sincronia. Falha de um faz o vizinho recuar levemente (escala 0,96 por 0,3 s). Limitada a uma reação por 10 s.
- Modo ambiente (opcional, desligado por padrão; opcional confirmado pelo usuário): com sessões ativas mas ociosas, em vez de devolver a Touch Bar nativa, mantém um holograma tênue (25 por cento de opacidade, respiração lenta). Some após N minutos configuráveis sem eventos e sempre cede à Touch Bar nativa quando o usuário a abre por gesto ou troca para app que usa a barra própria (decisão do usuário sobre prioridade). Muda o comportamento central descrito em `TOUCHBAR.md` e por isso é opt-in.
- Sons (opcionais, desligados por padrão; opcionais confirmados pelo usuário): três sons curtos para espera, conclusão e erro; volume próprio; horário silencioso; nunca tocam enquanto o app de destino está em primeiro plano, salvo se o usuário ativar.

Testes automatizados: `BootEffectTests` (dispara uma vez por dia, usando relógio injetado, e nunca com a opção desligada, que é o padrão), `ReactionEffectTests` (limitação de taxa e simetria), `AmbientEffectTests` (entra e sai por temporizador injetado, nunca ativa com a opção desligada), `SoundPlayerTests` com dublê (respeita volume, horário silencioso e flag desligada).

Verificação na Touch Bar física: confirmar que a entrada do dia não aparece com a opção desligada (padrão); ligá-la, limpar a data de boot e provocar o primeiro evento; conferir a reação com os dois agentes; ligar o modo ambiente e verificar que a Touch Bar nativa volta ao cabo do tempo e quando se usa outro app; confirmar que sons ficam mudos por padrão.

Riscos: modo ambiente "sequestra" a Touch Bar, daí opt-in e tempo limite; reações demais irritam; áudio em reunião (por isso desligado por padrão e com horário silencioso).

Critério de aceite: tudo desligável nas preferências; padrão idêntico ao comportamento atual, com a entrada do dia, o modo ambiente e os sons desligados por padrão; nenhuma regressão nos estados existentes.

---

### Fase F. Adaptadores para novos agentes

Objetivo: interface comum de agente e holograma próprio (lane própria) para cada um dos cinco agentes novos, na ordem decidida pelo usuário: Codex CLI e Gemini CLI primeiro, depois Copilot CLI, depois Aider (via comando de notificação) e Windsurf. Como o código-fonte é público (licença PolyForm Noncommercial 1.0.0, source-available), cada adaptador é isolado, declara a versão testada e pode receber contribuições da comunidade.

Progresso (21/12/2026): F0 a F3 estão feitas. O catálogo (`AgentCatalog`, `AgentAdapter`), a seleção e o layout de até cinco hologramas (`LaneSelector`, `BarSlotLayout`), os adaptadores de Claude Code, Cursor, Codex CLI, Gemini CLI e Copilot CLI, o encaminhador genérico, os modos de integração (inclusive o `notify` do Codex), as ações de toque por agente, os efeitos multiagente e o fallback sem Touch Bar (HUD flutuante e barra de menus) estão no código e documentados em `ARCHITECTURE.md`, `REFERENCE.md` e `TOUCHBAR.md`. Diferenças em relação ao desenho original abaixo: `AgentSource` e `MascotKind` continuaram enums fechados (com o catálogo ligando os dois), não houve `AgentRegistry` separado e o limite de hologramas visíveis é configurável (padrão quatro, até oito), com os cinco cabendo na largura por slots de 26,5 pt. Os hologramas definitivos (`FridayRig`, `EdithRig`, `VisionRig`) substituíram os provisórios.

O que falta na Fase F: F4 (Aider, via `--notifications-command`) e F5 (Windsurf, depois de conferir o esquema real no produto instalado), além de Linux e Windows (só a fronteira portável existe, sem implementação) e de extensões de IDE (`IntegrationMode.ideExtension` é só um ponto de extensão, sem instalador). Codex, Gemini e Copilot foram validados com fixtures de payload, não contra as CLIs reais (nenhuma está instalada neste Mac), e a Touch Bar física ainda precisa passar pelo checklist de `TOUCHBAR.md`.

Etapas de implementação (cada uma termina com `swift test` verde): F0, refatoração (protocolo, registro, extração de Claude e Cursor, lanes dinâmicas, largura dinâmica); F1, Codex CLI; F2, Gemini CLI; F3, Copilot CLI; F4, Aider; F5, Windsurf.

Arquivos e módulos: `Agents/AgentAdapter.swift` (protocolo: identificador, nome, paleta, fábrica de holograma, mapeamento de eventos, instalador, rota), `Agents/AgentRegistry.swift`, `Agents/Adapters/ClaudeCodeAdapter.swift`, `CursorAdapter.swift` (extração do que hoje está espalhado), `CodexAdapter.swift`, `GeminiAdapter.swift`, `CopilotAdapter.swift`, `AiderAdapter.swift`, `WindsurfAdapter.swift`; `State/AssistantState.swift` (`AgentSource` e `MascotKind` deixam de ser enums fechados e viram identificadores); `Hooks/HookEventParser.swift` e `HookConfigurationManager.swift` (delegam aos adaptadores); `Server/RequestValidator.swift` (rotas por adaptador); `Session/SessionManager.swift` (lanes dinâmicas); `TouchBar/TouchBarStatusView.swift` (slots dinâmicos e largura pelo número de lanes visíveis); `TouchBar/MascotPalette.swift`; novas views `TouchBar/CodexHologramView.swift`, `GeminiHologramView.swift`, `CopilotHologramView.swift`, `AiderHologramView.swift` e `WindsurfHologramView.swift`; `Resources/starkbar-forward-event.sh` (modo genérico por agente); `Package.swift` somente se necessário.

Eventos necessários por agente (todos mapeados para o contrato da Fase A):

- Codex CLI: `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PermissionRequest`, `PostToolUse`, `Stop`, `Interrupt`, `SubagentStart`, `SubagentStop`, `SessionEnd`. Só handlers de comando; o encaminhador reutilizado devolve JSON vazio (`{}`) e não decide. Exige que o usuário confie nos hooks em `/hooks` (o assistente informa e não tenta contornar; `--dangerously-bypass-hook-trust` nunca é usado). Fallback para versões sem hooks: `notify` em `~/.codex/config.toml` (JSON no último argumento, somente fim de turno), com o encaminhador lendo `$1` e não stdin.
- Gemini CLI: `SessionStart`, `BeforeAgent`, `BeforeTool`, `AfterTool` (falha em `tool_response.error`, só como booleano), `AfterAgent`, `Notification` (`ToolPermission` vira `waiting`), `SessionEnd`. Handler de comando que imprime somente JSON.
- Copilot CLI: `sessionStart`, `userPromptSubmitted`, `preToolUse`, `postToolUse`, `postToolUseFailure`, `agentStop`, `subagentStart`, `subagentStop`, `errorOccurred`, `notification` (`permission_prompt` vira `waiting`), `sessionEnd`. Handler de comando (HTTP exige https e `COPILOT_HOOK_ALLOW_LOCALHOST=1`, portanto descartado).
- Aider (lane própria, nível de recurso reduzido por limitação do próprio Aider): somente `--notifications-command` (também `notifications_command` em `~/.aider.conf.yml` e `AIDER_NOTIFICATIONS_COMMAND`) apontando para o encaminhador. O único sinal é "o LLM terminou e aguarda você": vira `waiting` curto e depois `idle`. Sem sessão real (id fixo "aider"; processo pai não é inspecionado), sem ferramenta, sem subagente, sem início de turno. O instalador edita só as chaves de notificação do `~/.aider.conf.yml` do usuário, com pré-visualização e backup; se já existir um `notifications_command`, não sobrescreve: encadeia o comando original, como na Fase E, e guarda o original em manifesto para restauração exata. O encaminhador genérico envia apenas o identificador do agente (nenhum payload existe).
- Windsurf (Devin Desktop), lane própria, implementada por último (F5): hooks em `.devin/hooks.v1.json` (projeto) ou `~/.config/devin/config.json` (usuário, único local usado pelo instalador) com eventos `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PermissionRequest` (vira `waiting`), `PostToolUse` (falha em `tool_response.error`, só como booleano), `Stop`, `PreCompact`, `SessionEnd`; formato próximo ao do Claude Code; handler `command` com `timeout` em segundos e matcher por regex em `tool_name`. Como o Windsurf também lê `.claude/settings.json` do projeto, o Stark Bar só instala hooks do Claude no nível de usuário (`~/.claude/settings.json`) para não duplicar eventos. Exige conferir o esquema real de cada evento no produto instalado antes de implementar (o produto não está neste Mac); se o esquema divergir da documentação consultada, a etapa F5 só entra depois de o adaptador ser ajustado ao que o produto de fato envia.

Desenho da animação (sem texto, formas distintas dos dois existentes): Codex, prisma hexagonal grafite e branco gelado com anéis hexagonais contra-rotativos; Gemini, estrela de quatro pontas violeta e azul com duas órbitas e partículas; Copilot, anel duplo verde-azulado com um satélite maior; Aider, quadrado de âmbar com cantos que respiram (visual mínimo, coerente com o recurso reduzido; só os estados `idle` e `waiting`, mais `completed` ao encerrar a espera, sem `working` nem `thinking`); Windsurf, fita senoidal dupla em magenta e coral, com duas ondas defasadas que ondulam em `working` e se alinham em `waiting` (forma de onda, distinta dos polígonos e anéis dos demais). Cada um define a paleta dos mesmos estados (thinking, working, waiting, completed, error) evitando colisão com ciano, dourado, azul gelo e lilás já usados (e entre si: grafite, violeta e azul, verde-azulado, âmbar, magenta e coral). Limite de lanes visíveis simultâneas: quatro; com sete agentes possíveis, a prioridade é `waiting`, depois `error`, depois `working`, depois a mais recente; as demais ficam compactas (anel sem geometria).

Testes automatizados: `AgentRegistryTests`; por adaptador (Codex, Gemini, Copilot, Aider e Windsurf), `ParserTests` com payloads reais de exemplo (campos sensíveis descartados; para o Aider, teste do encaminhador sem payload e da transição `waiting` para `idle`); `InstallerTests` (no Aider, edição só das chaves de notificação do YAML, encadeamento com comando existente e restauração exata; no Windsurf, instalação só no nível de usuário) (preserva configurações de terceiros, backup, remoção exata); `TouchBarStatusViewTests` com N lanes; `MascotRenderTests` ampliado a cada holograma; teste de compatibilidade que garante que os testes e rotas atuais de Claude e Cursor seguem iguais.

Verificação na Touch Bar física: instalar cada agente (hoje só o Claude Code está instalado neste Mac; Codex, Gemini, Copilot, Aider e Windsurf precisam ser instalados antes), conferir cada estado e a largura com três ou quatro lanes visíveis e com mais de quatro agentes ativos (compactação por prioridade), sem sobrepor o Control Strip; confirmar legibilidade das formas a 30 pt, inclusive da fita do Windsurf e do quadrado do Aider. Para o Aider, testar `--notifications-command` com o encaminhador e com um `notifications_command` já existente (encadeamento). Para o Windsurf, instalar o produto, capturar os payloads reais de cada evento e comparar com a lista fechada antes de ligar o adaptador; verificar que um projeto com `.claude/settings.json` não gera eventos duplicados.

Riscos: maior refatoração do projeto; hooks do Codex exigem confiança do usuário e podem ser ignorados até lá; Gemini quebra com texto extra no stdout; formatos mudam rápido (cada adaptador declara versão testada e falha de forma silenciosa); largura da Touch Bar; sensibilidade (Codex, Gemini e Windsurf enviam prompt, resposta e entrada de ferramentas no payload: lista fechada obrigatória no encaminhador, que roda como comando e portanto pode filtrar antes de enviar); Windsurf mudou de produto recentemente (documentação migrou para o Devin) e o esquema pode divergir; Aider dá só um sinal e não deve ser vendido como paridade de recursos (limite documentado na interface de preferências e no README); manutenção de sete agentes por um projeto aberto (mitigada pelo isolamento por adaptador e pela versão testada declarada).

Critério de aceite: Claude Code e Cursor sem regressão; Codex CLI, Gemini CLI e Copilot CLI funcionando de ponta a ponta, cada um com holograma próprio; Aider com lane própria em nível reduzido (aguardando você); Windsurf com lane própria depois de o esquema real ser conferido no produto instalado; mais de quatro agentes ativos compactam sem sobrepor o Control Strip; instalação reversível para todos.

---

### Fase G. Aprovação automática de ferramentas de baixo risco

Objetivo: modo opcional, desligado por padrão, em que o Stark Bar aprova sozinho pedidos de permissão de ferramentas de baixo risco escolhidas por nome. Para todo o resto o Stark Bar NÃO responde: o pedido volta ao diálogo normal do agente, como se o Stark Bar não existisse.

Decisão tomada (20/12/2026, registrada na seção 5.1): o Stark Bar aprova automaticamente só ferramentas de baixo risco; para todo o resto não responde e nunca nega por conta própria. A aprovação por toque na cápsula da Touch Bar fica como evolução futura opcional, fora do escopo atual e deste roadmap. Por isso esta fase não tem botão, cápsula, negar, prazo de decisão nem resposta adiada.

Por que esta é a solução mais simples e segura:

- Não existe "negar". O conflito antigo entre negar e a cápsula deixa de existir, e o Stark Bar nunca bloqueia nada que o usuário queira fazer.
- A resposta é imediata (milissegundos), calculada só pelo nome da ferramenta. Não há conexão em espera, fila, relógio, broker nem risco de o diálogo atrasar. O `timeout: 2` atual do hook de `PermissionRequest` basta e o instalador de hooks não muda.
- A falha segura é o comportamento padrão do agente: modo desligado, ferramenta fora da lista, app fechado, erro, política que bloqueia o hook HTTP ou payload desconhecido resultam em resposta vazia (diálogo normal).
- Sem leitura de `tool_input`: a decisão por nome nunca vê comando, caminho ou conteúdo.

Escopo: Claude Code na etapa G1; Cursor na etapa G2 (decisão do usuário), somente depois do teste do item 1.3 e com a mesma regra (aprovar por nome, nunca negar, nunca `ask`).

Definição de "baixo risco" e salvaguardas:

- A elegibilidade é por nome exato da ferramenta (`tool_name`, e para MCP o nome completo `mcp__servidor__ferramenta`). Nunca por padrão de texto, prefixo ou regex.
- A lista elegível começa vazia. O usuário escolhe nas preferências, a partir de um catálogo fechado de sugestões por nome, depois de ler o aviso de que a decisão ignora os argumentos da chamada.
- Lista de bloqueio fixa no código, que nenhuma preferência consegue sobrescrever: `Bash`, `PowerShell`, `Write`, `Edit`, `MultiEdit`, `NotebookEdit`, `WebFetch`, `Agent`, `Task` e qualquer ferramenta de execução de comando ou de escrita. Ferramenta nessa lista responde sempre vazio, mesmo que apareça na lista do usuário (e a interface recusa adicioná-la).
- `Read`, `Glob` e `Grep` NÃO são sugeridos: dentro do diretório de trabalho normalmente não pedem permissão, então um pedido delas tende a indicar caminho fora do projeto, justamente o caso que exige decisão humana, e o Stark Bar não vê o caminho (a confirmar na captura real de payloads da Fase A). Candidatos sugeridos: ferramentas cujo risco não depende dos argumentos, como `WebSearch`, e ferramentas MCP somente de leitura que o usuário nomear explicitamente.
- Nunca enviar `updatedInput` nem `updatedPermissions` (nada de "permitir sempre").
- Nunca `deny`, nunca `ask`, nunca `interrupt`. Proibido `onFailure: "block"`.

Arquivos e módulos:

- `Permission/PermissionPolicy.swift` (novo): função pura que recebe o nome da ferramenta, a lista do usuário, a lista de bloqueio e a chave de ligado, e devolve aprovar ou nada. Sem estado e sem relógio.
- `Server/LocalHTTPServer.swift` e `Server/RequestValidator.swift`: a rota atual de observação do Claude Code passa a poder devolver um corpo de resposta (preparado na Fase A); nenhuma rota nova e nenhuma conexão adiada.
- `Hooks/HookEventParser.swift`: lê apenas `tool_name` e `mcp_server` de `PermissionRequest`; nunca `tool_input` nem `permission_suggestions`.
- `Session/SessionManager.swift` e `App/AssistantCoordinator.swift`: ao aprovar automaticamente, o evento vira `permissionAutoApproved` e a lane não entra em `waiting` (o diálogo nem aparece); ao não responder, segue o fluxo atual de `permissionRequested` e `waiting`.
- `TouchBar/Effects/ApprovalPingEffect.swift` (novo): micro ping no núcleo do JARVIS (ver desenho).
- `App/PreferencesWindowController.swift` e `Core/AppSettings.swift`: chave de ligado (desligada), lista de ferramentas elegíveis (vazia), aviso explícito.
- Cursor (G2): `Resources/starkbar-forward-event.sh` passa a consultar o servidor de forma síncrona, com limite curto, apenas para `beforeMCPExecution`, e devolve `allow` quando a ferramenta MCP é elegível por nome e a resposta neutra (`{}`) em qualquer outro caso, inclusive falha. `beforeShellExecution` nunca é decidido pelo Stark Bar. Depende do teste do item 1.3 (aceitação de `{}` e efeito do `allow` explícito).

Eventos necessários: `PermissionRequest` (Claude Code), já instalado; `Interrupt` com `reason: "permission_denied"` (Fase A) continua limpando o `waiting` quando o usuário nega no diálogo. Para o Cursor, `beforeMCPExecution`.

Resposta ao Claude Code (corpo `2xx` imediato):

- Aprovar (modo ligado e ferramenta elegível): `{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}`.
- Não responder (todos os outros casos): `2xx` com corpo vazio.

Desenho da animação (sem texto): a aprovação automática não muda o estado do JARVIS nem cria cápsula. Um micro ping de 0,25 s sai do núcleo (verde-esmaecido, parcial, sem confundir com `completed`), só para o usuário saber que o Stark Bar aprovou algo. Pedidos que o Stark Bar não responde mantêm o `waiting` atual, com urgência crescente da Fase B; para respondê-los o usuário toca no JARVIS, que traz o VS Code à frente (Fase D), e decide no diálogo normal. Com Reduzir Movimento, o ping vira um brilho breve sem movimento.

Testes automatizados: `PermissionPolicyTests` (modo desligado sempre vazio; lista vazia sempre vazio; correspondência apenas por nome exato; lista de bloqueio vence a lista do usuário; nunca produz `deny`, `ask`, `updatedInput` ou `updatedPermissions`); `LocalHTTPServerTests` (corpo exato da aprovação e do vazio, nenhuma resposta fora do formato documentado, payload malformado ou desconhecido resulta em vazio, tempo de resposta imediato); teste de que `tool_input` nunca chega à política (parser); teste de que `permissionAutoApproved` não coloca a lane em `waiting`; testes de `AppSettings` (padrões seguros); teste do encaminhador do Cursor com `zsh` (G2): `allow` só para MCP elegível, `{}` nos demais casos e em falha do servidor.

Verificação na Touch Bar física: (1) com o modo desligado, confirmar que nada mudou (diálogo normal); (2) ligar com uma ferramenta que pede aprovação e é elegível (por exemplo uma MCP somente de leitura) e conferir que ela passa sem diálogo e que o micro ping aparece; (3) ferramenta fora da lista continua mostrando o diálogo e o JARVIS em `waiting`; (4) tentar adicionar `Bash` à lista e conferir que a interface recusa e que, forçando o valor por `defaults`, o servidor ainda responde vazio; (5) fechar o Stark Bar e conferir diálogo normal; (6) repetir no painel da extensão do VS Code e na CLI do terminal integrado, para saber se os dois honram a resposta do hook (NÃO CONFIRMADO; a documentação só afirma que, em hospedeiros do SDK como o VS Code, o hook roda em paralelo ao diálogo e vale quem decidir primeiro); (7) política gerenciada que bloqueia hooks HTTP locais resulta em diálogo normal; (8) captura de cada etapa.

Riscos: aprovação por nome ignora os argumentos (mitigado por lista inicial vazia, lista de bloqueio fixa e aviso explícito); contrato de `PermissionRequest` pode mudar; painel da extensão do VS Code pode se comportar diferente da CLI (a confirmar); no Cursor o `allow` explícito pode suprimir o diálogo nativo (por isso G2 só após o teste do item 1.3). Auditoria de segurança dedicada continua obrigatória antes de liberar.

Critério de aceite: desligada por padrão e sem efeito algum enquanto desligada; lista elegível vazia por padrão; só aprova ferramentas elegíveis por nome exato e fora da lista de bloqueio; nunca nega, nunca pergunta e nunca altera permissões; qualquer falha ou ausência do app resulta em diálogo normal; nenhum campo de `tool_input` lido, registrado ou repassado; comportamento no painel e na CLI do VS Code documentado; auditoria de segurança concluída.

Fora do escopo (evolução futura opcional, sem decisão pendente): aprovação por toque na cápsula da Touch Bar. Se um dia for retomada, exigirá resposta adiada, prazo visível, salvaguardas contra toque acidental e novo desenho de segurança, e tratará negar apenas como devolução ao diálogo normal.

---

## 4. Plano de verificação contínua

- Cada fase atualiza `TOUCHBAR.md` e `ARCHITECTURE.md` (e registra o que mudou no `CHANGELOG.md`).
- Antes de cada release, repetir a captura real dos payloads (Claude Code e Cursor) e comparar com a lista fechada do parser.
- A cada atualização do Claude Code ou do Cursor, rodar o Diagnóstico do app e a suíte de testes.

## 5. Decisões do usuário

### 5.1 Resolvidas (registradas em 20/12/2026)

1. Fase G (permissão): aprovar automaticamente só ferramentas de baixo risco; o restante não é aprovado pelo Stark Bar e volta ao diálogo normal do agente. O Cursor entra na Fase G (etapa G2). Refinada pela decisão 10.
2. Fase D (toque): o toque na barra global abre o app se ele estiver fechado.
3. Fase E (contexto): o modo encadeado com a `statusLine` que o usuário já tenha no Claude Code é aceito, em vez de limitar o anel a quem não tem.
4. Fase C: modo ambiente e sons são opcionais. A entrada do dia é opcional e fica desligada por padrão.
5. Fase F (ordem): Codex CLI e Gemini CLI entram primeiro, depois Copilot CLI, depois Aider e Windsurf (ver decisão 9).
6. Cursor: trocar a resposta `allow` explícita do encaminhador por uma neutra, depois do teste real (item 1.3).
7. Fase A: se o `SMAppService` falhar com a assinatura ad hoc, o plano B manual é aceito.
8. Fase D (host do Claude Code): o Claude Code é usado no VS Code. O toque no JARVIS ativa `com.microsoft.VSCode` (padrão, configurável); o URI `vscode://anthropic.claude-code/open` não é a ação padrão porque abre uma aba nova. Limitações aceitas e registradas na Fase D: não é possível focar o terminal integrado nem o painel específico, e com várias janelas vem à frente a que o VS Code escolher.
9. Fase F (Aider e Windsurf): ambos ganham lane própria, porque o código-fonte é público e cada adaptador é isolado. A ordem é Codex CLI, Gemini CLI, Copilot CLI, Aider (via comando de notificação, nível reduzido) e Windsurf (depois de conferir o esquema real no produto instalado). Cada lane é detalhada na Fase F no mesmo nível das demais.
10. Fase G (negar versus cápsula): decisão tomada pelo desenvolvimento, a mais simples e segura. O Stark Bar aprova automaticamente só ferramentas de baixo risco escolhidas por nome (lista inicial vazia e lista de bloqueio fixa); para todo o resto NÃO responde e o pedido volta ao diálogo normal do agente; nunca nega por conta própria. A cápsula com aprovação por toque e o prazo de decisão saíram do escopo; a aprovação por toque fica como evolução futura opcional.

### 5.2 Pendências

Nenhuma decisão de produto pendente. As três pendências anteriores (host do Claude Code, lane de Aider e Windsurf, conflito entre negar e a cápsula) foram resolvidas em 20/12/2026 e estão nos itens 8, 9 e 10 acima. O que resta são verificações técnicas, não decisões, e cada uma está na fase correspondente: teste de toque, ativação do VS Code, `statusLine` no painel da extensão do VS Code, resposta `{}` e `allow` no Cursor, esquema real do Windsurf e comportamento da aprovação automática no painel e na CLI do VS Code.

## 6. Pendências técnicas (antes em comentários do código)

- Validar no hardware se `NSClickGestureRecognizer` com toque direto recebe o toque na barra global apresentada por API privada (`TouchBarStatusView`; ver `TOUCHBAR.md`).
- Hologramas definitivos de FRIDAY, EDITH e Vision já existem; conferir a legibilidade das cinco formas em slots de 26,5 pt no hardware (checklist de `TOUCHBAR.md`).
- Validar no hardware se o modal global entrega o toque ao reconhecedor de cada holograma com cinco agentes na barra, e se o clique do mouse no HUD dispara a ação (o reconhecedor usa `allowedTouchTypes = [.direct]`).
- Capturar payloads reais de Codex CLI, Gemini CLI e Copilot CLI (hoje só há fixtures) e comparar com a lista fechada de cada adaptador antes de declarar a versão testada.
- `CodexNotifyInstaller` é o único `AgentModeInstaller` real; Gemini e Copilot não oferecem `alternativeCommand` (fora de `supportedModes`), apesar de o instalador de cada adaptador ainda aceitar um comando alternativo.
- (resolvido na etapa f7-validate) `PendingAgentAdapter` foi removido: os cinco agentes têm adaptadores reais.
- (resolvido na etapa f11-app-only) `--uninstall-hooks` e **Desinstalar Stark Bar…** removem o `notify` do Codex.
- `PlatformServices` ainda não é injetado no `AssistantCoordinator` (o app usa as implementações macOS direto) e a primeira sondagem da Touch Bar (`ioreg` e `pgrep`) roda de forma síncrona na thread principal na abertura do app; depois ela é cacheada por 30 s. Tornar a primeira sondagem assíncrona exige que o `PresentationRouter` aceite uma resolução inicial provisória.
- Aider, Windsurf, Linux, Windows e extensões de IDE (itens da Fase F acima).
- Estatísticas do sistema: temperatura e ventoinha em Apple Silicon dependem de sensores HID privados (API não documentada); não implementados. Hoje essas métricas voltam `notSupportedOnThisMac` e o Diagnóstico explica. Antes de implementar: medir a estabilidade entre versões do macOS, manter tudo isolado em `Integration/Metrics/` e atualizar o [SECURITY.md](../SECURITY.md).
- Estatísticas do sistema: validar na Touch Bar física o checklist 14 a 20 do `TOUCHBAR.md` (largura ao lado dos cinco agentes, anéis e barras, limiares, HUD, menu, item que some sem deixar espaço, coleta com o menu aberto em modo de rastreamento e pausa sem superfície visível).
- Estatísticas do sistema, ideias curtas (sem compromisso): histórico em minigráfico no HUD, uso por núcleo, escolha do volume de armazenamento e da interface de rede, alerta ao cruzar o limite crítico e mais de uma temperatura (CPU e GPU separadas).
