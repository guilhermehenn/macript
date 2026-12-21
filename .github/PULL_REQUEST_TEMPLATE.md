## O que muda e por quê

<!-- Uma mudança por pull request. Ligue a issue: "Resolve #123". -->

## Como foi testado

- [ ] `shellcheck -s bash -S warning -e SC2034 macript.command` sem avisos
- [ ] Bancada: `sudo python3 tests/run_tests.py macript.command local` (cenário novo para cada erro corrigido)
- [ ] Num Mac: `bash macript.command --diagnostico`
- [ ] Num Mac, a execução completa (se a mudança mexe em atualização ou limpeza)

## Lista de conferência

- [ ] bash 3.2: nada de recursos do bash 4 ou mais novo
- [ ] Texto em português do Brasil; todo aviso diz o que fazer
- [ ] `CHANGELOG.md` atualizado na seção "Não lançado"
- [ ] Nenhuma pergunta nova além da senha
