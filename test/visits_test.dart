import 'dart:io';

import 'package:fieldlog/visits.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final now = DateTime(2026, 12, 18, 12);
  test(
    'failed delivery survives reopening and successful delivery stops retries',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      final path = '${dir.path}/log.db';
      var store = await Visits.open(databaseFactoryFfi, path);
      final id = await store.save('Corner shop', 'Closed', 'Back Friday', now);
      await store.sync((_) async => throw const SocketException('offline'));
      await store.db.close();
      store = await Visits.open(databaseFactoryFfi, path);
      final row = (await store.today(now)).single;
      expect(row['synced'], 0);
      expect(row['note'], 'Back Friday');
      final sent = <Object?>[];
      for (var i = 0; i < 2; i++) {
        await store.sync((v) async {
          sent.add(v['id']);
        });
      }
      expect(sent, [id]);
      expect((await store.today(now)).single['synced'], 1);
      await store.db.close();
      await dir.delete(recursive: true);
    },
  );
  test(
    'midnight filters the screen but never drops old pending visits',
    () async {
      final store = await Visits.open(databaseFactoryFfi, inMemoryDatabasePath);
      await store.save('Old', 'Closed', '', DateTime(2026, 12, 17, 23, 59));
      await store.save('New', 'Closed', '', DateTime(2026, 12, 18));
      expect((await store.today(now)).single['shop'], 'New');
      final sent = <Object?>[];
      await store.sync((v) async {
        sent.add(v['shop']);
      });
      expect(sent, ['Old', 'New']);
      await store.db.close();
    },
  );
}
