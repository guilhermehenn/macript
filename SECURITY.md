# Segurança

## Versões que recebem correções

| Versão | Recebe correções de segurança |
| --- | --- |
| 1.0.x | Sim |
| anteriores | Não |

## Como avisar sobre uma falha

Não abra uma issue pública. Use **Security › Report a vulnerability** neste repositório
(relato privado de vulnerabilidade). Conte o que acontece, como reproduzir e a versão do macOS.

A resposta inicial sai em até 7 dias. Uma falha confirmada ganha correção e uma versão nova, e
quem avisou recebe o crédito na nota da versão, se quiser.

## O que conta como falha de segurança

- A senha aparecer na tela, num arquivo, num log ou na lista de processos.
- O `sudo` continuar aberto depois do fim do macript.
- A limpeza apagar algo fora de `~/Library/Caches`, `~/Library/Logs`, da pasta temporária do
  usuário ou das pastas do Xcode, ou seguir um link simbólico para fora delas.
- Um arquivo ou nome de pasta preparado fazer o macript executar outro comando.
