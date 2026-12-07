# 最终验收记录

目标环境：Linux Mint 22.3 / Cinnamon / X11，MacBook。以下状态描述已提供的能力；目标机体验、按键与重启结果由使用者补录，不把本地静态检查当作实机通过。

## 1 目标 vs 实际

### A 触控板手势

| 项 | 状态(支持/部分/不支持) | 原因/说明 |
| --- | --- | --- |
| 双指滚动 | 支持 | 保留 libinput 原生行为 |
| 三指上滑工作区总览、左右切换 | 支持 | Cinnamon 原生 Expo 与工作区动作 |
| 三指下滑、四指张开窗口总览 | 部分 | 原生 Scale 显示当前工作区所有窗口，非仅当前应用；手感待验 |
| 四指捏合显示桌面 | 支持 | 原生 TOGGLE_DESKTOP，手感待验 |
| 跟手动画、三指拖拽、Launchpad | 不支持 | Cinnamon 无跟手动画，其余未实施 |

### B 窗口与工作区

| 项 | 状态(支持/部分/不支持) | 原因/说明 |
| --- | --- | --- |
| 四个固定工作区、多屏切换 | 支持 | 关闭动态工作区；默认不循环，保留切换动画 |
| 跨工作区窗口选择 | 支持 | Alt+Tab 显示所有工作区，切到窗口所在工作区 |
| Cmd+Tab 按应用分组 | 部分 | 按窗口切换，不能提供 macOS 应用分组 |
| Cmd+` 同应用窗口 | 部分 | 仅当前工作区、同 WM_CLASS |
| 全屏独占 Space | 部分 | 非原生；实验服务借用前四个工作区中的空位，默认关闭 |
| gTile、Super+方向键 | 支持 | 保留既有设置，本阶段未修改 |

### C 键盘

| 项 | 状态(支持/部分/不支持) | 原因/说明 |
| --- | --- | --- |
| Cmd 常见编辑快捷键 | 部分 | xremap X11 按应用映射；实机按键待验 |
| 终端快捷键与物理 Ctrl | 支持 | 终端 Cmd 映射 Ctrl+Shift，物理 Ctrl 保留；需实测 |
| Super+Space 启动器、Ctrl+Space 输入法 | 支持 | 沿用 keyboard 热键，input 管理 fcitx5 与登录环境 |
| 单按 Cmd 菜单、Cmd+左右行首行尾 | 不支持 | 未处理/未添加 |
| 外接键盘、Barrier 转发 | 部分 | evdev 映射影响所有被抓取设备，转发需实测 |

### D 文件管理器

| 项 | 状态(支持/部分/不支持) | 原因/说明 |
| --- | --- | --- |
| Finder Miller 列视图 | 不支持 | Nemo 无此能力；名称/大小等列表列不等于 Miller 列 |
| 树状侧栏、列表展开、路径栏、书签 | 支持 | Nemo 原生设置；书签呈现、目录路径待核对 |
| 空格预览 | 部分 | nemo-preview，格式依赖解码器，文本框仍输入空格 |
| Finder 风格快捷键 | 部分 | 仅 Nemo 文件窗口；依赖 xremap；无法识别文本框焦点 |
| 删除确认、批量重命名 | 部分 | 保持清空垃圾桶确认，多选 F2 的工具依赖系统配置 |
| Return 重命名 | 不支持 | 保留打开文件/确认行为，避免破坏文本框 |

依据：[手势](phase1-gestures.md)、[键盘](phase1-keyboard.md)、[窗口](phase2-windows.md)、[文件](phase3-files.md)。

## 2 已知限制与遗留

- Finder Miller 列视图不支持，用户决定维持 Nemo，将来可能自行魔改 Pantheon Files
- Cinnamon 手势无跟手动画
- Cmd+Tab 不按应用分组
- 全屏独立工作区仅实验性单元默认关闭
- 单独按 Cmd 弹菜单未处理
- Cmd+←/→ 行首行尾未加
- Return 重命名未做
- Nemo Cmd+Backspace 在文本框内也是 Delete；同应用窗口按 WM_CLASS 判断，预览格式、批量重命名工具及 Barrier 转发需实测。
- 实验全屏服务不创建工作区；并发、多屏可能竞态，重启不保留搬窗历史，停用前应退出受管全屏。
- 实验单元引用 `~/mac-interaction/scripts/fullscreen-space.py`，仓库位置需匹配；SSH 默认桌面 DISPLAY 为 :0。

## 3 各阶段实施记录

| 阶段 | 静态范围 | 实机验收结果 |
| --- | --- | --- |
| Phase 0 | 环境审计、备份边界 | 请补录 |
| Phase 1 | Cinnamon 手势、xremap 键盘方案与看门狗 | 请补录 |
| Phase 2 | 固定工作区、窗口设置、可选实验全屏服务 | 请补录 |
| Phase 3 | Nemo 设置、书签、预览与专用快捷键 | 请补录 |
| Phase 4 | input 模块、统一部署/备份/恢复/核对入口 | 请补录 |

- 4de9104 init (Phase 0 审计)
- 357f0ea / 544f738 Phase 1A/1B：部署骨架 + 手势
- 0da348c / 5ef6665 Phase 1C：xremap 键盘（看门狗试启用 → 确认）
- 1ef9536 Phase 2：窗口与工作区
- bfc7ebf Phase 3：Nemo 文件模块
- Phase 4（本次提交，见 `git log -1`）：input 模块 + install/backup-all/restore-all/verify + 文档

## 4 回滚方法汇总

以下在仓库根目录运行，备份目录由部署输出，或用 `MAC_BACKUP_ROOT` 指定的根目录下 LATEST 定位。

| 范围 | 方法 | 影响 |
| --- | --- | --- |
| 紧急键盘恢复 | `sudo systemctl stop xremap` | 立即停映射；不取消自启或看门狗 |
| 键盘停用 | `scripts/kbd-disable.sh` | 停止、禁用并清理看门狗 |
| 手势临时关闭 | `gsettings set org.cinnamon.gestures enabled false` | 仅关闭 Cinnamon 手势；精确恢复用全量备份 |
| 窗口模块 | `scripts/restore.sh <备份目录> windows` | 恢复窗口键与实验单元，停止实验服务 |
| 文件模块 | `scripts/restore.sh <备份目录> files` | 书签、Nemo 键与 xremap 配置；不卸载预览器，原 active 且配置变化时重启 |
| input / keyboard 精确恢复 | `./restore-all.sh <备份目录> --yes` | 没有独立精确恢复入口；按 manifest 全量还原（含输入法、启动器、键盘） |
| 全量 | `./restore-all.sh latest --yes` 或 `scripts/restore.sh <备份目录>` | 默认停止/禁用 xremap，恢复文件与 dconf |
| 保留键盘运行状态 | `./restore-all.sh <备份目录> --keep-xremap --yes` | 原 active 且配置/单元变化时重启；备份无二进制则保留当前 xremap 文件与运行状态 |

恢复后运行 `./verify.sh` 查看差异；恢复的目标是备份状态，可能与仓库期望不同并出现 FAIL。需要重新部署时执行 `./install.sh --yes`。旧备份未记录的 input 文件不会被删除或恢复。

## 5 重启后持久性核对

运行 `./verify.sh`，核对 xremap active/enabled、touchegg active/enabled、看门狗未活动、Ulauncher 自启动文件与 Super+Space、fcitx5 默认拼音和 Ctrl+Space；检查四个工作区、Nemo 设置/书签和默认关闭的实验全屏服务。人工确认 Ulauncher 新登录环境中的中文输入。

2026-12-08 MBP 实测（未重启机器）：
- `systemctl is-enabled xremap` = enabled；touchegg = enabled；`~/.config/autostart/ulauncher.desktop` 存在；dconf（Nemo/手势/工作区）值经 verify.sh 核对一致。
- verify.sh：PASS=71 FAIL=0 WARN=0。
- 往返：backup-all → restore-all latest --yes（xremap 按提示停用）→ install --yes（看门狗试启用后确认 enable）→ verify 全绿；再次 install --yes 输出「已是目标状态」，dry-run 无副作用。

## 6 用户待验清单

按各阶段文档逐项测试手势手感、窗口切换、终端/普通应用快捷键、Nemo 文本框/预览/重命名、输入法与 Ulauncher。还需在目标机验证 dry-run 无文件副作用、一次备份、多次安装无待处理项，以及备份恢复往返。请补录实际结果。

- [ ] 真实重启后：Cmd 键映射、触控板手势、4 个工作区是否仍生效
- [ ] 重启后 Ulauncher（Super+Space）搜索框能否输入中文（autostart 新环境变量下次登录生效）
- [ ] Ctrl+Space 切换拼音输入法、Cmd+Space 不冲突
- [ ] Nemo 空格预览、Cmd 快捷键手感
