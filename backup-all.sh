#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/scripts/lib.sh"
desktop_env
[ "$#" -le 1 ] || { echo "用法: $0 [目录]" >&2; exit 2; }
BK="$("$REPO_DIR/scripts/backup.sh" "$@" | tail -1)"
printf '%s\n还原: %s/restore-all.sh "%s" --yes\n' "$BK" "$REPO_DIR" "$BK"
