# Como contribuir

Obrigado pelo interesse. O macript mexe no Mac das pessoas com a senha de administrador, então
toda mudança passa por revisão e pela bancada de testes.

## Antes de começar

- Para um erro, abra uma issue com o modelo "Algo deu errado" e um trecho do log.
- Para uma ideia nova, abra uma issue com o modelo "Ideia" antes de escrever código: assim a
  gente combina o comportamento antes do trabalho.
- Falha de segurança não vai em issue pública: veja [SECURITY.md](SECURITY.md).

## Regras do código

- **Um arquivo só.** O `macript.command` é distribuído sozinho; a biblioteca de interface
  (`ui.sh`) fica embutida nele, idêntica ao padrão, e cada mudança nela é anotada no cabeçalho.
- **bash 3.2.** É o bash do macOS. Nada de arrays associativos, `${var,,}`, `mapfile`,
  `$BASHPID` ou `wait -n`. Ferramentas do sistema pelo caminho completo e só opções que existem
  nas versões BSD (find, sed, awk, du, df).
- **ShellCheck limpo** em nível warning: `shellcheck -s bash -S warning -e SC2034 macript.command`
  (o SC2034 fica de fora só por causa de variáveis da biblioteca que o macript não usa).
- **LF, UTF-8 sem BOM e bit de execução** no `macript.command` (o `.gitattributes` cuida dos
  finais de linha; no Windows, rode `git update-index --chmod=+x macript.command`).
- **Texto em português do Brasil**, frases curtas e voz ativa. Todo aviso e todo erro diz o que
  fazer a seguir. Títulos de etapa como substantivo ("Limpeza", "Cache de DNS").
- **Nada de pergunta nova.** A única pergunta do macript é a senha. Comportamentos novos entram
  como padrão seguro ou como opção de linha de comando.

## Testes

A bancada roda no Linux (ou no WSL) e precisa de root:

```sh
sudo apt-get install -y original-awk
sudo python3 -m pip install --break-system-packages pexpect pyte
sudo python3 tests/run_tests.py macript.command local
```

Para rodar só alguns cenários: `sudo python3 tests/run_tests.py macript.command local C08 C17`.
A lista completa: `python3 tests/run_tests.py --lista`. Todo erro corrigido ganha um cenário que
falha antes da correção e passa depois.

Num Mac, antes de abrir o pull request, rode também:

```sh
bash macript.command --diagnostico
```

## Pull requests

- Uma mudança por pull request, com o porquê na descrição.
- Atualize o `CHANGELOG.md` na seção "Não lançado".
- O CI precisa passar (ShellCheck, bancada no Linux e diagnóstico no macOS).
