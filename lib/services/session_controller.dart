import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:android_intent_plus/android_intent.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_log.dart';
import '../core/constants.dart';
import '../core/models.dart';
import '../core/net_utils.dart';
import '../protocol/transfer_client.dart';
import '../protocol/transfer_server.dart';
import 'discovery_service.dart';

enum HostPhase { idle, checking, wifi, waitingWifi, waitingLocation, waitingHotspot, enablingHotspot, hotspot, noNetwork, denied, closed }

enum JoinPhase { idle, checking, offline, wifiOff, waitingNetwork, scanning, connecting, connected, failed }

/// Central orchestrator: hosting, hotspot fallback, joining, transfers,
/// share-intent queue, history and settings. Screens listen to this notifier.
class SessionController extends ChangeNotifier {
  SessionController._internal() {
    // initialization happens in bootstrap() so plugin calls run after
    // WidgetsFlutterBinding.ensureInitialized()
  }

  static final SessionController I = SessionController._internal();

  bool get isAndroid => Platform.isAndroid;
  bool get isDesktop => Platform.isWindows;

  // ── settings ──
  String deviceName = 'دستگاه من';
  ThemeMode themeMode = ThemeMode.system;
  bool autoSave = true;
  bool onboarded = false;
  List<HistoryEntry> history = [];

  // ── messages ──
  final List<ScenarioMsg> feed = <ScenarioMsg>[];
  ScenarioMsg? lastSnack;

  // ── hosting ──
  HostPhase hostPhase = HostPhase.idle;
  TransferServer? server;
  int serverPort = 0;
  String advertiseIp = '';
  bool hotspotMode = false;
  String hotspotSsidInput = '';
  String hotspotPassInput = '';
  final List<PeerInfo> peers = <PeerInfo>[];
  final List<TransferTask> tasks = <TransferTask>[];
  final List<ReceivedFile> received = <ReceivedFile>[];
  Timer? _pollTimer;
  Timer? _idleTimer;
  DateTime? _idleSince;
  bool _idleWarned = false;

  // ── joining ──
  JoinPhase joinPhase = JoinPhase.idle;
  TransferClient? client;
  QrPayload? pendingPayload;
  String? joinError;
  List<SharedFile> remoteShared = <SharedFile>[];

  // live AP-search feedback while auto-joining the host's hotspot
  bool joinApFound = false;
  int joinApLevel = 0; // RSSI (dBm), 0 = unknown

  // ── share-intent queue ──
  final List<String> shareQueue = <String>[];

  final DiscoveryService discovery = DiscoveryService();

  // ── native helpers & storage state ──
  static const MethodChannel _native = MethodChannel('peyvand/native');
  int? _sdkInt;

  /// true when received files land in the public Download/Peyvand folder
  bool storageOnPublicDir = false;

  /// actual folder used for received files (shown in the UI)
  String receiveDirPath = '';

  /// hotspot was started by the app itself (LocalOnlyHotspot)
  bool hotspotAuto = false;

  /// last failure reason reported by the native hotspot callback
  String hotspotLastError = '';

  /// which AP mechanism won: 'hotspot' (LocalOnlyHotspot), 'wifidirect'
  /// (P2P group — the ShareIt-style transport) or 'manual' (system hotspot
  /// the user switched on). Shown in the QR card so the user knows the mode.
  String apMechanism = '';

  /// NFC Beam push is active for the current host session (device supports
  /// it, adapter on, OS below 14). Drives the NFC hint in the QR card.
  bool nfcReady = false;

  // ── throttled notifications ──
  bool _dirty = false;
  Timer? _notifyTimer;

  void _mark() {
    _dirty = true;
    _notifyTimer ??= Timer(const Duration(milliseconds: 90), () {
      _notifyTimer = null;
      if (_dirty) {
        _dirty = false;
        notifyListeners();
      }
    });
  }

  void notifyNow() {
    _notifyTimer?.cancel();
    _notifyTimer = null;
    _dirty = false;
    notifyListeners();
  }

  void snack(String text, {MsgLevel level = MsgLevel.info}) {
    final m = ScenarioMsg(level: level, text: text);
    feed.add(m);
    if (feed.length > 60) feed.removeAt(0);
    lastSnack = m;
    notifyNow();
  }

  // ─────────────────────────── bootstrap ───────────────────────────

  bool _booted = false;

  Future<void> bootstrap() async {
    if (_booted) return;
    _booted = true;
    _native.setMethodCallHandler(_onNativeCall);
    await _loadSettings();
    if (Platform.isAndroid) {
      AppLog.i('BOOT', 'android start — sdk=${await sdkInt} os=${Platform.operatingSystemVersion}');
      _initShareIntent();
    }
    try {
      Connectivity().onConnectivityChanged.listen((List<ConnectivityResult> _) => _mark());
    } catch (_) {}
  }

  // ─────────────────────────── settings ───────────────────────────

  Future<void> _loadSettings() async {
    try {
      final sp = await SharedPreferences.getInstance();
      deviceName = sp.getString('pv-name') ?? NetUtils.hostName();
      themeMode = _themeFrom(sp.getString('pv-theme') ?? 'system');
      autoSave = sp.getBool('pv-autosave') ?? true;
      onboarded = sp.getBool('pv-onboarded') ?? false;
      final h = sp.getString('pv-hist');
      if (h != null) {
        final list = jsonDecode(h);
        if (list is List) {
          history = list
              .map((e) => HistoryEntry.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
        }
      }
      final r = sp.getString('pv-received');
      if (r != null) {
        final list = jsonDecode(r);
        if (list is List) {
          received.addAll(list
              .whereType<Map>()
              .map((e) => ReceivedFile.fromJson(Map<String, dynamic>.from(e)))
              .toList());
        }
      }
    } catch (_) {
      deviceName = NetUtils.hostName();
    }
  }

  ThemeMode _themeFrom(String s) {
    switch (s) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  String get _themeKey {
    switch (themeMode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      default:
        return 'system';
    }
  }

  Future<void> saveSettings() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('pv-name', deviceName);
      await sp.setString('pv-theme', _themeKey);
      await sp.setBool('pv-autosave', autoSave);
    } catch (_) {}
  }

  void setDeviceName(String v) {
    deviceName = v.trim().isEmpty ? NetUtils.hostName() : v.trim();
    saveSettings();
    snack('نام دستگاه ذخیره شد', level: MsgLevel.success);
    notifyNow();
  }

  void setThemeMode(ThemeMode m) {
    themeMode = m;
    saveSettings();
    notifyNow();
  }

  void setAutoSave(bool v) {
    autoSave = v;
    saveSettings();
    notifyNow();
  }

