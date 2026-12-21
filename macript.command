#!/bin/bash
# macript · manutenção do Mac em um clique
#
# Atualiza o macOS e os apps (App Store e Homebrew) e limpa caches, logs antigos e
# arquivos temporários, sem perguntas. A única coisa que ele pede é a senha do Mac, uma
# vez, logo no começo: sem ela, o macOS não instala as próprias atualizações.
#
# Uso:  dois cliques em macript.command (na Mesa, por exemplo)
#       ou, no Terminal:  bash macript.command [opções]
#
# Opções:
#   --diagnostico     mostra o que há para atualizar e limpar, sem mudar nada
#   --sem-reiniciar   deixa de fora as atualizações do macOS que reiniciam o Mac
#   --detalhes        mostra a saída completa dos comandos (ela sempre vai para o log)
#   --sem-cor         sem cores
#   --sim, -y         aceita por compatibilidade (o macript não faz perguntas)
#   --versao          mostra a versão
#   --ajuda, -h       mostra esta ajuda
#
# O macript nunca: instala uma versão nova do macOS (upgrade), esvazia a Lixeira, mexe
# em Documentos, Mesa, Downloads ou Fotos, muda ajustes do sistema ou guarda a senha.
# Os logs ficam em ~/Library/Logs/macript (os 10 mais recentes).
#
# Códigos de saída: 0 deu certo, 1 não deu certo, 2 opção desconhecida, 130 Ctrl+C.

# O rastreamento (bash -x) fica desligado: ele copiaria a senha para a tela e para o log.
# Para ver o que acontece, use --detalhes.
MACRIPT_XTRACE=0
case "$-" in *x*)
  set +x
  MACRIPT_XTRACE=1
  ;;
esac

# ============================================================ biblioteca ui.sh
# Padrão visual dos scripts de terminal (macOS e Linux, bash 3.2 ou mais novo), embutido aqui para o macript ser um arquivo só.
# Mudanças em relação ao padrão: ui_fail mostra o log como UI_LOG_SHOWN (com ~), quando existe;
# o log é opcional (com o disco cheio ou a pasta sem permissão, ui_init e ui_log seguem sem ele).
#
# Uso, num script:
#   . "$ROOT/scripts/lib/ui.sh"
#   ui_init "macript" "$HOME/Library/Logs/macript"
#   ui_banner "macript · manutenção do Mac" "versão 1.0.0 · macOS"
#   ui_step "Git"; ui_ok "git 2.43.0"
#   ui_run "Instalando as dependências" uv sync --locked || ui_fail "..." "o que fazer"
#   ui_result ok "Tudo pronto" "Tempo: 4 min 12 s."
#
# Variáveis que mudam o comportamento (o script pode ligar pelas opções):
#   UI_ASSUME_YES=1  responde "sim" às perguntas e não mostra menus
#   UI_VERBOSE=1     mostra a saída dos comandos na tela (sempre vai para o log)
#   UI_NO_COLOR=1    sem cores (também com NO_COLOR, ou sem terminal)
#   UI_ASCII=1       só ASCII (também quando o terminal não é UTF-8)
# shellcheck shell=bash

# ---------------------------------------------------------------- início

ui_init() {
  UI_NAME="$1"
  UI_LOG_FILE=""
  if [ -n "${2:-}" ]; then
    UI_LOG_FILE="$2/${UI_NAME}_$(date +%Y-%m-%d_%H-%M-%S).log"
    # Sem o log (disco cheio, pasta sem permissão), o script segue: o log é um extra.
    { mkdir -p "$2" && : >"$UI_LOG_FILE"; } 2>/dev/null || UI_LOG_FILE=""
  fi
  UI_START=$SECONDS
  UI_STEP=0
  UI_STEPS=0
  UI_CURRENT="início"
  UI_WARNINGS=""
  UI_WARN_COUNT=0
  UI_RUN_PID=""
  UI_TRAP=0
  : "${UI_ASSUME_YES:=0}" "${UI_VERBOSE:=0}" "${UI_NO_COLOR:=0}" "${UI_ASCII:=0}"

  UI_TTY=0
  [ -t 1 ] && UI_TTY=1
  UI_INTERACTIVE=0
  if [ -t 0 ] && [ "$UI_TTY" -eq 1 ] && [ "$UI_ASSUME_YES" -eq 0 ]; then
    UI_INTERACTIVE=1
  fi
  # Sem terminal (CI, redirecionado para arquivo), a saída dos comandos vai para a tela também.
  [ "$UI_TTY" -eq 0 ] && UI_VERBOSE=1

  local color=1
  [ "$UI_TTY" -eq 1 ] || color=0
  [ -z "${NO_COLOR:-}" ] || color=0
  [ "$UI_NO_COLOR" -eq 0 ] || color=0
  [ "${TERM:-dumb}" != "dumb" ] || color=0
  [ -z "${FORCE_COLOR:-}" ] || color=1
  if [ "$color" -eq 1 ]; then
    C_RESET=$'\033[0m' C_BOLD=$'\033[1m' C_DIM=$'\033[2m'
    C_RED=$'\033[31m' C_GREEN=$'\033[32m' C_YELLOW=$'\033[33m'
    C_BLUE=$'\033[34m' C_MAGENTA=$'\033[35m' C_CYAN=$'\033[36m'
  else
    C_RESET="" C_BOLD="" C_DIM="" C_RED="" C_GREEN="" C_YELLOW="" C_BLUE="" C_MAGENTA="" C_CYAN=""
  fi
  # Papéis das cores (os mesmos no Windows): marca, destaque, ok, aviso, erro, secundário.
  C_BRAND="$C_YELLOW" C_ACCENT="$C_CYAN" C_OK="$C_GREEN" C_WARN="$C_YELLOW" C_ERR="$C_RED"

  UI_UNICODE=0
  if [ "$UI_ASCII" -eq 0 ]; then
    case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
      *UTF-8* | *utf-8* | *UTF8* | *utf8*) UI_UNICODE=1 ;;
    esac
  fi
  if [ "$UI_UNICODE" -eq 1 ]; then
    G_OK="✓" G_WARN="!" G_ERR="✗" G_INFO="›" G_ARROW="→" G_DOT="•" G_BRAND="●" G_ASK="?"
    G_H="─" G_V="│" G_TL="╭" G_TR="╮" G_BL="╰" G_BR="╯" G_STEP="▍" G_FULL="━" G_EMPTY="─"
    UI_FRAMES="⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏"
    UI_GLYPH_W=1
  else
    G_OK="ok" G_WARN="!" G_ERR="x" G_INFO=">" G_ARROW="->" G_DOT="*" G_BRAND="*" G_ASK="?"
    G_H="-" G_V="|" G_TL="+" G_TR="+" G_BL="+" G_BR="+" G_STEP="|" G_FULL="#" G_EMPTY="-"
    UI_FRAMES="| / - \\"
    UI_GLYPH_W=2
  fi

  local cols=""
  if [ "$UI_TTY" -eq 1 ]; then
    cols="$(tput cols 2>/dev/null || true)"
  fi
  case "$cols" in '' | *[!0-9]*) cols="${COLUMNS:-80}" ;; esac
  case "$cols" in '' | *[!0-9]*) cols=80 ;; esac
  UI_WIDTH=$((cols - 2))
  [ "$UI_WIDTH" -le 78 ] || UI_WIDTH=78
  [ "$UI_WIDTH" -ge 48 ] || UI_WIDTH=48

  trap 'ui__restore' EXIT
  trap 'ui__interrupted' INT TERM
}

# Para no primeiro erro, com a caixa de erro do padrão (ui_on_error) dizendo a etapa e o log.
ui_trap_errors() {
  set -Eeuo pipefail
  UI_TRAP=1
  trap 'ui_on_error $? $LINENO' ERR
}

ui__restore() {
  ui__stop_run
  [ "$UI_TTY" -eq 1 ] && printf '\033[?25h'
  return 0
}

ui__interrupted() {
  ui__stop_run
  printf '\n'
  ui_log "Interrompido pelo usuário (Ctrl+C)."
  printf '  %s%s Interrompido.%s Nada ficou pela metade que uma nova execução não acerte.\n' "$C_WARN" "$G_WARN" "$C_RESET"
  exit 130
}

# ---------------------------------------------------------------- texto

