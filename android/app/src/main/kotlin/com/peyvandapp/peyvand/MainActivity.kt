package com.peyvandapp.peyvand

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.location.LocationManager
import android.net.MacAddress
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.wifi.WifiConfiguration
import android.net.wifi.WifiManager
import android.net.wifi.WifiNetworkSuggestion
import android.net.wifi.p2p.WifiP2pConfig
import android.net.wifi.p2p.WifiP2pDevice
import android.net.wifi.p2p.WifiP2pDeviceList
import android.net.wifi.p2p.WifiP2pGroup
import android.net.wifi.p2p.WifiP2pInfo
import android.net.wifi.p2p.WifiP2pManager
import android.net.wifi.p2p.WpsInfo
import android.nfc.NdefMessage
import android.nfc.NdefRecord
import android.nfc.NfcAdapter
import android.nfc.NfcManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

class MainActivity : FlutterActivity() {
    private var hotspotReservation: WifiManager.LocalOnlyHotspotReservation? = null

    // the Wi-Fi suggestion we registered for the client auto-join; kept so we
    // can remove exactly ours later (removeAllNetworkSuggestions needs API 31)
    private var wifiSuggestion: WifiNetworkSuggestion? = null

    // Wi-Fi Direct group (the transport ShareIt-class apps use) — fallback for
    // devices whose hotspot/tethering path is blocked by device policy
    private var p2pManager: WifiP2pManager? = null
    private var p2pChannel: WifiP2pManager.Channel? = null
    private var p2pReceiver: BroadcastReceiver? = null
    private var p2pPending: MethodChannel.Result? = null
    private var p2pAnswered = false
    private val p2pHandler = Handler(Looper.getMainLooper())
    private val p2pTimeout = Runnable {
        answerP2p("", "", "p2p_timeout: group did not form within 25s")
    }

    // client-side join of a Wi-Fi Direct group created by the host device —
    // a P2P SSID cannot be joined with network suggestions, the P2P API is
    // the only automatic path
    private var p2pJoinPending: MethodChannel.Result? = null
    private var p2pJoinSsid: String = ""
    private var p2pJoinPass: String = ""
    private var p2pJoinAnswered = false
    private var p2pJoinDiscoverRetries = 0
    private val p2pJoinTimeout = Runnable {
        answerP2pJoin(null, "p2p_join_timeout: no group connection within 35s — enable location service and keep devices close")
    }

