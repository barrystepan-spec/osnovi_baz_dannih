#!/usr/bin/env bash
# Однократная публикация в GitHub; требуется установленный gh и gh auth login.
set -euo pipefail
cd "$(dirname "$0")"
if ! command -v gh >/dev/null 2>&1; then
  echo 'Установите GitHub CLI (gh): https://cli.github.com/' >&2
  exit 1
fi
gh auth status >/dev/null
if [ ! -d .git ]; then
  git init -b main
  git add .
  git commit -m 'Initial five-stage library database project'
fi
gh repo create barrystepan-spec/osnovi_baz_dannih --public --source=. --remote=origin --push
