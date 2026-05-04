# Phase 1 真机验证清单

Phase 1 的代码目标是把原始数据稳定采下来。模拟器没有真实 GPS、加速度计和气压计,所以以下步骤必须在 iPhone 上做。

## 1. 准备

1. 在 Xcode target 里确认 `UIBackgroundModes` 只包含 `location`。
2. 确认 Info 里有定位 Always/WhenInUse 和 Motion 使用说明。
3. 用真机运行 App,走完通知、运动与健身、始终允许位置三项授权。
4. 进入"学习中"页后,看到"正在采集位置、运动与气压"。

## 2. 前台采集冒烟测试

1. 保持 App 在前台 2–3 分钟。
2. 走动一小段距离,上下楼或搭电梯一次更好。
3. 点"导出原始数据"并分享 `all_sensor_events.csv` 到 Mac。
4. 检查 CSV 至少包含 `location` 和 `motion` 行；带气压计的设备还应包含 `altitude` 行。

## 3. 后台采集测试

1. 打开 App 到学习页后锁屏。
2. 步行 10–15 分钟,中途不要手动打开 App。
3. 回到 App 后导出 CSV。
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
   - `visit`: 夜间长停留和白天长停留是否能形成 home/work 锚点。

## 6. 通过标准

- 前台运行时能持续写入 motion/location/altitude 数据。
- 锁屏后仍能采到足够用于离线分析的运动和位置数据。
- App 被系统或用户结束后,SLC/Visit 能在真实移动后恢复位置事件。
- 导出的 CSV 可以直接用 Numbers、Excel、Python 或 Swift Playground 打开分析。
