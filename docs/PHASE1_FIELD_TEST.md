# Phase 1 真机验证清单

Phase 1 的代码目标是把原始数据稳定采下来。模拟器没有真实 GPS、加速度计和气压计,所以以下步骤必须在 iPhone 上做。

## 1. 准备

1. 在 Xcode target 里确认 `UIBackgroundModes` 只包含 `location`。
2. 确认 Info 里有定位 Always/WhenInUse 和 Motion 使用说明。
3. 用真机运行 App,走完通知、运动与健身、始终允许位置三项授权。
4. 进入"学习中"页后,看到"正在采集位置、运动与气压"。
5. 打开"采集数据"面板,确认运动强度、最新位置、存储落盘 3 个核心区域可见。

## 2. 前台采集冒烟测试

1. 保持 App 在前台 2–3 分钟。
2. 走动一小段距离,上下楼或搭电梯一次更好。
3. 打开"采集数据"面板,观察运动强度曲线、最新位置和存储落盘是否实时刷新。
4. 点"导出原始数据"并分享 `all_sensor_events.csv` 到 Mac。
5. 检查 CSV 至少包含 `location` 和 `motion` 行；带气压计的设备还应包含 `altitude` 行。

## 3. 后台采集测试

1. 打开 App 到学习页后锁屏。
2. 步行 10–15 分钟,中途不要手动打开 App。
3. 回到 App 后先看"采集数据"面板的最新时间和 storage 估算,再导出 CSV。
4. 检查锁屏时间段内是否持续出现 `motion` 行,并在移动后出现新的 `location` 行。

## 4. SLC / Visit 唤醒测试

1. 打开 App 到学习页后,从 App Switcher 上划杀掉 App。
2. 携带手机移动至少 500m。
3. 等待系统触发 Significant Location Change 后重新打开 App。
4. 导出 CSV,检查是否有 `location` 行来自后台恢复后的时间段。

## 5. 连续通勤采集

1. 连续 2–3 个工作日正常通勤,不要手动开始或停止任何行程。
2. 每天结束后导出一次 CSV,确认文件大小和记录数量稳定增长。
3. 离线分析时优先检查这些字段:
   - `location`: GPS 丢失前后的经纬度和精度变化。
   - `motion`: 上车、列车移动、停车、下车时的加速度波形。
   - `altitude`: 进站/出站时的相对高度变化。
   - `activity`: 系统的步行/交通分类是否覆盖通勤时段。
   - `visit`: 夜间长停留和白天长停留是否能形成 home/work 锚点。

## 6. 旁路持久化与历史限制

1. 调试期每条原始事件都会同时写入 SwiftData 和 Documents/`MetroSenseDebugData/YYYY-MM-DD/sensor_events.jsonl`。
2. 导出会写到 Documents/`MetroSenseExports/`,其中包括按类型拆分的 CSV、合并 CSV、每日 JSONL 副本和 `storage_summary.json`。
3. `UIFileSharingEnabled` 和 `LSSupportsOpeningDocumentsInPlace` 已开启。若 App UI 无法打开,仍可从 Finder / iOS Files 取出 Documents 下的调试数据。
4. iOS 不允许 App 读取本 App 未采集的历史原始加速度、陀螺仪、气压或定位数据；只能查询系统保留的近期 `CMMotionActivity` 分类。原始数据必须从授权后开始持续记录。

## 7. 通过标准

- 前台运行时能持续写入 motion/location/altitude 数据。
- 锁屏后仍能采到足够用于离线分析的运动和位置数据。
- App 被系统或用户结束后,SLC/Visit 能在真实移动后恢复位置事件。
- 数据面板能快速确认运动、位置和落盘状态；全量类型明细通过 CSV/JSONL 导出确认。
- 导出的 CSV/JSONL 可以直接用 Numbers、Excel、Python 或 Swift Playground 打开分析。
