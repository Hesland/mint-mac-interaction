#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/scripts/lib.sh"
desktop_env
BK=""
yes=0
keep=0
for arg in "$@"; do
  case "$arg" in
    --yes) yes=1 ;;
    --keep-xremap) keep=1 ;;
    -*) echo "未知选项: $arg" >&2; exit 2 ;;
    *) [ -z "$BK" ] || { echo "只能指定一个备份目录" >&2; exit 2; }; BK="$arg" ;;
  esac
done
[ -n "$BK" ] || { echo "用法: $0 <备份目录|latest> [--yes] [--keep-xremap]" >&2; exit 2; }
if [ "$BK" = latest ]; then
  [ -f "$BACKUP_ROOT/LATEST" ] || { echo "找不到 LATEST" >&2; exit 1; }
  BK="$(cat "$BACKUP_ROOT/LATEST")"
fi
[ -s "$BK/manifest.txt" ] || { echo "找不到有效 manifest: $BK" >&2; exit 1; }
# 验证记录类型、编号和备份数据，所有验证均先于服务操作。
while read -r state kind idx path; do
  if [ "$state" = DCONF ]; then
    [[ "$kind" =~ ^[0-9]+$ ]] && [[ "$idx" = /* ]] && [ -z "$path" ] && [ -f "$BK/dconf/$kind.ini" ] || { echo "无效 DCONF 记录" >&2; exit 1; }
    valid=0
    for allowed in "${MANAGED_DCONF[@]}"; do [ "$idx" != "$allowed" ] || valid=1; done
    [ "$valid" = 1 ] || { echo "DCONF 路径不在白名单: $idx" >&2; exit 1; }
    continue
  fi
  [[ "$state" = EXISTS || "$state" = ABSENT ]] && [[ "$idx" =~ ^[0-9]+$ ]] || { echo "无效 manifest 记录" >&2; exit 1; }
  valid=0
  case "$kind" in
    user) for allowed in "${MANAGED_PATHS[@]}"; do [ "$path" != "$allowed" ] || valid=1; done; src="$BK/files/$idx" ;;
    sys) for allowed in "${MANAGED_SYS_PATHS[@]}"; do [ "$path" != "$allowed" ] || valid=1; done; src="$BK/sys/$idx" ;;
    *) echo "无效 manifest 类型" >&2; exit 1 ;;
  esac
  [ "$valid" = 1 ] || { echo "manifest 路径不在白名单: $path" >&2; exit 1; }
  [ "$state" != EXISTS ] || [ -e "$src" ] || { echo "缺少备份数据: $src" >&2; exit 1; }
done < "$BK/manifest.txt"
echo "将还原 gestures、keyboard、windows、files、input（旧备份仅还原已记录项目），保留 nemo-preview 软件包。"
if [ "$keep" = 0 ]; then
  echo "警告：xremap 将停止并禁用，键盘返回原生行为。"
else
  echo "保留 xremap 启用状态；配置或单元变化且原为 active 时会重启。备份无二进制时保留当前 xremap 文件。"
fi
if [ "$yes" = 0 ]; then
  [ -t 0 ] || { echo "非交互输入，请显式传入 --yes" >&2; exit 1; }
  read -r -p '继续？[y/N] ' answer || exit 1
  [[ "$answer" = y || "$answer" = Y ]] || exit 1
fi
MAC_KEEP_XREMAP="$keep" "$REPO_DIR/scripts/restore.sh" "$BK"
echo "xremap: active=$(systemctl is-active xremap 2>/dev/null || true), enabled=$(systemctl is-enabled xremap 2>/dev/null || true)"
if ! systemctl is-active --quiet xremap; then
  echo "恢复键盘映射请重新运行: $REPO_DIR/install.sh --yes"
fi
