# Dotfiles

Alacritty, tmux, PowerShell and zsh with a Catppuccin Mocha theme.

![alacritty-tmux-neovim](./docs/alacritty-tmux-neovim.png)

## Setup

Install PowerShell 7, Alacritty, Windows Neovim and Ubuntu on WSL. Enable
Windows Developer Mode or run PowerShell as administrator for symlink creation.
Clone this repository and run from its directory:

```powershell
.\install.ps1
```

The installer creates configuration links and backs up replaced files with a
`.bak-<timestamp>` suffix. It leaves differing bat and lazygit configs intact.
It downloads Oh My Posh, updates the Windows user PATH, and removes the old
`WSL-tmux-prestart` startup entry.

The Ubuntu WSL setup uses sudo to install packages, downloads Neovim and
Oh My Posh, installs tmux plugins and may prompt to change the login shell.
Use `.\install.ps1 -SkipWSL` to skip WSL setup, or
`.\install.ps1 -Distro <name>` to select another Ubuntu distribution.

Neovim's configuration is maintained separately at
[JobyCJohn/LazyVim](https://github.com/JobyCJohn/LazyVim). Existing backups can
be restored manually after removing the corresponding links.

For VS Code, run `.\vscode\install.ps1` separately.

## tmux shortcuts

Press `Ctrl+B`, then:

| Key | Action |
| --- | --- |
| `\` / `-` | Split pane |
| `h` / `j` / `k` / `l` | Move between panes |
| `c` | New window |
| `s` | Choose session |
| `f` | Find a directory |
| `d` | Detach |

Press `Ctrl+B` twice to send Ctrl+B to the application.

The directory picker searches Windows home by default (Linux home if unavailable).
To use other roots, create `~/.config/tmux/sessionizer-paths` in WSL with one
absolute directory per line, for example:

```text
/mnt/c/DEV
/mnt/d/DEV-EXT
```

Only existing directories are searched, up to two levels deep.
