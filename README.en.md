<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/banner-readme-escuro.svg">
  <img alt="macript · one-click Mac maintenance" src="docs/assets/banner-readme-claro.svg" width="100%">
</picture>

**macript** updates macOS, Mac App Store apps and Homebrew packages, and clears old caches,
logs and temporary files. It is a single file: double-click it, type your Mac password once,
and walk away. The interface is in Brazilian Portuguese.

## What it does

1. Apple updates that don't need a restart (Safari, XProtect, Command Line Tools).
2. Homebrew (`brew update`, `brew upgrade`, casks included), if installed.
3. App Store apps, through [mas](https://github.com/mas-cli/mas) (installed through Homebrew on
   macOS 14 or later if missing).
4. Cleanup: app caches older than 1 hour, logs older than 7 days, temporary files older than
   3 days, old Homebrew downloads, Xcode build data, Quick Look thumbnails and the DNS cache.
   Caches of running apps, iCloud and account caches, Poetry environments, Playwright and
   Cypress browsers and JetBrains indexes are left alone.
5. The macOS update, last. If it needs a restart, the Mac restarts by itself when ready.

It never installs a new major macOS version, empties the Trash, touches Documents, Desktop,
Downloads or Photos, changes system settings or stores your password.

## Usage

Download the zip from [Releases](https://github.com/guilhermehenn/macript/releases/latest), move
`macript.command` to your Desktop and double-click it. The first time, allow it in
**System Settings › Privacy & Security › Open Anyway**, or run
`xattr -d com.apple.quarantine ~/Desktop/macript.command`.

Options: `--diagnostico` (dry run), `--sem-reiniciar` (skip the restart update), `--detalhes`
(full output), `--sem-cor`, `--ajuda`.

## Requirements

macOS 12 or later, Apple silicon or Intel. Homebrew is optional.

## License

[MIT](LICENSE) © 2026 Guilherme Henn. macript is not affiliated with Apple Inc. Mac, macOS,
App Store and Xcode are trademarks of Apple Inc.