  Future<void> completeOnboarding() async {
    onboarded = true;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('pv-onboarded', true);
    } catch (_) {}
    notifyNow();
  }

  // ─────────────────────────── permissions ───────────────────────────

  /// Current grant state of the runtime permissions the app uses
  /// (keys: camera / network / storage / notifications).
  Future<Map<String, bool>> permissionAudit() async {
    if (!Platform.isAndroid) {
      return const {'camera': true, 'network': true, 'storage': true, 'notifications': true};
    }
    try {
      final sdk = await sdkInt;
      return {
        'camera': await Permission.camera.isGranted,
        'network': sdk >= 33
            ? await Permission.nearbyWifiDevices.isGranted
            : await Permission.locationWhenInUse.isGranted,
        'storage': sdk >= 30
            ? await Permission.manageExternalStorage.isGranted
            : await Permission.storage.isGranted,
        'notifications': sdk >= 33 ? await Permission.notification.isGranted : true,
      };
    } catch (_) {
      return const {'camera': false, 'network': false, 'storage': false, 'notifications': false};
    }
  }

  /// Requests every permission once, in a sensible order: camera first
  /// (least intrusive), then notifications and nearby-devices, and the
  /// storage page last (it jumps to system settings on Android 11+).
  Future<Map<String, bool>> requestAllPermissions() async {
    if (!Platform.isAndroid) return permissionAudit();
    final sdk = await sdkInt;
    Future<void> tryReq(Future<PermissionStatus> Function() f) async {
      try {
        await f();
      } catch (_) {}
    }

    await tryReq(() => Permission.camera.request());
    if (sdk >= 33) {
      await tryReq(() => Permission.notification.request());
      await tryReq(() => Permission.nearbyWifiDevices.request());
    } else {
      await tryReq(() => Permission.locationWhenInUse.request());
    }
    if (sdk >= 30) {
      await tryReq(() => Permission.manageExternalStorage.request());
    } else {
      await tryReq(() => Permission.storage.request());
    }
    return permissionAudit();
  }

  /// Requests a single permission by onboarding key.
  Future<void> requestPermission(String key) async {
    if (!Platform.isAndroid) return;
    final sdk = await sdkInt;
    try {
      switch (key) {
        case 'camera':
          await Permission.camera.request();
          break;
        case 'network':
          await (sdk >= 33 ? Permission.nearbyWifiDevices : Permission.locationWhenInUse).request();
          break;
        case 'storage':
          await (sdk >= 30 ? Permission.manageExternalStorage : Permission.storage).request();
          break;
        case 'notifications':
          if (sdk >= 33) await Permission.notification.request();
          break;
      }
    } catch (_) {}
  }

  // ─────────────────────────── storage ───────────────────────────

  /// Android SDK version (0 when unavailable / not Android).
  Future<int> get sdkInt async {
    final cached = _sdkInt;
    if (cached != null) return cached;
    var v = 0;
    if (Platform.isAndroid) {
      try {
        v = await _native.invokeMethod<int>('getSdkInt') ?? 0;
      } catch (_) {
        v = 0;
      }
    }
    _sdkInt = v;
    return v;
  }

  // ─────────────────────────── native Wi-Fi helpers ───────────────────────────

  /// Wi-Fi radio state. We cannot toggle it ourselves (targetSdk 29+), so
  /// callers guide the user through the system panel instead.
  Future<bool> wifiEnabled() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _native.invokeMethod<bool>('isWifiEnabled') ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Toggles Wi-Fi on where the OS allows it (Android 8..9). On Android 10+
  /// every app targeting API 29+ is forbidden from toggling by the system —
  /// this returns false there and the caller guides the user via the panel.
  Future<bool> tryEnableWifi() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _native.invokeMethod<bool>('enableWifi') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// System-wide location service state (the AP reservation and Wi-Fi scans
  /// need it on most devices even when permissions are granted).
  Future<bool> locationServiceOn() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _native.invokeMethod<bool>('isLocationEnabled') ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Waits until the system location service is switched on.
  Future<bool> waitForLocationService({Duration timeout = AppConst.wifiPanelWait}) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      if (await locationServiceOn()) return true;
    }
    return false;
  }

  /// Nearby Wi-Fi networks ([{ssid, level}], sorted by signal). The system
  /// caches scan results and throttles triggers; empty list = none/not-permitted.
  Future<List<Map<String, dynamic>>> scanWifi() async {
    if (!Platform.isAndroid) return <Map<String, dynamic>>[];
    try {
      final res = await _native.invokeListMethod<Map<Object?, Object?>>('scanWifi');
      return res
              ?.map((m) => {
                    'ssid': m['ssid']?.toString() ?? '',
                    'level': (m['level'] as num?)?.toInt() ?? 0,
                  })
              .toList() ??
          <Map<String, dynamic>>[];
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  /// Opens the system Wi-Fi panel (Android 10+) or wireless settings so the
  /// user can switch Wi-Fi on without leaving the app. Returns false when no
  /// system surface could be opened.
  Future<bool> openWifiPanel() async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await _native.invokeMethod<bool>('openWifiPanel') ?? false;
      if (ok) return true;
    } catch (_) {}
    try {
      const AndroidIntent(action: 'android.settings.WIRELESS_SETTINGS').launch();
    } catch (_) {}
    return false;
  }

  /// Registers the host's network for automatic join (Wi-Fi suggestions on
  /// Android 10+, classic add/enable on Android 8..9). The system decides
  /// when to actually connect — callers poll for a LAN IP afterwards.
  Future<bool> joinWifiNetwork(String ssid, String pass) async {
    if (!Platform.isAndroid || ssid.isEmpty) return false;
    try {
      return await _native.invokeMethod<bool>('joinWifiNetwork', {'ssid': ssid, 'pass': pass}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Drops our Wi-Fi suggestions when a client session ends.
  Future<void> clearWifiSuggestions() async {
    if (!Platform.isAndroid) return;
    try {
      await _native.invokeMethod('clearWifiSuggestions');
    } catch (_) {}
  }

  /// Fire-and-forget AP search: updates joinApFound/joinApLevel so the join
  /// screen can show whether the host's hotspot is actually in range.
  Future<void> _scanForAp(String ssid) async {
    if (ssid.isEmpty) return;
    try {
      final nets = await scanWifi();
      final hit = nets.firstWhere(
        (n) => (n['ssid'] as String) == ssid,
        orElse: () => <String, dynamic>{},
      );
      if (hit.isNotEmpty) {
        joinApFound = true;
        joinApLevel = (hit['level'] as int?) ?? 0;
        _mark();
      } else if (joinApFound) {
        joinApFound = false;
        joinApLevel = 0;
        _mark();
      }
    } catch (_) {}
  }

  /// Waits until Wi-Fi is switched on (user action in the system panel).
  Future<bool> waitForWifi({Duration timeout = AppConst.wifiPanelWait}) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      if (await wifiEnabled()) return true;
    }
    return false;
  }

  /// Android 10 and below need WRITE_EXTERNAL_STORAGE, Android 11+ needs the
  /// "All files access" special permission to write into the public Download
  /// folder with plain file APIs.
  Future<bool> ensureStorageAccess() async {
    if (!Platform.isAndroid) return true;
    try {
      final sdk = await sdkInt;
      if (sdk >= 30) {
        if (await Permission.manageExternalStorage.isGranted) return true;
        final st = await Permission.manageExternalStorage.request();
        return st.isGranted;
      }
      if (await Permission.storage.isGranted) return true;
      final st = await Permission.storage.request();
      return st.isGranted;
    } catch (_) {
      return false;
    }
  }

  Future<String> _receivedDir() async {
    Directory base;
    if (Platform.isWindows) {
      try {
        base = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
      } catch (_) {
        base = await getApplicationDocumentsDirectory();
      }
    } else if (Platform.isAndroid) {
      // first choice: a user-visible folder inside the public Downloads
      final ok = await ensureStorageAccess();
      if (ok) {
        final pub = Directory('/storage/emulated/0/Download/Peyvand');
        try {
          if (!await pub.exists()) await pub.create(recursive: true);
          // verify we can really write here (scoped-storage quirks)
          final probe = File('${pub.path}${Platform.pathSeparator}.peyvand-check');
          await probe.writeAsString('ok');
          try {
            await probe.delete();
          } catch (_) {}
          storageOnPublicDir = true;
          receiveDirPath = pub.path;
          return pub.path;
        } catch (_) {}
      }
      // fallback: app-private storage (invisible to file managers)
      try {
        base = await getApplicationDocumentsDirectory();
      } catch (_) {
        base = await getApplicationSupportDirectory();
      }
      final dir = Directory('${base.path}${Platform.pathSeparator}Peyvand');
      try {
        if (!await dir.exists()) await dir.create(recursive: true);
      } catch (_) {}
      storageOnPublicDir = false;
      receiveDirPath = dir.path;
      return dir.path;
    } else {
      base = await getApplicationDocumentsDirectory();
    }
    final dir = Directory('${base.path}${Platform.pathSeparator}Peyvand');
    try {
      if (!await dir.exists()) await dir.create(recursive: true);
    } catch (_) {}
    receiveDirPath = dir.path;
    storageOnPublicDir = Platform.isWindows;
    return dir.path;
  }

  /// Appends a completed download to the on-screen list and persists it
  /// (keeps the last 300 entries).
  Future<void> _recordReceived(ReceivedFile f) async {
    received.add(f);
    if (received.length > 300) received.removeAt(0);
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('pv-received', jsonEncode(received.map((x) => x.toJson()).toList()));
    } catch (_) {}
    final where = storageOnPublicDir ? ' (Download/Peyvand)' : '';
    AppLog.i('XFER', 'received "${f.name}" (${f.size} bytes)');
    snack('${f.name} دریافت شد$where', level: MsgLevel.success);
    notifyNow();
  }

  /// Copies a received file's full path to the clipboard.
  void copyReceivedPath(ReceivedFile f) {
    Clipboard.setData(ClipboardData(text: f.path));
    snack('مسیر فایل کپی شد');
    notifyNow();
  }

  // ─────────────────────────── hosting ───────────────────────────

  void _resetHostData() {
    server = null;
    peers.clear();
    tasks.clear();
    hotspotMode = false;
    apMechanism = '';
  }

  /// Role-aware permission gate — the home screen calls it when the user
  /// picks a mode. Host: nearby/location (for the AP) + notifications; join
  /// additionally needs the camera for the QR scanner. Non-blocking: the
  /// flows re-request contextually if something is still denied.
  Future<void> ensureRolePermissions({required bool host}) async {
    if (!Platform.isAndroid) return;
    AppLog.i('PERM', 'role=${host ? 'host' : 'join'} gate start');
    final missing = <String>[];
    // nearby-devices (13+) or location (≤12L): building the AP + Wi-Fi scans
    bool network = true;
    try {
      final sdk = await sdkInt;
      if (sdk >= 33) {
        final st = await Permission.nearbyWifiDevices.request();
        network = st.isGranted;
      } else {
        final st = await Permission.locationWhenInUse.request();
        network = st.isGranted;
      }
    } catch (_) {}
    AppLog.i('PERM', 'network=${network ? 'granted' : 'denied'}');
    if (!network) missing.add('دستگاه‌های نزدیک');
    try {
      final st = await Permission.notification.request();
      if (!st.isGranted) missing.add('اعلان‌ها');
    } catch (_) {}
    if (!host) {
      try {
        final st = await Permission.camera.request();
        if (!st.isGranted) missing.add('دوربین');
      } catch (_) {}
    }
    AppLog.i('PERM', 'missing=${missing.isEmpty ? 'none' : missing.join('+')}');
    if (missing.isNotEmpty) {
      snack(
        'این دسترسی‌ها داده نشد: ${missing.join('، ')} — بخش‌های مرتبط کار نمی‌کنند؛ از «تنظیمات» می‌توانید دوباره درخواست کنید',
        level: MsgLevel.warn,
      );
    }
  }

  Future<void> startHosting() async {
    if (hostPhase == HostPhase.checking ||
        hostPhase == HostPhase.wifi ||
        hostPhase == HostPhase.hotspot ||
        hostPhase == HostPhase.waitingHotspot ||
        hostPhase == HostPhase.enablingHotspot) {
      return;
    }
    _resetHostData();
    hostPhase = HostPhase.checking;
    notifyNow();
    await Future<void>.delayed(const Duration(milliseconds: 700));
    final ip = await NetUtils.pickLanIPv4();
    if (ip != null) {
      AppLog.i('HOST', 'common Wi-Fi/LAN found ip=$ip — server on the LAN');
      hotspotMode = false;
      await _bindHost(ip);
      return;
    }
    if (!Platform.isAndroid) {
      AppLog.e('HOST', 'no network interface at all');
      hostPhase = HostPhase.noNetwork;
      snack('هیچ شبکه‌ای پیدا نشد — کامپیوتر را به وای‌فای یا کابل شبکه وصل کنید', level: MsgLevel.error);
      notifyNow();
      return;
    }
    // Android without Wi-Fi → hotspot permission gate (UI shows the dialog)
    AppLog.i('HOST', 'no LAN — starting AP chain (hotspot → wifidirect → manual)');
    hostPhase = HostPhase.waitingHotspot;
    notifyNow();
  }

  Future<void> allowHotspot() async {
    hostPhase = HostPhase.enablingHotspot;
    notifyNow();
    // The AP reservation fails silently on most devices when the system
    // location service is off — guide the user there first.
    if (Platform.isAndroid && !(await locationServiceOn())) {
      AppLog.w('HOST', 'location service off (needed by the AP reservation) — guiding user');
      hostPhase = HostPhase.waitingLocation;
      notifyNow();
      openLocationSettings();
      final on = await waitForLocationService();
      if (!on) {
        hostPhase = HostPhase.waitingLocation; // UI keeps retry/settings buttons
        notifyNow();
        return;
      }
      hostPhase = HostPhase.enablingHotspot;
      notifyNow();
    }
    // LocalOnlyHotspot needs the Wi-Fi radio on. Android 8..9: the app may
    // toggle it itself; from Android 10 the system forbids it, so the user
    // switches it on via the panel and we continue automatically.
    if (Platform.isAndroid && !(await wifiEnabled())) {
      AppLog.i('HOST', 'Wi-Fi radio off — guiding/toggling');
      final toggled = await tryEnableWifi();
      if (!toggled) {
        hostPhase = HostPhase.waitingWifi;
        notifyNow();
        await openWifiPanel();
        final on = await waitForWifi();
        if (!on) {
          hostPhase = HostPhase.waitingWifi; // UI keeps retry/panel buttons
          notifyNow();
          return;
        }
      }
      hostPhase = HostPhase.enablingHotspot;
      notifyNow();
    }
    // first try building the access point from inside the app (Android 8+)
    if (await _startAutoHotspot()) {
      hotspotMode = true;
      hotspotLastError = '';
      apMechanism = 'hotspot';
      AppLog.i('HOST', 'mechanism=hotspot (LocalOnlyHotspot reserved)');
      _startIfacePoll();
      return;
    }
    // next: Wi-Fi Direct — the same transport ShareIt-class apps use; works
    // on devices whose hotspot/tethering path is blocked by device policy
    // (e.g. Samsung models tying it to an active SIM/data plan)
    if (await _startWifiDirectAp()) {
      hotspotMode = true;
      hotspotLastError = '';
      apMechanism = 'wifidirect';
      AppLog.i('HOST', 'mechanism=wifidirect (P2P group owner)');
      _startIfacePoll();
      return;
    }
    // fallback: the system refused both in-app mechanisms → send the user
    // straight to the hotspot page; the poll continues and binds the server
    // as soon as an AP interface appears
    AppLog.e('HOST', 'both automatic AP mechanisms refused — manual fallback (${hotspotLastError.isEmpty ? 'no error detail' : hotspotLastError})');
    hotspotLastError = hotspotLastError.isEmpty ? 'سیستم اجازهٔ ساخت هات‌اسپات درون‌برنامه‌ای را نداد' : hotspotLastError;
    snack(
      'هات‌اسپات خودکار و Wi-Fi Direct ممکن نشد — در صفحه‌ای که باز شد هات‌اسپات را روشن کنید؛ نام و رمز آن را در کادر «مشخصات هات‌اسپات» بنویسید تا در کد QR بیاید',
      level: MsgLevel.warn,
    );
    apMechanism = 'manual';
    bool opened = false;
    try {
      await const AndroidIntent(action: 'android.settings.TETHER_SETTINGS').launch();
      opened = true;
    } catch (_) {}
    if (!opened) {
      try {
        await const AndroidIntent(action: 'android.settings.WIRELESS_SETTINGS').launch();
      } catch (_) {}
    }
    _startIfacePoll();
  }

  /// Re-opens the Wi-Fi panel while waiting for the user (host side).
  Future<void> reopenWifiPanel() => openWifiPanel();

  /// Re-opens the location settings while waiting for the user (host side).
  Future<void> reopenLocationSettings() async {
    openLocationSettings();
    // keep polling from the same flow the UI re-triggers
    if (hostPhase == HostPhase.waitingLocation) {
      final on = await waitForLocationService();
      if (on && hostPhase == HostPhase.waitingLocation) {
        await allowHotspot();
      }
    }
  }

  void openLocationSettings() {
    try {
      const AndroidIntent(action: 'android.settings.LOCATION_SOURCE_SETTINGS').launch();
    } catch (_) {}
  }

  /// nearby-devices (13+) or location (9..12L) — required by the AP
  /// reservation, Wi-Fi Direct groups and Wi-Fi scans alike.
  Future<bool> _ensureApPermission() async {
    final sdk = await sdkInt;
    if (sdk >= 33) {
      if (!(await Permission.nearbyWifiDevices.isGranted)) {
        final st = await Permission.nearbyWifiDevices.request();
        if (!st.isGranted) return false;
      }
    } else {
      if (!(await Permission.locationWhenInUse.isGranted)) {
        final st = await Permission.locationWhenInUse.request();
        if (!st.isGranted) return false;
      }
    }
    return true;
  }

  /// Starts a local-only access point without leaving the app. Returns false
  /// when the device/OS/permissions don't allow it (Wi-Fi Direct/manual
  /// fallback used).
  Future<bool> _startAutoHotspot() async {
    if (!Platform.isAndroid) return false;
    try {
      final sdk = await sdkInt;
      if (sdk < 26) {
        AppLog.w('HOST', 'hotspot skip: sdk=$sdk < 26');
        return false;
      }
      if (!(await _ensureApPermission())) {
        AppLog.w('HOST', 'hotspot skip: nearby/location permission not granted');
        return false;
      }
      final res = await _native.invokeMethod<Map<Object?, Object?>>('startLocalOnlyHotspot');
      final ssid = res?['ssid']?.toString() ?? '';
      final pass = res?['pass']?.toString() ?? '';
      if (ssid.isEmpty) {
        hotspotLastError = 'سیستم نام هات‌اسپات را برنگرداند';
        AppLog.e('HOST', 'hotspot reservation returned empty ssid');
        return false;
      }
      hotspotSsidInput = ssid;
      hotspotPassInput = pass;
      hotspotAuto = true;
      AppLog.i('HOST', 'hotspot reserved ssid=${AppLog.maskSsid(ssid)} passLen=${pass.length}');
      return true;
    } catch (e) {
      hotspotLastError = e.toString();
      AppLog.e('HOST', 'hotspot FAILED: $e');
      return false;
    }
  }

  /// Wi-Fi Direct group (Android 8.1+, Group Owner) — the same transport
  /// ShareIt-class apps use. Bypasses tethering policy that blocks the
  /// hotspot path on some devices. Android 9+ picks our own SSID/passphrase
  /// so the QR always carries complete credentials.
  Future<bool> _startWifiDirectAp() async {
    if (!Platform.isAndroid) return false;
    try {
      final sdk = await sdkInt;
      if (sdk < 27) {
        AppLog.w('HOST', 'wifidirect skip: sdk=$sdk < 27');
        return false;
      }
      if (!(await _ensureApPermission())) {
        AppLog.w('HOST', 'wifidirect skip: nearby/location permission not granted');
        return false;
      }
      final res = await _native
          .invokeMethod<Map<Object?, Object?>>('startWifiDirectGroup')
          .timeout(const Duration(seconds: 32));
      final ssid = res?['ssid']?.toString() ?? '';
      final pass = res?['pass']?.toString() ?? '';
      if (ssid.isEmpty || pass.isEmpty) {
        AppLog.e('HOST', 'wifidirect group formed but credentials missing (ssidLen=${ssid.length} passLen=${pass.length})');
        try {
          await _native.invokeMethod('stopWifiDirectGroup');
        } catch (_) {}
        return false;
      }
      hotspotSsidInput = ssid;
      hotspotPassInput = pass;
      hotspotAuto = true;
      AppLog.i('HOST', 'wifidirect group up ssid=${AppLog.maskSsid(ssid)} passLen=${pass.length}');
      return true;
    } catch (e) {
      AppLog.e('HOST', 'wifidirect FAILED: $e');
      try {
        await _native.invokeMethod('stopWifiDirectGroup');
      } catch (_) {}
      return false;
    }
  }

  Future<void> _stopAutoHotspot() async {
    if (!hotspotAuto) return;
    hotspotAuto = false;
    try {
      await _native.invokeMethod('stopLocalOnlyHotspot');
    } catch (_) {}
    try {
      await _native.invokeMethod('stopWifiDirectGroup');
    } catch (_) {}
  }

  void denyHotspot() {
    hostPhase = HostPhase.denied;
    notifyNow();
  }

  void retryHotspot() {
    hostPhase = HostPhase.waitingHotspot;
    notifyNow();
  }

  void _startIfacePoll() {
    _pollTimer?.cancel();
    final deadline = DateTime.now().add(AppConst.ifacePollDeadline);
    _pollTimer = Timer.periodic(AppConst.ifacePoll, (t) async {
      final ip = await NetUtils.pickLanIPv4();
      if (ip != null) {
        t.cancel();
        hotspotMode = true;
        await _bindHost(ip);
      } else if (DateTime.now().isAfter(deadline)) {
        t.cancel();
        hostPhase = HostPhase.denied;
        snack('هیچ شبکه‌ای فعال نشد — هات‌اسپات را روشن کنید و دوباره تلاش کنید', level: MsgLevel.error);
        notifyNow();
      }
    });
  }

  void setHotspotInfo(String ssid, String pass) {
    hotspotSsidInput = ssid;
    hotspotPassInput = pass;
    notifyNow();
  }

  Future<void> _bindHost(String ip) async {
    try {
      final dir = await _receivedDir();
      server = TransferServer(
        name: deviceName,
        token: genToken(),
        receivedDir: dir,
        ssid: hotspotSsidInput.trim(),
        hotspotPass: hotspotPassInput.trim().isEmpty ? null : hotspotPassInput.trim(),
        isPc: Platform.isWindows,
      );
      server!
        ..onPeerConnected = (p) {
          peers.add(p);
          _resetIdle();
          snack('${p.name} متصل شد', level: MsgLevel.success);
          _autoConsumeShareQueueHost();
          notifyNow();
        }
        ..onPeerDisconnected = (id) {
          peers.removeWhere((x) => x.id == id);
          snack('یک دستگاه از جلسه خارج شد');
          notifyNow();
        }
        ..onTask = _upsertTask
        ..onReceived = _recordReceived
        ..onLog = (String _) {};
      await server!.start();
      serverPort = server!.port;
      advertiseIp = ip;
      AppLog.i('HOST', 'server bound on $ip:$serverPort (mechanism=${hotspotMode ? (apMechanism.isEmpty ? 'hotspot' : apMechanism) : 'wifi-lan'})');
      hostPhase = hotspotMode ? HostPhase.hotspot : HostPhase.wifi;
      _resetIdle();
      _startIdleWatch();
      await _autoConsumeShareQueueHost();
      if (hotspotMode) {
        snack('هات‌اسپات فعال شد — رمز جلسه داخل کد است', level: MsgLevel.success);
      } else {
        snack('سرور آماده است — کد را به گیرنده‌ها نشان دهید', level: MsgLevel.success);
      }
      await _enableNfcShare();
      notifyNow();
    } catch (e) {
      hostPhase = HostPhase.noNetwork;
      snack('شروع سرور ناموفق بود: $e', level: MsgLevel.error);
      notifyNow();
    }
  }

  Future<void> _autoConsumeShareQueueHost() async {
    if (shareQueue.isEmpty || server == null) return;
    final q = List<String>.from(shareQueue);
    shareQueue.clear();
    for (final p in q) {
      try {
        await server!.addShared(p);
      } catch (_) {}
    }
    snack('${fa(q.length)} فایلِ اشتراک‌گذاری‌شده به فهرست ارسال اضافه شد');
    notifyNow();
  }

  void _startIdleWatch() {
    _idleTimer?.cancel();
    _idleTimer = Timer.periodic(const Duration(seconds: 15), (t) {
      if (!hotspotMode || server == null) return;
      if (peers.isNotEmpty) {
        _resetIdle();
        return;
      }
      final idle = DateTime.now().difference(_idleSince ?? DateTime.now());
      if (idle >= AppConst.hotspotIdleClose) {
        t.cancel();
        endHosting(autoClosed: true);
      } else if (!_idleWarned && idle >= AppConst.hotspotIdleWarn) {
        _idleWarned = true;
        snack('هیچ گیرنده‌ای وصل نشد — اگر وصل نشود، جلسه به‌زودی خودکار بسته می‌شود', level: MsgLevel.warn);
        notifyNow();
      }
    });
  }

  void _resetIdle() {
    _idleSince = DateTime.now();
    _idleWarned = false;
  }

  QrPayload? get qrPayload {
    final s = server;
    if (s == null) return null;
    return QrPayload(
      ssid: hotspotMode && hotspotSsidInput.trim().isNotEmpty ? hotspotSsidInput.trim() : '',
      ip: advertiseIp,
      port: serverPort,
      token: s.token,
      pass: hotspotMode && hotspotPassInput.trim().isNotEmpty ? hotspotPassInput.trim() : null,
      isPc: Platform.isWindows,
    );
  }

  String get qrData => qrPayload?.encode() ?? '';

  Future<void> endHosting({bool autoClosed = false}) async {
    _pollTimer?.cancel();
    _idleTimer?.cancel();
    _recordHistoryForHost();
    final wasHot = hotspotMode;
    await server?.close();
    await _stopAutoHotspot();
    await _disableNfcShare();
    server = null;
    peers.clear();
    tasks.clear();
    hotspotMode = false;
    hostPhase = HostPhase.closed;
    notifyNow();
    if (autoClosed) {
      snack('جلسه به‌دلیل بی‌استفاده‌بودن بسته شد — برای امنیت، هات‌اسپات را خاموش کنید', level: MsgLevel.warn);
    } else if (wasHot) {
      snack('سرور بسته شد — هات‌اسپات را خاموش کنید');
    } else {
      snack('سرور بسته شد');
    }
    notifyNow();
  }

  // ── NFC tap-to-share ──
  /// Pushes the natively AES-GCM-encrypted session payload over NFC Beam so
  /// the receiver pairs by tapping phones. Silently off when the device or
  /// OS doesn't support it (Android 14+ removed Beam → QR stays).
  Future<void> _enableNfcShare() async {
    if (!Platform.isAndroid) return;
    try {
      final ok = await _native.invokeMethod<bool>('nfcSetPayload', {'payload': qrData});
      nfcReady = ok ?? false;
      AppLog.i('NFC', 'beam push ${nfcReady ? 'armed' : 'unavailable'} (payloadLen=${qrData.length})');
    } catch (_) {
      nfcReady = false;
      AppLog.w('NFC', 'beam push setup threw');
    }
    notifyNow();
  }

  Future<void> _disableNfcShare() async {
    if (!Platform.isAndroid) {
      nfcReady = false;
      return;
    }
    try {
      await _native.invokeMethod('nfcClearPayload');
      AppLog.i('NFC', 'beam push cleared');
    } catch (_) {}
    nfcReady = false;
  }

  /// Native → Dart callbacks: an NFC beam arrived → treat it exactly like a
  /// scanned QR code (same payload, same flow, same validation).
  Future<dynamic> _onNativeCall(MethodCall call) async {
    try {
      if (call.method == 'nfcPayload') {
        final args = call.arguments;
        final p = args is Map ? (args['payload']?.toString() ?? '') : '';
        if (p.isNotEmpty) {
          AppLog.i('NFC', 'beam received (len=${p.length}) — joining');
          await onQrScanned(p);
        }
      }
    } catch (_) {}
    return null;
  }

  /// Forces this process's sockets through the Wi-Fi network (never mobile
  /// data) — vital when the host's AP has no internet and the phone has a
  /// SIM: Android would otherwise prefer cellular for all traffic.
  Future<void> _unbindWifi() async {
    if (!Platform.isAndroid) return;
    try {
      await _native.invokeMethod('unbindWifiNetwork');
    } catch (_) {}
  }

  // ─────────────────────────── joining ───────────────────────────

  Future<void> startJoining() async {
    if (joinPhase == JoinPhase.connecting || joinPhase == JoinPhase.connected) return;
    _resetJoinData();
    joinError = null;
    joinPhase = JoinPhase.checking;
    notifyNow();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final lan = await NetUtils.pickLanIPv4();
    if (lan == null) {
      joinPhase = JoinPhase.offline;
      notifyNow();
      return;
    }
    try {
      final conns = await Connectivity().checkConnectivity();
      final onLan = conns.contains(ConnectivityResult.wifi) || conns.contains(ConnectivityResult.ethernet);
      if (!onLan && conns.contains(ConnectivityResult.mobile)) {
        snack('شما با اینترنت موبایل وصل هستید — برای انتقال باید به وای‌فای یا هات‌اسپاتِ میزبان وصل شوید', level: MsgLevel.warn);
      }
    } catch (_) {}
    joinPhase = JoinPhase.scanning;
    notifyNow();
  }

  void resetJoin() {
    _resetJoinData();
    _unbindWifi();
    _stopP2pJoin();
    AppLog.i('JOIN', 'reset');
    joinError = null;
    joinPhase = JoinPhase.idle;
    notifyNow();
  }

  /// Cancels a pending Wi-Fi Direct join attempt on the native side.
  Future<void> _stopP2pJoin() async {
    if (!Platform.isAndroid) return;
    try {
      await _native.invokeMethod('stopP2pJoin');
    } catch (_) {}
  }

  /// Writes the diagnostic log into the public Download/Peyvand folder so
  /// the user can attach it to a bug report.
  Future<void> exportLogToDownloads() async {
    try {
      final dir = await _receivedDir();
      final f = File('$dir${Platform.pathSeparator}peyvand-log-${DateTime.now().millisecondsSinceEpoch}.txt');
      await f.writeAsString(AppLog.dump(version: AppConst.appVersion));
      AppLog.i('LOG', 'exported to ${f.path}');
      snack('گزارش ذخیره شد: ${f.path}', level: MsgLevel.success);
    } catch (e) {
      snack('ذخیره‌ی گزارش ممکن نشد: $e', level: MsgLevel.error);
    }
    notifyNow();
  }

  void _resetJoinData() {
    client = null;
    pendingPayload = null;
    remoteShared = <SharedFile>[];
    joinApFound = false;
    joinApLevel = 0;
  }

  Future<void> onQrScanned(String raw) async {
    final payload = QrPayload.tryParse(raw);
    if (payload == null) {
      AppLog.w('QR', 'foreign QR code rejected (len=${raw.length})');
      snack('این کد مالِ «پیوند» نیست — کد نمایش‌داده‌شده روی گوشی میزبان را اسکن کنید', level: MsgLevel.error);
      return;
    }
    pendingPayload = payload;
    AppLog.i('QR', 'payload ok: ssid=${AppLog.maskSsid(payload.ssid)} ip=${payload.ip} port=${payload.port} tokenLen=${payload.token.length}');
    // Wi-Fi Direct sessions (DIRECT-…): the P2P group SSID cannot be joined
    // with network suggestions — the framework ignores/rejects them — so the
    // only automatic path is the P2P API (discover → connect with the group
    // credentials → GO address).
    if (payload.ssid.startsWith('DIRECT-') && Platform.isAndroid) {
      await _joinWifiDirect(payload);
      return;
    }
    // A hotspot session's QR carries the network credentials: make sure
    // Wi-Fi is on (guided via the system panel) and join the host's access
    // point automatically before connecting to it.
    if (payload.ssid.isNotEmpty && Platform.isAndroid) {
      joinPhase = JoinPhase.checking;
      joinError = null;
      notifyNow();
      if (!(await wifiEnabled())) {
        AppLog.i('JOIN', 'Wi-Fi radio off — guiding/toggling');
        // Android 8..9: toggle Wi-Fi ourselves; Android 10+: guide the user
        final toggled = await tryEnableWifi();
        if (!toggled) {
          joinPhase = JoinPhase.wifiOff;
          notifyNow();
          await openWifiPanel();
          final on = await waitForWifi();
          if (joinPhase != JoinPhase.wifiOff) return; // user cancelled meanwhile
          if (!on) {
            joinPhase = JoinPhase.failed;
            joinError = 'وای‌فای روشن نشد — آن را روشن کنید و کد را دوباره اسکن کنید';
            notifyNow();
            return;
          }
        }
      }
      joinPhase = JoinPhase.waitingNetwork;
      joinApFound = false;
      joinApLevel = 0;
      notifyNow();
      await joinWifiNetwork(payload.ssid, payload.pass ?? '');
      AppLog.i('JOIN', 'suggestion join requested for ssid=${AppLog.maskSsid(payload.ssid)}');
      final deadline = DateTime.now().add(AppConst.joinNetworkWait);
      Object? lastError;
      while (DateTime.now().isBefore(deadline)) {
        if (joinPhase != JoinPhase.waitingNetwork && joinPhase != JoinPhase.connecting) {
          return; // user cancelled (resetJoin)
        }
        // keep the UI informed whether the host's AP is even in range
        _scanForAp(payload.ssid);
        final ip = await NetUtils.pickLanIPv4();
        if (ip != null) {
          joinPhase = JoinPhase.connecting;
          notifyNow();
          try {
            await _openClient(payload);
            return; // connected — phases handled inside
          } catch (e) {
            lastError = e;
            AppLog.w('JOIN', 'client open failed on $ip: $e — still waiting for network');
            // the network may still be switching (DHCP/roaming); keep polling
            joinPhase = JoinPhase.waitingNetwork;
            notifyNow();
          }
        }
        await Future<void>.delayed(AppConst.ifacePoll);
      }
      AppLog.e('JOIN', 'suggestion join timed out (${lastError == null ? 'no IP ever appeared' : lastError.toString()})');
      joinPhase = JoinPhase.failed;
      joinError = lastError == null
          ? 'اتصال به شبکهٔ «${payload.ssid}» انجام نشد — وای‌فای را دستی به این شبکه وصل کنید و کد را دوباره اسکن کنید'
          : '${_friendlyConnectError(lastError)} — اگر روی شبکهٔ «${payload.ssid}» نیستید، دستی وصل شوید';
      notifyNow();
      return;
    }
    await _connectPayload(payload);
  }

  /// Automatic join of a Wi-Fi Direct session: the P2P API associates with
  /// the group credentials (no typing, no dialogs on AOSP) and hands us the
  /// group-owner address the host's server listens on.
  Future<void> _joinWifiDirect(QrPayload payload) async {
    final sdk = await sdkInt;
    joinPhase = JoinPhase.waitingNetwork;
    joinError = null;
    joinApFound = false;
    joinApLevel = 0;
    notifyNow();
    // P2P discovery returns an empty peer list on Android 9..12L when the
    // system location service is off, even with all permissions granted.
    if (sdk <= 32 && !(await locationServiceOn())) {
      AppLog.w('JOIN', 'location service off (sdk=$sdk) — p2p discovery would find no peers; guiding user');
      snack('برای اتصال Wi-Fi Direct، «سرویس موقعیت مکانی» سیستم باید روشن باشد — روشنش کنید؛ برنامه خودکار ادامه می‌دهد', level: MsgLevel.warn);
      openLocationSettings();
      final on = await waitForLocationService();
      if (!on) {
        joinPhase = JoinPhase.failed;
        joinError = 'سرویس موقعیت مکانی خاموش است — روشنش کنید و کد را دوباره اسکن کنید';
        notifyNow();
        return;
      }
    }
    if (!(await wifiEnabled())) {
      AppLog.i('JOIN', 'Wi-Fi radio off — guiding/toggling');
      final toggled = await tryEnableWifi();
      if (!toggled) {
        joinPhase = JoinPhase.wifiOff;
        notifyNow();
        await openWifiPanel();
        final on = await waitForWifi();
        if (joinPhase != JoinPhase.wifiOff) return;
        if (!on) {
          joinPhase = JoinPhase.failed;
          joinError = 'وای‌فای روشن نشد — آن را روشن کنید و کد را دوباره اسکن کنید';
          notifyNow();
          return;
        }
      }
    }
    Map<Object?, Object?>? res;
    try {
      AppLog.i('JOIN', 'p2p join attempt: ssid=${AppLog.maskSsid(payload.ssid)} sdk=$sdk');
      res = await _native
          .invokeMethod<Map<Object?, Object?>>('connectP2pDirect', {'ssid': payload.ssid, 'pass': payload.pass ?? ''})
          .timeout(const Duration(seconds: 40));
    } catch (e) {
      AppLog.e('JOIN', 'p2p join failed: $e');
    }
    final goIp = res?['ip']?.toString() ?? '';
    if (goIp.isNotEmpty && (joinPhase == JoinPhase.waitingNetwork || joinPhase == JoinPhase.connecting)) {
      AppLog.i('JOIN', 'p2p group joined — go=$goIp');
      joinPhase = JoinPhase.connecting;
      notifyNow();
      try {
        await _openClient(QrPayload(ssid: payload.ssid, ip: goIp, port: payload.port, token: payload.token, isPc: payload.isPc));
      } catch (e) {
        AppLog.e('JOIN', 'client open on GO failed: $e');
        joinPhase = JoinPhase.failed;
        joinError = '${_friendlyConnectError(e)} — دو گوشی را نزدیک‌تر کنید و کد را دوباره اسکن کنید';
        snack(joinError!, level: MsgLevel.error);
        notifyNow();
      }
      return;
    }
    // last resort: some OEM skins expose the P2P GO as a normal AP — try the
    // suggestion path with the group credentials before giving up
    if (payload.pass != null && payload.pass!.isNotEmpty) {
      AppLog.i('JOIN', 'p2p join failed — falling back to suggestion join');
      joinPhase = JoinPhase.waitingNetwork;
      notifyNow();
      await joinWifiNetwork(payload.ssid, payload.pass ?? '');
      final deadline = DateTime.now().add(AppConst.joinNetworkWait);
      while (DateTime.now().isBefore(deadline)) {
        if (joinPhase != JoinPhase.waitingNetwork && joinPhase != JoinPhase.connecting) {
          return; // user cancelled
        }
        final ip = await NetUtils.pickLanIPv4();
        if (ip != null) {
          joinPhase = JoinPhase.connecting;
          notifyNow();
          try {
            await _openClient(payload);
            return;
          } catch (e) {
            AppLog.w('JOIN', 'fallback client open failed on $ip: $e');
            joinPhase = JoinPhase.waitingNetwork;
            notifyNow();
          }
        }
        await Future<void>.delayed(AppConst.ifacePoll);
      }
    }
    if (joinPhase == JoinPhase.waitingNetwork || joinPhase == JoinPhase.checking) {
      AppLog.e('JOIN', 'wifi-direct join gave up');
      joinPhase = JoinPhase.failed;
      joinError = 'اتصال به گروه Wi‑Fi Direct انجام نشد — دو گوشی را نزدیک‌تر کنید، «سرویس موقعیت مکانی» را روشن کنید و کد را دوباره اسکن کنید';
      notifyNow();
    }
  }

  Future<void> connectToDiscovery(DiscoveryHit hit) async {
    pendingPayload = QrPayload(ssid: '', ip: hit.ip, port: hit.port, token: hit.token, isPc: true);
    await _connectPayload(pendingPayload!);
  }

  Future<void> _connectPayload(QrPayload p) async {
    joinPhase = JoinPhase.connecting;
    joinError = null;
    notifyNow();
    try {
      await _openClient(p);
    } catch (e) {
      joinPhase = JoinPhase.failed;
      joinError = _friendlyConnectError(e);
      snack(joinError!, level: MsgLevel.error);
      notifyNow();
    }
  }

  /// Creates the client and connects to the host. Throws on failure —
  /// phase and error handling belong to the caller.
  Future<void> _openClient(QrPayload p) async {
    final dir = await _receivedDir();
    final c = TransferClient(myName: deviceName, receivedDir: dir);
    c
      ..onSharedList = (l) {
        remoteShared = l;
        notifyNow();
      }
      ..onTask = _upsertTask
      ..onReceived = _recordReceived
      ..onClosed = _handleClientClosed;
    client = c;
    AppLog.i('JOIN', 'connecting to ${p.ip}:${p.port} (ssid=${AppLog.maskSsid(p.ssid)})');
    // route this process through the Wi-Fi network — never mobile data
    if (Platform.isAndroid) {
      try {
        final bound = await _native.invokeMethod<bool>('bindToWifiNetwork') ?? false;
        AppLog.i('NET', 'bindProcessToNetwork → $bound');
      } catch (_) {}
    }
    await c.connect(p.ip, p.port, p.token);
    AppLog.i('JOIN', 'connected to server "${c.serverName}"');
    joinPhase = JoinPhase.connected;
    snack('به ${c.serverName} وصل شدید', level: MsgLevel.success);
    c.requestSharedList();
    notifyNow();
    await _autoConsumeShareQueueClient();
  }

  String _friendlyConnectError(Object e) {
    final s = e.toString();
    if (s.contains('invalid_token')) {
      return 'رمز جلسه معتبر نیست — کد قدیمی است؛ از میزبان کد تازه بگیرید';
    }
    if (s.contains('session_full')) {
      return 'ظرفیت جلسهٔ میزبان پر است — چند لحظه بعد تلاش کنید';
    }
    if (e is TimeoutException) {
      return 'میزبان پاسخ نداد — مطمئن شوید جلسهٔ میزبان باز است';
    }
    if (e is SocketException) {
      return 'اتصال ممکن نشد — هر دو دستگاه باید روی یک شبکه باشند و جلسهٔ میزبان باز باشد';
    }
    return 'اتصال ناموفق بود — دوباره تلاش کنید';
  }

  void _handleClientClosed(String reason) {
    if (joinPhase != JoinPhase.connected) return;
    AppLog.w('JOIN', 'session closed: $reason');
    _recordHistoryForClient();
    client = null;
    _unbindWifi();
    joinPhase = JoinPhase.failed;
    joinError = reason;
    snack(reason, level: MsgLevel.warn);
    notifyNow();
  }

  Future<void> _autoConsumeShareQueueClient() async {
    if (shareQueue.isEmpty || client == null) return;
    final q = List<String>.from(shareQueue);
    shareQueue.clear();
    snack('در حال ارسال ${fa(q.length)} فایلِ اشتراک‌گذاری‌شده…');
    for (final p in q) {
      try {
        await client!.sendFile(p);
      } catch (_) {}
    }
    snack('ارسال فایل‌های اشتراک‌گذاری‌شده تمام شد', level: MsgLevel.success);
    notifyNow();
  }

  Future<void> leaveClientSession() async {
    _recordHistoryForClient();
    client?.disconnect();
    client = null;
    remoteShared = <SharedFile>[];
    joinPhase = JoinPhase.idle;
    tasks.clear();
    snack('اتصال به میزبان پایان یافت');
    notifyNow();
  }

  // ─────────────────────────── transfers ───────────────────────────

  bool get inSession => server != null || (client?.connected ?? false);

  void _upsertTask(TransferTask t) {
    final i = tasks.indexWhere((x) => x.tid == t.tid);
    final prev = i >= 0 ? tasks[i] : null;
    if (i >= 0) {
      tasks[i] = t;
    } else {
      tasks.add(t);
    }
    if (prev == null || prev.status != t.status) {
      AppLog.i('XFER', '${t.direction == TaskDir.outgoing ? 'send' : 'recv'} "${t.fileName}" → ${t.status.name} (${t.doneBytes}/${t.totalBytes})');
    }
    _mark();
  }

  Future<void> pickAndAddFiles() async {
    if (!inSession) return;
    try {
      final res = await FilePicker.platform.pickFiles(allowMultiple: true, type: FileType.any);
      final paths = res?.paths.whereType<String>().toList() ?? const <String>[];
      if (paths.isEmpty) return;
      if (server != null) {
        for (final p in paths) {
          try {
            await server!.addShared(p);
          } catch (_) {}
        }
        snack('${fa(paths.length)} فایل به فهرست ارسال اضافه شد');
      } else if (client != null && client!.connected) {
        for (final p in paths) {
          unawaited(client!.sendFile(p));
        }
        snack('ارسال ${fa(paths.length)} فایل آغاز شد');
      }
      notifyNow();
    } catch (_) {
      snack('انتخاب فایل ناموفق بود', level: MsgLevel.error);
    }
  }

  /// Host-side flow used by the big CTA: pick files, add them to the shared
  /// list and push them to every connected receiver at once.
  Future<void> hostSendFlow() async {
    if (server == null) return;
    try {
      final res = await FilePicker.platform.pickFiles(allowMultiple: true, type: FileType.any);
      final paths = res?.paths.whereType<String>().toList() ?? const <String>[];
      if (paths.isEmpty) {
        if (server!.shared.isNotEmpty && peers.isNotEmpty) {
          sendSharedToAll();
        }
        return;
      }
      final added = <SharedFile>[];
      for (final p in paths) {
        try {
          added.add(await server!.addShared(p));
        } catch (_) {}
      }
      if (added.isNotEmpty && peers.isNotEmpty) {
        server!.pushSharedToAll(added);
        snack('ارسال ${fa(added.length)} فایل به ${fa(peers.length)} گیرنده آغاز شد', level: MsgLevel.success);
      } else if (added.isNotEmpty) {
        snack('${fa(added.length)} فایل به فهرست اضافه شد — منتظر گیرنده');
      }
      notifyNow();
    } catch (_) {
      snack('انتخاب فایل ناموفق بود', level: MsgLevel.error);
    }
  }

  /// Manual (advanced) connection without a QR code.
  Future<void> connectManual(String ip, int port, String token) async {
    pendingPayload = QrPayload(ssid: '', ip: ip, port: port, token: token);
    await _connectPayload(pendingPayload!);
  }

  void cancelTask(TransferTask task) {
    if (task.status == TaskStatus.active || task.status == TaskStatus.queued) {
      task.cancel();
      if (client != null) client!.cancelTask(task);
      snack('انتقال ${task.fileName} لغو شد');
      notifyNow();
    }
  }

  void sendSharedToAll() {
    if (server == null || peers.isEmpty) return;
    final files = List<SharedFile>.from(server!.shared);
    if (files.isEmpty) return;
    server!.pushSharedToAll(files);
    snack('ارسال به ${fa(peers.length)} گیرنده آغاز شد');
    notifyNow();
  }

  void sendSharedToPeer(PeerInfo peer) {
    if (server == null) return;
    final files = List<SharedFile>.from(server!.shared);
    if (files.isEmpty) return;
    server!.pushSharedToPeer(peer.id, files);
    snack('ارسال به ${peer.name} آغاز شد');
    notifyNow();
  }

  Future<void> fetchRemote(SharedFile sf) async {
    if (client == null || !client!.connected) return;
    try {
      await client!.fetchFile(sf);
    } catch (_) {
      snack('دریافت فایل ناموفق بود', level: MsgLevel.error);
    }
  }

  Future<void> shareBackReceived(ReceivedFile f) async {
    if (server == null) return;
    try {
      await server!.addShared(f.path);
      snack('${f.name} به فهرست ارسال اضافه شد');
      notifyNow();
    } catch (_) {}
  }

  // ─────────────────────────── discovery (desktop) ───────────────────────────

  Future<List<DiscoveryHit>> scanLan() async {
    final ip = advertiseIp.isNotEmpty ? advertiseIp : await NetUtils.pickLanIPv4();
    return discovery.scan(excludeIp: ip);
  }

  // ─────────────────────────── share intent ───────────────────────────

  void _initShareIntent() {
    try {
      ReceiveSharingIntent.instance.getMediaStream().listen(
        (List<SharedMediaFile> media) => _onSharedMedia(media),
        onError: (Object _) {},
      );
      ReceiveSharingIntent.instance
          .getInitialMedia()
          .then((List<SharedMediaFile> media) => _onSharedMedia(media))
          .catchError((Object _) {});
    } catch (_) {}
  }

  void _onSharedMedia(List<SharedMediaFile> media) {
    final paths = <String>[];
    for (final m in media) {
      final p = m.path;
      if (p.isNotEmpty) paths.add(p);
    }
    if (paths.isEmpty) return;
    shareQueue.addAll(paths);
    snack('${fa(paths.length)} فایل از اشتراک‌گذاری اندروید رسید — آمادهٔ ارسال', level: MsgLevel.success);
    notifyNow();
  }

  // ─────────────────────────── history ───────────────────────────

  Future<void> saveHistory() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('pv-hist', jsonEncode(history.map((h) => h.toJson()).toList()));
    } catch (_) {}
  }

  void clearHistory() {
    history.clear();
    saveHistory();
    snack('تاریخچه پاک شد');
    notifyNow();
  }

  void _recordHistoryForHost() {
    final byPeer = <String, List<TransferTask>>{};
    for (final t in tasks) {
      if (t.status == TaskStatus.done) {
        byPeer.putIfAbsent(t.peerName, () => <TransferTask>[]).add(t);
      }
    }
    for (final e in byPeer.entries) {
      final send = e.value.where((t) => t.direction == TaskDir.outgoing).length;
      final recv = e.value.where((t) => t.direction == TaskDir.incoming).length;
      final bytes = e.value.fold<int>(0, (a, t) => a + t.doneBytes);
      history.add(HistoryEntry(
        id: genTid(),
        device: e.key,
        dir: send > 0 && recv > 0 ? HistDir.both : (send > 0 ? HistDir.send : HistDir.recv),
        files: e.value.length,
        bytes: bytes,
        at: DateTime.now(),
      ));
    }
    saveHistory();
  }

  void _recordHistoryForClient() {
    final done = tasks.where((t) => t.status == TaskStatus.done).toList();
    if (done.isEmpty) return;
    final send = done.where((t) => t.direction == TaskDir.outgoing).length;
    final recv = done.where((t) => t.direction == TaskDir.incoming).length;
    final bytes = done.fold<int>(0, (a, t) => a + t.doneBytes);
    history.add(HistoryEntry(
      id: genTid(),
      device: serverNameLabel,
      dir: send > 0 && recv > 0 ? HistDir.both : (send > 0 ? HistDir.send : HistDir.recv),
      files: done.length,
      bytes: bytes,
      at: DateTime.now(),
    ));
    saveHistory();
  }

  String get serverNameLabel {
    final c = client;
    if (c != null && c.serverName.isNotEmpty) return c.serverName;
    return pendingPayload?.isPc == true ? 'کامپیوتر ویندوز' : 'میزبان';
  }
}
