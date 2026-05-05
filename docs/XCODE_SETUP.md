# Xcode 工程说明

仓库现在已经包含 [`MetroSense.xcodeproj`](../MetroSense.xcodeproj),正常开发时直接打开它即可:

```sh
open MetroSense.xcodeproj
```

不要直接用 Xcode 打开仓库根目录。根目录只是普通文件夹,没有 scheme/target,会导致 Build/Run 按钮不可用。

下面的内容保留为需要重建工程时的参考。

执行环境:**Xcode 15+**(SwiftData 和 `@Observable` 宏都要这个版本起步)。

---

## 1. 新建 iOS App 工程

`File → New → Project... → iOS → App`,然后:

| 字段 | 值 | 说明 |
|---|---|---|
| Product Name | `MetroSense` | 决定 bundle 命名,后续改起来麻烦 |
| Team | 你的 Apple ID | 本地跑模拟器可以先不选 |
| Organization Identifier | `com.<你>` | 比如 `com.zkk` |
| Interface | **SwiftUI** | |
| Language | **Swift** | |
| Storage | **SwiftData** | 让 Xcode 帮你勾上 ModelContainer 模板,我们再覆盖 |
| Include Tests | ✅ | 我们会用到 `MetroSenseTests` target |

保存路径建议**不要**直接选 `metro-sense/`,否则 Xcode 会在仓库根目录生成 `MetroSense.xcodeproj` 和它自己的 `MetroSense/` 源码目录,跟本仓库的 `Sources/` 冲突。

推荐做法二选一:

- **A. 工程放在 `metro-sense/Xcode/` 子目录里**(推荐)。仓库结构变成:
  ```
  metro-sense/
  ├── Sources/...
  ├── Xcode/
  │   ├── MetroSense.xcodeproj
  │   └── MetroSense/             ← Xcode 自动生成,后面要清空
  ```
- **B. 工程放在仓库外**(比如 `~/Developer/MetroSense/`),然后在 Xcode 里把 `Sources/` 作为 folder reference 引用进来。

下面默认用方案 A。

---

## 2. 设置部署目标

工程导航器选中蓝色项目 icon → `MetroSense` target → `General`:

- **Minimum Deployments → iOS 17.0**

不能再低 —— SwiftData 和 `@Observable` 宏都从 iOS 17 起。

---

## 3. 配置 Background Modes

同一个 target → `Signing & Capabilities` → `+ Capability` → `Background Modes`。

只勾选:

- ☑ **Location updates**

**不要**勾以下任何一个:
- ❌ Audio, AirPlay, and Picture in Picture(没场景,App 审核会被问)
- ❌ Background fetch(我们用 SLC + region monitoring 唤醒,不用 fetch)
- ❌ Background processing
- ❌ Voice over IP

参见 `plan.md` §5.2 的备注。

---

## 4. 添加隐私描述 (Privacy Usage Descriptions)

Xcode 15+ 不再自动生成 `Info.plist`,所有 Info 配置走工程设置。

target → `Info` 标签页 → `Custom iOS Target Properties` → `+` 添加以下三条:

| Key | Type | Value |
|---|---|---|
| `Privacy - Location When In Use Usage Description` | String | 定位用于识别你附近的地铁站,只在你接近车站时才采集。 |
| `Privacy - Location Always and When In Use Usage Description` | String | 需要"始终允许",这样在你下楼接近地铁站时 App 才能自动启动。所有定位数据只在本机处理,不会上传。 |
| `Privacy - Motion Usage Description` | String | 地铁里没 GPS,App 用加速度计识别列车移动来数到第几站。运动数据只在本机处理,不会上传。 |

完整 plist XML 见 [`Resources/Info-additions.plist`](../Resources/Info-additions.plist),可直接复制粘贴。

文案心理学说明:每一条都遵循"先讲收益,再讲为什么需要"的格式(plan.md §5.3)。审核员和用户都需要。

---

## 5. 删除 Xcode 自动生成的样板代码

打开 `Xcode/MetroSense/` 目录下,Xcode 帮你生成的:

- `MetroSenseApp.swift` — 我们自己的版本在 [`Sources/App/MetroSenseApp.swift`](../Sources/App/MetroSenseApp.swift),把自动生成的删掉。
- `ContentView.swift` — 用 [`Sources/App/RootView.swift`](../Sources/App/RootView.swift) 替代,删掉。
- `Item.swift` — 默认 SwiftData 示例,我们有 4 个真正的 `@Model`,删掉。

注意:删除时选 **"Move to Trash"**,不要选 "Remove References" —— 后者只是断引用,文件还在磁盘上。

---

## 6. 把 `Sources/` 加进 target

工程导航器右键 `MetroSense` 组 → `Add Files to "MetroSense"...` → 选中仓库根目录的 `Sources` 文件夹 → 勾选项:

- ☑ Copy items if needed —— **不勾**(我们要的是引用,不要复制)
- ☑ Create groups
- ☑ Add to targets: **MetroSense**

确认 `Sources/App/MetroSenseApp.swift` 在 target 里(Inspector 右栏 → Target Membership)。

测试文件单独加:右键 `MetroSenseTests` 组 → `Add Files...` → 选 `Tests/AppStateTests.swift` → Add to targets: **MetroSenseTests**(注意只勾 tests target,不要勾主 App)。

---

## 7. 跑起来

`Cmd + R`。应该看到:

1. 欢迎屏("MetroSense / 不用选车站,不用按开始")
2. 点"开始" → 三步授权页(通知 / 运动 / 位置)
3. 点"完成" → "AI 正在学习你的通勤习惯"

退出 App 重启,应该停留在学习中状态(状态写到 UserDefaults)。

跑测试:`Cmd + U`,`AppStateTests` 9 个用例应该全部通过。

---

## 8. 真机调试(Phase 1 准备)

进 Phase 1 数据采集前要先准备好:

- Apple Developer 账号(免费个人证书也行,7 天有效期)
- 一台 iPhone(模拟器没有真实加速度计、GPS、气压计 —— Phase 1 之后就只能上真机了)
- USB 线 / WiFi 调试

target → `Signing & Capabilities` → 选 Team。Build for device,首次会让你在 iPhone 设置里"信任"开发者。

---

## 常见问题

**Q: Xcode 报 `'@Observable' is only available in iOS 17.0 or newer`**
A: Step 2 没改部署目标。

**Q: 模拟器显示空白屏**
A: 检查 `MetroSenseApp.swift` 是不是只剩我们的版本(Step 5 没删干净的话会有重复 `@main`)。

**Q: 授权页点了"授权"没反应**
A: 模拟器版本太老。或者 Step 4 隐私描述漏了。Console 看一下系统日志会有提示。

**Q: 测试编译失败,`Cannot find 'AppState' in scope`**
A: `AppStateTests.swift` 顶部的 `@testable import MetroSense` 需要主 App target 是 `MetroSense`。如果你用了不同的工程名,改 import。