ui_log() {
  [ -n "$UI_LOG_FILE" ] || return 0
  # Uma linha que não grava (disco cheio) não pode derrubar o script.
  { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*" >>"$UI_LOG_FILE"; } 2>/dev/null || true
}

# ui__repeat "─" 10
ui__repeat() {
  local out="" i=0
  while [ "$i" -lt "$2" ]; do
    out="$out$1"
    i=$((i + 1))
  done
  printf '%s' "$out"
}

# ui__len "texto"  ->  quantidade de caracteres, com ou sem locale UTF-8 (descarta os bytes de
# continuação do UTF-8, que não ocupam coluna)
ui__len() {
  local LC_ALL=C s="$1"
  s="${s//[$'\x80'-$'\xbf']/}"
  printf '%s' "${#s}"
}

# ui__pad "texto" largura  ->  o texto com espaços até a largura (em caracteres, não em bytes:
# o printf do bash conta bytes, e "Rápida" ficaria desalinhado)
ui__pad() {
  local n=$(($2 - $(ui__len "$1")))
  [ "$n" -ge 1 ] || n=1
  printf '%s%s' "$1" "$(ui__repeat " " "$n")"
}

# ui__wrap "texto" largura  ->  linhas quebradas nas palavras
ui__wrap() {
  printf '%s\n' "$1" | fold -s -w "$2" | sed 's/ *$//'
}

# ui__line cor símbolo texto  ->  "    ✓ texto", com as linhas seguintes alinhadas ao texto
ui__line() {
  local color="$1" glyph="$2" text="$3" first=1 line pad
  pad="$(ui__repeat " " $(($(ui__len "$glyph") + 5)))"
  while IFS= read -r line; do
    if [ "$first" -eq 1 ]; then
      printf '    %s%s%s %s\n' "$color" "$glyph" "$C_RESET" "$line"
      first=0
    else
      printf '%s%s\n' "$pad" "$line"
    fi
  done <<EOF
$(ui__wrap "$text" $((UI_WIDTH - $(ui__len "$glyph") - 6)))
EOF
}

ui_ok() {
  ui_log "ok: $1"
  ui__line "$C_OK" "$G_OK" "$1"
}
ui_info() {
  ui_log "$1"
  ui__line "$C_DIM" "$G_INFO" "$1"
}
ui_warn() {
  ui_log "aviso: $1"
  ui__line "$C_WARN" "$G_WARN" "$1"
  UI_WARNINGS="${UI_WARNINGS}$1"$'\n'
  UI_WARN_COUNT=$((UI_WARN_COUNT + 1))
}
ui_error() {
  ui_log "erro: $1"
  ui__line "$C_ERR" "$G_ERR" "$1"
}

# ui_kv "Projeto" "/caminho"  ->  par alinhado, sem símbolo
ui_kv() {
  ui_log "$1: $2"
  printf '  %s%s%s%s\n' "$C_DIM" "$(ui__pad "$1" 10)" "$C_RESET" "$2"
}

# ui_title "Pergunta ou seção"
ui_title() {
  ui_log "== $1"
  printf '\n  %s%s%s\n' "$C_BOLD" "$1" "$C_RESET"
}

# ---------------------------------------------------------------- caixas

# ui_box cor "título" "linha" ...  ->  caixa com bordas arredondadas (só ASCII sem UTF-8)
ui_box() {
  local color="$1" title="$2" inner=$((UI_WIDTH - 6)) line text
  shift 2
  if [ -n "$title" ]; then
    local rest=$((UI_WIDTH - $(ui__len "$title") - 7))
    [ "$rest" -ge 1 ] || rest=1
    printf '  %s%s%s %s%s%s %s%s%s\n' "$color" "$G_TL$G_H" "$C_RESET" "$C_BOLD" "$title" "$C_RESET" "$color" "$(ui__repeat "$G_H" "$rest")$G_TR" "$C_RESET"
  else
    printf '  %s%s%s\n' "$color" "$G_TL$(ui__repeat "$G_H" $((UI_WIDTH - 4)))$G_TR" "$C_RESET"
  fi
  for text in "$@"; do
    while IFS= read -r line; do
      printf '  %s%s%s %s%s %s%s%s\n' "$color" "$G_V" "$C_RESET" "$line" "$(ui__repeat " " $((inner - $(ui__len "$line"))))" "$color" "$G_V" "$C_RESET"
    done <<EOF
$(ui__wrap "$text" "$inner")
EOF
  done
  printf '  %s%s%s\n' "$color" "$G_BL$(ui__repeat "$G_H" $((UI_WIDTH - 4)))$G_BR" "$C_RESET"
}

# ui_banner "Título" "subtítulo"  ->  cabeçalho do script, com o símbolo da marca
ui_banner() {
  ui_log "$1 — $2"
  printf '\n'
  local inner=$((UI_WIDTH - 6)) title="$G_BRAND  $1"
  printf '  %s%s%s\n' "$C_DIM" "$G_TL$(ui__repeat "$G_H" $((UI_WIDTH - 4)))$G_TR" "$C_RESET"
  printf '  %s%s%s %s%s%s  %s%s%s%s %s%s%s\n' "$C_DIM" "$G_V" "$C_RESET" "$C_BRAND" "$G_BRAND" "$C_RESET" "$C_BOLD" "$1" "$C_RESET" \
    "$(ui__repeat " " $((inner - $(ui__len "$title"))))" "$C_DIM" "$G_V" "$C_RESET"
  local sub="   $2"
  printf '  %s%s%s %s%s%s%s %s%s%s\n' "$C_DIM" "$G_V" "$C_RESET" "$C_DIM" "$sub" "$C_RESET" "$(ui__repeat " " $((inner - $(ui__len "$sub"))))" "$C_DIM" "$G_V" "$C_RESET"
  printf '  %s%s%s\n' "$C_DIM" "$G_BL$(ui__repeat "$G_H" $((UI_WIDTH - 4)))$G_BR" "$C_RESET"
}

# ---------------------------------------------------------------- etapas

# ui_steps N  ->  quantas etapas a execução vai ter (para o "3/11" e a barra)
ui_steps() {
  UI_STEPS="$1"
  UI_STEP=0
}

# ui_step "Título"  ->  "▍ 3/11  Título ······························ ━━━━━━──────"
# A barra mostra a posição da etapa na execução; o fim é a caixa do resultado.
ui_step() {
  UI_STEP=$((UI_STEP + 1))
  UI_CURRENT="$1"
  ui_log "== [$UI_STEP/$UI_STEPS] $1"
  local total="$UI_STEPS" cells=12 filled left gap
  [ "$total" -ge "$UI_STEP" ] || total="$UI_STEP"
  filled=$((UI_STEP * cells / total))
  left="$G_STEP $UI_STEP/$total  $1"
  gap=$((UI_WIDTH - 2 - $(ui__len "$left") - cells))
  [ "$gap" -ge 2 ] || gap=2
  printf '\n  %s%s%s %s%s/%s%s  %s%s%s%s%s%s%s%s%s\n' \
    "$C_ACCENT" "$G_STEP" "$C_RESET" "$C_DIM" "$UI_STEP" "$total" "$C_RESET" "$C_BOLD" "$1" "$C_RESET" \
    "$(ui__repeat " " "$gap")" "$C_ACCENT" "$(ui__repeat "$G_FULL" "$filled")" "$C_DIM" "$(ui__repeat "$G_EMPTY" $((cells - filled)))" "$C_RESET"
}

# ---------------------------------------------------------------- comandos

# Comando rodando em segundo plano (com o indicador): sai junto se o script for interrompido.
ui__stop_run() {
  if [ -n "${UI_RUN_PID:-}" ]; then
    pkill -TERM -P "$UI_RUN_PID" 2>/dev/null || true
    kill "$UI_RUN_PID" 2>/dev/null || true
    UI_RUN_PID=""
    [ "$UI_TTY" -eq 0 ] || printf '\r\033[K'
  fi
}

# ui_run "Descrição" comando args...
# Roda o comando com a saída no log. No terminal, mostra um indicador girando com o tempo; com
# UI_VERBOSE (ou sem terminal), mostra a saída também. Se falhar, mostra as últimas linhas.
# Devolve o código de saída do comando (quem chama decide se é erro).
ui_run() {
  local desc="$1" code=0 mark errexit=0 started=$SECONDS
  shift
  ui_log "\$ $*"
  mark="$(ui__log_lines)"
  # Quem decide se a falha é erro é quem chamou: aqui, nem o trap de erro nem o set -e.
  case "$-" in *e*) errexit=1 ;; esac
  set +e
  trap - ERR
  if [ "$UI_VERBOSE" -eq 1 ] || [ "$UI_TTY" -eq 0 ]; then
    printf '    %s%s%s %s\n' "$C_ACCENT" "$G_INFO" "$C_RESET" "$desc"
    ui__exec "$@" 2>&1 | ui__tee_log | sed "s/^/      $C_DIM$G_V$C_RESET /"
    code=${PIPESTATUS[0]}
  else
    (
      trap - ERR INT TERM EXIT
      "$@"
    ) >>"${UI_LOG_FILE:-/dev/null}" 2>&1 </dev/null &
    UI_RUN_PID=$!
    local frames i=0 start=$SECONDS frame
    # shellcheck disable=SC2206
    frames=($UI_FRAMES)
    printf '\033[?25l'
    while kill -0 "$UI_RUN_PID" 2>/dev/null; do
      frame="${frames[$((i % ${#frames[@]}))]}"
      printf '\r\033[K    %s%s%s %s %s%ss%s' "$C_ACCENT" "$frame" "$C_RESET" "$desc" "$C_DIM" $((SECONDS - start)) "$C_RESET"
      i=$((i + 1))
      sleep 0.1
    done
    wait "$UI_RUN_PID"
    code=$?
    UI_RUN_PID=""
    printf '\r\033[K\033[?25h'
  fi
  local tail_text=""
  if [ "$code" -ne 0 ] && [ "$UI_VERBOSE" -eq 0 ] && [ "$UI_TTY" -eq 1 ]; then
    tail_text="$(ui__log_tail "$mark" 15)"
  fi
  ui_log "(código de saída $code)"
  [ "$errexit" -eq 0 ] || set -e
  [ "$UI_TRAP" -eq 0 ] || trap 'ui_on_error $? $LINENO' ERR
  if [ "$code" -ne 0 ]; then
    ui_error "$desc: falhou (código $code)"
    [ -z "$tail_text" ] || printf '%s\n' "$tail_text"
  else
    ui_done "$desc" $((SECONDS - started))
  fi
  return "$code"
}

# ui_done "Descrição" segundos  ->  "✓ Descrição · 12 s" (o tempo só aparece a partir de 2 s)
ui_done() {
  local took=""
  [ "${2:-0}" -lt 2 ] || took=" $G_DOT $(ui__duration "$2")"
  ui_log "ok: $1$took"
  printf '    %s%s%s %s%s%s%s\n' "$C_OK" "$G_OK" "$C_RESET" "$1" "$C_DIM" "$took" "$C_RESET"
}

# ui_run_live "Descrição" comando args...  ->  para instaladores que conversam com a pessoa
# (senha, "pressione Enter"): a saída vai direto para a tela, e o log registra só o resultado.
ui_run_live() {
  local desc="$1" code=0
  shift
  ui_log "\$ $* (interativo)"
  printf '    %s%s%s %s\n' "$C_ACCENT" "$G_ARROW" "$C_RESET" "$desc"
  ui__exec "$@" || code=$?
  printf '\n'
  ui_log "(código de saída $code)"
  [ "$code" -eq 0 ] || ui_error "$desc: falhou (código $code)"
  return "$code"
}

# Sem o trap de erro do script e sem parar no primeiro erro: quem decide é ui_run.
ui__exec() {
  (
    trap - ERR INT TERM EXIT
    set +e
    "$@"
  )
}

ui__tee_log() {
  if [ -n "$UI_LOG_FILE" ]; then tee -a "$UI_LOG_FILE"; else cat; fi
}

ui__log_lines() {
  if [ -n "$UI_LOG_FILE" ]; then wc -l <"$UI_LOG_FILE" | tr -d ' '; else echo 0; fi
}

# Últimas linhas que o comando escreveu no log (a partir da marca), recuadas.
ui__log_tail() {
  [ -n "$UI_LOG_FILE" ] || return 0
  local lines
  lines="$(tail -n +"$(($1 + 1))" "$UI_LOG_FILE" | tail -n "$2")"
  [ -n "$lines" ] || return 0
  printf '      %sÚltimas linhas:%s\n' "$C_DIM" "$C_RESET"
  printf '%s\n' "$lines" | cut -c1-$((UI_WIDTH - 10)) | sed "s/^/      $C_DIM$G_V$C_RESET /"
}

# ---------------------------------------------------------------- perguntas

# ui_confirm "Pergunta" [s|n]  ->  0 para sim. Sem terminal: sim só com UI_ASSUME_YES.
ui_confirm() {
  local question="$1" default="${2:-n}" answer hint
  if [ "$UI_ASSUME_YES" -eq 1 ]; then
    ui_log "$question -> sim (automático)"
    return 0
  fi
  if [ "$UI_INTERACTIVE" -eq 0 ]; then
    printf '    %s%s%s %s %snão (ninguém para responder; use --sim)%s\n' "$C_ACCENT" "$G_ASK" "$C_RESET" "$question" "$C_DIM" "$C_RESET"
    ui_log "$question -> não (sem terminal)"
    return 1
  fi
  if [ "$default" = "s" ]; then hint="S/n"; else hint="s/N"; fi
  while true; do
    printf '    %s%s%s %s %s[%s]%s ' "$C_ACCENT" "$G_ASK" "$C_RESET" "$question" "$C_DIM" "$hint" "$C_RESET"
    read -r answer || answer=""
    [ -n "$answer" ] || answer="$default"
    case "$answer" in
      s | S | sim | Sim | SIM | y | Y | yes | Yes)
        ui_log "$question -> sim"
        return 0
        ;;
      n | N | não | Não | nao | NAO | NÃO | no | No)
        ui_log "$question -> não"
        return 1
        ;;
    esac
    printf '      %sResponda s (sim) ou n (não).%s\n' "$C_DIM" "$C_RESET"
  done
}

# ui_menu "Pergunta" padrão "1|Título|descrição" "2|..." ...  ->  a escolha em UI_CHOICE.
# Sem terminal (ou com UI_ASSUME_YES), fica o padrão.
ui_menu() {
  local question="$1" default="$2" option key title desc keys="" answer
  shift 2
  UI_CHOICE="$default"
  [ "$UI_INTERACTIVE" -eq 1 ] || return 0
  ui_title "$question"
  printf '\n'
  for option in "$@"; do
    key="${option%%|*}"
    option="${option#*|}"
    title="${option%%|*}"
    desc="${option#*|}"
    keys="$keys $key "
    if [ "$key" = "$default" ]; then
      printf '    %s%s%s  %s%s%s%s %s· recomendado%s\n' "$C_ACCENT" "$key" "$C_RESET" "$C_BOLD" "$(ui__pad "$title" 15)" "$C_RESET" "$desc" "$C_ACCENT" "$C_RESET"
    else
      printf '    %s%s%s  %s%s%s%s\n' "$C_ACCENT" "$key" "$C_RESET" "$(ui__pad "$title" 15)" "$C_DIM" "$desc" "$C_RESET"
    fi
  done
  while true; do
    printf '\n  %sEscolha [%s]%s %s ' "$C_BOLD" "$default" "$C_RESET" "$G_INFO"
    read -r answer || answer=""
    [ -n "$answer" ] || answer="$default"
    case "$keys" in
      *" $answer "*)
        UI_CHOICE="$answer"
        ui_log "$question -> $answer"
        return 0
        ;;
    esac
    printf '  %sOpção inválida. Digite um dos números da lista.%s\n' "$C_DIM" "$C_RESET"
  done
}

