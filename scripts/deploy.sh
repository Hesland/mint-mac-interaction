#!/usr/bin/env bash
# 用法：deploy.sh [touchegg|keyboard|windows|files|input|all]   默认 touchegg（1B）。幂等。
# 每次先自动备份；keyboard 只"安装文件"，不启用（启用见 kbd-enable.sh，带看门狗）。
# windows 应用窗口设置；实验性全屏服务只安装，不启用。
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
COMP="${1:-touchegg}"

if [ -n "${MAC_DEPLOY_BK:-}" ] && [ -d "$MAC_DEPLOY_BK" ]; then
  BK="$MAC_DEPLOY_BK"
  CHANGES="$BK/changes.txt"
  touch "$CHANGES"
else
  BK="$("$REPO_DIR/scripts/backup.sh" | tail -1)"
  CHANGES="$BK/changes.txt"
  : > "$CHANGES"
fi
note() { echo "$*" | tee -a "$CHANGES"; }

deploy_touchegg() {
  local config_changed=0
  # 1) touchegg.conf（仅用户级文件；注意 Cinnamon 6.6 原生手势才是实际生效层，见 docs/phase1-gestures.md）
  mkdir -p "$HOME/.config/touchegg"
  if ! cmp -s "$REPO_DIR/config/touchegg/touchegg.conf" "$HOME/.config/touchegg/touchegg.conf" 2>/dev/null; then
    install -m 644 "$REPO_DIR/config/touchegg/touchegg.conf" "$HOME/.config/touchegg/touchegg.conf"
    config_changed=1
    note "更新 ~/.config/touchegg/touchegg.conf"
  fi
  # 2) Cinnamon 原生手势映射（gsettings，幂等：值相同不写）
  while read -r key val; do
    case "$key" in ''|\#*) continue;; esac
    cur="$(gsettings get org.cinnamon.gestures "$key")"
    want="$val"
    if [ "$cur" != "$want" ]; then
      gsettings set org.cinnamon.gestures "$key" "$val"
      note "gestures $key: $cur -> $want"
    fi
  done < "$REPO_DIR/config/cinnamon/gestures.conf"
  # 3) 工作区数量=4（已是 4 则不动）
  n="$(gsettings get org.cinnamon.desktop.wm.preferences num-workspaces)"
  if [ "$n" != 4 ]; then
    gsettings set org.cinnamon.desktop.wm.preferences num-workspaces 4
    note "num-workspaces: $n -> 4"
  fi
  # 4) 重启 touchegg 守护进程并检查
  if [ "$config_changed" = 1 ] || ! systemctl is-active --quiet touchegg; then
    sudo systemctl restart touchegg
    sleep 1
  fi
  systemctl is-active --quiet touchegg && note "touchegg 服务 active" || { note "touchegg 服务未启动！"; exit 1; }
}

deploy_keyboard() {
  # 只安装文件 + 应用 Cinnamon 原生快捷键 + 迁移 Ulauncher 热键；不启动、不 enable xremap
  # 1) xremap 二进制（不存在才下载；v0.15.20 x11 静态版）
  if [ ! -x /usr/local/bin/xremap ]; then
    tmp="$(mktemp -d)"
    if [ -n "${XREMAP_ZIP:-}" ] && [ -f "$XREMAP_ZIP" ]; then cp "$XREMAP_ZIP" "$tmp/x.zip"   # 机器直连 GitHub 很慢时可预先 scp 传入
    else curl -fsSL -m 180 -o "$tmp/x.zip" "https://github.com/xremap/xremap/releases/download/v0.15.20/xremap-linux-x86_64-x11.zip"; fi
    (cd "$tmp" && unzip -o -q x.zip)
    sudo install -m 755 "$(find "$tmp" -name xremap -type f | head -1)" /usr/local/bin/xremap
    rm -rf "$tmp"
    note "安装 /usr/local/bin/xremap ($(/usr/local/bin/xremap --version 2>&1 | head -1))"
  fi
  # 2) 配置与 systemd 单元
  mkdir -p "$HOME/.config/xremap"
  if ! cmp -s "$REPO_DIR/config/xremap/config.yml" "$HOME/.config/xremap/config.yml" 2>/dev/null; then
    install -m 644 "$REPO_DIR/config/xremap/config.yml" "$HOME/.config/xremap/config.yml"
    note "更新 ~/.config/xremap/config.yml"
  fi
  if ! render_xremap_unit | sudo cmp -s - /etc/systemd/system/xremap.service 2>/dev/null; then
    local unit_tmp
    unit_tmp="$(mktemp)"
    render_xremap_unit > "$unit_tmp"
    if ! sudo install -m 644 "$unit_tmp" /etc/systemd/system/xremap.service; then
      rm -f "$unit_tmp"; return 1
    fi
    rm -f "$unit_tmp"
    sudo systemctl daemon-reload
    note "安装 /etc/systemd/system/xremap.service（未启动、未 enable）"
  fi
  # 3) Cinnamon 原生快捷键（Cmd+Tab / Cmd+` / 释放 Super+Space）
  while read -r schema key val; do
    case "$schema" in ''|\#*) continue;; esac
    cur="$(gsettings get "$schema" "$key")"
    if [ "$cur" != "$val" ]; then
      gsettings set "$schema" "$key" "$val"
      note "$schema $key: $cur -> $val"
    fi
  done < "$REPO_DIR/config/cinnamon/keybindings.conf"
  # 4) Ulauncher 热键 -> <Super>space（改完重启 Ulauncher）
  uj="$HOME/.config/ulauncher/settings.json"
  if [ -f "$uj" ] && ! grep -q '"hotkey-show-app": "<Super>space"' "$uj"; then
    pkill -x ulauncher 2>/dev/null || pkill -f 'bin/ulauncher' 2>/dev/null || true
    sleep 1
    sed -i 's#"hotkey-show-app": "[^"]*"#"hotkey-show-app": "<Super>space"#' "$uj"
    DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u)/bus" nohup ulauncher --hide-window >/dev/null 2>&1 &
    disown || true
    note "Ulauncher hotkey-show-app -> <Super>space（已重启 Ulauncher）"
  fi
  note "（xremap 仅安装；启用请运行 scripts/kbd-enable.sh）"
}

