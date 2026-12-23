# GT7 Pro Ultra Optimization Engine

基线：`tiann/iDroid v0.12.0`（`84de598348e94b9dc246fa59b4b42888b4da8d51`）

目标设备：realme GT7 Pro RMX5010 / SM8750 / Adreno 830 / Android 15。

## 交付内容

- 完整 v0.12.0 源码树，可直接上传私有 GitHub 仓库。
- `patches/gt7pro-v0.12.0.patch`：当前已落地改动的 git 补丁集。
- `.github/workflows/apk.yml`：保留上游 macOS-arm64 + Linux 双 runner 流水线。
- `scripts/gt7pro-check.sh`：打包后相机/网络/守护基线校验与默认开关检查。
- `scripts/gt7pro-build.sh`：本地 Linux 侧构建包装脚本。
- `scripts/gt7pro-diagnose.sh`：真机只读诊断采集脚本。
- `docs/`：调研、App Store 根因、Adreno830 GPU、冲突记录、开关测试、部署指引。

## 强制保护项

- 0.5X / 超广角、广角录像必须保持 v0.12.0 可用状态。
- 所有新增优化默认关闭，便于基线对照。
- 不伪造 APK、不伪造哈希、不索要账号密码。
- 最终 APK 与 SHA-256 由用户私有仓库 Actions 实际生成。

## 文档索引

1. `docs/01-全网调研优化汇总报告.md`
2. `docs/02-AppStore联网故障根因分析.md`
3. `docs/03-Adreno830-GPU调研.md`
4. `docs/04-PR评估与适配记录.md`
5. `docs/conflict-records.md`
6. `docs/06-功能开关与量化测试标准.md`
7. `docs/07-云端编译部署指引.md`
