# Touch Bar

## Ambiente de referência

No ambiente de referência (MacBook Pro com Touch Bar, Intel, macOS 26):

- `Touch Bar Display` aparece no IORegistry
- `Touch Bar Backlight` aparece no IORegistry
- `TouchBarServer` está em execução
- `ControlStrip` está em execução
- `screencapture -b` gera uma imagem de 2008 × 60 px

A Touch Bar não aparece como `NSScreen`. A altura útil é 30 pt.

## Layout

A Touch Bar mostra hologramas circulares, compactos no canto esquerdo. Não há texto de estado, origem ou ferramenta. As [estatísticas do sistema](#estatísticas-do-sistema) são um segundo item, à parte, com porcentagens e valores. O mesmo desenho aparece no HUD flutuante e na barra de menus (que usa pontos coloridos) quando a Touch Bar não é a superfície ativa.

| Agente | Personagem | Cor ativa / espera | Desenho |
| --- | --- | --- | --- |
| Claude Code | JARVIS | dourado / azul gelo | esfera dourada: núcleo, anéis inclinados, arcos segmentados, raios e marcas radiais |
| Cursor | ULTRON | ciano / lilás | esfera ciano orgânica: membranas que se deformam como líquido, teia de filamentos que deriva devagar, poeira que cintila e núcleo branco |
| Codex CLI | FRIDAY | grafite e branco gelado / rosa | prisma hexagonal: antiprisma de facetas, hexágono quebrado contra-rotativo, hexágono externo com pontas |
| Gemini CLI | EDITH | violeta e azul / âmbar | duas estrelas de quatro pontas (menor e maior, girando em sentidos opostos), duas órbitas e partículas que cintilam |
| Copilot CLI | Vision | verde-azulado / amarelo | anéis segmentados, faixa interna, satélites (um maior) e a pedra da mente em estrela de raios |

Cada agente tem sua própria faixa. Só aparecem as faixas com trabalho em andamento (ou, com "Mostrar agentes ociosos", também as ociosas, esmaecidas), na ordem escolhida em Preferências (padrão: JARVIS, ULTRON, FRIDAY, EDITH, Vision).

### Largura e slots

O item da barra mede `4 + lado × N + espaçamento × (N − 1)` pt. Com 1 a 4 hologramas o lado é o natural (30 pt, espaço de 4 pt). Quando o item passaria de **150 pt** (cinco hologramas), o lado e o espaço encolhem (espaço de 3 pt, lado em passos de 0,5 pt): **cinco agentes ficam em slots de 26,5 pt** (largura 148,5 pt); o mínimo é 16 pt. A seleção de quem aparece vem de Preferências > Comportamento (todos ou limitar de 1 a 8, por urgência, ordem fixa ou mais recente, com agentes fixados e ociosos esmaecidos ou ocultos).

### Efeitos multiagente

Com mais de um agente na barra, `MultiAgentEffectsPlan` soma efeitos por cima dos hologramas (todos desligam com a intensidade em 0 e perdem o movimento com Reduzir Movimento):

| Efeito | Como aparece |
| --- | --- |
| Agente ativo | o holograma ativo cresce até 6% e ganha um halo suave; ociosos esmaecem (opacidade 0,42, escala −10%) |
| Alerta de espera | halo âmbar pulsante em volta do holograma esperando, cada vez mais rápido com a urgência (1,5 s, 1,1 s e 0,8 s) |
| Alerta de erro | halo vermelho com batidas curtas (0,9 s) |
| Pulso de transição | um anel se expande quando um agente entra ou sai de um estado visível (0,5 s); não ocorre com Reduzir Movimento |
| Selo | número (até 9) no canto quando o agente tem duas ou mais unidades simultâneas (sessões e subagentes) |
| Arco de energia | linha tracejada com uma partícula entre dois hologramas vizinhos ativos |

Com Reduzir Movimento: alertas e arcos viram brilho estático e sem pulso, sem pulso de transição.

## O que cada animação significa

| Estado | Cor | Movimento | Significado |
| --- | --- | --- | --- |
| thinking | cor ativa do agente (dourado no JARVIS, azul no ULTRON, grafite no FRIDAY, violeta na EDITH, verde-azulado na Vision) | anéis lentos, núcleo respirando, arco de varredura | o agente está raciocinando |
| working | cor ativa do agente | anéis rápidos, varredura rápida, pulso a cada ferramenta | uma ferramenta está executando; cada chamada dispara uma onda curta |
| waiting | azul gelo no JARVIS, lilás no ULTRON, rosa no FRIDAY, âmbar na EDITH, amarelo na Vision | anéis parados, ondas saindo do núcleo | o agente precisa de você (permissão ou pergunta) |
| completed | verde | o anel se fecha, onda de confirmação, brilho e um check que se desenha | o turno terminou |
| error | vermelho | anéis tremem, o núcleo pisca e um X aparece | o turno falhou |

### Sinais por movimento

Além do estado, três sinais se somam ao holograma, sempre só com forma e movimento, sem texto:

| Sinal | Como aparece | Significado |
| --- | --- | --- |
| Falha de ferramenta | glitch de ~0,6 s: tremor da geometria, flash do núcleo e clarão vermelho/âmbar; depois volta ao estado de antes | uma ferramenta falhou no meio do turno, mas o turno continua |
| Urgência na espera | só em waiting, em degraus: calma (< 15 s), atenção (15 a 45 s), urgente (> 45 s); a cada degrau as ondas ficam mais rápidas, o halo mais forte e pulsante, e um anel de escalada marca a subida | você demorou a responder; a cor de waiting não muda |
| Subagentes | pontos luminosos orbitando devagar, um por subagente ativo (na cor de satélite de cada agente); no máximo 4; com mais de 4 o quarto ponto fica maior e mais claro | há trabalho delegado em paralelo |

A falha é um pulso transitório (`toolFailed`): não muda o estado persistente, exceto que sair de waiting para thinking, pois a ferramenta já foi resolvida. Falha com `is_interrupt = true` é cancelamento do usuário, não erro: vira `turnAborted` (idle), sem glitch, sem `toolFinished` e sem animação de erro. Negação de permissão (`failure_type = permission_denied`) é tratada como ferramenta terminada, sem glitch.

Os degraus de urgência são `attentionAfterSeconds` (15) e `urgentAfterSeconds` (45) em `StarkBarPreferences` e valem por sessão em waiting; com várias sessões na mesma faixa, vale a espera mais antiga. Um relógio agendado para o próximo degrau (`UrgencyClock`) reavalia a faixa só quando o nível muda; os níveis trocam com crossfade, sem recriar a faixa.

Os contadores de subagentes são por sessão e somados por faixa. Nunca ficam negativos, ignoram Start duplicado com o mesmo identificador, ignoram Stop de identificador desconhecido, zeram ao fim do turno ou da sessão e expiram com o tempo de trabalho parado. Um Stop sem identificador só conta na sessão do próprio evento (primeiro os anônimos, depois o identificador iniciado há mais tempo).

Com Reduzir Movimento: a falha vira um único fade curto de cor (0,3 s, sem tremor, sem flashes repetidos), a urgência vira só brilho do halo (sem ondas) e os satélites ficam parados, na escala final, só com fade de opacidade ao entrar e sair. O estado continua legível por cor e forma (check, X, anel, pontos).

Terminar uma ferramenta volta o estado para thinking. Por isso, aprovar uma permissão tira o JARVIS do azul sem hook extra.

Idle e inativo não aparecem: a Touch Bar nativa volta. Por padrão, completed fica 4,2 s e error 5 s (ajustável em Preferências). Cada holograma entra e sai com fade e escala, as cores trocam em crossfade e o holograma restante desliza para o centro quando o outro some.

No Cursor, o hook `stop` informa o resultado do turno (`completed`, `aborted` ou `error`). Só esse valor fechado é encaminhado. Aborted some sem comemorar nem acusar erro.

Cancelamentos no Claude Code (Esc) geram o hook `Interrupt` (Claude Code 2.1.335 ou superior; a documentação oficial de hooks o define como "interrupção que encerra o turno principal", e o `Stop` não roda nesse caso). O Stark Bar o trata como `turnAborted`: o JARVIS volta a idle, sem erro. O instalador grava o `Interrupt` (HTTP, mesmo formato dos outros eventos, confirmado na documentação oficial de hooks). Quem já tinha hooks instalados precisa reinstalá-los pela aba Hooks para o Claude Code passar a enviar o Esc; sem isso o Esc só é percebido quando a ferramenta em curso reporta `PostToolUseFailure` com `is_interrupt`, ou pelos tempos abaixo. Versões do Claude Code anteriores à 2.1.335 não têm o evento (comportamento com nome de evento desconhecido não documentado).

Tempos de sessão (constantes em `SessionTimeouts`, exceto os ajustáveis em Preferências):

| Situação | Tempo | O que acontece |
| --- | --- | --- |
| thinking ou working sem sinal | 10 min (Preferências) | volta para idle |
| working com ferramenta em curso (`toolInFlight`) | 30 min | a janela de trabalho e a de inatividade passam a ser de pelo menos 30 min, para uma ferramenta longa não expirar |
| waiting sem nenhum evento da sessão | 5 min | volta para idle (pedido órfão) |
| sessão sem sinal | 30 min (Preferências) | inativa |
| sessão inativa | 5 min | é removida da lista; também há no máximo 64 sessões (saem primeiro as inativas e as mais antigas) |

A expiração é conferida a cada 20 s e sempre atualiza a Touch Bar quando algo muda.

Eventos tardios não ressuscitam sessões: `toolFinished`, `toolFailed`, `notification` e `subagentStarted` só valem dentro de um turno (thinking, working ou waiting). Numa sessão inativa, concluída, com erro ou idle eles são ignorados e nem renovam o relógio de inatividade. Uma sessão nasce ou volta a ser ativa por `promptSubmitted` e `toolStarted` (e também por `permissionRequested`, `turnCompleted` e `turnFailed`, porque o usuário precisa ver o pedido ou o resultado mesmo que a sessão tenha expirado). `sessionEnded` de uma sessão desconhecida não cria nada.

O `afterAgentThought` do Cursor é só um pulso de raciocínio (`thinkingTick`): leva a thinking apenas a partir de idle, thinking ou working, não apaga waiting e não zera subagentes nem o turno.

Reduzir Movimento (ajuste do sistema ou "Reduzir movimento sempre" nas Preferências):

- O app observa `NSWorkspace.accessibilityDisplayOptionsDidChangeNotification` e chama `refreshMotion` na hora, sem reiniciar.
- `MotionPolicy.reducesMotion` (atrás de `MotionPreferenceProviding`) é lido uma vez por `apply` (em `TouchBarController.update` e `refreshMotion`) e repassado a `TouchBarStatusView` e a cada `HologramView`, que o guarda em `reducesMotion`; nenhum desenho consulta o ajuste de novo no meio da atualização.
- Desligado: rotações, jitter, pulsos, ondas, arco de varredura, morph e flare do ULTRON, anel e traço de conclusão, ping, rajada de escalada, órbita dos satélites e escala de entrada/saída.
- Reduzido a fade de opacidade: presença do holograma (sem escala), aparecimento do check/X (`HologramAnimations.markReveal`), entrada e saída dos satélites e o glitch (um único fade de 0,3 s, `GlitchEffect.flash(reducesMotion:)`).
- O deslize do holograma restante (`TouchBarStatusView.shouldSlide`) vira reposicionamento imediato.
- O estado continua comunicado por cor e forma; os satélites ficam parados na escala final e o quinto ou posterior continua maior e mais claro.

Animações só rodam com a lane visível: `HologramView` só anima com janela e `isPresented` (ou durante o fade de saída, até `completeFadeOut()`); ao ocultar, remove rotações, pulsos, glitch e órbitas. Também pausam (e retomam ao voltar) janela oculta ou oclusa, telas dormindo e sistema dormindo; o morph das membranas do ULTRON só roda em thinking e working. Como o brilho dos traços usa `shadowPath` e não sombra por conteúdo, o desenho é praticamente o mesmo, mas o halo externo pode diferir em poucos níveis de cor. `SatelliteField` só orbita os slots visíveis (`count == 0` não roda nenhuma das 4 órbitas) e `TouchBarStatusView` não anima lanes idle ou inactive.

## Control Strip

O modo do sistema no ambiente de referência é `appWithControlStrip`. O Control Strip permanece à direita.

## Apresentação

1. Sem trabalho em andamento: Touch Bar nativa.
2. Agente raciocinando, executando, esperando você, concluindo ou falhando: holograma + Control Strip, mesmo com outro app em primeiro plano.
3. A janela do JARVIS pode ficar fechada. O agente continua na barra de menus.
4. O item "Demonstrar assistentes" na barra de menus toca uma sequência com todos os agentes ligados, incluindo falha de ferramenta, 1 a 5 subagentes e os três degraus de urgência (aceleradas com espera simulada).
5. Depois do feedback de conclusão ou erro, ou ao encerrar o app: a Touch Bar nativa volta.
6. Com várias sessões, a prioridade é waiting, depois o feedback de fim ou erro, depois o trabalho em andamento.
7. Agentes desligados em Preferências não aparecem, mesmo com sessões ativas.

8. Se o usuário tocar no X do sistema e a barra sumir, o agente reapresenta a barra cerca de 3 s depois que ela saiu da tela (nunca com ela visível, para não fechar brilho e volume) (configurável de 1 a 30 s, ou desligável, em Preferências > Comportamento > Touch Bar) enquanto houver agente visível. O item "Mostrar na Touch Bar" do menu faz isso na hora; trocar de app continua reapresentando mesmo com a recuperação periódica desligada.
9. Com "Mostrar agentes ociosos" ligado, os agentes habilitados ficam na barra também em idle e inativo, em repouso (sem animação contínua), e a barra global é mantida e reapresentada como em qualquer outro estado.

## Aparência e toque

- Brilho (0,5 a 1,5): multiplica halo, brilho do núcleo e sombra dos traços; 1,0 é idêntico ao visual original.
- Tamanho (0,8 a 1,0): o holograma encolhe e fica centralizado no slot de 30 pt; a largura do item e o espaçamento não mudam.
- Cor de destaque por agente: só muda o tom de pensando e trabalhando (e do ocioso, que usa o mesmo visual). Esperando, concluído, erro e inativo mantêm as cores semânticas. A cor é ajustada para ter saturação e luminância mínimas sobre o preto.
- Ordem dos agentes, nomes (acessibilidade e dica de cada holograma) e avisos por agente (glitch de falha, urgência, satélites) seguem as Preferências na hora.
- Toque: cada agente tem sua ação (`AgentTapActionRunner`): focar o app (padrão: Cursor para o ULTRON, Terminal para os demais), abrir a pasta da sessão, abrir as Preferências do agente ou o Diagnóstico, copiar o resumo, silenciar ou pausar o agente, abrir um endereço ou rodar um atalho (lista completa em [REFERENCE.md](REFERENCE.md#ações-ao-tocar)); o padrão é não fazer nada. Usa `NSClickGestureRecognizer` com `allowedTouchTypes = [.direct]`, e o toque é mapeado ao holograma pelo ponto (`mascot(at:)`). Validar no hardware: se o modal global entrega o toque à view (`touchesBegan` equivale), e a ativação de outro app a partir de um app de barra de menus no macOS 14 ou superior (ativação cooperativa; há fallback por `openApplication`).

O X (botão de fechar do sistema): `DFRSystemModalShowsCloseBoxWhenFrontMost(false)` é chamada antes e depois de cada apresentação, mas no ambiente de referência (macOS 26) a função é vazia (`push rbp; mov rbp, rsp; pop rbp; ret`, conferido com `dyld_info -disassemble`). Ou seja, o macOS decide sozinho exibir o X e o app não consegue ocultá-lo; por isso a recuperação existe. O `TouchBarServer` tem uma região `closeBox` própria e o modo `systemAppModal` exige o entitlement privado `com.apple.private.DFRSystemAppModal`, indisponível com SIP ligado.

A apresentação global usa APIs privadas isoladas. O SIP permanece ligado.

## HUD flutuante e barra de menus

Fora da Touch Bar, a mesma `TouchBarStatusView` (hologramas, efeitos, seleção e largura) é hospedada por outras superfícies (`PresentationRouter`):

- **HUD flutuante** (`FloatingHUDController`): `NSPanel` sem borda, que nunca vira janela principal nem tira o foco, nível flutuante, em todos os Spaces e sobre apps em tela cheia. Fundo escuro translúcido de cantos arredondados, zoom de 0,8, 1,0 ou 1,25 (pequeno, médio, grande) e posição por âncora (cantos e centros do topo e da base, sobre a área visível da tela); arrastar a janela fixa uma posição própria, que volta à âncora ao mudar a posição ou o tamanho. Botão direito > **Ocultar HUD** e item **Ocultar HUD** / **Mostrar HUD** (⌥⌘H) no menu do ícone. O toque do HUD é o clique do mouse.
- **Barra de menus** (`MenuBarPresenter`): item de status com um ponto por agente e a contagem de ativos; o menu lista cada agente, o estado e as ações (ação configurada, silenciar, pausar, Preferências do agente, Diagnóstico). Fica visível mesmo sem agente ativo.
- **Automático** usa a Touch Bar se houver hardware, `TouchBarServer` e a integração global; senão, o HUD. Pedir `touchBar` sem ela utilizável também cai no HUD. O Diagnóstico mostra a superfície pedida, a ativa e o motivo.

## Estatísticas do sistema

Um segundo item da Touch Bar (`com.starkbar.app.stats`), ao lado do item dos agentes, mostra leituras reais do Mac (CPU, RAM, GPU, armazenamento, temperatura e, se você ligar, rede, bateria e ventoinha). Preferências > **Estatísticas** controla tudo; os campos e as fontes estão em [REFERENCE.md](REFERENCE.md#estatísticas-do-sistema).

| Elemento | Como aparece |
| --- | --- |
| Anéis (padrão) | anel luminoso por métrica, com a porcentagem no centro e o rótulo ao lado (`CPU`, `RAM`, `GPU`, `DISCO`, `TEMP`, `BAT`, `FAN`, `REDE`) |
| Barras | barra horizontal de 10 segmentos que acendem conforme o uso, com a leitura ao lado |
| Rede, ventoinha e temperatura | texto: `↓ 1,2 MB/s  ↑ 80 KB/s`, `5265 RPM`, `74°C` ou `165°F` |
| Cor | calmo na cor da marca; âmbar a partir do limite de atenção; vermelho a partir do crítico (padrões: CPU e GPU 70% e 90%, RAM 75% e 90%, armazenamento 85% e 95%, temperatura 75 °C e 90 °C) |
| Bateria | porcentagem; `⚡` quando carregando |

Largura e compactação: o item pode ter até **800 pt**, ao lado dos até cinco hologramas (cerca de 150 pt). Se a tira não couber, o modo compacto automático age nesta ordem: tira os rótulos, reduz os medidores e o espaço entre eles (seis passos) e, só por último, esconde as métricas do fim da lista. Sem nenhuma métrica com leitura (por exemplo, tudo desligado ou sem sensor), o item sai da barra e não deixa espaço.

Onde mais aparece:

- **HUD flutuante:** uma faixa de até 260 pt abaixo dos hologramas, no mesmo painel (com a faixa, o painel cresce em altura).
- **Barra de menus:** submenu **Estatísticas** no menu do ícone, uma linha por métrica com leitura; atualiza enquanto o menu está aberto.
- **Prévia:** Preferências > Estatísticas mostra a mesma tira com leituras reais.

Reduzir Movimento: sem animação de valor nem brilho em laço; a leitura e a cor trocam direto.

Nada é inventado: métrica sem sensor some da tira (e o Diagnóstico explica por quê). Em Apple Silicon, temperatura e ventoinha ficam indisponíveis. Com estatísticas desligadas, sem métrica ligada ou sem superfície visível, nenhuma coleta roda.

## Checklist para a Touch Bar física

Nada disto foi verificado por teste automático; o ambiente de referência só tem o Claude Code instalado, então use `Scripts/dev.sh simulate` para os outros agentes. Rode `swift test --skip CompatibilityTests`, `pkill -x StarkBar` e `Scripts/dev.sh run`, e anote o resultado de cada item. Marque a caixa (`- [x]`) só depois de conferir no hardware; descreva no PR o que não foi possível validar.

- [ ] **1. Cinco agentes na largura.** Ligue os cinco e dispare `UserPromptSubmit`/`BeforeAgent`/`beforeSubmitPrompt` para cada um (ou use **Demonstrar assistentes**). Confira que os cinco cabem sem tocar o Control Strip, que a barra reafirmada não pisca ao mudar a contagem e que o item global acompanha `invalidateIntrinsicContentSize` (pendência de f1).
- [ ] **2. Slots de 26,5 pt.** Com cinco hologramas, o lado cai de 30 para 26,5 pt e o espaço para 3 pt: confira a legibilidade das cinco formas (hexágono, estrela de quatro pontas, anéis e pedra, esfera ciano, esfera dourada) e que nenhuma é cortada. Com 4 ou menos, o lado volta a 30 pt.
- [ ] **3. Brilho.** Com brilho em 0,5, 1,0 e 1,5 (Aparência), compare as paletas dos cinco agentes sobre o preto, inclusive o grafite do FRIDAY, que é o mais apagado.
- [ ] **4. Efeitos multiagente.** Com dois ou mais agentes ativos: destaque do ativo e esmaecimento dos ociosos, selo numérico com duas ou mais sessões ou subagentes, arco de energia entre vizinhos ativos e pulso a cada transição. Varie a intensidade de 0 a 100% e confira que em 0 não sobra nada.
- [ ] **5. Alertas.** Espera (`PermissionRequest`): halo âmbar cada vez mais rápido nos degraus de 15 s e 45 s. Erro (`StopFailure`): halo vermelho em batidas. Confira que os dois se distinguem do estado do próprio holograma.
- [ ] **6. Reduzir Movimento.** Ligue em Ajustes do Sistema e em Preferências: alertas e arcos viram brilho estático, sem pulso de transição, sem rotações.
- [ ] **7. Toque por agente.** Configure ações diferentes por agente e toque em cada holograma, com cinco na barra: o toque cai no holograma certo (`mascot(at:)` com slots comprimidos)? Focar o app, abrir a pasta da sessão (precisa de `cwd` real), copiar o resumo, silenciar, pausar, abrir URL e rodar atalho. Confirme que o modal global entrega o toque à view.
- [ ] **8. Recuperação do X.** Toque no **X** do sistema: a barra deve voltar em ~3 s (ou na hora por **Mostrar na Touch Bar**, ⌘T). Repita com cinco agentes e com a recuperação desligada.
- [ ] **9. HUD em Mac sem Touch Bar.** Em um Mac sem Touch Bar (ou com a superfície em **HUD flutuante**): o HUD aparece só com agente ativo, não rouba o foco, fica em todos os Spaces e sobre tela cheia, arrasta, respeita posição e tamanho e se oculta por **Ocultar HUD** (⌥⌘H e menu de contexto). Troque de superfície com o app aberto: a anterior some e a nova assume na hora.
- [ ] **10. Clique do mouse no HUD.** Clique num holograma do HUD e confira que a ação do agente dispara. Atenção: o reconhecedor de toque usa `allowedTouchTypes = [.direct]`, que pode ignorar o clique do mouse; se não disparar, o HUD precisa de um reconhecedor para o mouse.
- [ ] **11. Barra de menus.** Com a superfície em **Barra de menus**: pontos por agente e contagem corretos, menu com estado e ações, e "silenciado", "pausado" ou "desativado" aparecendo.
- [ ] **12. Reapresentação e o resto.** Troca de app (a barra volta), ociosos esmaecidos (em repouso, sem animação contínua), Esc no Claude Code gerando `Interrupt` e o app aberto com Reduzir Movimento mudando na hora.
- [ ] **13. Guia de início em tela pequena.** Abra **Guia de início…** com cinco agentes em uma tela de altura baixa (ou resolução reduzida): a janela deve caber na área visível, com rolagem no conteúdo e o botão **Concluir** alcançável.
- [ ] **14. Estatísticas: largura ao lado dos cinco agentes.** Ligue os cinco agentes e as cinco métricas padrão (anéis, com rótulos). Confira que o item de estatísticas e o dos hologramas cabem sem tocar o Control Strip, que o item de estatísticas não passa de 800 pt e que o modo compacto age na ordem esperada (rótulos, medidores, métricas do fim) ao ligar rede, bateria e ventoinha.
- [ ] **15. Estatísticas: anéis e barras.** Alterne **Anéis luminosos** e **Barras segmentadas** em Preferências > Estatísticas: legibilidade de porcentagens e rótulos na Touch Bar real, brilho sobre o preto e ausência de corte nas bordas.
- [ ] **16. Estatísticas: limiares de cor.** Gere carga (por exemplo, `yes > /dev/null` em vários terminais) e confira a CPU ficando âmbar a partir de 70% e vermelha a partir de 90%; ajuste os limites nas Preferências (por exemplo, 20% e 40%) e confirme a mudança na hora. Repita com a temperatura (°C e °F) em um Mac Intel.
- [ ] **17. Estatísticas: HUD e menu.** Com a superfície em HUD flutuante: a faixa de 260 pt aparece abaixo dos hologramas, compacta em vez de cortar e acompanha tamanho e posição. No menu do ícone: submenu **Estatísticas** com as linhas certas e os valores mudando com o menu aberto.
- [ ] **18. Estatísticas: item some sem deixar espaço.** Desligue as estatísticas (ou todas as métricas) com a Touch Bar visível: o item deve sair e o dos agentes ficar onde estava, sem buraco; ao religar, volta sem piscar nem reorganizar o Control Strip. Com um Mac Apple Silicon, desligue as métricas com sensor e confira o mesmo.
- [ ] **19. Estatísticas: timers com o menu aberto.** Abra o menu do ícone (modo de rastreamento de eventos) e o submenu **Estatísticas** e fique alguns segundos: os valores precisam continuar atualizando e o Diagnóstico deve mostrar a coleta "Em execução" com a superfície **Barra de menus**. Repita com um alerta modal aberto e com a Touch Bar em segundo plano (a coleta deve continuar enquanto o item estiver visível).
- [ ] **20. Estatísticas: pausa sem superfície.** Com HUD e Touch Bar ocultos, menu fechado e Preferências sem o painel Estatísticas, o Diagnóstico deve mostrar a coleta "Pausada (nenhuma superfície visível)" e o consumo de CPU do StarkBar no Monitor de Atividade, perto de zero.
- [ ] **21. Controles do sistema não são interrompidos.** Com um agente na barra, toque em brilho ou volume no Control Strip e arraste o controle por mais de 5 s: ele não pode fechar sozinho nem ser coberto pela barra do agente. Solte e espere: a barra do agente volta quando o controle do sistema fechar. Se ela não voltar em até cerca de 6 s, o `isVisible` não está refletindo a tomada pelo sistema e o caso precisa ser investigado.
