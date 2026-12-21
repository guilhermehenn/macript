# Security policy · Política de segurança

[English](#english) · [Português](#português)

## English

### Supported versions

| Version | Gets security fixes |
| --- | --- |
| 1.0.x | Yes |
| Earlier | No |

### Reporting a vulnerability

Please don't open a public issue. Use **Security › Report a vulnerability** in this repository
(private vulnerability reporting). Tell us what happens, how to reproduce it and the macOS
version.

You'll get a first answer within 7 days. A confirmed vulnerability gets a fix and a new version,
and whoever reported it is credited in the release notes, if they want.

### What counts as a vulnerability

- The password showing on the screen, in a file, in a log or in the process list.
- `sudo` staying open after macript ends.
- The cleanup deleting anything outside `~/Library/Caches`, `~/Library/Logs`, the user's
  temporary folder or the Xcode folders, or following a symbolic link out of them.
- A crafted file or folder name making macript run another command.

## Português

### Versões que recebem correções

| Versão | Recebe correções de segurança |
| --- | --- |
| 1.0.x | Sim |
| Anteriores | Não |

### Como avisar sobre uma falha

Não abra uma issue pública. Use **Security › Report a vulnerability** neste repositório
(relato privado de vulnerabilidade). Conte o que acontece, como reproduzir e a versão do macOS.

A resposta inicial sai em até 7 dias. Uma falha confirmada ganha correção e uma versão nova, e
quem avisou recebe o crédito na nota da versão, se quiser.

### O que conta como falha de segurança

- A senha aparecer na tela, num arquivo, num log ou na lista de processos.
- O `sudo` continuar aberto depois do fim do macript.
- A limpeza apagar algo fora de `~/Library/Caches`, `~/Library/Logs`, da pasta temporária do
  usuário ou das pastas do Xcode, ou seguir um link simbólico para fora delas.
- Um arquivo ou nome de pasta preparado fazer o macript executar outro comando.
