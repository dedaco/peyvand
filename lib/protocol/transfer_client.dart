import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

import '../core/constants.dart';
import '../core/models.dart';
import '../core/net_utils.dart';
import 'frame_codec.dart';

class _Waiter {
  _Waiter(this.tid, this.cmd, this.completer);
  final String? tid;
  final String cmd;
  final Completer<Map<String, dynamic>> completer;
}

class _IncomingDownload {
  _IncomingDownload(this.sink, this.task, this.path);
  final IOSink sink;
  final TransferTask task;
  final String path;
  int received = 0;
}

/// The joining side of a Peyvand session (phone scanning a QR, or the
/// Windows machine connecting to another discovered PC).
class TransferClient {
  TransferClient({required this.myName, required this.receivedDir});

  final String myName;
  final String receivedDir;

  SecureChannel? _channel;
  final _x25519 = X25519();
  SimpleKeyPair? _kp;

  String serverName = 'میزبان';
  bool connected = false;
  bool _closeNotified = false;

  final List<_Waiter> _waiters = [];
  final Map<String, _IncomingDownload> _downloads = {};
  Future<void> _txChain = Future<void>.value();

  void Function(List<SharedFile> files)? onSharedList;
  void Function(TransferTask task)? onTask;
  void Function(ReceivedFile file)? onReceived;
  void Function(String reason)? onClosed;

  SecureChannel get channel {
    final c = _channel;
    if (c == null) throw StateError('not connected');
    return c;
  }

  Future<void> connect(String host, int port, String token) async {
    final socket = await Socket.connect(host, port, timeout: AppConst.authTimeout);
    final ch = SecureChannel(socket);
    _channel = ch;
    ch.onFrame = _onFrame;
    ch.onDone = () => _handleClosed('اتصال میزبان بسته شد');
    ch.onError = (Object e) => _handleClosed('$e');
    _kp = await _x25519.newKeyPair();
    final pub = await _kp!.extractPublicKey();
    await ch.sendJson(<String, dynamic>{
      'cmd': 'auth',
      'token': token,
      'pub': base64Encode(pub.bytes),
      'name': myName,
    });
    await _waitFor(null, 'auth_ok', timeout: AppConst.authTimeout);
    connected = true;
  }

  // ── waiters ──

  Future<Map<String, dynamic>> _waitFor(
    String? tid,
    String cmd, {
    Duration timeout = const Duration(minutes: 10),
  }) {
    final c = Completer<Map<String, dynamic>>();
    _waiters.add(_Waiter(tid, cmd, c));
    return c.future.timeout(timeout, onTimeout: () {
      _waiters.removeWhere((w) => w.completer == c);
      throw TimeoutException('پاسخی دریافت نشد');
    });
  }

  void _resolve(String? tid, String cmd, Map<String, dynamic> frame) {
    for (var i = 0; i < _waiters.length; i++) {
      final w = _waiters[i];
      if (w.cmd == cmd && (w.tid == null || w.tid == tid)) {
        _waiters.removeAt(i);
        w.completer.complete(frame);
        return;
      }
    }
  }

  void _resolveError(String? tid, String cmd, Object error) {
    for (var i = 0; i < _waiters.length; i++) {
      final w = _waiters[i];
      if (w.cmd == cmd && (w.tid == null || w.tid == tid)) {
        _waiters.removeAt(i);
        w.completer.completeError(error);
        return;
      }
    }
  }

  // ── inbound frames ──

  Future<void> _onFrame(Map<String, dynamic> f) async {
    final cmd = f['cmd'];
    final ch = _channel;
    if (ch == null) return;
    if (!ch.encrypted) {
      if (cmd == 'auth_ok') {
        try {
          final pubB64 = f['pub'];
          if (pubB64 is String) {
            final serverPub = SimplePublicKey(base64Decode(pubB64), type: KeyPairType.x25519);
            final shared = await _x25519.sharedSecretKey(keyPair: _kp!, remotePublicKey: serverPub);
            ch.useKey(await shared.extractBytes());
          }
          if (f['name'] is String) serverName = f['name'] as String;
          _resolve(null, 'auth_ok', f);
        } catch (e) {
          _resolveError(null, 'auth_ok', '$e');
        }
      } else if (cmd == 'auth_err') {
        final reason = f['reason']?.toString() ?? 'rejected';
        _resolveError(null, 'auth_ok', reason);
      }
      return;
    }
    switch (cmd) {
      case 'send_ok':
        _resolve(f['tid']?.toString(), 'send_ok', f);
        break;
      case 'send_err':
        _resolveError(f['tid']?.toString(), 'send_ok', f['reason']?.toString() ?? 'ارسال رد شد');
        _resolve(f['tid']?.toString(), 'send_done', f);
        break;
      case 'send_done':
        _resolve(f['tid']?.toString(), 'send_done', f);
        break;
      case 'shared_list':
        _handleSharedList(f);
        break;
      case 'fetch_begin':
        _handleFetchBegin(f);
        break;
      case 'chunk':
        _handleIncomingChunk(f);
        break;
      case 'fetch_end':
        unawaited(_handleFetchEnd(f));
        break;
      case 'bye':
        _handleClosed('میزبان جلسه را پایان داد');
        break;
      default:
        break;
    }
  }

  // ── outgoing files (client → server) ──

