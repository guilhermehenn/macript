<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/banner-readme-escuro.svg">
  <img alt="macript · Manutenção do Mac em um clique" src="docs/assets/banner-readme-claro.svg" width="100%">
</picture>

[![CI](https://github.com/guilhermehenn/macript/actions/workflows/ci.yml/badge.svg)](https://github.com/guilhermehenn/macript/actions/workflows/ci.yml)
[![Versão](https://img.shields.io/github/v/release/guilhermehenn/macript?label=vers%C3%A3o&color=F5B83D)](https://github.com/guilhermehenn/macript/releases/latest)
[![macOS 12 ou mais novo](https://img.shields.io/badge/macOS-12%2B-14161A)](#requisitos)
[![Licença MIT](https://img.shields.io/badge/licen%C3%A7a-MIT-14161A)](LICENSE)

[English](README.md) · **Português**

**macript** atualiza o macOS, os apps da App Store e os programas do Homebrew e limpa caches,
logs e temporários antigos. É um arquivo só: dois cliques, a senha do Mac uma vez, e pode sair
de perto.

[**Baixar o macript**](https://github.com/guilhermehenn/macript/releases/latest/download/macript.zip) · [Todas as versões](https://github.com/guilhermehenn/macript/releases) · [O que mudou](CHANGELOG.md)

## O que ele faz

Sozinho e nesta ordem:

1. **Atualizações da Apple que não reiniciam** — Safari, XProtect, Command Line Tools.
2. **Homebrew** — `brew update` e `brew upgrade`, se o Homebrew estiver instalado. Apps
   instalados pelo Homebrew (casks) entram também: um app aberto pode ser fechado para atualizar.
3. **App Store** — pelo [mas](https://github.com/mas-cli/mas). Se ele faltar e houver Homebrew,
   o macript instala o mas (macOS 14 ou mais novo).
4. **Limpeza** — caches de apps com mais de 1 hora, logs com mais de 7 dias, temporários com
   mais de 3 dias, downloads antigos do Homebrew, dados de compilação do Xcode, simuladores sem
   sistema instalado, miniaturas do Quick Look e cache de DNS.
5. **macOS**, por último. Se a atualização pede reinício, o Mac reinicia sozinho quando ela
   estiver pronta. Um app com arquivo não salvo segura o reinício: nada se perde.

Com pouco espaço livre (menos de 5 GB), a limpeza vem antes das atualizações.

### O que ele nunca faz

- Instalar uma versão nova do macOS (upgrade, por exemplo do 26 para o 27).
- Esvaziar a Lixeira ou mexer em Documentos, Mesa, Downloads ou Fotos.
- Apagar o cache de um app aberto, do iCloud ou das contas, ou o que algumas ferramentas
  guardam em Caches sem ser cache: ambientes do Poetry, navegadores do Playwright, Cypress e
  índices das IDEs da JetBrains.
- Mudar ajustes do sistema, guardar a senha ou rodar duas vezes ao mesmo tempo.

## Como usar

1. Baixe o [`macript.zip` da versão mais nova](https://github.com/guilhermehenn/macript/releases/latest/download/macript.zip),
   descompacte e arraste o `macript.command` para a Mesa.
2. Dê dois cliques. Na primeira vez, o macOS bloqueia o arquivo porque ele veio da internet.
   Libere em **Ajustes do Sistema › Privacidade e Segurança › Abrir Mesmo Assim**, ou no Terminal:

   ```sh
   xattr -d com.apple.quarantine ~/Desktop/macript.command
   ```

3. Digite a senha do Mac quando ele pedir. Daí em diante é tudo automático.

Pelo Terminal, sem o bloqueio da primeira vez (arquivos baixados com `curl` não ganham a
quarentena):

```sh
curl -fsSLO https://github.com/guilhermehenn/macript/releases/latest/download/macript.zip
unzip macript.zip && bash macript/macript.command
```

Opções, no Terminal:

| Opção | O que faz |
| --- | --- |
| `--diagnostico` | Mostra o que há para atualizar e limpar, sem mudar nada |
| `--sem-reiniciar` | Deixa de fora a atualização do macOS que reinicia o Mac |
| `--detalhes` | Mostra a saída completa dos comandos (ela sempre vai para o log) |
| `--sem-cor` | Sem cores |
| `--versao` | Mostra a versão |
| `--ajuda` | Ajuda completa |

### Antes de rodar, confira

O macript pede a senha de administrador. Antes de dar dois cliques num script baixado da
internet, vale ler o arquivo (é texto) e conferir o SHA-256 com o `SHA256SUMS.txt` da
[página da versão](https://github.com/guilhermehenn/macript/releases/latest):

```sh
shasum -a 256 macript.zip
```

Cada zip também tem um atestado de origem assinado. Com o [GitHub CLI](https://cli.github.com/):

```sh
gh attestation verify macript.zip --repo guilhermehenn/macript
```

## Como fica no terminal

<img alt="O macript no Terminal: senha, verificação, plano e as primeiras etapas" src="docs/assets/terminal.png" width="720">

<sub>Tela de uma execução na bancada de testes, com os comandos do macOS simulados.</sub>

## Segurança e privacidade

- A senha fica só na memória enquanto o macript roda. Ela vai para o `sudo` por um cano, sem
  passar por arquivo nem aparecer na lista de processos, e some no fim. Com `bash -x`, o
  rastreamento é desligado para não mostrá-la.
- O `sudo` é encerrado no fim (`sudo -k`), em qualquer saída, inclusive Ctrl+C.
- Instalações têm limite de tempo: um `softwareupdate` travado não deixa o Mac acordado e o
  `sudo` aberto para sempre.
- O Mac não dorme enquanto o macript roda, mas a tela apaga e bloqueia normalmente.
- Os logs ficam só no seu Mac, em `~/Library/Logs/macript` (os 10 mais recentes). O nome da sua
  conta aparece nos caminhos: confira antes de anexar um log num pedido de ajuda.

Encontrou uma falha de segurança? Veja [SECURITY.md](SECURITY.md).

## Requisitos

- macOS 12 ou mais novo, Apple Silicon ou Intel.
- App Store pelo mas: macOS 13 ou mais novo (para o macript instalar o mas: macOS 14).
- Homebrew é opcional.

## Perguntas frequentes

**Liberou espaço, mas o "Espaço livre" quase não mudou.** Com cópias locais do Time Machine, o
macOS pode segurar o espaço dos arquivos apagados por um tempo e mostrá-lo como "purgável". Ele
volta sozinho quando o sistema precisa.

**Posso rodar sem a senha?** Pode: deixe a pergunta em branco. O macript atualiza o Homebrew e
faz a limpeza; o macOS e a App Store ficam para depois.

**E se eu fechar a janela no meio?** O macript encerra o que estava rodando e não deixa nada
pela metade que uma nova execução não acerte.

**Ele atualiza para a próxima versão do macOS?** Não. Só atualizações da versão instalada.

## Desenvolvimento

O macript segue um padrão de scripts de terminal (banner, plano, etapas numeradas, resumo e
caixa final; todo aviso diz o que fazer), roda no bash 3.2 do macOS e passa no ShellCheck.
A bancada em [`tests/`](tests/) roda o script de verdade, num terminal de verdade, com os
comandos do macOS simulados: 58 cenários normais e caóticos (Ctrl+C, janela fechada, disco
cheio, proxy, senha errada, comandos que travam). O CI roda a bancada no Linux e o
`--diagnostico` no macOS 15 e 26. Veja [CONTRIBUTING.md](CONTRIBUTING.md) e o
[código de conduta](CODE_OF_CONDUCT.md).

## Licença e marcas

[MIT](LICENSE) · © 2026 [Guilherme Henn](https://github.com/guilhermehenn), que mantém o macript.

O macript não é afiliado à Apple Inc. Mac, macOS, App Store e Xcode são marcas da Apple Inc.,
registradas nos EUA e em outros países.
