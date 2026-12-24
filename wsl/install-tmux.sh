#!/usr/bin/env bash
# Link the tmux configuration without running the full WSL setup.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
stamp="${1:-$(date +%Y%m%d-%H%M%S)}"
if ! command -v tmux >/dev/null; then
    echo "error   tmux is not installed; install it with: sudo apt-get install tmux" >&2
    exit 1
fi
if ! command -v python3 >/dev/null; then
    echo "error   python3 is required to save PowerShell pane paths" >&2
    exit 1
fi
link() {
    local src="$1" dst="$2" backup
    if [[ ! -f "$src" ]]; then
        echo "error   missing tmux file: $src" >&2
        exit 1
    fi
    if [[ "$(readlink "$dst" 2>/dev/null || true)" == "$src" ]]; then
        echo "ok      $dst"
        return
    fi
    if [[ -e "$dst" || -L "$dst" ]]; then
        backup="$dst.bak-$stamp"
        if [[ -e "$backup" || -L "$backup" ]]; then
            echo "error   backup already exists: $backup" >&2
            exit 1
        fi
        mv -nT -- "$dst" "$backup"
        if [[ -e "$dst" || -L "$dst" ]]; then
            echo "error   backup destination appeared during install: $backup" >&2
            exit 1
        fi
        echo "backup  $dst -> $backup"
    fi
    ln -s -- "$src" "$dst"
    echo "linked  $dst -> $src"
}

mkdir -p "$HOME/.local/bin"
link "$repo/tmux/.tmux.conf" "$HOME/.tmux.conf"
for src in "$repo"/tmux/.local/bin/tmux-*; do
    link "$src" "$HOME/.local/bin/${src##*/}"
done

if command -v git >/dev/null; then
    mkdir -p "$HOME/.tmux/plugins"
    for spec in \
        "tpm:tmux-plugins/tpm" \
        "tmux-resurrect:tmux-plugins/tmux-resurrect" \
        "tmux-open:tmux-plugins/tmux-open"; do
        name="${spec%%:*}"
        url="${spec#*:}"
        dst="$HOME/.tmux/plugins/$name"
        if [[ -e "$dst" || -L "$dst" ]]; then
            echo "ok      existing plugin $dst"
        else
            git clone --depth 1 "https://github.com/$url.git" "$dst"
        fi
    done
else
    echo "note    install git and re-run to install the tmux plugins" >&2
fi

if ! command -v fzf >/dev/null && [[ ! -x "$HOME/.local/bin/fzf" ]]; then
    echo "note    fzf is required for the Ctrl+a, f sessionizer" >&2
fi