  Future<void> sendFile(String path) async {
    final f = File(path);
    final name = basenameOf(path);
    final size = await f.length();
    final tid = genTid();
    final task = TransferTask(
      tid: tid,
      peerName: serverName,
      direction: TaskDir.outgoing,
      fileName: name,
      totalBytes: size,
    )..status = TaskStatus.active;
    onTask?.call(task);
    await (_txChain = _txChain.then((_) async {
      if (!connected || task.status == TaskStatus.canceled) {
        if (task.status == TaskStatus.active) task.fail('اتصال قطع شد');
        onTask?.call(task);
        return;
      }
      try {
        await channel.sendJson(<String, dynamic>{
          'cmd': 'send_meta', 'tid': tid, 'name': name, 'size': size,
        });
        await _waitFor(tid, 'send_ok', timeout: const Duration(seconds: 30));
        await for (final chunk in f.openRead()) {
          if (!connected) throw StateError('اتصال قطع شد');
          if (task.status == TaskStatus.canceled) {
            await channel.sendJson(<String, dynamic>{'cmd': 'cancel', 'tid': tid});
            break;
          }
          await channel.sendJson(<String, dynamic>{'cmd': 'chunk', 'tid': tid, 'b64': base64Encode(chunk)});
          task.addProgress(chunk.length);
          onTask?.call(task);
        }
        if (task.status == TaskStatus.canceled) {
          task.cancel();
        } else {
          await channel.sendJson(<String, dynamic>{'cmd': 'send_end', 'tid': tid});
          await _waitFor(tid, 'send_done', timeout: const Duration(seconds: 60));
          if (task.status != TaskStatus.canceled) task.complete();
        }
      } catch (e) {
        if (task.status == TaskStatus.canceled) {
          task.cancel();
        } else {
          task.fail('$e');
        }
      }
      onTask?.call(task);
    }));
  }

  void cancelTask(TransferTask task) {
    if (task.status == TaskStatus.active || task.status == TaskStatus.queued) {
      task.cancel();
    }
  }

  // ── shared list & downloads (server → client) ──

  void requestSharedList() {
    if (!connected) return;
    unawaited(channel.sendJson(<String, dynamic>{'cmd': 'list_shared'}));
  }

  Future<void> fetchFile(SharedFile sf) async {
    if (!connected) return;
    for (final d in _downloads.values) {
      if (d.task.fileName == sf.name && d.task.status == TaskStatus.active) return;
    }
    await channel.sendJson(<String, dynamic>{'cmd': 'fetch', 'id': sf.id});
  }

  void _handleSharedList(Map<String, dynamic> f) {
    final list = <SharedFile>[];
    final files = f['files'];
    if (files is List) {
      for (final e in files) {
        if (e is Map) {
          final id = e['id']?.toString() ?? '';
          final name = e['name']?.toString() ?? '';
          final size = e['size'] is int ? e['size'] as int : 0;
          if (id.isNotEmpty && name.isNotEmpty) {
            list.add(SharedFile(id: id, name: name, size: size, path: ''));
          }
        }
      }
    }
    if (onSharedList != null) onSharedList!(list);
  }

  void _handleFetchBegin(Map<String, dynamic> f) {
    final tid = f['tid']?.toString() ?? '';
    if (tid.isEmpty) return;
    final name = f['name']?.toString() ?? 'file';
    final size = f['size'] is int ? f['size'] as int : 0;
    final path = NetUtils.uniqueFilePath(receivedDir, name);
    final sink = File(path).openWrite();
    final task = TransferTask(
      tid: tid,
      peerName: serverName,
      direction: TaskDir.incoming,
      fileName: basenameOf(path),
      totalBytes: size,
    )..status = TaskStatus.active;
    _downloads[tid] = _IncomingDownload(sink, task, path);
    onTask?.call(task);
  }

  void _handleIncomingChunk(Map<String, dynamic> f) {
    final tid = f['tid']?.toString() ?? '';
    final b64 = f['b64'];
    final d = tid.isEmpty ? null : _downloads[tid];
    if (d == null || b64 is! String) return;
    try {
      final bytes = base64Decode(b64);
      d.sink.add(bytes);
      d.received += bytes.length;
      d.task.addProgress(bytes.length);
      onTask?.call(d.task);
    } catch (_) {
      d.task.fail('دادهٔ خراب رسید');
      onTask?.call(d.task);
    }
  }

  Future<void> _handleFetchEnd(Map<String, dynamic> f) async {
    final tid = f['tid']?.toString() ?? '';
    final d = tid.isEmpty ? null : _downloads.remove(tid);
    if (d == null) return;
    final ok = f['ok'] == true;
    try {
      await d.sink.flush();
      await d.sink.close();
      if (d.task.status == TaskStatus.canceled) {
        _deleteQuietly(d.path);
      } else if (ok) {
        d.task.complete();
        onReceived?.call(ReceivedFile(
          name: basenameOf(d.path),
          size: d.received,
          path: d.path,
          fromName: serverName,
          at: DateTime.now(),
        ));
      } else {
        d.task.fail(f['reason']?.toString() ?? 'دریافت ناموفق بود');
        _deleteQuietly(d.path);
      }
    } catch (e) {
      d.task.fail('$e');
    }
    onTask?.call(d.task);
  }

  // ── teardown ──

  void disconnect() {
    connected = false;
    try {
      unawaited(channel.sendJson(<String, dynamic>{'cmd': 'bye'}));
    } catch (_) {}
    Future<void>.delayed(const Duration(milliseconds: 150), () {
      try {
        _channel?.close();
      } catch (_) {}
    });
  }

  void _handleClosed(String reason) {
    connected = false;
    if (_closeNotified) return;
    _closeNotified = true;
    // fail everything in flight
    for (final w in _waiters) {
      if (!w.completer.isCompleted) w.completer.completeError(StateError(reason));
    }
    _waiters.clear();
    if (onClosed != null) onClosed!(reason);
  }

  void _deleteQuietly(String path) {
    try {
      File(path).deleteSync();
    } catch (_) {}
  }
}
