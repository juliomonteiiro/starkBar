# Documentação

Índice de tudo o que está escrito sobre o Stark Bar. Toda a documentação é em português do Brasil. O resumo do projeto e o passo a passo para usar estão no [README da raiz](../README.md).

## Qual documento responde o quê

| Pergunta | Documento |
| --- | --- |
| Como instalo, abro e testo o app? Quais são os exemplos prontos para copiar? | [README](../README.md) |
| Posso usar o projeto no meu trabalho ou vender algo com ele? | [LICENSE](../LICENSE) e a seção [Licença](../README.md#licença) |
| O que significa cada animação? Como configuro a Touch Bar, o HUD e a barra de menus? Como valido na Touch Bar física? | [TOUCHBAR.md](TOUCHBAR.md) |
| Quais preferências existem, com que padrão e faixa? Quais rotas, eventos e payloads cada agente usa? | [REFERENCE.md](REFERENCE.md) |
| Como o código está organizado? Como a sessão muda de estado? Como a barra escolhe quem aparece? | [ARCHITECTURE.md](ARCHITECTURE.md) |
| Como compilo, testo e envio um PR? Como adiciono um agente novo? Como minha contribuição é licenciada? | [CONTRIBUTING.md](../CONTRIBUTING.md) |
| Que dados o app vê? Como reporto uma vulnerabilidade? | [SECURITY.md](../SECURITY.md) |
| O que mudou entre as versões? | [CHANGELOG.md](../CHANGELOG.md) |
| O que está planejado e o que depende de validação? | [ROADMAP.md](ROADMAP.md) |
| Como gero e publico um release, com assinatura e notarização? | [RELEASING.md](RELEASING.md) |
| Qual o comportamento esperado de quem participa do projeto? | [CODE_OF_CONDUCT.md](../CODE_OF_CONDUCT.md) |
| Como foram as primeiras fases do projeto? | [archive/](archive/README.md) (registro histórico, pode estar desatualizado) |

## Ordem de leitura por perfil

```mermaid
flowchart LR
  U["Usuário"] --> U1["README"] --> U2["TOUCHBAR"] --> U3["REFERENCE"] --> U4["SECURITY"]
  C["Contribuidor"] --> C1["README"] --> C2["CONTRIBUTING"] --> C3["ARCHITECTURE"] --> C4["REFERENCE"] --> C5["TOUCHBAR"]
  M["Mantenedor"] --> M1["ROADMAP"] --> M2["RELEASING"] --> M3["CHANGELOG"] --> M4["SECURITY"]
```

1. **Usuário:** [README](../README.md) (instalar e primeiros exemplos), [TOUCHBAR.md](TOUCHBAR.md) (significado dos estados e superfícies), [REFERENCE.md](REFERENCE.md) (preferências, hooks por agente e solução de problemas avançados) e [SECURITY.md](../SECURITY.md) (o que o app lê e o que nunca lê).
2. **Contribuidor:** [README](../README.md), [CONTRIBUTING.md](../CONTRIBUTING.md) (compilar, testar, regras e licença das contribuições), [ARCHITECTURE.md](ARCHITECTURE.md) (camadas, estados, seleção de faixas, testes), [REFERENCE.md](REFERENCE.md) e [TOUCHBAR.md](TOUCHBAR.md) (checklist de validação física).
3. **Mantenedor:** [ROADMAP.md](ROADMAP.md) (pendências e decisões), [RELEASING.md](RELEASING.md), [CHANGELOG.md](../CHANGELOG.md) e [SECURITY.md](../SECURITY.md) (versões suportadas e modelo de ameaça).

## Convenções

- Só `Scripts/dev.sh` é script de projeto; instalar, desinstalar, diagnosticar e prever hooks são funções do próprio app.
- O código não tem comentários: o porquê das decisões mora nestes documentos, e as pendências, no [ROADMAP.md](ROADMAP.md).
- Não se versionam imagens, capturas nem pacotes. Os diagramas são Mermaid e os mockups são texto.
- Codex CLI, Gemini CLI e Copilot CLI foram validados apenas com fixtures; os documentos dizem quando algo não foi exercitado no produto real nem no hardware.