# ---------------------------------------------------------------- resumo

# ui_plan_row ação "Componente" "detalhe"  ->  linha do "O que vai acontecer"
# ações: ok (já está pronto), install, update, run (vai rodar), skip (fica de fora), ask (pergunta)
ui_plan_row() {
  local action="$1" name="$2" detail="$3" glyph color
  case "$action" in
    ok) glyph="$G_OK" color="$C_OK" ;;
    install) glyph="+" color="$C_ACCENT" ;;
    update) glyph="$G_ARROW" color="$C_ACCENT" ;;
    run) glyph="$G_DOT" color="$C_ACCENT" ;;
    ask) glyph="$G_ASK" color="$C_ACCENT" ;;
    warn) glyph="$G_WARN" color="$C_WARN" ;;
    *) glyph="-" color="$C_DIM" ;;
  esac
  ui_log "plano: [$action] $name — $detail"
  printf '    %s%s%s%s%s%s%s\n' "$color" "$(ui__pad "$glyph" $((UI_GLYPH_W + 1)))" "$C_RESET" "$(ui__pad "$name" 19)" "$C_DIM" "$detail" "$C_RESET"
}

# ui__fit "texto" largura  ->  o texto, ou "…" + o final dele, para caber na largura
ui__fit() {
  local text="$1" max="$2" len
  len="$(ui__len "$text")"
  if [ "$len" -le "$max" ]; then
    printf '%s' "$text"
  elif [ "$UI_UNICODE" -eq 1 ]; then
    printf '…%s' "${text:$((len - max + 1))}"
  else
    printf '...%s' "${text:$((len - max + 3))}"
  fi
}

# ui_row "Componente" "valor" "situação" cor  ->  linha da tabela do resumo
ui_row() {
  ui_log "resumo: $1 | $2 | $3"
  printf '    %s%s%s%s%s\n' "$(ui__pad "$1" 17)" "$(ui__pad "$(ui__fit "$2" 24)" 26)" "${4:-$C_OK}" "$3" "$C_RESET"
}

# ui__duration segundos  ->  "38 s", "4 min 12 s"
ui__duration() {
  if [ "$1" -ge 60 ]; then
    printf '%s min %s s' $(($1 / 60)) $(($1 % 60))
  else
    printf '%s s' "$1"
  fi
}

# Duração desde o início da execução.
ui_elapsed() {
  ui__duration $((SECONDS - UI_START))
}

# ui_warnings  ->  os avisos da execução, de novo, no fim
ui_warnings() {
  [ "$UI_WARN_COUNT" -gt 0 ] || return 0
  printf '\n  %sAvisos (%s)%s\n' "$C_WARN" "$UI_WARN_COUNT" "$C_RESET"
  local line
  while IFS= read -r line; do
    [ -n "$line" ] && ui__line "$C_WARN" "$G_WARN" "$line"
  done <<EOF
$UI_WARNINGS
EOF
  return 0
}

# ui_result ok|warn|error "Título" "linha" ...  ->  a caixa final
ui_result() {
  local kind="$1" title="$2" color glyph
  shift 2
  case "$kind" in
    ok) color="$C_OK" glyph="$G_OK" ;;
    warn) color="$C_WARN" glyph="$G_WARN" ;;
    *) color="$C_ERR" glyph="$G_ERR" ;;
  esac
  ui_log "== $title: $*"
  printf '\n'
  ui_box "$color" "$glyph $title" "$@"
}

# ui_fail "o que deu errado" "o que fazer"  ->  caixa de erro, log e sai com código 1
ui_fail() {
  ui__stop_run
  ui_result error "Não deu certo" "$1"
  if [ -n "${2:-}" ]; then
    printf '  %sO que fazer:%s\n' "$C_BOLD" "$C_RESET"
    ui__line "$C_ACCENT" "$G_ARROW" "$2"
  fi
  [ -z "$UI_LOG_FILE" ] || ui_kv "Log" "${UI_LOG_SHOWN:-$UI_LOG_FILE}"
  printf '\n'
  exit 1
}

# Trap de erro para comandos fora do ui_run: diz a etapa, a linha e onde está o log.
ui_on_error() {
  local code="$1" line="$2"
  # Com set -E, o trap também roda dentro de $(...): lá, só repassa o código.
  if [ "${BASH_SUBSHELL:-0}" -gt 0 ]; then
    exit "$code"
  fi
  ui_fail "A etapa \"$UI_CURRENT\" falhou (código $code, linha $line)." "Veja as mensagens acima e o log; depois, rode de novo: o que já ficou pronto é mantido."
}

# ---------------------------------------------------------------- versões

# ui_version "texto com 1.2.3"  ->  "1.2.3" (ou "1.2", quando só há dois números)
ui_version() {
  local re='([0-9]+)\.([0-9]+)(\.([0-9]+))?'
  if [[ "$1" =~ $re ]]; then
    echo "${BASH_REMATCH[1]}.${BASH_REMATCH[2]}${BASH_REMATCH[3]}"
  fi
}

# ui_version_ge A B  ->  verdadeiro se A >= B (X.Y.Z)
ui_version_ge() {
  local a1 a2 a3 b1 b2 b3
  IFS=. read -r a1 a2 a3 <<<"$1"
  IFS=. read -r b1 b2 b3 <<<"$2"
  a1=${a1:-0} a2=${a2:-0} a3=${a3:-0} b1=${b1:-0} b2=${b2:-0} b3=${b3:-0}
  if [ "$a1" -ne "$b1" ]; then
    [ "$a1" -gt "$b1" ]
    return
  fi
  if [ "$a2" -ne "$b2" ]; then
    [ "$a2" -gt "$b2" ]
    return
  fi
  [ "$a3" -ge "$b3" ]
}

ui_has() { command -v "$1" >/dev/null 2>&1; }

# ============================================================ extensões do padrão (macript)
# Duas peças que a biblioteca não tem, no mesmo visual: a senha (sem eco) e o comando em
# primeiro plano. Comandos com sudo rodam em primeiro plano para o Ctrl+C chegar neles: um
# comando em segundo plano ignora o Ctrl+C, e uma instalação do macOS que continuasse
# sozinha poderia reiniciar o Mac depois de a pessoa ter cancelado.

# ui_secret "Pergunta" [segundos]  ->  a resposta em UI_SECRET (sem eco na tela, nunca no log).
# Devolve 1 sem terminal, quando o tempo acaba ou com Enter vazio.
ui_secret() {
  local question="$1" limit="${2:-0}" answer=""
  UI_SECRET=""
  [ "$UI_INTERACTIVE" -eq 1 ] || return 1
  printf '    %s%s%s %s %s%s%s ' "$C_ACCENT" "$G_ASK" "$C_RESET" "$question" "$C_DIM" "$G_INFO" "$C_RESET"
  if [ "$limit" -gt 0 ]; then
    IFS= read -r -s -t "$limit" answer || answer=""
  else
    IFS= read -r -s answer || answer=""
  fi
  printf '\n'
  [ -n "$answer" ] || return 1
  UI_SECRET="$answer"
  answer=""
  return 0
}

# Indicador girando em segundo plano, com o tempo em minutos e segundos.
ui__spin() {
  trap - ERR INT TERM EXIT
  set +e
  local frames i=0 start=$SECONDS frame
  # shellcheck disable=SC2206
  frames=($UI_FRAMES)
  printf '\033[?25l'
  while :; do
    frame="${frames[$((i % ${#frames[@]}))]}"
    printf '\r\033[K    %s%s%s %s %s%s%s' "$C_ACCENT" "$frame" "$C_RESET" "$1" "$C_DIM" "$(ui__duration $((SECONDS - start)))" "$C_RESET"
    i=$((i + 1))
    sleep 0.1
  done
}

ui__stop_spin() {
  [ -n "${UI_RUN_PID:-}" ] || return 0
  # Primeiro o indicador, depois o sleep dele: assim ninguém anuncia "Terminated" na tela.
  {
    kill "$UI_RUN_PID"
    pkill -TERM -P "$UI_RUN_PID"
    wait "$UI_RUN_PID"
  } 2>/dev/null || true
  UI_RUN_PID=""
  [ "$UI_TTY" -eq 0 ] || printf '\r\033[K\033[?25h'
}

# ui_run_fg "Descrição" comando args...  ->  como ui_run, com o comando em primeiro plano.
ui_run_fg() {
  local desc="$1" code=0 mark errexit=0 started=$SECONDS
  shift
  ui_log "\$ $* (primeiro plano)"
  mark="$(ui__log_lines)"
  case "$-" in *e*) errexit=1 ;; esac
  set +e
  trap - ERR
  if [ "$UI_VERBOSE" -eq 1 ] || [ "$UI_TTY" -eq 0 ]; then
    printf '    %s%s%s %s\n' "$C_ACCENT" "$G_INFO" "$C_RESET" "$desc"
    ui__exec "$@" 2>&1 </dev/null | ui__tee_log | sed "s/^/      $C_DIM$G_V$C_RESET /"
    code=${PIPESTATUS[0]}
  else
    ui__spin "$desc" 2>/dev/null &
    UI_RUN_PID=$!
    # O redirecionamento fica no subprocesso, não na chamada de função: se o Ctrl+C chegar,
    # o aviso de interrupção sai na tela, e não no log.
    (
      trap - ERR INT TERM EXIT
      set +e
      "$@"
    ) >>"${UI_LOG_FILE:-/dev/null}" 2>&1 </dev/null
    code=$?
    ui__stop_spin
  fi
  local tail_text=""
  if [ "$code" -ne 0 ] && [ "$UI_VERBOSE" -eq 0 ] && [ "$UI_TTY" -eq 1 ]; then
    tail_text="$(ui__log_tail "$mark" 15)"
  fi
  ui_log "(código de saída $code)"
  [ "$errexit" -eq 0 ] || set -e
  [ "$UI_TRAP" -eq 0 ] || trap 'ui_on_error $? $LINENO' ERR
  if [ "$code" -ne 0 ]; then
    ui_error "$desc: falhou (código $code)"
    [ -z "$tail_text" ] || printf '%s\n' "$tail_text"
  else
    ui_done "$desc" $((SECONDS - started))
  fi
  return "$code"
}

