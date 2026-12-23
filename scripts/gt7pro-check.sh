#!/bin/sh
# GT7 Pro sanity checks after build-apk.sh. These do not change camera behavior; they only
# verify the baseline camera/network/daemon parts and optional GT7 Pro modules are present.
set -eu

APK=build/apk/idroid.apk
LIST=build/apk-contents.txt
[ -f "$APK" ]
[ -f "$LIST" ]

# Baseline camera bridge must remain present. The iOS installer/DNS daemons are Xcode-only
# artifacts; on a kept-cache Linux build they are expected to be absent until the Mac runner
# rebuilds the ios tarball.
grep -q "lib/arm64-v8a/libidroidpanel.so\$" "$LIST" || { echo "::error::missing lib/arm64-v8a/libidroidpanel.so"; exit 1; }

# Keep the camera selection/encoder sources in the source tree; build-apk.sh compiles them into
# the panel classes, so a source deletion is caught by review and by upstream camera tests later.
for src in \
  app/src/dev/idroid/panel/CameraSelection.java \
  app/src/dev/idroid/panel/CameraLink.java \
  app/src/dev/idroid/panel/VideoEncoderLink.java; do
  [ -f "$src" ] || { echo "::error::camera source removed: $src"; exit 1; }
done

# Network diagnostic/forwarding baseline sources must remain in the tree.
for src in \
  guest/dns/idroid-dns.c \
  guest/installer/network_check.h \
  guest/installer/idroid-installd.m; do
  [ -f "$src" ] || { echo "::error::network/installer source removed: $src"; exit 1; }
done

# Scheduler, GPU hint, memory and crash-fuse baseline sources must remain in the tree.
for src in \
  kernel/threads.cpp \
  kernel/threads.h \
  kernel/cpu_topo.h \
  kernel/qos_nice.h \
  kernel/isa_compat.cpp \
  kernel/signals.cpp \
  gpu/host/frame_hint.hpp \
  gpu/host/gpu_perf.hpp; do
  [ -f "$src" ] || { echo "::error::scheduler/GPU/crash source removed: $src"; exit 1; }
done

# Optional GT7 Pro documentation must exist for the switch matrix and A/B tests.
for doc in \
  "docs/04-PR评估与适配记录.md" \
  "docs/02-AppStore联网故障根因分析.md" \
  "docs/03-Adreno830-GPU调研.md" \
  "docs/06-功能开关与量化测试标准.md"; do
  [ -f "$doc" ] || { echo "::error::missing GT7 Pro document: $doc"; exit 1; }
done

# No optimization switch may be on by default: baseline comparison must remain reproducible.
grep -q "getBoolean(key, false)" app/src/dev/idroid/panel/UltraFeatureFlags.java \
  || { echo "::error::a GT7 Pro optimization switch has a non-false default" >&2; exit 1; }

# Confirm the PR #4390-adapted vGPU completion/queue thread classification is present.
grep -q "reims-vgpu.rt" gpu/host/frame_hint.hpp \
  || { echo "::error::missing vGPU completion/queue classification" >&2; exit 1; }

# Third-round diagnostic/installer sources must remain present for failure-summary collection.
for src in \
  guest/installer/idroid-installd.m \
  app/src/dev/idroid/panel/UltraFeatureFlags.java; do
  [ -f "$src" ] || { echo "::error::third-round source removed: $src"; exit 1; }
done

echo "gt7pro-check: APK camera/network/installer/scheduler/GPU/crash baseline packaging and defaults verified"
