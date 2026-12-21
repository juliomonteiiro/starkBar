# Relatório da Fase 1 — Diagnóstico e viabilidade

Data: 19 de dezembro de 2026  
Máquina: MacBook Pro 16" 2019 (`MacBookPro16,1`)  
Resultado: **viável para avançar à Fase 2**, após decisão explícita. Nenhuma limitação estrutural impediu a POC pública.

## 1. Ambiente

| Item | Valor observado |
|---|---|
| Arquitetura | `x86_64` |
| Modelo | `MacBookPro16,1` |
| CPU | Intel Core i9-9980HK @ 2.40 GHz |
| Memória | 64 GB |
| GPU | Intel UHD Graphics 630 + AMD Radeon Pro 5300M 4 GB |
| macOS | 26.7.3 (25G342) |
| Xcode | 26.5 (17F42) |
| Swift | 6.3.2, target `x86_64-apple-macosx26.0` |
| SDK | macOS 26.5 |
| Git | 2.50.1 |
| Claude Code | 2.1.353 |
| SIP | enabled |

O comando `arch` devolve `i386` neste Mac Intel; a arquitetura real do kernel e do toolchain é `x86_64`.

## 2. Touch Bar

| Verificação | Resultado |
|---|---|
| Hardware `Touch Bar Display` | presente |
| Hardware `Touch Bar Backlight` | presente |
| `TouchBarServer` | em execução |
| `ControlStrip` | em execução |
| API pública `NSTouchBar` | disponível |
| Captura `screencapture -b` | 2008 × 60 px |
| `DFRGetStatus` no app | `1` |
| `DFRGetScreenSize` no app | `1004 × 30` |
| Modo de apresentação | `appWithControlStrip` |

## 3. POC pública

A aplicação AppKit foi compilada, empacotada e executada neste Mac.

Com o app em primeiro plano, a Touch Bar mostrou a POC pública e manteve o Control Strip.

(As capturas desta verificação foram removidas do repositório.)

Conclusão da API pública:

- funciona neste hardware e neste macOS;
- é contextual;
- não substitui o Control Strip no modo atual;
- restaura o comportamento nativo ao encerrar o app.

## 4. Integração global

Investigação sem modificar o sistema:

- `DFRFoundation` carrega via dyld;
- o binário em disco é um symlink quebrado, como esperado no shared cache;
- os símbolos e seletores privados necessários estão presentes;
- a sonda experimental apresentou conteúdo mesmo com outro app em primeiro plano;
- o Control Strip permaneceu visível nessa sonda;
- após o dismiss, a Touch Bar voltou ao app em foco.

(As capturas desta verificação foram removidas do repositório.)

A integração global **não** foi estabelecida como recurso do produto. Ela permanece isolada, experimental e desligada no fluxo padrão.

## 5. Testes

```text
swift test
Executed 9 tests, with 0 failures
```

Também foram executados:

- `./Scripts/build-app.sh debug`
- `StarkBar --diagnose`
- execução real da POC na Touch Bar física
- troca de aplicativo em primeiro plano
- encerramento e restauração
- sonda global temporária

O relatório `--diagnose` desta fase não foi mantido; para gerar um novo, rode `./Scripts/diagnose.sh`.

## 6. Limitações encontradas

1. `NSTouchBar` público só aparece com o aplicativo em primeiro plano.
2. A Touch Bar não é um `NSScreen`.
3. `DFRFoundation` não possui binário físico utilizável; qualquer uso precisa passar pelo dyld e ficar isolado.
4. Processos sem AppKit que chamam funções DFR podem crashar.
5. APIs privadas podem mudar em atualizações do macOS.
6. A preservação do Control Strip foi observada, mas ainda precisa ser revalidada na integração global permanente da Fase 5.
7. A captura da tela principal foi bloqueada por permissão de gravação de tela nesta sessão; a Touch Bar pôde ser capturada com `screencapture -b`.
8. Não há identidade de codesign; o bundle usa assinatura ad-hoc.

## 7. O que funciona

- Diagnóstico do ambiente no hardware de destino
- Aplicação AppKit nativa x86_64
- Detecção da Touch Bar
- POC com `NSTouchBar` público
- Preservação observada do Control Strip
- Restauração da Touch Bar nativa
- Carga e inspeção isolada de `DFRFoundation`
- Testes unitários da Fase 1

## 8. O que ainda não funciona / não foi feito

- Mascote e animações
- Hooks do Claude Code
- Servidor local
- Máquina de estados
- Integração global permanente
- Janela final de configurações
- Inicialização com o macOS

## 9. Próximas decisões técnicas

1. Avançar para a Fase 2 usando `NSTouchBar` público como base verificável.
2. Manter a integração global fora do fluxo padrão até a Fase 5.
3. Na Fase 5, decidir entre:
   - item persistente no Control Strip + modal sob demanda;
   - modal de sistema enquanto houver sessão do Claude Code.
4. Revalidar Control Strip, troca de apps, suspensão e reinício de `TouchBarServer` antes de qualquer uso diário da API privada.
5. Não desativar SIP e não modificar arquivos do sistema.

## 10. Critério de conclusão da Fase 1

A aplicação funciona no MacBook de destino sem alterar arquivos protegidos do sistema. A Touch Bar aceita conteúdo próprio pela API pública. A integração global parece tecnicamente possível, mas ainda não foi adotada.
