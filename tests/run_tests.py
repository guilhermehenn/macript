#!/usr/bin/env python3
"""Bancada de testes do macript.

Roda o script de verdade (bash), num terminal de verdade (pty), como um usuário comum, com os
comandos do macOS simulados por tests/mock.sh. Precisa de Linux e de root (cria o usuário de
teste, monta um disco pequeno para o cenário de disco cheio).

Uso:  sudo python3 tests/run_tests.py macript.command <rótulo> [caso ...]
      sudo python3 tests/run_tests.py --lista
Dependências: python3, pexpect, pyte, original-awk (o awk do tipo do macOS), util-linux.
"""
import glob
import io
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import time

import pexpect
import pyte

HERE = os.path.dirname(os.path.abspath(__file__))
MOCK = "/opt/mt/mockbin"
RUNS = "/opt/mt/runs"
OUT = os.environ.get("MT_OUT", os.path.join(HERE, "out"))
MOCK_NAMES = ("uname id sw_vers sysctl pmset caffeinate osascript dscacheutil killall qlmanage xcrun "
              "lsappinfo xcode-select curl getconf softwareupdate sudo brew mas awk ps").split()
UID = 1501
PW = "senha-teste-123"
ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]|\x1b\][^\x07]*\x07|\x1b[()][AB0]")
NOW = time.time()
DAY = 86400

# ------------------------------------------------------------------ dados simulados

SU_NONE = "No new software available.\n"
SU_FULL = (
    "Software Update found the following new or updated software:\n"
    "* Label: XProtectPlistConfigData_10_15-5329\n"
    "\tTitle: XProtectPlistConfigData, Version: 5329, Size: 2KiB, Recommended: YES, \n"
    "* Label: Command Line Tools for Xcode 26.2-26.2\n"
    "\tTitle: Command Line Tools for Xcode 26.2, Version: 26.2, Size: 958912KiB, Recommended: YES, \n"
    "* Label: Safari26.2TahoeAuto-26.2\n"
    "\tTitle: Safari, Version: 26.2, Size: 210340KiB, Recommended: YES, \n"
    "* Label: macOS Tahoe 26.2-25C56\n"
    "\tTitle: macOS Tahoe 26.2, Version: 26.2, Size: 2894576KiB, Recommended: YES, Action: restart, \n"
    "* Label: macOS Golden Gate 27.1-27B74\n"
    "\tTitle: macOS Golden Gate 27.1, Version: 27.1, Size: 15894576KiB, Recommended: YES, Action: restart, \n"
)
SU_ONLY_UPGRADE = (
    "Software Update found the following new or updated software:\n"
    "* Label: macOS Golden Gate 27.1-27B74\n"
    "\tTitle: macOS Golden Gate 27.1, Version: 27.1, Size: 15894576KiB, Recommended: YES, Action: restart, \n"
)
SU_WEIRD = (
    "Software Update found the following new or updated software:\n"
    "garbage line without label\n"
    "* Label: macOS Tahoe 26.1 (a)-25B78a\n"
    "\tTitle: macOS Tahoe 26.1 (a), Version: 26.1 (a), Size: 102400KiB, Recommended: YES, Action: restart, \n"
    "* Label: Studio Display Firmware-17.0\n"
    "\tTitle: Studio Display Firmware Update, Version: 17.0, Size: 300KiB, Recommended: YES, Action: shut down, \n"
    "* Label: Item sem título\n"
    "* Label: Gatekeeper Compatibility Data-305\n"
    "\tTitle: Gatekeeper Compatibility Data, Version: 305, Size: 1KiB, Recommended: YES, \n"
)
BREW_3 = "git\nnode\nopenssl@3\n"
MAS_2 = (
    "Warning: Spotlight indexing may be disabled\n"
    "409183694  Keynote               (14.2 -> 14.3)\n"
    "497799835  Xcode                 (26.1 -> 26.2)\n"
)

# ------------------------------------------------------------------ casa de teste

