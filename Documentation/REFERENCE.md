# Referência de uso

Detalhes de preferências, hooks, scripts e testes. O resumo está no [README](../README.md); a arquitetura, em [ARCHITECTURE.md](ARCHITECTURE.md); o significado de cada animação, em [TOUCHBAR.md](TOUCHBAR.md).

## Instalar, desinstalar e empacotar

O usuário final só precisa do `StarkBar.app`: arrastar para Aplicativos, abrir e seguir o guia de início. Dentro do app:

- **Hooks** (guia de início e Preferências > Hooks): instalar, reinstalar, remover e trocar o modo de integração por agente, com pré-visualização e backup.
- **Abrir ao iniciar sessão** (guia de início e Preferências > Avançado): login item pelo `SMAppService`, com estado (ligado, aguardando aprovação, desligado, indisponível) e erro mostrados na tela; **Ajustes do Sistema…** abre os Itens de Início.
- **Diagnóstico** (menu > **Abrir diagnóstico**) e **prévia dos hooks** (Preferências > Hooks): substituem os antigos scripts de diagnóstico e de pré-visualização.
- **Desinstalar Stark Bar…** (menu da barra e Preferências > Avançado): `UninstallService` remove os hooks do Stark Bar dos cinco agentes (inclui a chave `notify` do Codex, só se for do Stark Bar), desliga o item de login, apaga as preferências (a menos que **Manter minhas preferências** esteja marcado) e a pasta de logs, se existir. Antes de editar cada arquivo faz backup em `~/Library/Application Support/StarkBar/backups`, que é mantido. Se a remoção de hooks de algum agente falhar (por exemplo, JSON inválido), nada mais é tocado e o app continua aberto. No fim o app se despede e encerra; o `.app` não é apagado: arraste-o para o Lixo (a despedida tem **Mostrar no Finder**).

Binário, para uso em terminal: `StarkBar.app/Contents/MacOS/StarkBar --preview-hooks | --install-hooks | --uninstall-hooks` (cinco agentes de uma vez; `--uninstall-hooks` também remove o `notify` do Codex). `STARKBAR_HOME=<pasta existente>` redireciona esses três comandos (e só eles) para outra pasta em vez do HOME real; é como testar sem tocar no usuário.

## Compilar e executar

```bash
Scripts/dev.sh build [debug|release] [--arch native|arm64|x86_64|universal]
Scripts/dev.sh run [--no-build]
Scripts/dev.sh package [--native] [--skip-build] [--output PASTA]
```

O bundle sai em `build/StarkBar.app` e leva `Contents/Resources/starkbar-forward-event.sh`, o encaminhador genérico dos cinco agentes (`build` e `package` conferem que ele existe, é executável, tem sintaxe válida e menciona `claude`, `cursor`, `codex`, `gemini` e `copilot`). `--arch universal` compila arm64 e x86_64 e junta com `lipo`. A assinatura é ad hoc por padrão; `CODESIGN_IDENTITY="Developer ID Application: ..."` usa uma identidade (veja [RELEASING.md](RELEASING.md)). A versão vem de `STARKBAR_VERSION` e o número de build de `STARKBAR_BUILD`, com padrão no `Resources/Info.plist`. `STARKBAR_SCRATCH_PATH` troca a pasta de build do SwiftPM. `Scripts/dev.sh --help` lista tudo.

`package` gera `StarkBar-<versão>.zip` (`ditto -c -k --keepParent`) e `StarkBar-<versão>.dmg` (`hdiutil`, com o app e um atalho para Aplicativos), cada um com `.sha256` ao lado (`shasum -a 256 -c <arquivo>.sha256` confere). Compila universal por padrão (`--native` só para este Mac). Sem assinatura Developer ID e notarização, o macOS bloqueia o app baixado: clique direito > Abrir (macOS 15 ou superior: Ajustes do Sistema > Privacidade e Segurança > Abrir Mesmo Assim) ou `xattr -dr com.apple.quarantine /Applications/StarkBar.app`. A notarização é passo futuro ([RELEASING.md](RELEASING.md)).

`build/` e `.build/` contêm caminhos absolutos da máquina de quem compilou e não devem ser distribuídos nem versionados.

O servidor local escuta em `127.0.0.1:53777` (porta configurável). O app fica na barra de menus e não precisa estar em primeiro plano. A janela de diagnóstico e as Preferências abrem pelo ícone da barra de menus. A instalação de hooks nunca acontece sozinha na inicialização.

## Guia de início

Na primeira abertura (preferência `hasCompletedOnboarding` falsa; quem já tinha configurações salvas de versões anteriores não o vê sozinho) abre a janela **Guia de início** com três passos e estado ao vivo: (1) Touch Bar detectada e integração global disponível (em Mac sem Touch Bar o guia informa que os hologramas vão para o HUD ou a barra de menus); (2) hooks por agente, com **Instalar…** (pré-visualização, confirmação e backup, como na aba Hooks); (3) **Testar**, que toca a demonstração, e **Abrir ao iniciar sessão** (opcional, desligado). Fechar a janela ou **Concluir** marca o guia como visto; o item **Guia de início…** do menu o reabre. `--show-onboarding` o abre na inicialização (desenvolvimento).

## Sinais no menu e no ícone

- Hooks ausentes (nenhum agente instalado) ou desatualizados (porta, encaminhador ou `notify` do Codex): ponto laranja no ícone, aviso na dica e, no menu, **Instalar hooks…** ou **Reinstalar hooks…**, que instala direto com a mesma confirmação.
- Servidor local que não subiu (por exemplo, porta ocupada): ponto vermelho, a causa no menu e **Mudar porta…**, que abre Preferências > Avançado. Depois de mudar a porta, reinstale os hooks (e, no Codex, confie neles de novo em `/hooks`).
- **Ocultar HUD** / **Mostrar HUD** (⌥⌘H) alterna o HUD flutuante.

## Preferências

Menu da barra de menus › **Preferências…** (⌘,). As mudanças valem na hora e ficam no domínio `com.starkbar.app.preferences` do `UserDefaults` (schema 6). Barra lateral com sete painéis, no padrão das Configurações do Sistema:

