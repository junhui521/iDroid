# Adreno 830 / Turnip GPU 调研与 metal2vulkan 修改逻辑

## 1. 目标硬件与定位

- SoC：Snapdragon 8 Elite（SM8750）
- GPU：Adreno 830
- Android：15
- 兼容层链路：iOS Metal → iDroid GPU bridge / reims-vgpu → metal2vulkan → Vulkan 驱动（系统 Adreno 驱动或 Turnip）。

本次优化只在源码可编译、可回退的层面进行；不引入私有闭源 GPU 二进制，不直接写硬件寄存器绕过驱动。

## 2. 公开资料要点

### 2.1 Adreno / Turnip 通用架构

- Adreno 是 tile-mode 渲染器，支持 GMEM 平铺渲染与 sysmem 直渲。
- 缓存层次：UCHE 服务顶点拾取、纹理 L1、LRZ、storage image；CCU 服务 2D blit 与 sysmem render target。
- 跨 attachment 颜色/深度使用时需要正确 flush/invalidate；复用错误会出现陈旧读或花屏。
- Turnip 有 breadcrumbs、u_trace、GPU devcore 等调试能力，可用于 hang 定位。

### 2.2 Android Vulkan 内存模型

- Android ANB/AHB 图片在创建时可能尚未绑定 gralloc buffer；实际格式、modifier、stride 延迟到绑定阶段确定。
- 不应在 `vkCreateImage` 阶段固定内存布局；swapchain 重建与别名 Image 是常见卡顿/花屏来源。

### 2.3 社区 Adreno 8xx 线索

社区观察到的待验证问题：

- compute 紧跟 tiled render pass 后 GPU hang；
- GPU job 提交路径存在内存/文件句柄泄漏；
- 描述符陈旧读；
- 帧完成检查阻塞 CPU；
- 着色器/绘制调用路径可进一步批处理。

这些线索必须在 GT7 Pro 真机日志与 Vulkan trace 中复现后再改，不能直接照搬社区补丁。

## 3. metal2vulkan / reims-vgpu 优化落点

### 3.1 渲染通道合并

- 目标：合并同附件、同 clear/load/store 状态的相邻 render pass，减少启动/结束开销。
- 风险：颜色/深度 attachment 生命周期、layout transition、resolve 目标不能被误合并。
- 验证：单帧 trace 对比 draw call、pass 数量、帧时间；回归花屏、闪烁、LRZ 错误。

### 3.2 缓冲区拷贝削减

- 目标：复用 staging buffer、描述符集合与临时 Image；避免每帧重复 CPU/GPU 拷贝。
- 风险：异步帧复用导致覆盖前未等待 fence。
- 验证：CPU/GPU 占用、带宽相关卡顿、Image 缓冲驻留。

### 3.3 Fence / 等待逻辑

- 目标：减少 CPU 自旋等待；只在必要点等待；记录 fence 等待耗时。
- 风险：过早释放资源导致驱动使用野指针。
- 验证：帧延迟、CPU 占用、GPU hang、未使用资源释放。

### 3.4 着色器 GPR 与编译卡顿

- 目标：保留 shader pipeline 缓存；统计首次/二次编译停顿；避免重复编译。
- 风险：GPR 占用调整在不同驱动版本上可能降低并行度。
- 验证：首次进入、二次进入同一界面的停顿；GPU 占用与帧率。

### 3.5 命令队列与提交

- 目标：把帧关键提交、完成、显示读取线程放入稳定队列；减少队列间互相抢占与唤醒；避免后台编译线程抢占前台帧线程。
- 落点：`gpu/host/frame_hint.hpp` 的线程分类与 ADPF 会话排序；`reims-vgpu` 完成/合并队列线程名需被识别为帧关键 vGPU 线程。
- 风险：误把后台编译/清理线程归入前台会话，会抬高空载功耗。
- 验证：对比前台拖动时 ADPF 会话线程、CPU 占用、missed refresh、唤醒次数。

### 3.6 DrawCall 与渲染通道

- 目标：减少重复状态切换、冗余 attachment 加载/存储、无变化的全屏重绘；记录每帧 pass 数、draw call 数、staging 拷贝次数。
- 风险：状态合并或 scissor 裁剪错误会造成漏画、叠色、花屏。
- 验证：单帧 Vulkan trace、截图回归、拖动帧率与 CPU/GPU 占用。

### 3.7 着色器缓存与编译抖动

- 目标：保留跨启动管线缓存；首次后台编译不阻塞前台帧；更新 GPU 相关库后再清理旧缓存。
- 风险：缓存命中错误会出现旧 shader 与新管线不匹配；需按驱动/库版本隔离缓存。
- 验证：冷启动、二次进入同界面、更新 GPU 库后的首屏停顿与崩溃计数。

### 3.8 闲置回收与无效唤醒

- 目标：空闲时回收零引用 Image/Surface/临时 staging；保留管线缓存；让完成线程在空闲状态减少轮询和短周期唤醒。
- 风险：正在使用的 Surface 被回收会黑屏/崩溃；过早回收描述符会导致野指针。
- 验证：空闲内存驻留、二次打开同界面重建耗时、空闲 CPU/GPU 占用、唤醒次数、温度。
- 边界：App 层不能强制 GPU 降频或绕过厂商温控；只能减少无效提交、轮询唤醒和冗余拷贝。

## 4. GT7 Pro 设备报告字段

建议在设备/GPU诊断中记录：

- 设备型号、SoC、GPU 名称、Vulkan 驱动版本、API 版本；
- 支持的队列族、width/height limit、max image count；
- 缺失扩展列表；
- 当前渲染模式（GMEM/sysmem）、swapchain 重建次数；
- pipeline/descriptor/Image 缓存命中与驻留；
- GPU hang、ERROR_DEVICE_LOST、devcore 摘要。

## 5. 性能风险点

1. 盲目关闭缓存或提前回收 Image，会导致重复创建/编译，反而更卡。
2. 合并 render pass 错误会破坏颜色/深度内容。
3. 放宽 fence 等待会引入数据竞争。
4. 不同 Adreno 8xx 驱动版本行为不同，所有优化必须带开关并保留基线包。
5. 系统温控降频不由 App 控制；记录温度与帧率，但不承诺绕过厂商温控。
