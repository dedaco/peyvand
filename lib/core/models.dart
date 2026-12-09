import 'dart:convert';
import 'dart:math';

import 'constants.dart';

/// Persian digits helper (mirrors the mockup).
const String _faDigits = '۰۱۲۳۴۵۶۷۸۹';

String fa(Object x) {
  final s = x.toString();
  final b = StringBuffer();
  for (final ch in s.codeUnits) {
    if (ch >= 0x30 && ch <= 0x39) {
      b.write(_faDigits[ch - 0x30]);
    } else {
      b.writeCharCode(ch);
    }
  }
  return b.toString();
}

String fmtSize(num b) {
  if (b < 1024) return '${fa(b)} بایت';
  final kb = b / 1024;
  if (kb < 1024) {
    return '${fa(kb >= 100 ? kb.round().toString() : kb.toStringAsFixed(1))} کیلوبایت';
  }
  final mb = kb / 1024;
  if (mb < 1024) {
    return '${fa(mb >= 100 ? mb.round().toString() : mb.toStringAsFixed(1))} مگابایت';
  }
  return '${fa((mb / 1024).toStringAsFixed(2))} گیگابایت';
}

String fmtSpeed(double bytesPerSec) {
  if (bytesPerSec <= 0) return '';
  return '${fmtSize(bytesPerSec.round())}/ثانیه';
}

String genToken([int bytes = 8]) {
  final rnd = Random.secure();
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  return List.generate(bytes * 2, (_) => chars[rnd.nextInt(chars.length)]).join();
}

String genTid() {
  final rnd = Random.secure();
  final b = List.generate(8, (_) => rnd.nextInt(256));
  return b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
}

String basenameOf(String path) {
  final norm = path.replaceAll('\\', '/');
  final i = norm.lastIndexOf('/');
  return i >= 0 && i < norm.length - 1 ? norm.substring(i + 1) : norm;
}

/// Sanitize a file name for saving on disk.
String safeFileName(String name) {
  final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').trim();
  if (cleaned.isEmpty) return 'file';
  return cleaned.length > 120 ? cleaned.substring(cleaned.length - 120) : cleaned;
}

Map<String, dynamic>? tryDecodeJson(String raw) {
  try {
    final v = jsonDecode(raw);
    return v is Map<String, dynamic> ? v : null;
  } catch (_) {
    return null;
  }
}

// ───────────────────────── QR payload ─────────────────────────

/// What goes inside the QR code. If the host is in hotspot mode, the
/// temporary hotspot credentials are embedded so receivers need no typing.
class QrPayload {
  final String ssid;
  final String ip;
  final int port;
  final String? pass; // hotspot password (hotspot mode only, optional)
  final String token;
  final bool isPc; // hosted by a Windows PC

  const QrPayload({
    required this.ssid,
    required this.ip,
    required this.port,
    required this.token,
    this.pass,
    this.isPc = false,
  });

  Map<String, dynamic> toJson() => {
        'app': AppConst.appTag,
        'v': AppConst.protocolVersion,
        'ssid': ssid,
        'ip': ip,
        'port': port,
        'token': token,
        if (pass != null && pass!.isNotEmpty) 'pass': pass,
        if (isPc) 'pc': 1,
      };

  String encode() => jsonEncode(toJson());

  static QrPayload? tryParse(String raw) {
    final o = tryDecodeJson(raw);
    if (o == null) return null;
    if (o['app'] != AppConst.appTag) return null;
    final ip = o['ip'];
    final token = o['token'];
    if (ip is! String || ip.isEmpty || token is! String || token.isEmpty) return null;
    final port = o['port'];
    final pass = o['pass'];
    return QrPayload(
      ssid: o['ssid'] is String ? o['ssid'] as String : '',
      ip: ip,
      port: port is int && port > 0 && port < 65536 ? port : AppConst.tcpPort,
      pass: pass is String && pass.isNotEmpty ? pass : null,
      token: token,
      isPc: o['pc'] != null,
    );
  }
}

// ───────────────────────── peers / transfers ─────────────────────────

class PeerInfo {
  final String id;
  final String name;
  final String ip;
  final DateTime since;
  PeerInfo({required this.id, required this.name, required this.ip, required this.since});
}

