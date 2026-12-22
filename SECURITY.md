# Segurança

Este arquivo é só para vulnerabilidades. Bugs comuns, dúvidas e sugestões vão em [issues no GitHub](https://github.com/juliomonteiiro/starkBar/issues/new).

## Como reportar

Se você encontrou uma vulnerabilidade, **não a divulgue em issue, PR ou discussão públicos**. Use o relato privado de vulnerabilidades do GitHub (aba **Security** do repositório > **Report a vulnerability**, se estiver habilitado) ou, se ele não estiver disponível, entre em contato de forma privada com a pessoa mantenedora pelo canal indicado no perfil do GitHub, e inclua:

- versão do Stark Bar e do macOS;
- passos para reproduzir e o impacto que você enxerga;
- se possível, uma prova de conceito mínima, sem dados pessoais.

Responderemos assim que possível, trabalharemos numa correção e combinaremos com você o momento de divulgar. Projeto mantido de forma voluntária: não há prazo garantido nem programa de recompensa.

## Versões suportadas

Só a versão mais recente recebe correções.

## Modelo de ameaça

O Stark Bar é um app local, de usuário, sem conta, sem rede externa e sem telemetria. O que ele expõe e protege:

**Servidor local (loopback).** Recebe os eventos dos hooks em `127.0.0.1:<porta>` (padrão 53777), nunca em outras interfaces. Qualquer processo do mesmo usuário (ou outro usuário da mesma máquina) pode conectar-se, então o servidor trata toda requisição como não confiável:

- rejeita qualquer `Origin` presente (bloqueia páginas web) e exige `Host` igual a `127.0.0.1:<porta>` ou `localhost:<porta>` (contra DNS rebinding);
- exige o cabeçalho `X-StarkBar-Hook` e `Content-Type: application/json` nos `POST`; método e caminho inválidos recebem 405 e 404;
- limita cabeçalho (8 KB), corpo (2 MB), prazo total de cada conexão (2 s, contra conexões que enviam um byte por vez) e conexões simultâneas (32), e recusa `Content-Length` inválido, duplicado ou combinado com `Transfer-Encoding`;
- aceita só as rotas fechadas `/health`, `/v1/hooks/<claude|cursor|codex|gemini|copilot>` e `/v1/events` (simulador); rota desconhecida recebe 404;
- extrai só uma lista fechada de campos, valida `session_id`, `tool_name`, `notification_type` e o `cwd` (só como caminho absoluto, sem controles; o encaminhador já o sanitiza antes de enviar, desde a versão 2) contra regras restritas, não grava nem registra o corpo bruto e escapa valores que chegam aos logs.

O cabeçalho do hook **não é um segredo**: serve para filtrar tráfego acidental e de navegadores, não para autenticar. Um processo local malicioso pode forjar eventos; o pior efeito é enganar a Touch Bar (estado falso), sem execução de código nem leitura de dados.

**Hooks.** O app edita, apenas por ação explícita e depois de mostrar a pré-visualização, `~/.claude/settings.json`, `~/.cursor/hooks.json`, `~/.codex/hooks.json` (e, no modo `notify`, `~/.codex/config.toml`), `~/.gemini/settings.json` e `~/.copilot/hooks/starkbar.json`, sempre com backup (permissão 0600) e escrita atômica. JSON inválido aborta sem alterar nada, e a remoção apaga somente as entradas do próprio Stark Bar, preservando hooks de terceiros. A desinstalação feita pelo app (**Desinstalar Stark Bar…**) pede confirmação, faz backup antes de cada arquivo, remove os hooks dos cinco agentes (inclui o `notify` do Codex, só se for do Stark Bar), o item de login, as preferências (opcional) e os logs, e nunca apaga o próprio `.app`. A variável `STARKBAR_HOME`, usada para testar, só redireciona `--preview-hooks`, `--install-hooks` e `--uninstall-hooks` para uma pasta existente. Um `notify` de terceiros no `config.toml` do Codex nunca é sobrescrito: a ativação falha e nada é gravado. Os agentes de command hook (Cursor, Codex, Gemini e Copilot) usam um único encaminhador (`starkbar-forward-event.sh <agente> [--notify <json>]`) com lista fechada de agentes: ele descarta prompt, comando, mensagens, `tool_input` e `tool_response` e envia só metadados fechados; o `cwd` sai apenas como caminho validado (sem conteúdo de arquivos). Ele sempre sai com 0 para nunca bloquear o agente e responde `{}` no stdout para o Gemini, o Codex e o Copilot, que exigem JSON limpo. O Claude Code envia o payload inteiro por HTTP hook (não há como filtrar na origem), por isso o servidor descarta tudo fora da lista fechada, sem persistir. O app não lê terminal, prompt nem transcrições.

**Confiança dos hooks do Codex.** O Codex só executa hooks não gerenciados depois que o usuário os aprova em `/hooks`, e pede nova aprovação a cada mudança. O Stark Bar não contorna isso: ele avisa para aprovar e nunca usa nem recomenda `--dangerously-bypass-hook-trust`.

**Ações ao tocar.** A ação de cada agente é uma lista fechada (focar app, abrir a pasta da sessão, abrir Preferências ou Diagnóstico, copiar resumo, silenciar, pausar, abrir endereço, rodar atalho). O endereço aceita só `http` e `https`. O atalho do app Atalhos roda por `/usr/bin/shortcuts run <nome>` com o nome como argumento, sem shell e sem interpolação de texto de hooks; nenhum dado de evento entra no comando. A pasta da sessão vem do `cwd` validado e só é entregue ao app de foco configurado do agente (caminho absoluto, sem caracteres nulos); sem `cwd`, a ação cai para focar o app. O resumo copiado traz estado e contagens, nunca prompt nem caminhos de arquivos.

**Estatísticas do sistema.** As métricas (CPU, RAM, GPU, armazenamento, temperatura, rede, bateria e ventoinha) são lidas só localmente, por APIs do macOS: `host_processor_info` e `host_statistics64`, o IORegistry (`IOAccelerator`), atributos do volume, `getifaddrs`, o IOKit (`IOPowerSources`) e o `AppleSMC` (temperatura e ventoinha em Macs Intel, somente leitura de chaves de sensor). Nenhuma delas abre conexão de rede, pede permissão do usuário, exige privilégio de administrador, entitlement privado ou desligar o SIP. Os valores ficam só na memória (histórico de 60 pontos por métrica, perdido ao encerrar), não vão para disco, log, relatório de diagnóstico (que só traz quais métricas estão ativas, o motivo de cada indisponível, o intervalo e o custo da coleta, nunca as leituras) nem para fora do Mac. A rede é medida só pelos contadores de bytes das interfaces físicas ativas (sem loopback nem interfaces virtuais como `utun` e `bridge`), convertidos em bytes por segundo: o app não vê endereços, conexões nem conteúdo. Se um sensor não responde, a métrica é omitida em vez de exibir um valor inventado. O SMC e o IORegistry não são API pública e podem mudar entre versões do macOS; uma leitura que falha só deixa a métrica indisponível. Em Apple Silicon o app não lê sensores HID privados (pendência no [roadmap](Documentation/ROADMAP.md)).

**APIs privadas.** A apresentação global na Touch Bar usa símbolos e seletores privados da `DFRFoundation`/`NSTouchBar`, isolados em `Sources/StarkBarCore/Integration`. São resolvidos em tempo de execução e verificados antes do uso; se faltarem, o app cai para o `NSTouchBar` público. Elas não são documentadas, podem quebrar ou mudar de comportamento a cada macOS e não são aceitas na Mac App Store. O app não precisa de entitlements privados nem de desligar o SIP, e não altera áreas protegidas do sistema.

**Distribuição.** As compilações locais usam assinatura ad hoc e não são notarizadas (veja [Documentation/RELEASING.md](Documentation/RELEASING.md)). `build/` e `.build/` contêm caminhos absolutos da máquina de compilação e não devem ser distribuídos. Certificados e credenciais ficam fora do repositório.

## Fora do escopo

- Invasor com acesso de código ao mesmo usuário (ele já pode editar os arquivos de hooks diretamente).
- Falhas do Claude Code, do Cursor, do Codex CLI, do Gemini CLI, do Copilot CLI ou do macOS em si.
- Quebras causadas por mudanças nas APIs privadas (são bugs de compatibilidade, não de segurança; reporte em issue comum).
