package com.peyvandapp.peyvand

import android.content.Context
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var hotspotReservation: WifiManager.LocalOnlyHotspotReservation? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "peyvand/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getSdkInt" -> result.success(Build.VERSION.SDK_INT)
                    "startLocalOnlyHotspot" -> startHotspot(result)
                    "stopLocalOnlyHotspot" -> {
                        stopHotspotInternal()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** Creates a local-only access point from inside the app (API 26+). */
    private fun startHotspot(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            result.error("unsupported", "startLocalOnlyHotspot needs Android 8+", null)
            return
        }
        if (hotspotReservation != null) {
            result.error("already_running", "hotspot already active", null)
            return
        }
        val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        val handler = Handler(Looper.getMainLooper())
        // consumed exactly once, on the first callback we get
        var answered = false
        try {
            // The 2-arg overload is API 26+ and compiles everywhere; the system
            // picks the SSID/password, which we read back from the reservation.
            wm.startLocalOnlyHotspot(object : WifiManager.LocalOnlyHotspotCallback() {
                override fun onStarted(reservation: WifiManager.LocalOnlyHotspotReservation) {
                    hotspotReservation = reservation
                    if (!answered) {
                        answered = true
                        val (ssid, pass) = readReservationCredentials(reservation)
                        result.success(mapOf("ssid" to ssid, "pass" to pass))
                    }
                }

                override fun onFailed(reason: Int) {
                    if (!answered) {
                        answered = true
                        result.error("hotspot_failed", "callback failed: $reason", null)
                    }
                }
            }, handler)
        } catch (e: Exception) {
            if (!answered) {
                answered = true
                result.error("hotspot_error", e.message ?: e.javaClass.simpleName, null)
            }
        }
    }

    /** SSID/password of the system-generated local AP across API levels. */
    @Suppress("DEPRECATION")
    private fun readReservationCredentials(
        reservation: WifiManager.LocalOnlyHotspotReservation,
    ): Pair<String, String> {
        var ssid = ""
        var pass = ""
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val cfg = reservation.softApConfiguration
                ssid = (cfg.ssid ?: "").trim('"')
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    pass = (cfg.passphrase ?: "")
                }
            }
            if (ssid.isEmpty() || pass.isEmpty()) {
                // API 26..32: legacy WifiConfiguration still carries both values
                val legacy = reservation.wifiConfiguration
                if (ssid.isEmpty()) ssid = (legacy?.SSID ?: "").trim('"')
                if (pass.isEmpty()) pass = (legacy?.preSharedKey ?: "").trim('"')
            }
        } catch (_: Exception) {}
        return ssid to pass
    }

    private fun stopHotspotInternal() {
        try {
            hotspotReservation?.close()
        } catch (_: Exception) {}
        hotspotReservation = null
    }

    override fun onDestroy() {
        stopHotspotInternal()
        super.onDestroy()
    }
}
