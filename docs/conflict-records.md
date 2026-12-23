# 冲突适配记录与回退方案

## 1. 基线

- 上游仓库：https://github.com/tiann/iDroid
- 基线标签：`v0.12.0`
- 基线提交：`84de598348e94b9dc246fa59b4b42888b4da8d51`

## 2. 当前工程包内已修改文件

| 文件 | 改动 | 冲突处理 | 回退方式 |
| --- | --- | --- | --- |
| `app/src/dev/idroid/panel/UltraFeatureFlags.java` | 新增私有开关常量与读取/写入方法 | 新文件，不覆盖上游类 | 删除文件并从设置页移除引用。 |
| `app/src/dev/idroid/panel/SettingsActivity.java` | 硬件页新增 GT7 Pro 可选优化分组与辅助方法 | 插在现有权限组后；未改相机/麦克风/音频原有开关 | 关闭所有开关；恢复该文件到基线。 |
| `guest/dns/idroid-dns.c` | AAAA/SVCB/HTTPS 查询返回空 NOERROR；A 记录逻辑保持 | 保留原 A 记录解析、请求名解析、校验和 UDP 服务流程 | 恢复该文件到基线；关闭 DNS 兼容路径。 |
| `kernel/threads.cpp` | 新增可选后台 nice floor | 不改变上游 Interactive/UserInitiated/Utility 映射；仅在开关打开时对后台/维护再降一级 | 不传 `--qos-background-floor`；恢复文件。 |
| `kernel/threads.h` | 暴露后台 floor 开关 | 只新增 extern 声明 | 恢复头文件。 |
| `kernel/main.cpp` | 解析 `--qos-background-floor` | 不影响既有参数顺序与默认行为 | 移除参数解析。 |
| `gpu/host/frame_hint.hpp` | 适配 PR #4390：将 `reims-vgpu.rt` / `reims-vgpu.rt-h` 完成/合并队列线程识别为帧关键 vGPU 线程 | 只调整线程分类；不改 Vulkan 资源生命周期与 fence 等待 | 恢复该文件到基线；关闭 GPU 线程提示相关路径。 |
| `app/src/dev/idroid/panel/UltraFeatureFlags.java` | 第三轮新增 GPU 空闲唤醒、Jetsam 分级、重复崩溃熔断、安装错误摘要开关 | 开关常量独立，默认读取 `false` | 删除新增常量或恢复文件到基线。 |
| `app/src/dev/idroid/panel/SettingsActivity.java` | 第三轮在可选优化分组展示新增开关 | 未改相机、麦克风、音频、网络原有提交路径 | 关闭新增开关；恢复该文件到基线。 |

## 3. 上游指定 PR 待核验记录

> 当前环境 GitHub API/页面受限，以下 PR 尚未读取 diff。上传到可访问环境后逐项补齐。

| PR | 标题/状态 | 改动文件 | 可采纳点 | 冲突与适配 | 结论 |
| --- | --- | --- | --- | --- | --- |
| #3547 | API 403，未读到 diff | 待核验 | 待核验 | 待核验 | 待核验 |
| #3676 | `camera: bridge focus points and exposure compensation to Camera2`；diff 403 | 待核验 | 相机测光/焦点；必须回归 0.5X 录像 | 与相机 AE/AF 区域映射、坐标系、预览流冲突；本次未合入 |
| #3753 | closed，`camera: the phone's lenses, 60 fps, 4K30 and Live Photo in the guest`；diff 403 | 待核验 | 镜头枚举、录像帧率/尺寸 | 可能破坏当前可用录像链路；本次未合入 |
| #3839 | API 403，未读到 diff | 待核验 | 待核验 | 待核验 | 待核验 |
| #3855 | API 403，未读到 diff | 待核验 | 待核验 | 待核验 | 待核验 |
| #3886 | API 403，未读到 diff | 待核验 | 待核验 | 待核验 | 待核验 |
| #4381 | API 403，未读到 diff | 待核验 | 待核验 | 待核验 | 待核验 |
| #4390 | 已合并，`gpu-host: classify no-import vGPU workers and rank fresh non-queue threads in ADPF`；文件 403 | 完成/合并队列线程分类 | 可把无 host-pointer import 路径上的帧关键 worker 纳入 ADPF | 已在 `frame_hint.hpp` 做最小语义适配；需真机核对线程名与占用 |

## 4. Ultra 二创待核验记录

> 给定 Release 链接当前被合规拦截，未读取源码。后续拿到可访问副本后，按网络、GPU、内存、调度四类拆分补丁。

| 来源 | 补丁线索 | 采纳条件 | 拒绝理由 |
| --- | --- | --- | --- |
| Ultra 网络栈 | 待核验 | 可复现 DNS/TCP/TLS/App Store 阶段，且不绕过证书校验 | 关闭 TLS 校验、伪造解析、绕过账号验证一律拒绝。 |
| Ultra Vulkan | 待核验 | 真机 trace 证明减少拷贝/等待/ hang，且不破坏渲染 | 未验证的图形路径删除与私有二进制引用拒绝。 |
| Ultra 内存调度 | 待核验 | 日志证明前台保护、后台回收有效 | 杀前台、绕过 Android LMK、破坏稳定性拒绝。 |

## 5. 回退方案

### 5.1 开关级回退

- App 设置 → 硬件 / GT7 Pro 可选优化：逐项关闭。
- 内核参数：不传 `--qos-background-floor`。
- 关闭后重启来宾系统；必要时重启 App。

### 5.2 文件级回退

```sh
git checkout v0.12.0 -- app/src/dev/idroid/panel/SettingsActivity.java \
  guest/dns/idroid-dns.c kernel/threads.cpp kernel/threads.h kernel/main.cpp
rm -f app/src/dev/idroid/panel/UltraFeatureFlags.java
```

### 5.3 基线包对照

- 保留未打补丁的 v0.12.0 基线 APK。
- 同一场景分别记录帧率、jank、CPU/GPU、内存、温度、崩溃、App Store 连通性、超广角录像结果。
- 若优化包出现相机录像损坏，优先回退相机相关改动，再回退网络/GPU/调度改动。
