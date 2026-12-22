import 'dart:io';

/// Lightweight diagnostic logger for Peyvand.
///
/// A ring buffer of tagged lines that survives in memory for the whole
/// session. The user exports it from Settings ("گزارش خطایابی") when
/// something misbehaves — the log is what we need to diagnose device-specific
/// hotspot / Wi-Fi Direct / join failures remotely.
///
/// Hard rule: NEVER log credentials (session token, hotspot password, PSK,
/// NFC payload contents). SSIDs are masked, IPs are kept (they are private
/// LAN addresses and are essential for diagnosis).
class AppLog {
  AppLog._();

  static const int _max = 1200;
  static final List<String> _lines = <String>[];

  static void i(String tag, String msg) => _add('I', tag, msg);
  static void w(String tag, String msg) => _add('W', tag, msg);
  static void e(String tag, String msg) => _add('E', tag, msg);

  static void _add(String lvl, String tag, String msg) {
    final line = '${DateTime.now().toIso8601String()} $lvl/$tag: ${msg.replaceAll('\n', ' ')}';
    _lines.add(line);
    if (_lines.length > _max) _lines.removeRange(0, _lines.length - _max);
  }

  /// SSIDs carry the session credentials, so logs only ever show a prefix.
  static String maskSsid(String ssid) {
    if (ssid.isEmpty) return '∅';
    final head = ssid.length <= 6 ? ssid : ssid.substring(0, 6);
    return '$head…(${ssid.length}ch)';
  }

  static String dump({String? version}) {
    final head = <String>[
      'Peyvand diagnostic log',
      if (version != null) 'app: $version',
      'os: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
      'locale: ${Platform.localeName}',
      'entries: ${_lines.length}',
      '---',
    ];
    return head.join('\n') + (_lines.isEmpty ? '\n(no entries)' : '\n${_lines.join('\n')}');
  }

  static void clear() => _lines.clear();
}
