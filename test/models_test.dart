import 'package:flutter_test/flutter_test.dart';
import 'package:peyvand/core/models.dart';

void main() {
  test('QR payload round-trip', () {
    const p = QrPayload(
      ssid: 'HomeNet-5G',
      ip: '192.168.4.24',
      port: 2121,
      token: 'K7Q2M9X4A1',
      pass: 'B4N7K2Q9',
    );
    final parsed = QrPayload.tryParse(p.encode());
    expect(parsed, isNotNull);
    expect(parsed!.ip, '192.168.4.24');
    expect(parsed.port, 2121);
    expect(parsed.token, 'K7Q2M9X4A1');
    expect(parsed.pass, 'B4N7K2Q9');
  });

  test('QR payload rejects foreign codes', () {
    expect(QrPayload.tryParse('https://example.com'), isNull);
    expect(QrPayload.tryParse('{"app":"other","ip":"1.2.3.4","token":"x"}'), isNull);
    expect(QrPayload.tryParse('not json at all'), isNull);
  });

  test('Persian digits and size formatting', () {
    expect(fa(12), '۱۲');
    expect(fmtSize(500), '۵۰۰ بایت');
    expect(fmtSize(2048), '۲.۰ کیلوبایت');
    expect(fmtSize(3 * 1024 * 1024), '۳.۰ مگابایت');
  });

  test('safe file names', () {
    expect(safeFileName('img:a?.jpg'), 'img_a_.jpg');
    expect(basenameOf(r'C:\Users\me\a.png'), 'a.png');
    expect(basenameOf('/home/user/x/y.zip'), 'y.zip');
  });

  test('history entry json round-trip', () {
    final h = HistoryEntry(
      id: 'a1',
      device: 'رازیان',
      dir: HistDir.send,
      files: 3,
      bytes: 123456,
      at: DateTime.fromMillisecondsSinceEpoch(1700000000000),
    );
    final back = HistoryEntry.fromJson(h.toJson());
    expect(back.device, 'رازیان');
    expect(back.dir, HistDir.send);
    expect(back.files, 3);
    expect(back.bytes, 123456);
  });
}