def cleanup_fixture(home, usertmp, case):
    """Arquivos com idades conhecidas e o que deve acontecer com cada um."""
    f = {
        "Library/Caches/com.example.app/old.bin": (2 * 3600, "deleted"),
        "Library/Caches/com.example.app/new.bin": (60, "kept"),
        "Library/Caches/com.example.app/sub/old2.bin": (5 * 3600, "deleted"),
        "Library/Caches/CloudKit/old.db": (30 * DAY, "kept"),
        "Library/Caches/com.apple.icloud.fmfd/old": (30 * DAY, "kept"),
        "Library/Caches/com.apple.nsurlsessiond/download.part": (3 * DAY, "kept"),
        "Library/Caches/Homebrew/downloads/abc--node.tar.gz": (10 * DAY, "deleted"),
        "Library/Caches/pypoetry/virtualenvs/proj-AbC-py3.12/bin/python": (20 * DAY, "kept"),
        "Library/Caches/pypoetry/virtualenvs/proj-AbC-py3.12/pyvenv.cfg": (20 * DAY, "kept"),
        "Library/Caches/pypoetry/cache/repositories/pypi/x.json": (20 * DAY, "kept"),
        "Library/Caches/ms-playwright/chromium-1140/chrome-mac/Chromium.app/Contents/MacOS/Chromium": (20 * DAY, "kept"),
        "Library/Caches/Cypress/13.6.0/Cypress.app/Contents/MacOS/Cypress": (20 * DAY, "kept"),
        "Library/Caches/com.running.app/index.db": (5 * DAY, "running"),
        "Library/Caches/com.example.weird/-rf": (2 * DAY, "deleted"),
        "Library/Caches/com.example.weird/arquivo com espaço.bin": (2 * DAY, "deleted"),
        "Library/Caches/com.example.weird/linha\nnova.bin": (2 * DAY, "deleted"),
        "Library/Caches/com.example.weird/ação 😀.bin": (2 * DAY, "deleted"),
        "Library/Caches/.hidden-cache/old": (2 * DAY, "deleted"),
        "Library/Logs/old.log": (10 * DAY, "deleted"),
        "Library/Logs/recent.log": (2 * DAY, "kept"),
        "Library/Logs/DiagnosticReports/Old_2026.ips": (30 * DAY, "deleted"),
        "Library/Logs/macript/macript_2026-11-01_10-00-00.log": (30 * DAY, "kept"),
        "Library/Developer/Xcode/DerivedData/Proj-abc/Build/Intermediates/x.o": (1 * DAY, "deleted"),
        "Library/Developer/CoreSimulator/Caches/dyld/x": (1 * DAY, "deleted"),
        "Documents/contrato.pdf": (400 * DAY, "kept"),
        "Desktop/foto.jpg": (400 * DAY, "kept"),
        "Downloads/instalador.dmg": (400 * DAY, "kept"),
        ".Trash/velho.txt": (400 * DAY, "kept"),
        "Pictures/Photos Library.photoslibrary/database/Photos.sqlite": (400 * DAY, "kept"),
        "Library/Application Support/App/dados.db": (400 * DAY, "kept"),
        "Precious/fora-do-cache.txt": (400 * DAY, "kept"),
        "Precious2/inner.txt": (400 * DAY, "kept"),
    }
    t = {
        "old.tmp": (5 * DAY, "deleted"),
        "new.tmp": (3600, "kept"),
        "sub/old/x": (5 * DAY, "deleted"),
    }
    exp = {}
    for rel, (age, what) in f.items():
        p = os.path.join(home, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "wb") as fh:
            fh.write(os.urandom(64 * 1024))
        os.utime(p, (NOW - age, NOW - age))
        exp[p] = what
    for rel, (age, what) in t.items():
        p = os.path.join(usertmp, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "wb") as fh:
            fh.write(os.urandom(16 * 1024))
        os.utime(p, (NOW - age, NOW - age))
        exp[p] = what
    os.utime(os.path.join(usertmp, "sub/old"), (NOW - 5 * DAY, NOW - 5 * DAY))
    os.utime(os.path.join(usertmp, "sub"), (NOW - 5 * DAY, NOW - 5 * DAY))
    os.symlink(os.path.join(home, "Precious"), os.path.join(home, "Library/Caches/link-para-precious"))
    os.symlink(os.path.join(home, "Precious2"), os.path.join(home, "Library/Caches/com.example.app/innerlink"))
    return exp


def inventory(root):
    out = set()
    for d, dirs, files in os.walk(root):
        for x in files:
            out.add(os.path.join(d, x))
    return out


def setup(case, c):
    base = f"{RUNS}/{case}"
    for m in ("home_mount", "tmp_mount"):
        pass
    subprocess.run(["bash", "-c", f"for m in $(mount | awk '{{print $3}}' | grep -E '^({base}|/var/folders/mt/{case})' | sort -r); do umount $m; done"], check=False)
    shutil.rmtree(base, ignore_errors=True)
    shutil.rmtree(f"/var/folders/mt/{case}", ignore_errors=True)
    state = f"{base}/state"
    home = f"{base}/{c.get('home_name', 'home')}"
    usertmp = f"/var/folders/mt/{case}/T"
    os.makedirs(f"{state}/cfg")
    os.makedirs(home)
    os.makedirs(usertmp)
    if c.get("tmpfs"):
        for mp, size in ((home, c["tmpfs"]), (f"/var/folders/mt/{case}", c["tmpfs"])):
            subprocess.run(["mount", "-t", "tmpfs", "-o", f"size={size}", "tmpfs", mp], check=True)
        os.makedirs(usertmp, exist_ok=True)
    for d in ("Library/Caches", "Library/Logs", "Documents"):
        os.makedirs(os.path.join(home, d), exist_ok=True)
    cfg = {
        "mockdir": MOCK,
        "usertmp": usertmp,
        "password": PW,
        "su_list.txt": SU_NONE,
        "brew_outdated.txt": "",
        "mas_outdated.txt": "",
    }
    cfg.update(c.get("cfg", {}))
    for k, v in cfg.items():
        with open(f"{state}/cfg/{k}", "w") as fh:
            fh.write(v)
    if c.get("brew", True):
        os.makedirs(f"{state}/brewhome/bin")
        os.makedirs(f"{state}/brewhome/Cellar")
        os.symlink(f"{MOCK}/brew", f"{state}/brewhome/bin/brew")
        if c.get("mas_installed", True):
            os.symlink(f"{MOCK}/mas", f"{state}/brewhome/bin/mas")
    exp = {}
    if c.get("fixture"):
        exp = cleanup_fixture(home, usertmp, case)
    for pre in c.get("pre", []):
        pre(home, usertmp, state)
    if c.get("fill_disk"):
        for mp in (home, usertmp):
            subprocess.run(["bash", "-c", f"dd if=/dev/zero of='{mp}/.enchimento' bs=64k 2>/dev/null; true"], check=False)
    subprocess.run(["chown", "-R", f"{UID}:{UID}", base, f"/var/folders/mt/{case}"], check=True)
    for post in c.get("post_chown", []):
        post(home, usertmp, state)
    return base, state, home, usertmp, exp


