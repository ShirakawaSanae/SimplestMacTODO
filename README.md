# SimplestTODO

一个写给 macOS 的**超级轻量悬浮便笺 TODO**——纯原生 Swift + AppKit，零第三方依赖，可执行文件仅 ~250 KB。

> 悬浮在所有窗口之前的小浮窗，永远无法关掉它，除非在程序坞执行 `⌘Q`——为了提醒自己完成 TODO，也为了随时记下灵感。  
> 它就是一张带有很多条横线的便笺，没有任何其他花里胡哨的东西。完成某个 TODO？直接删掉就行，不需要复选框，也不需要任何特殊标记，越简洁越好。

---

## 下载与安装

前往右侧 [Releases](https://github.com/ShirakawaSanae/SimplestMacTODO/releases) 页面下载最新版本的 **`SimplestTODO.dmg`**：

1. 双击打开 `SimplestTODO.dmg`
2. 直接运行 `SimplestTODO.app`，或将其拖入 `Applications` 文件夹安装

> **首次打开提示**：由于是本地自签名应用，首次双击时如果 macOS 提示“无法验证开发者”，在 `SimplestTODO.app` 上 **右键 → 打开** 即可正常运行。

---

## 核心特性与实现细节

- **永久置顶，无法误关**
  - 窗口始终置顶于所有普通窗口之前（`NSWindow.Level.floating`），支持跟随所有桌面空间（Spaces）以及显示在全屏应用上方。
  - 隐藏红黄绿三键，屏蔽 `⌘W`（关闭）、`⌘M`（最小化）、`⌘H`（隐藏）以及“隐藏其他”，只能通过程序坞或切换应用后执行 `⌘Q` 退出。
- **极简横线便笺**
  - 顶部仅保留一条低存在感的拖拽条（可自由移动和缩放窗口，并自动记住窗口位置与尺寸）。
  - 主体采用固定行高绘制横线，中英文混排、自动换行及空白区域均与横线严丝合缝，没有任何复选框、标签、侧边栏或多余控件。
- **颜色与透明度自由调节**
  - 点击右上角半透明调色盘图标，可一键切换 6 款内置便笺配色（暖黄、米白、薄荷、晴空、樱粉、暮灰），或打开系统取色器任选自定义颜色。
  - 支持在 `25%–100%` 之间实时拖动调节背景透明度，同时自动根据背景明暗切换文字与横线对比度，保证浅色/深色背景都清晰可读。
- **系统默认字体，仅保留加粗与斜体**
  - 锁定系统默认字体，不做多余的字号/字体面板。
  - 支持 `⌘B`（加粗）与 `⌘I`（斜体，中英文均可清晰倾斜并支持叠加），完整支持撤销/重做（`⌘Z` / `⇧⌘Z`）。
  - 从外部粘贴富文本时自动清洗外来字体、字号、颜色与图片附件，只保留文字及加粗/斜体样式，绝不破坏便笺排版。
- **自动本地保存**
  - 内容与样式以轻量 JSON 原子保存至 `~/Library/Application Support/SimplestTODO/note.json`，退出重启后原样恢复。

---

## 快捷键

| 快捷键 | 功能 |
| --- | --- |
| `⌘B` | 加粗 / 取消加粗 |
| `⌘I` | 斜体 / 取消斜体 |
| `⌘Z` / `⇧⌘Z` | 撤销 / 重做 |
| `⌘Q` | 退出应用（唯一关闭方式） |

---

## 从源码构建

需要 macOS 13.0+ 与 Xcode Command Line Tools（`swiftc`、`codesign`、`hdiutil`）：

```bash
./scripts/build_dmg.sh
```

构建完成后会在项目根目录生成可直接打开的 `SimplestTODO.dmg`。

---

## 项目结构

```text
SimplestMacTODO/
├── Sources/
│   ├── main.swift                # 应用入口
│   ├── AppDelegate.swift         # 极简菜单栏与防隐藏/防关闭生命周期
│   ├── FloatingNoteWindow.swift  # 不可关闭置顶悬浮窗与拖拽顶栏
│   ├── LinedTextView.swift       # 横线绘制、⌘B/⌘I 样式切换与粘贴清洗
│   ├── AppearancePopover.swift   # 颜色与透明度调节浮层
│   └── NoteStorage.swift         # 配色主题、自适应对比度及 JSON 持久化
├── Resources/
│   └── Info.plist                # App Bundle 元信息
└── scripts/
    ├── generate_icon.swift       # CoreGraphics 生成多分辨率 AppIcon.icns
    └── build_dmg.sh              # 一键编译、签名并打包 DMG
```

## License

[MIT](./LICENSE)
