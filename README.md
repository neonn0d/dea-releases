<p align="center"><img src="dea.png" width="128" height="128" alt="Dea Browser logo"></p>

<h1 align="center">Dea Browser</h1>

<p align="center">A Chromium browser with a built-in terminal for coding agents.<br>Run Claude Code or Codex and let your agent work in the tabs you see.</p>

<p align="center"><a href="https://www.dea.codes/"><b>www.dea.codes</b></a> · <a href="https://www.dea.codes/docs/">Documentation</a> · <a href="https://github.com/neonn0d/dea-releases/releases/latest">Latest release</a></p>

## Install

On Linux or macOS, run this in a terminal.

```sh
curl -fsSL https://www.dea.codes/install | sh
```

On Windows x64, run this in PowerShell.

```powershell
Invoke-RestMethod https://www.dea.codes/install.ps1 | Invoke-Expression
```

You can review the [shell script](install.sh), [PowerShell script](install.ps1) and [installation guide](https://www.dea.codes/docs/installation/) before running them.

## Download manually

Choose a file from the [latest release](https://github.com/neonn0d/dea-releases/releases/latest) or [downloads page](https://www.dea.codes/#downloads).

| Platform | File |
| --- | --- |
| Linux x64 | `Dea-<version>-x86_64.AppImage`, `Dea-<version>-amd64.deb` or `Dea-<version>-x86_64.pkg.tar.xz` (Arch) |
| macOS Apple silicon | `Dea-<version>-arm64.dmg` or `.zip` |
| macOS Intel | `Dea-<version>-x64.dmg` or `.zip` |
| Windows x64 | `Dea-<version>-windows-x64.exe` (installer) or `.zip` (portable) |

Windows Setup is unsigned. The Mac apps are signed locally and have not been notarized by Apple. You may see a warning when opening Dea for the first time.

## What you can do with Dea

- Open a project and keep your browser tabs, terminals and agent sessions together.
- Connect Claude Code, Codex, OpenCode or another MCP client to the browser you use.
- Test layouts on phone, tablet and desktop sizes and capture screenshots.
- Pair your phone or another computer over Tailscale to use Dea remotely.
- Ask an agent to plan a walkthrough and approve it before recording a narrated MP4.

Made in Dardania by [@neonn0d](https://x.com/neonn0d).
