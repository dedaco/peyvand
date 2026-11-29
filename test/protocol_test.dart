import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:peyvand/core/models.dart';
import 'package:peyvand/protocol/transfer_client.dart';
import 'package:peyvand/protocol/transfer_server.dart';

void main() {
  test(
    'end-to-end encrypted session: auth, shared list, push, receive, send-back',
    () async {
      final base = await Directory.systemTemp.createTemp('peyvand_test');
      final recvDir = '${base.path}${Platform.pathSeparator}recv';
      Directory(recvDir).createSync(recursive: true);

      final server = TransferServer(
        name: 'TestHost',
        token: 'TESTTOKEN1234',
        receivedDir: recvDir,
        ssid: 'TestNet',
      );
      await server.start();
      expect(server.port, greaterThanOrEqualTo(2121));

      // a 300 KB file with known content is added to the shared list
      final src = File('${base.path}${Platform.pathSeparator}hello.bin');
      final data = List<int>.generate(300000, (i) => i % 251);
      src.writeAsBytesSync(data);
      final sf = await server.addShared(src.path);
      expect(sf.size, 300000);

      final client = TransferClient(myName: 'TestPhone', receivedDir: recvDir);

      final listDone = Completer<List<SharedFile>>();
      client.onSharedList = (l) {
        if (!listDone.isCompleted) listDone.complete(l);
      };

      final inDone = Completer<TransferTask>();
      client.onTask = (t) {
        if (t.direction == TaskDir.incoming && t.status == TaskStatus.done && !inDone.isCompleted) {
          inDone.complete(t);
        }
      };

      // wrong token must be rejected
      final badClient = TransferClient(myName: 'BadPhone', receivedDir: recvDir);
      await expectLater(
        badClient.connect('127.0.0.1', server.port, 'WRONGTOKEN99'),
        throwsA(anything),
      );

      // correct token connects and handshakes (ECDH + AES-GCM)
      await client.connect('127.0.0.1', server.port, 'TESTTOKEN1234');
      expect(client.connected, isTrue);
      expect(client.serverName, 'TestHost');

      client.requestSharedList();
      final list = await listDone.future.timeout(const Duration(seconds: 15));
      expect(list, isNotEmpty);
      expect(list.first.name, 'hello.bin');

      // server pushes the file to the client (fetch flow)
      await client.fetchFile(list.first);
      final t1 = await inDone.future.timeout(const Duration(seconds: 30));
      expect(t1.doneBytes, 300000);
      final saved = File('$recvDir${Platform.pathSeparator}hello.bin').readAsBytesSync();
      expect(saved.length, 300000);
      expect(saved[100], 100 % 251);
      expect(saved[299999], 299999 % 251);

      // client sends a file back to the server (bidirectional)
      final outDone = Completer<TransferTask>();
      server.onTask = (t) {
        if (t.direction == TaskDir.incoming && t.status == TaskStatus.done && !outDone.isCompleted) {
          outDone.complete(t);
        }
      };
      ReceivedFile? gotFile;
      server.onReceived = (f) => gotFile = f;
      final back = File('${base.path}${Platform.pathSeparator}back.bin');
      back.writeAsBytesSync(List<int>.generate(150000, (i) => (i * 7) % 256));
      await client.sendFile(back.path);
      final t2 = await outDone.future.timeout(const Duration(seconds: 30));
      expect(t2.doneBytes, 150000);
      expect(gotFile, isNotNull);
      expect(gotFile!.name, 'back.bin');
      final savedBack = File('$recvDir${Platform.pathSeparator}back.bin').readAsBytesSync();
      expect(savedBack.length, 150000);
      expect(savedBack[55], (55 * 7) % 256);

      client.disconnect();
      await server.close();

      try {
        base.deleteSync(recursive: true);
      } catch (_) {}
    },
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
