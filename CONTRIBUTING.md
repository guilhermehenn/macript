# Contributing · Como contribuir

[English](#english) · [Português](#português)

Everyone who takes part follows the [code of conduct](CODE_OF_CONDUCT.md). · Quem participa segue
o [código de conduta](CODE_OF_CONDUCT.md).

## English

Thanks for your interest. macript changes people's Macs with the administrator password, so every
change goes through review and the test bench.

### Before you start

- **Found a problem?** Open an issue with the **Problem** form and part of the log.
- **Have an idea?** Open an issue with the **Idea** form before writing code, so we agree on the
  behavior before the work.
- **Found a security issue?** Don't open a public issue: see [SECURITY.md](SECURITY.md).

### Code rules

- **One file.** `macript.command` ships on its own; the interface library (`ui.sh`) is embedded
  in it, identical to the standard, and every change to it is noted in the header.
- **bash 3.2.** It's the macOS bash. No associative arrays, `${var,,}`, `mapfile`, `$BASHPID` or
  `wait -n`. System tools by full path, and only options that exist in the BSD versions (find,
  sed, awk, du, df).
- **Clean ShellCheck** at warning level: `shellcheck -s bash -S warning -e SC2034 macript.command`
  (SC2034 is left out only for library variables macript doesn't use).
- **LF, UTF-8 without BOM and the executable bit** on `macript.command` (`.gitattributes` takes
  care of line endings; on Windows, run `git update-index --chmod=+x macript.command`).
- **Interface text in Brazilian Portuguese**, short sentences, active voice. Every warning and
  every error says what to do next. Step titles as nouns ("Limpeza", "Cache de DNS").
- **No new questions.** The password is macript's only question. New behavior comes in as a safe
  default or as a command-line option.

### Tests

The bench runs on Linux (or WSL) and needs root:

```sh
sudo apt-get install -y original-awk
sudo python3 -m pip install --break-system-packages -r tests/requirements.txt
sudo python3 tests/run_tests.py macript.command local
```

To run only some scenarios: `sudo python3 tests/run_tests.py macript.command local C08 C17`. The
full list: `python3 tests/run_tests.py --lista`. Every fixed bug gets a scenario that fails before
the fix and passes after it. On a Mac, before opening the pull request, also run
`bash macript.command --diagnostico`.

### Pull requests

- One change per pull request, with the why in the description.
- Update `CHANGELOG.md` under "Não lançado" (in Portuguese is fine; English works too).
- CI has to pass (ShellCheck, the bench on Linux and the diagnostic on macOS).

## Português

Obrigado pelo interesse. O macript mexe no Mac das pessoas com a senha de administrador, então
toda mudança passa por revisão e pela bancada de testes.

### Antes de começar

- **Achou um problema?** Abra uma issue pelo formulário **Problema**, com um trecho do log.
- **Tem uma ideia?** Abra uma issue pelo formulário **Ideia** antes de escrever código: assim a
  gente combina o comportamento antes do trabalho.
- **Achou uma falha de segurança?** Não abra uma issue pública: veja [SECURITY.md](SECURITY.md).

### Regras do código

- **Um arquivo só.** O `macript.command` é distribuído sozinho; a biblioteca de interface
  (`ui.sh`) fica embutida nele, idêntica ao padrão, e cada mudança nela é anotada no cabeçalho.
- **bash 3.2.** É o bash do macOS. Nada de arrays associativos, `${var,,}`, `mapfile`,
  `$BASHPID` ou `wait -n`. Ferramentas do sistema pelo caminho completo e só opções que existem
  nas versões BSD (find, sed, awk, du, df).
- **ShellCheck limpo** em nível warning: `shellcheck -s bash -S warning -e SC2034 macript.command`
  (o SC2034 fica de fora só por causa de variáveis da biblioteca que o macript não usa).
- **LF, UTF-8 sem BOM e bit de execução** no `macript.command` (o `.gitattributes` cuida dos
  finais de linha; no Windows, rode `git update-index --chmod=+x macript.command`).
- **Texto da interface em português do Brasil**, frases curtas e voz ativa. Todo aviso e todo
  erro diz o que fazer a seguir. Títulos de etapa como substantivo ("Limpeza", "Cache de DNS").
- **Nada de pergunta nova.** A única pergunta do macript é a senha. Comportamentos novos entram
  como padrão seguro ou como opção de linha de comando.

### Testes

A bancada roda no Linux (ou no WSL) e precisa de root:

```sh
sudo apt-get install -y original-awk
sudo python3 -m pip install --break-system-packages -r tests/requirements.txt
sudo python3 tests/run_tests.py macript.command local
```

Para rodar só alguns cenários: `sudo python3 tests/run_tests.py macript.command local C08 C17`.
A lista completa: `python3 tests/run_tests.py --lista`. Todo erro corrigido ganha um cenário que
falha antes da correção e passa depois. Num Mac, antes de abrir o pull request, rode também
`bash macript.command --diagnostico`.

### Pull requests

- Uma mudança por pull request, com o porquê na descrição.
- Atualize o `CHANGELOG.md` na seção "Não lançado".
- O CI precisa passar (ShellCheck, bancada no Linux e diagnóstico no macOS).
