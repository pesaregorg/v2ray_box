[English](guide.md) | [فارسی](guide.fa.md) | [Русский](guide.ru.md) | 中文

# v2ray_box 开发指南

本指南适用于 `v2ray_box` 2.0。简要介绍请见 [README](../README.md)，版本变更请见[更新日志](../CHANGELOG.md)。

Android 手机上的示例应用：

| | | | |
|---|---|---|---|
| ![Connected with Xray in VPN mode](images/android-connect.png) | ![Servers of a subscription with usage and delays](images/android-servers.png) | ![Routing, per-app proxy and options against blocking](images/android-settings.png) | ![Log, configuration, core versions and what the device supports](images/android-tools.png) |

## 目录

1. [基本概念](#concepts)
2. [各平台状态](#platform-status)
3. [安装](#installation)
4. [Android 配置](#android-setup)
5. [iOS 配置](#ios-setup)
6. [桌面端配置：macOS、Windows、Linux](#desktop-setup)
7. [初始化](#initialisation)
8. [服务器配置（Profile）](#profiles)
9. [协议与传输方式支持](#protocol-support)
10. [建立连接](#connecting)
11. [状态、流量、警报与日志](#observation)
12. [错误](#errors)
13. [延迟测试](#delay-tests)
14. [订阅](#subscriptions)
15. [配置选项](#configuration-options)
16. [分应用代理](#per-app-proxy)
17. [Geo 数据](#geo-data)
18. [服务器组](#server-groups)
19. [各平台的行为](#platform-behaviour)
20. [安全](#security)
21. [故障排查](#troubleshooting)
22. [从 1.x 迁移](#migration)

<a id="concepts"></a>
## 1. 基本概念

### 两个核心

本插件使用以下两个程序之一来运行连接，这类程序称为核心：

- [Xray-core](https://github.com/XTLS/Xray-core)，版本 v26.12.22
- [sing-box](https://github.com/SagerNet/sing-box)，版本 v1.14.11

应用可以只内置一个核心，也可以两个都内置。每次连接都可以单独选择核心。

| 选择 | 适用情况 |
|---|---|
| Xray | 服务器使用 XHTTP、mKCP、VLESS 加密或 MASQUE；需要证书固定（certificate pinning）；希望把连接分散到多台服务器 |
| sing-box | 服务器使用 TUIC、Hysteria 1、AnyTLS、Snell、SSH、Naive 或 ShadowTLS；链接要求跳过证书验证；用户需要在运行中的服务器组内手动选择服务器 |

其他服务器大多在两个核心上都能运行。对于某一台具体的服务器，可以用 `ProxyProfile.supports` 判断，详见[第 9 节](#protocol-support)。

### 两种模式

- **VPN 模式**（`VpnMode.vpn`，默认）让整台设备的流量都经过隧道。
- **代理模式**（`VpnMode.proxy`）只开放本地 SOCKS 和 HTTP 端口，由各应用通过自己的代理设置来使用。在桌面端，本插件还可以设置操作系统的代理。

两种模式下，本地端口都会开放。

### 插件的结构

分享链接、订阅和核心配置都在 Dart 层处理，所有平台共用一套实现。平台代码只负责运行核心、管理隧道，并上报状态、流量和日志。

| 平台 | Xray | sing-box | 隧道 |
|---|---|---|---|
| Android | 应用进程内的库 | 子进程 | `VpnService` |
| iOS | 数据包隧道扩展 | 另一个数据包隧道扩展 | Network Extension |
| macOS、Windows、Linux | 官方可执行文件，作为子进程运行 | 官方可执行文件，作为子进程运行 | 由核心创建，此时核心需要管理员权限 |

在 Android 上，子进程无法接收隧道设备。因此，在 VPN 模式下使用 sing-box 时，会由一个小型 Xray 实例读取隧道，再通过本地端口把流量转交给 sing-box。这就是在 Android 上以 VPN 模式使用 sing-box 时也需要 Xray 库的原因。

<a id="platform-status"></a>
## 2. 各平台状态

2.0 版是一次重写，并非每个部分都在真实硬件上运行过。发布应用之前，请自行测试应用会用到的各种组合。

“状态”一列的含义：

- **模拟器**：在 Android 模拟器上完整跑通了端到端流程，流量确实到达了服务器。
- **Mac**：同上，在一台 Mac 上。
- **容器**：同上，在 Linux 容器中。
- **部分**：某些部分运行过，但从未跑通完整链路。
- **未运行**：代码已经写好，但这一组合从未运行过。

| 平台 | 模式 | 核心 | 状态 | 详情 |
|---|---|---|---|---|
| Android | VPN | Xray | 模拟器 | 一台模拟器：API 37，arm64，18 项端到端检查。一部手机：Android 16，arm64，用示例应用的调试版和发布版手动连接。未运行：更旧的 Android 版本、x86_64、隧道内的 IPv6 |
| Android | VPN | sing-box | 模拟器 | 同上 |
| Android | 代理 | 两者 | 模拟器 | 仅有模拟器上的检查；未在手机上运行 |
| iOS | VPN | Xray | 未运行 | 核心代码在模拟器上运行过，但不是在扩展中运行。示例应用可以连同两个扩展一起构建，但没有任何扩展实际运行过 |
| iOS | VPN | sing-box | 未运行 | 同上 |
| iOS | 代理 | 两者 | 未运行 | 代理模式使用同一个扩展。只有核心代码在模拟器上运行过 |
| iOS | 应用内的延迟测试和配置校验 | sing-box | 部分 | 在模拟器上运行过，未在设备上运行 |
| macOS | 代理 | 两者 | Mac | arm64。内置官方可执行文件的 release 构建也运行过。系统代理被设置并恢复过。未运行：Intel Mac、Developer ID 签名、公证 |
| macOS | VPN | 两者 | 未运行 | 隧道需要管理员密码，而所有测试都没有提供过密码 |
| Windows | 代理、VPN | 两者 | 未运行 | 只有单元测试，系统是模拟的 |
| Linux | 代理 | 两者 | 容器 | arm64。GNOME 和 KDE 6 的代理设置被设置并恢复过。未运行：x86_64、真实的桌面会话 |
| Linux | VPN | 两者 | 容器 | arm64。以 root 身份、通过文件 capabilities 以及通过 `sudo` 运行过。未运行：x86_64、`pkexec` 的授权提示、真实的 systemd-resolved、真实的桌面会话 |

隧道内的 IPv6 在任何平台上都没有测试过。

生成的配置另外做过检查。对于[第 9 节](#protocol-support)中的每个协议（表中另有说明的除外），都在 macOS 上以代理模式用真实核心启动了客户端配置，并让流量经过一台本地测试服务器；该服务器运行的是真实的 Xray 或 sing-box（或 macOS 自带的 SSH 服务器）。

<a id="installation"></a>
## 3. 安装

环境要求：Flutter 3.38.0 或更高版本，Dart 3.10.4 或更高版本。

```bash
flutter pub add v2ray_box
```

插件本身不包含核心，需要用插件自带的工具添加。请在应用的根目录下运行该工具，应用支持的每个平台各运行一次：

```bash
dart run v2ray_box:setup android # or ios, macos, windows, linux
```

| 平台 | 工具所做的工作 |
|---|---|
| `android`、`ios` | 从源代码构建核心 |
| `macos`、`windows`、`linux` | 下载核心的官方发布版本，并修改项目，使应用包含这些核心 |

在所有平台上，都可以用 `--core xray` 或 `--core sing-box` 只选择一个核心；不加该选项则两个都有。`dart run v2ray_box:setup --help` 会列出全部选项。

每次升级插件后，请重新运行该工具。核心文件很大，不应提交到 Git，因此每台构建应用的计算机（包括构建服务器）都要运行一次该工具。

对于 Android 和 iOS，该工具会运行 Bash 脚本。这些脚本只在 macOS 上运行过。`--` 之后的选项会传递给这些脚本。如果不加 `--core`，两个脚本都会收到这些选项；因此，只有其中一个脚本认识的选项必须与 `--core` 一起使用：

```bash
dart run v2ray_box:setup android -- --android-abis arm64-v8a
dart run v2ray_box:setup android --core xray -- --libxray-ref v26.12.22
```

<a id="android-setup"></a>
## 4. Android 配置

最低 Android 版本：7.0（API 24）。

1. **构建核心**。需要 Git、Go、Python 3、`unzip`、JDK，以及带有 NDK 的 Android SDK。Go 会自行下载所需的确切工具链版本。

   ```bash
   dart run v2ray_box:setup android
   ```

   | 核心 | 输出 |
   |---|---|
   | Xray | `android/app/libs/libxray.aar` |
   | sing-box | `android/app/src/main/jniLibs/<abi>/libsingbox.so` |

   构建脚本的选项（写在 `--` 之后）：

   | 选项 | 核心 | 含义 | 默认值 |
   |---|---|---|---|
   | `--android-abis <csv>` | 两者 | 要构建的处理器架构 | `arm64-v8a,x86_64` |
   | `--android-api <level>` | 两者 | 最低 API 级别 | `24` |
   | `--libxray-ref <ref>` | Xray | libXray 的标签、分支或提交 | `v26.12.22` |
   | `--singbox-ref <ref>` | sing-box | sing-box 的标签、分支或提交 | `v1.14.11` |
   | `--tags <csv>` | sing-box | sing-box 的构建标签 | sing-box 官方 Android 发布版所用的标签 |

   应用可以只内置一个核心。只有 Xray 时，两种模式都可用。只有 sing-box 时，仅代理模式可用，因为 sing-box 在 VPN 模式下还需要 `libxray.aar`。

2. **修改 `android/app/build.gradle.kts`。**

   ```kotlin
   android {
       defaultConfig {
           minSdk = 24 // or higher
       }
       // sing-box is an executable: Android must extract it to run it.
       packaging {
           jniLibs {
               useLegacyPackaging = true
           }
       }
   }

   // Xray-core
   dependencies {
       implementation(fileTree("libs") { include("*.aar") })
   }
   ```

3. **不要修改清单文件**。插件会自行声明所需的服务和权限。不要把它们复制到你的应用中，也不要添加 `usesCleartextTraffic`。

4. **只为有核心的处理器架构构建。**

   ```bash
   flutter build appbundle --target-platform android-arm64,android-x64
   ```

不要把构建出的核心文件提交到 Git。它们很大，而且可以重新构建。

### Android 上的核心大小

使用默认选项为 arm64 构建时，`libsingbox.so` 约为 71 MB，Xray 库约为 32 MB；压缩后分别约为 24 MB 和 13 MB。如果应用不需要 sing-box，就不要内置它。

### Google Play

- **VPN 声明**：Google Play 要求所有使用 `VpnService` 的应用在 Play Console 中填写声明表单，并在商店详情中说明 `VpnService` 的用途。设备与 VPN 服务器之间的流量必须加密。参见 [Google 的要求](https://support.google.com/googleplay/android-developer/answer/12564964)。
- **前台服务声明**：Google Play 要求声明应用使用的前台服务类型。本插件在 VPN 模式下使用 `systemExempted`，在代理模式下使用 `specialUse`。参见 [Google 的说明](https://support.google.com/googleplay/android-developer/answer/13392821)。从不使用代理模式的应用，可以在自己的清单文件中移除后者对应的权限：

  ```xml
  <manifest xmlns:android="http://schemas.android.com/apk/res/android"
      xmlns:tools="http://schemas.android.com/tools">
      <uses-permission
          android:name="android.permission.FOREGROUND_SERVICE_SPECIAL_USE"
          tools:node="remove" />
  </manifest>
  ```

- **`QUERY_ALL_PACKAGES`**：本插件不声明此权限。没有它，`getInstalledApps` 也能列出所有带启动器图标的应用。如果你的应用需要获取全部软件包，请在自己的清单文件中声明该权限，并在 Play Console 中说明理由。

<a id="ios-setup"></a>
## 5. iOS 配置

最低 iOS 版本：15.0。插件支持 CocoaPods 和 Swift Package Manager。

在 iOS 上，VPN 运行在一个独立的程序中，即数据包隧道扩展。两个核心不能链接到同一个扩展中：这样的组合一运行就会崩溃。**因此，包含两个核心的应用需要两个扩展 target**。只有一个核心的应用需要一个。

隧道无法在 iOS 模拟器中运行。你需要一台实体设备和一个付费的 Apple 开发者账号。免费的 Apple ID 无法为 Network Extension 能力签名。

1. **构建核心**。需要 Xcode，以及 Go 1.21 或更高版本。

   ```bash
   dart run v2ray_box:setup ios
   ```

   如果只需要一个核心，请加上 `--core xray` 或 `--core sing-box`。输出为 `ios/Frameworks/LibXray.xcframework`（约占磁盘 116 MB）和 `ios/Frameworks/Libbox.xcframework`（约占磁盘 382 MB）。两者都不要提交到 Git。脚本选项 `--libxray-ref`（Xray）和 `--singbox-ref`（sing-box）用于选择其他版本。环境变量 `CORE_GOPROXY` 用于选择其他 Go 模块代理。

2. **检查扩展源码**。上面的命令已经把扩展源码复制到 `ios/XrayTunnel/` 和 `ios/SingboxTunnel/`。应用与扩展必须匹配，因此每次升级插件后都要重新复制源码。该工具每次运行时都会这样做。如果只复制源码而不构建核心：

   ```bash
   dart run v2ray_box:setup ios --sources-only
   ```

   请使用与第 1 步相同的 `--core` 选项。已有的 `Info.plist` 或 entitlements 文件不会被覆盖。

3. **在 Xcode 中创建扩展 target**。每个核心各做一次。选择 File > New > Target > Network Extension，然后选择提供程序类型 Packet Tunnel 和语言 Swift。将 target 命名为 `XrayTunnel` 或 `SingboxTunnel`。删除自动生成的 Swift 文件，并把复制过来的文件夹中的文件添加到该 target。切勿把 `XrayTunnel.swift` 和 `SingboxTunnel.swift` 添加到同一个 target。

   在该 target 上设置以下构建设置（以 Xray 为例）：

   | 设置 | 值 |
   |---|---|
   | iOS Deployment Target | `15.0` |
   | `INFOPLIST_FILE` | `XrayTunnel/Info.plist` |
   | `GENERATE_INFOPLIST_FILE` | `NO` |
   | `CODE_SIGN_ENTITLEMENTS` | `XrayTunnel/PacketTunnel.entitlements` |
   | `V2RAY_BOX_ENGINE` | `xray` 或 `singbox` |
   | `DEAD_CODE_STRIPPING` | `YES`（否则 Libbox 无法链接） |

   确保 `Info.plist` 没有出现在构建阶段 Copy Bundle Resources 中。

   创建文件 `ios/Flutter/Tunnel.xcconfig`，内容只有下面这一行，并将其选为扩展 target 的基础配置：

   ```text
   #include "Generated.xcconfig"
   ```

   它让扩展使用与应用相同的版本号。这里不要使用 `Debug.xcconfig` 或 `Release.xcconfig`：在使用 CocoaPods 时，它们会把应用的 pod 链接到扩展中。

4. **链接 framework**。把 framework 添加到对应的扩展 target，并选择 **Do Not Embed** 选项。然后设置该 target 的 Other Linker Flags：

   | Target | Framework | Other Linker Flags |
   |---|---|---|
   | `XrayTunnel` | `LibXray.xcframework` | `-lresolv` |
   | `SingboxTunnel` | `Libbox.xcframework` | `-lresolv -lc++ -framework CoreText -framework UIKit` |

5. **设置 App Group**。应用与其扩展通过 App Group 共享数据。
   - 在项目级别添加构建设置 `V2RAY_BOX_APP_GROUP`，其值类似于 `group.com.example.app`。
   - 为 Runner 和每个扩展添加 App Groups 能力（选中该组）和 Network Extensions 能力（选中 Packet Tunnel）。
   - Runner 的 entitlements 需要包含与复制来的 `PacketTunnel.entitlements` 相同的两个键。

6. **把组名告诉应用**。在 `ios/Runner/Info.plist` 中添加：

   ```xml
   <key>V2rayBoxAppGroup</key>
   <string>$(V2RAY_BOX_APP_GROUP)</string>
   ```

   也可以改为向 `initialize` 传入 `IosOptions(appGroup: ...)`。插件会自动找到扩展，也可以用 `IosOptions` 指定它们的 bundle identifier。

7. **检查 Runner 的构建阶段**。“Embed Foundation Extensions”必须位于“Thin Binary”之前，否则 Xcode 会报告依赖循环。

<a id="ios-aux-core"></a>
### 可选：在应用内进行延迟测试和配置校验

不做这一步时，iOS 上的 `ping` 只测量建立 TCP 连接所需的时间，而 `checkConfigJson` 会抛出代码为 `unsupported` 的错误。这一步会使应用增大约 80 MB。

1. 运行 `dart run v2ray_box:setup ios --sources-only --aux`，并使用与之前相同的 `--core` 选项。它会创建 `ios/Runner/V2rayBoxAux/`。把该文件夹中的文件添加到 Runner target。即使应用只使用 Xray，这一步也需要 `Libbox.xcframework`。
2. 以 **Do Not Embed** 方式把 `Libbox.xcframework` 链接到 Runner，并为 Runner 设置与 `SingboxTunnel` target 相同的链接器标志。
3. 在 `AppDelegate` 中注册核心，且必须在插件注册之前：

   ```swift
   import Flutter
   import UIKit
   import v2ray_box

   @main
   @objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
     override func application(
       _ application: UIApplication,
       didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
     ) -> Bool {
       V2rayBoxPlugin.auxCore = LibboxAuxCore()
       return super.application(application, didFinishLaunchingWithOptions: launchOptions)
     }

     func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
       GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
     }
   }
   ```

只有 sing-box 能在应用内运行。在 iOS 上，必须使用 Xray 的服务器仍然只能进行 TCP 测试。

### App Store

[App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) 第 5.4 节包含针对 VPN 应用的规定，其中包括：开发者账号必须属于某个组织；应用必须在用户能够使用服务之前，在界面上说明会收集哪些用户数据；对于要求许可证的地区，必须在审核备注中注明许可证。

<a id="desktop-setup"></a>
## 6. 桌面端配置：macOS、Windows、Linux

三个桌面平台共用一套 Dart 实现，它以子进程方式运行官方的 `xray` 和 `sing-box` 可执行文件，不涉及任何 C++ 或 Swift 插件代码。目前已实际运行过的内容见[第 2 节](#platform-status)。

<a id="desktop-cores"></a>
### 添加核心

在执行 `flutter build` 或 `flutter run` 之前，为应用支持的每个桌面平台运行该工具：

```bash
dart run v2ray_box:setup macos # or windows, linux
```

| 选项 | 含义 | 默认值 |
|---|---|---|
| `--core xray` 或 `--core sing-box` | 只添加一个核心 | 两者 |
| `--arch x64`、`--arch arm64` 或 `--arch universal` | 处理器架构。`universal` 仅适用于 macOS | macOS：`universal`；Windows 和 Linux：当前计算机的架构 |
| `--force` | 重新下载 | 关闭 |

该工具做两件事：

1. 下载官方发布版本，校验其 SHA-256 值，并把文件放入 `<platform>/cores`。Git 会忽略该文件夹。
2. 对应用的项目做一次性修改，使每次构建都会把核心复制到应用中。请提交这一修改。

| 平台 | 被修改的文件 | 核心在构建后应用中的位置 |
|---|---|---|
| macOS | `macos/Runner.xcodeproj/project.pbxproj` | `Contents/Helpers` |
| Windows | `windows/CMakeLists.txt` | 可执行文件旁的 `cores` 文件夹 |
| Linux | `linux/CMakeLists.txt` | 可执行文件旁的 `cores` 文件夹 |

如果缺少 `<platform>/cores`，应用仍能构建，但会给出警告。此时连接会失败，错误代码为 `core_missing`。

### 选项

`DesktopOptions` 有三个字段：

| 字段 | 含义 | 默认值 |
|---|---|---|
| `coreDirectory` | 优先查找 `xray` 和 `sing-box` 可执行文件的文件夹。其中没有的核心会从应用中获取 | 无 |
| `dataDirectory` | 存放设置、Geo 数据和核心缓存的文件夹 | 当前用户的某个文件夹，见[第 20 节](#security) |
| `elevationPrompt` | macOS：VPN 模式下密码提示框的文字 | 一句包含应用名称的英文 |

```dart
await box.initialize(
  desktop: const DesktopOptions(
    elevationPrompt: 'Example VPN needs your password to start the tunnel.',
  ),
);
```

<a id="macos-setup"></a>
### macOS

- **大小**：默认构建同时支持 Apple 芯片和 Intel 的通用应用，此时核心约为 67 MB（Xray）和 151 MB（sing-box）。`--arch arm64` 可使大小减半，但这样的核心无法在 Intel Mac 上运行。
- **签名**：有一个构建阶段会用应用的签名身份为核心签名，并启用 hardened runtime，无需你做任何操作。Developer ID 签名和公证尚未测试。
- **App Sandbox**：新建的 Flutter 项目默认启用 App Sandbox。在沙盒中，只有不设置系统代理的代理模式可用，VPN 模式会失败并返回 `unsupported`。如需使用 VPN 模式和系统代理，请在 `macos/Runner/DebugProfile.entitlements` 和 `macos/Runner/Release.entitlements` 中把 `com.apple.security.app-sandbox` 设为 `false`。这样的应用无法在 Mac App Store 上架。
- **保留沙盒**：在这两个文件中添加 `com.apple.security.network.client` 和 `com.apple.security.network.server`，值均为 `true`。在应用中选择 `VpnMode.proxy`，并把 `ConfigOptions.systemProxy` 设为 `false`。
- **无需网络扩展**：在 macOS 上，应用不需要 Network Extensions entitlement，也不需要数据包隧道 target。

<a id="windows-setup"></a>
### Windows

- 该工具还会添加 VPN 模式所需的 `wintun.dll`，以及 sing-box 的 `libcronet.dll`。它们与核心放在一起。
- VPN 模式会弹出“用户账户控制”提示。
- 目前还没有任何内容在 Windows 上运行过。发布应用之前，请自行测试代理模式、系统代理和 VPN 模式。

<a id="linux-setup"></a>
### Linux

- **运行该工具**需要 `unzip`。
- **C 库**：官方 sing-box 依赖 glibc，无法在 Alpine Linux 上运行。
- **VPN 模式**通过 `pkexec` 启动核心，它会要求输入密码。它包含在 `polkit` 软件包中，在某些系统上则是 `policykit-1`。
- **免提示的 VPN 模式**：授予核心创建隧道的权限，例如在软件包的安装脚本中执行：

  ```bash
  sudo setcap cap_net_admin,cap_net_raw+ep <app folder>/cores/xray
  sudo setcap cap_net_admin,cap_net_raw+ep <app folder>/cores/sing-box
  ```

  此后，这台计算机上的任何用户都能以该权限启动这些核心。插件通过 `getcap` 程序读取该权限，并在 `PATH`、`/usr/sbin` 和 `/sbin` 中查找此程序。如果没有找到，则使用 `pkexec`。使用 Xray 时，系统仍可能请求授权以更改 DNS 设置。
- **VPN 模式下的 Xray 需要 systemd-resolved** 及其程序 `resolvectl`。某些系统（例如 Debian）默认不安装它。缺少它时启动会失败，错误消息会提示可以改用 sing-box。sing-box 不需要它。
- **AppImage**：已挂载的 AppImage 中的文件只有挂载它的用户可以读取，因此 `pkexec` 很可能无法启动其中的核心。这一点没有测试过。建议优先使用 deb、rpm 或 tar 包。

<a id="core-licences"></a>
### 核心的许可证

sing-box 采用 GPL-3.0-or-later 许可证，Xray-core 采用 MPL-2.0 许可证。本插件的 MIT 许可证不会改变这一点。无论在哪个平台，只要分发带有某个核心的应用，就必须遵守该核心的许可证。发布前请务必核查，尤其是 sing-box：GPL 还对必须提供的源代码有所规定。

在桌面端，该工具会把许可证文件添加到应用中，文件名为 `LICENSE-xray`、`LICENSE-sing-box`，在 Windows 上还有 `LICENSE-Wintun`。它们在 macOS 上位于 `Contents/Resources`，在 Windows 和 Linux 上位于 `cores`。在 Android 和 iOS 上，请自行添加。

<a id="initialisation"></a>
## 7. 初始化

在调用任何其他方法之前，先调用一次 `initialize`。

```dart
import 'package:v2ray_box/v2ray_box.dart';

final box = V2rayBox();

await box.initialize(
  notification: const NotificationOptions(stopButtonText: 'Disconnect'),
  android: const AndroidOptions(quickSettingsTile: true),
  ios: const IosOptions(onDemand: true),
);
```

`V2rayBox()` 始终返回同一个对象，`V2rayBox.instance` 也是这个对象。重复调用 `initialize` 是安全的。

| 参数 | 应用重启后是否保留 | 内容 |
|---|---|---|
| `notification` | 是。不传则保留已保存的值 | Android 上的通知 |
| `options` | 是。不传则保留已保存的值 | `ConfigOptions`，见[第 15 节](#configuration-options) |
| `android` | 否。每次启动都要传入 | `AndroidOptions` |
| `ios` | 否。每次启动都要传入 | `IosOptions` |
| `desktop` | 否。每次启动都要传入 | `DesktopOptions` |

`NotificationOptions`（Android）：

| 字段 | 默认值 | 含义 |
|---|---|---|
| `title` | 服务器配置的名称 | 通知标题 |
| `stopButtonText` | “Stop” | 停止按钮的文字 |
| `iconName` | 应用图标 | drawable 资源的名称，不含扩展名 |
| `showSpeed` | `true` | 在通知文字中显示当前速度 |

之后可以用 `setNotificationOptions` 修改这些选项。

`AndroidOptions`：

| 字段 | 默认值 | 含义 |
|---|---|---|
| `startOnBoot` | `false` | 设备启动后，重新建立上一次的连接 |
| `quickSettingsTile` | `false` | 提供 Quick Settings 磁贴，用于开关上一次的连接 |
| `askNotificationPermission` | `true` | 在 Android 13 及更高版本上，开始连接时请求通知权限。如果应用自行请求该权限，请设为 `false` |

`IosOptions`：

| 字段 | 默认值 | 含义 |
|---|---|---|
| `appGroup` | `Info.plist` 中的 `V2rayBoxAppGroup` | 与扩展共享的 App Group |
| `xrayTunnelBundleId`、`singboxTunnelBundleId` | 在应用中自动查找 | 扩展的 bundle identifier |
| `vpnDescription` | 应用的显示名称 | “设置”应用中显示的 VPN 名称 |
| `onDemand` | `false` | 允许 iOS 自行恢复隧道 |
| `killSwitch` | `false` | 隧道断开时阻止流量 |

与连接有关的已保存设置有各自的方法：

| 设置 | 默认值 | 方法 |
|---|---|---|
| 核心 | `CoreEngine.xray` | `getCoreEngine`、`setCoreEngine` |
| 模式 | Android 和 iOS 上为 `VpnMode.vpn`，macOS、Windows 和 Linux 上为 `VpnMode.proxy` | `getServiceMode`、`setServiceMode` |
| 选项 | `ConfigOptions()` | `configOptions`、`setConfigOptions` |

这些设置从下一次连接起生效。如需将新选项应用到正在运行的连接，请调用 `restart`。

要了解当前设备支持哪些功能，请调用 `getCoreInfo`：

```dart
final info = await box.getCoreInfo();
print('Xray: ${info.xray.available}, ${info.xray.version}');
print('sing-box: ${info.singbox.available}, ${info.singbox.version}');

if (!info.supports(PlatformCapability.vpn)) {
  await box.setServiceMode(VpnMode.proxy);
}
```

| 能力 | 含义 |
|---|---|
| `PlatformCapability.vpn` | VPN 模式可用 |
| `PlatformCapability.proxy` | 代理模式可用 |
| `PlatformCapability.perApp` | 分应用代理可用 |
| `PlatformCapability.systemProxy` | 插件可以设置操作系统的代理 |
| `PlatformCapability.auxXray`、`PlatformCapability.auxSingbox` | 可以运行该核心的第二个实例来测试延迟 |

如果应用只内置一个核心，请用 `setCoreEngine` 选定它，并且不要向用户显示核心设置。

<a id="profiles"></a>
## 8. 服务器配置（Profile）

一个 `ProxyProfile` 描述一台服务器，它不依赖于具体的核心。

### 读取分享链接

```dart
final profile = ProxyProfile.parse(link); // throws FormatException
print('${profile.name}: ${profile.protocol.displayName}');
print('${profile.address}:${profile.port}');

final maybe = ProxyProfile.tryParse(link); // null instead of an error
```

| 协议 | Scheme | 格式 | 默认端口 |
|---|---|---|---|
| VLESS | `vless` | `vless://uuid@host:port?...#name` | 无 |
| VMess | `vmess` | `vmess://` 后接 Base64 编码的 JSON，或 `vmess://uuid@host:port?...#name` | 无 |
| Trojan | `trojan` | `trojan://password@host:port?...#name` | 443 |
| Shadowsocks | `ss` | `ss://base64(method:password)@host:port?plugin=...#name`，以及整体采用 Base64 编码的旧格式 | 无 |
| Hysteria2 | `hysteria2`、`hy2` | `hy2://password@host:port?...#name` | 443 |
| Hysteria 1 | `hysteria`、`hy` | `hysteria://host:port?auth=...#name` | 443 |
| TUIC v5 | `tuic` | `tuic://uuid:password@host:port?...#name` | 443 |
| WireGuard | `wireguard`、`wg` | `wireguard://privatekey@host:port?publickey=...&address=...#name` | 51820 |
| SSH | `ssh` | `ssh://user:password@host:port?pk=...&hk=...#name` | 22 |
| SOCKS | `socks`、`socks4`、`socks4a`、`socks5`、`socks5h` | `socks://user:password@host:port#name`；用户信息部分可以是 Base64 编码 | 无 |
| HTTP 代理 | `http`、`https` | `https://user:password@host:port#name`，不带路径 | 无 |
| AnyTLS | `anytls` | `anytls://password@host:port?...#name` | 443 |
| Naive | `naive`、`naive+https`、`naive+quic` | `naive+https://user:password@host:port#name` | 443 |
| Snell | `snell` | `snell://psk@host:port?version=...#name` | 无 |
| MASQUE | `masque` | `masque://host:port?...#name` | 443 |

不带端口或带有路径的 `http` 或 `https` 链接会被视为网址并被拒绝。

常用参数：

| 参数 | 含义 |
|---|---|
| `type` | 传输方式：`tcp`、`ws`、`grpc`、`httpupgrade`、`xhttp`、`kcp`、`http`、`quic` |
| `security` | `none`、`tls` 或 `reality` |
| `sni`、`alpn`、`fp` | TLS 服务器名称、协议和浏览器指纹 |
| `pbk`、`sid`、`spx`、`pqv` | REALITY 的公钥、short ID、spider 路径和 ML-DSA-65 密钥 |
| `insecure` 或 `allowInsecure` | 跳过证书验证 |
| `pcs`、`vcn` | 可接受的证书哈希和证书名称（仅 Xray） |
| `ech` | Encrypted Client Hello |
| `host`、`path`、`serviceName`、`mode`、`extra` | 传输方式的设置 |
| `fm` | JSON 格式的 Xray `finalmask` 对象 |
| `mport`、`hop-interval` | Hysteria 的端口跳跃 |
| `plugin` | Shadowsocks 插件 |

参数名不区分大小写，也不区分 `-` 和 `_`。

### 在代码中创建服务器配置

```dart
const server = ProxyProfile(
  protocol: ProxyProtocol.vless,
  name: 'My server',
  address: 'example.com',
  port: 443,
  username: '00000000-0000-0000-0000-000000000000',
  transport: TransportSettings(type: TransportType.ws, path: '/ws'),
  tls: TlsSettings(security: TlsSecurity.tls, serverName: 'example.com'),
);
final shareLink = server.toLink();
```

只属于某一种协议的值放在 `options` 中。`ProfileOption` 类提供了各个键的名称，例如 `ProfileOption.flow` 和 `ProfileOption.method`。

### 保存服务器配置

插件不保存服务器列表，这是应用的职责。请使用 `toJson` 和 `ProxyProfile.fromJson`，它们会保留全部内容，包括分享链接无法承载的信息，例如服务器链。

`ProxyProtocol.custom` 和 `ProxyProtocol.shadowtls` 没有对应的链接格式，对它们调用 `toLink` 会抛出 `UnsupportedError`。

服务器配置中包含密码和密钥，因此请保存在安全的位置。`ProxyProfile.toString` 不会输出凭据。

### 批量读取服务器配置

```dart
final found = ProxyProfile.parseAll(text);
```

`parseAll` 接受以下输入：每行一个的分享链接、同样内容的 Base64 文本、sing-box 配置、Xray 配置，以及 Xray 配置列表。无法读取的条目会被跳过。

从核心配置中，它会提取服务器、传输方式和安全设置。`sockopt`、`multiplex` 等本地调优项会被丢弃。如果某个出站无法用 `ProxyProfile` 描述，它会变成协议为 `ProxyProtocol.custom` 的服务器配置，并且只能在它原本所针对的核心上运行。

不支持 Clash YAML 文件、WireGuard `.conf` 文件和 `ssr://` 链接。

### 核心 JSON

如需原样运行一份完整的核心配置，请见[第 10 节](#raw-json)。如需查看插件将会生成的配置：

```dart
final json = box.buildConfig([profile], engine: CoreEngine.singbox);
```

`checkConfigJson` 会让核心检查配置是否有效。返回空文本表示配置有效。

```dart
final problem = await box.checkConfigJson(json);
if (problem.isNotEmpty) print(problem);
```

在 iOS 上，这需要完成配置中的[可选步骤](#ios-aux-core)，并且只适用于 sing-box。

<a id="protocol-support"></a>
## 9. 协议与传输方式支持

```dart
if (!profile.supports(CoreEngine.xray)) {
  print(profile.unsupportedReason(CoreEngine.xray));
}
```

如果所选核心无法运行某台服务器，连接会立即失败，错误代码为 `unsupported`。错误消息会说明原因，通常还会指出可用的核心。

### 协议

| 协议 | Xray | sing-box | 备注 |
|---|---|---|---|
| VLESS | 支持 | 支持 | |
| 使用 Vision flow 的 VLESS | 支持 | 支持 | |
| 使用加密（ML-KEM-768）的 VLESS | 支持 | 不支持 | |
| VMess | 支持 | 支持 | |
| Trojan | 支持 | 支持 | |
| Shadowsocks，AEAD 和 2022 加密方式 | 支持 | 支持 | |
| 使用传输方式或 TLS 的 Shadowsocks | 支持 | 不支持 | |
| 使用 simple-obfs（HTTP 模式）的 Shadowsocks | 支持 | 支持 | |
| 使用 v2ray-plugin 或 ShadowTLS 的 Shadowsocks | 不支持 | 支持 | |
| Hysteria2 | 支持 | 支持 | 包括 Salamander、Gecko 和端口跳跃 |
| Hysteria 1 | 不支持 | 支持 | |
| TUIC v5 | 不支持 | 支持 | |
| WireGuard | 支持 | 支持 | sing-box：见下方说明 |
| SSH | 不支持 | 支持 | |
| SOCKS5 | 支持 | 支持 | |
| SOCKS4、SOCKS4a | 不支持 | 支持 | |
| HTTP 和 HTTPS 代理 | 支持 | 支持 | |
| AnyTLS | 不支持 | 支持 | |
| Snell v4、v6 | 不支持 | 支持 | |
| Naive | 不支持 | 支持 | 未测试。Android 版 sing-box 构建不包含它 |
| MASQUE | 支持 | 不支持 | WARP 变体只经过核心的配置检查，没有实际传输流量 |
| AmneziaWG | 不支持 | 不支持 | |

关于在 sing-box 中使用 WireGuard 的说明：在 macOS 上的测试中，除非流量经过 `direct` detour，否则它无法与同一台 Mac 上的服务器完成握手。原因尚不清楚。在依赖它之前，请先在 iOS 和 macOS 上用远程服务器测试。

### 传输方式

| 传输方式 | 链接中的值 | Xray | sing-box |
|---|---|---|---|
| TCP（raw） | `tcp` | 支持 | 支持 |
| 带 HTTP 头部的 TCP | `tcp` 和 `headerType=http` | 支持 | 支持，但不能与 TLS 同时使用 |
| WebSocket | `ws` | 支持 | 支持 |
| gRPC | `grpc` | 支持 | 支持 |
| HTTPUpgrade | `httpupgrade` | 支持 | 支持 |
| XHTTP | `xhttp` | 支持 | 不支持 |
| mKCP | `kcp` | 支持 | 不支持 |
| HTTP/2 | `http` 或 `h2` | 不支持，已从 Xray 中移除 | 支持 |
| QUIC | `quic` | 不支持，已从 Xray 中移除 | 支持 |

### 安全性

| 特性 | Xray | sing-box |
|---|---|---|
| TLS | 支持 | 支持 |
| REALITY | 支持，可基于 TCP、XHTTP 和 gRPC | 支持 |
| 使用 ML-DSA-65 密钥（`pqv`）的 REALITY | 支持 | 不支持 |
| uTLS 指纹（`fp`） | 支持 | 支持。sing-box 不认识的指纹会变为 `chrome` |
| Encrypted Client Hello（`ech`） | 支持 | 支持 |
| 跳过证书验证（`insecure=1`） | 不支持，已从 Xray 中移除 | 支持 |
| 可接受的证书哈希或名称（`pcs`、`vcn`） | 支持 | 不支持 |
| 连接公网地址时使用不加密的 VLESS 或不带 TLS 的 Trojan | 不支持，Xray 会拒绝 | 支持 |

如果 sing-box 会悄悄跳过链接所要求的某项安全检查，插件会拒绝在这种情况下使用 sing-box。

<a id="connecting"></a>
## 10. 建立连接

### 单台服务器

```dart
if (!await box.checkVpnPermission() && !await box.requestVpnPermission()) {
  return; // the user refused
}
try {
  await box.connect(link, name: 'My server');
} on V2rayBoxException catch (e) {
  print('${e.code}: ${e.message}');
}
```

在 Android 上，以 VPN 模式连接之前要先请求 VPN 权限。没有该权限时，`connect` 会失败并返回 `permission_denied`。代理模式不需要该权限。iOS 会在你请求权限时或首次连接时显示系统对话框，并且在代理模式下也需要该权限。在桌面端，这两个方法始终返回 `true`；系统会在 VPN 模式的连接启动时请求管理员权限，如果用户拒绝，会收到警报 `elevation_denied`。

`connect` 在平台接受请求后就会返回，而不是等到连接建立后才返回。请通过状态了解连接结果，并通过警报获知之后发生的失败。见[第 11 节](#observation)。

`connectProfile` 使用 `ProxyProfile` 完成同样的操作：

```dart
await box.connectProfile(profile, engine: CoreEngine.singbox);
```

在所有连接方法中，`engine` 都是可选的。不传时使用已保存的核心。

### 两台服务器组成的链

```dart
await box.connectProfile(exitServer, detour: entryServer);
```

设备先连接到 `entryServer`，再从那里连接到 `exitServer`。所选核心必须同时支持这两台服务器。

### 多台服务器

```dart
await box.connectProfiles(
  profiles,
  group: OutboundGroupType.urlTest,
  name: 'Fastest server',
);
```

| 组 | 行为 | Xray | sing-box |
|---|---|---|---|
| `urlTest`（默认） | 使用最快的服务器，并定期测试所有服务器 | 支持 | 支持 |
| `selector` | 使用你通过 `selectOutbound` 选择的服务器 | 不支持 | 支持 |
| `loadBalance` | 把连接分散到所有服务器 | 支持 | 不支持 |

所选核心必须支持列表中的每一台服务器。`ConfigOptions` 中的 `connectionTestUrl` 和 `connectionTestInterval` 用于控制测试。另见[第 18 节](#server-groups)。

<a id="raw-json"></a>
### 完整的核心配置

```dart
await box.connectWithJson(configJson, name: 'Custom');
```

核心会根据 JSON 自动识别，也可以传入 `engine` 自行指定。插件只补充缺少的内容：

- VPN 模式下的隧道入站
- 本地代理端口（如果配置中没有）
- 流量统计所需的部分

除此之外不做任何改动，只有一个例外：在 Android 上，sing-box 配置中的 `tun` 入站会被移除，因为子进程无法打开它。`ConfigOptions` 中的 DNS 和路由部分不会应用到你的配置。

`proxyUsername` 和 `proxyPassword` 设置的登录信息只适用于由插件添加的本地端口。你的配置中已有的入站保持自己的设置。插件并不知道这类入站的登录信息：

- 如果你的入站要求登录，`pingConnected` 和通过连接进行的下载将无法工作。
- 在 Android 上以 VPN 模式使用 sing-box 时，隧道会把流量发送到你的 SOCKS 或 mixed 入站。该入站不能要求登录。
- 在桌面端，如果你的入站要求登录，请把 `ConfigOptions.systemProxy` 设为 `false`。

在 Android 上使用 sing-box 配置时，还需注意两点：

- DNS 服务器类型 `local` 在子进程中不起作用。请使用带地址的服务器，例如 `{"type": "udp", "server": "1.1.1.1"}`。
- 在 VPN 模式下，设备的 DNS 请求会像其他流量一样到达本地端口。插件不会向你的配置添加 DNS 规则。如果要由配置中的 `dns` 部分来应答这些请求，请添加一条动作为 `hijack-dns` 的路由规则。

### 替换、重启与断开连接

在已有连接时调用连接方法，会替换当前连接，无需先断开。在 Android 上，旧隧道会一直保持，直到被新隧道替换。

```dart
await box.restart(); // the same servers, with the current options and mode
await box.disconnect();
```

连接结束后也可以调用 `restart`。如果还从未建立过连接，它会抛出 `start_failed`。

### 应用关闭之后

在 Android 和 iOS 上，应用关闭后连接会继续运行。下次启动应用后，`initialize` 会重新找到该连接，此后 `watchStatus`、`watchStats`、`pingConnected` 以及服务器组相关方法都照常工作。`getActiveConnection` 返回正在运行的连接的信息：核心、模式、服务器、本地端口和启动时间，应用无需自行保存。

```dart
await box.initialize();
final active = await box.getActiveConnection();
if (active != null) {
  print('Still connected: ${active.name}, since ${active.startedAt}');
}
```

在桌面端，连接会随应用一同结束。上一次的连接会被保存，因此在下次调用 `initialize` 之后，可以用 `restart` 再次启动它。

<a id="observation"></a>
## 11. 状态、流量、警报与日志

```dart
final subscriptions = [
  box.watchStatus().listen((status) => print('Status: ${status.name}')),
  box.watchStats().listen(
    (s) => print('${s.formattedUplink} up, ${s.formattedDownlink} down'),
  ),
  box.watchAlerts().listen((alert) => print('${alert.type}: ${alert.message}')),
  box.watchLogs().listen((entry) => print(entry.message)),
];
```

不再需要时，请取消这些流订阅。

**状态**：`watchStatus` 先发送当前状态，之后发送每次变化：`stopped`、`starting`、`started`、`stopping`。启动失败时，状态会从 `starting` 变为 `stopped`，并发送一条警报。

**流量**：连接期间，`watchStats` 每秒发送一个值。速度单位为字节每秒。`uplinkTotal` 和 `downlinkTotal` 从连接开始时累计。读取失败时不发送任何值。在不提供连接数的平台和核心上，`connectionsIn` 和 `connectionsOut` 始终为 0。

`getTotalTraffic` 返回自上次调用 `resetTotalTraffic` 以来所有连接的流量。如果进程被系统终止，会有一部分流量未计入：Android 上最多 10 秒，iOS 上最多 60 秒，桌面端最多 30 秒。使用 VLESS 时，Xray 不统计请求的头部，因此较小的请求可能显示上行为 0 字节。

**日志**：`getLogs` 返回最近的日志行，最多 500 行。`clearLogs` 会清空日志，此时实时流会发送一条 `cleared` 为 `true` 的条目。`ConfigOptions.logLevel` 控制核心写入日志的详细程度。

**警报**：每条警报都有固定的 `type` 和面向开发者的 `message`。消息通常是核心输出的原文。各类型的名称定义在 `VpnAlertType` 中：

| 类型 | 含义 | 处理方式 |
|---|---|---|
| `permission_denied` | 用户没有允许 VPN，或已撤回权限 | 调用 `requestVpnPermission` |
| `core_missing` | 应用中没有所选核心 | 添加该核心，或选择另一个核心 |
| `invalid_config` | 核心拒绝了该配置 | 查看消息和日志 |
| `start_failed` | 核心或隧道没有启动 | 查看消息和日志 |
| `core_crashed` | 核心在连接期间退出 | 提供重新连接的选项 |
| `revoked` | 另一个 VPN 应用接管了连接，或用户在系统设置中撤销了 VPN（Android） | 显示为已断开 |
| `elevation_denied` | 用户拒绝授予管理员权限（桌面端，VPN 模式） | 建议改用代理模式 |
| `unknown` | 没有已知名称的警报。在 Linux 上和 macOS 的 App Sandbox 中还可能表示：无法设置系统代理，但连接可用 | 显示消息 |

<a id="errors"></a>
## 12. 错误

执行操作的方法会抛出 `V2rayBoxException`。`code` 是 `V2rayBoxErrorCode` 中的某个常量。`message` 供开发者查看或写入日志。

| 代码 | 含义 |
|---|---|
| `unsupported` | 当前平台或核心没有该功能，或者核心无法运行这台服务器 |
| `core_missing` | 应用中没有所选核心 |
| `permission_denied` | 缺少 VPN 权限 |
| `invalid_config` | 链接、选项或配置无效，或者缺少 Geo 数据 |
| `start_failed` | 核心或隧道没有启动，或者当前没有连接 |
| `elevation_denied` | 用户拒绝授予管理员权限（桌面端，VPN 模式）。以警报形式送达 |
| `busy` | 第二个核心的唯一名额正被占用 |
| `network` | 下载失败：订阅或 Geo 数据 |

`ProxyProfile.parse` 则会抛出 `FormatException`。

问题可能以两种方式出现。能立即得知的问题（例如缺少核心）由连接方法抛出；之后才发生的问题（例如核心停止运行）以警报形式送达。两种情况都要处理。

<a id="delay-tests"></a>
## 13. 延迟测试

```dart
final delay = await box.ping(link); // milliseconds, or -1

final results = box.watchPingResults().listen(
  (r) => print('${r.profile.name}: ${r.delay}'),
);
final delays = await box.pingAll(links, timeout: 5000);
await results.cancel();

await box.pingAll(links, mode: PingMode.tcp);
await box.pingProfiles(profiles);
final current = await box.pingConnected();
```

| 模式 | 测量内容 |
|---|---|
| `PingMode.real`（默认） | 通过代理服务器发出一次 HTTP 请求 |
| `PingMode.tcp` | 与服务器建立 TCP 连接所需的时间。速度快，但不能说明代理是否可用 |

如果应用内没有内核能运行某个服务器(在 iOS 上,即只有 Xray 支持的服务器),`PingMode.real` 会改为测量 TCP 连接时间。

| 参数 | 默认值 | 含义 |
|---|---|---|
| `timeout` | `7000` | 每台服务器的超时时间（毫秒） |
| `concurrency` | `10` | 同时测试的服务器数量（`pingAll`、`pingProfiles`） |

真实测试会在连接之外另行启动第二个核心，无论当前是否有连接都能进行。如果所选核心能运行该服务器，就使用所选核心，否则使用另一个核心。如果没有可用的核心，插件会改为测量 TCP 时间。

对于只使用 UDP 的服务器，TCP 测试始终返回 -1：Hysteria、Hysteria2、TUIC、WireGuard、mKCP、QUIC，以及基于 QUIC 的 MASQUE 或 Naive。

| 平台 | 真实测试 |
|---|---|
| Android | 可使用应用中包含的每个核心 |
| iOS | 完成[可选步骤](#ios-aux-core)后可使用 sing-box，否则只有 TCP 测试 |
| 桌面端 | 可使用应用中包含的每个核心 |

在桌面端的 VPN 模式下，Xray 的测试请求很可能会经过正在运行的连接，此时测得的延迟会包含该连接的延迟。这一点没有验证过。sing-box 的测试则会绑定到网络接口。

`pingConnected` 测量通过当前连接发出一次请求的耗时。没有连接时返回 -1。所有真实测试请求的地址都是 `ConfigOptions.connectionTestUrl`。

<a id="subscriptions"></a>
## 14. 订阅

```dart
final sub = await box.fetchSubscription('https://example.com/sub/token');
print('${sub.title}: ${sub.profiles.length} servers');

final usage = sub.userInfo;
if (usage != null) {
  print('Remaining bytes: ${usage.remaining ?? 'no limit'}');
  print('Expires: ${usage.expire ?? 'never or unknown'}');
}
```

| 参数 | 默认值 | 含义 |
|---|---|---|
| `userAgent` | `v2ray_box/2.0` | 有些服务商根据该值决定返回的格式 |
| `timeout` | 20 秒 | 整个下载过程的时间限制 |
| `throughProxy` | `false` | 如果有正在运行的连接，则通过它下载 |

| 字段 | 来源 |
|---|---|
| `profiles` | 能够读取的服务器 |
| `title` | `profile-title`，或文件名 |
| `updateInterval` | `profile-update-interval` |
| `userInfo` | `subscription-userinfo`：`upload`、`download`、`total`、`expire`、`remaining` |
| `supportUrl`、`webPageUrl` | `support-url`、`profile-web-page-url` |

可接受的格式与[第 8 节](#profiles)中的 `ProxyProfile.parseAll` 相同。如果应用自行下载订阅文本，请使用 `Subscription.parse(body, headers: headers)`，其中头部名称须为小写。

插件不保存订阅，也不会自动更新订阅。下载失败时会抛出代码为 `network` 的错误。错误消息绝不会包含订阅地址，因为订阅地址是机密信息。

<a id="configuration-options"></a>
## 15. 配置选项

`ConfigOptions` 控制插件生成的配置。它创建后不可修改，请用 `copyWith` 创建副本。

```dart
await box.setConfigOptions(
  box.configOptions.copyWith(
    logLevel: LogLevel.info,
    dns: const DnsOptions(remote: 'https://1.1.1.1/dns-query'),
    fragment: const FragmentOptions(enabled: true),
  ),
);
await box.restart(); // only when connected
```

### 常规

| 选项 | 默认值 | 核心 | 含义 |
|---|---|---|---|
| `logLevel` | `LogLevel.warning` | 两者 | `debug`、`info`、`warning`、`error` 或 `none` |
| `ipv6Mode` | `Ipv6Mode.disable` | 两者 | `disable`、`preferIpv4`、`preferIpv6` 或 `only` |
| `sniffing` | `true` | 两者 | 从 HTTP、TLS 和 QUIC 流量中读取目标域名，使域名规则对直接连接 IP 地址的应用也能生效 |
| `sniffRouteOnly` | `false` | Xray | 嗅探到的域名只用于路由，并保留原始地址 |
| `connectionTestUrl` | `https://www.gstatic.com/generate_204` | 两者 | 延迟测试和 `urlTest` 组使用的地址。sing-box 的组要求使用 `https` |
| `connectionTestInterval` | 10 分钟 | 两者 | 服务器组测试其服务器的间隔 |

**VPN 模式下的 IPv6 流量**：使用默认的 `Ipv6Mode.disable` 时，只有 IPv4 经过隧道。IPv6 流量如何处理取决于平台：

| 平台 | Xray | sing-box |
|---|---|---|
| Android | 被 Android 阻止 | 被 Android 阻止 |
| iOS | 进入隧道并在其中被拒绝 | 取决于 sing-box |
| macOS | **绕过隧道** | **绕过隧道** |
| Windows | 被一条 Windows 过滤规则阻止，该规则由配置要求 Xray 添加 | 当 `TunOptions.strictRoute` 开启时（默认）被阻止 |
| Linux | **绕过隧道** | 当 `TunOptions.strictRoute` 开启时（默认）被阻止 |

iOS 和桌面端各行的内容来自核心的源代码和文档，没有经过测试。“绕过隧道”意味着在支持 IPv6 的网络中，网站可以看到用户的真实 IPv6 地址。在桌面端使用 VPN 模式时，请选择 `Ipv6Mode.preferIpv4`，让 IPv6 也经过隧道：

```dart
await box.setConfigOptions(
  box.configOptions.copyWith(ipv6Mode: Ipv6Mode.preferIpv4),
);
```

这一设置同样没有在支持 IPv6 的网络中测试过。

### 本地端口与共享

| 选项 | 默认值 | 核心 | 含义 |
|---|---|---|---|
| `socksPort` | `2080` | 两者 | SOCKS5 端口。使用 sing-box 时，该端口也接受 HTTP 代理请求 |
| `httpPort` | `2081` | Xray | HTTP 代理端口 |
| `allowLan` | `false` | 两者 | 向网络中的其他设备开放端口 |
| `proxyUsername`、`proxyPassword` | 空 | 两者 | 端口的登录信息 |
| `systemProxy` | `true` | 两者 | 桌面端，代理模式：连接期间设置操作系统的代理。不能与 `proxyUsername` 同时使用 |

值为 0 时，每次连接都会选择一个空闲端口。所选端口号可通过 `getActiveConnection` 读取。

启用 `allowLan` 时，请同时设置用户名和密码。否则网络中的任何人都可以使用该连接。

```dart
await box.setConfigOptions(
  box.configOptions.copyWith(
    allowLan: true,
    proxyUsername: 'user',
    proxyPassword: 'a long password',
    systemProxy: false, // needed on desktop in proxy mode
  ),
);
```

在桌面端的代理模式下，登录信息与 `systemProxy` 互斥，因为操作系统无法可靠地传递这类登录信息。`systemProxy` 默认开启。两者同时使用时，连接方法会抛出 `unsupported`。如果把它设为 `false`，就必须手动让各程序使用本地端口。

### 路由

`routing` 接受一个 `RoutingOptions` 对象。两个核心都支持其中的全部选项。

| 选项 | 默认值 | 是否需要 Geo 数据 | 含义 |
|---|---|---|---|
| `bypassLan` | `true` | 否 | 私有地址和链路本地地址直连 |
| `directRegion` | 无 | 是 | 让某个国家的流量直连：`ir`、`cn`、`ru` 或其他两字母代码 |
| `blockAds` | `false` | 是 | 拦截广告域名 |
| `blockQuic` | `false` | 否 | 阻止 UDP 443 端口，使浏览器改用 TCP |
| `rules` | 空 | 仅在使用 `geosite:` 或 `geoip:` 时 | 你自己的规则 |

匹配顺序为：`blockQuic`、你自己的规则、`bypassLan`、`blockAds`、`directRegion`。以第一个匹配项为准。其余流量全部走代理。

```dart
await box.setConfigOptions(
  box.configOptions.copyWith(
    routing: const RoutingOptions(
      directRegion: 'ir',
      blockAds: true,
      rules: [
        RoutingRule(
          name: 'Company network',
          target: RouteTarget.direct,
          domains: ['company.example', 'full:vpn.example.com'],
        ),
        RoutingRule(
          name: 'No torrents',
          target: RouteTarget.block,
          protocols: ['bittorrent'],
        ),
      ],
    ),
  ),
);
```

`RoutingRule` 的字段：

| 字段 | 值 |
|---|---|
| `target` | `RouteTarget.proxy`、`RouteTarget.direct` 或 `RouteTarget.block` |
| `domains` | `example.com` 匹配该域名及其子域名。前缀：`full:`、`keyword:`、`regexp:`、`geosite:` |
| `ips` | 地址、网段（例如 `10.0.0.0/8`）、`private`，或 `geoip:` 加国家代码 |
| `ports` | `443` 或 `1000-2000` |
| `network` | `tcp` 或 `udp`；不设置时表示两者 |
| `protocols` | `http`、`tls`、`quic`、`bittorrent`。需要启用 `sniffing` |
| `name`、`enabled` | 供应用使用的标签，以及启用开关 |

只要域名或地址中有一项匹配，规则就匹配。端口、网络类型和协议会进一步缩小匹配范围。

在 VPN 模式下，`bypassLan` 会让私有地址在 Android 和 iOS 上不进入隧道，两个核心都是如此，因此核心根本看不到这部分流量。如果你自己的规则需要作用于私有地址，请把它设为 `false`。

如需用 `copyWith` 清除 `directRegion`，请传入空文本。

### DNS

`dns` 接受一个 `DnsOptions` 对象。

| 选项 | 默认值 | 含义 |
|---|---|---|
| `remote` | `https://8.8.8.8/dns-query` | 解析走代理的域名所用的 DNS 服务器。通过代理访问它 |
| `direct` | `1.1.1.1` | 解析代理服务器自身的域名以及直连域名所用的 DNS 服务器。必须是 IP 地址 |
| `fakeDns` | `false` | 用占位地址应答，由代理端解析域名。仅限 VPN 模式 |

| 地址形式 | Xray | sing-box |
|---|---|---|
| `8.8.8.8` | 支持 | 支持 |
| `tcp://8.8.8.8` | 支持 | 支持 |
| `https://8.8.8.8/dns-query` | 支持 | 支持 |
| `tls://8.8.8.8` | 不支持 | 支持 |

### TLS 分片与噪声

这些选项使网络过滤系统更难识别连接。`fragment` 接受一个 `FragmentOptions` 对象。

| 选项 | 默认值 | 核心 | 含义 |
|---|---|---|---|
| `enabled` | `false` | 两者 | 拆分第一条 TLS 消息 |
| `packets` | `tlshello` | Xray | 拆分的对象：`tlshello`，或数据包范围，例如 `1-3` |
| `length` | `50-100` | Xray | 每个分片的大小（字节） |
| `delay` | `10-20` | Xray | 分片之间的间隔（毫秒） |
| `noise` | `false` | Xray | 在 Hysteria2、WireGuard 和 mKCP 的第一个 UDP 数据包之前发送随机数据包 |
| `noiseLength` | `10-20` | Xray | 这些随机数据包的大小（字节） |
| `noiseDelay` | `10-16` | Xray | 每个随机数据包之后的间隔（毫秒） |

sing-box 会自行决定分片大小和间隔，并且无法拆分 REALITY 的第一条消息。`noise` 不依赖 `enabled` 即可生效。如果链接自带 `fm` 参数，Xray 会使用该参数并忽略这些选项。

### Mux

Mux 用一条连接承载多条连接。`mux` 接受一个 `MuxOptions` 对象。

| 选项 | 默认值 | 核心 | 含义 |
|---|---|---|---|
| `enabled` | `false` | 两者 | 启用 mux |
| `maxStreams` | `8` | 两者 | 一条实际连接所承载的连接数 |
| `protocol` | `h2mux` | sing-box | `h2mux`、`smux` 或 `yamux` |
| `padding` | `false` | sing-box | 添加填充 |

两个核心使用不同的方法。sing-box 需要启用了 multiplex 的 sing-box 服务器，Xray 需要 Xray 或 V2Ray 服务器。

| 核心 | 适用范围 |
|---|---|
| Xray | VLESS 和 VMess，但不能基于 XHTTP。使用 Vision flow 时仅限 UDP |
| sing-box | VLESS、VMess、Trojan 和 Shadowsocks，但不能与 Vision flow 一起使用 |

对于其他服务器，该选项不起作用。

### 隧道

`tun` 接受一个 `TunOptions` 对象，在 VPN 模式下生效。

| 选项 | 默认值 | 核心 | 含义 |
|---|---|---|---|
| `mtu` | `1500` | 两者 | 隧道的数据包大小 |
| `stack` | `TunStack.mixed` | sing-box | `mixed`、`system` 或 `gvisor`。在 Android 上不起作用 |
| `strictRoute` | `true` | sing-box，Windows 和 Linux 上 | 防止流量绕过隧道 |

<a id="per-app-proxy"></a>
## 16. 分应用代理

仅限 Android 的 VPN 模式。其他平台会忽略该设置。

```dart
final apps = await box.getInstalledApps();
print(apps.map((app) => app.name).join(', '));

await box.setPerAppProxyList(
  ['com.android.chrome'],
  PerAppProxyMode.include,
);
await box.setPerAppProxyMode(PerAppProxyMode.include);
await box.restart(); // only when connected
```

| 模式 | 行为 |
|---|---|
| `off`（默认） | 所有应用都使用隧道 |
| `include` | 只有列表中的应用使用隧道 |
| `exclude` | 除列表中的应用外，所有应用都使用隧道 |

`include` 和 `exclude` 各有自己的列表。`getAppIcon` 以 Base64 编码的 PNG 返回应用图标。

如果模式为 `include`，而列表中的应用一个都没有安装，则所有应用都会使用隧道，日志中会有相应说明。

<a id="geo-data"></a>
## 17. Geo 数据

`directRegion`、`blockAds` 以及使用 `geosite:` 或 `geoip:` 的规则需要域名和地址列表。默认选项不需要这些列表。

**Xray** 读取两个文件：`geoip.dat` 和 `geosite.dat`。使用上述选项连接之前，请先下载它们，否则连接会失败并返回 `invalid_config`。在桌面端，Xray 的官方发布版本已包含这两个文件，如果尚未安装，`initialize` 会自动安装；因此在桌面端，只有需要更新的文件时才需调用 `update`。

```dart
if (!await box.geoAssets.isInstalled()) {
  await box.geoAssets.update();
}
for (final file in await box.geoAssets.status()) {
  print('${file.name}: ${file.size} bytes, ${file.updatedAt}');
}
```

如果有正在运行的连接，`update` 会使用该连接。传入 `throughProxy: false` 可直接下载。正在运行的核心在重启后才会读取新文件。

这些文件来自 [Loyalsoldier/v2ray-rules-dat](https://github.com/Loyalsoldier/v2ray-rules-dat)。`setSources` 用于更改下载地址，`setSources(null)` 用于恢复默认地址：

```dart
await box.geoAssets.setSources({
  'geoip.dat': 'https://example.com/geoip.dat',
});
```

**sing-box** 不使用这些文件。它在启动时通过代理下载所需的列表，并保存下来。如果某个列表从未下载过，而服务器又无法访问，sing-box 就不会启动。

<a id="server-groups"></a>
## 18. 服务器组

使用 sing-box 时，可以查看并更改正在运行的服务器组。

```dart
await box.connectProfiles(
  profiles,
  group: OutboundGroupType.selector,
  engine: CoreEngine.singbox,
);
```

当状态为 `started` 时：

```dart
final groups = await box.getOutboundGroups();
for (final group in groups) {
  await box.urlTestGroup(group.tag);
}
for (final group in await box.getOutboundGroups()) {
  print('${group.tag} uses ${group.selected}');
  for (final item in group.items) {
    print('${item.name} (${item.type}): ${item.delay} ms');
  }
  if (group.isSelectable) {
    await box.selectOutbound(group.tag, group.items.last.tag);
  }
}
```

`urlTestGroup` 会在新的延迟结果保存后返回。`connectProfiles` 创建的组的标签为 `proxy`。延迟为 -1 表示没有结果。

使用 Xray 时，`getOutboundGroups` 返回空列表，因为 Xray 会自行选择服务器。`selectOutbound` 和 `urlTestGroup` 会抛出代码为 `unsupported` 的错误。

<a id="platform-behaviour"></a>
## 19. 各平台的行为

### Android

- **你自己的应用在隧道之外**：在 VPN 模式下，你的应用发出的请求会直接进入网络，而不经过代理。核心作为应用的一部分运行，它们的流量不能再回到隧道中。如果应用的某个请求必须走代理，请使用本地端口。
- **通知**：连接期间会显示一条带停止按钮的通知。如需翻译其中的文字，请在应用中声明字符串 `v2ray_box_channel`、`v2ray_box_connecting`、`v2ray_box_connected` 和 `v2ray_box_stop`。
- **开机启动**：使用 `AndroidOptions(startOnBoot: true)` 时，设备启动后会重新建立上一次的连接。在 VPN 模式下，这需要之前连接时已授予的 VPN 权限。
- **始终开启的 VPN**：系统设置“Always-on VPN”和“Block connections without VPN”无需编写代码即可使用。它们使用上一次的连接，且该连接必须是 VPN 模式。
- **Quick Settings 磁贴**：使用 `AndroidOptions(quickSettingsTile: true)` 时，用户可以添加一个磁贴，用来开启和关闭上一次的连接。如果没有上一次的连接或没有权限，点按磁贴会打开应用。
- **进程终止**：如果 Android 终止了整个进程，只有始终开启的 VPN 能恢复连接。
- **网络切换**：设备在 Wi-Fi 和移动数据之间切换时，已打开的连接会被关闭，由各应用重新连接。

### iOS

请注意，以下内容均尚未在设备上运行过，见[第 2 节](#platform-status)。

- **按需连接**：使用 `IosOptions(onDemand: true)` 时，只要有流量，iOS 就会重新启动隧道，在崩溃或设备重启之后也是如此，直到你的应用断开连接为止。
- **Kill switch**：使用 `IosOptions(killSwitch: true)` 时，所有流量都必须经过隧道，隧道断开时流量会被阻止。`bypassLan` 开启时，本地网络仍可访问。用户断开连接后，iOS 会解除阻止。与 `onDemand` 配合使用，可在崩溃后恢复连接。
- **这两个选项**仅适用于 VPN 模式，从下一次连接起生效。
- **代理模式**下也会显示 VPN 图标。扩展会保持本地端口开放，但不会有流量被送入隧道。
- **“设置”应用**：用户可以在“设置”应用中开启 VPN，此时使用上一次的连接。
- **内存**：iOS 限制扩展的内存用量。如果核心超出限制，iOS 会将其终止，你的应用会收到警报 `core_crashed`。设备上的内存占用尚未测量过。
- **核心版本**：只有在某个核心运行过一次之后，`getCoreInfo` 才能获知其版本；链接到应用中的 sing-box 除外。

### 桌面端

以下内容并非全部经过测试。在 Windows 上没有运行过任何内容。在 macOS 上，VPN 模式及其密码对话框和 DNS 更改从未运行过。在 Linux 上，`pkexec` 的授权提示从未显示过。见[第 2 节](#platform-status)。

- **连接随应用结束**：核心绝不会在应用退出后继续运行，即使应用崩溃或被强制终止也是如此。
- **系统设置会恢复**：连接结束或应用被强制终止时，插件会恢复系统代理，在 macOS 上还会恢复 DNS 服务器。断电之后，由下一次 `initialize` 恢复。
- **VPN 模式需要管理员权限**：每次连接、每次 `restart` 以及每次更换服务器时，系统都会请求该权限，因为每次都会启动一个新的核心。如果应用本身以 root 或管理员身份运行，或者在 Linux 上核心[已有权限](#linux-setup)创建隧道，则不会出现提示。

  | 系统 | 提示 |
  |---|---|
  | macOS | 密码对话框。文字由 `DesktopOptions.elevationPrompt` 设置 |
  | Windows | 用户账户控制 |
  | Linux | `pkexec` |

  如果用户拒绝，你的应用会收到警报 `elevation_denied`，状态恢复为 `stopped`。自动化测试无法响应该提示。
- **系统代理**：在代理模式下，插件会在连接期间设置操作系统的代理。只有遵循该设置的程序才会使用代理。如需关闭此功能，请把 `ConfigOptions.systemProxy` 设为 `false`。

  | 系统 | 更改的内容 |
  |---|---|
  | macOS | 所有网络服务（例如 Wi-Fi 和以太网）的代理设置 |
  | Windows | 当前用户的代理设置 |
  | Linux | GNOME（`gsettings`）以及 KDE 5 和 6（`kwriteconfig`）的代理设置 |

- **没有 GNOME 或 KDE 设置的 Linux**：缺少能力 `PlatformCapability.systemProxy`。连接会启动，同时会有一条类型为 `unknown` 的警报说明系统代理没有设置。必须手动让各程序使用本地端口。
- **macOS 的 DNS**：在 VPN 模式下，插件会在连接期间设置所有网络服务的 DNS 服务器。否则，发往本地网络中 DNS 服务器的请求不会进入隧道。
- **macOS 系统代理的限制**：当连接着另一个 VPN 时，macOS 会使用那个 VPN 的代理设置，系统代理不起作用。如果原来的代理设有密码，恢复后将不带密码。

<a id="security"></a>
## 20. 安全

### 数据的存储位置

| 平台 | 上一次的连接（含凭据） | 设置 |
|---|---|---|
| Android | 应用的私有存储，绝不会进入备份（`noBackupFilesDir/v2ray_box`） | 同一文件夹 |
| iOS | App Group 容器，已标记为不参与备份，设备首次解锁后可读 | 同一文件夹 |
| macOS、Windows、Linux | 数据文件夹中的 `settings.json`。在 macOS 和 Linux 上，只有该用户可以读取此文件 | 同一文件 |

桌面端的数据文件夹如下，其中 `<app>` 是应用可执行文件的名称：

| 系统 | 文件夹 |
|---|---|
| macOS | `~/Library/Application Support/<app>/v2ray_box` |
| Windows | `%LOCALAPPDATA%\<app>\v2ray_box` |
| Linux | `$XDG_DATA_HOME/<app>/v2ray_box`，或 `~/.local/share/<app>/v2ray_box` |

`DesktopOptions.dataDirectory` 用于选择其他文件夹。在 Windows 上，请选择其他用户无法读取的文件夹，因为插件在 Windows 上依赖文件夹本身的权限。

- 保存上一次的连接，是为了在不打开应用的情况下也能启动：开机后、通过磁贴、通过始终开启的 VPN、按需连接，或从“设置”应用启动。在桌面端，应用重新启动后，`restart` 需要用到它。
- 设置中不包含服务器，但包含 `ConfigOptions`，其中有 `proxyPassword`。
- 在 iOS 上，sing-box 会在 App Group 的同一文件夹中保留一份自己的配置副本。
- 在 Android 上，配置通过内存传给核心，不会为此写入文件。
- 桌面端也是如此，只有一个例外：当核心通过 VPN 模式的管理员提示启动时，配置会写入数据文件夹下 `run` 文件夹中的一个私有文件。核心运行后，该文件会立即删除。
- 在桌面端，数据文件夹没有被排除在备份之外。

### 1.x 版本中的 Issue #7

Android 上的 1.x 版本会把包含凭据的配置写入应用的外部存储文件夹，其他软件可以在那里读取它们。2.0 版不使用该文件夹。首次调用 `initialize` 时，会删除 1.x 留在那里的文件：`active_config.json`、`singbox_config.json` 和 `ping_*.json`。如果你的应用曾在你不信任的设备上使用过，请考虑为服务器更换凭据。

### 建议

- 不要把链接、JSON 形式的服务器配置或核心配置写入日志，它们包含凭据。在 `info` 和 `debug` 级别下，核心日志还可能显示访问过的地址。
- 在桌面端使用 VPN 模式时，请把 `ipv6Mode` 设为 `Ipv6Mode.preferIpv4`。使用默认值时，IPv6 流量可能绕过隧道，泄漏用户的真实地址。见[第 15 节](#configuration-options)中的表格。
- 使用 `allowLan` 时，请设置用户名和密码。在桌面端的代理模式下，还需要设置 `systemProxy: false`。
- 请谨慎对待带有 `insecure=1` 的链接。它们会关闭用于防范假冒服务器的检查。
- 设备上的每个应用都可以使用本地端口。如果这会带来问题，请设置用户名和密码；桌面端同样有上述限制。

<a id="troubleshooting"></a>
## 21. 故障排查

**某个链接在 sing-box 上可用，但 Xray 报告不再支持跳过证书验证。**
该链接带有 `insecure=1`。Xray 已移除此功能。请使用 sing-box，或在链接中添加证书哈希（`pcs`）；如果证书有效，也可以去掉 `insecure`。

**在 1.x 中可用的服务器现在返回 `unsupported`。**
当前版本的核心去掉了一些功能。Xray 不再提供 HTTP/2 和 QUIC 传输方式，并且拒绝以不加密的 VLESS 连接公网地址。请针对两个核心分别输出 `unsupportedReason`，见[第 9 节](#protocol-support)。

**Android 上出现 `core_missing`，但文件已在项目中。**
- `libsingbox.so` 必须位于 `jniLibs/<abi>`，并且 `useLegacyPackaging` 必须为 `true`。
- 设备的处理器架构必须有对应的已构建核心。
- 1.x 的 `libxray.aar` 接口不同，会被视为缺失。请重新构建。
- sing-box 在 VPN 模式下还需要 `libxray.aar`。

**iOS 上出现 `core_missing`。**
应用中没有所选核心对应的扩展。请检查扩展是否已嵌入 Runner，以及其 target 是否设置了 `V2RAY_BOX_ENGINE`。

**iOS 上 `initialize` 失败，消息与 App Group 有关。**
Runner 或其描述文件（provisioning profile）中没有该组，或者应用不知道组名。见[第 5 节](#ios-setup)的第 5 步和第 6 步。

**iOS 上连接开始后失败，消息与 App Group 有关。**
扩展没有该组。请检查扩展 target 的 entitlements。

**iOS 应用或其扩展崩溃，并显示 `cgo callback before cgo call`。**
两个核心被链接到了同一个程序中。请为每个核心使用单独的扩展。如果把 `Libbox` 链接到了 Runner，就不要在其中链接 `LibXray`。

**连接失败，消息提示路由选项需要 Geo 数据。**
请先调用 `geoAssets.update()`，见[第 17 节](#geo-data)。

**使用 `directRegion` 或 `blockAds` 时，sing-box 首次无法启动。**
sing-box 必须通过第一台服务器下载所需的列表。如果无法访问该服务器，sing-box 就会停止。请先用另一台服务器连接一次，之后列表就会保存下来。

**状态为 `started`，但打不开任何网页。**
请用 `pingConnected` 检查服务器。`started` 表示核心正在运行，并不表示服务器有响应。然后把 `logLevel` 设为 `LogLevel.info` 并查看日志。

**在 Android 上使用自己的 sing-box JSON 时，DNS 不工作。**
见[第 10 节](#raw-json)中的两点说明。

**在 iOS 上，`ping` 对所有 Hysteria2、TUIC 或 WireGuard 服务器都返回 -1。**
没有完成[可选步骤](#ios-aux-core)时，只能进行 TCP 测试，而它无法测试这些服务器。

**Naive 在 Android 上失败。**
默认的 Android 版 sing-box 构建不包含 Naive。

**应用体积过大。**
只内置一个核心，并且只构建所需的处理器架构。大小数据见[第 4 节](#android-setup)和[第 5 节](#ios-setup)。

**在 Android 上，`checkConfigJson` 抛出代码为 `busy` 的错误。**
正在进行使用 Xray 的延迟测试。请在测试结束后重试。

**桌面端出现 `core_missing`。**
请为该平台运行 `dart run v2ray_box:setup`，然后重新构建应用。缺少核心时，构建过程会输出警告。

**`getCoreInfo` 显示某个核心不可用，但它已在应用中。**
该核心无法在这台计算机上运行。请检查处理器架构（`--arch`）。在没有 glibc 的 Linux 系统（例如 Alpine）上，官方 sing-box 无法运行。

**在 macOS 上，VPN 模式抛出 `unsupported`。**
App Sandbox 处于启用状态。请使用代理模式，或关闭沙盒，见[第 6 节](#macos-setup)。

**在桌面端的代理模式下，`connect` 抛出 `unsupported`。**
选项中设置了本地端口的登录信息，同时 `systemProxy` 处于开启状态。请把 `systemProxy` 设为 `false`，或移除登录信息。

**桌面端连接失败，消息提示端口已被占用。**
另一个程序正在使用该端口。请选择其他端口号，或把 `socksPort` 和 `httpPort` 设为 0。

**在桌面端的 VPN 模式下，网站显示了用户的真实 IPv6 地址。**
使用默认选项时，IPv6 可能绕过隧道。请把 `ipv6Mode` 设为 `Ipv6Mode.preferIpv4`，见[第 15 节](#configuration-options)。

**在 Linux 上，Xray 无法以 VPN 模式启动。**
如果消息中提到 systemd-resolved，说明 `resolvectl` 程序缺失或无法工作。请安装 systemd-resolved，或改用 sing-box。

**Linux 上的 VPN 模式失败，且没有出现密码提示。**
请安装包含 `pkexec` 的软件包（`polkit` 或 `policykit-1`）。桌面会话中还需要有负责显示提示的 polkit agent。也可以改用 `setcap`，见[第 6 节](#linux-setup)。

**在 Linux 上，程序不使用代理。**
插件只能为 GNOME 和 KDE 设置系统代理，而且有些程序不遵循该设置。请在程序的设置中填入地址 `127.0.0.1` 和本地端口，或使用 VPN 模式。

**使用国际化域名的服务器无法连接。**
这类域名会按原样传递。请使用以 `xn--` 开头的形式。

<a id="migration"></a>
## 22. 从 1.x 迁移

### 行为变化

- 方法失败时不再返回 `false`。它们返回 `Future<void>`，并抛出 `V2rayBoxException`。
- 不会读取 1.x 的设置。升级后，应用会以默认选项启动一次。
- 端口有变化：`mixedPort` 变为 `socksPort`，Xray 另有 `httpPort`。
- 链接参数 `mux` 和 `mux-max-streams` 会被忽略。请改用 `ConfigOptions.mux`。
- `ConfigOptions` 从下一次连接起生效，`restart` 不再接受链接参数。

### 方法

| 1.x | 2.0 |
|---|---|
| `initialize(notificationStopButtonText:, notificationIconName:)` | `initialize(notification: NotificationOptions(...))` |
| `connect(link, notificationTitle:)` | `connect(link)`，以及 `NotificationOptions.title` |
| `restart(link)` | `restart()`；更换服务器时用 `connect(link)` |
| `setCoreEngine('singbox')`，返回文本的 `getCoreEngine()` | `setCoreEngine(CoreEngine.singbox)`，返回 `CoreEngine` 的 `getCoreEngine()` |
| 返回 map 的 `getCoreInfo()` | `CoreInfo` |
| 使用 map 的 `watchAlerts()`、`watchLogs()`、`watchPingResults()` | `VpnAlert`、`LogEntry`、`PingResult` |
| `parseSubscription(link)` | `fetchSubscription(url)` 或 `Subscription.parse(body)` |
| `parseConfig(link)` | `ProxyProfile.parse(link)`；如需由核心检查，请用 `buildConfig` 和 `checkConfigJson` |
| `formatConfig(json)` | `dart:convert` 中的 `JsonEncoder.withIndent` |
| `availablePort()` | 在 `ConfigOptions` 中将端口设为 0 |
| `getPlatformVersion`、`proxyDisplayType`、`setLocale`、`generateSubscriptionLink`、`setClashMode` | 已移除 |

以下方法仍可使用，但已弃用：

| 已弃用 | 改用 |
|---|---|
| `generateConfig(link)` | `buildConfig([ProxyProfile.parse(link)])` |
| `parseConfigLink(link)` | `ProxyProfile.parse(link)` |
| `isValidConfigLink(link)` | `ProxyProfile.tryParse(link) != null` |
| `formatBytes(bytes)` | `VpnStats.formatBytes(bytes)` |
| `setPingTestUrl`、`getPingTestUrl` | `ConfigOptions.connectionTestUrl` |
| `setDebugMode`、`getDebugMode` | `ConfigOptions.logLevel` |
| `setNotificationTitle`、`setNotificationStopButtonText`、`setNotificationIcon` | `setNotificationOptions` |

`parseConfigLink` 现在返回 `ProxyProfile`，并会抛出 `FormatException`。

### 模型

| 1.x | 2.0 |
|---|---|
| `VpnConfig`、`VpnConfig.fromLink(link)` | `ProxyProfile`、`ProxyProfile.parse(link)` |
| `VpnConfig.isValidLink(link)` | `ProxyProfile.tryParse(link) != null` |
| `VpnConfig.server` | `ProxyProfile.address` |
| `VpnConfig.protocolDisplayName` | `ProxyProfile.protocol.displayName` |
| `VpnConfig.link` | `ProxyProfile.toLink()` |
| `VpnConfig.id`、`ping`、`isSelected` | 由应用自行保存这些值 |

| 1.x 中的 `ConfigOptions` | 2.0 |
|---|---|
| `blockAds`、`bypassLan` | `routing.blockAds`、`routing.bypassLan` |
| 文本形式的 `logLevel`、`ipv6Mode` | `LogLevel`、`Ipv6Mode` |
| `remoteDnsAddress`、`directDnsAddress` | `dns.remote`、`dns.direct`。后者必须是 IP 地址，不再接受 `local` |
| `enableFakeDns` | `dns.fakeDns` |
| `mixedPort` | `socksPort`，Xray 另有 `httpPort` |
| `mtu`、`strictRoute` | `tun.mtu`（默认 1500，原为 9000）、`tun.strictRoute` |
| `urlTestInterval`，单位为秒 | `connectionTestInterval`，类型为 `Duration` |
| `allowConnectionFromLan` | `allowLan` |
| `setSystemProxy` | `systemProxy` |
| `enableTun` | `setServiceMode` |
| `resolveDestination`、`localDnsPort`、`enableClashApi`、`clashApiPort`、`enableDnsRouting` | 已移除，由插件决定 |

### Android 项目

1. 从清单文件中移除服务 `com.example.v2ray_box.bg.VPNService` 和 `com.example.v2ray_box.bg.ProxyService`。
2. 移除为 1.x 复制的权限和 `usesCleartextTraffic`；如果应用不需要 `QUERY_ALL_PACKAGES`，也一并移除。
3. 用 `dart run v2ray_box:setup android` 重新构建 `libxray.aar` 和 `libsingbox.so`。它取代了你从 `example/scripts/` 复制的脚本，并且默认构建固定的版本。

### iOS 项目

1. 将最低 iOS 版本设为 15.0。
2. 移除旧的扩展 target 和 `PacketTunnelProvider.swift`，它们无法与 2.0 配合使用。按照[第 5 节](#ios-setup)为每个核心创建一个扩展。
3. 从 pod 配置中移除 `Libbox`，包括 Podfile 中创建符号链接的 hook。
4. 将扩展中的键 `AppGroupIdentifier` 替换为应用 `Info.plist` 中的 `V2rayBoxAppGroup`。不再需要 keychain group。
5. 用 `dart run v2ray_box:setup ios` 重新构建 framework。脚本选项 `--apple-tool` 和 `--singbox-apple-dir` 已不存在。

### macOS 项目

1. 移除你放在 `macos/Frameworks/` 中的可执行文件。
2. 运行 `dart run v2ray_box:setup macos`，并提交修改后的 Xcode 项目，见[第 6 节](#macos-setup)。
3. 如果曾为 1.x 添加过 Network Extensions entitlement 和数据包隧道 target，请将其移除。
4. 选择模式。1.x 版本在 macOS 上只有代理模式，代理模式目前仍是桌面端的默认模式。VPN 模式是新增的，会要求输入管理员密码：调用 `setServiceMode(VpnMode.vpn)` 即可使用。

Windows 和 Linux 是 2.0 新增的平台。
