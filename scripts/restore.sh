#!/usr/bin/env bash
# 回滚：restore.sh [备份目录] [windows|files]   默认读 ~/mac-interaction-backup/LATEST
# 步骤：停 xremap → 按 manifest 还原文件/删除新增文件 → 还原 dconf → 重启 touchegg
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

BK="${1:-}"
[ -z "$BK" ] && [ -f "$BACKUP_ROOT/LATEST" ] && BK="$(cat "$BACKUP_ROOT/LATEST")"
[ -n "$BK" ] && [ -f "$BK/manifest.txt" ] || { echo "找不到备份目录/manifest: $BK" >&2; exit 1; }
log "从 $BK 还原"

# 仅回滚 Phase 2 窗口模块：restore.sh [备份目录] windows —— 不碰 xremap / touchegg / 其他受管对象
if [ "${2:-}" = windows ]; then
  systemctl --user stop mac-fullscreen-space 2>/dev/null || true
  systemctl --user disable mac-fullscreen-space 2>/dev/null || true
  U="$HOME/.config/systemd/user/mac-fullscreen-space.service"
  line="$(grep -F "user" "$BK/manifest.txt" | grep -F " $U" | head -1)"
  set -- $line   # state kind idx path
  if [ "${1:-}" = EXISTS ]; then cp -a "$BK/files/$3" "$U"; else rm -f "$U"; fi
  systemctl --user daemon-reload 2>/dev/null || true
  [ -f "$BK/windows-keys.txt" ] && while read -r schema key val; do
    case "$schema" in ''|\#*) continue;; esac
    gsettings set "$schema" "$key" "$val"
  done < "$BK/windows-keys.txt"
  log "窗口模块已回滚（仅 Phase 2）"; exit 0
fi

# 仅回滚 Phase 3：不停止/禁用服务；仅配置变化且原为 active 时重启 xremap。
if [ "${2:-}" = files ]; then
  CHANGES="$BK/changes.txt"
  note() { echo "$*" | tee -a "$CHANGES"; }
  bookmarks="$HOME/.config/gtk-3.0/bookmarks"
  xconfig="$HOME/.config/xremap/config.yml"
  active="$(systemctl is-active xremap 2>/dev/null || true)"
  xchanged=0
  # 逐行精确匹配路径；旧备份没有该条目时跳过，不误删。
  while read -r state kind idx path; do
    [ "$kind" = user ] || continue
    if [ "$path" = "$bookmarks" ]; then
      case "$state" in
        EXISTS) mkdir -p "$(dirname "$bookmarks")"; cp -a "$BK/files/$idx" "$bookmarks"; note "还原 GTK 书签" ;;
        ABSENT) rm -f "$bookmarks"; note "删除备份时不存在的 GTK 书签" ;;
      esac
    elif [ "$path" = "$HOME/.config/xremap" ]; then
      if [ "$state" = EXISTS ] && [ -f "$BK/files/$idx/config.yml" ]; then
        if ! cmp -s "$BK/files/$idx/config.yml" "$xconfig"; then
          mkdir -p "$(dirname "$xconfig")"
          cp -a "$BK/files/$idx/config.yml" "$xconfig"
          xchanged=1
        fi
      elif [ "$state" = EXISTS ] || [ "$state" = ABSENT ]; then
        if [ -e "$xconfig" ]; then rm -f "$xconfig"; xchanged=1; fi
      fi
    fi
  done < "$BK/manifest.txt"
  if [ -f "$BK/nemo-keys.txt" ]; then
    while read -r schema key val; do
      case "$schema" in ''|\#*) continue;; esac
      if cur="$(gsettings get "$schema" "$key" 2>/dev/null)"; then
        if [ "$cur" != "$val" ]; then
          gsettings set "$schema" "$key" "$val"
          note "还原 $schema $key: $cur -> $val"
        fi
      else
        note "跳过未安装的 Nemo 设置: $schema $key"
      fi
    done < "$BK/nemo-keys.txt"
  fi
  if [ "$xchanged" = 1 ]; then
    note "还原 ~/.config/xremap/config.yml"
    if [ "$active" = active ]; then
      sudo systemctl restart xremap || true
      sleep 2
      if [ "$(systemctl is-active xremap 2>/dev/null || true)" != active ]; then
        note "文件模块回滚后 xremap 未恢复 active，请检查备份配置和服务日志"; exit 1
      fi
      note "xremap 原为 active，回滚配置后重启检查通过"
    else
      note "xremap 原非 active，未启动服务"
    fi
  fi
  note "保留 nemo-preview，不卸载软件包"
  log "文件模块已回滚（仅 Phase 3）"; exit 0
