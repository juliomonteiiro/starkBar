# Changelog

Todas as mudanças relevantes deste projeto são registradas aqui. O formato segue o [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/) e o projeto pretende seguir o [Versionamento Semântico](https://semver.org/lang/pt-BR/).

## [Unreleased]

Resultado da revisão e limpeza em quatro ondas. Quem já instalou os hooks precisa reinstalá-los pela aba **Hooks** (novo evento `Interrupt`, cabeçalho `X-StarkBar-Hook` exigido pelo servidor e encaminhador na versão 2, que repassa o `cwd`).

### Adicionado

- Ícone do app (`Resources/AppIcon.icns`, gerado por `Scripts/dev.sh icon` a partir de `Scripts/icon.swift`): anel luminoso sobre uma faixa com os cinco agentes. O `build` o inclui no pacote e cria `build/.metadata_never_index` para o Spotlight não listar o app de desenvolvimento como duplicado do instalado.
- **Estatísticas do sistema na Touch Bar**: um segundo item (`com.starkbar.app.stats`, até 800 pt) ao lado dos hologramas mostra CPU, RAM, GPU, armazenamento e temperatura (ligadas por padrão), mais rede, bateria e ventoinha (desligadas por padrão), em anéis luminosos (padrão) ou barras segmentadas. Cor âmbar e vermelha por limites de atenção e crítico ajustáveis; modo compacto que tira rótulos, reduz medidores e só por último esconde métricas; o item some sem deixar espaço quando não há leitura. Também aparece numa faixa de 260 pt no HUD flutuante e num submenu **Estatísticas** na barra de menus.
- Núcleo portável (`Stats/*`, `Core/StatsPreferences.swift`, só `Foundation`) com modelo de métricas, histórico, `ThresholdPolicy` e formatação, e amostradores macOS em `Integration/Metrics/` (`host_processor_info`, `host_statistics64`, IORegistry, `getifaddrs`, IOKit e `AppleSMC`) ligados por um hub (`SystemMetricsSampler`) que coleta fora da thread principal, só com estatísticas ligadas, ao menos uma métrica e ao menos uma superfície visível (intervalo de 1, 2 ou 5 s; padrão 2 s). Nada é inventado: sensor ausente omite a métrica, e o Diagnóstico explica o motivo. Em Apple Silicon, temperatura e ventoinha ficam indisponíveis por enquanto (ROADMAP).
- Painel **Estatísticas** nas Preferências (métricas, ordem, estilo, intervalo, unidade °C ou °F, rótulos, modo compacto e limites, com prévia ao vivo) e cartão **Estatísticas do sistema** no Diagnóstico e no relatório de texto.
- Preferências no **schema 6** (bloco `stats`, `PreferencesSection.stats`): quem vem de um schema anterior ganha os padrões, sem perder nada; exportação e importação passam a levar o bloco.
- Licença **PolyForm Noncommercial 1.0.0** (`LICENSE`, texto oficial sem alterações e a linha `Required Notice:` do autor no topo): código-fonte disponível para uso pessoal, estudo, pesquisa e organizações sem fins lucrativos; uso comercial exige licença separada do autor. Não é open source pela definição da OSI, e o README e o CONTRIBUTING dizem isso. Contribuições entram sob a mesma licença e o autor pode relicenciar ou licenciar em paralelo (`CONTRIBUTING.md`).
- Documentação mais fácil de ler: README reescrito com início em 60 segundos, índice, tabela dos agentes, diagramas Mermaid (fluxo e sequência de um evento), mockups em texto, integração por agente em seções recolhíveis e exemplos executados (`Scripts/dev.sh simulate`, `curl` por rota com os códigos de erro do servidor, exportar e importar preferências, ação de toque por agente, prioridade da barra) e perguntas frequentes; novo `Documentation/README.md` com o índice e a ordem de leitura por perfil.
- `ARCHITECTURE.md` ganhou diagramas Mermaid (camadas portáveis e de plataforma, ciclo de vida da sessão e seleção de faixas); `REFERENCE.md`, as rotas HTTP e, por agente, tabela de eventos, payload de exemplo e a entrada de hook que o app grava; `TOUCHBAR.md`, o checklist com caixas de seleção; `CONTRIBUTING.md`, o passo a passo para adicionar um agente com trechos reais.
- Tudo o que os scripts de usuário faziam agora está no app: **Desinstalar Stark Bar…** (menu da barra e Preferências > Avançado, com confirmação em português que lista o que será removido, opção **Manter minhas preferências**, despedida com **Mostrar no Finder** e encerramento) executado por `UninstallService`/`UninstallPresenter` testáveis com `HOME`, `UserDefaults` e item de login injetados; hooks dos cinco agentes (inclui o `notify` do Codex), item de login, preferências e logs; falha na remoção de hooks interrompe tudo e mantém o app aberto. `--uninstall-hooks` do binário também remove o `notify` do Codex e `STARKBAR_HOME` redireciona `--preview-hooks`, `--install-hooks` e `--uninstall-hooks` para uma pasta de teste.
- `Scripts/dev.sh <build|run|package|simulate|renders|capture|check|icon>`: único script do projeto. `package` gera `build/StarkBar-<versão>.zip` e `.dmg` (app e atalho para Aplicativos) com `.sha256`. O app passa a ser montado em `build/StarkBar.app`.
- Integrações de Codex CLI (`~/.codex/hooks.json`), Gemini CLI (`~/.gemini/settings.json`) e Copilot CLI (`~/.copilot/hooks/starkbar.json`) por command hooks, com pré-visualização, backup, instalação e remoção que preservam hooks de terceiros. Nenhuma foi exercitada contra a CLI real: os adaptadores são validados com fixtures de payload.
- Encaminhador genérico `starkbar-forward-event.sh <agente> [--notify <json>]` (lista fechada de agentes, sempre sai com 0, `{}` no stdout para Gemini, Codex e Copilot), que também envia o `cwd` como caminho absoluto sanitizado (encaminhador versão 2; cópias da versão 1 contam como desatualizadas).
- Modos de integração por agente (`cliHooks`, `alternativeCommand`, `ideExtension` como ponto de extensão e `manual`). O Codex ganha o modo `notify` (`~/.codex/config.toml`, marcador `# starkbar:notify`, nunca sobrescreve um `notify` de terceiros).
- Confiança dos hooks do Codex: o app avisa para aprovar em `/hooks` e nunca usa `--dangerously-bypass-hook-trust`.
- Ação ao tocar por agente (focar app, abrir a pasta da sessão, Preferências, Diagnóstico, copiar resumo, silenciar, pausar, abrir endereço e rodar atalho do app Atalhos), com app de foco por agente e painel Toque renovado.
- Efeitos multiagente na barra: agente ativo, alertas de espera (âmbar) e erro (vermelho), pulso de transição, selo de contagem e arcos de energia, com intensidade de 0 a 100% e suporte a Reduzir Movimento.
- Fallback sem Touch Bar: HUD flutuante (posição, tamanho e ⌥⌘H) e item na barra de menus, escolhidos por **Onde mostrar** (Automático, Touch Bar, HUD ou Barra de menus) e explicados no Diagnóstico.
- Preferências no schema 5: `BarPreferences` (modo, limite, critério, fixados, ociosos, intensidade), `PresentationPreferences` (superfície, posição e tamanho do HUD) e campos por agente (modo de integração, ação, mudo, pausa), com migração dos schemas anteriores.
- Fronteira portável: o núcleo importa só `Foundation` (`PortableCoreImportsTests`) e `PlatformServices` descreve os contratos de plataforma. Linux e Windows não estão implementados.
- `Scripts/dev.sh simulate` aceita `claude|cursor|codex|gemini|copilot` (e os nomes dos personagens).
- Checklist de validação na Touch Bar física em `Documentation/TOUCHBAR.md`.
- Política de código sem comentários verificada por `Scripts/dev.sh check` (lista explícita de exceções, saída `arquivo:linha`, sem falso positivo para `//` em strings e URLs), `NoCommentsPolicyTests` hermético e regra `no_comments` (erro) no `.swiftlint.yml`.
- Catálogo de agentes (`AgentCatalog`, `AgentAdapter`) com cinco agentes reais: Claude Code (JARVIS), Cursor (ULTRON), Codex CLI (FRIDAY), Gemini CLI (EDITH) e GitHub Copilot CLI (Vision), cada um com paleta, holograma, rota `/v1/hooks/<agente>`, instalador e testes próprios.
- Touch Bar com até cinco hologramas: `BarSlotLayout` encolhe lado e espaço para caber no orçamento de 150 pt (cinco agentes ficam em slots de 26,5 pt) e `LaneSelector` escolhe quem aparece por urgência, ordem fixa ou mais recente, com agentes fixados e ociosos esmaecidos ou ocultos.
- Empacotamento: zip (`ditto`) e `.dmg` com atalho para Aplicativos, cada um com checksum SHA-256 em `.sha256`. O pacote não é notarizado; a instrução do Gatekeeper está no README e em `RELEASING.md`.
- Guia de início na primeira abertura (reabrível em **Guia de início…**): checklist de três passos com estado ao vivo (Touch Bar, hooks por agente com **Instalar…**, demonstração e abrir ao iniciar sessão). Nada é instalado sem confirmação. Preferência `hasCompletedOnboarding` (schema 3; quem já tinha configurações não vê o guia sozinho) e opção `--show-onboarding`.
- Sinais no menu e no ícone: ponto laranja e **Instalar hooks…** quando os hooks faltam ou estão desatualizados; ponto vermelho, a causa e **Mudar porta…** quando o servidor local não sobe.
- README reescrito para quem só quer usar: tabela dos estados, instalação por arrastar o app, primeiros passos, solução de problemas, privacidade e desinstalação.
- Janela de Preferências renovada: barra lateral e seis painéis (Assistentes, Aparência, Comportamento, Toque, Hooks, Avançado), prévia ao vivo com os hologramas reais, restaurar por seção, exportar e importar configurações, nível de log persistido e instalação de hooks por agente com versão do encaminhador.
- Diagnóstico redesenhado como painel de controle: faixa de estado geral em uma frase com a prévia ao vivo dos hologramas, cartões Touch Bar, Servidor, Hooks (por agente, com selo "desatualizado"), Ambiente e Sessões com selos e, em problema, causa provável e ação sugerida, simulador de estados, feed dos últimos 50 eventos (só metadados, com filtro por agente) e ações Copiar relatório, Salvar relatório (`.txt`), Mostrar na Touch Bar, Pré-visualizar e Reinstalar hooks e Atualizar. O relatório exportável não leva caminhos pessoais nem IDs completos de sessão.
- Preferências aplicadas ao vivo na Touch Bar: brilho e tamanho dos hologramas, cor de destaque por agente (só pensando e trabalhando, com contraste mínimo garantido), ordem e nomes dos agentes (menu, status, diagnóstico e acessibilidade), avisos por agente (glitch de falha, escalonamento de urgência, satélites de subagentes), "mostrar agentes ociosos" (em repouso, sem animação contínua), intervalo e chave da recuperação da barra e ação ao tocar no holograma (focar ou abrir um app, via `AppFocusService`). Com os valores padrão o visual é idêntico ao anterior.
- Hook `Interrupt` do Claude Code (2.1.335 ou superior): Esc leva o JARVIS a idle sem acusar erro.
- Reduzir Movimento do sistema observado em tempo real; presença, deslize, satélites, marca e glitch viram fade de opacidade ou ficam parados.
- Pausa das animações com janela oculta ou oclusa, telas dormindo e sistema dormindo.
- Menu principal mínimo (App, Editar, Janela) com ⌘C, ⌘V, ⌘A e ⌘W.
- Estado do servidor (`stopped`, `starting`, `running`, `failed`) no diagnóstico, com nova tentativa se a porta falhar.
- Documentação: `Documentation/REFERENCE.md`, `RELEASING.md`, `archive/`; arquivos `CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md`; configurações `.swiftformat` e `.swiftlint.yml`.
- `Info.plist`: `LSMultipleInstancesProhibited`, `CFBundleLocalizations` pt-BR e copyright genérico; o script de build lê versão e build do `Info.plist` com `PlistBuddy`, com `STARKBAR_VERSION` e `STARKBAR_BUILD` para sobrescrever.
- Testes herméticos com `TestSupport/`, relógio injetado, portas efêmeras e HOME temporário (nenhum teste toca `~/.claude`, `~/.cursor`, `~/.codex`, `~/.gemini` ou `~/.copilot`).

### Alterado

- `Info.plist`: `NSHumanReadableCopyright` passa a "Copyright © 2026 Julio Monteiro. PolyForm Noncommercial 1.0.0". Menções a "licença a definir" e a open source saíram do README, `ROADMAP.md`, `RELEASING.md` e `CONTRIBUTING.md`.
- Servidor local endurecido: valida `Origin`, `Host`, `X-StarkBar-Hook`, `Content-Type`, `Content-Length` e tamanho do cabeçalho; tem limite de conexões e timeout de conexão ociosa.
- `Interrupt` e `PostToolUseFailure` com `is_interrupt` passam a ser cancelamento (idle), não erro. `afterAgentThought` do Cursor deixa de apagar `waiting` e subagentes.
- Eventos tardios não ressuscitam sessões encerradas; há poda de sessões inativas, limite de 64 sessões e expiração de `waiting` órfão, e a expiração agora atualiza a Touch Bar.
- Instalação de hooks: JSON inválido ou tipo inesperado aborta sem sobrescrever; symlinks são resolvidos; backups únicos com permissão 0600; nada é gravado se nada mudou; "instalado" confere o script e todos os eventos.
- Encaminhador reescrito e generalizado: sempre responde com sucesso, valida porta e agente, envia o corpo por stdin e leva a porta customizada no comando.
- Preferências: todas as abas são recarregadas após salvar ou restaurar padrões; confirmação para restaurar e para trocar a porta.
- Estrutura: `AppDelegate`, `AssistantCoordinator` e `HologramView` divididos em peças menores; textos em `Strings`; `DelayedTask` no lugar de `DispatchWorkItem` e `asyncAfter`.
- Desempenho da Touch Bar: brilho por `shadowPath`, caminhos desenhados uma vez numa grade de 30 pt, morph do ULTRON só em thinking e working.
- Scripts em zsh com `--help`, validação de argumentos e guarda no `rm -rf`; `Package.swift` enxuto, com testes em `Tests/StarkBarTests`.
- Documentação revisada: contagem de eventos instalados (13 do Claude Code e 10 do Cursor), `Interrupt`, ambiente de referência genérico; README curto e relatórios das primeiras fases movidos para `Documentation/archive/`.

### Corrigido

- A Touch Bar do Stark Bar não fecha mais controles do sistema (brilho, volume e outros do Control Strip): a reapresentação periódica só acontece quando a barra realmente saiu da tela (`NSTouchBar.isVisible` falso) e depois de `recoverySeconds` contados desse momento. Antes, ela reapresentava a barra a cada 3 s mesmo visível e interrompia o controle aberto.
- Guia de início com cinco agentes (cerca de 906 pt) não cabia em telas de 800 pt: o conteúdo agora fica numa área com rolagem e a janela tem altura limitada à área visível da tela. A janela passou de 580 para 700 pt de largura: com cinco agentes, os nomes e botões das linhas apareciam truncados ("C…", "Rei…").
- Diagnóstico: o selo de Hooks do Codex em modo `notify` mostra "Instalado" em vez de contar eventos de hooks que não existem nesse modo.
- A sondagem de Touch Bar (`TouchBarCapability.liveProbe`) guarda o resultado por 30 s em vez de rodar `ioreg` e `pgrep` na thread principal a cada consulta.
- Servidor local: o prazo de 2 s passa a valer para a requisição inteira (antes era reiniciado a cada byte recebido, o que permitia segurar conexões enviando um byte por vez); a persistência do HUD usa `DelayedTask` como o resto do app.
- Os testes que usam `UserDefaults` gravam a suíte descartável em uma pasta temporária e não deixam mais arquivos `starkbar.tests.*.plist` em `~/Library/Preferences`.
- Testes: as suítes de `UserDefaults` temporárias deixavam um `.plist` vazio em `~/Library/Preferences` por teste; o descarte agora apaga o arquivo (`HermeticityTests`).
- `LocalHTTPServerRobustnessTests` intermitente: o teste agora espera o fechamento assíncrono da porta após `stop()` (sem tempo fixo) e o ocupante de porta dos testes usa uma faixa fora das portas efêmeras.
- Falha do app com `Content-Length` negativo ou inválido (agora 400 ou 413).
- Instalação que sobrescrevia JSON inválido do usuário.
- Desinstalação que podia apagar hooks de terceiros no mesmo grupo.
- Porta customizada que quebrava o Cursor.
- Código de saída dos comandos de hooks (agora diferente de zero em erro).
- Timers que paravam com menu ou alerta aberto (agora em modo `.common`).
- Vazamento de referências fortes das views de status; preferências desatualizadas após restaurar padrões.
- Diagnóstico que reatribuía o texto a cada 2 s, perdendo seleção e rolagem.

### Removido

- Código sem uso (textos de `Strings`, tokens de estilo e acessores que nenhuma tela nem teste referenciava); `Strings.swift` foi dividido em `Strings+Hooks.swift` e `Strings+Advanced.swift`.
- Os onze scripts de instalação, desinstalação, diagnóstico, pré-visualização de hooks, execução, build, empacotamento, simulação, capturas e verificação de comentários, e a biblioteca de funções compartilhada: o app faz a instalação de hooks, o item de login, o diagnóstico e a desinstalação, e o restante virou subcomando de `Scripts/dev.sh`.

- Todos os comentários do código (`//`, `///`, `/* */`, `MARK`) em `Sources/`, `Tests/`, `Scripts/` e `Resources/`: o porquê que importava foi para `Documentation/ARCHITECTURE.md` (seção "Contexto que o código não carrega") e as pendências, para `Documentation/ROADMAP.md`. Só restam `// swift-tools-version:`, os shebangs e a linha `# starkbar-forwarder-version:` do encaminhador.
- Código morto e API só de teste na superfície de produção; produto de biblioteca `StarkBarCore` sem consumidor externo.

## [0.3.0] - 2026-12-20

Versão local, ainda não publicada.

### Adicionado

- JARVIS (Claude Code) e ULTRON (Cursor) como hologramas por agente na Touch Bar, com estados thinking, working, waiting, completed e error, entrada e saída com fade e Control Strip preservado.
- Sinais por movimento: glitch em falha de ferramenta, urgência crescente na espera e satélites de subagentes.
- Janela de Preferências em quatro abas (Assistentes, Comportamento, Hooks, Avançado), abrir no login por `SMAppService`, assistente de hooks com pré-visualização e backup.
- Item de menu **Mostrar na Touch Bar** e reapresentação periódica enquanto houver agente visível.
- Diagnóstico de compatibilidade, scripts de build, hooks, simulação e captura.
- Migração das entradas de hooks da versão anterior (JarvisClaude).

### Alterado

- Projeto renomeado de JarvisClaude para Stark Bar.
