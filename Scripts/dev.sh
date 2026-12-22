#!/usr/bin/env zsh
set -euo pipefail

ROOT="${0:A:h:h}"
APP_NAME="StarkBar.app"
BUILD_DIR="$ROOT/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME"
FORWARDER_NAME="starkbar-forward-event.sh"
MINIMUM_MACOS_MAJOR=13
REQUIRED_SWIFT_MAJOR=6
SUPPORTED_AGENTS=(claude cursor codex gemini copilot)

usage() {
  cat <<'USAGE'
Uso: Scripts/dev.sh <comando> [opções]

Único ponto de entrada para desenvolver e empacotar o Stark Bar. Quem só quer usar o app
não precisa de nada disto: baixe o StarkBar.app, abra e siga o guia de início. Hooks, abrir
ao iniciar sessão, diagnóstico e desinstalação ficam dentro do próprio app.

Comandos:
  build [debug|release] [--arch native|arm64|x86_64|universal]
                     compila e monta build/StarkBar.app (padrão: debug, arquitetura deste Mac)
  run [--no-build]   encerra o Stark Bar em execução, compila (debug) e abre build/StarkBar.app
  package [--native] [--skip-build] [--output PASTA]
                     gera StarkBar-<versão>.zip e .dmg (com atalho para Aplicativos) e o
                     SHA-256 de cada um; universal por padrão (padrão de saída: build/)
  simulate [FONTE] [EVENTO] [SESSAO] [SUBAGENTE] [TIPO_DE_FALHA]
                     envia um evento de teste ao servidor local (STARKBAR_PORT, padrão 53777)
  renders [--output PASTA]
                     gera capturas de conferência fora da tela (opt-in; saída temporária)
  capture [ARQUIVO.png]
                     captura a Touch Bar com screencapture -b
  icon               gera Resources/AppIcon.icns a partir de Scripts/icon.swift
  check [RAIZ]       verifica a política de código sem comentários

Variáveis:
  CODESIGN_IDENTITY       identidade do codesign (padrão: "-", assinatura ad hoc)
  STARKBAR_VERSION        versão exibida (padrão: Resources/Info.plist)
  STARKBAR_BUILD          número de build (padrão: Resources/Info.plist)
  STARKBAR_SCRATCH_PATH   pasta de build do SwiftPM (--scratch-path)
  STARKBAR_PORT           porta usada por simulate

O pacote não é notarizado: veja o README para abrir o app pela primeira vez.
USAGE
}

die() {
  print -u2 -- "erro: $*"
  exit 1
}

warn() {
  print -u2 -- "aviso: $*"
}

step() {
  print -- "==> $*"
}

usage_error() {
  print -u2 -- "erro: $*"
  print -u2 -- ""
  usage >&2
  exit 2
}

swift_extra_args() {
  SWIFT_EXTRA=()
  [[ -z "${STARKBAR_SCRATCH_PATH:-}" ]] || SWIFT_EXTRA=(--scratch-path "$STARKBAR_SCRATCH_PATH")
}

check_build_prerequisites() {
  local version major swift_output swift_major tool
  version="$(sw_vers -productVersion 2>/dev/null)" || die "não foi possível ler a versão do macOS (sw_vers)"
  major="${version%%.*}"
  (( major >= MINIMUM_MACOS_MAJOR )) || die "o Stark Bar exige macOS $MINIMUM_MACOS_MAJOR ou superior (este Mac tem $version)"
  command -v xcode-select >/dev/null 2>&1 || die "xcode-select não encontrado. Instale as Command Line Tools com: xcode-select --install"
  xcode-select -p >/dev/null 2>&1 || die "Xcode ou Command Line Tools não encontrados. Instale com: xcode-select --install"
  command -v swift >/dev/null 2>&1 || die "swift não encontrado. Instale o Xcode 16 ou superior, ou as Command Line Tools"
  swift_output="$(swift --version 2>&1)" || die "o Swift não executou. Rode: xcode-select --install"
  if [[ "$swift_output" =~ 'Swift version ([0-9]+)' ]]; then
    swift_major="${match[1]}"
    (( swift_major >= REQUIRED_SWIFT_MAJOR )) || die "o Stark Bar exige Swift $REQUIRED_SWIFT_MAJOR ou superior (encontrado: Swift $swift_major)"
  else
    warn "não consegui identificar a versão do Swift; seguindo mesmo assim."
  fi
  for tool in codesign ditto lipo; do
    command -v "$tool" >/dev/null 2>&1 || die "ferramenta ausente: $tool (instale as Command Line Tools: xcode-select --install)"
  done
}

