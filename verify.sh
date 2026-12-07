#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/scripts/lib.sh"
desktop_env
passes=0
fails=0
warns=0
row() {
  local result="$5"
  printf '%s | %s | %s | %s | %s\n' "$1" "$2" "$3" "${4//$'\n'/; }" "$result"
  case "$result" in PASS) passes=$((passes+1));; FAIL) fails=$((fails+1));; WARN) warns=$((warns+1));; esac
}
expect() {
  local result=FAIL
  [ "$3" != "$4" ] || result=PASS
  [ "$result" = PASS ] || result="${5:-FAIL}"
  row "$1" "$2" "$3" "$4" "$result"
}
service() {
  local actual
  actual="$(systemctl "is-$3" "$2" 2>/dev/null || true)"
  expect "$1" "$2 $3" "$3" "$actual"
}
compare() {
  local result=PASS
  cmp -s "$2" "$3" || result="${4:-FAIL}"
  row "$1" "$3 与仓库比较" '一致' "$([ "$result" = PASS ] && echo 一致 || echo 不同或不可读)" "$result"
}
settings() {
  local schema key val cur
  while read -r schema key val; do
    case "$schema" in ''|\#*) continue;; esac
    cur="$(gsettings get "$schema" "$key" 2>/dev/null || true)"
    if setting_equal "$cur" "$val"; then row "$1" "$schema $key" "$val" "$cur" PASS
    else row "$1" "$schema $key" "$val" "$cur" FAIL; fi
  done < "$2"
}
ini_value() {
  awk -v section="$2" -v key="$3" '
    /^\[/ {inside=($0 == "[" section "]"); next}
    inside && index($0, key "=") == 1 {print substr($0, length(key)+2); found=1; exit}
    END {if (!found) print "<缺失>"}
  ' "$1" 2>/dev/null || true
}
echo '模块 | 检查项 | 期望 | 实际 | 结果(PASS/FAIL/WARN)'
service gestures touchegg active
while read -r key val; do
  case "$key" in ''|\#*) continue;; esac
  cur="$(gsettings get org.cinnamon.gestures "$key" 2>/dev/null || true)"
  if setting_equal "$cur" "$val"; then row gestures "$key" "$val" "$cur" PASS
  else row gestures "$key" "$val" "$cur" FAIL; fi
done < "$REPO_DIR/config/cinnamon/gestures.conf"
compare gestures "$REPO_DIR/config/touchegg/touchegg.conf" "$HOME/.config/touchegg/touchegg.conf"
service keyboard xremap active
service keyboard xremap enabled
actual=缺失; [ ! -x /usr/local/bin/xremap ] || actual=存在
expect keyboard xremap二进制 存在 "$actual"
compare keyboard "$REPO_DIR/config/xremap/config.yml" "$HOME/.config/xremap/config.yml"
unit=/etc/systemd/system/xremap.service
if render_xremap_unit | cmp -s - "$unit"; then
  row keyboard xremap单元 一致 一致 PASS
elif [ -r "$unit" ]; then row keyboard xremap单元 一致 不同 FAIL
elif render_xremap_unit | sudo -n cmp -s - "$unit" 2>/dev/null; then
  row keyboard xremap单元 一致 一致 PASS
else row keyboard xremap单元 一致 '缺失、不同或无权读取' WARN; fi
settings keyboard "$REPO_DIR/config/cinnamon/keybindings.conf"
actual="$(systemctl is-active mac-kbd-watchdog.timer 2>/dev/null || true)"
if [ "$actual" = active ] || [ "$actual" = activating ]; then row keyboard 看门狗 非active "$actual" FAIL
else row keyboard 看门狗 非active "$actual" PASS; fi
expect keyboard Ulauncher热键 '<Super>space' "$(ulauncher_hotkey || true)"
expect windows num-workspaces 4 "$(gsettings get org.cinnamon.desktop.wm.preferences num-workspaces 2>/dev/null || true)"
settings windows "$WINDOWS_CONF"
for state in active enabled; do
  actual="$(systemctl --user "is-$state" mac-fullscreen-space 2>/dev/null || true)"
  if [ "$actual" = "$state" ]; then row windows "实验全屏服务 $state" "非$state" "$actual" WARN
  else row windows "实验全屏服务 $state" "非$state" "$actual" PASS; fi
done
settings files "$NEMO_CONF"
actual=未安装
if dpkg -s nemo-preview 2>/dev/null | grep -q '^Status: install ok installed$'; then actual=已安装; fi
expect files nemo-preview 已安装 "$actual"
while IFS= read -r line || [ -n "$line" ]; do
  case "$line" in ''|\#*) continue;; esac
  line="${line//@HOME@/$HOME}"
  read -r uri rest <<< "$line"
  actual=缺失
  if awk -v uri="$uri" '$1 == uri {found=1} END {exit !found}' "$HOME/.config/gtk-3.0/bookmarks" 2>/dev/null; then actual=存在; fi
  expect files "书签 $uri" 存在 "$actual"
done < "$NEMO_BOOKMARKS"
actual=缺失
if grep -qx 'DefaultIM=pinyin' "$HOME/.config/fcitx5/profile" 2>/dev/null; then actual=pinyin; fi
expect input DefaultIM pinyin "$actual"
for section in Hotkey/EnumerateGroupForwardKeys Hotkey/EnumerateGroupBackwardKeys; do
  expect input "$section 0=" '' "$(ini_value "$HOME/.config/fcitx5/config" "$section" 0)"
done
expect input 'Hotkey/TriggerKeys 0=' Control+space "$(ini_value "$HOME/.config/fcitx5/config" Hotkey/TriggerKeys 0)"
actual=未运行; if pgrep -x fcitx5 >/dev/null; then actual=运行; fi
expect input fcitx5进程 运行 "$actual" WARN
actual=缺失
if grep -q '^Exec=.*GTK_IM_MODULE=fcitx\([[:space:]]\|$\)' "$HOME/.config/autostart/ulauncher.desktop" 2>/dev/null; then actual=包含; fi
expect input 'Exec GTK_IM_MODULE=fcitx' 包含 "$actual"
for rel in fcitx5/config fcitx5/profile autostart/ulauncher.desktop; do
  compare input "$REPO_DIR/config/$rel" "$HOME/.config/$rel" WARN
done
service persistence xremap enabled
service persistence touchegg enabled
actual=缺失; [ ! -f "$HOME/.config/autostart/ulauncher.desktop" ] || actual=存在
expect persistence Ulauncher自启动 存在 "$actual"
printf '汇总: PASS=%s FAIL=%s WARN=%s\n' "$passes" "$fails" "$warns"
[ "$fails" = 0 ]
