# 航拍壁纸 · Apple Aerial Schedule

为 macOS 的各个桌面分别设置 Apple 航拍壁纸，按固定时间或当地日出、日落自动切换。适用于 Apple 芯片的 Mac，系统要求 macOS 27。

## 安装和使用

1. 从 GitHub Releases 下载 macOS ZIP，解压后把「航拍壁纸」拖到「应用程序」。升级前先从菜单栏退出旧版。
2. 在「系统设置 → 壁纸」关闭「在所有空间显示」（Show on all Spaces）。
3. 打开 App，在菜单栏点击日出图标，进入「设置当前桌面」。
4. 在「切换计划」选一个壁纸组合，或搜索并为五个阶段分别选片。打开「自动切换此桌面」，再点「保存计划」。

「立即换壁纸」会应用到当前桌面。启用自动切换时，手动选择会保留到下一个阶段，也可提前点「恢复切换计划」。「通用」里可以开启登录时启动。太阳模式用填写的经纬度和 Mac 的时区计算时间；缺少适用的日出日落结果时采用固定时间表。

多显示器时，当前桌面由鼠标所在显示器决定。锁屏和全屏空间中会暂停自动写入。首次选择尚未缓存的航拍时，App 会从 Apple 下载视频，文件可能有数百 MB。

安装包采用临时签名。若从浏览器下载后被 macOS 拦截，可在确认下载来源后前往「系统设置 → 隐私与安全性」选择「仍要打开」。

## 构建

安装 Xcode 或 Apple Command Line Tools，在仓库根目录运行：

```sh
./scripts/package.sh
```

脚本编译 Apple 芯片版 App，运行排程和壁纸配置自检，验证签名，再把 ZIP 写到 `dist/`。也可传入自定义输出目录。

`Sources/SettingsView.swift` 包含设置窗口，`Sources/App.swift` 负责应用生命周期和配置保存，`Sources/Core.swift` 负责排程、桌面识别和壁纸写入。

App 依赖 macOS 未公开的桌面标识和壁纸配置格式，系统升级后可能需要适配。用户配置及首次改写壁纸前的备份位于 `~/Library/Application Support/Apple Aerial Schedule`。项目包仅含 App，运行时由 macOS 和 Apple 提供航拍资源。
