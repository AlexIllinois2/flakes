#!/usr/bin/env bash
# 安装/升级 uu-remote：优先使用 ~/Downloads 下的同名 deb，避免从 GitHub 下载。
set -euo pipefail

repo="$(cd "$(dirname "$(readlink -f "$0")")/../.." && pwd)"
cd "$repo"

name="uu-remote-linux_0.2.70_amd64.deb"
local_file="$HOME/Downloads/$name"

if [ -f "$local_file" ]; then
  echo "==> 使用本地文件：$local_file"
  nix-store --add-fixed sha256 "$local_file" >/dev/null
else
  echo "==> ~/Downloads 中没有 $name，将从 GitHub Releases 下载"
fi

if nix profile list --json 2>/dev/null | grep -q '"uu-remote"'; then
  exec nix profile upgrade uu-remote --impure
else
  exec nix profile install .#uu-remote --impure
fi
