#!/usr/bin/env bash
# 立即停用 xremap 并取消自启与看门狗，恢复原生键盘。
sudo systemctl stop mac-kbd-watchdog.timer mac-kbd-watchdog.service 2>/dev/null || true
sudo systemctl stop xremap 2>/dev/null || true
sudo systemctl disable xremap 2>/dev/null || true
echo "xremap 已停用: $(systemctl is-active xremap || true)"