# fg_timeout segundos comando args...  ->  roda o comando em primeiro plano (o Ctrl+C continua
# chegando nele), com um vigia que o encerra se passar do limite. Devolve 124 quando o tempo
# acaba. O vigia confere a cada segundo se quem o chamou ainda existe: depois de um Ctrl+C,
# ele sai sozinho em vez de ficar dormindo horas. No fim do prazo, TERM em tudo; quem não
# saiu em 5 s leva KILL, menos o sudo (o KILL não passa para o comando que roda como root, e
# o sudo perderia o comando de vista: ele recebe outro TERM, que repassa).
fg_timeout() {
  local limit="$1" me wd code=0 mark
  shift
  me="$(exec /bin/sh -c 'echo $PPID')"
  mark="${WORK:-/tmp}/tempo-esgotado.$me"
  (
    trap - ERR INT TERM EXIT
    set +e
    t=0
    while [ "$t" -lt "$limit" ]; do
      sleep 1
      kill -0 "$me" 2>/dev/null || exit 0
      t=$((t + 1))
    done
    echo "(tempo esgotado: $limit s)"
    { : >"$mark"; } 2>/dev/null
    self="$(exec /bin/sh -c 'echo $PPID')"
    for p in $(pgrep -P "$me"); do
      [ "$p" = "$self" ] || kill -TERM "$p" 2>/dev/null
    done
    sleep 5
    for p in $(pgrep -P "$me"); do
      [ "$p" != "$self" ] || continue
      case "$("$PS" -p "$p" -o comm= 2>/dev/null)" in
        *sudo) kill -TERM "$p" 2>/dev/null ;;
        *) kill -KILL "$p" 2>/dev/null ;;
      esac
    done
  ) </dev/null &
  wd=$!
  "$@" || code=$?
  {
    pkill -TERM -P "$wd"
    kill "$wd"
    wait "$wd"
  } 2>/dev/null
  if [ -e "$mark" ]; then
    rm -f "$mark" 2>/dev/null
    [ "$code" -eq 0 ] || return 124
  fi
  return "$code"
}

# ============================================================ macript

MACRIPT_VERSION="1.0.1"

# PATH só com as pastas do sistema: as ferramentas são sempre as da Apple (BSD), mesmo com
# versões GNU instaladas pelo Homebrew. O Homebrew e o mas são chamados pelo caminho completo.
PATH="/usr/bin:/bin:/usr/sbin:/sbin"
export PATH

# Programas do sistema pelo caminho completo (principalmente os que rodam com sudo).
UNAME=/usr/bin/uname
ID=/usr/bin/id
SUDO=/usr/bin/sudo
SWUPDATE=/usr/sbin/softwareupdate
SW_VERS=/usr/bin/sw_vers
SYSCTL=/usr/sbin/sysctl
PMSET=/usr/bin/pmset
CAFFEINATE=/usr/bin/caffeinate
OSASCRIPT=/usr/bin/osascript
DSCACHEUTIL=/usr/bin/dscacheutil
KILLALL=/usr/bin/killall
QLMANAGE=/usr/bin/qlmanage
XCODE_SELECT=/usr/bin/xcode-select
XCRUN=/usr/bin/xcrun
CURL=/usr/bin/curl
GETCONF=/usr/bin/getconf
LSAPPINFO=/usr/bin/lsappinfo
PS=/bin/ps
BREW_CANDIDATES="/opt/homebrew/bin/brew /usr/local/bin/brew"
MAS_CANDIDATES="/opt/homebrew/bin/mas /usr/local/bin/mas /opt/local/bin/mas"

# Pastas de cache que ficam como estão: sincronização do iCloud, contas, Casa, Buscar e
# downloads em andamento (apagar não libera nada que valha e pode deslogar ou ressincronizar).
# E ferramentas que guardam em Caches o que não é cache: ambientes do Poetry, navegadores do
# Playwright, o Cypress e os índices das IDEs da JetBrains (apagar quebra projetos ou obriga a
# baixar e indexar tudo de novo).
CACHE_KEEP="CloudKit FamilyCircle Homebrew macript com.apple.akd com.apple.bird com.apple.cloudd com.apple.containermanagerd com.apple.HomeKit com.apple.homed com.apple.nsurlsessiond pypoetry ms-playwright Cypress JetBrains"

# Limites de tempo (segundos) para as instalações: um softwareupdate travado não pode deixar o
# Mac acordado e o sudo aberto para sempre.
QUICK_TIMEOUT=3600
RESTART_TIMEOUT=10800
BREW_TIMEOUT=7200
MAS_TIMEOUT=3600

# Abaixo disto (em KB), a limpeza vem antes das atualizações; abaixo do segundo, o log para.
LOW_SPACE_KB=5242880
NO_LOG_KB=204800

# ------------------------------------------------------------ opções

MODE="completo"
NO_RESTART=0

show_help() {
  awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "$0"
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --diagnostico | --diagnóstico) MODE="diagnostico" ;;
    --sem-reiniciar) NO_RESTART=1 ;;
    --detalhes) UI_VERBOSE=1 ;;
    --sem-cor) UI_NO_COLOR=1 ;;
    --sim | -y) ;;
    --versao | --versão)
      echo "macript $MACRIPT_VERSION"
      exit 0
      ;;
    --ajuda | -h | --help)
      show_help
      exit 0
      ;;
    *)
      printf 'Opção desconhecida: %s\n\n' "$1" >&2
      show_help >&2
      exit 2
      ;;
  esac
  shift
done

# ------------------------------------------------------------ utilidades

is_int() {
  case "${1:-}" in '' | *[!0-9]*) return 1 ;; esac
  return 0
}

macos_name() {
  case "$1" in
    11) echo "Big Sur" ;;
    12) echo "Monterey" ;;
    13) echo "Ventura" ;;
    14) echo "Sonoma" ;;
    15) echo "Sequoia" ;;
    26) echo "Tahoe" ;;
    27) echo "Golden Gate" ;;
    *) echo "" ;;
  esac
}

# human_kb 3565158  ->  "3,4 GB"
human_kb() {
  LC_ALL=C awk -v k="${1:-0}" -v short="${2:-}" 'BEGIN {
    if (k < 0) printf "?"
    else if (k >= 1048576) printf "%.1f GB", k / 1048576
    else if (k >= 1024) printf "%d MB", k / 1024
    else if (short != "") printf "< 1 MB"
    else printf "menos de 1 MB"
  }' | tr '.' ','
}

# Espaço livre no disco da pasta pessoal (no macOS, o volume de dados), em KB.
free_kb() {
  local target="${HOME:-/}"
  [ -d "$target" ] || target=/
  { df -Pk "$target" 2>/dev/null || true; } | awk 'NR == 2 { print $4 + 0; found = 1 } END { if (!found) print -1 }'
}

# du_kb pasta...  ->  soma do tamanho das pastas, em KB (pastas protegidas pelo macOS contam
# só o que dá para ler, igual antes e depois)
du_kb() {
  local total=0 p s
  for p in "$@"; do
    if [ -z "$p" ] || [ ! -d "$p" ]; then
      continue
    fi
    s="$({ du -sk "$p" 2>/dev/null || true; } | awk '{ s = $1 } END { print s + 0 }')"
    is_int "$s" || s=0
    total=$((total + s))
  done
  echo "$total"
}

# fit_end "texto" largura  ->  o texto, ou o começo dele + "…", para caber na largura
fit_end() {
  local text="$1" max="$2"
  if [ "$(ui__len "$text")" -le "$max" ]; then
    printf '%s' "$text"
  elif [ "$UI_UNICODE" -eq 1 ]; then
    printf '%s…' "${text:0:$((max - 1))}"
  else
    printf '%s...' "${text:0:$((max - 3))}"
  fi
}

# plural 3 "pacote" "pacotes"  ->  "3 pacotes"
plural() {
  if [ "$1" -eq 1 ]; then echo "1 $2"; else echo "$1 $3"; fi
}

count_lines() {
  awk 'NF { n++ } END { print n + 0 }' "$1" 2>/dev/null || echo 0
}

# short_list arquivo  ->  "git, node e mais 3"
short_list() {
  awk 'NF { a[n++] = $0 } END {
    for (i = 0; i < n && i < 2; i++) printf "%s%s", (i ? ", " : ""), a[i]
    if (n > 2) printf " e mais %d", n - 2
  }' "$1" 2>/dev/null || true
}

# Roda um comando com limite de tempo (para consultas que às vezes travam). Usa o mesmo vigia
# das instalações: o comando fica em primeiro plano, e um Ctrl+C com --detalhes não deixa um
# brew update rodando sozinho em segundo plano.
with_timeout() { fg_timeout "$@"; }

notify() {
  [ -x "$OSASCRIPT" ] || return 0
  "$OSASCRIPT" -e 'on run argv' \
    -e 'display notification (item 1 of argv) with title "macript" sound name "Glass"' \
    -e 'end run' "$1" >/dev/null 2>&1 || true
}

# A pasta é de verdade (não um atalho) e fica numa área que o macript pode limpar.
safe_dir() {
  local p="${1:-}"
  if [ -z "$p" ] || [ ! -d "$p" ] || [ -L "$p" ]; then
    return 1
  fi
  case "$p" in */../* | */.. | */./* | */.) return 1 ;; esac
  case "$p" in
    "$HOME"/Library/?*) return 0 ;;
    /var/folders/?*/T | /private/var/folders/?*/T) return 0 ;;
  esac
  return 1
}

keep_cache() {
  local k
  for k in $CACHE_KEEP; do
    [ "$1" != "$k" ] || return 0
  done
  case "$1" in com.apple.findmy* | com.apple.icloud* | com.apple.CloudDocs*) return 0 ;; esac
  # Cache de um app aberto agora (a pasta tem o nome do app, como com.spotify.client).
  case " $RUNNING_IDS " in *" $1 "*) return 0 ;; esac
  return 1
}

# Identificadores dos apps abertos agora (com.apple.Safari ...), separados por espaço.
RUNNING_IDS=""
running_ids() {
  [ -x "$LSAPPINFO" ] || return 0
  { "$LSAPPINFO" list 2>/dev/null || true; } | sed -n 's/.*bundleID="\([^"]*\)".*/\1/p' | tr '\n' ' '
}

# O PID da trava ainda é do mesmo processo que a criou (e não de outro programa que herdou o
# número depois de um desligamento forçado): confere também a hora em que ele começou. Em UTC
# e em inglês, para o horário de verão ou outro idioma não mudarem o texto no meio do caminho.
proc_start() { TZ=UTC LC_ALL=C "$PS" -p "$1" -o lstart= 2>/dev/null || true; }

home_ok() {
  HOME="${HOME%/}"
  case "${HOME:-}" in /?*) ;; *) return 1 ;; esac
  [ -d "$HOME" ] && [ -O "$HOME" ]
}

# ------------------------------------------------------------ início, trava e saída

TMP_BASE="${TMPDIR:-/tmp}"
TMP_BASE="${TMP_BASE%/}"
LOCK_DIR="$TMP_BASE/macript.lock"
LOCK_TAKEN=0
WORK=""
KEEPALIVE_PID=""
CAFF_PID=""
HAVE_ADMIN=0
MAC_PW=""
UI_SECRET=""

lock_write() {
  { printf '%s\n%s\n' "$$" "$(proc_start $$)" >"$LOCK_DIR/pid"; } 2>/dev/null || true
  LOCK_TAKEN=1
}

take_lock() {
  local other started
  if mkdir "$LOCK_DIR" 2>/dev/null; then
    lock_write
    return 0
  fi
  other="$(sed -n 1p "$LOCK_DIR/pid" 2>/dev/null || true)"
  started="$(sed -n 2p "$LOCK_DIR/pid" 2>/dev/null || true)"
  if is_int "$other" && kill -0 "$other" 2>/dev/null; then
    if [ -z "$started" ] || [ "$(proc_start "$other")" = "$started" ]; then
      return 1
    fi
  fi
  rm -f "$LOCK_DIR/pid" 2>/dev/null || true
  rmdir "$LOCK_DIR" 2>/dev/null || true
  if mkdir "$LOCK_DIR" 2>/dev/null; then
    lock_write
    return 0
  fi
  return 1
}

