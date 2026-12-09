package com.peyvandapp.peyvand

import android.content.Context
import android.net.wifi.SoftApConfiguration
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
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                // custom SSID + password so the QR code can carry them
                val ssid = "Peyvand-" + randomToken(4)
                val pass = randomToken(10)
                val config = SoftApConfiguration.Builder()
                    .setSsid(ssid)
                    .setPassphrase(pass, SoftApConfiguration.SECURITY_TYPE_WPA2_PSK)
                    .build()
                wm.startLocalOnlyHotspot(config, handler, object : WifiManager.LocalOnlyHotspotCallback() {
                    override fun onStarted(reservation: WifiManager.LocalOnlyHotspotReservation) {
                        hotspotReservation = reservation
                        if (!answered) {
                            answered = true
                            result.success(mapOf("ssid" to ssid, "pass" to pass))
                        }
                    }

                    override fun onFailed(reason: Int) {
                        if (!answered) {
                            answered = true
                            result.error("hotspot_failed", "callback failed: $reason", null)
                        }
                    }
                })
            } else {
                // API 26..29: system-generated SSID/password, read back from the reservation
                wm.startLocalOnlyHotspot(object : WifiManager.LocalOnlyHotspotCallback() {
                    override fun onStarted(reservation: WifiManager.LocalOnlyHotspotReservation) {
                        hotspotReservation = reservation
                        var ssid = ""
                        var pass = ""
                        try {
                            val cfg = reservation.wifiConfiguration
                            ssid = cfg?.SSID?.trim('"') ?: ""
                            pass = cfg?.preSharedKey?.trim('"') ?: ""
                        } catch (_: Exception) {}
                        if (!answered) {
                            answered = true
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
            }
        } catch (e: Exception) {
            if (!answered) {
                answered = true
                result.error("hotspot_error", e.message ?: e.javaClass.simpleName, null)
            }
        }
    }

    private fun stopHotspotInternal() {
        try {
            hotspotReservation?.close()
        } catch (_: Exception) {}
        hotspotReservation = null
    }

    private fun randomToken(len: Int): String {
        val chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        var out = ""
        val rnd = java.security.SecureRandom()
        for (i in 0 until len) out += chars[rnd.nextInt(chars.length)]
        return out
    }

    override fun onDestroy() {
        stopHotspotInternal()
        super.onDestroy()
    }
}
