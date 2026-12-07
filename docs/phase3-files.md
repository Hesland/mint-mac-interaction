# Phase 3：Nemo 文件管理

目标为 Linux Mint 22.3 / Cinnamon / X11。保留 Nemo，不替换为 Thunar，不安装主题或列视图补丁。以下桌面行为均待 MBP 实机验收；本地语法检查不能替代验收。

## Nemo 与 Thunar

| 项目 | Nemo | Thunar |
| --- | --- | --- |
| 桌面整合 | Cinnamon 默认文件管理器，负责桌面整合 | 较轻量，主要面向 Xfce；替换会增加 Cinnamon 整合成本 |
| 树状导航 | 内置树状侧栏；列表内也可展开文件夹 | 默认侧栏并非树状，可切换树状导航 |
| 空格快速预览 | nemo-preview 提供 Quick Look 式预览 | 默认没有同等的空格预览，需额外工具与配置 |
| 批量重命名 | 支持多选重命名入口；实际工具取决于系统配置 | 有批量重命名工具 |
| Miller 多列浏览 | 不支持 | 不提供 Finder 式多列浏览 |

结论：保留 Nemo。其树状侧栏、nemo-preview、批量重命名入口和 Cinnamon 整合足以覆盖本阶段需求；Thunar 更轻，但不会解决 Finder 列视图需求。

## 可行性

| 能力 | 可行性 | 方案与限制 |
| --- | --- | --- |
| Miller column view（多列浏览） | 不支持 | Nemo 没有列视图，也无稳定扩展；用列表视图 + 树状侧栏替代，不做 hack。列表的名称/大小/修改日期列并非 Miller 列视图。 |
| 侧栏 | 支持 | 启用侧栏并选择 tree；列表内展开箭头单独启用。垃圾桶与网络是 Nemo 内置入口，不重复写书签；树状侧栏下书签的呈现需实机检查，可切换位置侧栏查看。 |
| Ctrl+L 路径栏 | 支持 | 显示位置输入栏，Ctrl+L 聚焦；Cmd+Shift+G 映射到 Ctrl+L。 |
| 空格预览 | 部分支持 | 安装 nemo-preview，文件列表中空格预览；支持格式取决于预览器和系统解码器，文本框中仍为空格输入。 |
| Finder 风格快捷键 | 部分支持 | 限 Nemo 文件窗口；依赖已启用的 xremap，见下表与文本框限制。 |
| 删除确认 | 部分支持 | 保持 confirm-trash=true（清空垃圾桶确认）；不改 confirm-move-to-trash 或 swap-trash-delete，不承诺每次移入垃圾桶都弹确认，需实机核对。 |
| 批量重命名 | 部分支持 | 多选后 F2 调用 Nemo 的重命名入口；是否已有批量重命名工具需实机确认，本模块不额外安装该工具。 |

## 快捷键（Cmd 即 Super）

| 按键 | Nemo 原生按键 / 行为 |
| --- | --- |
| Cmd+Shift+G | Ctrl+L，输入路径 |
| Cmd+↑ / Cmd+↓ | Alt+↑ / Alt+↓，上级 / 打开所选目录（待实机确认） |
| Cmd+[ / Cmd+] | Alt+← / Alt+→，后退 / 前进 |
| Cmd+Backspace | Delete，默认移入垃圾桶 |
| Cmd+Shift+. | Ctrl+H，显示 / 隐藏隐藏文件 |
| Cmd+Shift+N | Ctrl+Shift+N，新建文件夹 |
| Cmd+C / V / X / A | 沿用既有通用规则的 Ctrl+C / V / X / A |
| 空格 | nemo-preview 快速预览，无需映射 |
| F2 | 原生重命名；多选时进入批量重命名流程 |
| Return | 保留原生打开文件 / 对话框确认，不映射到 F2 |

