# Phase 1B：触控板手势

## 关键发现
Cinnamon 6.6 **自带 Touchegg 客户端**（`Cinnamon.ToucheggClient`，设置在 `org.cinnamon.gestures`），直接订阅 `touchegg --daemon`。
因此：手势动作由 gsettings 配置（`config/cinnamon/gestures.conf`），**不需要也不应**在 `touchegg.conf` 里再定义手势（否则若运行 touchegg-client 会重复触发）。
`touchegg.conf` 已部署为"空应用段"，仅作占位。原本 `enabled=false`，部署时置 `true`。

另：Cinnamon 原生 `TOGGLE_OVERVIEW`（Scale 窗口总览）本就支持，所以"三指下滑"**不是**部分支持，无需 wmctrl/xdotool 近似。

## 手势清单与状态
| 手势 | 动作 | 状态 |
|---|---|---|
| 双指滚动 | 保持原生（libinput，不经 touchegg） | ✅ 未改动 |
| 三指上滑 | `TOGGLE_EXPO` 工作区总览 | ✅ 原生 |
| 三指下滑 | `TOGGLE_OVERVIEW` 当前所有窗口总览（Scale，近似 App Exposé） | ✅ 原生（只显示当前工作区窗口，非"当前应用"） |
| 三指左滑 / 右滑 | `WORKSPACE_NEXT` / `WORKSPACE_PREVIOUS` | ✅ 原生 |
| 四指捏合 | `TOGGLE_DESKTOP` 显示桌面 | ✅ 原生（待实测手感） |
| 四指张开 | `TOGGLE_OVERVIEW` 窗口总览 | ✅ 原生（待实测手感） |
| 三指轻点 | 已清空（原为播放/暂停，易误触） | — |
| 四指上/下 | 已清空（原为音量，易误触） | — |
| 四指左/右 | 保持原默认：移动窗口到上/下一个工作区 | 未改 |
| 二指边缘/Launchpad 张开、三指拖拽 | 未做 | ❌ 不在范围 |

工作区数量：已是 4，未改动。

## 回滚
`~/mac-interaction/scripts/restore.sh <备份目录>`（部署时输出了路径；`~/mac-interaction-backup/LATEST` 指向最近一次）。
手动：`gsettings set org.cinnamon.gestures enabled false`。

## 验证记录
- deploy→重复 deploy（幂等，无改动）→restore→再 deploy 往返均成功；touchegg 服务 active。
- 手势实际手感需用户实测（见验收清单）。
