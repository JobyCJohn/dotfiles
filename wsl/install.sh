#!/usr/bin/env bash
# WSL half of install.ps1. Safe to re-run; existing files are renamed to *.bak-<stamp>, never deleted.
#   - apt: tmux, zsh (+ autosuggestions, syntax highlighting), fzf, zoxide, ripgrep, fd, build tools (sudo)
#   - nvim: the Linux build of the same version as the Windows nvim -> ~/.local/opt, ~/.local/bin/nvim
#   - oh-my-posh: release binary -> ~/.local/bin, checked against the release's checksums.txt
#   - ~/.zshrc -> wsl/zshrc, ~/.oh-my-posh/spaceship.omp.json -> oh-my-posh/ (prompt shared with pwsh)
#   - ~/.config/nvim -> the Windows LazyVim checkout (one config for both)
#   - ~/.local/bin/win32yank.exe -> the Windows nvim's copy (nvim clipboard), ~/.local/bin/fd -> fdfind
#   - ~/.tmux.conf and ~/.local/bin/tmux-* -> tmux/
#   - login shell -> zsh (chsh asks for your password)
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
stamp="${1:-$(date +%Y%m%d-%H%M%S)}"
bin="$HOME/.local/bin"
opt="$HOME/.local/opt"
mkdir -p "$bin" "$opt" "$HOME/.config" "$HOME/.oh-my-posh"

backup() {
    local destination="$1.bak-$stamp"
    if [[ -e "$destination" || -L "$destination" ]]; then
        echo "error   backup already exists: $destination" >&2
        return 1
    fi
    mv -nT -- "$1" "$destination"
    if [[ -e "$1" || -L "$1" ]]; then
        echo "error   backup destination appeared during install: $destination" >&2
        return 1
    fi
    echo "backup  $1 -> $destination"
}

link() {
    local src="$1" dst="$2"
    if [[ ! -e "$src" ]]; then echo "error   missing link target: $src" >&2; return 1; fi
    if [[ "$(readlink "$dst" 2>/dev/null)" == "$src" ]]; then echo "ok      $dst"; return; fi
    if [[ -e "$dst" || -L "$dst" ]]; then backup "$dst"; fi
    ln -s -- "$src" "$dst"
    echo "linked  $dst -> $src"
}

# Ask Windows from the executable's directory to avoid a UNC working-directory warning.
windows_cmd="$(command -v "${WINDOWS_CMD:-cmd.exe}" || true)"
if [[ -z "$windows_cmd" ]]; then
    echo "error   cmd.exe not found; enable WSL interop or set WINDOWS_CMD to its WSL path" >&2
    exit 1
fi
case "$(uname -m)" in
    x86_64|amd64) nvim_arch=x86_64; omp_arch=amd64 ;;
    aarch64|arm64) nvim_arch=arm64; omp_arch=arm64 ;;
    *) echo "error   unsupported WSL architecture: $(uname -m)" >&2; exit 1 ;;
esac
win() {
    (cd -- "$(dirname "$windows_cmd")" && "$windows_cmd" /d /c "$1" 2>/dev/null | tr -d '\r') || true
}

# --- packages --------------------------------------------------------------------------------
pkgs=(tmux zsh zsh-autosuggestions zsh-syntax-highlighting fzf zoxide ripgrep fd-find unzip curl git build-essential python3)
missing=()
for p in "${pkgs[@]}"; do
    dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q 'install ok installed' || missing+=("$p")
