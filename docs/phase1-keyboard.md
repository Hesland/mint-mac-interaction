# Phase 1C：键盘（Cmd=Super 应用级映射）

## 选型对比（X11 下需按窗口/应用区分，终端与非终端行为不同）
| 方案 | 按应用区分 | 安装 | 成熟度/维护 | 结论 |
|---|---|---|---|---|
| keyd | 本体不支持；需配 `keyd-application-mapper`（X11 可用） | apt 无；需源码编译 | 活跃 | ❌ 两件套+要编译，GitHub 慢，复杂度高 |
| xkeysnail | ✅ Xlib 取窗口类 | pip（python-xlib/evdev/inotify-simple 等依赖，Ubuntu 24.04 需 venv/--break-system-packages） | 基本停更（最新 0.4.0, 2020） | ⚠ 依赖多、停更 |
| **xremap (x11 版)** | ✅ `application: only/not`（X11 窗口类，支持正则） | **单个静态二进制**（v0.15.20 release zip，无需 apt/pip） | 活跃 | ✅ **选用** |

## 所选原型
- 二进制 `/usr/local/bin/xremap`（0.15.20 x11，已安装）
- 配置 `config/xremap/config.yml` → `~/.config/xremap/config.yml`
- systemd 单元 `config/systemd/xremap.service`（已安装，**未启动、未 enable**）
- 原生配套（`config/cinnamon/keybindings.conf`，**已应用**，不依赖 xremap）：
  Cmd+Tab/Cmd+Shift+Tab=窗口切换，Cmd+\`=同应用窗口切换（Alt 版保留）；释放 `<Super>space`（原为输入源切换，本机仅 1 个 xkb 源，输入法由 fcitx5 管）；Ulauncher 热键 `<Primary>space`→`<Super>space`（已重启 Ulauncher）。

## 映射规则
- 终端（xfce4-terminal、gnome-terminal、kitty、alacritty、tilix、terminator、konsole、xterm、urxvt、wezterm）：Cmd+C/V/T/N/W/F/A → Ctrl+Shift+同键；物理 Ctrl+C 仍是中断。
- 其他应用：Cmd+C/V/X/A/Z/S/F/G/N/T/W/R/L/O/P/Q → Ctrl+同键；Cmd+Shift+Z/T/N → Ctrl+Shift+同键。
- 物理 Ctrl 不动；不映射 Super+Tab/\`/Space/单击 Super。
- 配置已用 xremap 解析校验（能进入设备选择，无配置错误）。**尚未做实机按键验证。**

## 状态
- 启用：❌ 尚未启用（需用户在场验证）。看门狗：未装（kbd-enable.sh 时才装）。
- 流程（SSH 在 MBP 上）：
  1. `~/mac-interaction/scripts/kbd-enable.sh [秒数=300]` ：装看门狗（默认 5 分钟后自动停用并 disable）→ start xremap（不 enable）
  2. 用户验证清单通过后 `scripts/kbd-confirm.sh`：取消看门狗 + enable 开机自启
  3. 任何时刻立即回退：`sudo systemctl stop xremap` 或 `scripts/kbd-disable.sh`
  4. 全量回滚（含 Cinnamon 快捷键、Ulauncher 热键、删除二进制/单元）：`scripts/restore.sh <备份目录>`（该备份是键盘部署前的状态）

## 已知风险/注意
- xremap 在 evdev 层改写键，以 root 抓取全部键盘（含 USB 外接）；Barrier 作为 server 时 Cmd+C 会被转成 Ctrl+C 再转发（对 Windows 端反而合适，但需实测）。
- 不会影响 fcitx5（其触发键为物理 Ctrl+Space/Shift 系，不经 Super）。
- 单击 Super 仍会打开 Cinnamon 菜单（Mac 无此行为），未处理。
- 未改 /boot、lightdm、PAM、grub、内核参数、hid_apple。

## 用户验证清单
见最终验收文档。
