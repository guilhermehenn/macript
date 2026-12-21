#!/bin/bash
# Simulador dos comandos do macOS usados pelo macript (bancada de testes).
# Um arquivo só; cada comando é um link com o nome do programa.
# Configuração: arquivos em $MT_STATE/cfg/<chave>. Chamadas: $MT_STATE/calls.log.
name="${0##*/}"
S="${MT_STATE:?MT_STATE vazio}"
log() { printf '%s\t%s\t%s\n' "$(date +%s.%N)" "$name" "$*" >>"$S/calls.log"; }
cfg() {
  local v=""
  [ -f "$S/cfg/$1" ] && v="$(cat "$S/cfg/$1")"
  printf '%s' "${v:-$2}"
}
hang() { exec -a "mt-hang-$name" sleep "${1:-1000}"; }

case "$name" in
  uname)
    log "$*"
    cfg uname Darwin; echo
    ;;
  id)
    case "${1:-}" in
      -u) cfg uid 501; echo ;;
      -un) cfg user tester; echo ;;
      -Gn) cfg groups "staff everyone admin"; echo ;;
      *) /usr/bin/id "$@" ;;
    esac
    ;;
  sw_vers)
    case "${1:-}" in
      -productVersion) cfg osver 26.1; echo ;;
      *) echo "ProductName: macOS"; echo "ProductVersion: $(cfg osver 26.1)" ;;
    esac
    ;;
  sysctl)
    case "$*" in
      *hw.optional.arm64*) [ "$(cfg arm 1)" = 1 ] && echo 1 || { echo "sysctl: unknown oid 'hw.optional.arm64'" >&2; exit 1; } ;;
      *machdep.cpu.brand_string*) cfg chip "Apple M2"; echo ;;
    esac
    ;;
  pmset)
    b="$(cfg batt ac)"
    case "$b" in
      ac) printf "Now drawing from 'AC Power'\n -InternalBattery-0 (id=4653155)\t100%%; charged; 0:00 remaining present: true\n" ;;
      desktop) printf "Now drawing from 'AC Power'\n" ;;
      bat:*) printf "Now drawing from 'Battery Power'\n -InternalBattery-0 (id=4653155)\t%s%%; discharging; 2:10 remaining present: true\n" "${b#bat:}" ;;
      acbat:*) printf "Now drawing from 'AC Power'\n -InternalBattery-0 (id=4653155)\t%s%%; charging; 1:10 until full\n" "${b#acbat:}" ;;
    esac
    ;;
  caffeinate)
    log "$*"
    pid=""
    while [ "$#" -gt 0 ]; do
      [ "$1" = "-w" ] && pid="$2"
      shift
    done
    if [ -n "$pid" ]; then
      while kill -0 "$pid" 2>/dev/null; do sleep 0.3; done
    fi
    ;;
  osascript)
    for a; do last="$a"; done
    log "notificação: $last"
    ;;
  dscacheutil | killall | qlmanage)
    log "$* sudo=${MT_VIA_SUDO:-0}"
    exit "$(cfg "${name}_code" 0)"
    ;;
  xcrun)
    log "$*"
    ;;
  lsappinfo)
    log "$*"
    cat "$S/cfg/lsappinfo.txt" 2>/dev/null
    ;;
  ps)
    exec /usr/bin/ps "$@"
    ;;
  xcode-select)
    if [ "$(cfg clt 1)" = 1 ]; then
      cfg devdir /Library/Developer/CommandLineTools; echo
    else
      echo "xcode-select: error: unable to get active developer directory" >&2
      exit 2
    fi
    ;;
  curl)
    m=8
    prev=""
    for a; do
      [ "$prev" = "-m" ] && m="$a"
      prev="$a"
    done
    log "$*"
    case "$(cfg net ok)" in
      ok) exit 0 ;;
      fail) echo "curl: (6) Could not resolve host: www.apple.com" >&2; exit 6 ;;
      hang) sleep "$m"; echo "curl: (28) Operation timed out after ${m}000 milliseconds" >&2; exit 28 ;;
    esac
    ;;
  getconf)
    [ "${1:-}" = DARWIN_USER_TEMP_DIR ] && { cfg usertmp /nonexistent; echo /; }
    ;;
  softwareupdate)
    log "$* sudo=${MT_VIA_SUDO:-0}"
    case "$*" in
      *--list*)
        case "$(cfg su_list ok)" in
          ok) printf 'Software Update Tool\n\nFinding available software\n'; cat "$S/cfg/su_list.txt" 2>/dev/null ;;
          hang) hang ;;
          fail) echo "Software Update Tool"; echo "Error: Could not connect to the update server." >&2; exit 1 ;;
          proxy) if [ "$(cfg net ok)" = fail ]; then printf 'Software Update Tool\n\nFinding available software\n'; cat "$S/cfg/su_list.txt"; fi ;;
        esac
        ;;
      *--install*)
        if [ "${MT_VIA_SUDO:-0}" != 1 ]; then
          echo "softwareupdate: must be run as root" >&2
          exit 1
        fi
        case "$*" in *--stdinpass*)
          IFS= read -r pw || pw=""
          if [ "$pw" = "$(cfg password senha-teste-123)" ]; then log "stdinpass=ok"; else log "stdinpass=errada"; fi
          ;;
        esac
        case "$*" in *--restart*) mode="$(cfg su_restart ok)" ;; *) mode="$(cfg su_quick ok)" ;; esac
        echo "Software Update Tool"
        echo "Finding available software"
        case "$mode" in
          ok) echo "Downloading..."; echo "Done."; case "$*" in *--restart*) log "REINICIO-SOLICITADO" ;; esac ;;
          fail) echo "Error downloading: The operation couldn’t be completed." >&2; exit 1 ;;
          hang) hang ;;
        esac
        ;;
    esac
    ;;
  sudo)
    ticket="$S/sudo_ticket"
    S_flag=0 n_flag=0 v_flag=0 k_flag=0
    while [ "$#" -gt 0 ]; do
      case "$1" in
        -k) k_flag=1 ;;
        -S) S_flag=1 ;;
        -n) n_flag=1 ;;
        -v) v_flag=1 ;;
        -A) ;;
        -p) shift ;;
        -*) ;;
        *) break ;;
      esac
      shift
    done
    if [ "$k_flag" -eq 1 ]; then
      rm -f "$ticket"
      log "-k"
      [ "$#" -gt 0 ] || [ "$v_flag" -eq 1 ] || exit 0
    fi
    if [ "$S_flag" -eq 1 ]; then
      IFS= read -r pw || pw=""
      if [ "$pw" = "$(cfg password senha-teste-123)" ]; then
        : >"$ticket"
        log "-S senha=ok"
      else
        log "-S senha=errada"
        echo "Sorry, try again." >&2
        exit 1
      fi
    fi
    if [ "$v_flag" -eq 1 ] && [ "$#" -eq 0 ]; then
      [ -f "$ticket" ] && exit 0
      exit 1
    fi
    if [ "$#" -gt 0 ]; then
      if [ ! -f "$ticket" ]; then
        log "negado (sem sessão): $*"
        echo "sudo: a password is required" >&2
        exit 1
      fi
      MT_VIA_SUDO=1 exec "$@"
    fi
    ;;
  brew)
    log "$*"
    case "${1:-}" in
      --prefix) echo "$S/brewhome" ;;
      --cache) echo "$HOME/Library/Caches/Homebrew" ;;
      update)
        case "$(cfg brew_update ok)" in
          ok) echo "Already up-to-date." ;;
          fail) echo "Error: Fetching /opt/homebrew failed!" >&2; exit 1 ;;
          hang) hang ;;
        esac
        ;;
      outdated)
        case "$(cfg brew_outdated ok)" in
          ok) cat "$S/cfg/brew_outdated.txt" 2>/dev/null ;;
          fail) echo "Error: Permission denied @ rb_sysopen" >&2; exit 1 ;;
        esac
        ;;
      upgrade)
        case "$(cfg brew_upgrade ok)" in
          ok) echo "==> Upgrading $(awk 'NF' "$S/cfg/brew_outdated.txt" 2>/dev/null | wc -l | tr -d ' ') outdated packages" ;;
          fail) echo "Error: node: An exception occurred within a child process" >&2; exit 1 ;;
          hang_child)
            # Simula um instalador (.pkg de um cask) rodando como neto do brew.
            (exec -a mt-neto-instalador sleep 1001) &
            hang
            ;;
        esac
        ;;
      cleanup)
        rm -rf "$HOME/Library/Caches/Homebrew/downloads"
        echo "Removing: downloads"
        ;;
      install)
        if [ "${2:-}" = mas ]; then
          maj="$(cfg osver 26.1)"; maj="${maj%%.*}"
          if [ "$maj" -lt 14 ]; then
            echo "Error: mas: macOS Sonoma (14) or newer is required." >&2
            exit 1
          fi
          mkdir -p "$S/brewhome/bin"
          ln -sf "$(cfg mockdir)/mas" "$S/brewhome/bin/mas"
          echo "==> Pouring mas"
        fi
        ;;
    esac
    ;;
  mas)
    log "$* sudo=${MT_VIA_SUDO:-0}"
    case "${1:-}" in
      outdated)
        case "$(cfg mas_outdated ok)" in
          ok) cat "$S/cfg/mas_outdated.txt" 2>/dev/null ;;
          fail) echo "Error: Unable to parse response JSON" >&2; exit 1 ;;
        esac
        ;;
      upgrade | update)
        case "$(cfg mas_upgrade ok)" in
          ok) echo "==> Installed" ;;
          fail) echo "Error: PKInstallErrorDomain Code=201" >&2; exit 1 ;;
          hang) hang ;;
        esac
        ;;
      version) echo "4.1.0" ;;
    esac
    ;;
  awk)
    exec /usr/bin/original-awk "$@"
    ;;
  *)
    echo "mock: comando desconhecido $name" >&2
    exit 127
    ;;
esac