verify_bundled_forwarder() {
  local script="$1" agent
  [[ -x "$script" ]] || die "o encaminhador de eventos não está no app ou não é executável: $script"
  zsh -n "$script" 2>/dev/null || die "o encaminhador de eventos do app tem erro de sintaxe: $script"
  for agent in "${SUPPORTED_AGENTS[@]}"; do
    grep -q "$agent" "$script" || die "o encaminhador de eventos do app não reconhece o agente $agent: $script"
  done
}

verify_app_bundle() {
  local app="$1"
  [[ -d "$app" ]] || die "$app não existe; compile antes (Scripts/dev.sh build release)"
  [[ -x "$app/Contents/MacOS/StarkBar" ]] || die "$app está incompleto: falta Contents/MacOS/StarkBar"
  [[ -f "$app/Contents/Info.plist" ]] || die "$app está incompleto: falta Contents/Info.plist"
  codesign --verify --deep --strict "$app" >/dev/null 2>&1 || die "a assinatura de $app não confere; refaça o build"
  verify_bundled_forwarder "$app/Contents/Resources/$FORWARDER_NAME"
}

normalize_agent() {
  case "${1:l}" in
    claude|claude-code|jarvis) print -r -- "claude" ;;
    cursor|ultron) print -r -- "cursor" ;;
    codex|friday) print -r -- "codex" ;;
    gemini|edith) print -r -- "gemini" ;;
    copilot|vision) print -r -- "copilot" ;;
    *) return 1 ;;
  esac
}

default_event_for_agent() {
  case "$1" in
    cursor) print -r -- "beforeSubmitPrompt" ;;
    gemini) print -r -- "BeforeAgent" ;;
    *) print -r -- "UserPromptSubmit" ;;
  esac
}

