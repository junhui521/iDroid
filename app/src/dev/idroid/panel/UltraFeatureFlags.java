// SPDX-License-Identifier: GPL-3.0-or-later
package dev.idroid.panel;

import android.content.Context;
import android.content.SharedPreferences;

/**
 * GT7 Pro / RMX5010 optional optimization switches. Every switch defaults to off so a v0.12.0
 * baseline package keeps the upstream behavior until a toggle is enabled after real-device
 * regression. Persisted in the app private {@code panel} preferences; no global Android setting.
 */
final class UltraFeatureFlags {
    static final String PREFS = "panel";

    // Camera protection and diagnostic switches.
    static final String CAMERA_BRIGHTNESS_GUARD = "gt7_camera_brightness_guard";
    static final String CAMERA_RETRY_BACKOFF = "gt7_camera_retry_backoff";
    static final String CAMERA_LINK_TRACE = "gt7_camera_link_trace";

    // Network diagnostics and optional DNS compatibility.
    static final String NET_DIAGNOSTIC_DETAIL = "gt7_net_diagnostic_detail";
    static final String NET_DNS_AAAA_EMPTY = "gt7_net_dns_aaaa_empty";
    static final String NET_APPSTORE_PROBE = "gt7_net_appstore_probe";

    // Scheduling, GPU, memory and frame pacing.
    static final String QOS_BACKGROUND_FLOOR = "gt7_qos_background_floor";
    static final String GPU_IDLE_RECLAIM = "gt7_gpu_idle_reclaim";
    static final String GPU_CACHE_STATS = "gt7_gpu_cache_stats";
    static final String MEMORY_GUEST_ACCOUNTING = "gt7_memory_guest_accounting";
    static final String MEMORY_LOWMEM_ORDER = "gt7_memory_lowmem_order";
    static final String THERMAL_IDLE_THROTTLE = "gt7_thermal_idle_throttle";
    static final String GPU_IDLE_WAKEUP = "gt7_gpu_idle_wakeup";
    static final String MEMORY_JETSAM_THRESHOLD = "gt7_memory_jetsam_threshold";
    static final String CRASH_FUSE_BREAKER = "gt7_crash_fuse_breaker";
    static final String INSTALLER_ERROR_SUMMARY = "gt7_installer_error_summary";
    static final String FRAME_PACING_METRICS = "gt7_frame_pacing_metrics";

    private UltraFeatureFlags() {}

    static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    static boolean enabled(Context c, String key) {
        return prefs(c).getBoolean(key, false);
    }

    static void set(Context c, String key, boolean value) {
        prefs(c).edit().putBoolean(key, value).apply();
    }
}
