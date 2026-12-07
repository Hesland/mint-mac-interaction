# Phase 2：窗口与工作区

目标环境为 Linux Mint 22.3 / Cinnamon 6.6.9 / Muffin / X11。以下命令在目标机的 `~/mac-interaction` 运行；本地静态检查不能替代目标桌面验收。

| 能力 | 可行性 | 本仓库方案与限制 |
| --- | --- | --- |
| 4 个固定工作区 | 支持 | windows 模块关闭动态工作区，设置数量为 4；所有显示器参与工作区切换。 |
| 工作区左右滑动 | 支持（已有） | touchegg 模块的 Cinnamon 原生三指左右手势切换工作区；windows 不改手势配置。 |
| 边缘循环 / 切换动画 | 支持 | 默认不首尾循环，启用工作区切换动画；要循环，将 windows.conf 的 workspace-cycle 改为 true 后重新部署。 |
| 跨工作区查看窗口 | 支持 | Alt+Tab 展示所有工作区的窗口；切换到窗口所在工作区，不把窗口拉到当前工作区。 |
| Cmd+Tab 按应用分组 | 部分支持；原生分组不支持 | Cinnamon 的 switch-windows 按窗口切换，样式包括 icons、icons+thumbnails、thumbnails 等；这里保留 icons+thumbnails。样式不提供 macOS 式应用分组。最接近的组合是 switch-windows + switch-group。Cmd 映射由现有 keyboard 模块提供。 |
| Cmd+` 同应用窗口 | 支持（有限制） | 现有 switch-group 循环当前工作区内同 WM_CLASS 的窗口，不是跨工作区按进程分组；不同 WM_CLASS 的同应用窗口可能无法归组。 |
| 全屏窗口独占 Space | 不支持原生；实验性可选 | 用户服务监听 X11 事件，借用已有空工作区，默认关闭；不会创建或超过 4 个目标工作区。 |
| 触控板跟手动画 | 不支持 | Cinnamon 原生限制；现有手势触发工作区切换，动画不随手指位移逐帧跟随。 |
| gTile / Super+方向键平铺 | 支持兼容 | 本模块不修改其快捷键；已有配置保持有效。 |
| xremap | 保持现状 | windows 模块不修改 xremap 配置或服务，也不启用键盘映射。 |

## 部署与还原

```bash
cd ~/mac-interaction
scripts/deploy.sh windows
# all 也包含 windows；默认不带参数仍只部署 touchegg。
# 如需已有 Cmd+Tab / Cmd+` 映射，按键盘文档单独部署和启用 keyboard。
scripts/restore.sh                 # 最近一次备份
scripts/restore.sh ~/mac-interaction-backup/<时间戳>
```

配置格式为 `schema key gsettings字面值`。部署比较当前值后才修改，改动写入该次备份的 `changes.txt`。备份对 windows.conf 中每个键记录部署前的实际值到 `windows-keys.txt`，包括工作区数量；用户单元是否存在由通用 manifest 记录。还原先尽力停止、禁用实验服务，再恢复文件和逐键设置，不重置 `/org/cinnamon/` 根路径。旧备份没有 windows-keys.txt 时跳过这些键；旧 manifest 未记录的用户单元也不会被删除，但服务仍会被停止、禁用。还原不会自动重新启用实验服务。

模态对话框不再附着父窗口；本模块不改 Nemo、fcitx5、手势配置或键位配置。部署仅复制用户单元到 `~/.config/systemd/user/` 并刷新 systemd；脚本通过单元中的绝对路径引用，仓库必须位于 `~/mac-interaction`。首次部署默认关闭实验服务；重复部署不会改变用户已手动启用的服务状态。

## 实验性全屏工作区

目标机已安装 python-xlib 0.33。该服务订阅根窗口 `_NET_CLIENT_LIST` 及客户端 `_NET_WM_STATE`，阻塞等待 X 事件，不使用轮询。窗口进入全屏时记录原工作区，从已有数量的前四个工作区中选第一个空工作区，发送 EWMH 搬窗、切换请求。无空位则不操作，不创建工作区。

空位检查忽略 sticky、桌面及 dock；不接管对话框、启动画面、sticky 或启动时已经全屏的窗口。原工作区除该窗口外已空时也不搬动；已经分配独立工作区的窗口不会重复分配。退出全屏时尝试搬回原处并切回；窗口销毁时只切回，原索引已失效则跳过。

```bash
# 先停用服务，再手动演练；按 Ctrl+C 结束。演练输出到 stderr。
scripts/fs-space-disable.sh
python3 scripts/fullscreen-space.py --dry-run

# 自愿启用 / 停用（无须 sudo）
scripts/fs-space-enable.sh
scripts/fs-space-disable.sh
systemctl --user status mac-fullscreen-space
journalctl --user -u mac-fullscreen-space -n 50
```

风险：这不是 Muffin 原生 Space。窗口管理器可能拒绝或延迟请求；应用自行搬窗、多屏和多个全屏窗口并发时可能抢焦点或出现竞态，退出/销毁窗口也会主动切回原工作区。服务仅记忆本次进程内的来源，停止、崩溃或重启后不会自动还原搬窗历史；停用前请先退出所管理窗口的全屏，必要时手动搬回。DISPLAY 默认固定为 `:0`，其他显示编号需要用户单元覆盖配置。窗口消失等处理异常记录到 stderr 后继续等待事件；连接失效导致退出时，systemd 在 60 秒内最多启动 3 次，避免持续崩溃重启。

## 目标机人工验收清单

- 部署 windows 前后查看备份 `windows-keys.txt`、manifest 和 `changes.txt`；再次部署确认相同设置不重复写入。
- 确认有 4 个固定工作区，多显示器一起切换；最左/右边缘不环绕，切换有动画。已有手势部署后测试三指左右滑动。
- 确认 Alt+Tab 列出所有工作区窗口，选择后切到其工作区；已启用 keyboard 时验证 Cmd+Tab 和当前工作区的 Cmd+`，理解其不按应用分组。
- 确认模态对话框行为、gTile 与 Super+方向键仍符合预期。
- 首次部署后检查实验服务未启动、未 enable。先用 dry-run：同工作区保留两个普通窗口，将一个全屏，观察选择第一个空位；退出全屏观察返回计划，确认没有搬窗。
- 可选启用实验服务后重复上述操作，确认退出全屏/销毁会返回；测试没有空位、原本独占、sticky、对话框、并发全屏与多屏，检查日志。任何不稳定均停用。
- 退出全屏再停用服务；运行 restore，确认窗口设置恢复为备份值，用户单元按 manifest 还原或删除，服务停止且禁用。

本阶段只在本地进行 shell/Python 语法和差异检查；上述行为需要在目标机实际验收。