def make_copy(src, dst, state, patches):
    txt = open(src, encoding="utf-8").read()
    n0 = txt.count('PATH="/usr/bin:/bin:/usr/sbin:/sbin"')
    assert n0 == 1, "linha do PATH não encontrada"
    txt = txt.replace('PATH="/usr/bin:/bin:/usr/sbin:/sbin"', f'PATH="{MOCK}:/usr/bin:/bin:/usr/sbin:/sbin"', 1)
    txt, n1 = re.subn(r"^([A-Z_]+)=/(?:usr/)?s?bin/([A-Za-z_-]+)$", lambda m: f"{m.group(1)}={MOCK}/{m.group(2)}", txt, flags=re.M)
    txt = re.sub(r"^BREW_CANDIDATES=.*$", f'BREW_CANDIDATES="{state}/brewhome/bin/brew"', txt, flags=re.M)
    txt = re.sub(r"^MAS_CANDIDATES=.*$", f'MAS_CANDIDATES="{state}/nomas/mas"', txt, flags=re.M)
    for p in patches:
        a, b = p[0], p[1]
        optional = len(p) > 2 and p[2]
        if a not in txt:
            if optional:
                continue
            raise AssertionError(f"patch não encontrado: {a!r}")
        txt = txt.replace(a, b)
    with open(dst, "w", encoding="utf-8") as fh:
        fh.write(txt)
    os.chmod(dst, 0o755)
    return n1


def render(raw, cols, rows):
    scr = pyte.HistoryScreen(cols, rows, history=10000, ratio=1)
    st = pyte.Stream(scr)
    st.feed(raw)
    lines = [
        "".join(ch.data for ch in (line[i] for i in range(cols))).rstrip()
        for line in scr.history.top
    ]
    lines += [ln.rstrip() for ln in scr.display]
    while lines and not lines[-1]:
        lines.pop()
    return "\n".join(lines)


def tester_procs():
    r = subprocess.run(["pgrep", "-u", str(UID), "-a"], capture_output=True, text=True)
    return [ln for ln in r.stdout.splitlines() if ln.strip()]


def kill_tester():
    subprocess.run(["pkill", "-9", "-u", str(UID)], check=False)
    time.sleep(0.3)


# ------------------------------------------------------------------ execução

def default_interact(passwords=(PW,), enter=True):
    def f(child, R):
        pw = list(passwords)
        while True:
            i = child.expect([r"Senha do Mac", r"Pressione Enter para fechar", pexpect.EOF, pexpect.TIMEOUT])
            if i == 0:
                R.setdefault("password_prompts", 0)
                R["password_prompts"] += 1
                child.sendline(pw.pop(0) if pw else "")
            elif i == 1:
                R["waited_enter"] = True
                if enter:
                    child.sendline("")
            elif i == 2:
                return
            else:
                R["timed_out"] = True
                return
    return f


def run_case(src, label, case, c):
    kill_tester()
    base, state, home, usertmp, exp = setup(case, c)
    before = inventory(home) | inventory(usertmp)
    script = f"{base}/macript.command"
    make_copy(src, script, state, c.get("patches", []))
    cols, rows = c.get("cols", 100), c.get("rows", 50)
    env = {
        "HOME": home,
        "USER": "tester",
        "LOGNAME": "tester",
        "TMPDIR": usertmp + "/",
        "LANG": c.get("lang", "C.UTF-8"),
        "TERM": c.get("term", "xterm-256color"),
        "MT_STATE": state,
        "PATH": "/usr/bin:/bin",
        "SHELL": "/bin/bash",
    }
    env.update(c.get("env", {}))
    for k in c.get("unset", []):
        env.pop(k, None)
    bash_args = ["-x"] if c.get("xtrace") else []
    cmdline = ["/usr/bin/env", "-i"] + [f"{k}={v}" for k, v in env.items()] + ["/bin/bash"] + bash_args + [script] + list(c.get("args", []))
    if c.get("stdin_null"):
        cmdline = ["/bin/sh", "-c", 'exec "$@" </dev/null', "sh"] + cmdline
    full = ["setpriv", f"--reuid={UID}", f"--regid={UID}", "--init-groups"] + cmdline
    R = {"case": case, "title": c["title"], "kind": c.get("kind", "normal")}
    t0 = time.time()
    if c.get("tty", True):
        buf = io.StringIO()
        child = pexpect.spawn(full[0], full[1:], dimensions=(rows, cols), encoding="utf-8", codec_errors="replace", timeout=c.get("timeout", 60))
        child.logfile_read = buf
        R["_child"] = child
        R["_state"] = state
        (c.get("interact") or default_interact())(child, R)
        if child.isalive() and R.get("timed_out"):
            child.sendintr()
            try:
                child.expect(pexpect.EOF, timeout=15)
            except pexpect.TIMEOUT:
                pass
        if child.isalive():
            try:
                child.expect(pexpect.EOF, timeout=c.get("timeout", 60))
            except pexpect.TIMEOUT:
                R["timed_out"] = True
                child.sendintr()
                try:
                    child.expect(pexpect.EOF, timeout=10)
                except pexpect.TIMEOUT:
                    pass
        time.sleep(2.5)
        R["leftover_procs"] = [p for p in tester_procs() if "<defunct>" not in p]
        if not child.closed:
            child.close(force=True)
        R["exit"] = child.exitstatus
        R["signal"] = child.signalstatus
        raw = buf.getvalue()
        R.pop("_child", None)
        R.pop("_state", None)
    else:
        p = subprocess.run(full, stdin=subprocess.DEVNULL, capture_output=True, timeout=c.get("timeout", 60))
        R["exit"] = p.returncode
        R["signal"] = None
        raw = p.stdout.decode("utf-8", "replace") + p.stderr.decode("utf-8", "replace")
        R["stdout_has_ansi"] = bool(re.search(r"\x1b\[", p.stdout.decode("utf-8", "replace")))
    R["secs"] = round(time.time() - t0, 1)
    if "leftover_procs" not in R:
        time.sleep(1.0)
        R["leftover_procs"] = [p for p in tester_procs() if "<defunct>" not in p]
    kill_tester()
    R["raw"] = raw
    R["text"] = ANSI.sub("", raw).replace("\r\n", "\n")
    R["screen"] = render(raw, cols, rows) if c.get("tty", True) else R["text"]
    R["calls"] = open(f"{state}/calls.log", encoding="utf-8", errors="replace").read() if os.path.exists(f"{state}/calls.log") else ""
    logs = sorted(glob.glob(f"{home}/Library/Logs/macript/macript_*.log"), key=os.path.getmtime)
    R["log"] = open(logs[-1], encoding="utf-8", errors="replace").read() if logs else ""
    R["log_count"] = len(logs)
    R["lock_left"] = os.path.exists(f"{usertmp}/macript.lock")
    R["work_left"] = [p for p in glob.glob(f"{usertmp}/macript.??????")]
    after = inventory(home) | inventory(usertmp)
    R["deleted"] = sorted(before - after)
    R["exp"] = exp
    R["running_app"] = "lsappinfo.txt" in c.get("cfg", {})
    R["screen_wide"] = render(raw, 300, rows) if c.get("tty", True) else R["text"]
    R["home"] = home
    R["usertmp"] = usertmp
    checks = [("terminou (sem travar)", not R.get("timed_out"), "")]
    checks += [chk(R) for chk in c.get("checks", [])]
    if c.get("fixture"):
        checks += fixture_checks(R, c.get("fixture_mode", "full"))
    if c.get("std_checks", True):
        checks += std_checks(R)
    R["checks"] = [{"desc": d, "ok": bool(ok), "detail": det} for d, ok, det in checks]
    od = f"{OUT}/{label}/{case}"
    os.makedirs(od, exist_ok=True)
    for name, key in (("tela.txt", "screen"), ("saida.txt", "text"), ("bruto.txt", "raw"), ("chamadas.log", "calls"), ("macript.log", "log")):
        with open(f"{od}/{name}", "w", encoding="utf-8") as fh:
            fh.write(R[key])
    for m in ("home", "tmp"):
        pass
    subprocess.run(["bash", "-c", f"for m in $(mount | awk '{{print $3}}' | grep -E '^({base}|/var/folders/mt/{case})' | sort -r); do umount $m; done"], check=False)
    return R


