#!/usr/bin/env bash
# The old openSUSE installer modified ~/.zshrc and upgraded system packages.
# It is retired rather than changing an existing system without confirmation.
echo "This legacy installer is retired and makes no changes." >&2
echo "For Ubuntu on WSL, use the Windows install.ps1 or wsl/install.sh." >&2
exit 1
