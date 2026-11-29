import 'dart:io';

import 'models.dart' show safeFileName;

/// Network helpers shared by server, client and discovery.
class NetUtils {
  /// All non-loopback IPv4 interfaces.
  static Future<List<NetworkInterface>> lanInterfaces() async {
    try {
      return await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
        includeLinkLocal: false,
      );
    } catch (_) {
      return <NetworkInterface>[];
    }
  }

  /// First usable LAN IPv4 address (prefers 192.168.x.x, then 10.x, then 172.16–31).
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
