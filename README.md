<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/banner-readme-escuro-en.svg">
  <img alt="macript · one-click Mac maintenance" src="docs/assets/banner-readme-claro-en.svg" width="100%">
</picture>

[![CI](https://github.com/guilhermehenn/macript/actions/workflows/ci.yml/badge.svg)](https://github.com/guilhermehenn/macript/actions/workflows/ci.yml)
[![Latest version](https://img.shields.io/github/v/release/guilhermehenn/macript?label=version&color=F5B83D)](https://github.com/guilhermehenn/macript/releases/latest)
[![macOS 12 or later](https://img.shields.io/badge/macOS-12%2B-14161A)](#requirements)
[![MIT license](https://img.shields.io/badge/license-MIT-14161A)](LICENSE)

**English** · [Português](README.pt-BR.md)

**macript** updates macOS, Mac App Store apps and Homebrew packages, and clears out old caches,
logs and temporary files. It is a single file: double-click it, type your Mac password once and
walk away. The interface is in Brazilian Portuguese.

[**Download macript**](https://github.com/guilhermehenn/macript/releases/latest/download/macript.zip) · [All versions](https://github.com/guilhermehenn/macript/releases) · [What changed (in Portuguese)](CHANGELOG.md)

## What it does

On its own, in this order:

1. **Apple updates that don't need a restart:** Safari, XProtect, Command Line Tools.
2. **Homebrew:** `brew update` and `brew upgrade`, if Homebrew is installed. Apps installed
   with Homebrew (casks) are included, so an open app may be closed to update.
3. **App Store:** through [mas](https://github.com/mas-cli/mas). If mas is missing and Homebrew is
   there, macript installs it (macOS 14 or later).
4. **Cleanup:** app caches older than 1 hour, logs older than 7 days, temporary files older than
   3 days, old Homebrew downloads, Xcode build data, simulators with no runtime installed, Quick
   Look thumbnails and the DNS cache.
5. **macOS**, last. If the update needs a restart, the Mac restarts by itself once it is ready. An
   app with unsaved work holds the restart, so nothing is lost.

With little free space (under 5 GB), the cleanup runs before the updates.

### What it never does

- Install a new major version of macOS (for example, 26 to 27).
- Empty the Trash or touch Documents, Desktop, Downloads or Photos.
- Clear the cache of an open app, iCloud or your accounts, or what some tools keep in Caches
  that isn't really cache: Poetry environments, Playwright and Cypress browsers and JetBrains IDE
  indexes.
- Change system settings, store your password or run twice at the same time.

## Get started

1. Download [`macript.zip`](https://github.com/guilhermehenn/macript/releases/latest/download/macript.zip),
   unzip it and drag `macript.command` to your Desktop.
2. Double-click it. The first time, macOS blocks the file because it came from the internet. Allow
   it in **System Settings › Privacy & Security › Open Anyway**, or in Terminal:

   ```sh
   xattr -d com.apple.quarantine ~/Desktop/macript.command
   ```

3. Type your Mac password at the **Senha do Mac** prompt (nothing shows as you type). From then
   on, everything is automatic.

From Terminal, without the first-time block (files downloaded with `curl` are not quarantined):

```sh
curl -fsSLO https://github.com/guilhermehenn/macript/releases/latest/download/macript.zip
unzip macript.zip && bash macript/macript.command
```

Options, in Terminal (the names are in Portuguese):

| Option | What it does |
| --- | --- |
| `--diagnostico` | Shows what there is to update and clean up, without changing anything |
| `--sem-reiniciar` | Leaves out the macOS update that restarts the Mac |
| `--detalhes` | Shows the full output of each command (it always goes to the log) |
| `--sem-cor` | No colors |
| `--versao` | Shows the version |
| `--ajuda` | Full help |

### Check it before you run it

macript asks for the administrator password. Before you double-click a script from the internet,
it's worth reading the file (it's plain text) and checking its SHA-256 against `SHA256SUMS.txt`
on the [release page](https://github.com/guilhermehenn/macript/releases/latest):

```sh
shasum -a 256 macript.zip
```

Each release zip also has a signed build provenance attestation. With the
[GitHub CLI](https://cli.github.com/):

```sh
gh attestation verify macript.zip --repo guilhermehenn/macript
```

## What it looks like

<img alt="macript in Terminal: password, checks, plan and the first steps" src="docs/assets/terminal.png" width="720">

<sub>A run on the test bench, with the macOS commands simulated.</sub>

## Security and privacy

- The password stays in memory only while macript runs. It reaches `sudo` through a pipe, never
  through a file or the process list, and it is gone at the end. Under `bash -x`, tracing is
  turned off so it doesn't show.
- `sudo` is closed at the end (`sudo -k`), however macript exits, Ctrl+C included.
- Installs have a time limit: a stuck `softwareupdate` can't keep the Mac awake and `sudo` open
  forever.
- The Mac doesn't sleep while macript runs, but the display still turns off and locks as usual.
- Logs stay on your Mac, in `~/Library/Logs/macript` (the 10 most recent). Your account name
  shows up in the paths: check before attaching a log to a request for help.

## Requirements

- macOS 12 or later, Apple silicon or Intel.
- App Store through mas: macOS 13 or later (macOS 14 for macript to install mas).
- Homebrew is optional.

## FAQ

**It freed up space, but "Available" barely changed.** With local Time Machine snapshots, macOS
can hold on to the space of deleted files for a while and show it as "purgeable". It comes back
on its own when the system needs it.

**Can I run it without the password?** Yes: leave the prompt empty. macript updates Homebrew and
does the cleanup; macOS and the App Store are left for later.

**What if I close the window halfway?** macript stops what was running and leaves nothing half
done that the next run won't fix.

**Does it upgrade to the next major version of macOS?** No. Only updates for the version you have.

**Will it speak English?** Not yet: the interface is in Brazilian Portuguese. The steps follow the
order above, and every warning says what to do next.

## Help

Found a problem or have an idea? [Open an issue](https://github.com/guilhermehenn/macript/issues/new/choose)
(the forms are in English and Portuguese). For a problem, include:

- The macript version (`bash ~/Desktop/macript.command --versao`) and the macOS version.
- Apple silicon or Intel.
- What showed on the screen, and in which step.
- The part of the latest log in `~/Library/Logs/macript` for the step that failed.

**Never paste your password.** macript doesn't write it to the log.

**Found a security issue?** Please don't open a public issue: follow the
[security policy](SECURITY.md) and use **Report a vulnerability**, which only the maintainer sees.

## For developers

macript follows a standard for terminal scripts (banner, plan, numbered steps, summary and a final
box; every warning says what to do), runs on the macOS bash 3.2 and passes ShellCheck. The test
bench in [`tests/`](tests/) (in Portuguese) runs the real script in a real terminal with the macOS
commands simulated: 58 normal and chaos scenarios (Ctrl+C, closed window, full disk, proxy, wrong
password, hanging commands). CI runs the bench on Linux and `--diagnostico` on macOS 15 and 26.
See [CONTRIBUTING.md](CONTRIBUTING.md) and the [code of conduct](CODE_OF_CONDUCT.md).

## License and trademarks

[MIT](LICENSE) · © 2026 [Guilherme Henn](https://github.com/guilhermehenn), who maintains macript.

macript is not affiliated with Apple Inc. Mac, macOS, App Store and Xcode are trademarks of Apple
Inc., registered in the U.S. and other countries.