fi

# --keep-xremap 仅影响全量恢复；旧备份缺项仍按 manifest 跳过。
keep_xremap="${MAC_KEEP_XREMAP:-0}"
xactive="$(systemctl is-active xremap 2>/dev/null || true)"
xchanged=0
fcitx_restored=0
keep_absent=0
if [ "$keep_xremap" = 1 ] && grep -q '^ABSENT sys [0-9][0-9]* /usr/local/bin/xremap$' "$BK/manifest.txt"; then
  keep_absent=1
  log "警告：备份中 xremap 二进制 ABSENT；保留当前二进制、配置、单元与运行状态"
fi

# 1. 先停键盘映射服务（最高风险项）
if [ "$keep_xremap" != 1 ] && systemctl list-unit-files xremap.service >/dev/null 2>&1; then
  sudo systemctl stop xremap 2>/dev/null || true
  sudo systemctl disable xremap 2>/dev/null || true
fi
# 清理可能残留的看门狗定时器
sudo systemctl stop 'mac-kbd-watchdog*.timer' 2>/dev/null || true
systemctl --user stop mac-fullscreen-space 2>/dev/null || true
systemctl --user disable mac-fullscreen-space 2>/dev/null || true

# 2. 文件
while read -r state kind idx path; do
  [ "$state" = DCONF ] && continue
  if [ "$kind" = user ]; then src="$BK/files/$idx"; else src="$BK/sys/$idx"; fi
  # 备份是已安装内容，不再渲染；相同单元不重装，也不触发保留模式重启。
  if [ "$path" = /etc/systemd/system/xremap.service ] && [ "$state" = EXISTS ] && sudo cmp -s "$src" "$path"; then
    continue
  fi
  if [ "$keep_xremap" = 1 ]; then
    case "$path" in
      "$HOME/.config/xremap"|/etc/systemd/system/xremap.service|/usr/local/bin/xremap)
        [ "$keep_absent" = 1 ] && continue
        if [ "$path" = "$HOME/.config/xremap" ]; then
          if [ "$state" = EXISTS ] && [ -f "$src/config.yml" ]; then
            cmp -s "$src/config.yml" "$path/config.yml" || xchanged=1
          elif [ -e "$path/config.yml" ]; then xchanged=1; fi
        elif [ "$path" = /etc/systemd/system/xremap.service ]; then
          if [ "$state" = EXISTS ]; then
            sudo cmp -s "$src" "$path" || xchanged=1
          elif [ -e "$path" ]; then xchanged=1; fi
        fi
        ;;
    esac
  fi
  case "$path" in
    "$HOME/.config/fcitx5/config"|"$HOME/.config/fcitx5/profile")
      fcitx_restored=1
      ;;
  esac
  if [ "$state" = EXISTS ]; then
    if [ "$kind" = user ]; then
      rm -rf "$path"; mkdir -p "$(dirname "$path")"; cp -a "$src" "$path"
    else
      sudo rm -rf "$path"; sudo cp -a "$src" "$path"
    fi
    log "还原 $path"
  else
    if [ "$kind" = user ]; then rm -rf "$path"; else sudo rm -rf "$path"; fi
    log "删除新增 $path"
  fi
done < <(grep -v '^DCONF' "$BK/manifest.txt")
sudo systemctl daemon-reload
systemctl --user daemon-reload 2>/dev/null || true
if [ "$keep_xremap" = 1 ] && [ "$xactive" = active ] && [ "$xchanged" = 1 ]; then
  sudo systemctl restart xremap
  systemctl is-active --quiet xremap || { log "还原后 xremap 未恢复 active，请检查日志"; exit 1; }
fi
if [ "$fcitx_restored" = 1 ] && command -v fcitx5-remote >/dev/null 2>&1 && pgrep -x fcitx5 >/dev/null; then
  fcitx5-remote -r || true
fi

# 3. dconf
while read -r _ idx path; do
  dconf reset -f "$path"
  dconf load "$path" < "$BK/dconf/$idx.ini"
  log "还原 dconf $path"
done < <(grep '^DCONF' "$BK/manifest.txt")
if [ -f "$BK/windows-keys.txt" ]; then
  while read -r schema key val; do
    case "$schema" in ''|\#*) continue;; esac
    gsettings set "$schema" "$key" "$val"
  done < "$BK/windows-keys.txt"
  log "还原窗口与工作区设置"
fi

# 4. 重启 touchegg
sudo systemctl restart touchegg || true
log "还原完成"