# Na saída (normal, erro ou Ctrl+C): a senha some da memória, o sudo é encerrado e nada
# do macript fica para trás.
macript_cleanup() {
  trap - ERR
  set +eE
  MAC_PW=""
  UI_SECRET=""
  if [ -n "$KEEPALIVE_PID" ]; then
    {
      pkill -TERM -P "$KEEPALIVE_PID"
      kill "$KEEPALIVE_PID"
    } 2>/dev/null
  fi
  [ -z "$CAFF_PID" ] || kill "$CAFF_PID" 2>/dev/null
  [ "$HAVE_ADMIN" -eq 0 ] || "$SUDO" -k 2>/dev/null
  if [ "$LOCK_TAKEN" -eq 1 ]; then
    rm -f "$LOCK_DIR/pid" 2>/dev/null
    rmdir "$LOCK_DIR" 2>/dev/null
  fi
  case "$WORK" in */macript.??????) rm -rf "$WORK" 2>/dev/null ;; esac
  [ ! -t 0 ] || stty echo 2>/dev/null
  ui__restore
  return 0
}

# Fim: o caminho do log e, com alguém no terminal, Enter para fechar a janela.
finish() {
  if [ -n "$UI_LOG_FILE" ]; then
    ui_kv "Log" "$LOG_SHOWN"
  fi
  if [ "$UI_INTERACTIVE" -eq 1 ] && [ "${1:-}" != "sem-pausa" ]; then
    printf '\n  %sPressione Enter para fechar.%s ' "$C_DIM" "$C_RESET"
    read -r _ || true
  fi
  printf '\n'
  exit 0
}

rotate_logs() {
  [ -n "$UI_LOG_FILE" ] || return 0
  # shellcheck disable=SC2012
  { ls -1t "$LOG_DIR"/macript_*.log 2>/dev/null || true; } | tail -n +11 | while IFS= read -r old; do
    rm -f "$old"
  done
  return 0
}

# ------------------------------------------------------------ senha

get_admin() {
  local tries=0
  local groups
  groups=" $("$ID" -Gn "$MAC_USER" 2>/dev/null || true) "
  case "$groups" in
    *" admin "*) ;;
    *)
      ui_info "Sua conta não é de administrador: o macript faz o que dispensa senha (Homebrew e limpeza)."
      return 0
      ;;
  esac
  ui_title "Senha"
  ui_info "O macOS só instala as atualizações dele e as da App Store com a senha do Mac. É a única pergunta do macript: a senha fica só na memória e some no fim."
  while [ "$tries" -lt 3 ]; do
    if ! ui_secret "Senha do Mac (não aparece ao digitar)" 180; then
      if [ "$UI_INTERACTIVE" -eq 1 ]; then
        ui_warn "Sem senha: o macript atualiza o Homebrew e faz a limpeza; o macOS e a App Store ficam para depois. Para fazer tudo, rode de novo e digite a senha."
      else
        ui_warn "Ninguém no terminal para digitar a senha: o macOS e a App Store ficam para depois. Dê dois cliques no macript.command para fazer tudo."
      fi
      return 0
    fi
    "$SUDO" -k 2>/dev/null || true
    if printf '%s\n' "$UI_SECRET" | "$SUDO" -S -p '' -v >/dev/null 2>&1; then
      HAVE_ADMIN=1
      # No Apple Silicon, o softwareupdate pede a senha de novo para instalar o macOS
      # (--stdinpass); no Intel, o sudo basta e a senha sai da memória agora.
      if [ "$ARM" -eq 1 ]; then
        MAC_PW="$UI_SECRET"
      fi
      UI_SECRET=""
      ui_ok "Senha confirmada. Pode sair de perto: daqui em diante é tudo automático."
      start_keepalive
      return 0
    fi
    UI_SECRET=""
    tries=$((tries + 1))
    if [ "$tries" -lt 3 ]; then
      ui_error "Senha incorreta. Tente de novo."
    fi
  done
  ui_warn "Três tentativas sem acerto: sigo sem a senha. O macOS e a App Store ficam para depois."
  return 0
}

# Mantém o sudo válido enquanto o macript roda (o padrão do macOS expira em 5 minutos).
start_keepalive() {
  (
    trap - ERR INT TERM EXIT
    set +e
    MAC_PW=""
    while kill -0 "$MAIN_PID" 2>/dev/null; do
      "$SUDO" -n -v >/dev/null 2>&1 || exit 0
      sleep 50
    done
  ) </dev/null >/dev/null 2>&1 &
  KEEPALIVE_PID=$!
}

# ------------------------------------------------------------ verificação

net_check() {
  "$CURL" -fsS -m 8 -o /dev/null https://www.apple.com/library/test/success.html ||
    "$CURL" -fsS -m 8 -o /dev/null https://swscan.apple.com/
}

apple_list() {
  local code=0
  with_timeout 300 "$SWUPDATE" --list --include-config-data >"$WORK/apple.txt" 2>&1 || code=$?
  tr '\t' ' ' <"$WORK/apple.txt"
  return "$code"
}

# Saída do softwareupdate -> uma linha por atualização: rótulo|título|versão|reinicia (0/1).
apple_tsv() {
  awk '
    function flush() { if (label != "") print label "|" title "|" version "|" restart }
    /^\* Label: / { flush(); label = substr($0, 10); title = ""; version = ""; restart = 0; next }
    /Title: / && label != "" {
      t = $0; sub(/^.*Title: /, "", t); sub(/, (Version|Size|Recommended|Action): .*$/, "", t); title = t
      if ($0 ~ /Version: /) { v = $0; sub(/^.*Version: /, "", v); sub(/,.*$/, "", v); version = v }
      if ($0 ~ /Action: (restart|shut down)/) restart = 1
      next
    }
    END { flush() }
  ' "$WORK/apple.txt"
}

apple_display() {
  case "$1" in
    XProtect*) echo "XProtect" ;;
    "Command Line Tools"*) echo "Command Line Tools${2:+ $2}" ;;
    *"$2"*) echo "$1" ;;
    *) echo "$1 $2" ;;
  esac
}

QUICK_LABELS=()
RESTART_LABELS=()
QUICK_NAMES=""
QUICK_COUNT=0
QUICK_NAME_COUNT=0
RESTART_COUNT=0
OS_TARGET=""
OS_TARGET_TITLE=""
UPGRADE_TITLE=""

apple_parse() {
  local label title version restart major name
  apple_tsv >"$WORK/apple.tsv" || true
  while IFS='|' read -r label title version restart; do
    [ -n "$label" ] || continue
    major="${version%%.*}"
    major="${major%% *}"
    case "$title" in
      macOS*)
        # Versão nova do macOS (upgrade, de 26 para 27): fica de fora. Só atualizações
        # da versão instalada entram, como a Apple faz no automático.
        if is_int "$major" && [ "$OS_MAJOR" -gt 0 ] && [ "$major" -gt "$OS_MAJOR" ]; then
          UPGRADE_TITLE="$title"
          continue
        fi
        OS_TARGET="$version"
        OS_TARGET_TITLE="$title"
        ;;
    esac
    if [ "$restart" = "1" ]; then
      RESTART_LABELS+=("$label")
      RESTART_COUNT=$((RESTART_COUNT + 1))
      [ -n "$OS_TARGET_TITLE" ] || OS_TARGET_TITLE="$(apple_display "$title" "$version")"
    else
      QUICK_LABELS+=("$label")
      QUICK_COUNT=$((QUICK_COUNT + 1))
      name="$(apple_display "$title" "$version")"
      case ", $QUICK_NAMES, " in
        *", $name, "*) ;;
        *)
          QUICK_NAMES="${QUICK_NAMES:+$QUICK_NAMES, }$name"
          QUICK_NAME_COUNT=$((QUICK_NAME_COUNT + 1))
          ;;
      esac
    fi
  done <"$WORK/apple.tsv"
  return 0
}

brew_find() {
  local p
  for p in $BREW_CANDIDATES; do
    if [ -x "$p" ]; then
      BREW="$p"
      return 0
    fi
  done
  return 1
}

brew_writable() {
  [ -n "$BREW_PREFIX" ] || return 1
  if [ -d "$BREW_PREFIX/Cellar" ]; then
    [ -w "$BREW_PREFIX/Cellar" ]
  else
    [ -w "$BREW_PREFIX" ]
  fi
}

brew_update() { with_timeout 900 "$BREW" update; }

brew_outdated() {
  local code=0
  with_timeout 180 "$BREW" outdated --quiet >"$WORK/brew.txt" 2>"$WORK/brew.err" || code=$?
  cat "$WORK/brew.txt" "$WORK/brew.err" 2>/dev/null
  return "$code"
}

mas_find() {
  local p
  if [ -n "$BREW_PREFIX" ] && [ -x "$BREW_PREFIX/bin/mas" ]; then
    MAS="$BREW_PREFIX/bin/mas"
    return 0
  fi
  for p in $MAS_CANDIDATES; do
    if [ -x "$p" ]; then
      MAS="$p"
      return 0
    fi
  done
  return 1
}

mas_outdated() {
  local code=0
  with_timeout 180 "$MAS" outdated >"$WORK/mas.raw" 2>&1 || code=$?
  cat "$WORK/mas.raw"
  # Só as linhas de app ("409183694  Keynote  (14.2 -> 14.3)"), com o nome.
  awk 'NF && $1 ~ /^[0-9]+$/ { $1 = ""; sub(/^ +/, ""); sub(/ +\(.*$/, ""); print }' "$WORK/mas.raw" >"$WORK/mas.txt" 2>/dev/null || true
  return "$code"
}

power_check() {
  local out pct
  out="$("$PMSET" -g batt 2>/dev/null || true)"
  ON_BATTERY=0
  case "$out" in *"Battery Power"*) ON_BATTERY=1 ;; esac
  pct="$(printf '%s\n' "$out" | grep -Eo '[0-9]+%' | head -n 1 | tr -d '%' || true)"
  BATTERY_PCT="${pct:-}"
  is_int "$BATTERY_PCT" || BATTERY_PCT=100
}

# ------------------------------------------------------------ atualizações

# A senha vai para o softwareupdate por um cano (printf é interno do bash: não aparece na
# lista de processos nem passa por arquivo). Sem pipefail aqui: se o softwareupdate não
# precisar ler a senha, o printf não pode virar um falso erro.
apple_install_quick() {
  set +o pipefail
  if [ "$ARM" -eq 1 ]; then
    printf '%s\n' "$MAC_PW" | fg_timeout "$QUICK_TIMEOUT" "$SUDO" -n "$SWUPDATE" --install --include-config-data "${QUICK_LABELS[@]}" --user "$MAC_USER" --stdinpass
  else
    fg_timeout "$QUICK_TIMEOUT" "$SUDO" -n "$SWUPDATE" --install --include-config-data "${QUICK_LABELS[@]}"
  fi
}

apple_install_restart() {
  set +o pipefail
  if [ "$ARM" -eq 1 ]; then
    printf '%s\n' "$MAC_PW" | fg_timeout "$RESTART_TIMEOUT" "$SUDO" -n "$SWUPDATE" --install "${RESTART_LABELS[@]}" --restart --user "$MAC_USER" --stdinpass
  else
    fg_timeout "$RESTART_TIMEOUT" "$SUDO" -n "$SWUPDATE" --install "${RESTART_LABELS[@]}" --restart
  fi
}

brew_upgrade() { with_timeout "$BREW_TIMEOUT" "$BREW" upgrade; }

mas_install() { "$BREW" install mas; }

# O mas 4 pede o sudo sozinho para instalar: com a sessão do sudo ainda válida, ele não pergunta.
mas_upgrade() {
  "$SUDO" -n -v 2>/dev/null || true
  fg_timeout "$MAS_TIMEOUT" "$MAS" upgrade
}

# ------------------------------------------------------------ limpeza

CACHES_DIR=""
LOGS_DIR=""
DERIVED_DIR=""
SIMCACHE_DIR=""
LOG_DIR=""
USER_TMP=""

