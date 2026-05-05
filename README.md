# MetroSense

零配置的智能地铁通勤提醒 App。授权后,App 在背后自动观察 2–3 天的通勤行为,从第 4 天开始在快到下车站时自动推送通知。

> 完整产品方案见 [`plan.md`](./plan.md)。这份 README 只讲怎么把当前仓库跑起来。

---

## 当前进度

**Phase 1(数据采集代码)已接入**:Xcode 工程、CoreLocation Visit / SLC / 高精度定位、CoreMotion 50Hz 运动采样、CMAltimeter 气压采样、SwiftData 原始数据落库、学习页 CSV 导出。

下一步是 Phase 1 真机验证:后台唤醒、连续 2–3 天采集完整性、导出 CSV 离线检查。现场流程见 [`docs/PHASE1_FIELD_TEST.md`](./docs/PHASE1_FIELD_TEST.md)。

---

## 仓库结构

```
metro-sense/
├── plan.md                         # 总体方案
├── README.md                       # 本文件
├── docs/
│   └── XCODE_SETUP.md              # Xcode 工程创建详细步骤
├── MetroSense.xcodeproj            # 直接用 Xcode 打开的工程入口
├── Sources/                        # 全部 Swift 源码
│   ├── App/                        # @main 入口 + 根视图
│   ├── State/                      # 三态状态机
│   ├── Onboarding/                 # 欢迎 / 权限 / 学习中三屏
│   ├── Home/                       # 校准/工作态首页
│   ├── Permissions/                # 通知 + 运动 + 位置授权协调器
│   ├── Sensors/                    # CoreLocation / CoreMotion / CMAltimeter 采集
│   ├── Inference/                  # home/work 与通勤模式提取算法
│   ├── Models/                     # SwiftData @Model 实体
│   ├── Storage/                    # SwiftData ModelContainer 装配
│   ├── Export/                     # 原始传感器 CSV 导出
│   └── Logging/                    # 本地 file logger
├── Resources/
│   └── Info-additions.plist        # 隐私描述 + Background Modes 模板
└── Tests/
    └── AppStateTests.swift         # 状态机单元测试
```

---

## 快速开始

1. **打开工程**

   双击 `MetroSense.xcodeproj`,或在终端运行:

   ```sh
   open MetroSense.xcodeproj
   ```

   不要直接用 Xcode 打开仓库根目录,否则 Xcode 只会把它当普通文件夹,Build/Run 会不可用。

2. **选择运行目标**

   Xcode 顶部选择 `MetroSense` scheme 和一个 iPhone 模拟器,然后 Cmd+R。应该看到欢迎屏 → 授权页 → 学习中页。状态会落到 UserDefaults,重启 App 不会回到欢迎屏。模拟器没有真实运动/气压数据,Phase 1 采集需要真机。

3. **跑测试**

   Cmd+U,`AppStateTests` 应该全绿。

4. **导出原始数据**

   学习页点"导出原始数据"会生成 `all_sensor_events.csv`,同时在 App Sandbox 的 `Application Support/Exports/` 下保留按类型拆分的 CSV。

---

## 隐私边界

- 所有传感器数据只在本机处理。
- 没有任何网络上行;App 也不依赖任何后端服务。
- file logger 写到 App Sandbox 的 Application Support / Logs 目录,卸载 App 即清除。
- 详细策略见 `plan.md` §七 风险与应对。

---

## 许可

[MIT](./LICENSE)
