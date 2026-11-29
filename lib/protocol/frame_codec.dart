import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Length-prefixed JSON framing with optional AES-256-GCM encryption.
///
/// Wire format: [4-byte big-endian length][payload]
/// The payload is plain UTF-8 JSON during the auth handshake; after the key
/// is enabled it becomes [12-byte nonce][16-byte MAC][AES-GCM ciphertext].
class SecureChannel {
  SecureChannel(this._socket) {
    _socket.listen(_onData, onDone: _onDone, onError: _onError, cancelOnError: true);
  }

  final Socket _socket;
  final AesGcm _aes = AesGcm.with256bits();
  SecretKey? _key;
  Uint8List _noncePrefix = Uint8List(8);
  int _counter = 0;
  bool _closed = false;
  final List<int> _acc = <int>[];

  /// Frames are processed strictly in order — the handshake frame must fully
  /// finish (including key setup) before any encrypted frame is decoded.
  /// The [onFrame] handler itself is awaited, so handler-side async work
  /// (like the ECDH derivation) can never race with the next frame.
  Future<void> _procQueue = Future<void>.value();

  FutureOr<void> Function(Map<String, dynamic> frame)? onFrame;
  void Function()? onDone;
  void Function(Object error)? onError;

  bool get encrypted => _key != null;
  bool get closed => _closed;

  /// Enable encryption from this point on. Both sides derive the same key
  /// from the X25519 shared secret, so no key material ever travels on wire.
  void useKey(List<int> keyBytes) {
    _key = SecretKey(List<int>.from(keyBytes));
    final rnd = Random.secure();
    _noncePrefix = Uint8List.fromList(List<int>.generate(8, (_) => rnd.nextInt(256)));
    _counter = 0;
  }

  /// Outbound FIFO queue — two overlapping sends (e.g. a response while a
  /// chunk stream is flushing) must never interleave on the same socket:
  /// IOSink.add() throws while a flush() is still in flight.
  Future<void> _sendQueue = Future<void>.value();

  Future<void> sendJson(Map<String, dynamic> json) {
    if (_closed) return Future<void>.value();
    _sendQueue = _sendQueue.then((_) => _doSend(json)).catchError((Object e) {
      _fail(e);
    });
    return _sendQueue;
  }

  Future<void> _doSend(Map<String, dynamic> json) async {
    if (_closed) return;
    var payload = Uint8List.fromList(utf8.encode(jsonEncode(json)));
    final key = _key;
    if (key != null) {
      final nonce = _nextNonce();
      final box = await _aes.encrypt(payload, secretKey: key, nonce: nonce);
      final b = BytesBuilder();
      b.add(nonce);
      b.add(box.mac.bytes);
      b.add(box.cipherText);
      payload = b.toBytes();
    }
    final header = ByteData(4)..setUint32(0, payload.length, Endian.big);
    _socket.add(header.buffer.asUint8List());
    _socket.add(payload);
    await _socket.flush();
  }

  Uint8List _nextNonce() {
    final out = Uint8List(12);
    out.setRange(0, 8, _noncePrefix);
    final c = _counter++;
    out[8] = (c >> 24) & 0xff;
    out[9] = (c >> 16) & 0xff;
    out[10] = (c >> 8) & 0xff;
    out[11] = c & 0xff;
    return out;
  }

  void _onData(Uint8List data) {
    _acc.addAll(data);
    _drain();
  }

  void _drain() {
    while (_acc.length >= 4 && !_closed) {
      final len = (_acc[0] << 24) | (_acc[1] << 16) | (_acc[2] << 8) | _acc[3];
      if (len <= 0 || len > 96 * 1024 * 1024) {
        _fail(const FormatException('bad frame length'));
        return;
      }
      if (_acc.length < 4 + len) return;
      final frame = Uint8List.fromList(_acc.sublist(4, 4 + len));
      _acc.removeRange(0, 4 + len);
      _enqueue(frame);
    }
  }

  void _enqueue(Uint8List frame) {
    unawaited(
      _procQueue = _procQueue.then((_) => _processFrame(frame)).catchError((Object e) {
        _fail(e);
      }),
    );
  }

  Future<void> _processFrame(Uint8List frame) async {
    if (_closed) return;
    try {
      final key = _key;
      Uint8List plain;
      if (key == null) {
        plain = frame;
      } else {
        if (frame.length < 12 + 16) throw const FormatException('short frame');
        final nonce = Uint8List.sublistView(frame, 0, 12);
        final mac = Mac(Uint8List.sublistView(frame, 12, 28));
        final ct = Uint8List.sublistView(frame, 28);
        final clear = await _aes.decrypt(SecretBox(ct, nonce: nonce, mac: mac), secretKey: key);
        plain = Uint8List.fromList(clear);
      }
      final obj = jsonDecode(utf8.decode(plain));
      final h = onFrame;
      if (obj is Map<String, dynamic> && h != null) {
        await h(obj);
      }
    } catch (e) {
      _fail(e);
    }
  }

  void _onDone() {
    if (_closed) return;
    _closed = true;
    onDone?.call();
  }

  void _onError(Object e) {
    if (_closed) return;
    _closed = true;
    onError?.call(e);
  }

  void _fail(Object e) {
    if (_closed) return;
    _closed = true;
    _socket.destroy();
    onError?.call(e);
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _socket.destroy();
  }
}
