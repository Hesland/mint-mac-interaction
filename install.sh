#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/scripts/lib.sh"
desktop_env
yes=0
dry=0
only=""
enable_xremap=1
while [ "$#" -gt 0 ]; do
  case "$1" in
    --yes) yes=1 ;;
    --dry-run) dry=1 ;;
    --no-enable-xremap) enable_xremap=0 ;;
    --only)
      [ "$#" -ge 2 ] || { echo '--only 缺少模块' >&2; exit 2; }
      only="$2"; shift
      case "$only" in gestures|keyboard|windows|files|input) ;; *) echo "未知模块: $only" >&2; exit 2;; esac ;;
    *) echo "用法: $0 [--yes] [--dry-run] [--only gestures|keyboard|windows|files|input] [--no-enable-xremap]" >&2; exit 2 ;;
  esac
  shift
done
modules=(gestures keyboard windows files input)
[ -z "$only" ] || modules=("$only")
fatal=0
check() { printf '%s | %s | %s\n' "$1" "$2" "$3"; }
echo '环境 | 结果 | 说明'
if (source /etc/os-release; [ "${ID:-}" = linuxmint ]); then check Mint PASS LinuxMint; else check Mint FAIL '要求 Linux Mint'; fatal=1; fi
desktop="${XDG_CURRENT_DESKTOP:-}"
if [[ "${desktop,,}" = *cinnamon* ]] || command -v cinnamon >/dev/null 2>&1; then
  check Cinnamon PASS '桌面或二进制存在'
else check Cinnamon FAIL '未检测到 Cinnamon'; fatal=1; fi
x11=0
if [ "${XDG_SESSION_TYPE:-}" = x11 ]; then x11=1
elif [ -n "${XDG_SESSION_ID:-}" ] && [ "$(loginctl show-session "$XDG_SESSION_ID" -p Type --value 2>/dev/null || true)" = x11 ]; then x11=1
elif command -v xdpyinfo >/dev/null 2>&1 && xdpyinfo >/dev/null 2>&1; then x11=1
elif command -v xset >/dev/null 2>&1 && xset q >/dev/null 2>&1; then x11=1
fi
if [ "$x11" = 1 ]; then check X11 PASS "$DISPLAY"; else check X11 WARN '未确认可达的 X11 会话'; fi
if grep -qi bcm5974 /proc/bus/input/devices; then check bcm5974 PASS '已发现'; else check bcm5974 WARN '未发现触控板'; fi
if sudo -n true 2>/dev/null; then check sudo PASS '免密检查通过'; else check sudo FAIL 'sudo -n true 失败'; fatal=1; fi
if curl -fsI -m 5 https://github.com >/dev/null 2>&1; then check network PASS GitHub
elif [ ! -x /usr/local/bin/xremap ] && [ -z "${XREMAP_ZIP:-}" ]; then
  check network FAIL '缺少 xremap 且未提供 XREMAP_ZIP'; fatal=1
else check network WARN 'GitHub 不可达'; fi
[ "$fatal" = 0 ] || exit 1

pending=()
action() { pending+=("$module: $*"); }
plan_file() { cmp -s "$1" "$2" || action "更新 $2"; }
plan_settings() {
  local schema key val cur
  while read -r schema key val; do
    case "$schema" in ''|\#*) continue;; esac
    if cur="$(gsettings get "$schema" "$key" 2>/dev/null)"; then
      setting_equal "$cur" "$val" || action "设置 $schema $key = $val"
    elif [ "$module" != files ]; then action "读取失败，需检查 $schema $key"
    else echo "WARN: 跳过未安装的 Nemo 设置 $schema $key"; fi
  done < "$1"
}
for module in "${modules[@]}"; do
  case "$module" in
    gestures)
      plan_file "$REPO_DIR/config/touchegg/touchegg.conf" "$HOME/.config/touchegg/touchegg.conf"
      while read -r key val; do
        case "$key" in ''|\#*) continue;; esac
        cur="$(gsettings get org.cinnamon.gestures "$key" 2>/dev/null || true)"
        setting_equal "$cur" "$val" || action "设置 gestures $key = $val"
      done < "$REPO_DIR/config/cinnamon/gestures.conf"
      [ "$(gsettings get org.cinnamon.desktop.wm.preferences num-workspaces 2>/dev/null || true)" = 4 ] || action '设置 4 个工作区'
      systemctl is-active --quiet touchegg || action '启动 touchegg'
      ;;
    keyboard)
      [ -x /usr/local/bin/xremap ] || action '安装 xremap 二进制'
      plan_file "$REPO_DIR/config/xremap/config.yml" "$HOME/.config/xremap/config.yml"
      render_xremap_unit | sudo -n cmp -s - /etc/systemd/system/xremap.service || action '更新 xremap 系统单元'
      plan_settings "$REPO_DIR/config/cinnamon/keybindings.conf"
      if [ -f "$HOME/.config/ulauncher/settings.json" ]; then
        [ "$(ulauncher_hotkey || true)" = '<Super>space' ] || action '设置 Ulauncher Super+Space'
      else echo 'WARN: Ulauncher settings.json 缺失，现有键盘模块不会创建此文件'; fi
      if [ "$enable_xremap" = 1 ]; then
        if ! systemctl is-active --quiet xremap || [ "$(systemctl is-enabled xremap 2>/dev/null || true)" != enabled ]; then action '看门狗试启用、检查日志并确认 xremap'; fi
      fi
      systemctl is-active --quiet mac-kbd-watchdog.timer && action '清理键盘看门狗' || true
      ;;
    windows)
      plan_settings "$WINDOWS_CONF"
      plan_file "$REPO_DIR/config/systemd/user/mac-fullscreen-space.service" "$HOME/.config/systemd/user/mac-fullscreen-space.service"
      ;;
    files)
      plan_settings "$NEMO_CONF"
      plan_file "$REPO_DIR/config/xremap/config.yml" "$HOME/.config/xremap/config.yml"
      if ! dpkg -s nemo-preview 2>/dev/null | grep -q '^Status: install ok installed$'; then action '安装 nemo-preview（新装后关闭 Nemo 文件窗口）'; fi
      while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in ''|\#*) continue;; esac
        line="${line//@HOME@/$HOME}"
        read -r uri rest <<< "$line"
        if ! awk -v uri="$uri" '$1 == uri {found=1} END {exit !found}' "$HOME/.config/gtk-3.0/bookmarks" 2>/dev/null; then action "追加书签 $uri"; fi
      done < "$NEMO_BOOKMARKS"
      ;;
    input)
      for rel in fcitx5/config fcitx5/profile autostart/ulauncher.desktop; do
        plan_file "$REPO_DIR/config/$rel" "$HOME/.config/$rel"
      done
      ;;
  esac