- **Assistentes**: liga e desliga cada um dos cinco agentes, nome exibido, cor de destaque, avisos (estalo de falha, urgência na espera, satélites) e **modo de integração**, com prévia ao vivo.
- **Aparência**: brilho, tamanho e ordem dos hologramas, com prévia ao vivo.
- **Comportamento**: feedback de conclusão e erro, limiares de espera, movimento, **barra e prioridade** (modo, limite, critério, fixados, ociosos), **efeitos** (intensidade), **onde mostrar** (superfície, posição e tamanho do HUD) e a seção **Touch Bar** (recuperação automática e seu intervalo, mostrar assistentes ociosos).
- **Toque**: por agente, a ação ao tocar (e o app, o endereço ou o atalho que ela usa) e "abrir se fechado".
- **Estatísticas**: chave geral, métricas (liga, desliga e ordem), estilo, intervalo, unidade de temperatura, rótulos, modo compacto e limites de alerta, com prévia ao vivo ([detalhes](#estatísticas-do-sistema)).
- **Hooks**: estado por agente, instalar, remover e pré-visualizar, com confirmação.
- **Avançado**: porta, sessões, abrir no login, nível de log, exportar e importar configurações, restaurar.

Cada painel (menos Hooks) tem **Restaurar esta seção…**.

| Preferência | Padrão | Faixa |
| --- | --- | --- |
| Feedback de concluído | 4,2 s | 1 a 30 s |
| Feedback de erro | 5 s | 1 a 30 s |
| Sessão inativa após | 30 min | 5 min a 4 h |
| Trabalho parado após | 10 min | 1 min a 2 h |
| Agentes exibidos | os cinco | |
| Porta do servidor local | 53777 | 1024 a 65535 |
| Reduzir movimento sempre | desligado | |
| Urgência: atenção a partir de | 15 s | 5 a 300 s |
| Urgência: urgente a partir de | 45 s | sempre pelo menos 5 s acima da atenção |
| Barra: hologramas visíveis | todos | todos ou limitar |
| Barra: máximo (modo limitar) | 4 | 1 a 8 |
| Barra: prioridade | urgência | urgência (espera, erro, trabalho, recente), ordem fixa ou mais recente |
| Barra: fixados | nenhum | agentes que o limite nunca tira da barra |
| Barra: ociosos | esmaecidos | esmaecidos ou ocultos |
| Efeitos: intensidade | 100% | 0 a 100% |
| Superfície | automático | automático, Touch Bar, HUD flutuante ou barra de menus |
| HUD: posição | base, centralizado | seis âncoras (cantos superiores e inferiores, topo e base centralizados) |
| HUD: tamanho | médio | pequeno (×0,8), médio (×1) ou grande (×1,25) |
| Recuperação da Touch Bar (Comportamento) | ligada, 3 s | 1 a 30 s |
| Mostrar agentes ociosos | desligado | |
| Abrir se fechado (toque) | ligado | |

Por agente (`AgentPreferences`): nome (até 24 caracteres), cor de destaque (`#RRGGBB`), avisos (todos ligados), modo de integração (`cliHooks`), ação ao tocar (nenhuma), app a focar (Terminal para JARVIS, FRIDAY, EDITH e Vision; Cursor, `com.todesktop.230313mzl4w4u92`, para o ULTRON), endereço, atalho, silenciado e pausado (desligados).

O `schemaVersion` atual é 6. A leitura é tolerante: valor desconhecido volta ao padrão, e quem veio de um schema menor ganha os agentes novos ligados e no fim da ordem; o toque de antes (uma ação global) é copiado para cada agente, e o bloco `stats` (novo no schema 6) nasce com os padrões da seção [Estatísticas do sistema](#estatísticas-do-sistema).

Mudar a porta pede confirmação, reinicia o servidor e exige reinstalar os hooks, que apontam para a porta antiga (no Codex, a mudança de hash também pede nova confiança em `/hooks`). **Abrir ao iniciar sessão** usa `SMAppService.mainApp` (macOS 13+); nenhum LaunchAgent manual é criado. O item **Mostrar na Touch Bar** (⌘T) reapresenta a barra global na hora, caso o sistema a feche (por exemplo ao tocar no X).

Os tempos de expiração de sessão estão em [TOUCHBAR.md](TOUCHBAR.md#o-que-cada-animação-significa).

### Superfícies

| Superfície | Valor salvo | Comportamento |
| --- | --- | --- |
| Automático | `automatico` | Touch Bar se há hardware, `TouchBarServer` e a integração global; senão, HUD flutuante |
| Touch Bar | `touchBar` | barra global; se não estiver utilizável, cai para o HUD (o Diagnóstico mostra "Superfície pedida" e "Superfície ativa") |
| HUD flutuante | `hudFlutuante` | painel que não ativa, em todos os Spaces, arrastável, com botão direito > **Ocultar HUD**; posição e tamanho nas preferências |
| Barra de menus | `barraDeMenus` | item com um ponto por agente e a contagem de ativos; o menu lista cada agente, o estado (com "silenciado", "pausado" ou "desativado") e as ações |

### Ações ao tocar

Cada agente tem a própria ação (`TapAction`), executada por `AgentTapActionRunner` e disparada pelo toque na Touch Bar, pelo clique no HUD e pelo item do agente na barra de menus:

| Ação | Valor salvo | Detalhe |
| --- | --- | --- |
| Não fazer nada | `none` | padrão |
| Focar o app do agente | `focusApp` | ativa o app pelo bundle id; abre se estiver fechado e "abrir se fechado" estiver ligado |
| Abrir a pasta da sessão | `openProject` | abre no app escolhido o `cwd` da sessão mais recente do agente (precisa ser caminho absoluto e diretório existente); sem pasta conhecida, só foca o app |
| Abrir as Preferências | `openPreferences` | painel Assistentes |
| Abrir o Diagnóstico | `openDiagnostics` | |
| Copiar resumo | `copyStatus` | uma linha: nome, produto, estado, subagentes, pausado, silenciado |
| Silenciar ou reativar avisos | `toggleMute` | por agente |
| Pausar ou retomar | `togglePause` | enquanto pausado, os eventos do agente são ignorados |
| Abrir um endereço | `openURL` | só `http` ou `https` |
| Rodar um atalho | `runShortcut` | `/usr/bin/shortcuts run <nome>` com o nome como argumento (sem shell, sem interpolação); 1 a 80 caracteres, sem quebra de linha nem hífen inicial |

## Estatísticas do sistema

Bloco `stats` de `StarkBarPreferences` (schema 6), também presente no arquivo de **Exportar…** e **Importar…**. Valor ausente, de tipo errado ou desconhecido volta ao padrão; métrica desconhecida na lista é descartada e as que faltam entram no fim, com o estado padrão.

| Campo (JSON) | Padrão | Valores e faixa |
| --- | --- | --- |
| `isEnabled` | `true` | liga ou desliga tudo (sem coleta quando `false`) |
| `metrics` | cinco ligadas, nesta ordem: `cpu`, `memory`, `gpu`, `storage`, `temperature`; depois `network`, `battery` e `fan` desligadas | lista de `{ "metric": <id>, "isOn": <bool> }`; a ordem da lista é a ordem na barra; sem repetidos |
| `style` | `aneis` | `aneis` (anéis luminosos) ou `barras` (barras segmentadas) |
| `refreshSeconds` | `2` | `1`, `2` ou `5` (outro número vai para o mais próximo) |
| `temperatureUnit` | `celsius` | `celsius` ou `fahrenheit`; só muda a exibição |
| `showsLabels` | `true` | nome curto ao lado de cada leitura |
| `compactAutomatically` | `true` | encolhe a tira quando não cabe (veja abaixo) |
| `thresholds` | padrões da tabela de limites | por métrica, `{ "attention": n, "critical": n }` |

Limites de alerta (`thresholds`): a leitura fica âmbar a partir de `attention` e vermelha a partir de `critical`. Os valores são corrigidos ao ler: finitos, invertidos trocam de lugar e `critical` fica pelo menos 1 acima de `attention`. Só as cinco primeiras métricas têm limites; rede, bateria e ventoinha não têm.

| Métrica (`metric`) | Atenção | Crítico | Faixa permitida | Unidade dos limites |
| --- | --- | --- | --- | --- |
| `cpu` | 70 | 90 | 1 a 100 | % |
| `memory` | 75 | 90 | 1 a 100 | % |
| `gpu` | 70 | 90 | 1 a 100 | % |
| `storage` | 85 | 95 | 1 a 100 | % |
| `temperature` | 75 | 90 | 30 a 120 | °C (sempre, mesmo exibindo °F) |
| `network`, `battery`, `fan` | sem limites | | | |

### Métricas e fontes

| Métrica | Leitura | Fonte | Observações |
| --- | --- | --- | --- |
| `cpu` | % de uso de todos os núcleos | `host_processor_info` (diferença entre duas leituras) | suavizada em 3 amostras |
| `memory` | % em uso | `host_statistics64` | |
| `gpu` | % de uso do acelerador | IORegistry, `IOAccelerator` > `PerformanceStatistics` (`Device Utilization %` e variantes) | suavizada em 3 amostras |
| `storage` | % usado do volume de inicialização | atributos do volume (`URLResourceKey`) | |
| `temperature` | CPU em °C (ou GPU, se a CPU não responder) | SMC (`AppleSMC`): `TC0P`, `TC0D`, `TC0E`, `TC0F`, `TCXC`, `TC1C`; GPU `TG0P`, `TG0D`, `TGDD` | só Mac Intel; aceita 0 a 130 °C |
| `network` | download e upload por segundo | `getifaddrs` (contadores de bytes, diferença entre duas leituras) | soma as interfaces ativas, sem loopback nem virtuais (`utun`, `bridge`, `awdl` e afins); exibe KB/s, MB/s ou GB/s |
| `battery` | % de carga e se está carregando | IOKit (`IOPowerSources`) | ausente em Mac sem bateria |
| `fan` | RPM da ventoinha mais rápida | SMC: `FNum`, `F<n>Ac`, `F<n>Mx` | só Mac Intel; até 4 ventoinhas; aceita 0 a 20 000 RPM |

### Motivos de indisponibilidade

Uma métrica sem leitura é omitida da barra, do HUD e do menu; o Diagnóstico mostra o motivo (`MetricUnavailableReason`):

| Motivo | Texto no app | Quando |
| --- | --- | --- |
| `sensorMissing` | Este Mac não tem esse sensor ou ele não respondeu. | leitura falhou, valor não finito ou fora do plausível |
| `notSupportedOnThisMac` | Esta leitura não é compatível com este Mac. | temperatura e ventoinha em Apple Silicon (sensores HID privados ainda não implementados) |
| `permissionDenied` | O macOS não permitiu ler este sensor. | reservado; hoje nenhum amostrador o usa |
| `notYetSampled` | Ainda não houve leitura. | CPU e rede na primeira coleta (precisam de duas leituras); some em até 0,5 s |
| `disabled` | Métrica desligada nas Preferências. | métrica desligada ou estatísticas desligadas (não aparece como problema) |

### Superfícies e coleta

Ids de superfície (`StatsSurfaceID`), usados pela coleta e pelo Diagnóstico:

| Id | Superfície | Visível quando |
| --- | --- | --- |
| `touchBar` | item `com.starkbar.app.stats` da Touch Bar (até 800 pt) | a barra global está disponível e apresentada |
| `hud` | faixa de 260 pt abaixo dos hologramas | o HUD está presente e não foi ocultado |
| `menuBar` | submenu **Estatísticas** | o menu da barra está aberto |
| `preferencesPreview` | prévia do painel Estatísticas | o painel está na tela (não conta em "Superfícies visíveis" do Diagnóstico) |

A coleta só roda com `isEnabled`, pelo menos uma métrica ligada e pelo menos uma superfície visível; senão fica pausada e nada é agendado. Cada coleta roda fora da thread principal (`Task.detached`, prioridade `utility`).

Modo compacto (`compactAutomatically`): quando a tira não cabe em 800 pt (Touch Bar) ou 260 pt (HUD), remove os rótulos, depois reduz o medidor (anéis de 28 a 20 pt, barras de 56 a 24 pt) e o espaço e, só por último, esconde as métricas do fim da lista. Com ele desligado, a tira mantém o tamanho cheio e pode ser cortada.

### Schema 6 e migração

- `StarkBarPreferences.currentSchemaVersion` é 6 (`statsIntroducedInSchemaVersion`); `PreferencesSection.stats` restaura só o bloco `stats` (**Restaurar esta seção…** do painel).
- Preferências de schemas 1 a 5 e o arquivo exportado antigo carregam normalmente: o bloco `stats` não existe nelas e vira o padrão (estatísticas ligadas, com CPU, RAM, GPU, armazenamento e temperatura). A próxima gravação já sai no schema 6.
- Um `stats` ilegível não invalida o resto das preferências: só ele volta ao padrão.
- Um arquivo com `schemaVersion` maior que 6 é recusado ao importar.

## Hooks

```bash
StarkBar.app/Contents/MacOS/StarkBar --preview-hooks     # pré-visualiza, sem gravar
StarkBar.app/Contents/MacOS/StarkBar --install-hooks     # instala
StarkBar.app/Contents/MacOS/StarkBar --uninstall-hooks   # remove só as entradas deste projeto (e o notify do Codex)
```

As três flags atuam nos **cinco agentes** de uma vez (para instalar ou remover um só, use Preferências > Hooks, onde também ficam os modos de integração). A tabela resume o que cada um recebe; os detalhes de Gemini, Codex e Copilot estão nas seções abaixo.

| Agente | Arquivo | Tipo | Eventos | Encaminhador |
| --- | --- | --- | --- | --- |
| Claude Code (JARVIS) | `~/.claude/settings.json` | HTTP hook em `127.0.0.1:<porta>/v1/hooks/claude`, `timeout` 2 | 13 | nenhum (o servidor filtra) |
| Cursor (ULTRON) | `~/.cursor/hooks.json` | command: `./hooks/starkbar-forward-event.sh cursor` | 10 | `~/.cursor/hooks/` |
| Codex CLI (FRIDAY) | `~/.codex/hooks.json` (ou `notify` em `~/.codex/config.toml`) | command | 10 | `~/.codex/hooks/` |
| Gemini CLI (EDITH) | `~/.gemini/settings.json` | command, `timeout` 2000 ms | 7 | `~/.gemini/hooks/` |
| Copilot CLI (Vision) | `~/.copilot/hooks/starkbar.json` | command (`bash`), `timeoutSec` 5 | 11 | `~/.copilot/hooks/` |

O Claude Code recebe HTTP hooks locais. Os demais recebem command hooks que encaminham só metadados fechados: evento, sessão, ferramenta, tipo de notificação, tipo de falha, interrupção, status do turno, um indicador de falha de ferramenta, o marcador `recoverable`, um identificador opaco de subagente e a pasta da sessão (`cwd`, só o caminho). Nunca prompt, comando, mensagem de erro, resumo, resposta, `tool_input` nem `tool_response`. A lista de eventos e o fluxo estão em [ARCHITECTURE.md](ARCHITECTURE.md#hooks).

Hooks de versões anteriores do projeto (quando se chamava JarvisClaude) são reconhecidos e substituídos na instalação e removidos na desinstalação.

| Sinal | Claude Code | Cursor | Codex CLI | Gemini CLI | Copilot CLI |
| --- | --- | --- | --- | --- | --- |
| Permissão (espera) | `PermissionRequest` | (sem evento) | `PermissionRequest` | `Notification` `ToolPermission` | `Notification` `permission_prompt` ou `elicitation_dialog` |
| Falha de ferramenta | `PostToolUseFailure` | `postToolUseFailure` | (sem evento) | `AfterTool` com erro | `PostToolUseFailure`; `ErrorOccurred` recuperável |
| Subagente inicia | `SubagentStart` | `subagentStart` | `SubagentStart` | (sem evento) | `SubagentStart` |
| Subagente termina | `SubagentStop` | `subagentStop` | `SubagentStop` | (sem evento) | `SubagentStop` |
| Cancelamento (Esc) | `Interrupt` (2.1.335+) | o `stop` informa `aborted` | `Interrupt` | (sem evento) | (sem evento) |

Quem instalou os hooks numa versão anterior precisa reinstalá-los pela aba Hooks para receber os eventos novos e o cabeçalho exigido pelo servidor.

Limitação: o `subagentStop` do Cursor não traz identificador do subagente, então o contador é decrementado sem casar com o `subagentStart`. No Claude Code o `agent_id` casa os dois. Um Stop sem Start nunca deixa o contador negativo.

Backups ficam em `~/Library/Application Support/StarkBar/backups`.

### Modos de integração

Cada agente guarda um `IntegrationMode`; as Preferências (Assistentes) só oferecem os modos que o adaptador declara em `supportedModes`:

| Modo | Efeito |
| --- | --- |
| `cliHooks` (padrão) | instala os hooks da tabela acima |
| `alternativeCommand` | Codex: grava `notify` em `~/.codex/config.toml` e remove os hooks (só fim de turno). Gemini e Copilot não o declaram em `supportedModes` (seus adaptadores ainda aceitam um comando alternativo, que deveria imprimir só JSON, mas o app não o oferece): na prática só o Codex usa este modo |
| `ideExtension` | ponto de extensão; nenhum adaptador o implementa |
| `manual` | remove o que o Stark Bar instalou do agente; os eventos passam a depender de você |

Mudar de modo remove a instalação do modo anterior (por exemplo, ir de `notify` para hooks apaga a chave `notify` do Stark Bar).

## Rotas HTTP

O servidor escuta só em `127.0.0.1:<porta>` (padrão 53777). Os exemplos desta seção e da seguinte foram executados contra uma instância de teste, e cada payload sai das fixtures dos testes ou do comportamento verificado do parser.

| Rota | Método | Quem envia | Resposta |
| --- | --- | --- | --- |
| `/health` | `GET` | você (diagnóstico) | `200` com `{"ok":true,"service":"starkbar"}` |
| `/v1/hooks/claude` | `POST` | HTTP hook do Claude Code | `200` sem corpo |
| `/v1/hooks/cursor` | `POST` | encaminhador (`cursor`) | `200` sem corpo |
| `/v1/hooks/codex` | `POST` | encaminhador (`codex`) | `200` sem corpo |
| `/v1/hooks/gemini` | `POST` | encaminhador (`gemini`) | `200` sem corpo |
| `/v1/hooks/copilot` | `POST` | encaminhador (`copilot`) | `200` sem corpo |
| `/v1/events` | `POST` | `Scripts/dev.sh` e o simulador do Diagnóstico | `200` sem corpo |

Todo `POST` exige `Content-Type: application/json`, `X-StarkBar-Hook: starkbar`, nenhum `Origin` e `Host` igual a `127.0.0.1:<porta>` ou `localhost:<porta>`. As falhas respondem `{"ok":false}` com 400 (corpo vazio, JSON inválido ou que não é objeto), 403 (`Origin`, `Host` ou cabeçalho do hook), 404 (rota), 405 (método), 408, 411, 413, 415, 431 ou 503; a tabela completa e um `curl` por rota estão no [README](../README.md#2-enviar-eventos-com-curl). Um `200` só diz que a requisição era válida: um `hook_event_name` que o agente não instala, ou um payload sem `session_id`, é descartado depois (e vai para o log).

## Hooks instalados por agente

Como ler as tabelas: a coluna **Sinal** é o `AssistantEventKind` que o adaptador devolve e a tabela abaixo diz o que cada sinal faz com o estado da sessão (`StateMachine`).

| Sinal | Efeito |
| --- | --- |
| `sessionStart` | cria a sessão ociosa (sem holograma) |
| `promptSubmitted` | pensando |
| `toolStarted` | trabalhando |
| `toolFinished` | volta a pensando (só dentro de um turno) |
| `toolFailed` | glitch de falha; esperando vira pensando, o resto não muda |
| `thinkingTick` | pensando, só a partir de ocioso, pensando ou trabalhando |
| `subagentStarted` / `subagentStopped` | atualiza os satélites; o estado não muda |
| `permissionRequested` | esperando |
| `notification` | `permission_prompt`, `elicitation_dialog`, `elicitation_url_dialog` e `agent_needs_input` levam a esperando (dentro de um turno); `idle_prompt` e `agent_completed`, a ocioso; os demais tipos não mudam nada |
| `turnCompleted` | concluído |
| `turnFailed` | erro |
| `turnAborted` | ocioso, sem erro |
| `sessionEnded` | inativo |

### Claude Code (JARVIS), `POST /v1/hooks/claude`

| Evento | Sinal |
| --- | --- |
| `SessionStart` | `sessionStart` |
| `UserPromptSubmit` | `promptSubmitted` |
| `PreToolUse` | `toolStarted` |
| `PostToolUse` | `toolFinished` |
| `PostToolUseFailure` | `toolFailed` (com `is_interrupt`, `turnAborted`) |
| `SubagentStart` / `SubagentStop` | `subagentStarted` / `subagentStopped` (`agent_id`) |
| `PermissionRequest` | `permissionRequested` |
| `Notification` | `notification` (`notification_type`) |
| `Stop` | `turnCompleted` |
| `StopFailure` | `turnFailed` |
| `Interrupt` | `turnAborted` (Claude Code 2.1.335 ou superior) |
| `SessionEnd` | `sessionEnded` |

Payload mínimo aceito (o Claude Code envia o payload inteiro; o servidor descarta tudo fora da lista fechada):

```json
{"hook_event_name":"PermissionRequest","session_id":"demo-claude","tool_name":"Bash"}
```

Entrada gravada em `~/.claude/settings.json` (uma por evento, com a porta atual):

```json
{
  "hooks": {
    "PermissionRequest": [
      { "hooks": [ { "type": "http", "url": "http://127.0.0.1:53777/v1/hooks/claude", "headers": { "X-StarkBar-Hook": "starkbar" }, "timeout": 2 } ] }
    ]
  }
}
```

### Cursor (ULTRON), `POST /v1/hooks/cursor`

| Evento | Sinal |
| --- | --- |
| `sessionStart` / `sessionEnd` | `sessionStart` / `sessionEnded` |
| `beforeSubmitPrompt` | `promptSubmitted` |
| `preToolUse` / `postToolUse` | `toolStarted` / `toolFinished` |
| `postToolUseFailure` | `toolFailed` |
| `subagentStart` / `subagentStop` | `subagentStarted` / `subagentStopped` (sem identificador) |
| `stop` | `turnCompleted`; com `status` `aborted`, `turnAborted`; com `error`, `turnFailed` |
| `afterAgentThought` | `thinkingTick` |

O Cursor não tem evento de permissão nem de interrupção. O encaminhador recebe o JSON do hook no stdin (aqui com campos que nunca saem da máquina) e envia só os metadados:

```json
{"hook_event_name":"preToolUse","conversation_id":"conv-1","tool_name":"Shell","command":"rm -rf /","prompt":"segredo","cwd":"/Users/voce/projeto"}
```

```json
{"hook_event_name": "preToolUse", "session_id": "conv-1", "tool_name": "Shell", "source": "cursor", "cwd": "/Users/voce/projeto"}
```

O primeiro é a entrada; o segundo, o corpo enviado ao servidor (o encaminhador respondeu `{"permission":"allow"}` e saiu com 0). Entrada gravada em `~/.cursor/hooks.json`:

```json
{ "version": 1, "hooks": { "preToolUse": [ { "command": "./hooks/starkbar-forward-event.sh cursor" } ] } }
```

### Codex CLI (FRIDAY), `POST /v1/hooks/codex`

| Evento | Sinal |
| --- | --- |
| `SessionStart` / `SessionEnd` | `sessionStart` / `sessionEnded` |
| `UserPromptSubmit` | `promptSubmitted` |
| `PreToolUse` / `PostToolUse` | `toolStarted` / `toolFinished` |
| `PermissionRequest` | `permissionRequested` |
| `SubagentStart` / `SubagentStop` | `subagentStarted` / `subagentStopped` (`agent_id`) |
| `Stop` | `turnCompleted` |
| `Interrupt` | `turnAborted` |

O Codex não tem evento de falha de ferramenta nem de erro de turno. Entrada e corpo enviado (a resposta do encaminhador é `{}`):

```json
{"hook_event_name":"Stop","session_id":"sessao-codex","last_assistant_message":"segredo"}
```

```json
{"hook_event_name": "Stop", "session_id": "sessao-codex", "source": "codex"}
```

Entrada gravada em `~/.codex/hooks.json`:

```json
{ "hooks": { "PermissionRequest": [ { "hooks": [ { "type": "command", "command": "\"$HOME/.codex/hooks/starkbar-forward-event.sh\" codex", "timeout": 2 } ] } ] } }
```

No modo `notify`, o `~/.codex/config.toml` ganha (na porta padrão) e o Codex passa o JSON do fim de turno como último argumento, que o encaminhador converte em `Stop` com o `thread-id` como sessão:

```toml
# starkbar:notify
notify = ["/Users/voce/.codex/hooks/starkbar-forward-event.sh", "codex", "--notify"]
```

```bash
starkbar-forward-event.sh codex --notify '{"type":"agent-turn-complete","thread-id":"thr-1","cwd":"/Users/voce/projeto","last-assistant-message":"segredo"}'
```

### Gemini CLI (EDITH), `POST /v1/hooks/gemini`

| Evento | Sinal |
| --- | --- |
| `SessionStart` / `SessionEnd` | `sessionStart` / `sessionEnded` |
| `BeforeAgent` | `promptSubmitted` |
| `BeforeTool` | `toolStarted` |
| `AfterTool` | `toolFinished`; com `tool_failed` verdadeiro ou `tool_response.error`, `toolFailed` |
| `AfterAgent` | `turnCompleted` |
| `Notification` | `notification`; com `notification_type` `ToolPermission`, `permissionRequested` |

O Gemini não tem eventos de subagente nem de cancelamento. Corpo enviado para uma ferramenta que falhou, e payload de permissão:

```json
{"hook_event_name": "AfterTool", "session_id": "g1", "tool_name": "read_file", "source": "gemini", "tool_failed": true}
```

```json
{"hook_event_name":"Notification","session_id":"demo-gemini","notification_type":"ToolPermission"}
```

Entrada gravada em `~/.gemini/settings.json` (o `<HOME>` é o caminho absoluto da sua pasta pessoal):

```json
{ "hooks": { "BeforeTool": [ { "hooks": [ { "type": "command", "name": "starkbar", "timeout": 2000,
  "command": "[ -x '<HOME>/.gemini/hooks/starkbar-forward-event.sh' ] && '<HOME>/.gemini/hooks/starkbar-forward-event.sh' gemini || echo '{}'" } ] } ] } }
```

### Copilot CLI (Vision), `POST /v1/hooks/copilot`

| Evento | Sinal |
| --- | --- |
| `SessionStart` / `SessionEnd` | `sessionStart` / `sessionEnded` |
| `UserPromptSubmit` | `promptSubmitted` |
| `PreToolUse` / `PostToolUse` | `toolStarted` / `toolFinished` |
| `PostToolUseFailure` | `toolFailed` |
| `Stop` | `turnCompleted` |
| `SubagentStart` / `SubagentStop` | `subagentStarted` / `subagentStopped` (`agent_id`) |
| `ErrorOccurred` | `turnFailed`; com `recoverable` verdadeiro, `toolFailed` |
| `Notification` | `notification`; `permission_prompt` e `elicitation_dialog` levam a esperando |

O Copilot não tem evento de cancelamento. Payload mínimo (a mesma notificação com `sessionId` em camelCase também é aceita pelo encaminhador):

```json
{"hook_event_name":"Notification","session_id":"demo-copilot","notification_type":"permission_prompt"}
```

Entrada gravada em `~/.copilot/hooks/starkbar.json`:

```json
{ "version": 1, "hooks": { "Notification": [ { "type": "command", "timeoutSec": 5, "env": { "STARKBAR_HOOK": "copilot" },
  "bash": "[ -x '<HOME>/.copilot/hooks/starkbar-forward-event.sh' ] && '<HOME>/.copilot/hooks/starkbar-forward-event.sh' copilot || echo '{}'" } ] } }
```

## Encaminhador de eventos

`Resources/starkbar-forward-event.sh` (versão 2, `# starkbar-forwarder-version: 2`) é copiado para a pasta de hooks de cada agente que o usa:

```text
starkbar-forward-event.sh <agente> [--notify <json>]
```

- `<agente>` é `cursor`, `claude`, `codex`, `gemini` ou `copilot` (fora da lista nada é enviado). O JSON do hook vem por stdin ou, com `--notify` (Codex), no último argumento.
- O encaminhador está na versão 2 (`# starkbar-forwarder-version: 2`): a versão 2 passou a repassar o `cwd`, e uma cópia instalada da versão 1 conta como desatualizada até reinstalar os hooks.
- Uma única chamada ao `python3` valida que a entrada é um objeto JSON e monta o corpo só com uma **lista fechada de campos**: `hook_event_name`, `session_id`, `tool_name`, `notification_type`, `source`, `subagent_id`, `parent_conversation_id`, `cwd` (caminho absoluto, até 512 caracteres, sem controles nem `..`), `failure_type` (`error`, `timeout`, `permission_denied`), `is_interrupt`, `status` (`completed`, `aborted`, `error`), `tool_failed` (verdadeiro se `tool_response` traz erro), `recoverable` (verdadeiro) e `starkbar_test_event`. Aceita os nomes alternativos `event`, `hookEventName`, `conversation_id`, `sessionId`, `toolName`, `notificationType`, `agent_id`, `subagentId` e `agentId`, normalizados para snake_case. Sem nome de evento, nada é enviado.
- Com `--notify`, só o evento `agent-turn-complete` com `thread-id` válido vira um `Stop` (com o `cwd` do payload, se houver).
- `STARKBAR_PORT` (1024 a 65535) escolhe a porta (padrão 53777). O envio usa `curl` com `--connect-timeout 0.3`, `--max-time 0.8` e cabeçalho `X-StarkBar-Hook: starkbar`; falhas são descartadas.
- **Sempre sai com 0** e imprime JSON: `{}` para Codex, Gemini e Copilot; para Cursor e Claude mantém as respostas do esquema do Cursor (`{"continue":true}` em `beforeSubmitPrompt`, `{"permission":"allow"}` nos eventos de permissão, `{}` nos demais).

## Diagnóstico, simulação e capturas

O relatório de compatibilidade está no app (menu > **Abrir diagnóstico** > **Copiar relatório**; no terminal, `StarkBar.app/Contents/MacOS/StarkBar --diagnose`).

```bash
Scripts/dev.sh simulate claude PostToolUseFailure minha-sessao
Scripts/dev.sh simulate claude SubagentStart minha-sessao agent-1
Scripts/dev.sh simulate cursor postToolUseFailure minha-sessao "" error
Scripts/dev.sh simulate claude PermissionRequest minha-sessao
Scripts/dev.sh simulate codex PermissionRequest minha-sessao
Scripts/dev.sh simulate gemini Notification minha-sessao
Scripts/dev.sh simulate copilot ErrorOccurred minha-sessao
Scripts/dev.sh capture /tmp/touchbar.png
Scripts/dev.sh renders [--output PASTA]
```

`simulate` recebe fonte (`claude`, `cursor`, `codex`, `gemini` ou `copilot`; também aceita `jarvis`, `ultron`, `friday`, `edith` e `vision`), evento (padrão por agente: `beforeSubmitPrompt` no Cursor, `BeforeAgent` no Gemini, `UserPromptSubmit` nos demais), sessão, identificador de subagente (opcional) e tipo de falha (opcional). O item "Demonstrar assistentes" do menu percorre os mesmos sinais com todos os agentes ligados. `renders` gera capturas das Preferências e dos hologramas fora da tela (opt-in, fora dos testes comuns). O destino padrão é um diretório temporário criado com `mktemp -d`, impresso ao final; as imagens não são versionadas. Se você apontar `--output` para dentro do repositório, o resultado fica por sua conta (`Documentation/captures/` e `Documentation/**/*.png` estão no `.gitignore`).

## Testes

```bash
swift test                              # suíte completa
swift test --skip CompatibilityTests    # só os herméticos (CI sem Touch Bar)
swift test --filter CompatibilityTests  # só verificações do ambiente real
```

Os testes não tocam em `~/.claude`, `~/.cursor`, `~/.codex`, `~/.gemini`, `~/.copilot`, `UserDefaults.standard` nem na Touch Bar real: usam HOME temporário, suítes de preferências próprias, portas efêmeras e relógio injetado. Testes que precisam de sessão gráfica pulam sozinhos sem ela. Detalhes em [ARCHITECTURE.md](ARCHITECTURE.md#testes).

## Gemini

Hooks do Gemini CLI (EDITH). Versão de referência: Gemini CLI 0.74.1 (release de 2026-12-17). Só o Claude Code está instalado nesta máquina: o adaptador é validado com fixtures de payload, não com a CLI real.

Fontes consultadas (branch `main` de `google-gemini/gemini-cli`):

- [docs/hooks/index.md](https://github.com/google-gemini/gemini-cli/blob/main/docs/hooks/index.md): eventos, camadas de configuração, regra de JSON estrito, códigos de saída.
- [docs/hooks/reference.md](https://github.com/google-gemini/gemini-cli/blob/main/docs/hooks/reference.md): esquema de configuração e de entrada por evento.
- [docs/reference/configuration.md](https://github.com/google-gemini/gemini-cli/blob/main/docs/reference/configuration.md): `hooksConfig.enabled` (padrão `true`) e `hooks.*`.
- [releases](https://github.com/google-gemini/gemini-cli/releases): versão mais recente consultada, v0.74.1.

Configuração: `~/.gemini/settings.json` (usuário), com precedência abaixo de `.gemini/settings.json` do projeto e acima de `/etc/gemini-cli/settings.json`. O objeto `hooks` mapeia o evento a uma lista de definições `{ "matcher"?, "sequential"?, "hooks": [ { "type": "command", "command", "name"?, "timeout"? (ms, padrão 60000) } ] }`. Só `type: "command"` existe.

Payload por stdin (campos comuns): `session_id`, `transcript_path`, `cwd`, `hook_event_name`, `timestamp`.

| Evento do Gemini | Campos extras relevantes | Sinal do Stark Bar |
| --- | --- | --- |
| `SessionStart` | `source` (`startup`, `resume`, `clear`) | início de sessão |
| `BeforeAgent` | `prompt` | prompt enviado |
| `BeforeTool` | `tool_name`, `tool_input` | ferramenta iniciada |
| `AfterTool` | `tool_name`, `tool_input`, `tool_response` (`llmContent`, `returnDisplay`, `error`?) | ferramenta concluída; com `tool_response.error` (ou `tool_failed: true` no payload encaminhado), falha |
| `AfterAgent` | `prompt`, `prompt_response`, `stop_hook_active` | turno concluído |
| `Notification` | `notification_type` (`ToolPermission`), `message`, `details` | `ToolPermission` vira espera de permissão; outros tipos, notificação |
| `SessionEnd` | `reason` | fim de sessão |

`BeforeModel`, `AfterModel`, `BeforeToolSelection` e `PreCompress` existem, mas não são instalados (disparam por chunk ou não mudam o estado visível).

Regra crítica de saída: o stdout do hook deve conter só o JSON final; qualquer texto extra (mesmo um `echo` antes) quebra a análise, o Gemini assume "permitir" e trata tudo como `systemMessage`. Logs vão para stderr. Código `0`: stdout lido como JSON; `2`: bloqueio do sistema (stderr vira o motivo); qualquer outro: aviso não fatal.

Instalação do Stark Bar: um command hook por evento, nomeado `starkbar`, `timeout` 2000 ms, apontando para `~/.gemini/hooks/starkbar-forward-event.sh gemini`. O comando gravado tem a forma `[ -x 'SCRIPT' ] && [STARKBAR_PORT=N ]'SCRIPT' gemini || echo '{}'`: se o encaminhador sumir ou perder a permissão, o stdout continua sendo `{}`. O encaminhador só envia metadados de uma lista fechada (nunca prompt, resposta nem `tool_input`; do sistema de arquivos, só o `cwd` da sessão como caminho) e sempre responde `{}` e sai com 0. A mesclagem preserva hooks e chaves de terceiros, grava backup `0600` em `~/Library/Application Support/StarkBar/backups`, segue symlink do `settings.json` e desfaz as gravações se algo falhar.

Limitações conhecidas: um `settings.json` com comentários não é JSON estrito e a instalação aborta sem alterá-lo; hooks de projeto (`.gemini/settings.json`) não são tocados.

## Codex

Fontes consultadas em 2026-12-21: [Codex hooks](https://developers.openai.com/codex/hooks) (esquema de eventos, `hooks.json`, confiança por hash em `/hooks`, `--dangerously-bypass-hook-trust`), [Configuração avançada](https://developers.openai.com/codex/config-advanced) (`notify`, `[hooks]` inline, chaves ignoradas em `.codex/config.toml` de projeto), [Referência de configuração](https://developers.openai.com/codex/config-reference) e o [repositório openai/codex](https://github.com/openai/codex). Versão mais recente na consulta: `rust-v0.179.0` (17/12/2026), declarada como versão testada por fixtures; o Codex não está instalado nesta máquina, então nenhum payload real foi capturado.

Arquivos: `~/.codex/hooks.json` (usuário; `$CODEX_HOME` não é lido pelo Stark Bar) com a mesma forma do Claude Code (evento, grupo de matcher, lista de handlers). O Stark Bar instala só handlers `command`, um por evento: `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PermissionRequest`, `PostToolUse`, `Stop`, `Interrupt`, `SubagentStart`, `SubagentStop`, `SessionEnd`, com `timeout` de 2 s (`Interrupt` e `SessionEnd` aceitam de 1 a 3 s). Comando gravado: `[STARKBAR_PORT=N ]"$HOME/.codex/hooks/starkbar-forward-event.sh" codex`. Os comandos são executados por shell com o `cwd` da sessão como diretório de trabalho.

Payload por stdin (campos comuns): `session_id` (em subagentes, o id da sessão pai), `transcript_path`, `cwd`, `hook_event_name`, `model`, `turn_id`, `permission_mode`; por evento: `tool_name`, `tool_use_id`, `tool_input`, `tool_response`, `agent_id`, `agent_type`, `prompt`, `last_assistant_message`, `source`, `reason`. O encaminhador só repassa `hook_event_name`, `session_id`, `tool_name`, `agent_id` (como `subagent_id`), `cwd` (só o caminho, validado) e os campos fechados dos demais agentes; prompt, respostas, `tool_input` e `tool_response` nunca saem do encaminhador.

Regra de saída: `Stop`, `SubagentStop` e `Interrupt` exigem JSON no stdout quando saem com 0 (texto puro é inválido), por isso o encaminhador responde sempre `{}`, sem decidir nada, e sai com 0. `PreCompact`, `PostCompact`, `PreModelRequest` e `PostModelRequest` existem, mas não são instalados.

Confiança: o Codex só executa hooks não gerenciados depois que o usuário os revisa e aprova em `/hooks`, e pede nova aprovação a cada mudança de hash (inclusive trocar a porta). O Stark Bar avisa isso (`Strings.Codex.trustHooksNotice`) e nunca usa `--dangerously-bypass-hook-trust`.

Modos de integração (`IntegrationMode`): `cliHooks` (`hooks.json` acima); `alternativeCommand` (fallback `notify` em `~/.codex/config.toml`, só fim de turno; o Codex entrega o JSON `agent-turn-complete` com `thread-id` como último argumento, não por stdin); `manual` (remove ambos). A edição do TOML é mínima: a chave `notify` de nível superior é inserida antes da primeira tabela, precedida do marcador `# starkbar:notify`; um `notify` de terceiros nunca é sobrescrito (erro de conflito, nada gravado). `notify` em tabelas (`[profiles.x]`) não conta como conflito.

Interface do encaminhador: veja [Encaminhador de eventos](#encaminhador-de-eventos). No modo `notify` o Codex entrega o JSON `agent-turn-complete` no último argumento (não por stdin); o encaminhador o converte em um `Stop` com o `thread-id` como sessão e o `cwd` do payload. Um `notify` de terceiros em `config.toml` nunca é sobrescrito: a ativação falha com a mensagem de conflito e nada é gravado.

## Copilot

GitHub Copilot CLI (Vision). Versão de referência: **1.0.129** (estável de 18/12/2026; pré-lançamentos 1.0.130-x de 21/12/2026). Consultado em 21/12/2026; o Copilot CLI não está instalado nesta máquina, então os testes usam fixtures do esquema documentado.

Fontes:

- [Hooks reference](https://docs.github.com/en/copilot/reference/hooks-reference) (locais, formato, eventos, payloads, códigos de saída).
- [Configuration directory](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-config-dir-reference) (`~/.copilot`, `COPILOT_HOME`).
- [Using hooks with Copilot CLI](https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/use-hooks).
- [changelog do copilot-cli](https://raw.githubusercontent.com/github/copilot-cli/main/changelog.md) (nomes PascalCase aceitos junto aos camelCase, com payload snake_case compatível com o VS Code; `subagentStart` com hooks nos subagentes).

Esquema usado pelo Stark Bar:

- Arquivo: `~/.copilot/hooks/starkbar.json` (diretório de hooks do usuário, `*.json`, carregado junto com os hooks do repositório em `.github/hooks/*.json`). O Stark Bar nunca escreve em `.github/hooks`, em `~/.copilot/settings.json` nem em arquivos de outros hooks. `COPILOT_HOME` não é lido: com a variável definida, o CLI lê outro diretório.
- Formato: `{"version": 1, "hooks": {"<Evento>": [{"type": "command", "bash": "...", "env": {...}, "timeoutSec": 5}]}}`. Só `command`: HTTP exige `https://` (localhost só com `COPILOT_HOOK_ALLOW_LOCALHOST=1`), então não é usado.
- Eventos (11, nomes PascalCase para o payload snake_case com `hook_event_name` e `session_id`): `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PostToolUseFailure`, `Stop` (`agentStop`), `SubagentStart`, `SubagentStop`, `ErrorOccurred`, `Notification`, `SessionEnd`. O adaptador também entende os nomes camelCase e `PermissionRequest` (não instalado).
- Comando: `[ -x '<script>' ] && [STARKBAR_PORT=N ]'<script>' copilot || echo '{}'`, com o encaminhador em `~/.copilot/hooks/starkbar-forward-event.sh`. O `|| echo '{}'` existe porque `preToolUse` por comando é fail-closed: script ausente ou saída diferente de zero negaria a ferramenta. O `env` `STARKBAR_HOOK=copilot` marca a entrada como do Stark Bar (também no modo comando alternativo).
- Tradução: `Stop` vira turno concluído; `ErrorOccurred` vira falha de turno (`recoverable: true` vira falha de ferramenta); `Notification` com `permission_prompt` ou `elicitation_dialog` vira espera; `agentId`/`agent_id` identifica o subagente. Os agentes `general-purpose` embutidos não emitem `subagentStart`/`subagentStop`.
- Modos de integração: hooks da CLI (padrão), comando alternativo (só o Codex o oferece, via `notify`) e manual. Extensão de IDE fica como ponto de extensão (sem instalador).
- Saída do hook: sempre `{}`; o Stark Bar só observa, nunca decide permissões nem bloqueia o turno.

Limitações conhecidas: o payload do `Notification` mistura `sessionId` camelCase com `hook_event_name` (o encaminhador aceita os dois); o encaminhador repassa `recoverable: true` e o adaptador transforma esse `ErrorOccurred` em falha de ferramenta (o turno continua), enquanto os demais `ErrorOccurred` viram erro de turno; `agent_completed` e `agent_idle` levam a sessão a ocioso pela máquina de estados compartilhada.