set_paths() {
  CACHES_DIR="$HOME/Library/Caches"
  LOGS_DIR="$HOME/Library/Logs"
  DERIVED_DIR="$HOME/Library/Developer/Xcode/DerivedData"
  SIMCACHE_DIR="$HOME/Library/Developer/CoreSimulator/Caches"
  LOG_DIR="$HOME/Library/Logs/macript"
}

# freed antes depois  ->  anota o que saiu (nunca negativo)
freed() {
  local d=$(($1 - $2))
  [ "$d" -gt 0 ] || d=0
  # Com o disco cheio, a conta pode não gravar: a limpeza vale do mesmo jeito.
  { echo "$d" >>"$WORK/freed"; } 2>/dev/null || true
}

# Arquivos de cache com mais de 1 hora (os que os apps abertos estão usando ficam). As
# pastas de cada app continuam lá; só o conteúdo antigo sai.
clean_caches() {
  local entry name before
  safe_dir "$CACHES_DIR" || return 0
  before="$(du_kb "$CACHES_DIR")"
  for entry in "$CACHES_DIR"/* "$CACHES_DIR"/.[!.]*; do
    if [ ! -e "$entry" ] || [ -L "$entry" ]; then
      continue
    fi
    name="${entry##*/}"
    if keep_cache "$name"; then
      echo "mantido: $name"
      continue
    fi
    if [ -d "$entry" ]; then
      find "$entry" -xdev -mindepth 1 -type f -mmin +60 -delete 2>/dev/null || true
      find "$entry" -xdev -mindepth 1 -type d -empty -delete 2>/dev/null || true
    else
      find "$entry" -maxdepth 0 -type f -mmin +60 -delete 2>/dev/null || true
    fi
  done
  freed "$before" "$(du_kb "$CACHES_DIR")"
}

clean_logs() {
  local before keep
  safe_dir "$LOGS_DIR" || return 0
  before="$(du_kb "$LOGS_DIR")"
  # -path lê o caminho como padrão: [ ] * ? no nome da pasta pessoal precisam de escape.
  keep="$(printf '%s' "$LOG_DIR" | sed 's/[][*?\\]/\\&/g')"
  find "$LOGS_DIR" -xdev -mindepth 1 -type f -mtime +7 ! -path "$keep/*" -delete 2>/dev/null || true
  find "$LOGS_DIR" -xdev -mindepth 2 -type d -empty -delete 2>/dev/null || true
  freed "$before" "$(du_kb "$LOGS_DIR")"
}

clean_tmp() {
  local before
  safe_dir "$USER_TMP" || return 0
  before="$(du_kb "$USER_TMP")"
  find "$USER_TMP" -xdev -mindepth 1 -type f -mtime +3 -delete 2>/dev/null || true
  find "$USER_TMP" -xdev -mindepth 2 -type d -empty -mtime +3 -delete 2>/dev/null || true
  freed "$before" "$(du_kb "$USER_TMP")"
}

clean_brew() {
  local cache before
  cache="$("$BREW" --cache 2>/dev/null || true)"
  before="$(du_kb "$cache")"
  "$BREW" cleanup -s --prune=all || true
  freed "$before" "$(du_kb "$cache")"
}

clean_xcode() {
  local before dev
  before="$(du_kb "$DERIVED_DIR" "$SIMCACHE_DIR")"
  if safe_dir "$DERIVED_DIR"; then
    if pgrep -x Xcode >/dev/null 2>&1; then
      echo "Xcode aberto: DerivedData fica para a próxima vez."
    else
      find "$DERIVED_DIR" -xdev -mindepth 1 -delete 2>/dev/null || true
    fi
  fi
  if safe_dir "$SIMCACHE_DIR" && ! pgrep -x Simulator >/dev/null 2>&1; then
    find "$SIMCACHE_DIR" -xdev -mindepth 1 -delete 2>/dev/null || true
  fi
  dev="$("$XCODE_SELECT" -p 2>/dev/null || true)"
  case "$dev" in
    *.app/Contents/Developer) "$XCRUN" simctl delete unavailable 2>&1 || true ;;
  esac
  freed "$before" "$(du_kb "$DERIVED_DIR" "$SIMCACHE_DIR")"
}

diag_measure() {
  du_kb "$CACHES_DIR" "$LOGS_DIR" "$USER_TMP" "$DERIVED_DIR" "$SIMCACHE_DIR" >"$WORK/diag"
  cat "$WORK/diag"
}

clean_quicklook() { "$QLMANAGE" -r cache 2>&1 || true; }

flush_dns() {
  "$SUDO" -n "$DSCACHEUTIL" -flushcache && "$SUDO" -n "$KILLALL" -HUP mDNSResponder
}

# ------------------------------------------------------------ começo

if home_ok; then
  set_paths
  ui_init "macript" "$LOG_DIR"
else
  ui_init "macript"