done
if ((${#missing[@]})); then
    echo "apt     installing ${missing[*]} (sudo)"
    sudo apt-get update -qq
    sudo apt-get install -y -qq "${missing[@]}"
else
    echo "ok      apt packages"
fi
if [[ -x /usr/bin/fdfind ]]; then link /usr/bin/fdfind "$bin/fd"; fi

# --- downloads -------------------------------------------------------------------------------
# fetch <url> <file> <sha256>: download and refuse anything that does not match.
fetch() {
    curl -fsSL --retry 3 -o "$2" "$1"
    local actual
    actual="$(sha256sum "$2" | cut -d' ' -f1)"
    if [[ "$actual" != "$3" ]]; then
        echo "error   SHA256 mismatch for $1 (expected $3, got $actual)" >&2
        exit 1
    fi
}
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# nvim: apt's 0.9 is too old for LazyVim. Match the Windows version so both share lazy-lock.json.
win_nvim="$(win 'where nvim.exe' | head -n1)"
nvim_version="${NVIM_VERSION:-}"
if [[ -z "$nvim_version" && -n "$win_nvim" ]]; then
    nvim_version="$("$(wslpath -u "$win_nvim")" --version 2>/dev/null | tr -d '\r' | sed -n '1s/^NVIM v//p')"
fi
if [[ -z "$nvim_version" ]]; then
    echo "error   cannot find the Windows nvim; set NVIM_VERSION (e.g. NVIM_VERSION=0.12.6)" >&2
    exit 1
fi
if [[ ! "$nvim_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z.-]+)?$ ]]; then
    echo "error   invalid nvim version: $nvim_version" >&2
    exit 1
fi
current="$("$bin/nvim" --version 2>/dev/null | sed -n '1s/^NVIM v//p' || true)"
if [[ "$current" == "$nvim_version" ]]; then
    echo "ok      nvim $nvim_version"
else
    destination="$opt/nvim-$nvim_version"
    if [[ -e "$destination" || -L "$destination" ]]; then
        echo "error   existing nvim installation left unchanged: $destination" >&2
        exit 1
    fi
    asset="nvim-linux-$nvim_arch.tar.gz"
    digest="$(curl -fsSL --retry 3 "https://api.github.com/repos/neovim/neovim/releases/tags/v$nvim_version" |
        python3 -c "import json,sys; print(next(a.get('digest') or '' for a in json.load(sys.stdin)['assets'] if a['name']=='$asset').removeprefix('sha256:'))")"
    if [[ -z "$digest" ]]; then
        echo "error   GitHub lists no SHA256 for $asset v$nvim_version" >&2
        exit 1
    fi
    fetch "https://github.com/neovim/neovim/releases/download/v$nvim_version/$asset" "$tmp/$asset" "$digest"
    tar -xzf "$tmp/$asset" -C "$tmp"
    mv -nT -- "$tmp/nvim-linux-$nvim_arch" "$destination"
    if [[ -e "$tmp/nvim-linux-$nvim_arch" ]]; then
        echo "error   nvim installation destination appeared during install: $destination" >&2
        exit 1
    fi
    ln -sfn "$opt/nvim-$nvim_version/bin/nvim" "$bin/nvim"
    echo "installed nvim $nvim_version (was: ${current:-none}) -> $opt/nvim-$nvim_version"
fi

# oh-my-posh: same version as Windows when known, so both render the shared theme the same way.
localappdata="$(win 'echo %LOCALAPPDATA%')"
if [[ -z "$localappdata" ]]; then
    echo "error   cannot run cmd.exe: is WSL interop enabled ([interop] in /etc/wsl.conf)?" >&2
    exit 1
fi
win_omp="$(wslpath -u "$localappdata")/Programs/oh-my-posh/bin/oh-my-posh.exe"  # oh-my-posh/install-omp.ps1
omp_version="${OMP_VERSION:-$("$win_omp" version 2>/dev/null | tr -d '\r' || true)}"
if [[ -z "$omp_version" ]]; then
    omp_version="$(curl -fsSL --retry 3 https://api.github.com/repos/JanDeDobbeleer/oh-my-posh/releases/latest |
        python3 -c "import json,sys; print(json.load(sys.stdin)['tag_name'].lstrip('v'))")"
fi
current="$("$bin/oh-my-posh" version 2>/dev/null || true)"
if [[ "$current" == "$omp_version" ]]; then
    echo "ok      oh-my-posh $omp_version"
else
    base="https://github.com/JanDeDobbeleer/oh-my-posh/releases/download/v$omp_version"
    curl -fsSL --retry 3 -o "$tmp/checksums.txt" "$base/checksums.txt"
    digest="$(awk -v asset="posh-linux-$omp_arch" '$NF == asset || $NF == "*" asset { print $1 }' "$tmp/checksums.txt")"
    fetch "$base/posh-linux-$omp_arch" "$tmp/oh-my-posh" "$digest"
    install -m 755 "$tmp/oh-my-posh" "$bin/oh-my-posh"
    echo "installed oh-my-posh $omp_version (was: ${current:-none}) -> $bin/oh-my-posh"
fi

# --- links -----------------------------------------------------------------------------------
link "$repo/wsl/zshrc" "$HOME/.zshrc"
link "$repo/oh-my-posh/spaceship.omp.json" "$HOME/.oh-my-posh/spaceship.omp.json"

if [[ -n "$localappdata" && -d "$(wslpath -u "$localappdata")/nvim" ]]; then
    link "$(wslpath -u "$localappdata")/nvim" "$HOME/.config/nvim"
else
    echo "note    no %LOCALAPPDATA%\\nvim on Windows: ~/.config/nvim not linked"
fi

win32yank="$(win 'where win32yank.exe' | head -n1)"
if [[ -n "$win32yank" ]]; then
    link "$(wslpath -u "$win32yank")" "$bin/win32yank.exe"
else
    echo "note    win32yank.exe not on the Windows PATH: nvim falls back to the slower pwsh clipboard"
fi

bash "$repo/wsl/install-tmux.sh" "$stamp"

# --- login shell -----------------------------------------------------------------------------
zsh_path="$(command -v zsh)"
if [[ "$(getent passwd "$USER" | cut -d: -f7)" == "$zsh_path" ]]; then
    echo "ok      login shell zsh"
else
    echo "chsh    login shell -> $zsh_path (enter your Linux password)"
    chsh -s "$zsh_path"
fi

# wsl/wsl.conf holds {{WSL_USER}} so the repo carries no account name; fill in the current user.
sed "s/{{WSL_USER}}/$USER/" "$repo/wsl/wsl.conf" | cmp -s - /etc/wsl.conf ||
    echo "note    /etc/wsl.conf differs from wsl/wsl.conf: sed 's/{{WSL_USER}}/$USER/' '$repo/wsl/wsl.conf' | sudo tee /etc/wsl.conf >/dev/null; then wsl --shutdown"
exit 0
