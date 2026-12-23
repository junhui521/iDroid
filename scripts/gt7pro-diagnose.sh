#!/bin/sh
# Collect GT7 Pro baseline diagnostics from a device where adb is available.
# Read-only by default; it writes only under the chosen output directory.
# No account passwords, tokens, cookies or keys are captured.
set -eu

OUT=${1:-build/gt7pro-diagnose}
mkdir -p "$OUT"

if ! command -v adb >/dev/null 2>&1; then
  echo "gt7pro-diagnose: adb not found; connect the phone or run this after APK install" >&2
  exit 1
fi

run() {
  name=$1; shift
  adb shell "$@" > "$OUT/$name" 2>&1 || true
}

run props getprop
run kernel "cat /proc/version; echo; uname -a"
run cpuinfo dumpsys cpuinfo
run meminfo dumpsys meminfo
run power dumpsys power
run display dumpsys display
run connectivity "cmd connectivity"
run packages "pm list packages | grep -i idroid || true"

# Activity/frame metrics: jank, missed frames, input latency where the surface reports them.
run activity dumpsys activity activities
run window dumpsys window
run perfetto dumpsys perfetto

# Thermal: vendor paths vary; collect what is readable, without changing limits.
adb shell "cat /sys/class/thermal/thermal_zone*/temp 2>/dev/null || true" > "$OUT/thermal.txt" 2>&1 || true
adb shell "dumpsys thermalservice" > "$OUT/thermalservice.txt" 2>&1 || true

# Network: connectivity state, DNS/connectivity service, route/proxy clues and recent logs.
run netstats dumpsys netstats
adb shell "cmd connectivity dump" > "$OUT/connectivity-dump.txt" 2>&1 || true
adb shell "dumpsys connectivity" > "$OUT/connectivity-dumpsys.txt" 2>&1 || true
adb shell "settings get global http_proxy; settings get global global_http_proxy_host; settings get global global_http_proxy_port" > "$OUT/proxy-state.txt" 2>&1 || true
adb shell "ip route 2>/dev/null || true; ip -6 route 2>/dev/null || true" > "$OUT/routes.txt" 2>&1 || true
adb shell "logcat -d -d | grep -Ei 'dns|getaddrinfo|resolve|connect|tls|ssl|certificate|handshake|proxy|http' || true" > "$OUT/network-log.txt" 2>&1 || true
adb shell "logcat -d -d *:E" > "$OUT/errors.txt" 2>&1 || true
adb shell "logcat -d -d *:W" > "$OUT/warnings.txt" 2>&1 || true

# SIGILL / crash summaries: match guest/iDroid and Android crash markers. Keep PC/LR/insn,
# count repeated crash signatures, and collect installer error summaries without credentials.
adb shell "logcat -d -d | grep -Ei 'SIGILL|SIGSEGV|SIGABRT|bus error|signal [0-9]+|crash|tombstone|installd|exception' || true" > "$OUT/crash-summary.txt" 2>&1 || true
adb shell "logcat -d -d | grep -Ei 'SIGILL|SIGSEGV|SIGABRT|bus error|signal [0-9]+' | sed -E 's/0x[0-9a-fA-F]+/0xADDR/g' | sort | uniq -c | sort -nr" > "$OUT/crash-signature-count.txt" 2>&1 || true
adb shell "logcat -d -d | grep -Ei 'installd|installer|spawn|posix_spawn|EACCES|EAUTH|signature|codesign' || true" > "$OUT/installer-errors.txt" 2>&1 || true
adb shell "ls -l /data/tombstones 2>/dev/null || true" > "$OUT/tombstones-list.txt" 2>&1 || true

# Camera brightness/preview clues: keep sensor/display state, do not expose private metadata.
adb shell "dumpsys media.camera" > "$OUT/camera.txt" 2>&1 || true
adb shell "dumpsys power | grep -Ei 'bright|screen|display|state' || true" > "$OUT/display-brightness.txt" 2>&1 || true

# CPU topology and frequency policy snapshots for scheduler comparison.
adb shell "cat /proc/cpuinfo" > "$OUT/cpuinfo-proc.txt" 2>&1 || true
adb shell "ls /sys/devices/system/cpu/cpu*/cpufreq/policy* 2>/dev/null || true" > "$OUT/cpufreq-list.txt" 2>&1 || true
adb shell "cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq 2>/dev/null || true" > "$OUT/cpufreq-freq.txt" 2>&1 || true

cat > "$OUT/SUMMARY.md" <<'EOF'
# GT7 Pro diagnostic summary

Fill in:
- Device model / build / kernel
- Baseline APK commit
- Active optimization switches
- Camera 0.5X preview / 30s recording / replay result and brightness after open
- Safari, third-party app and App Store connectivity stage
- Measured fps, jank, missed refresh, CPU/GPU load, memory watermark, temperature, crashes

Collected files:
- cpuinfo.txt / cpuinfo-proc.txt / cpufreq-freq.txt: CPU load and topology
- meminfo.txt: guest/host memory watermark
- display.txt / window.txt / activity.txt: frame and surface metrics
- thermal.txt / thermalservice.txt: thermal snapshot
- connectivity.txt / netstats.txt / connectivity-dump.txt: network state
- crash-summary.txt: SIGILL/SIGSEGV/SIGABRT/crash markers
- camera.txt / display-brightness.txt: camera and display brightness clues
- errors.txt / warnings.txt: recent error and warning logs

A/B comparison procedure:
1. Install baseline v0.12.0 with all GT7 Pro switches off, collect this output.
2. Install the optimized APK with switches still off, repeat the same scenarios.
3. Enable switches in order: diagnostics -> network -> scheduler -> GPU -> memory -> thermal -> crash fuse.
4. Keep one package per A/B run so jank, memory, temperature and crash counts can be compared.

Third-round collected files:
- crash-summary.txt / crash-signature-count.txt / tombstones-list.txt: crash stack and repeat count
- installer-errors.txt: installd/spawn/signature error summaries
- connectivity-dump.txt / connectivity-dumpsys.txt / proxy-state.txt / routes.txt: network path state
- network-log.txt: DNS/TCP/TLS/proxy/HTTP clues
EOF
EOF

echo "gt7pro-diagnose: wrote diagnostics to $OUT"