fi
# O log aparece com ~ no lugar da pasta pessoal, para caber numa linha.
LOG_SHOWN="$UI_LOG_FILE"
case "$UI_LOG_FILE" in "$HOME"/*) LOG_SHOWN="~${UI_LOG_FILE#"$HOME"}" ;; esac
UI_LOG_SHOWN="$LOG_SHOWN"
ui_trap_errors
trap 'macript_cleanup' EXIT
MAIN_PID=$$
[ "$UI_TTY" -eq 0 ] || printf '\033]0;macript\007'

if [ "$("$UNAME" -s 2>/dev/null || true)" != "Darwin" ]; then
  ui_fail "O macript funciona só no macOS." "Copie o macript.command para um Mac e dê dois cliques nele."
fi
if [ "$("$ID" -u)" = "0" ]; then
  ui_fail "O macript não deve rodar com sudo." "Dê dois cliques no macript.command, ou rode bash macript.command sem sudo: ele pede a senha quando precisa."
fi
if ! home_ok; then
  ui_fail "A pasta de usuário (HOME) não parece válida: ${HOME:-vazia}." "Abra o macript pela sua própria conta, com dois cliques, e não por outro usuário."
fi
if ! take_lock; then
  ui_fail "O macript já está rodando em outra janela." "Espere a outra janela terminar; depois, se quiser, rode de novo."
fi
WORK="$(mktemp -d "$TMP_BASE/macript.XXXXXX" 2>/dev/null)" ||
  ui_fail "Não deu para criar a pasta temporária do macript: o disco pode estar cheio." "Esvazie a Lixeira ou apague arquivos grandes de Downloads e rode de novo. Se o disco não estiver cheio, reinicie o Mac."
{ : >"$WORK/freed"; } 2>/dev/null || true
# Se algum instalador pedir sudo sem a senha em memória, ele falha na hora em vez de
# ficar esperando escondido atrás do indicador (/usr/bin/false responde "sem senha").
export SUDO_ASKPASS=/usr/bin/false
export HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_INSTALL_CLEANUP=1 HOMEBREW_NO_AUTO_UPDATE=1
rotate_logs

# Com o disco quase cheio, o log para aqui: cada linha a mais disputaria o pouco espaço livre.
# (free_kb devolve -1 quando não consegue medir.)
FREE_START_KB="$(free_kb)"
case "$FREE_START_KB" in '' | *[!0-9-]*) FREE_START_KB=-1 ;; esac
NO_LOG=0
if [ "$FREE_START_KB" -ge 0 ] && [ "$FREE_START_KB" -lt "$NO_LOG_KB" ]; then
  ui_log "Disco quase cheio ($FREE_START_KB KB livres): o log para aqui."
  UI_LOG_FILE=""
  NO_LOG=1
fi

MAC_USER="$("$ID" -un)"
OS_VERSION="$("$SW_VERS" -productVersion 2>/dev/null || true)"
OS_MAJOR="${OS_VERSION%%.*}"
is_int "$OS_MAJOR" || OS_MAJOR=0
OS_NAME="$(macos_name "$OS_MAJOR")"
ARM=0
if [ "$("$SYSCTL" -n hw.optional.arm64 2>/dev/null || true)" = "1" ]; then
  ARM=1
fi
CHIP="$("$SYSCTL" -n machdep.cpu.brand_string 2>/dev/null || true)"
case "$CHIP" in
  Apple*) ;;
  *Intel*) CHIP="Intel" ;;
  *) if [ "$ARM" -eq 1 ]; then CHIP="Apple Silicon"; else CHIP="Intel"; fi ;;
esac
USER_TMP="$("$GETCONF" DARWIN_USER_TEMP_DIR 2>/dev/null || true)"
USER_TMP="${USER_TMP%/}"

BANNER_SUB="versão $MACRIPT_VERSION · macOS${OS_NAME:+ $OS_NAME} $OS_VERSION · $CHIP"
if [ "$(ui__len "$BANNER_SUB")" -gt $((UI_WIDTH - 10)) ]; then
  BANNER_SUB="versão $MACRIPT_VERSION · macOS $OS_VERSION"
fi
ui_banner "macript · manutenção do Mac em um clique" "$BANNER_SUB"
if [ -n "$UI_LOG_FILE" ]; then
  ui_kv "Log" "$LOG_SHOWN"
fi
if [ "$MODE" = "diagnostico" ]; then
  ui_kv "Modo" "Diagnóstico · nada é alterado"
elif [ "$NO_RESTART" -eq 1 ]; then
  ui_kv "Modo" "Sem reiniciar o Mac"
fi
if [ "$MACRIPT_XTRACE" -eq 1 ]; then
  ui_info "O rastreamento (bash -x) foi desligado para não mostrar a senha. Para ver tudo, use --detalhes."
fi
if [ "$NO_LOG" -eq 1 ]; then
  ui_info "Disco quase cheio: desta vez não há log, para não ocupar o pouco espaço livre."
fi

# O Mac não dorme enquanto o macript roda. A tela pode apagar e bloquear normalmente: a pessoa
# sai de perto, e o Mac não pode ficar desbloqueado esse tempo todo.
if [ -x "$CAFFEINATE" ]; then
  "$CAFFEINATE" -ims -w "$MAIN_PID" >/dev/null 2>&1 &
  CAFF_PID=$!
fi

if [ "$MODE" != "diagnostico" ]; then
  get_admin
fi

# ------------------------------------------------------------ verificação

ui_title "Verificação"

ONLINE=0
APPLE_SCAN=0
if ui_run "Conexão com a internet" net_check; then
  ONLINE=1
  if ui_run "Atualizações da Apple (softwareupdate)" apple_list; then
    APPLE_SCAN=1
    apple_parse
  else
    ui_warn "Não deu para consultar as atualizações da Apple. Veja em Ajustes do Sistema › Geral › Atualização de Software."
  fi
else
  # O curl não usa o proxy configurado nos Ajustes (comum em empresas); o softwareupdate usa.
  # Se ele achar atualizações, há caminho até a Apple. "Nenhuma atualização" sem a conexão
  # direta não prova nada, e o macOS fica como "não consultado".
  if ui_run "Atualizações da Apple pelo proxy do sistema (softwareupdate)" apple_list; then
    apple_parse
    if [ $((QUICK_COUNT + RESTART_COUNT)) -gt 0 ] || [ -n "$UPGRADE_TITLE" ]; then
      ONLINE=1
      APPLE_SCAN=1
      ui_info "A conexão direta falhou, mas a Apple respondeu pelo proxy do sistema. As atualizações seguem normalmente."
    fi
  fi
  if [ "$ONLINE" -eq 0 ]; then
    ui_warn "Sem internet: as atualizações ficam para depois e a limpeza roda normalmente. Conecte o Mac à internet e rode de novo."
  fi
fi

BREW=""
BREW_PREFIX=""
BREW_STATE="ausente"
BREW_SCAN=0
BREW_COUNT=0
BREW_NAMES=""
if brew_find; then
  if ! "$XCODE_SELECT" -p >/dev/null 2>&1; then
    BREW_STATE="sem-clt"
    ui_warn "O Homebrew precisa das Ferramentas de Linha de Comando da Apple, que não estão instaladas. Rode xcode-select --install no Terminal e depois o macript de novo."
  else
    BREW_PREFIX="$("$BREW" --prefix 2>/dev/null || true)"
    if brew_writable; then
      BREW_STATE="ok"
    else
      BREW_STATE="sem-permissao"
      ui_warn "O Homebrew deste Mac pertence a outro usuário: fica de fora. Rode o macript pela conta que instalou o Homebrew."
    fi
  fi
fi
if [ "$BREW_STATE" = "ok" ] && [ "$ONLINE" -eq 1 ]; then
  if [ "$MODE" != "diagnostico" ]; then
    ui_run "Lista de pacotes do Homebrew (brew update)" brew_update ||
      ui_warn "O brew update não terminou; sigo com a lista que o Homebrew já tem. Se repetir, rode brew doctor no Terminal."
  fi
  if ui_run "Pacotes desatualizados (brew outdated)" brew_outdated; then
    BREW_SCAN=1
    BREW_COUNT="$(count_lines "$WORK/brew.txt")"
    BREW_NAMES="$(short_list "$WORK/brew.txt")"
  else
    ui_warn "Não deu para consultar o Homebrew. Rode brew doctor no Terminal para ver o motivo."
  fi
fi

MAS=""
MAS_STATE="ausente"
MAS_COUNT=0
MAS_NAMES=""
if [ "$OS_MAJOR" -ge 13 ]; then
  if mas_find; then
    MAS_STATE="ok"
  elif [ "$BREW_STATE" = "ok" ] && [ "$OS_MAJOR" -ge 14 ]; then
    # A fórmula do mas no Homebrew pede o macOS 14 ou mais novo.
    MAS_STATE="instalar"
  elif [ "$BREW_STATE" = "ok" ]; then
    MAS_STATE="antigo-brew"
  fi
else
  MAS_STATE="antigo"
fi
if [ "$MAS_STATE" = "ok" ] && [ "$ONLINE" -eq 1 ]; then
  if ui_run "Busca na App Store (mas outdated)" mas_outdated; then
    MAS_COUNT="$(count_lines "$WORK/mas.txt")"
    MAS_NAMES="$(short_list "$WORK/mas.txt")"
  else
    MAS_STATE="falhou"
    ui_warn "Não deu para consultar a App Store. Abra a App Store e veja em Atualizações."
  fi
fi

power_check
LOW_SPACE=0
if [ "$FREE_START_KB" -ge 0 ] && [ "$FREE_START_KB" -lt "$LOW_SPACE_KB" ]; then
  LOW_SPACE=1
fi
if [ -n "$OS_TARGET" ]; then
  RESTART_NAME="macOS $OS_TARGET"
else
  RESTART_NAME="$OS_TARGET_TITLE"
fi
DETAIL_W=$((UI_WIDTH - 25))

# ------------------------------------------------------------ o que vai acontecer

DO_QUICK=0
DO_BREW=0
DO_MAS=0
RESTART_PLAN="nada"
PLAN_ADMIN="$HAVE_ADMIN"
[ "$MODE" != "diagnostico" ] || PLAN_ADMIN=1
if [ "$HAVE_ADMIN" -eq 1 ] && [ "$QUICK_COUNT" -gt 0 ]; then
  DO_QUICK=1
fi
if [ "$RESTART_COUNT" -gt 0 ]; then
  if [ "$NO_RESTART" -eq 1 ]; then
    RESTART_PLAN="opcao"
  elif [ "$PLAN_ADMIN" -eq 0 ]; then
    RESTART_PLAN="senha"
  elif [ "$ON_BATTERY" -eq 1 ] && [ "$BATTERY_PCT" -lt 50 ]; then
    RESTART_PLAN="bateria"
  else
    RESTART_PLAN="instalar"
  fi
fi
if [ "$BREW_STATE" = "ok" ] && [ "$ONLINE" -eq 1 ] && [ "$BREW_SCAN" -eq 1 ] && [ "$BREW_COUNT" -gt 0 ]; then
  DO_BREW=1
fi
if [ "$ONLINE" -eq 1 ] && [ "$HAVE_ADMIN" -eq 1 ]; then
  if { [ "$MAS_STATE" = "ok" ] && [ "$MAS_COUNT" -gt 0 ]; } || [ "$MAS_STATE" = "instalar" ]; then
    DO_MAS=1
  fi
fi
[ "$MODE" = "completo" ] || {
  DO_QUICK=0
  DO_BREW=0
  DO_MAS=0
}

OS_NOW="${OS_VERSION:-?}"
ui_title "O que vai acontecer"
if [ "$ONLINE" -eq 0 ]; then
  ui_plan_row warn "Internet" "sem conexão · as atualizações ficam para depois"
fi
case "$RESTART_PLAN" in
  instalar)
    if [ "$MODE" = "completo" ]; then
      ui_plan_row update "macOS" "$(fit_end "$OS_NOW → ${OS_TARGET:-$RESTART_NAME} · no fim, reinicia sozinho" "$DETAIL_W")"
    else
      ui_plan_row update "macOS" "$(fit_end "$OS_NOW → ${OS_TARGET:-$RESTART_NAME} · reinicia o Mac" "$DETAIL_W")"
    fi
    ;;
  opcao) ui_plan_row skip "macOS" "$(fit_end "$RESTART_NAME · fica de fora (--sem-reiniciar)" "$DETAIL_W")" ;;
  senha) ui_plan_row warn "macOS" "$(fit_end "$RESTART_NAME disponível · precisa da senha" "$DETAIL_W")" ;;
  bateria) ui_plan_row warn "macOS" "$(fit_end "$RESTART_NAME · bateria em $BATTERY_PCT%: ligue o carregador" "$DETAIL_W")" ;;
  *)
    if [ "$APPLE_SCAN" -eq 1 ]; then
      ui_plan_row ok "macOS" "$OS_NOW em dia"
    elif [ "$ONLINE" -eq 1 ]; then
      ui_plan_row warn "macOS" "$OS_NOW · não deu para consultar a Apple"
    fi
    ;;
esac
if [ "$QUICK_COUNT" -gt 0 ]; then
  if [ "$PLAN_ADMIN" -eq 1 ]; then
    ui_plan_row update "Apple" "$(fit_end "$QUICK_NAMES" "$DETAIL_W")"
  else
    ui_plan_row warn "Apple" "$(fit_end "precisa da senha · $QUICK_NAMES" "$DETAIL_W")"
  fi
fi
if [ -n "$UPGRADE_TITLE" ]; then
  ui_plan_row skip "Upgrade" "$(fit_end "$UPGRADE_TITLE · fica de fora" "$DETAIL_W")"
fi
case "$BREW_STATE" in
  ok)
    if [ "$ONLINE" -eq 0 ]; then
      ui_plan_row skip "Homebrew" "sem internet"
    elif [ "$BREW_SCAN" -eq 0 ]; then
      ui_plan_row warn "Homebrew" "não deu para consultar"
    elif [ "$BREW_COUNT" -gt 0 ]; then
      ui_plan_row update "Homebrew" "$(fit_end "$(plural "$BREW_COUNT" pacote pacotes) · $BREW_NAMES" "$DETAIL_W")"
    else
      ui_plan_row ok "Homebrew" "tudo em dia"
    fi
    ;;
  sem-clt) ui_plan_row warn "Homebrew" "faltam as Ferramentas de Linha de Comando" ;;
  sem-permissao) ui_plan_row warn "Homebrew" "pertence a outro usuário" ;;
  *) ui_plan_row skip "Homebrew" "não instalado" ;;
esac
case "$MAS_STATE" in
  ok)
    if [ "$ONLINE" -eq 0 ]; then
      ui_plan_row skip "App Store" "sem internet"
    elif [ "$MAS_COUNT" -eq 0 ]; then
      ui_plan_row ok "App Store" "apps em dia"
    elif [ "$PLAN_ADMIN" -eq 1 ]; then
      ui_plan_row update "App Store" "$(fit_end "$(plural "$MAS_COUNT" app apps) · $MAS_NAMES" "$DETAIL_W")"
    else
      ui_plan_row warn "App Store" "$(fit_end "precisa da senha · $(plural "$MAS_COUNT" app apps)" "$DETAIL_W")"
    fi
    ;;
  instalar)
    if [ "$ONLINE" -eq 1 ] && [ "$PLAN_ADMIN" -eq 1 ]; then
      ui_plan_row install "App Store" "instala o mas (Homebrew) e atualiza os apps"
    elif [ "$ONLINE" -eq 0 ]; then
      ui_plan_row skip "App Store" "sem internet"
    else
      ui_plan_row warn "App Store" "precisa da senha"
    fi
    ;;
  falhou) ui_plan_row warn "App Store" "não deu para consultar" ;;
  antigo) ui_plan_row skip "App Store" "pela App Store (o mas pede o macOS 13)" ;;
  antigo-brew) ui_plan_row skip "App Store" "pela App Store (instalar o mas pede o macOS 14)" ;;
  *) ui_plan_row skip "App Store" "pela App Store (sem Homebrew não há o mas)" ;;
esac
if [ "$LOW_SPACE" -eq 1 ]; then
  ui_plan_row warn "Espaço" "$(fit_end "$(human_kb "$FREE_START_KB") livres · a limpeza vem primeiro" "$DETAIL_W")"
fi
if [ "$HAVE_ADMIN" -eq 1 ]; then
  ui_plan_row run "Limpeza" "$(fit_end "caches, logs antigos, temporários e DNS" "$DETAIL_W")"
else
  ui_plan_row run "Limpeza" "$(fit_end "caches, logs antigos e temporários" "$DETAIL_W")"
fi
ui_plan_row skip "Não mexo" "$(fit_end "Lixeira, documentos, fotos, downloads e ajustes" "$DETAIL_W")"

# O que fica de fora vira aviso, para a caixa final não dizer "em dia" sem estar.
if [ "$MODE" = "completo" ]; then
  case "$RESTART_PLAN" in
    opcao) ui_warn "O $RESTART_NAME ficou de fora (--sem-reiniciar). Quando puder reiniciar o Mac, rode o macript sem essa opção." ;;
    bateria) ui_warn "Bateria em $BATTERY_PCT% e fora da tomada: o $RESTART_NAME fica para depois. Ligue o carregador e rode o macript de novo." ;;
  esac
  if [ "$LOW_SPACE" -eq 1 ]; then
    ui_warn "Pouco espaço livre ($(human_kb "$FREE_START_KB")). A limpeza ajuda, mas as atualizações do macOS pedem vários GB: esvazie a Lixeira, apague arquivos grandes de Downloads e rode o macript de novo."
  fi
fi

# ------------------------------------------------------------ diagnóstico

if [ "$MODE" = "diagnostico" ]; then
  ui_title "Limpeza possível"
  ui_run "Medição de caches, logs e temporários" diag_measure || true
  DIAG_KB="$(cat "$WORK/diag" 2>/dev/null || echo 0)"
  is_int "$DIAG_KB" || DIAG_KB=0
  ui_info "Até $(human_kb "$DIAG_KB") em caches, logs e temporários (sai só o que é antigo; o resto fica)."
  ui_info "Espaço livre agora: $(human_kb "$FREE_START_KB")."
  if [ "$BREW_STATE" = "ok" ] && [ "$ONLINE" -eq 1 ]; then
    ui_info "Homebrew: pela lista que já está no Mac (o diagnóstico não roda brew update, que mudaria arquivos)."
  fi
  ui_warnings
  ui_result ok "Diagnóstico pronto" "Nada foi alterado. Para fazer tudo, dê dois cliques no macript.command." "Tempo: $(ui_elapsed)."
  finish
fi

# ------------------------------------------------------------ etapas

STEPS=1
[ "$DO_QUICK" -eq 0 ] || STEPS=$((STEPS + 1))
[ "$DO_BREW" -eq 0 ] || STEPS=$((STEPS + 1))
[ "$DO_MAS" -eq 0 ] || STEPS=$((STEPS + 1))
[ "$RESTART_PLAN" != "instalar" ] || STEPS=$((STEPS + 1))
ui_steps "$STEPS"

QUICK_RESULT=""
BREW_RESULT=""
MAS_RESULT=""
FREED_KB=0

# Limpeza: depois das atualizações; com pouco espaço livre, antes delas (as atualizações
# precisam de espaço para baixar, e a limpeza é o que libera).
run_cleanup() {
  ui_step "Limpeza"
  RUNNING_IDS="$(running_ids)"
  if [ "$BREW_STATE" = "ok" ]; then
    ui_run "Downloads antigos do Homebrew (brew cleanup)" clean_brew ||
      ui_warn "A limpeza do Homebrew não terminou. Rode brew cleanup no Terminal para ver o motivo."
  fi
  ui_run "Caches de apps (mais de 1 hora; os de apps abertos ficam)" clean_caches || true
  ui_run "Logs com mais de 7 dias" clean_logs || true
  if safe_dir "$USER_TMP"; then
    ui_run "Arquivos temporários com mais de 3 dias" clean_tmp || true
  fi
  if safe_dir "$DERIVED_DIR" || safe_dir "$SIMCACHE_DIR"; then
    ui_run "Dados de compilação do Xcode e simuladores" clean_xcode || true
  fi
  if [ -x "$QLMANAGE" ]; then
    ui_run "Miniaturas do Quick Look" clean_quicklook || true
  fi
  if [ "$HAVE_ADMIN" -eq 1 ]; then
    ui_run "Cache de DNS" flush_dns ||
      ui_warn "O cache de DNS não foi limpo. Não atrapalha o resto; se a internet estranhar algum site, reinicie o Mac."
  fi
  FREED_KB="$(awk '{ s += $1 } END { print s + 0 }' "$WORK/freed" 2>/dev/null || echo 0)"
  is_int "$FREED_KB" || FREED_KB=0
  ui_ok "$(human_kb "$FREED_KB") liberados."
}

if [ "$LOW_SPACE" -eq 1 ]; then
  run_cleanup
fi

# 1. Atualizações da Apple que não reiniciam (Safari, XProtect, Command Line Tools):
# antes do Homebrew, que às vezes precisa das ferramentas novas.
if [ "$DO_QUICK" -eq 1 ]; then
  ui_step "Atualizações da Apple"
  if ui_run_fg "$(fit_end "$QUICK_NAMES" $((UI_WIDTH - 22)))" apple_install_quick; then
    QUICK_RESULT="ok"
  else
    QUICK_RESULT="falhou"
    ui_warn "Nem todas as atualizações da Apple instalaram. Abra Ajustes do Sistema › Geral › Atualização de Software e instale por lá."
  fi
fi

# 2. Homebrew.
if [ "$DO_BREW" -eq 1 ]; then
  ui_step "Homebrew"
  if ui_run "Pacotes do Homebrew (brew upgrade)" brew_upgrade; then
    BREW_RESULT="ok"
    if [ "$BREW_COUNT" -eq 1 ]; then
      ui_ok "1 pacote atualizado."
    else
      ui_ok "$BREW_COUNT pacotes atualizados."
    fi
    # Com pouco espaço, a limpeza já passou: as versões antigas que o upgrade deixou saem agora.
    if [ "$LOW_SPACE" -eq 1 ]; then
      ui_run "Versões antigas do Homebrew (brew cleanup)" clean_brew || true
    fi
  else
    BREW_RESULT="falhou"
    ui_warn "Alguns pacotes do Homebrew não atualizaram. Veja o log e, se quiser o detalhe, rode brew upgrade no Terminal."
  fi
fi

# 3. App Store.
if [ "$DO_MAS" -eq 1 ]; then
  ui_step "App Store"
  if [ "$MAS_STATE" = "instalar" ]; then
    if ui_run "mas, o atualizador da App Store (brew install mas)" mas_install && mas_find; then
      MAS_STATE="ok"
      if ui_run "Busca na App Store (mas outdated)" mas_outdated; then
        MAS_COUNT="$(count_lines "$WORK/mas.txt")"
        MAS_NAMES="$(short_list "$WORK/mas.txt")"
      else
        MAS_STATE="falhou"
      fi
    else
      MAS_STATE="falhou"
    fi
    if [ "$MAS_STATE" = "falhou" ]; then
      MAS_RESULT="falhou"
      ui_warn "Não deu para preparar o mas. Atualize os apps pela App Store (Atualizações)."
    fi
  fi
  if [ "$MAS_STATE" = "ok" ]; then
    if [ "$MAS_COUNT" -eq 0 ]; then
      MAS_RESULT="em-dia"
      ui_ok "Apps da App Store em dia."
    elif ui_run_fg "$(fit_end "Apps da App Store: $MAS_NAMES" $((UI_WIDTH - 22)))" mas_upgrade; then
      MAS_RESULT="ok"
    else
      MAS_RESULT="falhou"
      ui_warn "A App Store não atualizou tudo. Abra a App Store, confira se entrou com a sua conta Apple e atualize por lá."
    fi
  fi
fi

# 4. Limpeza (se ainda não veio primeiro).
if [ "$LOW_SPACE" -eq 0 ]; then
  run_cleanup
fi
FREE_END_KB="$(free_kb)"

# ------------------------------------------------------------ resumo

show_summary() {
  ui_title "Resumo"
  case "$RESTART_PLAN" in
    instalar) ui_row "macOS" "$OS_NOW → ${OS_TARGET:-$RESTART_NAME}" "$G_ARROW a seguir, com reinício" "$C_ACCENT" ;;
    nada)
      if [ "$APPLE_SCAN" -eq 1 ]; then
        ui_row "macOS" "$OS_NOW" "$G_OK em dia"
      else
        ui_row "macOS" "$OS_NOW" "$G_WARN não consultado" "$C_WARN"
      fi
      ;;
    *) ui_row "macOS" "${OS_TARGET:-$RESTART_NAME}" "$G_WARN fica para depois" "$C_WARN" ;;
  esac
  case "$QUICK_RESULT" in
    ok) ui_row "Apple" "$(plural "$QUICK_NAME_COUNT" atualização atualizações)" "$G_OK instalado agora" ;;
    falhou) ui_row "Apple" "$(plural "$QUICK_NAME_COUNT" atualização atualizações)" "$G_WARN não instalou tudo" "$C_WARN" ;;
    *) if [ "$QUICK_COUNT" -gt 0 ]; then ui_row "Apple" "$(plural "$QUICK_NAME_COUNT" atualização atualizações)" "$G_WARN fica para depois" "$C_WARN"; fi ;;
  esac
  if [ -n "$UPGRADE_TITLE" ]; then
    ui_row "Upgrade" "${UPGRADE_TITLE#macOS }" "- não instalado" "$C_DIM"
  fi
  case "$BREW_RESULT" in
    ok) ui_row "Homebrew" "$(plural "$BREW_COUNT" pacote pacotes)" "$G_OK atualizado agora" ;;
    falhou) ui_row "Homebrew" "$(plural "$BREW_COUNT" pacote pacotes)" "$G_WARN não atualizou tudo" "$C_WARN" ;;
    *)
      if [ "$BREW_STATE" = "ok" ] && [ "$BREW_SCAN" -eq 1 ]; then
        ui_row "Homebrew" "" "$G_OK em dia"
      elif [ "$BREW_STATE" = "ausente" ]; then
        ui_row "Homebrew" "não instalado" "- fora" "$C_DIM"
      else
        ui_row "Homebrew" "-" "$G_WARN fica para depois" "$C_WARN"
      fi
      ;;
  esac
  case "$MAS_RESULT" in
    ok) ui_row "App Store" "$(plural "$MAS_COUNT" app apps)" "$G_OK atualizado agora" ;;
    em-dia) ui_row "App Store" "" "$G_OK em dia" ;;
    falhou)
      if [ "$MAS_COUNT" -gt 0 ]; then
        ui_row "App Store" "$(plural "$MAS_COUNT" app apps)" "$G_WARN não atualizou tudo" "$C_WARN"
      else
        ui_row "App Store" "-" "$G_WARN não atualizou" "$C_WARN"
      fi
      ;;
    *)
      if [ "$MAS_STATE" = "ok" ] && [ "$MAS_COUNT" -eq 0 ]; then
        ui_row "App Store" "" "$G_OK em dia"
      elif [ "$MAS_STATE" = "ok" ] || [ "$MAS_STATE" = "instalar" ]; then
        ui_row "App Store" "-" "$G_WARN fica para depois" "$C_WARN"
      else
        ui_row "App Store" "pela App Store" "- fora" "$C_DIM"
      fi
      ;;
  esac
  ui_row "Limpeza" "$(human_kb "$FREED_KB")" "$G_OK liberado"
  ui_row "Espaço livre" "$(human_kb "$FREE_START_KB" curto) → $(human_kb "$FREE_END_KB" curto)" ""
}

show_summary
ui_warnings

# 5. macOS por último: prepara a atualização e reinicia o Mac sozinho. Sem --force, um app
# com arquivo não salvo segura o reinício (nada se perde).
if [ "$RESTART_PLAN" = "instalar" ]; then
  notify "Falta só o $RESTART_NAME. O Mac reinicia sozinho quando a atualização estiver pronta."
  ui_step "$RESTART_NAME"
  ui_info "O macOS baixa e prepara a atualização (pode levar de 10 a 40 minutos) e reinicia o Mac sozinho. Salve o que estiver aberto: um app com arquivo não salvo segura o reinício."
  if ui_run_fg "Download, preparação e reinício" apple_install_restart; then
    MAC_PW=""
    if [ "$UI_WARN_COUNT" -gt 0 ]; then
      ui_result warn "Concluído com pendências" "O Mac reinicia sozinho em instantes para concluir o $RESTART_NAME." "Ficaram avisos acima: cada um diz o que fazer, e o log guarda todos." "Tempo: $(ui_elapsed)."
      notify "O Mac vai reiniciar. Ficaram pendências: veja o log do macript."
    else
      ui_result ok "Tudo pronto" "O Mac reinicia sozinho em instantes para concluir o $RESTART_NAME." "Se não reiniciar em 1 minuto, algum app com arquivo não salvo segurou: salve e reinicie pelo menu Apple." "Tempo: $(ui_elapsed)."
    fi
    # Sem "Pressione Enter": uma janela do Terminal com um programa rodando pode segurar o
    # reinício (o Terminal pergunta se deve encerrar o processo).
    finish sem-pausa
  fi
  MAC_PW=""
  ui_warn "O $RESTART_NAME não foi instalado. Abra Ajustes do Sistema › Geral › Atualização de Software e instale por lá."
  ui_result warn "Concluído com pendências" "Apps e limpeza prontos; o macOS ficou para depois. Veja o aviso acima." "Tempo: $(ui_elapsed)."
  notify "Concluído com pendências: o macOS ficou para depois."
else
  MAC_PW=""
  if [ "$UI_WARN_COUNT" -gt 0 ]; then
    ui_result warn "Concluído com pendências" "Veja os avisos acima: cada um diz o que fazer." "Tempo: $(ui_elapsed)."
    notify "Concluído com pendências. Veja a janela do Terminal."
  else
    ui_result ok "Tudo pronto" "Seu Mac está em dia e mais leve: $(human_kb "$FREED_KB") liberados." "Tempo: $(ui_elapsed)."
    notify "Tudo pronto: Mac em dia e $(human_kb "$FREED_KB") liberados."
  fi
fi
finish
