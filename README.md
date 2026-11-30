# 小哈锂电扫描（Xiaoha Battery Scanner）

把 NinebotDash 开源项目里的「小哈锂电定时蓝牙扫描」功能独立提取出来的最小 iOS App。

- 无需连接车机蓝牙，直接被动扫描小哈锂电（`HBB...SOCxxx`）的 BLE 广播读取电量
- 扫描周期 15~60 秒可调（默认 20 秒），每轮 4 秒短窗口，低功耗、不干扰其它蓝牙/Wi-Fi
- 支持绑定指定电池（防止误读旁边车主的小哈）
- 捕获广播 Service UUID，锁屏后台可持续刷新

## 目录结构

```
XiaohaBatteryScanner/
├── XiaohaBatteryScanner.xcodeproj/    Xcode 工程（直接双击打开）
├── XiaohaBatteryScanner/              源码
│   ├── XiaohaBatteryScannerApp.swift  App 入口
│   ├── ContentView.swift              SwiftUI 界面
│   ├── XiaohaScanner.swift            CoreBluetooth 周期扫描逻辑
│   ├── XiaohaAdvertisementParser.swift 广播名解析（提取自 NinebotDash）
│   ├── XiaohaBatteryReading.swift     数据结构
│   ├── Info.plist
│   └── Assets.xcassets
├── build_ipa.sh                       一键打包脚本
├── ExportOptions.plist                签名导出配置
└── .github/workflows/build.yml        GitHub Actions 自动打包
```

## 如何得到 IPA

IPA 必须在 **macOS + Xcode** 下编译签名，Windows 无法直接产出。三条路任选其一：

### 方案 A：本机 macOS（推荐）

1. 把整个 `XiaohaBatteryScanner` 目录拷到 Mac，双击 `XiaohaBatteryScanner.xcodeproj` 用 Xcode 打开。
2. 在 Signing & Capabilities 勾选 *Automatically manage signing*，选择你的 Team（免费个人 Apple ID 也行，7 天有效）。
3. 直接 ⌘R 真机运行，或终端运行：

```bash
./build_ipa.sh            # 出已签名 IPA（先把 ExportOptions.plist 的 teamID 改成你的）
./build_ipa.sh unsigned   # 出未签名 IPA
```

### 方案 B：Windows + GitHub Actions（无需 Mac）

1. 把本项目推到 GitHub 仓库（`git push` 或网页上传）。
2. 打开仓库的 **Actions** 页 → 左侧 *Build unsigned IPA* → *Run workflow*。
3. 跑完后在本次运行页底部 **Artifacts** 下载 `XiaohaBatteryScanner-ipa.zip`，解压得到 `.ipa`。
4. 用 **爱思助手**（Windows 免费）或 **Sideloadly** 用你自己的 Apple ID 一键签名安装到 iPhone。

### 方案 C：纯无签名 .ipa

直接跑 `./build_ipa.sh unsigned` 得到未签名 IPA，再用爱思助手签名安装（爱思助手会自动重签并注入描述文件）。

## 使用说明

1. 打开 App，允许蓝牙权限。
2. 点击「开始扫描」，默认可自动匹配信号最强的小哈电池，稍等几秒即显示电量百分比。
3. 若周围有多个小哈电池，点「绑定当前设备」锁定你自己的那块。
4. 锁屏前请保持 App 至少成功捕获到一次广播（用于后台过滤扫描）。

## 许可

广播名解析逻辑提取自 [NinebotDash](https://github.com/zyfzsi/NinebotDash)（MIT License）。