done
echo '将执行的动作'
if [ "${#pending[@]}" = 0 ]; then echo '已是目标状态，无需改动'; exit 0; fi
printf '  %s\n' "${pending[@]}"
[ "$dry" = 0 ] || exit 0
if [ "$yes" = 0 ]; then
  [ -t 0 ] || { echo '非交互输入，请显式传入 --yes' >&2; exit 1; }
  read -r -p '继续？[y/N] ' answer || exit 1
  [[ "$answer" = y || "$answer" = Y ]] || exit 1
fi
BK=""
xtrial=0
xprotected=0
if systemctl is-active --quiet xremap && [ "$(systemctl is-enabled xremap 2>/dev/null || true)" = enabled ]; then xprotected=1; fi
failure() {
  local rc=$?
  trap - EXIT
  if [ "$rc" != 0 ]; then
    if [ "$xtrial" = 1 ] && [ "$xprotected" = 0 ]; then
      bash "$REPO_DIR/scripts/kbd-disable.sh" || true
    fi
    sudo systemctl stop mac-kbd-watchdog.timer mac-kbd-watchdog.service 2>/dev/null || true
    echo "安装失败。回滚: $REPO_DIR/restore-all.sh \"$BK\" --yes 或 $REPO_DIR/scripts/restore.sh \"$BK\"" >&2
    echo "xremap: $(systemctl is-active xremap 2>/dev/null || true) / $(systemctl is-enabled xremap 2>/dev/null || true)；原为 active+enabled 的服务不会因失败而被停止。" >&2
  fi
  exit "$rc"
}
trap failure EXIT
BK="$("$REPO_DIR/scripts/backup.sh" | tail -1)"
export MAC_DEPLOY_BK="$BK"
# 从这里起包含所有模块和失败提示的输出。
exec > >(tee -a "$BK/install.log") 2>&1
for module in "${modules[@]}"; do
  component="$module"
  [ "$module" != gestures ] || component=touchegg
  "$REPO_DIR/scripts/deploy.sh" "$component"
  if [ "$module" = keyboard ]; then
    if [ "$enable_xremap" = 1 ] && { ! systemctl is-active --quiet xremap || [ "$(systemctl is-enabled xremap 2>/dev/null || true)" != enabled ]; }; then
      xtrial=1
      "$REPO_DIR/scripts/kbd-enable.sh"
      sleep 3
      systemctl is-active --quiet xremap
      journal="$(journalctl -u xremap -n 20 --no-pager)"
      if grep -Eqi 'error|panic' <<< "$journal"; then echo "$journal"; exit 1; fi
      "$REPO_DIR/scripts/kbd-confirm.sh"
      systemctl is-active --quiet xremap
      [ "$(systemctl is-enabled xremap 2>/dev/null || true)" = enabled ]
    fi
    sudo systemctl stop mac-kbd-watchdog.timer mac-kbd-watchdog.service 2>/dev/null || true
  fi
done
if systemctl is-active --quiet mac-kbd-watchdog.timer; then echo '键盘看门狗仍在运行，安装失败'; exit 1; fi
echo "安装完成。备份: $BK；核对: $REPO_DIR/verify.sh"
