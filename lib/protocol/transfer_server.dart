import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

import '../core/constants.dart';
import '../core/models.dart';
import '../core/net_utils.dart';
import 'frame_codec.dart';

class _IncomingWrite {
  _IncomingWrite(this.sink, this.task, this.path);
  final IOSink sink;
  final TransferTask task;
  final String path;
  int received = 0;
  bool canceled = false;
}

/// The hosting side of a Peyvand session.
///
/// - Accepts up to [AppConst.maxPeers] encrypted client sessions on TCP :2121
/// - Announces itself on UDP :2122 for the Windows "computers on this LAN" list
/// - Pushes shared files to peers and receives files from them (bidirectional)
class TransferServer {
  TransferServer({
    required this.name,
    required this.token,
    required this.receivedDir,
    required this.ssid,
    this.hotspotPass,
    this.isPc = false,
  });

  final String name;
  final String token;
  final String receivedDir;
  final String ssid;
  final String? hotspotPass;
  final bool isPc;

  ServerSocket? _tcp;
  RawDatagramSocket? _udp;
  final _x25519 = X25519();
  SimpleKeyPair? _kp;

  final Map<String, _ServerConn> _conns = {};
  final List<SharedFile> shared = [];
  int _nextFileId = 1;

  int port = AppConst.tcpPort;

  void Function(PeerInfo peer)? onPeerConnected;
  void Function(String peerId)? onPeerDisconnected;
  void Function(TransferTask task)? onTask;
  void Function(ReceivedFile file)? onReceived;
  void Function(String message)? onLog;

  Future<void> start() async {
    _kp = await _x25519.newKeyPair();
    for (var i = 0; i < AppConst.tcpPortTries; i++) {
      final p = AppConst.tcpPort + i;
      try {
        _tcp = await ServerSocket.bind(InternetAddress.anyIPv4, p);
        port = p;
        break;
      } catch (_) {
        if (i == AppConst.tcpPortTries - 1) rethrow;
      }
    }
    _tcp!.listen(_accept, onError: (Object _) {});
    _startUdp();
  }