cmd_build() {
  local configuration="debug" arch_choice="native" arch plist_buddy bin_dir version build_number
  local version_pattern='^[0-9]+(\.[0-9]+){1,2}([-+][0-9A-Za-z.-]+)?$'
  local build_pattern='^[0-9]+(\.[0-9]+){0,2}$'
  local -a archs binaries
  while (( $# > 0 )); do
    case "$1" in
      debug|release) configuration="$1"; shift ;;
      --arch)
        (( $# >= 2 )) || usage_error "--arch exige um valor"
        arch_choice="$2"; shift 2 ;;
      --arch=*) arch_choice="${1#--arch=}"; shift ;;
      *) usage_error "argumento inválido: $1" ;;
    esac
  done
  case "$arch_choice" in
    native) archs=("$(uname -m)") ;;
    arm64|x86_64) archs=("$arch_choice") ;;
    universal) archs=(arm64 x86_64) ;;
    *) usage_error "arquitetura inválida: $arch_choice (use native, arm64, x86_64 ou universal)" ;;
  esac

  swift_extra_args
  cd "$ROOT"
  for arch in "${archs[@]}"; do
    print -- "Compilando StarkBar ($configuration, $arch)..."
    swift build -c "$configuration" --arch "$arch" "${SWIFT_EXTRA[@]}"
    bin_dir="$(swift build -c "$configuration" --arch "$arch" --show-bin-path "${SWIFT_EXTRA[@]}")"
    [[ -x "$bin_dir/StarkBar" ]] || die "executável não encontrado em $bin_dir/StarkBar"
    binaries+=("$bin_dir/StarkBar")
  done

  [[ -n "$ROOT" && "$APP_BUNDLE" == "$ROOT/build/StarkBar.app" ]] || die "caminho de saída inesperado: $APP_BUNDLE"
  rm -rf -- "$APP_BUNDLE"
  mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

  if (( ${#binaries[@]} > 1 )); then
    lipo -create "${binaries[@]}" -output "$APP_BUNDLE/Contents/MacOS/StarkBar"
  else
    install -m 755 "${binaries[1]}" "$APP_BUNDLE/Contents/MacOS/StarkBar"
  fi
  install -m 644 "$ROOT/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

  plist_buddy="/usr/libexec/PlistBuddy"
  version="${STARKBAR_VERSION:-$("$plist_buddy" -c "Print :CFBundleShortVersionString" "$ROOT/Resources/Info.plist")}"
  build_number="${STARKBAR_BUILD:-$("$plist_buddy" -c "Print :CFBundleVersion" "$ROOT/Resources/Info.plist")}"
  [[ "$version" =~ $version_pattern ]] || die "STARKBAR_VERSION inválida: $version"
  [[ "$build_number" =~ $build_pattern ]] || die "STARKBAR_BUILD inválido: $build_number"
  "$plist_buddy" -c "Set :CFBundleShortVersionString $version" "$APP_BUNDLE/Contents/Info.plist"
  "$plist_buddy" -c "Set :CFBundleVersion $build_number" "$APP_BUNDLE/Contents/Info.plist"
  install -m 644 "$ROOT/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
  : > "$BUILD_DIR/.metadata_never_index"
  install -m 755 "$ROOT/Resources/$FORWARDER_NAME" "$APP_BUNDLE/Contents/Resources/$FORWARDER_NAME"
  verify_bundled_forwarder "$APP_BUNDLE/Contents/Resources/$FORWARDER_NAME"

  codesign --force --sign "${CODESIGN_IDENTITY:--}" "$APP_BUNDLE" >/dev/null
  print -- "Construído $APP_BUNDLE (versão $version, build $build_number, assinatura: ${CODESIGN_IDENTITY:--})"
  file "$APP_BUNDLE/Contents/MacOS/StarkBar"
}

cmd_run() {
  local build=1
  case "${1:-}" in
    "") ;;
    --no-build) build=0 ;;
    *) usage_error "argumento inválido: $1" ;;
  esac
  (( $# <= 1 )) || usage_error "argumentos demais"
  pkill -x StarkBar || true
  for _ in {1..30}; do
    pgrep -x StarkBar >/dev/null || break
    sleep 0.1
  done
  (( ! build )) || cmd_build debug
  [[ -d "$APP_BUNDLE" ]] || die "$APP_BUNDLE não existe; rode sem --no-build"
  open "$APP_BUNDLE"
}

write_checksum() {
  local file="$1"
  (cd -- "${file:h}" && shasum -a 256 -- "${file:t}" > "${file:t}.sha256")
}

release_bundle_registration() {
  local lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
  [[ -d "$APP_BUNDLE" ]] || return 0
  [[ -x "$lsregister" ]] && "$lsregister" -u "$APP_BUNDLE" >/dev/null 2>&1 || true
  rm -rf -- "$APP_BUNDLE"
}

cmd_package() {
  local build=1 output="$BUILD_DIR" version basename zip dmg staging
  local -a arch_args artifacts
  arch_args=(--arch universal)
  while (( $# > 0 )); do
    case "$1" in
      --native) arch_args=(); shift ;;
      --skip-build) build=0; shift ;;
      --output)
        (( $# >= 2 )) || usage_error "--output exige uma pasta"
        output="$2"; shift 2 ;;
      --output=*) output="${1#--output=}"; shift ;;
      *) usage_error "argumento inválido: $1" ;;
    esac
  done
  [[ -n "$output" ]] || usage_error "a pasta de saída está vazia"
  mkdir -p -- "$output"
  output="${output:A}"
  [[ -w "$output" ]] || die "sem permissão para gravar em $output"

  if (( build )); then
    step "Conferindo pré-requisitos"
    check_build_prerequisites
    step "Compilando (release${arch_args:+, universal})"
    cmd_build release "${arch_args[@]}"
  fi

  verify_app_bundle "$APP_BUNDLE"
  version="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP_BUNDLE/Contents/Info.plist")"
  basename="StarkBar-$version"
  zip="$output/$basename.zip"
  dmg="$output/$basename.dmg"

  step "Gerando $zip"
  rm -f -- "$zip" "$zip.sha256"
  ditto -c -k --keepParent "$APP_BUNDLE" "$zip"
  unzip -tq "$zip" >/dev/null || die "o zip gerado está corrompido: $zip"
  write_checksum "$zip"
  artifacts=("$zip")

  step "Gerando $dmg"
  staging="$(mktemp -d -t starkbar-dmg)"
  trap "rm -rf -- ${(q)staging}" EXIT
  ditto "$APP_BUNDLE" "$staging/$APP_NAME"
  ln -s /Applications "$staging/Applications"
  rm -f -- "$dmg" "$dmg.sha256"
  if hdiutil create -quiet -volname "Stark Bar" -srcfolder "$staging" -ov -format UDZO "$dmg"; then
    write_checksum "$dmg"
    artifacts+=("$dmg")
  else
    warn "não foi possível gerar o .dmg; use o .zip."
  fi

  release_bundle_registration
  print --
  print -- "Pacotes gerados (versão $version):"
  local artifact
  for artifact in "${artifacts[@]}"; do
    print -- "  $artifact  ($(cut -d' ' -f1 "$artifact.sha256"))"
  done
  print --
  print -- "O app não está notarizado. Quem baixar precisa liberá-lo uma vez:"
  print -- "  clique direito > Abrir (macOS 15+: Ajustes do Sistema > Privacidade e Segurança > Abrir Mesmo Assim),"
  print -- "  ou: xattr -dr com.apple.quarantine /Applications/StarkBar.app"
}