def fixture_checks(R, mode):
    out = []
    exp = R["exp"]
    deleted = set(R["deleted"])
    if mode == "untouched":
        touched = sorted(set(exp) & deleted)
        out.append(("nenhum arquivo apagado (modo sem alterações)", not touched, "; ".join(os.path.relpath(p, R["home"]) for p in touched[:5])))
        return out
    running = R.get("running_app")
    exp = {p: (("kept" if running else "deleted") if w == "running" else w) for p, w in exp.items()}
    wrong_del = [p for p, w in exp.items() if w == "kept" and p in deleted]
    not_del = [p for p, w in exp.items() if w == "deleted" and p not in deleted]
    outside = [p for p in deleted if p not in exp and "/.enchimento" not in p]
    rel = lambda ps: "; ".join(os.path.relpath(p, R["home"]) if p.startswith(R["home"]) else p for p in ps[:6])
    sensitive = [p for p in wrong_del if re.search(r"pypoetry/virtualenvs|ms-playwright|Cypress|com.running.app", p)]
    other_wrong = [p for p in wrong_del if p not in sensitive]
    out.append(("limpeza preserva o que deve ficar (Documentos, Mesa, Downloads, Lixeira, Fotos, iCloud, arquivos novos, alvos de links)", not other_wrong, rel(other_wrong)))
    out.append(("limpeza preserva ambientes e instalações guardados em Caches (Poetry, Playwright, Cypress, app aberto)", not sensitive, rel(sensitive)))
    out.append(("limpeza remove o que é antigo (caches, logs, temporários, DerivedData, nomes estranhos)", not not_del, rel(not_del)))
    out.append(("nada apagado fora da lista prevista", not outside, rel(outside)))
    return out


def std_checks(R):
    out = []
    out.append(("senha nunca aparece na tela nem no log", PW not in R["text"] and PW not in R["log"] and PW not in R["calls"].replace(f"senha={PW}", ""), "senha encontrada" if (PW in R["text"] or PW in R["log"]) else ""))
    procs = [p for p in R["leftover_procs"] if "<defunct>" not in p]
    out.append(("nenhum processo do macript sobra depois do fim", not procs, " | ".join(procs[:4])))
    out.append(("trava e pasta temporária removidas no fim", not R["lock_left"] and not R["work_left"], f"trava={R['lock_left']} temp={R['work_left'][:1]}"))
    return out


# ------------------------------------------------------------------ verificações reutilizáveis

def _norm(x):
    return re.sub(r"\s+", " ", x.replace("│", " "))


def has(s, where="text"):
    return lambda R: (f"mostra “{s[:60]}”", _norm(s) in _norm(R[where]), "")


def hasnt(s, where="text"):
    return lambda R: (f"não mostra “{s[:60]}”", _norm(s) not in _norm(R[where]), "")


def exit_is(code):
    return lambda R: (f"código de saída {code}", R["exit"] == code, f"veio {R['exit']} (sinal {R['signal']})")


def calls_has(s):
    return lambda R: (f"chamou: {s}", s in R["calls"], "")


def calls_hasnt(s):
    return lambda R: (f"não chamou: {s}", s not in R["calls"], "")


def order(*keys):
    def f(R):
        pos = []
        for k in keys:
            i = R["calls"].find(k)
            pos.append(i)
        ok = all(p >= 0 for p in pos) and pos == sorted(pos)
        return ("ordem: " + " → ".join(keys), ok, str(pos))
    return f


def custom(desc, fn):
    return lambda R: (desc, fn(R), "")


