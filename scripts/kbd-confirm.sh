#!/usr/bin/env bash
# 用户确认键盘映射可用后：取消看门狗并设为开机自启。
set -euo pipefail
systemctl is-active --quiet xremap || { echo "xremap 未运行（可能已被看门狗停用），先 kbd-enable.sh" >&2; exit 1; }
sudo systemctl stop mac-kbd-watchdog.timer mac-kbd-watchdog.service 2>/dev/null || true
sudo systemctl enable xremap
echo "已取消看门狗并 enable xremap（开机自启）。停用: scripts/kbd-disable.sh"
