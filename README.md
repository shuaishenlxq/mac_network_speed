# NetworkSpeed — macOS 状态栏网速监控

一个体积极小（约 108 KB）的原生 macOS 状态栏应用，实时显示网络上传/下载速度。

<div align="center">

**Swift + AppKit · 无第三方依赖 · 开机自启 · 透明背景两行显示**

</div>

---

## 功能特性

- **状态栏常驻**：常驻顶部状态栏，无 Dock 图标（`LSUIElement`），后台运行不打扰
- **两行实时网速**：上行 `↑ 上传速度`、下行 `↓ 下载速度`，透明背景自然融入菜单栏毛玻璃
- **单位自动换档**：B/s → K/s → M/s → G/s（1024 进制），如 `↑1.2M/s`
- **深浅色自适应**：模板图像由系统按菜单栏外观渲染，浅色/深色菜单栏均可读
- **开机自启**：基于 LaunchAgent，默认开启，状态栏菜单可随时开关
- **菜单操作**：点击状态栏图标弹出菜单（开机自启勾选 / 退出）
- **位置记忆**：`autosaveName` 持久化图标位置，按住 ⌘ 拖拽一次即可固定

## 界面预览

```
┌─────────────────────────────────┐
│  ↑1.2M/s    ← 上传速度          │
│  ↓45.6M/s   ← 下载速度          │
└─────────────────────────────────┘
（悬浮于菜单栏右侧，透明背景）
```

## 安装与使用

### 安装（构建产物在 `build/` 或已安装至 /Applications）

```bash
./build.sh          # 一键构建：编译 → 打包 → 签名 → 安装到 /Applications → 注册自启
```

构建完成后应用自动启动，状态栏即出现网速显示。

### 调整状态栏位置（可选）

macOS 系统强制第三方图标位于系统图标（WiFi、时钟等）左侧。若要尽量靠右：

1. 按住 **⌘（Command）键**，拖动网速图标到最右侧（紧邻 WiFi 左侧）
2. 位置会被自动记住，重启与开机自启后保持不变

> 图标越靠右越晚被系统隐藏；若状态栏空间不足被折叠，可从**控制中心**找回。

### 卸载

```bash
# 1. 关闭开机自启（或通过菜单取消勾选"开机自启"）
launchctl bootout gui/$(id -u)/local.networkspeed 2>/dev/null || true
rm -f ~/Library/LaunchAgents/local.networkspeed.plist

# 2. 删除应用
rm -rf /Applications/NetworkSpeed.app
```

## 技术要点

### 数据源：IFMIB（64 位计数器）

| 方案 | 问题 |
|---|---|
| `getifaddrs().ifa_data` | 32 位计数器，4 GB 即回绕，不可用 |
| `sysctl(NET_RT_IFLIST2)` | 结构虽为 `if_data64`，但对第三方程序存在**内核缺陷**（rdar://106029568），字节计数在 4 GiB 处截断回绕 |
| **`sysctl(IFMIB_IFDATA)`** ✅ | `ifmd_data` 为 64 位 `if_data64`，无截断、无 1 KiB 批次化，与 `netstat -ib` 完全一致 |

本应用采用 IFMIB 数据源：

- 接口总数：`net.link.generic.system.ifcount`（MIB `[CTL_NET, PF_LINK, NETLINK_GENERIC, IFMIB_SYSTEM, IFMIB_IFCOUNT]`）
- 逐接口计数：`net.link.generic.ifdata.<ifindex>.general`（MIB `[CTL_NET, PF_LINK, NETLINK_GENERIC, IFMIB_IFDATA, ifindex, IFDATA_GENERAL]`）

每秒采样一次，两次采样差值 / 时间差即得速率；统计全部活跃接口（排除 `lo0`），使用 `&+`/`&-` 防计数器回绕。

### 渲染：模板图像

- 两行文本绘制为模板 `NSImage`（`isTemplate = true`，黑色前景作 alpha 蒙版）
- 前景色由系统按菜单栏外观决定 → 天然适配浅/深色菜单栏与 Liquid Glass 材质
- 文本变化时才重建图像，数值未变化不重绘（防闪烁）

### 开机自启：LaunchAgent

- plist 写入 `~/Library/LaunchAgents/local.networkspeed.plist`（Label 与文件名一致）
- 登录时由 launchd 自动加载（`RunAtLoad = true`）
- 菜单勾选状态 = plist 文件是否存在

## 项目结构

```
network_speed/
├── Sources/
│   ├── AppMain.swift        # 入口（@main，NSApplication）
│   ├── AppDelegate.swift    # NSStatusItem、菜单、1s 定时采样
│   ├── StatusItemView.swift # 两行文本 → 模板 NSImage 渲染
│   ├── NetMonitor.swift     # IFMIB 采样 + 速率计算 + 单位格式化
│   └── AutoLaunch.swift     # LaunchAgent 读写 + launchctl 封装
├── Info.plist               # LSUIElement、bundle 配置
├── build.sh                 # 一键构建安装脚本
└── .gitignore
```

## 构建说明

- **系统要求**：macOS 13+（arm64，本机为 macOS 26 / Apple Silicon）
- **工具链**：Command Line Tools（`swiftc`、`xcrun`、`codesign`），无需 Xcode 工程
- **体积**：.app 约 108 KB（二进制约 97 KB，strip 后）
- **签名**：本地 ad-hoc 签名（`codesign -s -`），本地构建无 quarantine 拦截

## 开发备注

- Swift 6 严格并发：所有类标注 `@MainActor`，Timer 回调经 `MainActor.assumeIsolated` 转发
- `NSStatusBarButton` 无 `customView` 属性（macOS 26 SDK），故采用模板图像方案
- 若需调整字号/格式，修改 `StatusItemView.swift` 中 `fontSize` 与 `format()` 即可

## License

MIT