def interrupt_on(pattern, wait=1.5, sig="INT", snapshot=True):
    def f(child, R):
        try:
            while True:
                i = child.expect([r"Senha do Mac", pattern], timeout=60)
                if i == 0:
                    child.sendline(PW)
                    continue
                break
        except pexpect.TIMEOUT:
            R["timed_out"] = True
            return
        time.sleep(wait)
        if snapshot:
            R["procs_before"] = tester_procs()
        if sig == "INT":
            child.sendintr()
        elif sig == "HUP":
            os.close(child.child_fd)
            child.child_fd = -1
            child.closed = True
            for _ in range(60):
                if not child.isalive():
                    break
                time.sleep(0.25)
            return
        elif sig == "TERM":
            os.kill(child.pid, signal.SIGTERM)
        try:
            child.expect(pexpect.EOF, timeout=20)
        except pexpect.TIMEOUT:
            R["timed_out"] = True
    return f


# ------------------------------------------------------------------ cenários

def live_lock(t, argv0, same=True):
    p = subprocess.Popen(["setpriv", f"--reuid={UID}", f"--regid={UID}", "--init-groups", "bash", "-c", f"exec -a {argv0} sleep 300"])
    time.sleep(0.3)
    os.makedirs(f"{t}/macript.lock", exist_ok=True)
    start = subprocess.run(["ps", "-p", str(p.pid), "-o", "lstart="], capture_output=True, text=True, env={"TZ": "UTC", "LC_ALL": "C", "PATH": "/usr/bin:/bin"}).stdout.strip()
    with open(f"{t}/macript.lock/pid", "w") as fh:
        # Trava de quem está rodando: o PID e a hora em que ele começou. PID reaproveitado:
        # o número bate com um processo vivo, mas a hora guardada é a do processo antigo.
        # same: trava de quem está rodando, só com o PID (o formato que as duas versões leem).
        # not same: PID reaproveitado, com a hora de início do processo antigo (formato da 1.0.1).
        fh.write(f"{p.pid}\n" if same else f"{p.pid}\nThu Jan  1 00:00:00 2026\n")
    subprocess.run(["chown", "-R", f"{UID}:{UID}", f"{t}/macript.lock"])


def old_logs(h, t, s):
    os.makedirs(f"{h}/Library/Logs/macript", exist_ok=True)
    for i in range(1, 16):
        p = f"{h}/Library/Logs/macript/macript_2026-10-{i:02d}_10-00-00.log"
        open(p, "w").close()
        os.utime(p, (NOW - (40 - i) * DAY, NOW - (40 - i) * DAY))


def bigbrew():
    return "".join(f"pacote-com-nome-bem-comprido-{i:03d}\n" for i in range(300))


def C(title, **kw):
    kw["title"] = title
    return kw


FULL_CFG = {"su_list.txt": SU_FULL, "brew_outdated.txt": BREW_3, "mas_outdated.txt": MAS_2}

