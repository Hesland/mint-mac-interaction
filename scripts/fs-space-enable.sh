#!/usr/bin/env bash
# 可选启用实验性全屏工作区；先运行 deploy.sh windows。
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
systemctl --user enable --now mac-fullscreen-space
log "已启用实验性全屏工作区服务"
