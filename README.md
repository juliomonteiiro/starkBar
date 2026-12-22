# Stark Bar

App de barra de menus para macOS que mostra o estado dos seus agentes de código (Claude Code, Cursor, Codex CLI, Gemini CLI e Copilot CLI) como pequenos hologramas na Touch Bar, num HUD flutuante ou na barra de menus.
Só forma e movimento, sem texto: de relance você vê se cada agente está pensando, trabalhando, esperando por você, terminou ou deu erro.

[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-blue)](#em-60-segundos)
[![Swift 6](https://img.shields.io/badge/Swift-6-orange)](#desenvolvimento)
[![Licença PolyForm NC 1.0.0](https://img.shields.io/badge/licen%C3%A7a-PolyForm%20NC%201.0.0-lightgrey)](#licença)
[![Testes](https://img.shields.io/badge/testes-1314%20automatizados-informational)](CONTRIBUTING.md#compilar-e-testar)

> **Aviso.** Projeto independente, sem afiliação, patrocínio ou aprovação da Marvel, da Anthropic, da Cursor (Anysphere), da OpenAI, do Google, do GitHub ou da Microsoft. JARVIS, ULTRON, FRIDAY, EDITH e Vision são personagens da Marvel; os agentes são produtos dos respectivos donos. Versão **0.3.0**, experimental, só macOS (não há versão para Linux nem Windows).

## Em 60 segundos

1. **Instale:** baixe `StarkBar-<versão>.dmg` em [Releases](https://github.com/juliomonteiiro/starkBar/releases), abra e arraste **StarkBar.app** para **Aplicativos**. Ainda não há release publicada: até lá, `Scripts/dev.sh run` compila e abre o app ([Desenvolvimento](#desenvolvimento)). Requisitos: macOS 13+; a Touch Bar é opcional.
2. **Abra:** o app não é notarizado; na primeira vez, clique com o botão direito > **Abrir** > **Abrir** ([detalhes](#perguntas-frequentes-e-solução-de-problemas)). Ele vive na barra de menus, sem ícone no Dock.
3. **Siga o guia de início**, que abre sozinho: clique em **Instalar…** em cada agente que você usa, confira o que será alterado e confirme (há backup antes).
4. **Reinicie as sessões abertas** dos agentes. No Codex CLI, rode também `/hooks` e confie nos hooks do Stark Bar.
5. **Teste:** menu do ícone > **Demonstrar assistentes** toca todos os estados.

## Índice

- [Os cinco agentes](#os-cinco-agentes)
- [Como funciona](#como-funciona)
- [Como a barra se parece](#como-a-barra-se-parece)
- [Estatísticas do sistema](#estatísticas-do-sistema)
- [Escolha como integrar](#escolha-como-integrar)
- [Exemplos](#exemplos): [simular](#1-simular-um-evento), [curl](#2-enviar-eventos-com-curl), [preferências](#3-exportar-e-importar-preferências), [toque](#4-ação-de-toque-por-agente), [prioridade](#5-prioridade-da-barra)
- [Mac sem Touch Bar](#mac-sem-touch-bar)
- [Perguntas frequentes e solução de problemas](#perguntas-frequentes-e-solução-de-problemas)
- [Encontrou um problema?](#encontrou-um-problema)
- [Privacidade e segurança](#privacidade-e-segurança)
- [Desenvolvimento](#desenvolvimento) e [Contribuição](#contribuição)
- [Documentação](Documentation/README.md) · [Licença](#licença)

## Os cinco agentes

| Agente | Produto | Holograma | Integração | Eventos | Validação |
| --- | --- | --- | --- | --- | --- |
| **JARVIS** (dourado; espera em azul gelo) | Claude Code | esfera de anéis inclinados | HTTP hooks em `~/.claude/settings.json` | 13 | hardware de referência |
| **ULTRON** (ciano; espera em lilás) | Cursor | membranas líquidas, teia e poeira | command hooks em `~/.cursor/hooks.json` | 10 | hardware de referência |
| **FRIDAY** (grafite; espera em rosa) | Codex CLI | prisma hexagonal | command hooks em `~/.codex/hooks.json` ou `notify` em `~/.codex/config.toml` (só fim de turno) | 10 | só fixtures |
| **EDITH** (violeta; espera em âmbar) | Gemini CLI | estrela de quatro pontas e órbitas | command hooks em `~/.gemini/settings.json` | 7 | só fixtures |
| **Vision** (verde-azulado; espera em amarelo) | Copilot CLI | anéis, satélites e a pedra da mente | command hooks em `~/.copilot/hooks/starkbar.json` | 11 | só fixtures |

**Codex, Gemini e Copilot foram validados apenas com fixtures** baseadas na documentação oficial, não com as CLIs reais (nenhuma está instalada no ambiente de referência, um MacBook Pro Intel com Touch Bar, macOS 26). Também não foram validados em hardware: os hologramas de FRIDAY, EDITH e Vision, cinco agentes juntos na Touch Bar, os efeitos multiagente, o toque por agente na barra global e o HUD em Mac sem Touch Bar. A lista de conferência está em [TOUCHBAR.md](Documentation/TOUCHBAR.md#checklist-para-a-touch-bar-física).

## Como funciona

```mermaid
flowchart LR
  AG["Agente (Claude Code, Cursor, Codex, Gemini, Copilot)"] --> HK["Hook oficial"]
  HK -->|"Claude Code: HTTP"| SRV
  HK -->|"demais: command hook"| FW["Encaminhador (script local)"]
  FW --> SRV["Servidor local 127.0.0.1:53777"]
  SRV --> ST["Estado por sessão"]
  ST --> HOLO["Hologramas na Touch Bar"]
  ST --> HUD["HUD flutuante"]
  ST --> MENU["Barra de menus"]
```

O que acontece quando o Codex vai usar uma ferramenta:

```mermaid
sequenceDiagram
  participant V as Você
  participant C as Codex CLI
  participant F as Encaminhador
  participant S as Servidor local
  participant E as Estado
  participant B as Barra
  V->>C: pede uma tarefa
  C->>F: hook PreToolUse (JSON no stdin)
  F->>F: descarta prompt e comando, guarda só metadados
  F->>S: POST /v1/hooks/codex com X-StarkBar-Hook
  S->>S: valida Origin, Host, cabeçalhos e JSON
  S->>E: evento toolStarted
  E->>B: estado trabalhando
  B-->>V: anéis rápidos e onda a cada ferramenta
  S-->>F: 200
  F-->>C: {} e saída 0
```

## Como a barra se parece

A Touch Bar mostra os hologramas, sem texto (a legenda abaixo não aparece na barra); as [estatísticas do sistema](#estatísticas-do-sistema) são um item à parte, ao lado deles. Com os cinco ativos, cada um ocupa um slot de 26,5 pt:

```text
┌─ Touch Bar ─────────────────────────────────────────────┬─ Control Strip ─┐
│  ◎        ◉        ((◎))      ✗◎        ✓◎              │  (preservado)   │
│  JARVIS   ULTRON   FRIDAY     EDITH     Vision          │                 │
│  pensa    trabalha espera     erro      concluído       │                 │
└─────────────────────────────────────────────────────────┴─────────────────┘
```

| O que você vê | Significa |
| --- | --- |
| Anéis girando devagar, núcleo "respirando" | **Pensando** |
| Anéis rápidos e uma onda curta a cada ferramenta | **Trabalhando** |
| Anéis parados, ondas saindo do núcleo, na cor de espera do agente | **Esperando você** (permissão ou pergunta) |
| Ondas mais rápidas e halo mais forte a partir de 15 s e de 45 s | **Urgência da espera** |
| Anel que se fecha, brilho e check verde (some em ~4 s) | **Concluído** |
| Anéis tremendo, núcleo piscando e X vermelho (some em ~5 s) | **Erro** do turno |
| Tremor curto com clarão vermelho ou âmbar | **Falha de ferramenta** (o turno continua) |
| Pontos orbitando, um por subagente (até 4) | **Subagentes** |
| Nenhum holograma; a Touch Bar normal | **Inativo** |

Com *Reduzir Movimento* ligado no macOS, os efeitos viram fades e as cores continuam dizendo o estado. Detalhes em [TOUCHBAR.md](Documentation/TOUCHBAR.md).

## Estatísticas do sistema

Ao lado dos hologramas, a Touch Bar ganha um segundo item (`com.starkbar.app.stats`, até 800 pt) com leituras reais do seu Mac, na ordem que você escolher. Aqui o texto aparece (porcentagens e valores); os hologramas continuam só com forma e movimento.

| Métrica | O que mostra | Fonte | Padrão |
| --- | --- | --- | --- |
| CPU | uso total (suavizado em 3 amostras) | `host_processor_info` | ligada |
| RAM | memória em uso | `host_statistics64` | ligada |
| GPU | uso do acelerador (suavizado em 3 amostras) | IORegistry (`IOAccelerator`) | ligada |
| Armazenamento | volume de inicialização usado | atributos do volume | ligada |
| Temperatura | CPU, ou GPU se a CPU não responder | SMC (`AppleSMC`), só em Macs Intel | ligada |
| Rede | download e upload por segundo | `getifaddrs` | desligada |
| Bateria | carga e se está carregando | IOKit (`IOPowerSources`) | desligada |
| Ventoinha | RPM da mais rápida | SMC (`AppleSMC`), só em Macs Intel | desligada |

```text
Anéis (padrão)
┌ item de estatísticas ─────────────────────────────────────────────┐
│ (CPU 9%)  (RAM 61%)  (GPU 2%)  (DISCO 31%)  TEMP 74°C            │
└───────────────────────────────────────────────────────────────────┘
Barras segmentadas
┌ item de estatísticas ─────────────────────────────────────────────┐
│ CPU ▮▯▯▯▯▯▯▯▯▯ 9%   RAM ▮▮▮▮▮▮▯▯▯▯ 61%   GPU ▮▯▯▯▯▯▯▯▯▯ 2%  ...  │
└───────────────────────────────────────────────────────────────────┘
```

- **Estilo:** **anéis luminosos** (porcentagem no centro) ou **barras segmentadas**. A leitura fica âmbar a partir do limite de *atenção* e vermelha a partir do *crítico*; os limites de CPU, RAM, GPU, armazenamento e temperatura são ajustáveis.
- **Onde aparece:** na Touch Bar (item próprio ao lado dos agentes), numa faixa de 260 pt abaixo dos hologramas no HUD flutuante e num submenu **Estatísticas** do menu da barra de menus (atualizado enquanto o menu está aberto). Preferências > **Estatísticas** tem prévia ao vivo, ordem, estilo, intervalo, unidade (°C ou °F), rótulos, modo compacto e limites.
- **Cabe sempre:** se faltar largura, o modo compacto tira os rótulos, depois reduz os medidores e só por último esconde as métricas do fim da lista. Sem nenhuma métrica com leitura, o item some sem deixar espaço.
- **Nada é inventado:** uma métrica sem sensor é omitida, nunca mostrada com valor falso, e o **Diagnóstico** explica o motivo. Em Macs com Apple Silicon, **temperatura e ventoinha ficam indisponíveis** (os sensores HID privados ainda não foram implementados; veja o [ROADMAP](Documentation/ROADMAP.md)).
- **Custo baixo:** a coleta só roda com as estatísticas ligadas, ao menos uma métrica ligada e ao menos uma superfície visível; o intervalo padrão é 2 s (1, 2 ou 5 s) e a leitura acontece fora da thread principal. Tudo local: sem rede, sem permissões extras e sem enviar nada ([SECURITY.md](SECURITY.md)).

Exemplo de configuração (bloco `stats` das preferências, mesmo formato do **Exportar…** e do **Importar…**): barras, atualização a cada 5 s, temperatura em °F, sem rótulos e rede ligada. Métricas que você não listar entram no fim com o estado padrão (aqui: GPU e armazenamento ligados; bateria e ventoinha desligadas).

```json
{
  "schemaVersion": 6,
  "exportedBy": "Stark Bar",
  "exportedAt": "2026-12-21T10:00:00Z",
  "preferences": {
    "schemaVersion": 6,
    "stats": {
      "isEnabled": true,
      "metrics": [
        { "metric": "cpu", "isOn": true },
        { "metric": "temperature", "isOn": true },
        { "metric": "memory", "isOn": true },
        { "metric": "network", "isOn": true }
      ],
      "style": "barras",
      "refreshSeconds": 5,
      "temperatureUnit": "fahrenheit",
      "showsLabels": false,
      "compactAutomatically": true,
      "thresholds": {
        "cpu": { "attention": 60, "critical": 85 },
        "temperature": { "attention": 70, "critical": 90 }
      }
    }
  }
}
```

Os campos e faixas estão em [REFERENCE.md](Documentation/REFERENCE.md#estatísticas-do-sistema); o fluxo interno, em [ARCHITECTURE.md](Documentation/ARCHITECTURE.md#estatísticas-do-sistema).

## Escolha como integrar

Cada agente tem seu modo em Preferências > Assistentes: **Hooks da CLI** (padrão), **Comando alternativo** (só o Codex, via `notify`), **Extensão de IDE** (ponto de extensão, ainda sem instalador) ou **Manual** (remove o que o app instalou). Nada é instalado sem a sua confirmação, hooks de terceiros são preservados e cada arquivo editado ganha backup antes.

<details>
<summary><strong>Claude Code (JARVIS)</strong>: HTTP hooks</summary>

- **Grava em** `~/.claude/settings.json`. **Modos:** hooks da CLI e manual. **Instala** 13 HTTP hooks para `http://127.0.0.1:<porta>/v1/hooks/claude` (`timeout` 2, cabeçalho `X-StarkBar-Hook: starkbar`).
- **Aviso:** o `Interrupt` (Esc) exige o Claude Code 2.1.335 ou superior; quem instalou antes precisa reinstalar.
- **Remover:** Preferências > Hooks > **Remover…** (ou modo Manual). Só as entradas do Stark Bar saem.
</details>

<details>
<summary><strong>Cursor (ULTRON)</strong>: command hooks</summary>

- **Grava em** `~/.cursor/hooks.json` e copia o encaminhador para `~/.cursor/hooks/`. **Modos:** hooks da CLI e manual. **Instala** 10 command hooks (`./hooks/starkbar-forward-event.sh cursor`).
- **Aviso:** não há evento de permissão, e o `subagentStop` não traz identificador. **Remover:** Preferências > Hooks > **Remover…** (o script também é apagado).
</details>

<details>
<summary><strong>Codex CLI (FRIDAY)</strong>: hooks ou <code>notify</code></summary>

- **Grava em** `~/.codex/hooks.json` (10 command hooks) e `~/.codex/hooks/`; no modo alternativo, na chave `notify` de `~/.codex/config.toml` (só avisa o fim de cada turno). **Modos:** hooks da CLI, comando alternativo e manual.
- **Aviso `/hooks`:** o Codex só executa hooks aprovados. Abra o Codex, rode `/hooks` e confie nos hooks do Stark Bar; ele pede nova aprovação a cada mudança (por exemplo, a porta). O Stark Bar nunca usa `--dangerously-bypass-hook-trust`.
- **Aviso `notify`:** um `notify` de terceiros nunca é sobrescrito; o app avisa e não grava nada. **Remover:** Preferências > Hooks > **Remover…** ou trocar o modo.
</details>

<details>
<summary><strong>Gemini CLI (EDITH)</strong>: command hooks</summary>

- **Grava em** `~/.gemini/settings.json` e `~/.gemini/hooks/`. **Modos:** hooks da CLI e manual. **Instala** 7 command hooks (`timeout` 2000 ms) que imprimem só `{}` no stdout, como o Gemini exige.
- **Aviso:** um `settings.json` com comentários não é JSON estrito e a instalação aborta sem alterá-lo. **Remover:** Preferências > Hooks > **Remover…**.
</details>

<details>
<summary><strong>Copilot CLI (Vision)</strong>: command hooks</summary>

- **Grava em** `~/.copilot/hooks/starkbar.json` (arquivo próprio) e `~/.copilot/hooks/`. **Modos:** hooks da CLI e manual. **Instala** 11 command hooks (`timeoutSec` 5).
- **Aviso:** nunca toca em `.github/hooks`, no `settings.json` do Copilot nem em arquivos de outros hooks. **Remover:** Preferências > Hooks > **Remover…**.
</details>

Comandos exatos gravados, eventos e payloads de cada agente: [REFERENCE.md](Documentation/REFERENCE.md#hooks-instalados-por-agente).

## Exemplos

Todos os comandos abaixo foram executados contra uma instância de teste do servidor, numa porta à parte (`STARKBAR_PORT`). Troque a porta (`53777` é a padrão) conforme o seu caso.

### 1. Simular um evento

```bash
Scripts/dev.sh simulate codex PermissionRequest
```

Saída esperada: uma linha em branco e código de saída 0 (o servidor responde `200` sem corpo). O holograma da FRIDAY passa a **esperando**. Se o app não estiver rodando, o `curl` falha com `Failed to connect ... port 53777` e sai com 7; fonte inválida sai com 2.

| Agente | Pensando | Trabalhando | Esperando | Concluído | Erro |
| --- | --- | --- | --- | --- | --- |
| `claude` | `UserPromptSubmit` | `PreToolUse` | `PermissionRequest` | `Stop` | `StopFailure` |
| `cursor` | `beforeSubmitPrompt` | `preToolUse` | (sem evento) | `stop` | `stop` com `status` `error` (via curl) |
| `codex` | `UserPromptSubmit` | `PreToolUse` | `PermissionRequest` | `Stop` | (sem evento) |
| `gemini` | `BeforeAgent` | `BeforeTool` | `Notification` com `ToolPermission` (via curl) | `AfterAgent` | (sem evento) |
| `copilot` | `UserPromptSubmit` | `PreToolUse` | `Notification` com `permission_prompt` (via curl) | `Stop` | `ErrorOccurred` |

Formato completo: `Scripts/dev.sh simulate [FONTE] [EVENTO] [SESSAO] [SUBAGENTE] [TIPO_DE_FALHA]`, por exemplo `Scripts/dev.sh simulate claude SubagentStart minha-sessao agent-1`.

### 2. Enviar eventos com curl

O servidor só aceita `POST` com `Content-Type: application/json`, o cabeçalho `X-StarkBar-Hook: starkbar`, **sem** `Origin` e com `Host` igual a `127.0.0.1:<porta>` ou `localhost:<porta>`:

```bash
hook() {
  curl -s -w "HTTP %{http_code}\n" -X POST "http://127.0.0.1:${STARKBAR_PORT:-53777}/v1/hooks/$1" \
    -H "Content-Type: application/json" -H "X-StarkBar-Hook: starkbar" -d "$2"
}
hook claude  '{"hook_event_name":"PermissionRequest","session_id":"demo-claude","tool_name":"Bash"}'
hook cursor  '{"hook_event_name":"preToolUse","session_id":"demo-cursor","tool_name":"Shell"}'
hook codex   '{"hook_event_name":"PostToolUse","session_id":"demo-codex","tool_name":"Bash","cwd":"/Users/voce/projeto"}'
hook gemini  '{"hook_event_name":"Notification","session_id":"demo-gemini","notification_type":"ToolPermission"}'
hook copilot '{"hook_event_name":"Notification","session_id":"demo-copilot","notification_type":"permission_prompt"}'
```

Cada linha imprime `HTTP 200` (corpo vazio). Códigos de erro (o corpo é sempre `{"ok":false}`). O servidor primeiro lê a requisição e depois valida, na ordem da tabela:

| Situação | Código |
| --- | --- |
| Cabeçalhos acima de 8 KB / sem `Content-Length` / corpo acima de 2 MB | 431 / 411 / 413 |
| Conexão que não completa em 2 s / mais de 32 conexões ao mesmo tempo | 408 / 503 |
| Método errado (por exemplo `GET` numa rota de hook) | 405 |
| Rota desconhecida (`/v1/hooks/aider`) | 404 |
| Qualquer cabeçalho `Origin` (bloqueia páginas web) | 403 |
| `Host` diferente de `127.0.0.1:<porta>` ou `localhost:<porta>` | 403 |
| Sem `X-StarkBar-Hook: starkbar` | 403 |
| `Content-Type` diferente de `application/json` (o `curl -d` puro manda `application/x-www-form-urlencoded`) | 415 |
| Corpo vazio, JSON inválido ou que não é um objeto | 400 |

Atenção: `200` não garante que a barra mudou. Um `hook_event_name` fora da lista do agente ou um payload sem `session_id` é aceito e descartado (só aparece no log). `GET /health` responde `{"ok":true,"service":"starkbar"}` e também rejeita `Origin`.

### 3. Exportar e importar preferências

Preferências > Avançado > **Exportar…** grava um JSON legível (schema 6, sem caminhos nem dados pessoais); **Importar…** valida, limita os valores e pede confirmação (inclusive se a porta mudar). Um arquivo mínimo, aceito pelo importador, que limita a barra a 3 agentes, fixa o JARVIS, configura o toque e usa o HUD:

```json
{
  "schemaVersion": 6,
  "exportedBy": "Stark Bar",
  "exportedAt": "2026-12-21T10:00:00Z",
  "preferences": {
    "schemaVersion": 6,
    "bar": { "mode": "limitar", "limit": 3, "criterion": "urgencia", "pinned": ["jarvis"] },
    "agents": {
      "ultron": { "tapAction": "openURL", "tapURL": "https://cursor.com" },
      "friday": { "tapAction": "focusApp", "focusBundleIdentifier": "com.apple.Terminal" }
    },
    "presentation": { "surface": "hudFlutuante", "hudPosition": "topRight", "hudSize": "small" }
  }
}
```

O que faltar volta ao padrão; valores fora da faixa são corrigidos; arquivo acima de 256 KB, de outra origem ou de um schema mais novo é recusado.

### 4. Ação de toque por agente

Tocar num holograma (Touch Bar) ou clicar nele (HUD e barra de menus) executa a ação do agente (Preferências > Toque). O padrão é não fazer nada.

| Ação (`tapAction`) | O que faz |
| --- | --- |
| Não fazer nada (`none`) | padrão |
| Focar o app do agente (`focusApp`) | ativa o app escolhido (Cursor para o ULTRON, Terminal para os demais); abre se estiver fechado |
| Abrir a pasta da sessão (`openProject`) | abre a pasta (`cwd`) da sessão mais recente no app escolhido |
| Abrir as Preferências do agente (`openPreferences`) | painel Assistentes |
| Abrir o Diagnóstico (`openDiagnostics`) | janela de diagnóstico |
| Copiar resumo (`copyStatus`) | copia uma linha com o estado do agente |
| Silenciar ou reativar avisos (`toggleMute`) | alterna os alertas do agente |
| Pausar ou retomar (`togglePause`) | pausado, os eventos do agente são ignorados |
| Abrir um endereço (`openURL`) | URL `http` ou `https` |
| Rodar um atalho (`runShortcut`) | `/usr/bin/shortcuts run <nome>`, sem shell |

Exemplo: JARVIS abre a pasta da sessão no Terminal, ULTRON abre `https://cursor.com`, FRIDAY roda o atalho "Resumo do Codex" e EDITH silencia os avisos. Escolha na aba Toque ou importe um JSON com a mesma estrutura `agents` do exemplo anterior (`"tapAction": "openProject"`, `"runShortcut"` com `"shortcutName"`, `"toggleMute"`).

### 5. Prioridade da barra

Preferências > Comportamento > **Barra e prioridade**. Cenário: JARVIS pensando, ULTRON trabalhando, FRIDAY esperando, EDITH com erro e Vision pensando.

| Configuração | O que aparece (ordem da barra) |
| --- | --- |
| **Todos** (padrão) | JARVIS, ULTRON, FRIDAY, EDITH, Vision |
| **Limitar** a 3, por **urgência** (espera, erro, trabalho, recente) | ULTRON, FRIDAY, EDITH |
| **Limitar** a 3, por urgência, com JARVIS **fixado** (o fixado conta no limite) | JARVIS, FRIDAY, EDITH |
| **Limitar** a 3, por **ordem fixa** | JARVIS, ULTRON, FRIDAY |

Em **Todos** o limite e a fixação não têm efeito. Quem não tem atividade aparece esmaecido ou oculto (opção **ociosos**), e a intensidade dos efeitos vai de 0 a 100%.

## Mac sem Touch Bar

O app escolhe sozinho (**Automático**): Touch Bar se o Mac a tiver e a integração global estiver disponível; senão, o **HUD flutuante**. Em Preferências > Comportamento > **Onde mostrar** você força uma das três superfícies:

```text
HUD flutuante (painel pequeno, não rouba o foco)     Barra de menus
┌───────────────────────────────┐                    ... ●●●○● 3 ...   ícone: um ponto por agente
│  ◎    ◉    ((◎))   ✦    ◉     │                    e a contagem de ativos; o menu lista
└───────────────────────────────┘                    cada agente, o estado e as ações
```

O HUD aparece em todos os Spaces, é arrastável, tem seis âncoras e três tamanhos, e alterna com **Ocultar HUD** (⌥⌘H). Se você pedir a Touch Bar e ela não estiver utilizável, o app cai para o HUD e o Diagnóstico mostra o motivo.

## Perguntas frequentes e solução de problemas

<details>
<summary>Toquei no X da Touch Bar e ela sumiu</summary>

O X é do sistema e o app não consegue escondê-lo. Ele reapresenta a barra em ~3 s (configurável de 1 a 30 s); para trazê-la na hora: menu do ícone > **Mostrar na Touch Bar** (⌘T).
</details>

<details>
<summary>Ponto laranja no ícone, hooks desatualizados ou o Codex pedindo confiança</summary>

Hooks ausentes ou de uma versão anterior (porta, encaminhador, `Interrupt`). Menu > **Instalar hooks…** (ou **Reinstalar hooks…**) e reinicie as sessões dos agentes. No Codex, abra-o e rode `/hooks` para confiar de novo nos hooks (o Codex pede confiança a cada mudança e não executa hooks sem ela).
</details>

<details>
<summary>"Não é possível abrir": o app não é notarizado</summary>

O pacote tem assinatura ad hoc e não passou pela notarização. Libere uma vez: botão direito > **Abrir** > **Abrir**; ou (macOS 15+) Ajustes do Sistema > Privacidade e Segurança > **Abrir Mesmo Assim**; ou `xattr -dr com.apple.quarantine /Applications/StarkBar.app`. Confira o checksum com `shasum -a 256 -c StarkBar-<versão>.dmg.sha256`.
</details>

<details>
<summary>Ponto vermelho no ícone: porta ocupada</summary>

O servidor local não subiu. O menu mostra a causa e **Mudar porta…** (Preferências > Avançado). Depois de mudar a porta, reinstale os hooks (e confie neles de novo no Codex). Para ver quem usa a porta: `lsof -nP -iTCP:53777 -sTCP:LISTEN`.
</details>

<details>
<summary>Nada aparece / os eventos não chegam</summary>

O holograma só aparece enquanto um agente está ativo. Rode **Demonstrar assistentes**; se aparecer, faltam hooks ou reiniciar as sessões. Confira `curl -s http://127.0.0.1:53777/health`, o **Diagnóstico** (menu > **Abrir diagnóstico**, com **Copiar relatório**) e simule: `Scripts/dev.sh simulate claude Stop`.
</details>

<details>
<summary>Onde ficam logs e backups</summary>

Backups dos arquivos de hooks (permissão 0600, os 10 mais recentes por arquivo): `~/Library/Application Support/StarkBar/backups`. O app não grava arquivo de log: escreve no stderr (nível `info`, `warning` ou `error` em Preferências > Avançado ou em `STARKBAR_LOG_LEVEL`); para ver, encerre o app e rode `/Applications/StarkBar.app/Contents/MacOS/StarkBar` no Terminal. O Diagnóstico mostra os últimos 50 eventos (só metadados).
</details>

<details>
<summary>Como desinstalar</summary>

Ícone da barra de menus > **Desinstalar Stark Bar…** (ou Preferências > Avançado > **Desinstalar…**). O app mostra o que será removido e pede confirmação: hooks dos cinco agentes (inclui o `notify` do Codex, só se for do Stark Bar; hooks de terceiros ficam), item de início de sessão, preferências (há **Manter minhas preferências**) e logs. Depois arraste **StarkBar.app** para o Lixo. Os backups ficam em `~/Library/Application Support/StarkBar/backups` e podem ser apagados à mão. Para tirar só os hooks: Preferências > Hooks > **Remover…**.
</details>

## Encontrou um problema?

Se a solução de problemas acima não resolveu, [abra uma issue no GitHub](https://github.com/juliomonteiiro/starkBar/issues/new). Procure antes nas [issues existentes](https://github.com/juliomonteiiro/starkBar/issues); se já houver uma igual, comente nela.

Para a issue ser resolvida mais rápido, inclua:

- a versão do Stark Bar (menu do app > **Sobre o Stark Bar**) e a do macOS;
- o modelo do Mac e se ele tem Touch Bar (Intel ou Apple Silicon);
- o agente envolvido (Claude Code, Cursor, Codex CLI, Gemini CLI ou Copilot CLI) e a versão dele;
- o que você esperava, o que aconteceu e os passos para reproduzir;
- o relatório do **Diagnóstico** (menu > **Abrir diagnóstico** > copiar relatório): ele traz o estado dos hooks, da porta e das estatísticas, e não inclui prompts, comandos nem leituras de sensores;
- uma captura de tela ou vídeo curto, quando for um problema visual.

Antes de enviar, confira o relatório e apague o que não quiser publicar. Ideias e sugestões também entram como issue. **Vulnerabilidades não vão em issue pública**: use o canal privado do [SECURITY.md](SECURITY.md).

## Privacidade e segurança

- Tudo roda no seu Mac: o servidor escuta **só em `127.0.0.1`**; não há conta, telemetria nem rede externa.
- O app recebe **só metadados** (evento, sessão, nome da ferramenta, tipo de falha e a pasta da sessão, só o caminho). O encaminhador usa lista fechada de campos e **nunca envia prompt, resposta, comando nem `tool_input`/`tool_response`**.
- As estatísticas do sistema leem sensores locais (APIs do macOS, IOKit e SMC), sem rede, sem permissão extra e sem enviar nada.
- Hooks só com a sua confirmação e backup; hooks e `notify` de terceiros nunca são sobrescritos. Atalhos e endereços de toque não passam por shell.

Modelo de ameaça e como reportar uma vulnerabilidade (em privado): [SECURITY.md](SECURITY.md).

## Desenvolvimento

Requisitos: macOS 13+, Xcode 16+ (ou as Command Line Tools) com Swift 6. Um único script:

```bash
git clone https://github.com/juliomonteiiro/starkBar.git && cd starkBar
Scripts/dev.sh build                 # monta build/StarkBar.app
Scripts/dev.sh run                   # compila (debug), encerra a instância anterior e abre o app
Scripts/dev.sh package               # build/StarkBar-<versão>.dmg e .zip, com .sha256
Scripts/dev.sh simulate codex Stop   # envia um evento de teste (STARKBAR_PORT, padrão 53777)
Scripts/dev.sh check                 # política de código sem comentários
swift test --skip CompatibilityTests # testes herméticos
```

Outros subcomandos: `renders` (capturas de conferência fora da tela, opt-in) e `capture` (Touch Bar com `screencapture -b`); `Scripts/dev.sh --help` lista as opções. Os encaminhadores usam `/usr/bin/python3` e `/usr/bin/curl`, que já vêm no macOS. Mais em [CONTRIBUTING.md](CONTRIBUTING.md) e [Documentation/REFERENCE.md](Documentation/REFERENCE.md).

## Contribuição

Veja o [CONTRIBUTING.md](CONTRIBUTING.md): compilar, testar, regras do código, [como adicionar um agente novo](CONTRIBUTING.md#adicionar-um-agente-novo) e como a licença vale para contribuições (seu PR entra sob a mesma licença e o autor pode relicenciar). O índice de toda a documentação está em [Documentation/README.md](Documentation/README.md). Também: [Changelog](CHANGELOG.md) e [Código de conduta](CODE_OF_CONDUCT.md).

Limitações: Touch Bar global por APIs privadas do macOS (`DFRFoundation`), experimental e sujeita a quebrar a cada versão; só macOS; interface em português do Brasil; sem assinatura Developer ID nem notarização por enquanto.

## Licença

O Stark Bar usa a [PolyForm Noncommercial License 1.0.0](LICENSE) (SPDX `PolyForm-Noncommercial-1.0.0`), © 2026 Julio Monteiro. É uma licença **source-available**: o código é público e você pode lê-lo, mas ela **não é open source pela definição da OSI**, porque proíbe o uso comercial.

| Permitido | Não permitido sem licença separada |
| --- | --- |
| Uso pessoal, estudo, pesquisa, hobby e experimentos sem aplicação comercial | Vender o app, uma cópia ou um produto derivado |
| Modificar e redistribuir para esses fins, mantendo o `LICENSE` e o aviso `Required Notice:` | Embutir o código num produto ou serviço comercial |
| Uso por organizações sem fins lucrativos, escolas, universidades, órgãos públicos e de pesquisa | Uso no trabalho de uma empresa com fins lucrativos, em geral considerado comercial |

Uso comercial exige uma licença separada do autor: abra uma issue no repositório ou use o contato do perfil [juliomonteiiro](https://github.com/juliomonteiiro). Isto é um resumo em linguagem simples, não aconselhamento jurídico; o que vale é o texto do [`LICENSE`](LICENSE), e quem precisar de certeza jurídica deve consultar um advogado.
