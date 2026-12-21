# Relatório da Fase 2 — Touch Bar, Claude Code e Cursor

Data: 19 de dezembro de 2026  
Máquina: MacBook Pro 16" 2019 (`MacBookPro16,1`)  
Resultado: **Fase 2 e integrações oficiais entregues**. O mascote da Fase 3 não foi iniciado.

O pedido desta etapa foi avançar a Fase 2 e ligar Cursor e Claude Code. Por isso o status compacto, o servidor local e os hooks oficiais entraram juntos. A apresentação global experimental foi usada para o status continuar visível com esses apps em primeiro plano.

## 1. O que foi entregue

- Layout compacto: indicador, `JARVIS`, estado e origem
- `NSTouchBar` público como fallback
- Servidor local em `127.0.0.1:53777`
- Parser de hooks sem depender de prompt ou comando
- Gerenciador de sessões e máquina de estados
- Instalação, pré-visualização e remoção reversíveis
- HTTP hooks do Claude Code
- Command hooks do Cursor com encaminhador que descarta prompt e comando

## 2. Hooks instalados neste Mac

A instalação foi explícita, depois da pré-visualização.

Claude Code, em `~/.claude/settings.json`:

- HTTP hooks para `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PermissionRequest`, `Notification`, `Stop`, `StopFailure` e `SessionEnd`
- URL `http://127.0.0.1:53777/v1/hooks/claude`
- `theme`, `enabledPlugins` e `extraKnownMarketplaces` foram preservados
- backup em `~/Library/Application Support/StarkBar/backups`

Cursor:

- `~/.cursor/hooks.json`
- script `~/.cursor/hooks/starkbar-forward-event.sh`
- o script responde `continue`/`allow` e sempre sai com código 0

Para desfazer:

```bash
./Scripts/uninstall-hooks.sh
```

## 3. Verificação no hardware

As capturas desta verificação (Cursor ao vivo em `SHELL`, Claude em `WAITING`, Cursor em `WORKING`, Control Strip após a recuperação, Touch Bar nativa após o fim da sessão e após encerrar o app, fallback público `INACTIVE`) foram removidas do repositório.

Observado:

- o Cursor desta sessão disparou hooks reais e a Touch Bar mostrou `SHELL` / `WORKING` com origem `CURSOR`;
- um evento Claude `PermissionRequest` mostrou `WAITING` em âmbar, com prioridade sobre o Cursor;
- o Control Strip permaneceu à direita;
- com o Cursor em primeiro plano, o status continuou visível;
- o botão modal de fechar foi ocultado;
- ao encerrar a sessão de teste, a barra nativa voltou;
- ao encerrar o aplicativo, a barra nativa voltou.

## 4. Claude Code ao vivo

O CLI `claude` 2.1.353 chegou a iniciar uma sessão e a Touch Bar mostrou `THINKING` com origem `CLAUDE`. A conta estava no limite de 5 horas, então não houve um ciclo completo de ferramenta nessa tentativa. Os HTTP hooks e o estado `WAITING` foram verificados com o mesmo formato oficial.

## 5. Testes

```text
swift test
Executed 26 tests, with 0 failures
```

O binário gerado é `Mach-O 64-bit executable x86_64`.

## 6. Limitações

1. O mascote e as animações ainda não existem.
2. A apresentação global usa APIs privadas e pode mudar com o macOS.
3. Com o JARVIS em primeiro plano e sem sessão, o fallback público pode mostrar `INACTIVE`.
4. Sessões sem evento de encerramento expiram após 30 minutos.
5. A Touch Bar continua sem ser um `NSScreen`.
6. A assinatura do app continua ad-hoc.

## 7. Próximo passo

A Fase 3 só deve começar com pedido explícito: mascote holográfico e animações de estado, ainda em simulação.
