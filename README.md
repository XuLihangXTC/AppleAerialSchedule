# 航拍壁纸 · Apple Aerial Schedule

为 Mac 的每个桌面单独安排 Apple 航拍壁纸。早上换到日出，晚上换到夜景，也可以临时切换一张。

A macOS menu bar app that schedules Apple Aerial wallpapers per desktop Space using fixed times or local sunrise and sunset.

[下载最新版](https://github.com/XuLihangXTC/AppleAerialSchedule/releases/latest) · [反馈问题](https://github.com/XuLihangXTC/AppleAerialSchedule/issues/new)

## 适用系统

Apple 芯片的 Mac，macOS 27。安装包为 ZIP，内含「航拍壁纸.app」。App 使用 macOS 航拍目录，首次使用尚未缓存的片段时会从 Apple 下载，单个文件可能有数百 MB。

## 安装

1. 在 [Releases](https://github.com/XuLihangXTC/AppleAerialSchedule/releases/latest) 下载 `AppleAerialSchedule-*-macos-arm64.zip`，解压后拖到「应用程序」。升级时先从菜单栏退出旧版。
2. 打开「系统设置 → 壁纸」，关闭「在所有空间显示」（Show on all Spaces），让各桌面可以分别设置壁纸。
3. 打开「航拍壁纸」，通过菜单栏的日出图标进入「设置当前桌面」。

当前版本采用临时签名，尚未经过 Apple 公证。若 macOS 提示无法验证开发者，可在确认下载来源和 ZIP 校验值后，从「系统设置 → 隐私与安全性」查看此 App 的打开选项。

## 使用

| 想做什么 | 怎么操作 |
| --- | --- |
| 设置自动切换 | 在「切换计划」选择金门大桥、太浩湖组合，或为日出、白天、日落、晚上和深夜分别搜索选片。打开「自动切换此桌面」，点击「保存计划」。 |
| 按日出日落切换 | 切换依据选择「随日出日落」，输入当地经纬度。界面按 Mac 的时区显示当天时间，无法计算当日日出、日落时会使用固定时间表。 |
| 临时换一张壁纸 | 在「立即换壁纸」选片并应用。启用了自动切换时，临时壁纸会保留到下一阶段，也可以提前点击「恢复切换计划」。 |
| 给另一个桌面单独设置 | 切到另一个普通桌面，再打开设置。多个显示器并用时，当前桌面由鼠标所在的显示器决定。 |
| 开机登录后自动运行 | 在「通用」里打开「登录时启动」。 |

锁屏、全屏空间中会暂停写入。关闭某桌面的自动切换后，当前壁纸会保留，也可以回到系统壁纸设置重新选择。

## 反馈问题

反馈时可附上 macOS 版本、App 版本、出问题的操作，以及是否用了多个显示器或「在所有空间显示」。如果是下载或应用失败，可以一并附上设置窗口底部的提示。请勿上传个人壁纸配置、完整诊断报告或包含隐私的桌面截图。

## 从源码构建

安装 Xcode 或 Apple Command Line Tools，在仓库根目录运行：

```sh
./scripts/package.sh
```

脚本构建 Apple 芯片版 App，运行排程与壁纸配置自检，验证签名，并把 ZIP 写入 `dist/`。传入目录参数可改变输出位置。

App 依赖 macOS 未公开的桌面标识及壁纸配置格式，系统升级后可能需要适配。用户配置和首次写入前的备份位于 `~/Library/Application Support/Apple Aerial Schedule`。
