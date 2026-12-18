# Desktop Drawer（敛夹）

macOS 14+ 桌面工具：单击屏幕右侧把手收起或恢复桌面文件与文件夹，向左拖动把手打开可搜索抽屉。

## 安装

Apple 芯片的 Mac 可以从 [GitHub Releases](https://github.com/RowanRs7/desktop-drawer/releases/latest) 下载 DMG。打开安装盘，将 **Desktop Drawer.app** 拖入「应用程序」，然后启动。当前安装包使用本地签名，未经 Apple 公证。

Homebrew 安装入口为自维护 tap：

    brew install --cask RowanRs7/tap/desktop-drawer

npm 包的本地构建和安装：

    bash scripts/build-npm.sh
    npm install -g .build/npm/desktop-drawer-mac-0.2.1.tgz
    desktop-drawer install
    desktop-drawer open

npm 注册表发布需要维护者登录 npm。

## 构建与启动

```bash
bash scripts/build-app.sh
open .build/DesktopDrawer.app
```

制作 DMG 安装包：

```bash
bash scripts/build-dmg.sh
open .build/DesktopDrawer-0.2.1.dmg
```

应用以菜单栏辅助程序方式运行，不显示 Dock 图标。首次使用时，macOS 可能请求：

- 桌面文件夹访问权限：用于列出桌面项目；
- Finder 自动化权限：用于读取图标坐标；升级时恢复旧版本曾隐藏的项目。

不需要“完全磁盘访问权限”或“辅助功能”权限。

## 使用与恢复

- 单击右侧把手：在“全部展开”和“全部收起”之间切换。
- 支持桌面上的普通文件与文件夹，按文件元数据管理。MP4/MOV/MKV、MP3/WAV、JPG/PNG/HEIC、PDF/Office、ZIP/7z/RAR、代码和无扩展名文件均可纳入，也包括 macOS 文档包。
- 抽屉显示当前桌面项目，新文件会实时加入列表。收起期间新增的图标会在刷新后一起遮住。
- 只读文件和文件夹也可收起，权限保持原样。
- 0.2.0 使用静态壁纸遮罩，只改变桌面显示。访达的“桌面”目录始终可以浏览文件。需要使用可读取的静态图片壁纸。
- 恢复时按行逐项露出 Finder 原生图标和文件名，首项到末项的动画跨度最多约 1.5 秒。
- 退出应用会释放遮罩并显示图标；重新打开后会恢复保存的收起状态。
- 向左拖动把手至少 24pt：打开搜索抽屉。
- 右击把手：恢复全部、设置或退出。
- 强制退出后重新启动：应用先回滚未完成事务，再显示把手。
- 如自动恢复失败，应用会阻止新的收起操作并显示重试与系统设置入口。

## 自启动与桌面启动图标

先将应用安装到「应用程序」，再设置启动入口，避免指向构建目录中的临时版本。

- **登录时自动启动**：右击屏幕右侧把手 →「Settings…」→ 勾选「登录时启动 Desktop Drawer」。该开关通过 `SMAppService` 管理；若系统要求批准，会打开“登录项”设置。
- 也可以在 macOS「系统设置 → 通用 → 登录项与扩展 → 登录时打开」中添加「应用程序」里的 **Desktop Drawer.app**。自动启动发生在登录账户后。
- **桌面启动图标**：在访达「应用程序」中选择 **Desktop Drawer.app**，使用「文件 → 制作替身」，将替身移到桌面，可命名为“敛夹”。手动退出应用后，双击替身即可重新启动。

登录项和桌面替身是每台 Mac 的本机设置，需要在使用的电脑上分别配置。关闭自启动可在上述系统登录项列表中移除应用。

## 安全承诺

0.2.0 的日常收起和恢复只修改应用自己的显示状态。用户文件的隐藏属性、权限、内容和位置均保持原样。升级时会通过旧版的恢复记录将旧版隐藏的项目恢复可见；项目原有的隐藏文件保持原样。

完整自动检查：

```bash
bash scripts/run-checks.sh
```

人工验收步骤见 [docs/manual-test-matrix.md](docs/manual-test-matrix.md)。请只使用副本或专用测试账户。
