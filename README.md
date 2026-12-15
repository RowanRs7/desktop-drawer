# Desktop Drawer（敛夹）

macOS 14+ 桌面工具：单击屏幕右侧把手收起或恢复桌面文件与文件夹，向左拖动把手打开可搜索抽屉。

## 安装

Apple 芯片的 Mac 可以从 [GitHub Releases](https://github.com/RowanRs7/desktop-drawer/releases/latest) 下载 DMG。打开安装盘，将 **Desktop Drawer.app** 拖入「应用程序」，然后启动。当前安装包使用本地签名，未经 Apple 公证。

## 构建与启动

```bash
bash scripts/build-app.sh
open .build/DesktopDrawer.app
```

制作 DMG 安装包：

```bash
bash scripts/build-dmg.sh
open .build/DesktopDrawer-0.1.5.dmg
```

应用以菜单栏辅助程序方式运行，不显示 Dock 图标。首次使用时，macOS 可能请求：

- 桌面文件夹访问权限：用于读取和修改项目的公开隐藏标志；
- Finder 自动化权限：仅用于保存和恢复桌面图标坐标。

不需要“完全磁盘访问权限”或“辅助功能”权限。

## 使用与恢复

- 单击右侧把手：在“全部展开”和“全部收起”之间切换。
- 只读文件和文件夹也可收起。无法写入文件扩展属性时，恢复标记保存在应用数据目录，通过设备、文件编号和创建时间核对文件身份。
- 使用受支持的静态壁纸时，恢复会按行逐个露出 Finder 的原生图标和文件名。动态或无法读取的壁纸使用 Finder 自身的刷新效果。
- 向左拖动把手至少 24pt：打开搜索抽屉。
- 右击把手：恢复全部、设置或退出。
- 强制退出后重新启动：应用先回滚未完成事务，再显示把手。
- 如自动恢复失败，应用会阻止新的收起操作并显示重试与系统设置入口。

登录启动通过设置中的 `SMAppService` 开关管理；若系统要求批准，会打开“登录项”设置。

## 安全承诺

应用不会移动、删除、覆盖或重命名用户文件。它修改公开的 `UF_HIDDEN` 标志，并将恢复标记保存在文件扩展属性或应用数据目录中，同时持久化布局快照与事务日志。只读权限保持原样，原本隐藏的项目不会被错误取消隐藏。

完整自动检查：

```bash
bash scripts/run-checks.sh
```

人工验收步骤见 [docs/manual-test-matrix.md](docs/manual-test-matrix.md)。请只使用副本或专用测试账户。
