#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
systemctl --user disable --now mac-fullscreen-space
log "已停用实验性全屏工作区服务"
