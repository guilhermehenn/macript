# Mudanças

O formato segue o [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/), e as versões
seguem o [Versionamento Semântico](https://semver.org/lang/pt-BR/).

## [Não lançado]

### Adicionado

- Código de conduta (Contributor Covenant).

### Alterado

- O repositório passou a ser apresentado em inglês: o README principal está em inglês, com a
  versão em português em `README.pt-BR.md`, e o CONTRIBUTING, o SECURITY e os formulários de
  issue estão nos dois idiomas. A interface do macript continua em português.
- As notas da página de Releases saem com cada item numa linha só.
- As ações do GitHub foram atualizadas: checkout 7, upload-artifact 7 e attest 4.

## [1.0.1] - 2026-12-21

### Corrigido

- Disco cheio não derruba mais o script: o log passou a ser opcional, a limpeza segue e, com
  pouco espaço livre (menos de 5 GB), vem antes das atualizações.
- A limpeza preserva ambientes do Poetry, navegadores do Playwright, o Cypress, os índices das
  IDEs da JetBrains e os caches dos apps abertos.
- Com `bash -x`, a senha não aparece mais na tela nem no log.
- Instalações da Apple, do Homebrew e da App Store ganharam limite de tempo.
- O Mac não fica mais desbloqueado durante a execução: a tela apaga e bloqueia normalmente.
- A caixa final mostra "Concluído com pendências" quando o macOS instala mas algo falhou antes.
- Depois de pedir o reinício, a janela fecha sem esperar Enter.
- Atrás de proxy corporativo, as atualizações da Apple seguem pelo proxy do sistema.
- Uma trava esquecida com o número de processo reaproveitado não bloqueia mais a execução.
- O mas só é instalado pelo Homebrew no macOS 14 ou mais novo.
- Pasta pessoal com `[` `]` no nome não apaga mais os logs do próprio macript.

### Alterado

- O diagnóstico avisa que usa a lista do Homebrew que já está no Mac.
- O LEIA-ME conta que casks podem fechar apps abertos e que simuladores do Xcode sem sistema
  são apagados.

## 1.0.0 - 2026-12-20

- Primeira versão (distribuída antes do repositório público).

[Não lançado]: https://github.com/guilhermehenn/macript/compare/v1.0.1...HEAD
[1.0.1]: https://github.com/guilhermehenn/macript/releases/tag/v1.0.1
