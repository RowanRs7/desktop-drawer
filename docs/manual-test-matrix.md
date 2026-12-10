# Desktop Drawer Manual Acceptance Matrix

安全前提：仅在专用 macOS 测试账户或已备份桌面上使用文件副本。每轮前后记录路径、名称、内容 SHA-256 与原始隐藏状态。

| 完成 | 场景 | 预期结果 | 观察结果 | 结论 | 日志路径 |
|---|---|---|---|---|---|
| [ ] | 单显示器收起/恢复并比较坐标 | 全部目标隐藏后恢复，坐标一致 | 待执行 | 待定 | `artifacts/manual/single-display.log` |
| [ ] | 双显示器、负坐标、混合缩放 | 每项回到对应显示器与相对位置 | 待执行 | 待定 | `artifacts/manual/two-displays.log` |
| [ ] | 断开并重连副屏 | 缺失屏幕时映射主屏，重连后无越界 | 待执行 | 待定 | `artifacts/manual/display-hotplug.log` |
| [ ] | 三个 Spaces 与一个全屏应用 | 每个空间可见把手且可点击 | 待执行 | 待定 | `artifacts/manual/spaces-fullscreen.log` |
| [ ] | 收起时新建桌面项目 | 新项目保持可见并标为下次纳入 | 待执行 | 待定 | `artifacts/manual/new-item.log` |
| [ ] | 收起时重命名和删除 | 恢复继续完成，无错误修改其他项目 | 待执行 | 待定 | `artifacts/manual/rename-delete.log` |
| [ ] | 撤销桌面或 Finder 权限 | 显示可操作提示，不请求额外权限 | 待执行 | 待定 | `artifacts/manual/permission-revocation.log` |
| [ ] | 首个项目隐藏后强制退出 | 重启后保守回滚并恢复可见 | 待执行 | 待定 | `artifacts/manual/forced-quit.log` |
| [ ] | 主状态损坏、备份有效 | 从备份恢复并清理事务 | 待执行 | 待定 | `artifacts/manual/backup-recovery.log` |
| [ ] | iCloud Desktop 开启与关闭 | 两种环境均不移动/删除/改名 | 待执行 | 待定 | `artifacts/manual/icloud-desktop.log` |
| [ ] | 500 个混合文件与文件夹 | 操作完成、UI 可响应、全部可恢复 | 待执行 | 待定 | `artifacts/manual/500-items.log` |
| [ ] | 快速重复点击与重复拖动 | 忙碌状态拒绝重入，每手势仅一个动作 | 待执行 | 待定 | `artifacts/manual/rapid-input.log` |

## 自动化记录

0.1.3 在配静态壁纸的双屏 Mac 上完成一次真实桌面恢复验收。主屏的 21 项分别在 21 个不同帧出现，首尾间隔 1.483 秒。对比恢复前的原生图标、文件名和收起后的壁纸，575 个采样帧中未检出重复图标或文件名，已出现的项目没有再次消失。恢复后逐项核对，21 项的 Finder 坐标和文件标志均与恢复前一致。

2026-12-10，0.1.1 在本机双显示器上验收：

- 从 DMG 安装到 Applications，核对签名及安装后二进制内容。
- 用独立状态目录及一次性文件、文件夹验证收起、读取持久化状态和恢复。Finder 的 `desktop position` 分别从预设的 (384, 296)、(584, 396) 读回，文件内容及隐藏标志恢复。
- 安装版在临时桌面中接收实际鼠标事件。主屏单击后验证隐藏标志和快照内坐标，结束并重新启动进程，从副屏单击后核对原坐标和内容。主屏左拖可打开抽屉。
- 本轮未实际拔插显示器或切换 iCloud 配置。

- 45 项 Swift Testing 测试：通过（2026-12-03）。
- Release app 构建、临时签名与签名校验：通过（2026-12-03）。
- 打包版启动、无 Dock 图标、全屏空间把手显示：冒烟通过（2026-12-03）。