deploy_windows() {
  while read -r schema key val; do
    case "$schema" in ''|\#*) continue;; esac
    cur="$(gsettings get "$schema" "$key")"
    if [ "$cur" != "$val" ]; then
      gsettings set "$schema" "$key" "$val"
      note "$schema $key: $cur -> $val"
    fi
  done < "$WINDOWS_CONF"
  mkdir -p "$HOME/.config/systemd/user"
  if ! cmp -s "$REPO_DIR/config/systemd/user/mac-fullscreen-space.service" "$HOME/.config/systemd/user/mac-fullscreen-space.service" 2>/dev/null; then
    install -m 644 "$REPO_DIR/config/systemd/user/mac-fullscreen-space.service" "$HOME/.config/systemd/user/mac-fullscreen-space.service"
    note "安装 ~/.config/systemd/user/mac-fullscreen-space.service（未启动、未 enable）"
  fi
  systemctl --user daemon-reload
  note "（全屏服务引用 ~/mac-interaction/scripts/fullscreen-space.py；可选启用见 scripts/fs-space-enable.sh）"
}

deploy_files() {
  local schema key val cur bookmarks line uri existing_uri rest found
  local tmp active had_config=0 simulation package_status
  while read -r schema key val; do
    case "$schema" in ''|\#*) continue;; esac
    if ! cur="$(gsettings get "$schema" "$key" 2>/dev/null)"; then
      note "跳过未安装的 Nemo 设置: $schema $key"
      continue
    fi
    if [ "$cur" != "$val" ]; then
      gsettings set "$schema" "$key" "$val"
      note "$schema $key: $cur -> $val"
    fi
  done < "$NEMO_CONF"

  # 仅按 URI 追加；保留原有顺序、标签和所有用户书签。
  bookmarks="$HOME/.config/gtk-3.0/bookmarks"
  mkdir -p "$(dirname "$bookmarks")"
  touch "$bookmarks"
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ''|\#*) continue;; esac
    line="${line//@HOME@/$HOME}"
    read -r uri rest <<< "$line"
    found=0
    while read -r existing_uri rest || [ -n "$existing_uri" ]; do
      if [ "$existing_uri" = "$uri" ]; then found=1; break; fi
    done < "$bookmarks"
    if [ "$found" = 0 ]; then
      # 原文件可能没有末尾换行，先补齐再追加。
      if [ -s "$bookmarks" ] && [ -n "$(tail -c 1 "$bookmarks")" ]; then printf '\n' >> "$bookmarks"; fi
      printf '%s\n' "$line" >> "$bookmarks"
      note "追加 Nemo 书签: $line"
    fi
  done < "$NEMO_BOOKMARKS"

  package_status="$(dpkg -s nemo-preview 2>/dev/null || true)"
  if ! grep -q '^Status: install ok installed$' <<< "$package_status"; then
    if ! simulation="$(timeout 120 apt-get install -s nemo-preview 2>&1)"; then
      note "nemo-preview 模拟安装失败: $simulation"; exit 1
    fi
    note "nemo-preview 模拟安装清单:"
    note "$simulation"
    if ! sudo env DEBIAN_FRONTEND=noninteractive timeout 300 apt-get install -y nemo-preview; then
      note "nemo-preview 安装失败"; exit 1
    fi
    note "新安装 nemo-preview；关闭 Nemo 文件窗口以加载预览（保留 nemo-desktop）"
    if ! timeout 10 nemo -q; then
      note "nemo -q 失败或超时，请在目标机检查"; exit 1
    fi
  fi

  # files 仅更新配置；原本停用的 xremap 不启动，也不更改单元或启用状态。
  if ! cmp -s "$REPO_DIR/config/xremap/config.yml" "$HOME/.config/xremap/config.yml"; then
    tmp="$(mktemp -d)"
    cp "$REPO_DIR/config/xremap/config.yml" "$tmp/config.yml"
    if command -v xremap >/dev/null 2>&1 && timeout 10 xremap --help 2>&1 | grep -q -- '--check'; then
      if ! timeout 15 xremap --check "$tmp/config.yml"; then
        note "xremap 配置检查失败，未安装"; rm -rf "$tmp"; exit 1
      fi
      note "xremap --check 配置检查通过"
    elif command -v python3 >/dev/null 2>&1 && python3 -c 'import yaml' 2>/dev/null; then
      if ! python3 -c 'import sys, yaml; yaml.safe_load(open(sys.argv[1], encoding="utf-8"))' "$tmp/config.yml"; then
        note "xremap YAML 解析失败，未安装"; rm -rf "$tmp"; exit 1
      fi
      note "xremap YAML 解析通过（无 --check）"
    else
      note "跳过 xremap 配置校验：无 --check 且无 Python yaml 模块"
    fi
    active="$(systemctl is-active xremap 2>/dev/null || true)"
    if [ -f "$HOME/.config/xremap/config.yml" ]; then
      cp -a "$HOME/.config/xremap/config.yml" "$tmp/previous.yml"
      had_config=1
    fi
    mkdir -p "$HOME/.config/xremap"
    install -m 644 "$tmp/config.yml" "$HOME/.config/xremap/config.yml"
    note "更新 ~/.config/xremap/config.yml（Phase 3）"
    if [ "$active" = active ]; then
      sudo systemctl restart xremap || true
      sleep 2
      if [ "$(systemctl is-active xremap 2>/dev/null || true)" != active ]; then
        if [ "$had_config" = 1 ]; then
          cp -a "$tmp/previous.yml" "$HOME/.config/xremap/config.yml"
        else
          rm -f "$HOME/.config/xremap/config.yml"
        fi
        sudo systemctl restart xremap || true
        note "xremap 重启检查失败，已还原先前配置并重试重启；状态: $(systemctl is-active xremap 2>/dev/null || true)"
        rm -rf "$tmp"; exit 1
      fi
      note "xremap 原为 active，配置更新后重启检查通过"
    else
      note "xremap 原非 active，未启动服务"
    fi
    rm -rf "$tmp"
  fi
}

