# 无限制全员格斗 (Unlimited All-Star Brawl)

一个用 **Godot 4** 做的 2D 网梗大乱斗：16 个梗角色、横版格斗、剧情章节、无尽塔、技能树、手搓模组工坊。
v2.1 起改成 **纯离线版：没有账号、没有登录、没有云端存档**，进度只存在本机；只保留一个匿名排行榜（不需要账号也能看全服成绩、也能把自己的成绩报上去）。

## v2.1 更新（2026-12-29）

- **去掉登录/注册系统**：启动直接进主菜单，不再有「选手登记」页。
- 云端存档、账号改名、改密码、邮箱绑定、玩家寄卖市场、服务器 AI 生成 —— 随账号系统一并下线。
- 排行榜保留为**匿名**功能：成绩按昵称上报，不做账号绑定。
- 版本号 2.0 → 2.1（Android versionCode 21）。

## 角色（16）

牢大（冰红茶之神）｜张雪峰（考研名嘴）｜奶蛙（呱呱小绿蛙）｜甲亢哥（震惊）｜来杯好茶（摇一摇）｜臭企鹅（抱石护身）｜大狗叫（一犬当关）｜肥嘟嘟（以肥制胖）｜耄耋（纸筒护法）｜Mj（引路人）｜牛来（牛气冲天）｜胖猫（橘座本座）｜Verity（黄色笑脸）｜四凤小熊猫（诡异音频）｜光头赵老师（球场浪子）｜猪妞（无敌豚鼠）

## 平台与运行

| 平台 | 形态 | 说明 |
| --- | --- | --- |
| macOS（Apple 芯片） | `.dmg` / `.zip` | ad-hoc 签名，首次打开需右键「打开」 |
| Android | `.apk`（arm64-v8a） | 已签名（debug 证书），可直接安装 |
| Windows x64 | `.exe`（内嵌 pck） | 双击即玩 |
| iOS | Xcode 工程（`.zip`） | 需自备 Apple 开发者团队签名，见下 |

## 自己编译

需要 Godot **4.7.x**（4.3 时代的工程，4.7 可直接打开）+ 对应平台导出模板。

```bash
# macOS
godot --headless --path . --export-release "macOS" "build/release/无限制全员格斗.app"

# Android（导出后补签，Godot headless 不会自动签名）
godot --headless --path . --export-release "Android" "build/release/UnlimitedBrawl.apk"
zipalign -f -p 4 build/release/UnlimitedBrawl.apk build/release/aligned.apk
apksigner sign --ks ~/android-sdk/debug.keystore --ks-pass pass:android \
  --ks-key-alias androiddebugkey --key-pass pass:android \
  --out build/release/UnlimitedBrawl.apk build/release/aligned.apk

# iOS：先装 Xcode 的 iOS 平台组件，再用自己的团队 ID
godot --headless --path . --export-release "iOS" "build/release/ios/UnlimitedBrawl.ipa"
open build/release/ios/UnlimitedBrawl.xcodeproj   # 在 Xcode 里把 Team 改成自己的，选真机 Run
```

> iOS 工程里默认写的 `DEVELOPMENT_TEAM = ABCDE12345` 只是占位，必须换成你自己的团队 ID 才能装到手机上。

## 目录

```
autoload/     全局单例：G（输入/流程）、GameDB、SaveMgr（本地存档）、Sfx、CloudService（匿名排行榜）、ModAI
scenes/       场景：boot → main_menu、选人、战斗 arena、剧情、无尽、技能树、工坊
scripts/      fighter（战斗体/AI）、ui（各界面）、core
data/         角色、技能、剧情、竞技场数据（JSON）
assets/       立绘、精灵表、音频、背景、图标
tests/        冒烟测试场景（combat_runner、support_check、countdown_check…）
tools/        构建与数据脚本（含旧版 Supabase 服务端函数，v2.1 已停用）
```

## 测试

```bash
# 战斗回归：致命一击后必须进入 KO 态
godot --headless --path . res://tests/combat_runner.tscn
# 设置面板/入口遮挡
godot --headless --path . res://tests/support_check.tscn
```

## 授权

- 代码：MIT，见 `LICENSE`。
- 角色形象来自公开网络梗与二创素材，仅用于学习交流，**不作商业用途**；相关形象权利归原作者。

## 已知问题

- 侧边角色名签会一字一行竖排（label 宽度不足 + autowrap 按字符断行）。
- 结束回合数波动大（9~38 回合），AOE 高伤卡的平衡还没调。
- `combat_runner` 的 KO 断言偶尔不稳（4/6~6/6 浮动）。
