# 无限制全员格斗 v2.1 · 离线版

这一版把**登录/账号系统整个去掉了**：启动直接进主菜单，没有「选手登记」页，没有密码，没有云端存档——昵称和进度只存在你自己这台设备上。

## 本版改动

- 删除登录场景与账号脚本，`boot` 直接跳主菜单。
- `CloudService` 改成离线兼容层：账号、云存档、改名改密、邮箱绑定、寄卖市场、服务器 AI 生成全部下线。
- **排行榜保留为匿名功能**：不需要账号，也能看全服成绩，也能把自己这一局的成绩报上去（20 秒冷却）。
- 设置页里的「账号改名 / 修改密码」换成一行离线说明；右上角「邮箱」入口移除。
- 版本 2.0 → 2.1（Android versionCode 21）。

## 下载

| 文件 | 平台 | 用法 |
| --- | --- | --- |
| `UnlimitedBrawl-v2.1-macos-arm64.dmg` | macOS（Apple 芯片） | 打开 dmg 拖进「应用程序」；首次启动右键「打开」绕过 Gatekeeper（ad-hoc 签名，未公证） |
| `UnlimitedBrawl-v2.1-macos-arm64.zip` | macOS | 同上，解压出 `.app` |
| `UnlimitedBrawl-v2.1-android-arm64.apk` | Android arm64 | 直接安装；debug 证书签名，装过旧版的会视为同签名覆盖 |
| `UnlimitedBrawl-v2.1-windows-x64.exe` | Windows x64 | 双击即玩（pck 已内嵌） |
| `UnlimitedBrawl-v2.1-ios-xcodeproj.zip` | iOS | 解压后用 Xcode 打开 `ios/UnlimitedBrawl.xcodeproj`，把 Team 换成自己的 Apple ID，选真机 Run |

> iOS 说明：这机器上没有 Apple 签名证书，也缺 iOS 平台组件，所以只能给可编译的 Xcode 工程。工程里 `DEVELOPMENT_TEAM = ABCDE12345` 是占位，必须改。
> 工程里不含 Game Center / 推送等能力，纯单机，个人免费账号 7 天签名即可自用。

## 校验

- macOS 包已实测启动：`GAME BOOTED: entering main menu (offline, no login)`
- APK：`aapt2 dump badging` → `versionCode='21' versionName='2.1'`，`apksigner verify` 通过
- 工程内冒烟测试 `res://tests/support_check.tscn` → ALL PASS

## 已知问题

- 侧边角色名签一字一行竖排（label 宽度不足 + autowrap 按字符断行）。
- 一局回合数波动大（9~38），AOE 高伤卡平衡未调。
- `combat_runner` 的 KO 断言在 4/6~6/6 之间浮动。

完整代码：https://github.com/zzy35150310/unlimited-brawl