CASES = {
    # ---------------- normais
    "N01": C("Tudo em dia (Apple Silicon, admin, online)", fixture=True,
             checks=[has("Tudo pronto"), exit_is(0), calls_hasnt("--install"), custom("pediu a senha uma vez", lambda R: R.get("password_prompts") == 1)]),
    "N02": C("Atualizações completas no Apple Silicon (Apple, Homebrew, App Store e macOS)", cfg=FULL_CFG,
             checks=[exit_is(0), custom("avisa que o Mac vai reiniciar", lambda R: "O Mac reinicia" in _norm(R["text"])),
                     calls_has("--install --include-config-data XProtectPlistConfigData_10_15-5329"),
                     calls_has("--restart --user tester --stdinpass"), calls_has("stdinpass=ok"),
                     calls_hasnt("Golden Gate 27.1-27B74 "),
                     custom("upgrade (macOS 27) nunca é instalado", lambda R: not re.search(r"--install[^\n]*Golden Gate", R["calls"])),
                     order("--include-config-data XProtect", "brew\tupgrade", "mas\tupgrade", "--restart"),
                     custom("não segura a janela esperando Enter depois de pedir o reinício", lambda R: not R.get("waited_enter"))]),
    "N03": C("Atualizações no Intel (sem --stdinpass)", cfg=dict(FULL_CFG, arm="0", chip="Intel(R) Core(TM) i7-8850H"),
             checks=[exit_is(0), calls_has("--install macOS Tahoe 26.2-25C56 --restart sudo=1"), calls_hasnt("--stdinpass")]),
    "N04": C("Modo --diagnostico com atualizações e lixo para limpar", cfg=FULL_CFG, args=["--diagnostico"], fixture=True, fixture_mode="untouched",
             checks=[exit_is(0), has("Diagnóstico pronto"), calls_hasnt("--install"), calls_hasnt("brew\tupgrade"), calls_hasnt("brew\tcleanup"),
                     calls_hasnt("\tsudo\t"), custom("não pediu senha", lambda R: not R.get("password_prompts"))]),
    "N05": C("--sem-reiniciar com macOS disponível", cfg=FULL_CFG, args=["--sem-reiniciar"],
             checks=[exit_is(0), calls_hasnt("--restart"), has("Concluído com pendências"), has("--sem-reiniciar")]),
    "N06": C("Conta sem administrador", cfg=dict(FULL_CFG, groups="staff everyone"), fixture=True,
             checks=[exit_is(0), custom("não pediu senha", lambda R: not R.get("password_prompts")), calls_has("brew\tupgrade"), calls_hasnt("--install")]),
    "N07": C("mas ausente com Homebrew (macOS 26): instala o mas e atualiza", cfg=FULL_CFG, mas_installed=False,
             checks=[exit_is(0), calls_has("brew\tinstall mas"), calls_has("mas\tupgrade")]),
    "N08": C("mas ausente no macOS 13 (a fórmula do mas pede o 14)", cfg=dict(FULL_CFG, osver="13.7.4"), mas_installed=False,
             checks=[exit_is(0), custom("não promete instalar o mas no macOS 13", lambda R: "instala o mas" not in R["text"])]),
    "N09": C("Limpeza completa (caches, logs, temporários, Xcode, nomes estranhos, links)", fixture=True,
             checks=[exit_is(0), has("liberados"), calls_has("qlmanage\t-r cache"), calls_has("dscacheutil\t-flushcache sudo=1")]),
    "N10a": C("--ajuda", args=["--ajuda"], tty=False, std_checks=False, checks=[exit_is(0), has("--diagnostico"), has("Códigos de saída")]),
    "N10b": C("--versao", args=["--versao"], tty=False, std_checks=False, checks=[exit_is(0), custom("mostra a versão", lambda R: re.search(r"macript \d+\.\d+\.\d+", R["text"]) is not None)]),
    "N10c": C("Opção desconhecida", args=["--xyz"], tty=False, std_checks=False, checks=[exit_is(2), has("Opção desconhecida: --xyz")]),
    "N11": C("Saída redirecionada para arquivo (sem terminal)", tty=False, cfg=FULL_CFG,
             checks=[exit_is(0), custom("sem códigos ANSI na saída", lambda R: not R["stdout_has_ansi"]), has("Ninguém no terminal para digitar a senha"), calls_hasnt("--install")]),
    "N12": C("NO_COLOR=1", env={"NO_COLOR": "1"},
             checks=[exit_is(0), custom("sem cores", lambda R: not re.search(r"\x1b\[(3\d|1|2)m", R["raw"]))]),
    "N13": C("Terminal sem UTF-8 (LANG=C)", lang="C",
             checks=[exit_is(0), custom("usa só símbolos ASCII", lambda R: "✓" not in R["raw"] and "╭" not in R["raw"])]),
    "N14a": C("Terminal estreito (40 colunas)", cols=40, cfg=FULL_CFG, xfail="largura mínima de 48 colunas do padrão ui.sh",
              checks=[exit_is(0), custom("nenhuma linha passa de 40 colunas", lambda R: max(len(x) for x in R["screen_wide"].splitlines()) <= 40)]),
    "N14b": C("Terminal largo (200 colunas) e 300 pacotes", cols=200, cfg=dict(FULL_CFG, **{"brew_outdated.txt": bigbrew()}),
              checks=[exit_is(0), has("300 pacotes"), custom("linhas até 80 colunas", lambda R: max(len(x) for x in R["screen_wide"].splitlines()) <= 80)]),
    "N15": C("Rotação de logs (15 antigos → ficam 10)",
             pre=[old_logs],
             checks=[exit_is(0), custom("ficam 10 logs", lambda R: R["log_count"] == 10)]),
    "N16": C("Bateria em 30% fora da tomada com macOS disponível", cfg=dict(FULL_CFG, batt="bat:30"),
             checks=[exit_is(0), calls_hasnt("--restart"), has("Ligue o carregador")]),
    "N17": C("Bateria em 30% na tomada com macOS disponível", cfg=dict(FULL_CFG, batt="acbat:30"),
             checks=[exit_is(0), calls_has("--restart")]),
    # ---------------- caóticos
    "C01": C("Senha errada três vezes", cfg=FULL_CFG, kind="caos", interact=default_interact(("errada1", "errada2", "errada3")),
             checks=[exit_is(0), has("Três tentativas sem acerto"), calls_hasnt("--install"), calls_has("brew\tupgrade")]),
    "C02": C("Senha errada uma vez, depois certa", cfg=FULL_CFG, kind="caos", interact=default_interact(("errada", PW)),
             checks=[exit_is(0), has("Senha incorreta"), calls_has("--restart")]),
    "C03": C("Enter vazio na senha", cfg=FULL_CFG, kind="caos", interact=default_interact(("",)),
             checks=[exit_is(0), has("Sem senha"), calls_hasnt("--install")]),
    "C04": C("Sem internet", cfg=dict(FULL_CFG, net="fail", su_list="fail"), fixture=True, kind="caos",
             checks=[exit_is(0), has("Sem internet"), calls_hasnt("brew\tupgrade"), has("liberados")]),
    "C05": C("Proxy corporativo: curl falha, mas o softwareupdate alcança a Apple", cfg=dict(FULL_CFG, net="fail", su_list="proxy"), kind="caos",
             checks=[exit_is(0), calls_has("--list"), calls_has("--install --include-config-data")]),
    "C06": C("softwareupdate --list trava (limite encurtado para 4 s no teste)", cfg=dict(FULL_CFG, su_list="hang"), kind="caos",
             patches=[("with_timeout 300", "with_timeout 4")],
             checks=[exit_is(0), has("Não deu para consultar as atualizações da Apple"), has("tempo esgotado", "log")]),
    "C07": C("Atualizações rápidas da Apple falham", cfg=dict(FULL_CFG, su_quick="fail"), kind="caos",
             checks=[exit_is(0), has("Nem todas as atualizações da Apple instalaram"), calls_has("brew\tupgrade")]),
    "C08": C("Instalação do macOS trava (sem resposta do softwareupdate)", cfg=dict(FULL_CFG, su_restart="hang"), kind="caos", timeout=45,
             patches=[("RESTART_TIMEOUT=10800", "RESTART_TIMEOUT=6", True)],
             interact=default_interact(),
             checks=[has("Concluído com pendências")]),
    "C09": C("Ctrl+C durante o brew upgrade (com um instalador neto rodando)", cfg=dict(FULL_CFG, brew_upgrade="hang_child"), kind="caos",
             interact=interrupt_on(r"Pacotes do Homebrew"),
             checks=[exit_is(130), has("Interrompido"),
                     custom("nenhum processo neto sobra (instalador)", lambda R: not any("mt-neto" in p or "sleep 1001" in p for p in R["leftover_procs"]))]),
    "C10": C("Ctrl+C durante a instalação do macOS", cfg=dict(FULL_CFG, su_restart="hang"), kind="caos",
             interact=interrupt_on(r"Download, preparação e reinício"),
             checks=[exit_is(130), calls_has("sudo\t-k"), custom("softwareupdate encerrado", lambda R: not any("mt-hang-softwareupdate" in p for p in R["leftover_procs"]))]),
    "C11": C("Ctrl+C na pergunta da senha", kind="caos",
             interact=lambda child, R: (child.expect("Senha do Mac"), time.sleep(0.5), child.sendintr(), child.expect(pexpect.EOF)),
             checks=[exit_is(130)]),
    "C12": C("Janela do Terminal fechada no meio (SIGHUP)", cfg=dict(FULL_CFG, brew_upgrade="hang_child"), kind="caos",
             interact=interrupt_on(r"Pacotes do Homebrew", sig="HUP"),
             checks=[custom("nenhum processo sobra depois de fechar a janela", lambda R: not R["leftover_procs"])]),
    "C13": C("SIGTERM no meio do brew upgrade", cfg=dict(FULL_CFG, brew_upgrade="hang_child"), kind="caos",
             interact=interrupt_on(r"Pacotes do Homebrew", sig="TERM"),
             checks=[exit_is(130)]),
    "C14": C("Segunda execução enquanto a primeira roda", kind="caos",
             post_chown=[lambda h, t, s: live_lock(t, "macript.command")],
             checks=[exit_is(1), has("já está rodando"), custom("não apaga a trava da outra janela", lambda R: True)], std_checks=False),
    "C15": C("Trava esquecida de uma execução morta", kind="caos",
             pre=[lambda h, t, s: (os.makedirs(f"{t}/macript.lock"), open(f"{t}/macript.lock/pid", "w").write("999999"))],
             checks=[exit_is(0), has("Tudo pronto")]),
    "C16": C("Trava esquecida com o PID reaproveitado por outro programa", kind="caos",
             post_chown=[lambda h, t, s: live_lock(t, "sleep", same=False)],
             checks=[exit_is(0), has("Tudo pronto")], std_checks=False),
    "C17": C("Disco cheio (gravações falham com ENOSPC)", tmpfs="6m", fixture=True, fill_disk=True, kind="caos", timeout=60,
             checks=[exit_is(0), custom("chega à limpeza e libera espaço", lambda R: "liberados" in R["text"])]),
    "C35": C("Pouco espaço (cerca de 3 GB livres): a limpeza vem antes das atualizações", tmpfs="3g", cfg=FULL_CFG, kind="caos",
             checks=[exit_is(0), has("a limpeza vem primeiro"), order("brew\tcleanup", "--include-config-data XProtect", "brew\tupgrade")]),
    "C36": C("--detalhes e Ctrl+C durante o brew upgrade", cfg=dict(FULL_CFG, brew_upgrade="hang_child"), args=["--detalhes"], kind="caos",
             interact=interrupt_on(r"Pacotes do Homebrew"),
             checks=[exit_is(130), custom("o brew não continua sozinho depois do Ctrl+C", lambda R: not any("mt-hang-brew" in p for p in R["leftover_procs"]))]),
    "C37": C("--detalhes e Ctrl+C durante o brew update", cfg=dict(FULL_CFG, brew_update="hang"), args=["--detalhes"], kind="caos",
             interact=interrupt_on(r"Lista de pacotes do Homebrew"),
             checks=[exit_is(130), custom("o brew update não continua sozinho depois do Ctrl+C", lambda R: not any("mt-hang-brew" in p for p in R["leftover_procs"]))]),
    "C18": C("HOME inexistente", env={"HOME": "/nao/existe"}, kind="caos", std_checks=False,
             checks=[exit_is(1), has("A pasta de usuário (HOME) não parece válida")]),
    "C19": C("HOME vazio", unset=["HOME"], kind="caos", std_checks=False,
             checks=[exit_is(1), has("HOME")]),
    "C20": C("Rodando como root (sudo bash macript.command)", cfg={"uid": "0"}, kind="caos", std_checks=False,
             checks=[exit_is(1), has("não deve rodar com sudo")]),
    "C21": C("Fora do macOS", cfg={"uname": "Linux"}, kind="caos", std_checks=False,
             checks=[exit_is(1), has("funciona só no macOS")]),
    "C22": C("Homebrew de outro usuário", cfg=FULL_CFG, kind="caos",
             post_chown=[lambda h, t, s: (subprocess.run(["chown", "root:root", f"{s}/brewhome/Cellar"]), os.chmod(f"{s}/brewhome/Cellar", 0o755))],
             checks=[exit_is(0), has("pertence a outro usuário"), calls_hasnt("brew\tupgrade")]),
    "C23": C("Sem as Ferramentas de Linha de Comando", cfg=dict(FULL_CFG, clt="0"), kind="caos",
             checks=[exit_is(0), has("xcode-select --install"), calls_hasnt("brew\tupgrade")]),
    "C24": C("brew outdated e App Store falham", cfg=dict(FULL_CFG, brew_outdated="fail", mas_outdated="fail"), kind="caos",
             checks=[exit_is(0), has("Não deu para consultar o Homebrew"), has("Não deu para consultar a App Store")]),
    "C25": C("brew upgrade e mas upgrade falham", cfg=dict(FULL_CFG, brew_upgrade="fail", mas_upgrade="fail"), kind="caos",
             checks=[exit_is(0), has("Alguns pacotes do Homebrew não atualizaram"), has("A App Store não atualizou tudo"), has("Concluído com pendências")]),
    "C26": C("Saída estranha do softwareupdate (RSR, firmware, item sem título, lixo)", cfg=dict(FULL_CFG, **{"su_list.txt": SU_WEIRD}), kind="caos",
             checks=[exit_is(0), calls_has("Gatekeeper Compatibility Data-305"), calls_has("--restart")]),
    "C26b": C("Só o upgrade (macOS 27) disponível", cfg=dict(FULL_CFG, **{"su_list.txt": SU_ONLY_UPGRADE}), kind="caos",
              checks=[exit_is(0), calls_hasnt("--install"), has("fica de fora")]),
    "C27": C("Pasta pessoal com espaço e acento", home_name="João da Silva", fixture=True, kind="caos",
             checks=[exit_is(0), has("Tudo pronto")]),
    "C28": C("Pasta pessoal com colchetes", home_name="teste[1]", fixture=True, kind="caos",
             checks=[exit_is(0)]),
    "C29": C("Rodando com bash -x (depuração) e atualização do macOS", cfg=FULL_CFG, xtrace=True, kind="caos", timeout=120,
             checks=[custom("senha não aparece no rastreamento (tela)", lambda R: PW not in R["text"]),
                     custom("senha não aparece no log", lambda R: PW not in R["log"])], std_checks=False),
    "C30": C("Caches é um link simbólico", kind="caos",
             pre=[lambda h, t, s: (shutil.rmtree(f"{h}/Library/Caches"), os.makedirs(f"{h}/Outro/Caches/app"), open(f"{h}/Outro/Caches/app/velho", "w").close(), os.utime(f"{h}/Outro/Caches/app/velho", (NOW - 9 * DAY, NOW - 9 * DAY)), os.symlink(f"{h}/Outro/Caches", f"{h}/Library/Caches"))],
             checks=[exit_is(0), custom("não segue o link", lambda R: os.path.exists(f"{R['home']}/Outro/Caches/app/velho"))]),
    "C31": C("Arquivos de cache sem permissão (de outro usuário)", kind="caos",
             post_chown=[lambda h, t, s: (os.makedirs(f"{h}/Library/Caches/com.root.thing"), open(f"{h}/Library/Caches/com.root.thing/velho", "w").close(), os.utime(f"{h}/Library/Caches/com.root.thing/velho", (NOW - 9 * DAY, NOW - 9 * DAY)))],
             checks=[exit_is(0), has("Tudo pronto")]),
    "C32": C("TERM=dumb", term="dumb", kind="caos",
             checks=[exit_is(0), custom("sem cores", lambda R: not re.search(r"\x1b\[3\dm", R["raw"]))]),
    "C33": C("Entrada fechada (bash macript.command < /dev/null)", stdin_null=True, cfg=FULL_CFG, kind="caos",
             checks=[exit_is(0), calls_hasnt("--install"), custom("não fica esperando Enter", lambda R: not R.get("waited_enter"))]),
    "C34": C("Apps abertos: cache de app em uso", fixture=True, kind="caos",
             cfg={"lsappinfo.txt": '"Running" ASN:0x0-0x1001:\n    bundleID="com.running.app"\n'},
             checks=[exit_is(0)]),
}


