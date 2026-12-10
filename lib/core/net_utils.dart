import 'dart:io';

import 'models.dart' show safeFileName;

/// Network helpers shared by server, client and discovery.
class NetUtils {
  /// Interface-name blocklist: cellular modems, tunnels and virtual adapters.
  /// Hosting on the SIM data interface (rmnet/ccmni/…) makes the QR carry an
  /// address no other device can reach, so these must never be picked.
  static const List<String> _nonLanIfaces = [
    'rmnet', 'ccmni', 'pdp', 'wwan', 'tun', 'ppp', 'l2tp', 'gsm', 'umts',
    'usb0', 'rndis', 'clat', 'netd', 'dummy', 'sit', 'ipsec', 'bridge',
  ];

  static bool _isLanIface(String name) {
    final n = name.toLowerCase();
    return !_nonLanIfaces.any((b) => n.startsWith(b) || n.contains(b));
  }

  /// Non-loopback IPv4 interfaces that are real LAN adapters (Wi-Fi,
  /// hotspot/soft-AP, ethernet) — cellular data interfaces excluded.
  static Future<List<NetworkInterface>> lanInterfaces() async {
    try {
      final all = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
        includeLinkLocal: false,
      );
      final lan = all.where((it) => _isLanIface(it.name)).toList();
      // prefer Wi-Fi/hotspot adapters over anything else (ethernet is fine too)
      lan.sort((a, b) => _rank(b.name).compareTo(_rank(a.name)));
      return lan;
    } catch (_) {
      return <NetworkInterface>[];
    }
  }

  static int _rank(String name) {
    final n = name.toLowerCase();
    if (n.startsWith('ap') || n.contains('swlan')) return 3; // soft-AP first
    if (n.startsWith('wlan') || n.startsWith('wifi')) return 2;
    if (n.startsWith('eth') || n.startsWith('en')) return 1;
    return 0;
  }

  /// First usable LAN IPv4 address (prefers 192.168.x.x, then 10.x, then 172.16–31).
  /// Never returns a cellular/CGNAT address.
  static Future<String?> pickLanIPv4() async {
    final list = await lanInterfaces();
    String? fallback;
    for (final it in list) {
      for (final a in it.addresses) {
        if (a.type != InternetAddressType.IPv4) continue;
        final o = a.address.split('.');
        if (o.length != 4) continue;
        final p1 = int.tryParse(o[0]) ?? -1;
        final p2 = int.tryParse(o[1]) ?? -1;
        // CGNAT space used by mobile carriers — not a LAN
        if (p1 == 100 && p2 >= 64 && p2 <= 127) continue;
        if (p1 == 192 && p2 == 168) return a.address;
        if (p1 == 10) fallback ??= a.address;
        if (p1 == 172 && p2 >= 16 && p2 <= 31) fallback ??= a.address;
        fallback ??= a.address;
      }
    }
    return fallback;
  }

  /// Whether this machine currently has any LAN IPv4 address.
  static Future<bool> hasLan() async => (await pickLanIPv4()) != null;

  /// /24 broadcast addresses of every local interface (for UDP discovery).
  static Future<List<String>> broadcastAddresses() async {
    final out = <String>{};
    for (final it in await lanInterfaces()) {
      for (final a in it.addresses) {
        final o = a.address.split('.');
        if (o.length == 4) out.add('${o[0]}.${o[1]}.${o[2]}.255');
      }
    }
    out.add('255.255.255.255');
    return out.toList();
  }

  /// A friendly device name for this machine.
  static String hostName() {
    if (Platform.isAndroid) return 'گوشی اندروید';
    try {
      final h = Platform.localHostname;
      if (h.isNotEmpty && h != 'localhost') return h;
    } catch (_) {}
    if (Platform.isWindows) return 'Windows PC';
    return 'دستگاه';
  }

  /// Free path inside [dir] that doesn't collide with existing files.
  static String uniqueFilePath(String dir, String fileName) {
    final safe = safeFileName(fileName);
    final sep = Platform.pathSeparator;
    var p = '$dir$sep$safe';
    if (!File(p).existsSync()) return p;
    final dot = safe.lastIndexOf('.');
    final base = dot > 0 ? safe.substring(0, dot) : safe;
    final ext = dot > 0 ? safe.substring(dot) : '';
    var i = 1;
    while (true) {
      p = '$dir$sep$base ($i)$ext';
      if (!File(p).existsSync()) return p;
      i++;
    }
  }
}
