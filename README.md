# Android APK 工具箱

面向 Apple Silicon Mac 的 Flutter 桌面应用。APK 签名、签名验证、Walle 多渠道打包和 Keystore 生成各有独立入口。详见[使用文档](使用文档.md)。

## 下载使用

[下载 macOS Apple Silicon 版](https://github.com/finnlian/AndroidApkTools/releases/latest/download/AndroidApkTools-macos-arm64.zip) · [发布记录和校验文件](https://github.com/finnlian/AndroidApkTools/releases)

解压后把完整的 `AndroidApkTools.app` 移到「应用程序」目录。应用可离线使用，无需额外安装 Flutter、JDK、Android SDK 或 Python。当前版本采用本地签名，未经过 Apple 公证，macOS 可能阻止首次打开。请先核对发布页提供的 SHA-256。

GitHub 的 **Code → Download ZIP** 下载的是工程源码，不含预编译的应用、第三方运行库、个人证书或业务 APK。

## 多渠道打包 JSON 示例

[下载 channelConfig.json](https://github.com/finnlian/AndroidApkTools/releases/latest/download/channelConfig.json) · [查看示例文件](examples/channelConfig.json) · [字段说明和输出示例](使用文档.md#多渠道打包)

在「多渠道打包」中选择已通过 v2 签名的 APK、下载的 JSON 文件和输出目录，点击「开始打包」。示例会生成小米、华为、OPPO、vivo 和官网五个渠道包。在「APK 签名」中开启「签名后多渠道打包」也可使用同一份配置。

### 用 `extraInfo` 写入渠道扩展信息

`extraInfo` 是每个渠道可选的 JSON 对象，与 `channel`、`alias` 同级。它可以包含多个自定义键值对，键和值都使用字符串。Walle 会把这些信息写入对应的 APK。如果应用只需要渠道名，可以省略整个 `extraInfo`。

下面的配置为荣耀渠道添加了一个合作方标识。

```json
{
  "channelInfoList": [
    {
      "channel": "honor",
      "alias": "荣耀",
      "extraInfo": {
        "partnerKey": "demo_honor"
      }
    }
  ]
}
```

以 `app-signed.apk` 为输入，输出文件名为 `app-signed_荣耀.apk`。包内的渠道标识是 `honor`。`partnerKey` 是应用自定义的字段，请按业务约定替换示例值 `demo_honor`。

已集成 Walle 的 Android 应用可以直接按键名读取扩展信息。

```kotlin
val channel = WalleChannelReader.getChannel(context) // honor
val partnerKey = WalleChannelReader.get(context, "partnerKey") // demo_honor
```

**安全提示**  任何拿到 APK 的人都能读取这些信息。请勿在 `extraInfo` 中存放密码、私钥或访问令牌。

## 第三方开源许可

点击应用左下角「关于 → 第三方开源许可」可离线查阅，也可查看[第三方许可清单](THIRD_PARTY_NOTICES.md)。在「关于 → 显示工具目录」中可找到 Android 原版声明和 Java 各模块的许可。

[最新发布页](https://github.com/finnlian/AndroidApkTools/releases/latest)同时提供应用、渠道样例、许可清单、校验文件和对应的 Java 源码归档。普通用户只需下载应用 ZIP。构建 Java 运行时请参照归档中的 `doc/building.md` 构建 JDK，再使用本项目的 `scripts/prepare_tools.sh` 生成裁剪版。

## 从源码构建

开发环境为 Apple Silicon Mac、Xcode 和 Flutter macOS 工具链。已在 Flutter 3.35.7、Dart 3.9.2、Xcode 26.6 上验证。

1. 通过 [Android Studio SDK Manager](https://developer.android.com/tools/releases/build-tools) 安装 macOS 版 Android SDK Build Tools 35.0.0。
2. 准备带有 `jlink` 的 macOS arm64 JDK 17，例如 [Amazon Corretto 17](https://docs.aws.amazon.com/corretto/latest/corretto-17-ug/macos-install.html)。
3. 在项目根目录运行以下命令。请根据实际安装位置调整前两个路径。

```bash
BUILD_TOOLS="$HOME/Library/Android/sdk/build-tools/35.0.0"
JDK_HOME="/Library/Java/JavaVirtualMachines/amazon-corretto-17.jdk/Contents/Home"
bash scripts/prepare_tools.sh "$BUILD_TOOLS" "$JDK_HOME"
flutter pub get
flutter build macos --release
```

首次准备会下载 [Walle CLI 1.1.6 官方发布包](https://github.com/Meituan-Dianping/walle/releases/tag/v1.1.6)。如已下载，可将该 JAR 的路径作为第三个参数传给脚本。脚本校验 Walle 和 Build Tools 文件的 SHA-256，裁剪 Java 运行时，再将完整目录移到 `Resources/tools`。后续构建可直接复用。如需更新，请先备份并移走原目录。

构建结果位于 `build/macos/Build/Products/Release/AndroidApkTools.app`。本地构建默认没有 Developer ID 签名或苹果公证。公开分发应用前请核对第三方组件再分发许可，并完成相应的签名和公证。

## 验证和打包

```bash
flutter analyze
APP="$PWD/build/macos/Build/Products/Release/AndroidApkTools.app"
codesign --verify --deep --strict "$APP"
TEST_TOOLS="$APP/Contents/Resources/tools" flutter test
bash scripts/package_macos.sh
```

打包脚本仅处理本地临时签名构建。它会在独立副本上去除调试符号，重新进行本地签名，校验应用并输出 ZIP 和校验文件到 `dist/`。

测试用的 `test/fixtures/unsigned.apk` 仅包含示例 Manifest 和资源表，无业务代码。测试使用临时 JKS，结束后自动清理。环境变量 `TEST_TOOLS` 仅供测试使用。

## 工程结构

- `lib/main.dart` 实现工具导航、操作栏和执行日志。
- `lib/tool_forms.dart` 与 `lib/fields.dart` 提供各工具表单和通用控件。
- `lib/workspace.dart` 管理任务、历史配置和工具间的输入传递。
- `lib/apk_tools.dart` 执行应用内工具，处理签名、验证、渠道配置和文件保护。
- `macos/Runner/MainFlutterWindow.swift` 对接文件面板、访达、用户偏好和钥匙串。
- `scripts/prepare_tools.sh` 在构建前准备应用需要的工具和运行库。

## 内置依赖

Xcode 通过 Copy Bundle Resources 将 `Resources/tools` 整体复制到 `Contents/Resources/tools`，保留可执行权限和相对目录。运行时只从当前应用定位工具，不读取系统 PATH、JAVA_HOME 或 Android SDK 路径，不联网下载。为运行随包子进程及访问用户选择的输出目录，当前 macOS 工程未启用 App Sandbox。

| 组件 | 来源与用途 |
| --- | --- |
| `apksigner.jar` | Android SDK Build Tools 35.0.0，签名和验签 |
| `zipalign`、`lib64/libc++.dylib` | 同一版本的 macOS Build Tools，按 16 KB 对齐未压缩的原生库 |
| `walle-cli-all.jar` | Walle CLI 1.1.6，批量写入渠道信息 |
| `runtime/` | macOS arm64 JDK 17，通过 jlink 裁剪，含 Java、keytool 和运行库 |

Walle 原始声明位于 JAR 内的 `META-INF`。内嵌的 org.json 20080701 另附 [JSON License](licenses/JSON-20080701-LICENSE.txt)。打包时会校验工具文件、Android 原始声明和随包许可。

发布包使用 [Amazon Corretto 17.0.21.1.2](https://github.com/corretto/corretto-17/releases/tag/17.0.21.1.2) 的 macOS arm64 版。对应的 [OpenJDK 源码](https://github.com/corretto/corretto-17/archive/refs/tags/17.0.21.1.2.tar.gz) 按 GPLv2 及适用的 Classpath Exception 等条款提供。运行时裁剪参数见 [scripts/prepare_tools.sh](scripts/prepare_tools.sh)，工具校验值见 [scripts/tools.sha256](scripts/tools.sha256)。渠道工具使用 [Walle 1.1.6](https://github.com/Meituan-Dianping/walle/tree/v1.1.6) 官方发行包。

## 使用声明

**本项目仅供个人学习使用。**

- 仅可处理你有权操作的 APK、证书和密钥。不得擅自修改、重新签名或分发他人应用，不得冒用他人签名身份。
- [内置的第三方组件](https://github.com/finnlian/AndroidApkTools#%E5%86%85%E7%BD%AE%E4%BE%9D%E8%B5%96)适用各自的许可条款。本声明不改变这些许可授予的权利或规定的义务。
- 本工具按现状提供。请在操作前备份原始 APK 和密钥库，妥善保管私钥与密码，并在使用或分发前核验签名。使用者应依法对自己的操作和分发行为负责。