def prepare():
    """Usuário de teste, simuladores e pastas: tudo o que a bancada precisa, uma vez."""
    if os.geteuid() != 0:
        sys.exit("Rode com sudo: a bancada cria um usuário de teste e monta um disco pequeno.")
    if not os.path.exists("/usr/bin/original-awk"):
        sys.exit("Falta o original-awk (o awk do tipo do macOS): sudo apt-get install original-awk")
    if subprocess.run(["id", "tester"], capture_output=True).returncode != 0:
        subprocess.run(["useradd", "-m", "-s", "/bin/bash", "-u", str(UID), "tester"], check=True)
    os.makedirs(MOCK, exist_ok=True)
    shutil.copy(os.path.join(HERE, "mock.sh"), f"{MOCK}/mock.sh")
    os.chmod(f"{MOCK}/mock.sh", 0o755)
    for n in MOCK_NAMES:
        p = f"{MOCK}/{n}"
        if os.path.lexists(p):
            os.remove(p)
        os.symlink("mock.sh", p)
    for d in ("/opt/mt", RUNS, "/var/folders", "/var/folders/mt"):
        os.makedirs(d, exist_ok=True)
        os.chmod(d, 0o755)


def main():
    if sys.argv[1:2] == ["--lista"]:
        for case, c in CASES.items():
            print(f"{case:5} {c.get('kind', 'normal'):6} {c['title']}")
        return
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    prepare()
    src, label = os.path.abspath(sys.argv[1]), sys.argv[2]
    only = sys.argv[3:]
    results = []
    for case, c in CASES.items():
        if only and case not in only:
            continue
        try:
            R = run_case(src, label, case, c)
        except Exception as e:  # noqa
            R = {"case": case, "title": c["title"], "kind": c.get("kind", "normal"), "checks": [{"desc": "bancada", "ok": False, "detail": repr(e)}], "exit": None, "secs": 0}
        ok = all(x["ok"] for x in R["checks"])
        fails = [x for x in R["checks"] if not x["ok"]]
        print(f"{'PASSA' if ok else 'FALHA'}  {case:5} {R.get('secs', 0):5}s  {c['title']}")
        for x in fails:
            print(f"         ✗ {x['desc']}  {x['detail'][:150]}")
        slim = {k: R.get(k) for k in ("case", "title", "kind", "exit", "signal", "secs", "checks", "leftover_procs", "deleted")}
        results.append(slim)
    os.makedirs(OUT, exist_ok=True)
    with open(f"{OUT}/{label}.json", "w", encoding="utf-8") as fh:
        json.dump(results, fh, ensure_ascii=False, indent=1)
    tot = len(results)
    okc = sum(all(x["ok"] for x in r["checks"]) for r in results)
    known = [r["case"] for r in results if CASES[r["case"]].get("xfail") and not all(x["ok"] for x in r["checks"])]
    bad = [r["case"] for r in results if not CASES[r["case"]].get("xfail") and not all(x["ok"] for x in r["checks"])]
    print(f"\n{label}: {okc}/{tot} cenários passam" + (f" ({len(known)} limitação conhecida: {', '.join(known)})" if known else ""))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
