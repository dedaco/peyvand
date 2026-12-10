package com.peyvandapp.peyvand

import android.content.Context
import android.content.Intent
import android.net.wifi.WifiConfiguration
import android.net.wifi.WifiManager
import android.net.wifi.WifiNetworkSuggestion
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var hotspotReservation: WifiManager.LocalOnlyHotspotReservation? = null

    // the Wi-Fi suggestion we registered for the client auto-join; kept so we
    // can remove exactly ours later (removeAllNetworkSuggestions needs API 31)
    private var wifiSuggestion: WifiNetworkSuggestion? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "peyvand/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getSdkInt" -> result.success(Build.VERSION.SDK_INT)
                    "isWifiEnabled" -> result.success(isWifiEnabled())
                    "openWifiPanel" -> result.success(openWifiPanel())
                    "joinWifiNetwork" -> {
                        val ssid = call.argument<String>("ssid") ?: ""
                        val pass = call.argument<String>("pass") ?: ""
                        result.success(joinWifiNetwork(ssid, pass))
                    }
                    "clearWifiSuggestions" -> result.success(clearWifiSuggestions())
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

    /** Wi-Fi radio state (LocalOnlyHotspot and joining both need it on). */
    private fun isWifiEnabled(): Boolean {
        return try {
            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            wm.isWifiEnabled
        } catch (_: Exception) {
            true
        }
    }

    /** Opens the system Wi-Fi panel (API 29+) or wireless settings. */
    private fun openWifiPanel(): Boolean {
        return try {
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                Intent(Settings.Panel.ACTION_WIFI)
            } else {
                Intent(Settings.ACTION_WIRELESS_SETTINGS)
            }
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (_: Exception) {
            try {
                val fallback = Intent(Settings.ACTION_WIFI_SETTINGS)
                fallback.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(fallback)
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    /**
     * Joins the given network: Wi-Fi suggestions on Android 10+ (system
     * connects when the network is in range) or the classic add/enable API on
     * Android 8..9. An empty pass means an open network.
     */
    private fun joinWifiNetwork(ssid: String, pass: String): Boolean {
        if (ssid.isEmpty()) return false
        return try {
            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val builder = WifiNetworkSuggestion.Builder().setSsid(ssid)
                if (pass.isNotEmpty()) builder.setWpa2Passphrase(pass)
                val suggestion = builder.build()
                val ok = wm.addNetworkSuggestions(arrayListOf(suggestion)) ==
                    WifiManager.STATUS_NETWORK_SUGGESTIONS_SUCCESS
                if (ok) wifiSuggestion = suggestion
                return ok
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                @Suppress("DEPRECATION")
                val cfg = WifiConfiguration()
                cfg.SSID = "\"" + ssid + "\""
                if (pass.isNotEmpty()) cfg.preSharedKey = "\"" + pass + "\""
                val netId = wm.addNetwork(cfg)
                if (netId == -1) {
                    false
                } else {
                    wm.disconnect()
                    wm.enableNetwork(netId, true)
                    wm.reconnect()
                }
            } else {
                false
            }
        } catch (_: Exception) {
            false
        }
    }

    /** Drops our Wi-Fi suggestions (called when a client session ends). */
    private fun clearWifiSuggestions(): Boolean {
        return try {
            val s = wifiSuggestion
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && s != null) {
                val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                wm.removeNetworkSuggestions(arrayListOf(s))
            }
            wifiSuggestion = null
            true
        } catch (_: Exception) {
            false
        }
    }

    override fun onDestroy() {
        stopHotspotInternal()
        super.onDestroy()
    }
}
