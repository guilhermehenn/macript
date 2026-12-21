# Bancada de testes

Roda o `macript.command` de verdade, em bash, num pseudo-terminal, como um usuário comum, com os
comandos do macOS simulados por [`mock.sh`](mock.sh). Cada cenário monta uma pasta pessoal com
arquivos de idades conhecidas, configura o que cada comando simulado responde, roda o script,
digita a senha (ou Ctrl+C, ou fecha a janela) e confere o resultado.

## Como rodar

Precisa de Linux (ou WSL) e de root: a bancada cria o usuário `tester`, instala os simuladores
em `/opt/mt` e monta um disco pequeno para o cenário de disco cheio.

```sh
sudo apt-get install -y original-awk
sudo python3 -m pip install --break-system-packages -r tests/requirements.txt
sudo python3 tests/run_tests.py macript.command local          # todos
sudo python3 tests/run_tests.py macript.command local C08 C17  # só alguns
python3 tests/run_tests.py --lista                             # a lista
```

O resultado de cada cenário fica em `tests/out/<rótulo>/<cenário>/`: `tela.txt` (o que a pessoa
vê, renderizado por um emulador de terminal), `bruto.txt` (com as cores), `chamadas.log` (cada
comando simulado, com argumentos) e `macript.log`.

## O que é simulado

`uname`, `id`, `sw_vers`, `sysctl`, `pmset`, `caffeinate`, `osascript`, `dscacheutil`,
`killall`, `qlmanage`, `xcrun`, `lsappinfo`, `xcode-select`, `curl`, `getconf`,
`softwareupdate`, `sudo`, `brew` e `mas`. O `awk` é o BWK (o mesmo tipo do macOS). A cópia de
teste do script muda só o `PATH` e os caminhos fixos dos programas; três cenários encurtam
limites de tempo para caber no teste.

## O que não é simulado

`find`, `du`, `sed` e `df` são os do Linux; TCC, Gatekeeper e o `softwareupdate` de verdade
ficam de fora. O job `macos` do CI cobre o bash 3.2 do sistema e roda o `--diagnostico` no
macOS 15 e 26. Antes de uma versão, rode a execução completa num Mac.
