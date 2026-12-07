#!/usr/bin/env bash
# 用法：backup.sh [备份目录]   默认 ~/mac-interaction-backup/<时间戳>/
# 备份所有受管对象，并写 manifest（EXISTS/ABSENT），restore 据此精确还原。
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

BK="${1:-$BACKUP_ROOT/$(date +%Y%m%d-%H%M%S)}"
mkdir -p "$BK/files" "$BK/sys" "$BK/dconf"
MAN="$BK/manifest.txt"
: > "$MAN"

i=0
for p in "${MANAGED_PATHS[@]}"; do
  i=$((i+1))
  if [ -e "$p" ]; then
    cp -a "$p" "$BK/files/$i"
    echo "EXISTS user $i $p" >> "$MAN"
  else
    echo "ABSENT user $i $p" >> "$MAN"
  fi
done
i=0
for p in "${MANAGED_SYS_PATHS[@]}"; do
  i=$((i+1))
  if [ -e "$p" ]; then
    # 单元已在部署时渲染；保存实际内容，不以仓库模板替换。
    sudo cp -a "$p" "$BK/sys/$i"
    echo "EXISTS sys $i $p" >> "$MAN"
  else
    echo "ABSENT sys $i $p" >> "$MAN"
  fi
done
i=0
for d in "${MANAGED_DCONF[@]}"; do
  i=$((i+1))
  dconf dump "$d" > "$BK/dconf/$i.ini"
  echo "DCONF $i $d" >> "$MAN"
done
# 逐项记录窗口设置的当前值，避免重置整个 Cinnamon 根路径。
: > "$BK/windows-keys.txt"
while read -r schema key val; do
  case "$schema" in ''|\#*) continue;; esac
  cur="$(gsettings get "$schema" "$key")"
  printf '%s %s %s\n' "$schema" "$key" "$cur" >> "$BK/windows-keys.txt"
done < "$WINDOWS_CONF"
# Nemo 未安装的 schema/key 跳过，不影响其他模块备份。
: > "$BK/nemo-keys.txt"
while read -r schema key val; do
  case "$schema" in ''|\#*) continue;; esac
  if cur="$(gsettings get "$schema" "$key" 2>/dev/null)"; then
    printf '%s %s %s\n' "$schema" "$key" "$cur" >> "$BK/nemo-keys.txt"
  fi
done < "$NEMO_CONF"
# 记录服务原状态
{
  echo "xremap_active=$(systemctl is-active xremap 2>/dev/null || true)"
  echo "xremap_enabled=$(systemctl is-enabled xremap 2>/dev/null || true)"
  echo "touchegg_active=$(systemctl is-active touchegg 2>/dev/null || true)"
} > "$BK/services.txt"

mkdir -p "$BACKUP_ROOT"
echo "$BK" > "$BACKUP_ROOT/LATEST"
log "备份完成: $BK"
echo "$BK"
