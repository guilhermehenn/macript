## What changes and why · O que muda e por quê

<!-- One change per pull request. Link the issue: "Closes #123". / Uma mudança por pull request. Ligue a issue: "Closes #123". -->

## How it was tested · Como foi testado

- [ ] `shellcheck -s bash -S warning -e SC2034 macript.command` with no warnings / sem avisos
- [ ] Bench / Bancada: `sudo python3 tests/run_tests.py macript.command local` (a new scenario for each fixed bug / cenário novo para cada erro corrigido)
- [ ] On a Mac / Num Mac: `bash macript.command --diagnostico`
- [ ] On a Mac, a full run, if the change touches updates or cleanup / Num Mac, a execução completa, se a mudança mexe em atualização ou limpeza

## Checklist · Lista de conferência

- [ ] bash 3.2: nothing from bash 4 or later / nada de recursos do bash 4 ou mais novo
- [ ] Interface text in Brazilian Portuguese; every warning says what to do / Texto da interface em português do Brasil; todo aviso diz o que fazer
- [ ] `CHANGELOG.md` updated under "Não lançado" / atualizado na seção "Não lançado"
- [ ] No new questions besides the password / Nenhuma pergunta nova além da senha