  void _startUdp() {
    () async {
      try {
        final udp = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          AppConst.udpPort,
          reuseAddress: true,
        );
        _udp = udp;
        udp.listen((RawSocketEvent event) {
          if (event != RawSocketEvent.read) return;
          final d = udp.receive();
          if (d == null) return;
          try {
            final msg = utf8.decode(d.data, allowMalformed: true);
            if (!msg.startsWith('PEYVAND_DISC')) return;
            final announce = jsonEncode(<String, dynamic>{
              'app': AppConst.appTag,
              'name': name,
              'port': port,
              'token': token,
              if (isPc) 'pc': 1,
            });
            udp.send(utf8.encode('PEYVAND_V1|$announce'), d.address, d.port);
          } catch (_) {}
        });
      } catch (e) {
        onLog?.call('announce: $e');
      }
    }();
  }

  void _accept(Socket s) {
    final conn = _ServerConn(s);
    _conns[conn.id] = conn;
    conn.channel.onFrame = (f) => _onFrame(conn, f);
    conn.channel.onDone = () => _drop(conn);
    conn.channel.onError = (Object e) => _drop(conn);
    conn.authTimer = Timer(AppConst.authTimeout, () {
      if (!conn.authed) _drop(conn);
    });
  }

  Future<void> _onFrame(_ServerConn conn, Map<String, dynamic> f) async {
    if (!conn.authed) {
      await _handleAuth(conn, f);
      return;
    }
    switch (f['cmd']) {
      case 'send_meta':
        _onSendMeta(conn, f);
        break;
      case 'chunk':
        _onChunk(conn, f);
        break;
      case 'send_end':
        unawaited(_onSendEnd(conn, f));
        break;
      case 'cancel':
        _onCancel(conn, f);
        break;
      case 'list_shared':
        _sendSharedList(conn);
        break;
      case 'fetch':
        _onFetchRequest(conn, f);
        break;
      case 'ping':
        unawaited(conn.channel.sendJson(<String, dynamic>{'cmd': 'pong'}));
        break;
      case 'bye':
        _drop(conn);
        break;
      default:
        break;
    }
  }

  Future<void> _handleAuth(_ServerConn conn, Map<String, dynamic> f) async {
    try {
      if (f['cmd'] != 'auth') throw StateError('expected auth');
      if (f['token'] != token) {
        await conn.channel.sendJson(<String, dynamic>{'cmd': 'auth_err', 'reason': 'invalid_token'});
        onLog?.call('یک دستگاه با رمز نادرست تلاش کرد وصل شود');
        _drop(conn);
        return;
      }
      if (_authedCount() >= AppConst.maxPeers) {
        await conn.channel.sendJson(<String, dynamic>{'cmd': 'auth_err', 'reason': 'session_full'});
        _drop(conn);
        return;
      }
      final pubB64 = f['pub'];
      if (pubB64 is! String) throw StateError('no pub');
      final clientPub = SimplePublicKey(base64Decode(pubB64), type: KeyPairType.x25519);
      final shared = await _x25519.sharedSecretKey(keyPair: _kp!, remotePublicKey: clientPub);
      final keyBytes = await shared.extractBytes();
      final myPub = await _kp!.extractPublicKey();
      final n = f['name'];
      conn.peerName = n is String && n.trim().isNotEmpty ? n.trim() : 'گیرنده';
      await conn.channel.sendJson(<String, dynamic>{
        'cmd': 'auth_ok',
        'pub': base64Encode(myPub.bytes),
        'name': name,
      });
      conn.channel.useKey(keyBytes);
      conn.authed = true;
      conn.authTimer?.cancel();
      onPeerConnected?.call(PeerInfo(
        id: conn.id,
        name: conn.peerName,
        ip: conn.ip,
        since: DateTime.now(),
      ));
      _sendSharedList(conn);
    } catch (_) {
      _drop(conn);
    }
  }

  int _authedCount() {
    var n = 0;
    for (final c in _conns.values) {
      if (c.authed) n++;
    }
    return n;
  }

  // ── receiving files from a peer ──

  void _onSendMeta(_ServerConn conn, Map<String, dynamic> f) {
    final tid = f['tid']?.toString() ?? '';
    if (tid.isEmpty) return;
    final fname = f['name']?.toString() ?? 'file';
    final size = f['size'] is int ? f['size'] as int : 0;
    final path = NetUtils.uniqueFilePath(receivedDir, fname);
    final sink = File(path).openWrite();
    final task = TransferTask(
      tid: tid,
      peerName: conn.peerName,
      direction: TaskDir.incoming,
      fileName: basenameOf(path),
      totalBytes: size,
    )..status = TaskStatus.active;
    conn.incoming[tid] = _IncomingWrite(sink, task, path);
    onTask?.call(task);
    unawaited(conn.channel.sendJson(<String, dynamic>{'cmd': 'send_ok', 'tid': tid}));
  }

  void _onChunk(_ServerConn conn, Map<String, dynamic> f) {
    final tid = f['tid']?.toString() ?? '';
    final b64 = f['b64'];
    final w = tid.isEmpty ? null : conn.incoming[tid];
    if (w == null || b64 is! String) return;
    if (w.canceled) return;
    try {
      final bytes = base64Decode(b64);
      w.sink.add(bytes); // synchronous buffering preserves order
      w.received += bytes.length;
      w.task.addProgress(bytes.length);
      onTask?.call(w.task);
    } catch (_) {
      w.task.fail('دادهٔ خراب رسید');
      onTask?.call(w.task);
    }
  }

  Future<void> _onSendEnd(_ServerConn conn, Map<String, dynamic> f) async {
    final tid = f['tid']?.toString() ?? '';
    final w = tid.isEmpty ? null : conn.incoming.remove(tid);
    if (w == null) return;
    try {
      await w.sink.flush();
      await w.sink.close();
      if (w.canceled) {
        w.task.cancel();
        _deleteQuietly(w.path);
        await conn.channel.sendJson(<String, dynamic>{'cmd': 'send_err', 'tid': tid, 'reason': 'canceled'});
      } else if (w.task.totalBytes > 0 && w.received != w.task.totalBytes) {
        w.task.fail('فایل ناقص رسید');
        _deleteQuietly(w.path);
        await conn.channel.sendJson(<String, dynamic>{'cmd': 'send_err', 'tid': tid, 'reason': 'incomplete'});
      } else {
        w.task.complete();
        onReceived?.call(ReceivedFile(
          name: basenameOf(w.path),
          size: w.received,
          path: w.path,
          fromName: conn.peerName,
          at: DateTime.now(),
        ));
        await conn.channel.sendJson(<String, dynamic>{'cmd': 'send_done', 'tid': tid});
      }
    } catch (e) {
      w.task.fail('$e');
      try {
        await conn.channel.sendJson(<String, dynamic>{'cmd': 'send_err', 'tid': tid, 'reason': 'error'});
      } catch (_) {}
    }
    onTask?.call(w.task);
  }

  void _onCancel(_ServerConn conn, Map<String, dynamic> f) {
    final tid = f['tid']?.toString() ?? '';
    if (tid.isEmpty) return;
    final w = conn.incoming[tid];
    if (w != null) {
      w.canceled = true;
      w.task.cancel();
      onTask?.call(w.task);
      return;
    }
    final out = conn.outgoing[tid];
    if (out != null && out.status == TaskStatus.active) {
      out.cancel();
      onTask?.call(out);
    }
  }

  // ── pushing files to peers (send-all / per-peer) ──

  void _onFetchRequest(_ServerConn conn, Map<String, dynamic> f) {
    final id = f['id']?.toString() ?? '';
    final sf = shared.firstWhere(
      (s) => s.id == id,
      orElse: () => SharedFile(id: '', name: '', size: 0, path: ''),
    );
    if (sf.id.isEmpty) {
      unawaited(conn.channel.sendJson(<String, dynamic>{'cmd': 'fetch_end', 'tid': genTid(), 'ok': false, 'reason': 'not_found'}));
      return;
    }
    unawaited(_push(conn, sf));
  }

  Future<void> _push(_ServerConn conn, SharedFile sf) async {
    final tid = genTid();
    final task = TransferTask(
      tid: tid,
      peerName: conn.peerName,
      direction: TaskDir.outgoing,
      fileName: sf.name,
      totalBytes: sf.size,
    )..status = TaskStatus.active;
    conn.outgoing[tid] = task;
    onTask?.call(task);
    try {
      final file = File(sf.path);
      await conn.channel.sendJson(<String, dynamic>{
        'cmd': 'fetch_begin', 'tid': tid, 'name': sf.name, 'size': sf.size,
      });
      await for (final chunk in file.openRead()) {
        if (conn.closed || task.status == TaskStatus.canceled) break;
        await conn.channel.sendJson(<String, dynamic>{'cmd': 'chunk', 'tid': tid, 'b64': base64Encode(chunk)});
        task.addProgress(chunk.length);
        onTask?.call(task);
      }
      if (task.status == TaskStatus.canceled) {
        await conn.channel.sendJson(<String, dynamic>{'cmd': 'fetch_end', 'tid': tid, 'ok': false, 'reason': 'canceled'});
      } else if (conn.closed) {
        task.fail('اتصال قطع شد');
      } else {
        await conn.channel.sendJson(<String, dynamic>{'cmd': 'fetch_end', 'tid': tid, 'ok': true});
        task.complete();
      }
    } catch (e) {
      task.fail('$e');
      try {
        await conn.channel.sendJson(<String, dynamic>{'cmd': 'fetch_end', 'tid': tid, 'ok': false, 'reason': 'error'});
      } catch (_) {}
    }
    conn.outgoing.remove(tid);
    onTask?.call(task);
  }

  void pushSharedToAll(List<SharedFile> files) {
    for (final c in _conns.values) {
      if (!c.authed) continue;
      for (final sf in files) {
        unawaited(_push(c, sf));
      }
    }
  }

  void pushSharedToPeer(String peerId, List<SharedFile> files) {
    final c = _conns[peerId];
    if (c == null || !c.authed) return;
    for (final sf in files) {
      unawaited(_push(c, sf));
    }
  }

  // ── shared list management ──

  Future<SharedFile> addShared(String path) async {
    final sf = SharedFile(
      id: '${_nextFileId++}',
      name: basenameOf(path),
      size: await File(path).length(),
      path: path,
    );
    shared.add(sf);
    _broadcastSharedList();
    return sf;
  }

  void _broadcastSharedList() {
    for (final c in _conns.values) {
      if (c.authed) _sendSharedList(c);
    }
  }

  void _sendSharedList(_ServerConn c) {
    unawaited(c.channel.sendJson(<String, dynamic>{
      'cmd': 'shared_list',
      'files': shared
          .map((s) => <String, dynamic>{'id': s.id, 'name': s.name, 'size': s.size})
          .toList(),
    }));
  }

  // ── teardown ──

  void _drop(_ServerConn conn) {
    if (conn.closed) return;
    conn.closed = true;
    conn.authTimer?.cancel();
    _conns.remove(conn.id);
    unawaited(_cleanupConn(conn));
    conn.channel.close();
    if (conn.authed) onPeerDisconnected?.call(conn.id);
  }

  Future<void> _cleanupConn(_ServerConn conn) async {
    for (final w in conn.incoming.values) {
      try {
        await w.sink.flush();
        await w.sink.close();
      } catch (_) {}
      if (w.task.status == TaskStatus.active) {
        w.task.fail('اتصال قطع شد');
        _deleteQuietly(w.path);
        onTask?.call(w.task);
      }
    }
    for (final t in conn.outgoing.values) {
      if (t.status == TaskStatus.active) {
        t.fail('اتصال قطع شد');
        onTask?.call(t);
      }
    }
    conn.incoming.clear();
    conn.outgoing.clear();
  }

  Future<void> close() async {
    try {
      _udp?.close();
    } catch (_) {}
    try {
      await _tcp?.close();
    } catch (_) {}
    for (final c in List<_ServerConn>.from(_conns.values)) {
      _drop(c);
    }
  }

  void _deleteQuietly(String path) {
    try {
      File(path).deleteSync();
    } catch (_) {}
  }
}

class _ServerConn {
  _ServerConn(this.socket) {
    channel = SecureChannel(socket);
    ip = socket.remoteAddress.address;
  }

  final Socket socket;
  late final SecureChannel channel;
  final String id = genTid();
  late String ip;
  String peerName = 'گیرنده';
  bool authed = false;
  bool closed = false;
  Timer? authTimer;
  final Map<String, _IncomingWrite> incoming = {};
  final Map<String, TransferTask> outgoing = {};
}
