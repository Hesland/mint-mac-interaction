#!/usr/bin/env bash
set -euo pipefail
# 公共定义：被 backup/restore/deploy 共同使用。只管理下列白名单对象。
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKUP_ROOT="${MAC_BACKUP_ROOT:-$HOME/mac-interaction-backup}"
WINDOWS_CONF="$REPO_DIR/config/cinnamon/windows.conf"
NEMO_CONF="$REPO_DIR/config/nemo/nemo.conf"
NEMO_BOOKMARKS="$REPO_DIR/config/nemo/bookmarks.txt"
export DISPLAY="${DISPLAY:-:0}"

# 用户级文件/目录（备份 + 还原）
MANAGED_PATHS=(
  "$HOME/.config/touchegg"
  "$HOME/.config/ulauncher/settings.json"
  "$HOME/.config/xremap"
  "$HOME/.config/systemd/user/mac-fullscreen-space.service"
  "$HOME/.config/gtk-3.0/bookmarks"
  "$HOME/.config/fcitx5/config"
  "$HOME/.config/fcitx5/profile"
  "$HOME/.config/autostart/ulauncher.desktop"
)
# 系统级文件（需 sudo；只允许 systemd 单元，不碰 /boot lightdm PAM grub）
MANAGED_SYS_PATHS=(
  "/etc/systemd/system/xremap.service"
  "/usr/local/bin/xremap"
)
# dconf 路径（备份 dump + 还原 load）
MANAGED_DCONF=(
  "/org/cinnamon/gestures/"
  "/org/cinnamon/desktop/wm/preferences/"
  "/org/cinnamon/desktop/keybindings/"
  "/org/nemo/"
)

log() { printf '[mac-interaction] %s\n' "$*"; }

# SSH 入口共享桌面会话环境；仅设置本进程变量。
desktop_env() {
  export DISPLAY="${DISPLAY:-:0}"
  export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
  export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"
}

# GVariant 数组的空格不影响值；避免计划反复报告相同快捷键。
setting_equal() {
  [ "$1" = "$2" ] && return 0
  python3 - "$1" "$2" <<'PYVALUE'
import ast, sys
try:
    equal = ast.literal_eval(sys.argv[1]) == ast.literal_eval(sys.argv[2])
except (ValueError, SyntaxError):
    equal = False
sys.exit(0 if equal else 1)
PYVALUE
}

ulauncher_hotkey() {
  python3 - "$HOME/.config/ulauncher/settings.json" <<'PYJSON'
import json, sys
try:
    print(json.load(open(sys.argv[1], encoding="utf-8")).get("hotkey-show-app", ""))
except (OSError, ValueError):
    sys.exit(1)
PYJSON
}

# 仅渲染仓库模板；备份中的已安装单元必须按原样保存、还原。
# 使用字符串替换，避免 HOME 中的 &、反斜线被 sed 当作替换语法。
render_xremap_unit() {
  local line
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line//@HOME@/"$HOME"}"
    line="${line//@USER@/"$(id -un)"}"
    printf '%s\n' "$line"
  done < "$REPO_DIR/config/systemd/xremap.service"
}