deploy_input() {
  local rel dest fcitx_changed=0
  for rel in fcitx5/config fcitx5/profile autostart/ulauncher.desktop; do
    dest="$HOME/.config/$rel"
    if ! cmp -s "$REPO_DIR/config/$rel" "$dest"; then
      mkdir -p "$(dirname "$dest")"
      install -m 644 "$REPO_DIR/config/$rel" "$dest"
      note "更新 ~/.config/$rel"
      case "$rel" in
        fcitx5/*) fcitx_changed=1 ;;
        autostart/*) note "下次登录生效（Ulauncher 需重启才加载新环境变量）" ;;
      esac
    fi
  done
  if [ "$fcitx_changed" = 1 ] && command -v fcitx5-remote >/dev/null 2>&1 && pgrep -x fcitx5 >/dev/null; then
    fcitx5-remote -r || true
  fi
}

case "$COMP" in
  touchegg) deploy_touchegg ;;
  keyboard) deploy_keyboard ;;
  windows) deploy_windows ;;
  files) deploy_files ;;
  input) deploy_input ;;
  all) deploy_touchegg; deploy_files; deploy_keyboard; deploy_windows; deploy_input ;;
  *) echo "用法: $0 [touchegg|keyboard|windows|files|input|all]" >&2; exit 2 ;;
esac
log "部署完成。备份: $BK ；改动记录: $CHANGES ；回滚: $REPO_DIR/scripts/restore.sh $BK"
