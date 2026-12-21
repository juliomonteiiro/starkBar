# Releasing

Hoje o app é compilado localmente e empacotado com `Scripts/dev.sh package` (zip e dmg com `.sha256`) e o usuário arrasta o app para Aplicativos, sempre com assinatura ad hoc e **sem notarização**: o macOS bloqueia o app baixado (Gatekeeper) até o usuário liberar (clique direito > Abrir; no macOS 15 ou superior, Ajustes do Sistema > Privacidade e Segurança > Abrir Mesmo Assim; ou `xattr -dr com.apple.quarantine /Applications/StarkBar.app`). Este roteiro descreve como assinar com Developer ID e notarizar quando houver um release público. **A assinatura e a notarização não são executadas pelos scripts do projeto.**

## Pacote sem notarização (já disponível)

```bash
Scripts/dev.sh package      # build/StarkBar-<versão>.zip e .dmg, cada um com .sha256
```

Compila universal (Apple Silicon e Intel). Serve para passar o app a outras pessoas, que precisam seguir a instrução do Gatekeeper acima; o README explica o passo a passo. Com `CODESIGN_IDENTITY` definido, `Scripts/dev.sh build` assina com a identidade, mas sem hardened runtime nem notarização o bloqueio continua.

Lembrete: o app usa APIs privadas da Touch Bar. A notarização não as valida e a Mac App Store não é uma opção; a distribuição é direta (dmg ou zip).

## Pré-requisitos

- Conta no Apple Developer Program e certificado **Developer ID Application** na chave do macOS.
- Credenciais da `notarytool` guardadas no chaveiro: `xcrun notarytool store-credentials "starkbar-notary" --apple-id <ID> --team-id <TEAM>` (a senha é específica de app).
- `swift test --skip CompatibilityTests` verde e `CHANGELOG.md` atualizado.

## Passos

1. Compilar universal, com versão e build explícitos e a identidade de assinatura:

   ```bash
   STARKBAR_VERSION=0.3.0 STARKBAR_BUILD=1 \
   CODESIGN_IDENTITY="Developer ID Application: Nome (TEAMID)" \
   Scripts/dev.sh build release --arch universal
   ```

2. Reassinar com hardened runtime e carimbo de tempo, que a notarização exige (`Scripts/dev.sh build` assina sem essas opções):

   ```bash
   codesign --force --options runtime --timestamp \
     --sign "Developer ID Application: Nome (TEAMID)" build/StarkBar.app
   codesign --verify --deep --strict --verbose=2 build/StarkBar.app
   ```

3. Compactar e enviar para a notarização:

   ```bash
   ditto -c -k --keepParent build/StarkBar.app build/StarkBar.zip
   xcrun notarytool submit build/StarkBar.zip --keychain-profile "starkbar-notary" --wait
   ```

   Em caso de rejeição, `xcrun notarytool log <id-da-submissão> --keychain-profile "starkbar-notary"` mostra o motivo.

4. Grampear o ticket e conferir:

   ```bash
   xcrun stapler staple build/StarkBar.app
   xcrun stapler validate build/StarkBar.app
   spctl --assess --type execute --verbose build/StarkBar.app
   ```

5. Gerar o dmg a partir do `.app` já grampeado (`Scripts/dev.sh package --skip-build` empacota o `build/StarkBar.app` como está, com o atalho para `/Applications` e o `.sha256`), assiná-lo e notarizá-lo também. Manualmente:

   ```bash
   hdiutil create -volname "Stark Bar" -srcfolder build/StarkBar.app -ov -format UDZO build/StarkBar-0.3.0.dmg
   codesign --force --timestamp --sign "Developer ID Application: Nome (TEAMID)" build/StarkBar-0.3.0.dmg
   xcrun notarytool submit build/StarkBar-0.3.0.dmg --keychain-profile "starkbar-notary" --wait
   xcrun stapler staple build/StarkBar-0.3.0.dmg
   ```

6. Publicar o dmg com o texto do `CHANGELOG.md` e um aviso de que as APIs privadas podem quebrar em versões novas do macOS.

## Observações

- Não distribua `build/` nem `.build/` como estão: contêm caminhos absolutos da máquina de compilação.
- Identidades, certificados (`*.p12`, `*.cer`, `*.provisionprofile`) e credenciais ficam fora do repositório (`.gitignore`).
- Abrir no login (`SMAppService`) só é confiável com um app assinado de verdade; valide-o no build assinado.
- Depois de notarizar, o aviso de Gatekeeper do README e do `Scripts/dev.sh package` deixa de ser necessário; atualize os dois.
- A licença é a [PolyForm Noncommercial 1.0.0](../LICENSE) (source-available; uso comercial exige licença separada do autor). Inclua o `LICENSE` e o aviso `Required Notice:` ao redistribuir o código e deixe isso claro nas notas do release.