enum TaskDir { outgoing, incoming }

enum TaskStatus { queued, active, done, failed, canceled }

class TransferTask {
  TransferTask({
    required this.tid,
    required this.peerName,
    required this.direction,
    required this.fileName,
    required this.totalBytes,
  });

  final String tid;
  final String peerName;
  final TaskDir direction;
  final String fileName;
  final int totalBytes;
  int doneBytes = 0;
  TaskStatus status = TaskStatus.queued;
  String? error;
  double speedBps = 0;

  DateTime _lastT = DateTime.now();
  int _lastB = 0;

  void addProgress(int n) {
    if (status == TaskStatus.queued) status = TaskStatus.active;
    doneBytes += n;
    final now = DateTime.now();
    final dt = now.difference(_lastT).inMilliseconds;
    if (dt >= 400) {
      final inst = (doneBytes - _lastB) * 1000 / dt;
      speedBps = speedBps <= 0 ? inst : speedBps * 0.6 + inst * 0.4;
      _lastB = doneBytes;
      _lastT = now;
    }
  }

  void complete() {
    doneBytes = totalBytes;
    status = TaskStatus.done;
    speedBps = 0;
  }

  void fail(String reason) {
    status = TaskStatus.failed;
    error = reason;
    speedBps = 0;
  }

  void cancel() {
    status = TaskStatus.canceled;
    speedBps = 0;
  }

  double get progress =>
      totalBytes > 0 ? (doneBytes / totalBytes).clamp(0.0, 1.0) : (status == TaskStatus.done ? 1.0 : 0.0);
}

class SharedFile {
  final String id;
  final String name;
  final int size;
  final String path;
  SharedFile({required this.id, required this.name, required this.size, required this.path});
}

class ReceivedFile {
  final String name;
  final int size;
  final String path;
  final String fromName;
  final DateTime at;
  ReceivedFile({required this.name, required this.size, required this.path, required this.fromName, required this.at});

  Map<String, dynamic> toJson() => {
        'name': name,
        'size': size,
        'path': path,
        'from': fromName,
        'at': at.millisecondsSinceEpoch,
      };

  static ReceivedFile fromJson(Map<String, dynamic> o) => ReceivedFile(
        name: o['name'] as String? ?? 'file',
        size: o['size'] is int ? o['size'] as int : 0,
        path: o['path'] as String? ?? '',
        fromName: o['from'] as String? ?? 'دستگاه',
        at: DateTime.fromMillisecondsSinceEpoch(o['at'] is int ? o['at'] as int : 0),
      );
}

class DiscoveryHit {
  final String name;
  final String ip;
  final int port;
  final String token;
  DiscoveryHit({required this.name, required this.ip, required this.port, required this.token});
}

// ───────────────────────── history & messages ─────────────────────────

enum HistDir { send, recv, both }

class HistoryEntry {
  final String id;
  final String device;
  final HistDir dir;
  final int files;
  final int bytes;
  final DateTime at;
  HistoryEntry({required this.id, required this.device, required this.dir, required this.files, required this.bytes, required this.at});

  Map<String, dynamic> toJson() => {
        'id': id, 'device': device, 'dir': dir.name, 'files': files,
        'bytes': bytes, 'at': at.millisecondsSinceEpoch,
      };

  static HistoryEntry fromJson(Map<String, dynamic> o) => HistoryEntry(
        id: o['id'] as String? ?? genTid(),
        device: o['device'] as String? ?? 'دستگاه',
        dir: HistDir.values.firstWhere((d) => d.name == o['dir'], orElse: () => HistDir.both),
        files: o['files'] is int ? o['files'] as int : 0,
        bytes: o['bytes'] is int ? o['bytes'] as int : 0,
        at: DateTime.fromMillisecondsSinceEpoch(o['at'] is int ? o['at'] as int : 0),
      );
}

enum MsgLevel { info, success, warn, error }

class ScenarioMsg {
  final String id;
  final MsgLevel level;
  final String text;
  final DateTime at;
  ScenarioMsg({required this.level, required this.text}) : id = genTid(), at = DateTime.now();
}
