#!/usr/bin/env bash
# WSL half of install.ps1: links tmux config and helpers from this repo into $HOME.
# Existing files are renamed to *.bak-<stamp>, never deleted.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
stamp="${1:-$(date +%Y%m%d-%H%M%S)}"

link() {
    local src="$1" dst="$2"
    if [[ "$(readlink "$dst" 2>/dev/null)" == "$src" ]]; then echo "ok      $dst"; return; fi
    if [[ -e "$dst" || -L "$dst" ]]; then
        mv -- "$dst" "$dst.bak-$stamp"
        echo "backup  $dst -> $dst.bak-$stamp"
    fi
    ln -s -- "$src" "$dst"
    echo "linked  $dst -> $src"
}

mkdir -p "$HOME/.local/bin"
link "$repo/tmux/.tmux.conf" "$HOME/.tmux.conf"
for f in "$repo"/tmux/.local/bin/*; do
    link "$f" "$HOME/.local/bin/$(basename "$f")"
done

command -v tmux >/dev/null || echo "note    tmux is not installed: sudo apt install tmux"
[[ -d "$HOME/.tmux/plugins/tpm" ]] ||
    echo "note    TPM missing: git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm, then prefix I in tmux"
command -v wslview >/dev/null || echo "note    wslu missing (tmux-open uses it): sudo apt install wslu"
cmp -s "$repo/wsl/wsl.conf" /etc/wsl.conf ||
    echo "note    /etc/wsl.conf differs from wsl/wsl.conf (check [user] default first): sudo cp '$repo/wsl/wsl.conf' /etc/wsl.conf; then wsl --shutdown"
exit 0
