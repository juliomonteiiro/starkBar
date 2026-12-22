# Contribuindo

Obrigado pelo interesse no Stark Bar. Este guia reúne o que é preciso para compilar, testar e propor mudanças. O projeto usa a licença **PolyForm Noncommercial 1.0.0** (código-fonte disponível, mas uso comercial restrito): leia [Licença e contribuições](#licença-e-contribuições) antes de enviar um PR.

Ao participar, você concorda com o [Código de conduta](CODE_OF_CONDUCT.md). Problemas de segurança seguem o [SECURITY.md](SECURITY.md), não o fluxo comum.

## Reportar problemas e sugerir ideias

Encontrou um bug, um comportamento estranho ou tem uma ideia? [Abra uma issue no GitHub](https://github.com/juliomonteiiro/starkBar/issues/new) depois de procurar nas [issues existentes](https://github.com/juliomonteiiro/starkBar/issues). Informe a versão do Stark Bar e do macOS, o modelo do Mac, o agente e a versão dele, os passos para reproduzir e o relatório do **Diagnóstico** (menu > **Abrir diagnóstico** > copiar relatório). O formulário de nova issue já pede esses dados (modelos em `.github/ISSUE_TEMPLATE`). Revise o relatório antes de publicar. Vulnerabilidades seguem o [SECURITY.md](SECURITY.md) e não devem ir em issue pública.

## Licença e contribuições

O Stark Bar é distribuído sob a [PolyForm Noncommercial License 1.0.0](LICENSE) (SPDX `PolyForm-Noncommercial-1.0.0`). Isso é uma licença **source-available**: você pode ler, estudar, usar e modificar o código, mas ela **não é open source pela definição da OSI**, porque proíbe o uso comercial.

| Pode (uso não comercial) | Não pode sem uma licença separada |
| --- | --- |
| Usar no dia a dia, por hobby, estudo ou pesquisa | Vender o app ou um produto derivado dele |
| Modificar o código e criar projetos próprios para esses fins | Embutir o código num produto ou serviço comercial |
| Usar em organizações sem fins lucrativos, escolas, universidades, órgãos públicos e de pesquisa | Usar no trabalho de uma empresa com fins lucrativos (em geral conta como uso comercial; na dúvida, peça licença) |
| Redistribuir cópias, mantendo o `LICENSE` e a linha `Required Notice:` | Sublicenciar ou transferir a sua licença para outras pessoas |

Uso comercial exige uma licença separada da pessoa autora: abra uma issue no repositório ou use o contato do perfil [juliomonteiiro](https://github.com/juliomonteiiro) no GitHub.

Ao enviar um PR (ou qualquer contribuição), você concorda que:

1. sua contribuição entra sob a mesma licença do projeto (PolyForm Noncommercial 1.0.0);
2. a pessoa mantenedora pode relicenciar ou licenciar em paralelo (dual-licensing) o projeto inteiro, incluindo a sua contribuição, por exemplo para conceder licenças comerciais;
3. você tem o direito de contribuir com o que está enviando (é código seu, ou de uma fonte cuja licença permite isso).

Se você não concorda com isso, não envie o PR. Este texto não é aconselhamento jurídico: quem precisar de certeza jurídica sobre o que é ou não uso comercial deve consultar um advogado.

## Requisitos

- macOS 13 ou superior e Xcode com Swift 6 (o pacote usa `swift-tools-version: 6.0` e modo de linguagem Swift 6).
- Uma Touch Bar física só é necessária para validar o visual; o resto roda sem ela.

## Compilar e testar

```bash
swift build
swift test --skip CompatibilityTests      # herméticos; é o que deve passar em qualquer máquina
swift test                                # inclui CompatibilityTests, que lê o ambiente real
Scripts/dev.sh build                      # gera build/StarkBar.app (debug)
Scripts/dev.sh run                        # compila, encerra a instância anterior e abre o app
Scripts/dev.sh package --output /tmp/starkbar-pacotes   # .dmg e .zip com checksum; nunca grava no repositório
```

`Scripts/dev.sh` é o único script do projeto (`build`, `run`, `package`, `simulate`, `renders`, `capture`, `check`). Instalar, desinstalar, diagnosticar e prever hooks são funções do próprio app, cobertas por testes com `HOME` e `UserDefaults` injetados (`UninstallService`, `HookConfigurationManager`). Nunca teste contra `/Applications`, `~/Library` nem os hooks reais: use `TempHome`, `TestDefaults` e `FakeLoginItem`. Para exercitar as flags do binário (`--install-hooks`, `--preview-hooks`, `--uninstall-hooks`) sem tocar no seu usuário, aponte `STARKBAR_HOME` para uma pasta temporária existente; a variável só vale nesses comandos de hooks.

`CompatibilityTests` é a única suíte que lê o ambiente real (modelo do Mac, `TouchBarServer`, `DFRFoundation`); ela pode falhar em máquinas sem Touch Bar. Os demais testes são herméticos: não tocam em `~/.claude`, `~/.cursor`, `UserDefaults.standard` nem na Touch Bar. Use `TempHome`, `TestDefaults`, `TestClock`, portas efêmeras e `Eventually` (veja `Tests/StarkBarTests/TestSupport`); nada de `sleep` para esperar relógio. Testes que precisam de sessão gráfica usam `GraphicalSession.require()`. O guia de início tem o modelo testável sem UI (`OnboardingViewModel` com `FakeOnboardingEnvironment`); renderizações de janela ficam na memória e imagens só são gravadas por `Scripts/dev.sh renders`.

Scripts, ajuda e demais comandos: [Documentation/REFERENCE.md](Documentation/REFERENCE.md). Arquitetura: [Documentation/ARCHITECTURE.md](Documentation/ARCHITECTURE.md).

## Regras do código

1. Swift 6 com concorrência estrita; tipos de interface são `@MainActor`. Agendamentos da interface e da coordenação usam `DelayedTask` (`Task` + `Task.sleep`) com o relógio injetado por `TimeSource`, nunca `DispatchWorkItem` nem `asyncAfter`. A única exceção é o `LocalHTTPServer`, que agenda o timeout ocioso e a nova tentativa na própria fila serial.
2. Sem comentários: nem `//`, `///`, `/* */`, `MARK`, código comentado, `TODO` ou `FIXME` (nem `#` explicativo em scripts). Só o que a linguagem ou a ferramenta exige: shebang, `// swift-tools-version:`, diretivas de ferramenta estritamente necessárias e a linha `# starkbar-forwarder-version:` do encaminhador. O código se explica pelos nomes; o porquê vai para `Documentation/` e pendências para o `Documentation/ROADMAP.md`. `Scripts/dev.sh check` (e `NoCommentsPolicyTests`) falha com `arquivo:linha`; exceções novas só na lista explícita do script, com justificativa na documentação.
3. Arquivos pequenos e coesos; um tipo principal por arquivo.
4. Textos de interface em português do Brasil, em `Strings` (por namespace), nunca literais espalhados. Documentação também em português.
5. Valores configuráveis ficam em `StarkBarPreferences` (`Limits`/`Defaults`) ou `SessionTimeouts`; sem números mágicos.
6. Dependências externas (arquivos do usuário, `UserDefaults`, `DFRFoundation`, servidor, relógio) entram por injeção com padrão de produção, para os testes usarem dublês.
7. Cada mudança de comportamento vem com teste e, se afetar uso ou visual, com atualização de `Documentation/` e do `CHANGELOG.md`.

Regras de produto que não mudam sem discussão:

- Só hooks oficiais. O app nunca lê prompt, comando nem terminal; encaminha apenas metadados fechados.
- O servidor HTTP escuta só em `127.0.0.1`.
- Hooks de terceiros nunca são sobrescritos em silêncio: há backup antes de editar os arquivos de cada agente (`~/.claude`, `~/.cursor`, `~/.codex`, `~/.gemini`, `~/.copilot`), um `notify` de terceiros do Codex nunca é sobrescrito e a instalação só acontece por ação explícita do usuário.
- A Touch Bar mostra só forma e movimento, sem texto de estado, respeita Reduzir Movimento e preserva o Control Strip.
- O SIP continua ligado; nenhuma área protegida do sistema é alterada.
- APIs privadas da Touch Bar ficam isoladas em `Sources/StarkBarCore/Integration`.

## Estilo e ferramentas

Há `.swiftformat` e `.swiftlint.yml` na raiz, coerentes com o estilo atual (indentação de 4 espaços, linhas de até 160 colunas, sem vírgula final). Se você tiver as ferramentas instaladas:

```bash
swiftformat --lint .
swiftlint
Scripts/dev.sh check
```

Não reformate arquivos que você não alterou. Scripts são zsh (`#!/usr/bin/env zsh`, `set -euo pipefail`), aceitam `--help` e validam argumentos. O lint não aceita regras de cabeçalho nem de comentário: a política de comentários é verificada por `Scripts/dev.sh check`.

## Gotchas de Core Animation e APIs privadas

- **Não defina `frame` numa `CALayer` com `transform` diferente da identidade**: o `frame` é derivado do `transform` e a posição sai errada. Defina `bounds` e `position`. Por isso os hologramas desenham numa grade de 30 pt dentro de um `unitLayer` e só aplicam `scale`.
- Animações de `path` só interpolam se os caminhos têm a mesma estrutura de elementos.
- Brilho por sombra de conteúdo é caro em camada que anima; use `shadowPath` calculado uma vez.
- Animações infinitas precisam ser removidas quando a lane some, a janela é oculta ou o sistema dorme.
- `Timer` só dispara com um menu aberto se estiver em `.common` (`CommonModeTimer`).
- O salto servidor → main usa `DispatchQueue.main.async` (FIFO) para preservar a ordem dos eventos; `Task { @MainActor }` não garante ordem.
- Os seletores privados e os símbolos da `DFRFoundation` mudam entre versões do macOS; só `Integration/` os conhece e `PrivateAPIAvailability` confere a presença antes do uso. O macOS também pode retirar a barra modal (por exemplo pelo X do sistema), por isso existe a reapresentação periódica.

Mais contexto em [ARCHITECTURE.md](Documentation/ARCHITECTURE.md#gotchas-de-core-animation-e-apis-privadas).

## Adicionar um agente novo

O catálogo isola cada agente. Para integrar um sexto, siga esta ordem, com teste a cada passo. Os trechos abaixo são reais (o do Gemini CLI/EDITH serve de modelo) e foram reduzidos ao mínimo; troque `gemini`, `edith` e `Edith` pelos nomes do seu agente. Antes de começar, rode `swift test --skip CompatibilityTests` para ter uma base verde.

```mermaid
flowchart LR
  E["1. Enums"] --> A["2. Adaptador"]
  A --> C["3. Catálogo"]
  C --> R["4. Rig e paleta"]
  R --> F["5. Encaminhador"]
  F --> T["6. Testes"]
  T --> D["7. Documentação"]
```

### 1. Enums

Um caso em `MascotKind` (personagem) e outro em `AgentSource`, ligados por `MascotKind.source` e `AgentSource.mascot` (os nomes abaixo são ilustrativos):

```swift
enum MascotKind: String, CaseIterable, Codable, Hashable, Sendable {
    case vision
    case karen
}

enum AgentSource: String, CaseIterable, Codable, Hashable, Sendable {
    case copilot = "copilot"
    case aider = "aider"
}
```

O `switch` de `displayName` e os de `source`/`mascot` deixam de compilar até você cobrir o caso novo, e é isso que guia o restante.

### 2. Adaptador

`Agents/Adapters/<Agente>Adapter.swift`, protocolo `AgentAdapter`: `eventKind(from:)` mapeia o nome do evento para `AssistantEventKind`, `installedEvents` lista o que o instalador registra, `installation(in:)` devolve arquivo de configuração, `HookTarget`, posição do encaminhador e pré-visualização, `supportedModes` declara só os modos que funcionam e `refinedKind(_:in:)` ajusta o tipo pelo payload. Trecho do `GeminiAdapter`:

```swift
struct GeminiAdapter: AgentAdapter {
    let source = AgentSource.gemini
    let isImplemented = true
    let installedEvents = HookEntryCatalog.geminiEvents
    let supportedModes: [IntegrationMode] = [.cliHooks, .manual]

    func eventKind(from eventName: String) -> AssistantEventKind? {
        switch eventName {
        case "BeforeAgent":
            return .promptSubmitted
        case "BeforeTool":
            return .toolStarted
        case "AfterAgent":
            return .turnCompleted
        default:
            return nil
        }
    }

    func refinedKind(_ kind: AssistantEventKind, in object: [String: Any]) -> AssistantEventKind {
        switch kind {
        case .notification:
            let type = object["notification_type"] as? String
            return type == Self.permissionNotificationType ? .permissionRequested : kind
        default:
            return kind
        }
    }
}
```

As entradas de hook ficam em `Hooks/<Agente>HookEntries.swift` (por exemplo `GeminiHookEntries.swift`) e as frases de interface em `Strings`. Eventos que o adaptador devolve como `nil` são rejeitados pelo parser (`unsupportedEvent`).

### 3. Catálogo

Uma `AgentDefinition` em `AgentCatalog` (fonte, mascote, produto, rota `/v1/hooks/<id>`, versão testada, `AgentPalette`, símbolo SF e o adaptador), os casos novos nos `switch` de `definition(for:)` e `adapter(for:)` e, se houver instalador, o agente em `installableSources`:

```swift
private static let gemini = AgentDefinition(
    source: .gemini,
    mascot: .edith,
    productName: "Gemini CLI",
    route: routePrefix + AgentSource.gemini.rawValue,
    testedVersion: GeminiAdapter.testedVersion,
    palette: .edith,
    symbolName: "sparkles",
    adapter: GeminiAdapter()
)
```

### 4. Rig e paleta

Um `MascotRig` declarativo em `TouchBar/<Personagem>Rig.swift` (camadas `LayerSpec`, sem herança), a paleta em `AgentPalette` e o registro em `MascotRigs` (`MascotRig.swift`). A forma precisa ser legível a 30 pt (e a 26,5 pt com cinco agentes) e distinta das demais:

```swift
@MainActor
struct EdithRig: MascotRig {
    let mascot = MascotKind.edith
    let scanRadius: CGFloat = 9.4
    let ringRadius: CGFloat = 12.4
    let layers: [LayerSpec]

    init() {
        let center = HologramMetrics.center
        layers = [
            LayerSpec(
                name: "wide-orbit",
                path: MascotGeometry.circle(center: center, radius: 10.6),
                lineWidth: 0.5,
                tint: .ring,
                alpha: 0.6,
                spin: Spin(clock: .still)
            )
        ]
    }
}
```

```swift
enum MascotRigs {
    static let edith = EdithRig()

    static func rig(for mascot: MascotKind) -> any MascotRig {
        switch mascot {
        case .edith:
            return edith
        }
    }
}
```

### 5. Encaminhador

Se o agente usa command hook, acrescente-o à lista fechada de `Resources/starkbar-forward-event.sh` (metadados permitidos, resposta do stdout) e cubra em `ForwarderScriptTests`. Nunca repasse prompt, comando, resposta nem `tool_input`:

```text
case "$SOURCE" in
  cursor|claude|codex|gemini|copilot)
    SOURCE_KNOWN=1
    ;;
esac
```

(Esse trecho é o `case` real do script, que também aparece em `Scripts/dev.sh` na lista `SUPPORTED_AGENTS` e em `normalize_agent`; atualize os três.)

### 6. Testes

Fixtures de payload com os campos sensíveis descartados, `<Agente>AdapterTests`, instalação e remoção num HOME temporário (`TempHome`: preservar hooks de terceiros, backup, idempotência), `AgentCatalogTests`, `HologramRigsTests`, layout com N agentes (`BarSlotLayout`) e a suíte de preferências (ordem, `enabledMascots` e migração de schema, se mudar). Exemplo, do `GeminiAdapterTests`:

```swift
func testEveryDocumentedEventMapsToAKind() throws {
    let expected: [(String, AssistantEventKind)] = [
        ("BeforeAgent", .promptSubmitted),
        ("BeforeTool", .toolStarted),
        ("AfterAgent", .turnCompleted)
    ]
    for (name, kind) in expected {
        let event = try parse(#"{"hook_event_name":"\#(name)","session_id":"g-1"}"#)
        XCTAssertEqual(event.kind, kind, name)
        XCTAssertEqual(event.source, .gemini)
    }
}
```

Rode só o que você mexeu com `swift test --filter GeminiAdapterTests` (troque pelo nome da sua suíte) e, no fim, `swift test --skip CompatibilityTests`.

### 7. Documentação

`README.md` (tabela dos agentes), `Documentation/REFERENCE.md` (seção do agente com fontes consultadas, eventos e limitações), `ARCHITECTURE.md`, `TOUCHBAR.md` (desenho e paleta), `SECURITY.md` (arquivos editados e filtros), `CHANGELOG.md` e `ROADMAP.md`. `Scripts/dev.sh simulate` e o `UninstallService` (via `AgentCatalog.hookSources`) precisam conhecer o novo agente.

Declare a versão testada e diga na descrição do PR se o agente real foi exercitado ou só fixtures.

## Validar na Touch Bar física

Testes e capturas fora da tela não substituem a barra real. Para mudanças visuais, de apresentação ou de movimento:

1. `swift test --skip CompatibilityTests`, depois `pkill -x StarkBar`, `Scripts/dev.sh run`.
2. `curl -s http://127.0.0.1:53777/health` confirma o servidor.
3. Dispare eventos com `Scripts/dev.sh simulate` ou use o item **Demonstrar assistentes** do menu.
4. Capture com `Scripts/dev.sh capture /tmp/touchbar.png` (cerca de 2008 × 60 px), amplie o recorte e olhe a imagem.
5. Confira também com Reduzir Movimento ligado e com outro app em primeiro plano.

Cuidados: uma sessão real de qualquer agente com hooks instalados também alimenta os hologramas; a captura pode sair preta logo depois de reiniciar o app (espere e repita). Descreva no PR o que você validou na barra física e o que não foi possível validar.

## Commits

Use **Conventional Commits em inglês**, no formato `type(scope): description`. O assunto fica no imperativo do presente, em minúsculas depois do tipo, sem ponto final e com até 72 caracteres. Tipos: `feat`, `fix`, `docs`, `test`, `refactor`, `perf`, `build`, `ci` e `chore`; o escopo é opcional e costuma ser a camada (`server`, `hooks`, `touchbar`, `preferences`). O corpo, quando útil, também é em inglês, explica o porquê da mudança e quebra linhas em até 72 caracteres. Sem emojis. Exemplos: `feat(hooks): install Gemini CLI hooks`, `fix(server): reject invalid Host header`, `docs: update the roadmap`. Mudança incompatível leva `!` depois do tipo (`feat(preferences)!: ...`) e um parágrafo `BREAKING CHANGE:` no corpo. Cada commit deve compilar e passar em `swift test --skip CompatibilityTests`. Apenas as mensagens de commit são em inglês; documentação e textos de interface continuam em português do Brasil.

## Pull requests

- Mudanças pequenas e focadas; uma ideia por PR.
- Descreva o que mudou e por quê, como testou (comandos, e validação física quando couber) e se há impacto em hooks já instalados.
- `swift build`, `swift test --skip CompatibilityTests` e `Scripts/dev.sh check` precisam passar.
- Não versione capturas nem outras imagens de evidência (`Documentation/captures/` e as extensões de imagem e vídeo comuns estão no `.gitignore`); `Scripts/dev.sh renders` é opt-in e grava em um diretório temporário. Não inclua dados pessoais, caminhos absolutos, certificados, credenciais nem artefatos de build (`build/`, `.build/`).
- Não altere `Documentation/archive/`; é registro histórico.
- Mudanças que tocam APIs privadas, o servidor ou a instalação de hooks pedem atenção extra: explique o modelo de ameaça afetado (veja o [SECURITY.md](SECURITY.md)).
