import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/constants.dart';
import '../core/models.dart';
import '../core/net_utils.dart';

/// UDP-broadcast discovery for the Windows "computers on this LAN" list.
/// Any device currently hosting a Peyvand session answers the ping, so the
/// scanner can list every host's name + IP without typing or QR codes.
class DiscoveryService {
  /// Broadcast a ping and collect answers for [window] time.
  /// [excludeIp] removes this machine itself from the results.
  Future<List<DiscoveryHit>> scan({
    Duration window = const Duration(seconds: 4),
    String? excludeIp,
  }) async {
    final hits = <String, DiscoveryHit>{};
    try {
      final sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0, reuseAddress: true);
      sock.broadcastEnabled = true;
      final addrs = await NetUtils.broadcastAddresses();
      final ping = utf8.encode('PEYVAND_DISC_V1');
      for (final a in addrs) {
        try {
          sock.send(ping, InternetAddress(a), AppConst.udpPort);
        } catch (_) {}
      }
      StreamSubscription<RawSocketEvent>? sub;
      sub = sock.listen((event) {
        if (event != RawSocketEvent.read) return;
        final d = sock.receive();
        if (d == null) return;
        try {
          final msg = utf8.decode(d.data, allowMalformed: true);
          if (!msg.startsWith('PEYVAND_V1|')) return;
          final o = tryDecodeJson(msg.substring('PEYVAND_V1|'.length));
          if (o == null || o['app'] != AppConst.appTag) return;
          final token = o['token'];
          if (token is! String || token.isEmpty) return;
          final ip = d.address.address;
          if (excludeIp != null && ip == excludeIp) return;
          hits[ip] = DiscoveryHit(
            name: o['name'] is String ? o['name'] as String : 'کامپیوتر',
            ip: ip,
            port: o['port'] is int ? o['port'] as int : AppConst.tcpPort,
            token: token,
          );
        } catch (_) {}
      });
      await Future<void>.delayed(window);
      sub.cancel();
      sock.close();
    } catch (_) {}
    return hits.values.toList();
  }
}