xremap 无法判断文本框是否聚焦，因此 **不映射 Return→F2**，否则会破坏打开文件与对话框确认。Cmd+Backspace→Delete 在文本框内也会触发，可能删除光标后的字符，这是已知限制。Nemo 匹配使用 `/(?i)^nemo$/`，不匹配 `nemo-desktop`；请核实 MBP 上真实文件窗口 WM_CLASS，必要时调整。

## 部署与回滚

```bash
cd ~/mac-interaction
scripts/deploy.sh files
scripts/restore.sh <备份目录> files
```

`all` 包含 files；为让配置检查与失败恢复先执行，files 在 keyboard 复制同一 xremap 配置之前运行。默认部署仍为 touchegg。Nemo 设置比较后才写入；备份保存 `nemo-keys.txt`、`/org/nemo/` dconf 及 GTK 书签文件，缺失 schema/key 时逐键跳过。

书签模板用 `@HOME@` 在部署时替换为 `$HOME`，中文路径以 URI 编码保存。包含主目录、Desktop（桌面）、文档、下载、图片、音乐、视频、工作区 mac-interaction 和应用程序。只按 URI 追加缺失项，保留用户原有标签和顺序，不删除、不重排；不会创建这些目录。若目标机桌面目录不是 `~/Desktop`，请核对模板。

仅在 `dpkg -s` 未显示已安装时，先把 apt 模拟安装清单写入 `changes.txt`，再非交互安装 nemo-preview；只在新装成功后用带超时的 `nemo -q` 关闭文件窗口，让下次打开加载预览。不会杀死 nemo-desktop；操作会关闭当前文件窗口，应在目标机先完成文件操作。

files 不安装 xremap 二进制或单元，不启用服务。配置不同才先复制到临时目录校验：优先 `xremap --check`，不支持则使用已安装的 Python yaml 模块，否则记录跳过。保存旧配置后安装；只有服务原为 active 才重启，等待 2 秒确认 active。失败则恢复旧配置、再次重启并报错退出。原本非 active 时只更新配置，不启动；如需启用沿用现有键盘模块流程。

Phase 3 回滚按 manifest 恢复 GTK 书签（EXISTS 复制，ABSENT 删除），逐键恢复 Nemo 设置，并恢复备份中的 xremap 配置；旧备份未记录的项目跳过。**不停止或禁用 xremap**；配置有变化且服务原为 active 时仍须重启并确认 active，这是服务操作的唯一例外，并非完全不触碰服务。仅还原 config.yml，不替换整个 xremap 目录。nemo-preview 保留、不卸载。全量 restore 的原有流程不变，仍会停止/禁用 xremap。

## 用户待验清单

- 部署前查看备份 manifest、nemo-keys.txt；部署后查看 changes.txt，重复部署确认无重复书签、无重复设置写入。
- 检查列表视图、名称/大小/修改日期列、目录优先、侧栏树、列表展开箭头与路径输入栏；确认未出现所谓 Miller 列视图。
- 确认原有中文目录书签 URI、标签和顺序保留，新增书签可访问，Desktop 路径与本机实际桌面目录一致；检查内置垃圾桶与网络入口。
- 新装预览后重开 Nemo，选取图片、文本等按空格测试；确认桌面图标仍在、nemo-desktop 仍运行。已有 nemo-preview 时确认部署不关闭窗口。
- 用 xprop 核实文件窗口和桌面 WM_CLASS；逐项测试快捷键，确认桌面不命中 Nemo 专用规则。注意 Cinnamon 或其他快捷键可能抢先处理 Super+方向键。
- 测试 F2 单项与多项重命名、Return 打开文件与对话框确认；在文本框验证 Cmd+Backspace 的已知 Delete 行为。
- 用可丢弃文件测试 Delete 移入垃圾桶与清空确认，确认没有误启用直接永久删除。
- 分别在 xremap active 与 inactive 时部署、回滚：配置不变不重启，inactive 不被启动，active 配置变化后仍为 active；检查失败恢复日志。
- 运行 files 回滚，确认书签与 Nemo 键恢复、xremap 配置恢复，服务未被停止/禁用，nemo-preview 仍安装，其他模块配置未受影响。