json_string() {
  local value="$1"
  value="${value//\\/\\\\}"
  value="${value//\"/\\\"}"
  print -rn -- "\"$value\""
}

cmd_simulate() {
  local identifier='^[A-Za-z0-9._:-]{1,80}$' source event session subagent failure port body
  case "${1:-}" in
    -*) usage_error "opção inválida: $1" ;;
  esac
  (( $# <= 5 )) || usage_error "argumentos demais"
  source="${1:-cursor}"
  session="${3:-simulator-session}"
  subagent="${4:-}"
  failure="${5:-}"
  port="${STARKBAR_PORT:-53777}"
  source="$(normalize_agent "$source")" || usage_error "fonte inválida: ${1:-} (use claude, cursor, codex, gemini ou copilot)"
  event="${2:-$(default_event_for_agent "$source")}"
  [[ "$port" =~ '^[0-9]{4,5}$' ]] && (( port >= 1024 && port <= 65535 )) || usage_error "STARKBAR_PORT inválida: $port (1024 a 65535)"
  [[ "$event" =~ $identifier ]] || usage_error "evento inválido: $event"
  [[ "$session" =~ $identifier ]] || usage_error "sessão inválida: $session"
  [[ -z "$subagent" || "$subagent" =~ $identifier ]] || usage_error "subagente inválido: $subagent"
  [[ -z "$failure" || "$failure" =~ $identifier ]] || usage_error "tipo de falha inválido: $failure"

  body="{\"hook_event_name\":$(json_string "$event"),\"session_id\":$(json_string "$session"),\"starkbar_test_event\":true"
  [[ -z "$subagent" ]] || body+=",\"subagent_id\":$(json_string "$subagent")"
  [[ -z "$failure" ]] || body+=",\"failure_type\":$(json_string "$failure")"
  body+="}"

  /usr/bin/curl --silent --show-error --fail-with-body --max-time 1 \
    --header "Content-Type: application/json" \
    --header "X-StarkBar-Hook: starkbar" \
    --data "$body" \
    "http://127.0.0.1:${port}/v1/hooks/${source}"
  print
}

cmd_renders() {
  local output="" count
  while (( $# > 0 )); do
    case "$1" in
      --output)
        (( $# >= 2 )) || usage_error "--output exige uma pasta"
        output="$2"; shift 2 ;;
      --output=*) output="${1#--output=}"; shift ;;
      *) usage_error "argumento inválido: $1" ;;
    esac
  done
  [[ -n "$output" ]] || output="$(mktemp -d -t starkbar-captures)"
  mkdir -p "$output"
  output="${output:A}"
  if [[ "$output" == "$ROOT" || "$output" == "$ROOT"/* ]]; then
    warn "$output está dentro do repositório; as imagens geradas ficam por sua conta e não devem ser versionadas."
  fi
  swift_extra_args
  cd "$ROOT"
  STARKBAR_CAPTURE_DIR="$output" swift test "${SWIFT_EXTRA[@]}" --filter CaptureGenerationTests
  count=$(find "$output" -maxdepth 1 -name '*.png' | wc -l | tr -d ' ')
  (( count > 0 )) || die "nenhuma imagem gerada em $output (os testes foram pulados? é preciso uma sessão gráfica)"
  print -- "$count imagens em $output"
}

cmd_capture() {
  local output
  case "${1:-}" in
    -*) usage_error "opção inválida: $1" ;;
  esac
  (( $# <= 1 )) || usage_error "argumentos demais"
  if [[ -n "${1:-}" ]]; then
    output="$1"
    [[ "$output" == *.png ]] || usage_error "o arquivo de saída deve terminar em .png: $output"
    [[ -d "${output:h}" ]] || die "diretório inexistente: ${output:h}"
  else
    output="$(mktemp -d -t starkbar-touchbar)/touchbar.png"
  fi
  screencapture -x -b "$output"
  print -- "Touch Bar capturada em $output"
  file "$output"
}

cmd_icon() {
  (( $# == 0 )) || usage_error "icon não aceita argumentos"
  local work
  work="$(mktemp -d -t starkbar-icon)"
  swiftc -O "$ROOT/Scripts/icon.swift" -o "$work/icon"
  "$work/icon" "$work/AppIcon.iconset"
  iconutil -c icns "$work/AppIcon.iconset" -o "$ROOT/Resources/AppIcon.icns"
  rm -rf -- "$work"
  print -- "Gerado $ROOT/Resources/AppIcon.icns"
}

cmd_check() {
  local root="${1:-$ROOT}" directory
  local -a files
  (( $# <= 1 )) || usage_error "argumentos demais"
  export STARKBAR_COMMENT_EXCEPTIONS=$'Package.swift|1|// swift-tools-version:\nResources/starkbar-forward-event.sh|2|# starkbar-forwarder-version:'
  files=()
  for directory in Sources Tests; do
    [[ -d "$root/$directory" ]] && files+=("${(@f)$(find "$root/$directory" -type f -name '*.swift' | sort)}")
  done
  [[ -f "$root/Package.swift" ]] && files+=("$root/Package.swift")
  [[ -d "$root/Scripts" ]] && files+=("${(@f)$(find "$root/Scripts" -type f \( -name '*.sh' -o -name '*.zsh' \) | sort)}")
  [[ -d "$root/Resources" ]] && files+=("${(@f)$(find "$root/Resources" -type f -name '*.sh' | sort)}")
  files=(${files:#})
  export STARKBAR_CHECK_ROOT="$root"
  (( ${#files} > 0 )) || return 0
  awk "$AWK_PROGRAM" "${files[@]}"
}

AWK_PROGRAM='
function allowed(line, text,   k) {
  for (k = 1; k <= exception_count; k++) {
    if (exception_file[k] == relative && exception_line[k] == line && index(text, exception_text[k]) == 1) return 1
  }
  return 0
}

function report(line, text) {
  if (allowed(line, text)) return
  printf "%s:%d: comentario proibido: %s\n", relative, line, text
  violations++
}

function scan_shell(   i, c, previous, tag) {
  if (heredoc_tag != "") {
    if ($0 == heredoc_tag) heredoc_tag = ""
    return
  }
  if (FNR == 1 && substr($0, 1, 2) == "#!") return
  for (i = 1; i <= length($0); i++) {
    c = substr($0, i, 1)
    if (quote == "\047") { if (c == "\047") quote = ""; continue }
    if (c == "\\") { i++; continue }
    if (quote == "\"") { if (c == "\"") quote = ""; continue }
    if (c == "\047" || c == "\"") { quote = c; continue }
    if (c == "#") {
      previous = (i > 1) ? substr($0, i - 1, 1) : " "
      if (previous ~ /[ \t;|&()]/) { report(FNR, substr($0, i)); return }
    }
  }
  if (match($0, /<<-?[\047"]?[A-Za-z_][A-Za-z_0-9]*[\047"]?/)) {
    tag = substr($0, RSTART, RLENGTH)
    gsub(/<<-?[\047"]?/, "", tag)
    gsub(/[\047"]$/, "", tag)
    heredoc_tag = tag
  }
}

function scan_swift(   i, c, two, top, hashes, j, closer, marker) {
  i = 1
  while (i <= length($0)) {
    c = substr($0, i, 1)
    two = substr($0, i, 2)
    if (block_depth > 0) {
      if (two == "/*") { block_depth++; i += 2 }
      else if (two == "*/") { block_depth--; i += 2 }
      else i++
      continue
    }
    top = (depth > 0) ? kind[depth] : "C"
    if (top == "C" || top == "I") {
      if (two == "//") { report(FNR, substr($0, i)); break }
      if (two == "/*") { report(FNR, substr($0, i)); block_depth = 1; i += 2; continue }
      if (c == "#" || c == "\"") {
        hashes = 0
        j = i
        while (substr($0, j, 1) == "#") { hashes++; j++ }
        if (substr($0, j, 1) == "\"") {
          depth++
          if (substr($0, j, 3) == "\"\"\"") { kind[depth] = "M"; j += 3 } else { kind[depth] = "S"; j += 1 }
          marks[depth] = sprintf("%" hashes "s", "")
          gsub(/ /, "#", marks[depth])
          i = j
          continue
        }
        i += hashes
        continue
      }
      if (top == "I") {
        if (c == "(") nesting[depth]++
        else if (c == ")") {
          if (nesting[depth] == 0) { depth--; i++; continue }
          nesting[depth]--
        }
      }
      i++
      continue
    }
    marker = marks[depth]
    closer = (top == "M") ? "\"\"\"" : "\""
    if (substr($0, i, length(closer) + length(marker)) == closer marker) {
      i += length(closer) + length(marker)
      depth--
      continue
    }
    if (c == "\\") {
      if (substr($0, i + 1, length(marker)) == marker) {
        if (substr($0, i + 1 + length(marker), 1) == "(") {
          depth++
          kind[depth] = "I"
          nesting[depth] = 0
          i += length(marker) + 2
          continue
        }
        i += 2 + length(marker)
        continue
      }
    }
    i++
  }
  if (depth > 0 && kind[depth] == "S") depth--
}

BEGIN {
  exception_count = split(ENVIRON["STARKBAR_COMMENT_EXCEPTIONS"], entries, "\n")
  for (k = 1; k <= exception_count; k++) {
    split(entries[k], fields, "|")
    exception_file[k] = fields[1]
    exception_line[k] = fields[2]
    exception_text[k] = fields[3]
  }
}

FNR == 1 {
  depth = 0
  block_depth = 0
  quote = ""
  heredoc_tag = ""
  relative = substr(FILENAME, length(ENVIRON["STARKBAR_CHECK_ROOT"]) + 2)
  language = (FILENAME ~ /\.swift$/) ? "swift" : "shell"
}

{
  if (language == "swift") scan_swift()
  else scan_shell()
}

END { exit(violations > 0 ? 1 : 0) }
'

command="${1:-}"
case "$command" in
  ""|-h|--help|help) usage; exit 0 ;;
esac
shift
case "$command" in
  build) cmd_build "$@" ;;
  run) cmd_run "$@" ;;
  package) cmd_package "$@" ;;
  simulate) cmd_simulate "$@" ;;
  renders) cmd_renders "$@" ;;
  capture) cmd_capture "$@" ;;
  check) cmd_check "$@" ;;
  icon) cmd_icon "$@" ;;
  *) usage_error "comando inválido: $command" ;;
esac
