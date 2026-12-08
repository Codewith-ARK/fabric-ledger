import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fabric_ledger/design.dart';
import 'package:fabric_ledger/main.dart';
import 'package:fabric_ledger/store.dart';

void main() {
  sqfliteFfiInit();

  for (final size in const [Size(390, 844), Size(820, 1180), Size(1440, 900)]) {
    testWidgets('home layout fits at ${size.width.toInt()}px', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = (await tester.runAsync(
        () => Store.open(inMemoryDatabasePath, factory: databaseFactoryFfi),
      ))!;
      addTearDown(() => store.db.close());
      await tester.runAsync(() async {
        await store.product({'name': 'Silk'});
        await store.purchase(1, 50000, 500);
        await store.sale(1, 10000, 2000);
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: ledgerTheme(Brightness.light),
          home: Home(store, demo: true, onTheme: () {}, onDemo: () async {}),
        ),
      );
      // Let the real database futures settle, then build one frame.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await tester.pump(const Duration(milliseconds: 800));

      expect(tester.takeException(), isNull);
      expect(find.text('Your business at a glance'), findsOneWidget);
    });
  }
}
