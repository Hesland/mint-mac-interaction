# mint-mac-interaction

Mac-style interaction for MacBook Pro running Linux Mint Cinnamon on X11.
Tested on MacBookPro12,1 with Linux Mint 22.3 Cinnamon/X11.
Modules: gestures, keyboard remapping, windows/workspaces, Nemo files, and input methods.
Install on the target machine with `./install.sh`.
Disclaimer: this changes keyboard mappings and desktop settings; review the backup and rollback instructions first. Use at your own risk.

让 MacBook Pro (Linux Mint 22.3 / Cinnamon / X11) 获得类 Mac 交互。部署在 **目标机 MBP** 上运行。

## 结构
- `scripts/backup.sh` 备份受管对象（文件 + dconf + 服务状态）到 `~/mac-interaction-backup/<时间戳>/`
- `scripts/deploy.sh [touchegg|keyboard|windows|files|input|all]` 幂等部署；每次先自动备份并写 `changes.txt`；默认仍为 touchegg
- `scripts/restore.sh [备份目录]` 回滚（默认最近一次；会先停 xremap 和实验性全屏服务）
- `scripts/restore.sh <备份目录> files` 仅回滚 Phase 3：书签、Nemo 设置、xremap 配置；只在配置变化且服务原为 active 时重启，不停止/禁用服务，不卸载 nemo-preview
- `scripts/kbd-enable.sh` / `kbd-disable.sh` 键盘映射启用（含 5 分钟自动回滚看门狗）/ 停用
- `scripts/fullscreen-space.py` 实验性 X11 全屏工作区；`scripts/fs-space-enable.sh` / `fs-space-disable.sh` 可选启停，部署不会自动启用
- `config/` 所有配置独立文件：touchegg、cinnamon 手势、xremap、systemd 单元
- `config/cinnamon/windows.conf` 窗口与固定工作区设置
- `docs/` 审计、手势、键盘选型、[窗口与工作区说明](docs/phase2-windows.md)、[Nemo 文件管理说明](docs/phase3-files.md)

## 用法（在 MBP 上）
```bash
git clone/复制本仓库到 ~/mac-interaction && cd ~/mac-interaction
scripts/deploy.sh touchegg     # 1B 手势
scripts/deploy.sh windows      # Phase 2 窗口与工作区；实验服务仅安装
scripts/deploy.sh files        # Phase 3 Nemo 设置、追加书签、预览与文件窗口快捷键
scripts/restore.sh <备份目录> files  # 仅回滚 Phase 3
scripts/restore.sh             # 回滚到上次备份
```
受管配置限用户级配置与 `/etc/systemd/system/xremap.service`；files 还会在缺少时通过 apt 安装 nemo-preview。不碰 /boot、lightdm、PAM、grub、内核参数。

## Phase 4：统一部署与核对

新增根目录入口：`install.sh`、`backup-all.sh`、`restore-all.sh`、`verify.sh`。
`config/fcitx5/{config,profile}` 管理输入法，`config/autostart/ulauncher.desktop` 管理 Ulauncher 登录环境；对应 `scripts/deploy.sh input`，也纳入 `all`。

```bash
./install.sh --dry-run                 # 只读检查环境、列出动作，不创建备份
./install.sh                           # 显示计划，交互确认后部署
./install.sh --yes                     # 非交互部署，并安全启用 xremap
./install.sh --yes --only input        # 仅部署输入法和 Ulauncher 自启动
./install.sh --yes --no-enable-xremap  # 安装键盘文件，跳过自动启用
XREMAP_ZIP=/path/to/xremap.zip ./install.sh --yes  # 使用预先下载的压缩包
./backup-all.sh                        # 备份全部模块；也可指定目录
./backup-all.sh /path/to/backup
./restore-all.sh latest --yes          # 全量恢复，停止并禁用 xremap
./restore-all.sh /path/to/backup --keep-xremap --yes
./verify.sh                           # 只读核对；有 FAIL 时退出非零
```

`--only` 可选 `gestures|keyboard|windows|files|input`，默认顺序为手势 → 键盘 → 窗口 → 文件 → 输入法。低层 `deploy.sh` 默认仍为 touchegg，keyboard 仍只安装。
安装先检查 Mint、Cinnamon、免密 sudo；X11 与 bcm5974 未确认时警告。GitHub 网络不可达通常警告，缺少 xremap 且未提供 XREMAP_ZIP 时失败。SSH 下会为未设置的 DISPLAY、DBUS_SESSION_BUS_ADDRESS、XDG_RUNTIME_DIR 补默认桌面会话值。
计划无待处理项时输出“已是目标状态，无需改动”，不备份；有改动时仅建立一个备份目录，所有模块追加 `changes.txt`，执行输出写入 `install.log`。`--dry-run` 不写文件、不修改服务；环境不满足硬性要求仍返回失败。非交互安装/恢复必须提供 `--yes`。

自动启用通过现有看门狗试运行，等待后检查 active 和最近 20 条日志无 error/panic，再取消看门狗并 enable；这是程序检查，实际按键仍需人工验证。失败时清理试启用状态并给出恢复命令，原本 active+enabled 的 xremap 不因模块失败被停止。键盘文件部署沿用既有行为，已运行的 xremap 不保证立即加载新配置；需要目标机确认加载情况。
`--keep-xremap` 保留运行/启用状态，配置或单元变化且原为 active 时重启；备份中二进制 ABSENT 时保留当前 xremap 文件与运行状态并警告。默认恢复仍停止/禁用键盘映射。旧备份只恢复 manifest 里已有项目；nemo-preview 不卸载。
输入法文件变化后尽力 reload fcitx5，Ulauncher 不由 input 模块重启，登录环境下次登录生效（或手动重启 Ulauncher）。只读 verify 不要求免密 sudo；系统单元无权比较时 WARN。

已知限制：无 Finder Miller 列视图、手势无跟手动画、Cmd+Tab 按窗口切换；全屏独立工作区为默认关闭的实验单元。单按 Cmd 菜单、Cmd+左右行首行尾与 Return 重命名未处理。Nemo 快捷键有文本框限制，预览依赖格式支持。详情和实机待验项见 [最终验收](docs/final-acceptance.md)。本地静态检查不能替代 MBP 桌面与重启验收。

## 贡献与开发

提交前运行 `bash scripts/check-sensitive.sh`，只读扫描 Git 跟踪文件的工作区内容（包含暂存的新文件）。新增文件请先 `git add` 再检查。检查范围不含 Git 历史；请勿提交备份或真实凭据。示例使用占位符；少数必要例外由脚本内精确白名单管理。
系统 xremap 单元使用 `@HOME@`（可用 `@USER@`）模板；部署、安装计划和核对均以目标用户的渲染结果比较。请以目标桌面用户运行安装，不要通过 `sudo ./install.sh` 改变目标 HOME。备份保存已安装单元，恢复时按原样还原；备份仅用于同一用户环境。

许可证：[MIT](LICENSE)。