    // NFC tap-to-share: the session payload is AES-GCM encrypted before it
    // goes over the air; only a paired build of the app can read it back
    private val nfcMime = "application/vnd.peyvand.session"
    private val nfcKey = SecretKeySpec(
        Base64.decode("sZY5qLRf2sMryib96CTs9FJLlACds1IGEoKACBIunfU=", Base64.DEFAULT),
        "AES",
    )
    private var dartChannel: MethodChannel? = null
    private var nfcPushText: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "peyvand/native")
        dartChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getSdkInt" -> result.success(Build.VERSION.SDK_INT)
                "isWifiEnabled" -> result.success(isWifiEnabled())
                "enableWifi" -> result.success(enableWifi())
                "openWifiPanel" -> result.success(openWifiPanel())
                "isLocationEnabled" -> result.success(isLocationEnabled())
                "scanWifi" -> result.success(scanWifi())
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
                "startWifiDirectGroup" -> startWifiDirect(result)
                "stopWifiDirectGroup" -> {
                    stopWifiDirectInternal()
                    result.success(true)
                }
                "connectP2pDirect" -> connectP2pDirect(
                    call.argument<String>("ssid") ?: "",
                    call.argument<String>("pass") ?: "",
                    result,
                )
                "stopP2pJoin" -> {
                    stopP2pJoinInternal()
                    result.success(true)
                }
                "nfcAvailable" -> result.success(nfcAvailable())
                "nfcSetPayload" -> result.success(nfcSetPayload(call.argument<String>("payload") ?: ""))
                "nfcClearPayload" -> result.success(nfcClearPayload())
                "bindToWifiNetwork" -> result.success(bindToWifiNetwork())
                "unbindWifiNetwork" -> result.success(unbindWifiNetwork())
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

    /**
     * Toggles Wi-Fi on where the OS still allows it (Android 8..9). From
     * Android 10 on, apps targeting API 29+ are forbidden from toggling by
     * the system, so callers guide the user through the panel instead.
     */
    @Suppress("DEPRECATION")
    private fun enableWifi(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) return false
        return try {
            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            if (wm.isWifiEnabled) {
                true
            } else {
                wm.setWifiEnabled(true)
            }
        } catch (_: Exception) {
            false
        }
    }

    /** Whether the system-wide location service is on (needed for the AP
     *  reservation and Wi-Fi scans on most devices, even with permissions). */
    private fun isLocationEnabled(): Boolean {
        return try {
            val lm = applicationContext.getSystemService(Context.LOCATION_SERVICE) as LocationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                lm.isLocationEnabled
            } else {
                lm.isProviderEnabled(LocationManager.GPS_PROVIDER) ||
                    lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
            }
        } catch (_: Exception) {
            true
        }
    }

    /**
     * Triggers a scan (throttled by the system to ~4/2min) and returns the
     * cached results as [{ssid, level}] sorted by signal, deduped by SSID.
     * Needs nearby-devices (13+) or location (≤12L) permission; an empty
     * list means "no results / not permitted".
     */
    @Suppress("DEPRECATION")
    private fun scanWifi(): ArrayList<HashMap<String, Any>> {
        val out = ArrayList<HashMap<String, Any>>()
        return try {
            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            try {
                wm.startScan()
            } catch (_: Exception) {}
            val seen = HashSet<String>()
            for (r in wm.scanResults) {
                val ssid = (r.SSID ?: "") // public field, not getSsid()
                if (ssid.isEmpty() || !seen.add(ssid)) continue
                val m = HashMap<String, Any>()
                m["ssid"] = ssid
                m["level"] = r.level
                out.add(m)
            }
            out.sortByDescending { it["level"] as Int }
            out
        } catch (_: Exception) {
            out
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

    /**
     * Creates a Wi-Fi Direct group with this device as Group Owner — the same
     * transport ShareIt-class apps use. Works on devices where the hotspot/
     * tethering path is blocked (Samsung/One UI ties it to an active SIM/data
     * plan). Android 9+: we pick the SSID/passphrase ourselves so the QR
     * always carries credentials; 8.1..8.x: read the system-generated ones.
     * The answer arrives from the connection broadcast / group-info poll.
     */
    private fun startWifiDirect(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O_MR1) {
            result.error("unsupported", "wifi-direct needs Android 8.1+", null)
            return
        }
        if (p2pPending != null) {
            result.error("already_running", "wifi-direct group already starting", null)
            return
        }
        val m = try {
            applicationContext.getSystemService(Context.WIFI_P2P_SERVICE) as? WifiP2pManager
        } catch (_: Exception) { null }
        if (m == null) {
            result.error("p2p_init_failed", "WifiP2pManager unavailable", null)
            return
        }
        val ch = try { m.initialize(applicationContext, Looper.getMainLooper(), null) } catch (_: Exception) { null }
        if (ch == null) {
            result.error("p2p_init_failed", "WifiP2pManager.initialize failed", null)
            return
        }
        p2pManager = m
        p2pChannel = ch
        p2pPending = result
        p2pAnswered = false
        registerP2pReceiver()
        // never leave the Dart caller waiting forever
        p2pHandler.postDelayed(p2pTimeout, 25000)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val pass = randomPass()
            val cfg = WifiP2pConfig.Builder()
                .setNetworkName("DIRECT-PV-PEYVAND")
                .setPassphrase(pass)
                .build()
            m.createGroup(ch, cfg, object : WifiP2pManager.ActionListener {
                override fun onSuccess() { pollP2pGroup(6) }
                override fun onFailure(reason: Int) {
                    answerP2p("", "", "p2p_failed: reason $reason")
                }
            })
        } else {
            m.createGroup(ch, object : WifiP2pManager.ActionListener {
                override fun onSuccess() { pollP2pGroup(6) }
                override fun onFailure(reason: Int) {
                    answerP2p("", "", "p2p_failed: reason $reason")
                }
            })
        }
    }

    /** Polls group info a few times until the GO group is up (broadcasts can
     *  be delayed on some OEM builds); the receiver answers too, whichever
     *  path sees the group first wins. */
    private fun pollP2pGroup(attempts: Int) {
        if (attempts <= 0 || p2pAnswered) return
        val m = p2pManager ?: return
        val ch = p2pChannel ?: return
        try {
            m.requestGroupInfo(ch) { g: WifiP2pGroup? ->
                if (p2pAnswered) return@requestGroupInfo
                if (g != null && g.isGroupOwner) {
                    val ssid = g.networkName ?: ""
                    val pass = try { g.passphrase ?: "" } catch (_: Throwable) { "" }
                    answerP2p(ssid, pass, null)
                } else {
                    p2pHandler.postDelayed({ pollP2pGroup(attempts - 1) }, 1500)
                }
            }
        } catch (_: Exception) {}
    }

    /** P2P broadcasts for both roles: host (group formed) and client
     *  (peer discovery / joined the GO group). */
    private fun registerP2pReceiver() {
        if (p2pReceiver != null) return
        val m = p2pManager ?: return
        val ch = p2pChannel ?: return
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                when (intent.action) {
                    WifiP2pManager.WIFI_P2P_PEERS_CHANGED_ACTION -> {
                        if (p2pJoinPending == null || p2pJoinAnswered) return
                        try {
                            m.requestPeers(ch) { peers: WifiP2pDeviceList ->
                                if (p2pJoinAnswered) return@requestPeers
                                val peer = pickGoPeer(peers)
                                if (peer != null) {
                                    tryJoinPeer(m, ch, peer)
                                } else if (p2pJoinDiscoverRetries < 4) {
                                    p2pJoinDiscoverRetries++
                                    p2pHandler.postDelayed({ retryP2pDiscover(m, ch) }, 2500)
                                } else {
                                    answerP2pJoin(null, "p2p_no_peer: group owner not visible — enable location service and keep devices close")
                                }
                            }
                        } catch (_: Exception) {}
                    }
                    WifiP2pManager.WIFI_P2P_CONNECTION_CHANGED_ACTION -> {
                        if (p2pJoinPending != null && !p2pJoinAnswered) {
                            try {
                                m.requestConnectionInfo(ch) { info: WifiP2pInfo ->
                                    if (p2pJoinAnswered) return@requestConnectionInfo
                                    if (info.groupFormed && info.groupOwnerAddress != null) {
                                        answerP2pJoin(info.groupOwnerAddress.hostAddress, null)
                                    }
                                }
                            } catch (_: Exception) {}
                            return
                        }
                        if (p2pAnswered) return
                        try {
                            m.requestGroupInfo(ch) { g: WifiP2pGroup? ->
                                if (p2pAnswered) return@requestGroupInfo
                                if (g != null && g.isGroupOwner) {
                                    val ssid = g.networkName ?: ""
                                    val pass = try { g.passphrase ?: "" } catch (_: Throwable) { "" }
                                    answerP2p(ssid, pass, null)
                                }
                            }
                        } catch (_: Exception) {}
                    }
                }
            }
        }
        val filter = IntentFilter().apply {
            addAction(WifiP2pManager.WIFI_P2P_CONNECTION_CHANGED_ACTION)
            addAction(WifiP2pManager.WIFI_P2P_PEERS_CHANGED_ACTION)
        }
        // system (protected) broadcasts — no RECEIVER_EXPORTED flag needed
        applicationContext.registerReceiver(receiver, filter)
        p2pReceiver = receiver
    }

    /** Picks the group owner out of the peer list: a single peer in range is
     *  unambiguous; otherwise prefer one whose name the QR SSID ends with,
     *  then our own brand, then any available peer. */
    private fun pickGoPeer(peers: WifiP2pDeviceList): WifiP2pDevice? {
        val avail = try {
            peers.deviceList.filter { it.status == WifiP2pDevice.AVAILABLE }
        } catch (_: Exception) {
            return null
        }
        if (avail.size == 1) return avail[0]
        avail.firstOrNull { d ->
            val n = d.deviceName ?: ""
            (p2pJoinSsid.endsWith(n) && n.isNotEmpty()) || n.contains("PEYVAND", ignoreCase = true)
        }?.let { return it }
        return avail.firstOrNull()
    }

    /** Joins the group owner: API 29+ associates with the known group
     *  credentials (no pairing dialogs); older builds use WPS PBC. */
    private fun tryJoinPeer(m: WifiP2pManager, ch: WifiP2pManager.Channel, device: WifiP2pDevice) {
        if (p2pJoinAnswered || device.deviceAddress.isNullOrEmpty()) return
        try {
            val cfg: WifiP2pConfig = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && p2pJoinPass.isNotEmpty()) {
                WifiP2pConfig.Builder()
                    .setDeviceAddress(MacAddress.fromString(device.deviceAddress))
                    .setNetworkName(p2pJoinSsid)
                    .setPassphrase(p2pJoinPass)
                    .build()
            } else {
                @Suppress("DEPRECATION")
                WifiP2pConfig().apply {
                    deviceAddress = device.deviceAddress
                    wps.setup = WpsInfo.PBC
                }
            }
            m.connect(ch, cfg, object : WifiP2pManager.ActionListener {
                override fun onSuccess() { /* CONNECTION_CHANGED follows */ }
                override fun onFailure(reason: Int) {
                    answerP2pJoin(null, "p2p_connect_failed: reason $reason")
                }
            })
        } catch (e: Exception) {
            answerP2pJoin(null, "p2p_connect_error: ${e.message}")
        }
    }

    private fun retryP2pDiscover(m: WifiP2pManager, ch: WifiP2pManager.Channel) {
        if (p2pJoinPending == null || p2pJoinAnswered) return
        try {
            m.discoverPeers(ch, object : WifiP2pManager.ActionListener {
                override fun onSuccess() {}
                override fun onFailure(reason: Int) {}
            })
        } catch (_: Exception) {}
    }

    /** Client-side automatic join of the host's Wi-Fi Direct group. The
     *  answer carries the GO address the server listens on. */
    private fun connectP2pDirect(ssid: String, pass: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O_MR1) {
            result.error("unsupported", "wifi-direct join needs Android 8.1+", null)
            return
        }
        if (p2pJoinPending != null) {
            result.error("already_running", "p2p join already in progress", null)
            return
        }
        val m = try {
            applicationContext.getSystemService(Context.WIFI_P2P_SERVICE) as? WifiP2pManager
        } catch (_: Exception) { null }
        if (m == null) {
            result.error("p2p_init_failed", "WifiP2pManager unavailable", null)
            return
        }
        val ch = try { p2pChannel ?: m.initialize(applicationContext, Looper.getMainLooper(), null) } catch (_: Exception) { null }
        if (ch == null) {
            result.error("p2p_init_failed", "WifiP2pManager.initialize failed", null)
            return
        }
        p2pManager = m
        p2pChannel = ch
        p2pJoinSsid = ssid
        p2pJoinPass = pass
        p2pJoinAnswered = false
        p2pJoinDiscoverRetries = 0
        p2pJoinPending = result
        registerP2pReceiver()
        p2pHandler.removeCallbacks(p2pJoinTimeout)
        p2pHandler.postDelayed(p2pJoinTimeout, 35000)
        // the GO group can take a few seconds to appear in discovery — the
        // first scan starts now and retries cover the warm-up window
        try {
            m.discoverPeers(ch, object : WifiP2pManager.ActionListener {
                override fun onSuccess() {}
                override fun onFailure(reason: Int) {
                    if (!p2pJoinAnswered && p2pJoinDiscoverRetries < 4) {
                        p2pJoinDiscoverRetries++
                        p2pHandler.postDelayed({ retryP2pDiscover(m, ch) }, 2500)
                    } else if (!p2pJoinAnswered) {
                        answerP2pJoin(null, "p2p_discover_failed: reason $reason")
                    }
                }
            })
        } catch (e: Exception) {
            answerP2pJoin(null, "p2p_discover_error: ${e.message}")
        }
    }

    private fun answerP2pJoin(ip: String?, err: String?) {
        if (p2pJoinAnswered) return
        p2pJoinAnswered = true
        p2pHandler.removeCallbacks(p2pJoinTimeout)
        val r = p2pJoinPending
        p2pJoinPending = null
        if (r == null) return
        if (err != null) r.error("p2p_join_failed", err, null) else r.success(mapOf("ip" to (ip ?: "")))
    }

    /** Cancels a still-pending join (never the established group — the
     *  session may still use it). */
    private fun stopP2pJoinInternal() {
        answerP2pJoin(null, null)
        try {
            val m = p2pManager ?: return
            val ch = p2pChannel ?: return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                m.cancelConnect(ch, object : WifiP2pManager.ActionListener {
                    override fun onSuccess() {}
                    override fun onFailure(reason: Int) {}
                })
            }
        } catch (_: Exception) {}
    }

    private fun answerP2p(ssid: String, pass: String, err: String?) {
        if (p2pAnswered) return
        p2pAnswered = true
        p2pHandler.removeCallbacks(p2pTimeout)
        val r = p2pPending
        p2pPending = null
        if (r == null) return
        if (err != null) r.error("p2p_failed", err, null) else r.success(mapOf("ssid" to ssid, "pass" to pass))
    }

    private fun randomPass(): String {
        val chars = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789"
        return (1..12).map { chars.random() }.joinToString("")
    }

    private fun stopWifiDirectInternal() {
        answerP2p("", "", null) // resolves a still-pending start (caller moved on)
        try {
            val r = p2pReceiver
            if (r != null) applicationContext.unregisterReceiver(r)
        } catch (_: Exception) {}
        p2pReceiver = null
        try {
            val m = p2pManager
            val ch = p2pChannel
            if (m != null && ch != null) {
                m.removeGroup(ch, object : WifiP2pManager.ActionListener {
                    override fun onSuccess() {}
                    override fun onFailure(reason: Int) {}
                })
            }
        } catch (_: Exception) {}
        p2pManager = null
        p2pChannel = null
    }

    // ── NFC tap-to-share (Android Beam; removed by Google on Android 14+) ──

    private fun nfcAdapter(): NfcAdapter? = try {
        (applicationContext.getSystemService(Context.NFC_SERVICE) as? NfcManager)?.defaultAdapter
    } catch (_: Exception) {
        null
    }

    /** Beam push works up to Android 13; on 14+ Google removed it and only
     *  the reader side (foreground dispatch) still works. */
    private fun nfcAvailable(): Boolean {
        val ad = nfcAdapter() ?: return false
        return ad.isEnabled && Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE
    }

    @Suppress("DEPRECATION")
    private fun nfcSetPayload(text: String): Boolean {
        if (text.isEmpty()) return false
        val ad = nfcAdapter() ?: return false
        if (!ad.isEnabled) return false
        nfcPushText = text
        return applyNdefPush(text)
    }

    private fun applyNdefPush(text: String): Boolean {
        return try {
            val ad = nfcAdapter() ?: return false
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return false
            val enc = encryptPayload(text)
            val data = (enc ?: text).toByteArray(Charsets.UTF_8)
            val record = NdefRecord(NdefRecord.TNF_MIME_MEDIA, nfcMime.toByteArray(Charsets.UTF_8), ByteArray(0), data)
            val msg = NdefMessage(arrayOf(record, NdefRecord.createApplicationRecord(packageName)))
            // setNdefPushMessage was removed from the SDK in API 35 (Beam
            // retired) — invoke it reflectively on OS builds that still
            // carry it (Android 13-)
            val m = NfcAdapter::class.java.getMethod(
                "setNdefPushMessage",
                NdefMessage::class.java,
                Activity::class.java,
            )
            m.invoke(ad, msg, this)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun nfcClearPayload(): Boolean {
        nfcPushText = null
        return try {
            val ad = nfcAdapter() ?: return true
            val m = NfcAdapter::class.java.getMethod(
                "setNdefPushMessage",
                NdefMessage::class.java,
                Activity::class.java,
            )
            m.invoke(ad, null, this)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun enableNfcDispatch() {
        val ad = nfcAdapter() ?: return
        try {
            val intent = Intent(this, javaClass).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
            val pi = PendingIntent.getActivity(
                this,
                0,
                intent,
                PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val filter = IntentFilter(NfcAdapter.ACTION_NDEF_DISCOVERED)
            filter.addDataType(nfcMime)
            ad.enableForegroundDispatch(this, pi, arrayOf(filter), null)
        } catch (_: Exception) {}
    }

    /** AES-GCM encrypt with the app-pair static key: IV(12) || ciphertext. */
    private fun encryptPayload(plain: String): String? {
        return try {
            val c = Cipher.getInstance("AES/GCM/NoPadding")
            c.init(Cipher.ENCRYPT_MODE, nfcKey)
            val iv = c.iv
            val ct = c.doFinal(plain.toByteArray(Charsets.UTF_8))
            val out = ByteArray(iv.size + ct.size)
            iv.copyInto(out, 0)
            ct.copyInto(out, iv.size)
            Base64.encodeToString(out, Base64.NO_WRAP)
        } catch (_: Exception) {
            null
        }
    }

    private fun decryptPayload(enc: String): String? {
        return try {
            val raw = Base64.decode(enc, Base64.NO_WRAP)
            if (raw.size <= 12) return null
            val iv = raw.copyOfRange(0, 12)
            val ct = raw.copyOfRange(12, raw.size)
            val c = Cipher.getInstance("AES/GCM/NoPadding")
            c.init(Cipher.DECRYPT_MODE, nfcKey, GCMParameterSpec(128, iv))
            String(c.doFinal(ct), Charsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }

    /** Reader side: NDEF beams received while the app is in the foreground. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action != NfcAdapter.ACTION_NDEF_DISCOVERED) return
        try {
            @Suppress("DEPRECATION")
            val raw = intent.getParcelableArrayExtra(NfcAdapter.EXTRA_NDEF_MESSAGES) ?: return
            for (item in raw) {
                val msg = item as? NdefMessage ?: continue
                for (rec in msg.records) {
                    val type = try { String(rec.type, Charsets.UTF_8) } catch (_: Exception) { "" }
                    if (rec.tnf == NdefRecord.TNF_MIME_MEDIA && type == nfcMime) {
                        val text = String(rec.payload, Charsets.UTF_8)
                        // encrypted payloads are the norm; plain text keeps
                        // inter-build tolerance (fallback path)
                        val plain = decryptPayload(text) ?: text
                        dartChannel?.invokeMethod("nfcPayload", mapOf("payload" to plain))
                        return
                    }
                }
            }
        } catch (_: Exception) {}
    }

    override fun onResume() {
        super.onResume()
        enableNfcDispatch()
        // Beam state resets on lifecycle changes — re-assert our payload
        val t = nfcPushText
        if (t != null) applyNdefPush(t)
    }

    override fun onPause() {
        try {
            nfcAdapter()?.disableForegroundDispatch(this)
        } catch (_: Exception) {}
        super.onPause()
    }

    // ── traffic routing: force the process onto the Wi-Fi network so the
    // transfer never leaks through mobile data while on a no-internet AP ──

    private fun bindToWifiNetwork(): Boolean {
        return try {
            val cm = applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            var target: Network? = null
            for (n in cm.allNetworks) {
                val caps = cm.getNetworkCapabilities(n) ?: continue
                if (caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                    target = n
                    break
                }
            }
            target != null && cm.bindProcessToNetwork(target)
        } catch (_: Exception) {
            false
        }
    }

    private fun unbindWifiNetwork(): Boolean {
        return try {
            val cm = applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            cm.bindProcessToNetwork(null)
        } catch (_: Exception) {
            false
        }
    }

    override fun onDestroy() {
        stopHotspotInternal()
        stopWifiDirectInternal()
        nfcClearPayload()
        super.onDestroy()
    }
}
