#!/usr/bin/env bash
# 启用 xremap 键盘映射（试运行）：先装 5 分钟自动回滚看门狗，再 start（不 enable）。
# 用户确认可用后运行 kbd-confirm.sh；不确认则 5 分钟后自动停用。
# 任何时候 SSH 里 `sudo systemctl stop xremap` 即可立即恢复原生键盘。
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
SECS="${1:-300}"

[ -x /usr/local/bin/xremap ] && [ -f /etc/systemd/system/xremap.service ] && [ -f "$HOME/.config/xremap/config.yml" ] \
  || { echo "尚未部署：先运行 scripts/deploy.sh keyboard" >&2; exit 1; }

sudo systemctl stop mac-kbd-watchdog.timer mac-kbd-watchdog.service 2>/dev/null || true
sudo systemctl reset-failed mac-kbd-watchdog.timer mac-kbd-watchdog.service 2>/dev/null || true
# 1. 看门狗：N 秒后 stop 服务（且 disable，确保不残留自启）
sudo systemd-run --unit=mac-kbd-watchdog --on-active="${SECS}s" \
  /bin/sh -c 'systemctl stop xremap; systemctl disable xremap' >/dev/null
log "看门狗已装：${SECS}s 后自动停用 xremap"
# 2. 启动
sudo systemctl start xremap
sleep 2
if systemctl is-active --quiet xremap; then
  log "xremap 已启动（试运行）。确认可用: scripts/kbd-confirm.sh ；立即停用: scripts/kbd-disable.sh"
  systemctl list-timers mac-kbd-watchdog.timer --no-pager | head -3
else
  log "xremap 启动失败，已不影响键盘。日志:"; journalctl -u xremap -n 15 --no-pager
  sudo systemctl stop mac-kbd-watchdog.timer 2>/dev/null || true
  exit 1
fi
