import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fabric_ledger/commerce.dart';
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

  testWidgets('quick actions fit on a short screen with reduced motion', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 350);
    addTearDown(tester.view.reset);
    final store = (await tester.runAsync(
      () => Store.open(inMemoryDatabasePath, factory: databaseFactoryFfi),
    ))!;
    addTearDown(() => store.db.close());
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Home(store, demo: true, onTheme: () {}, onDemo: () async {}),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(
      tester.widget<BottomSheet>(find.byType(BottomSheet)).enableDrag,
      true,
    );
    expect(find.text('New sale').hitTestable(), findsOneWidget);
    expect(find.text('Global search').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('New sale').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Add a fabric first'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton).hitTestable(), findsOneWidget);
  });

  testWidgets('mobile invoice can post with keyboard insets and return saved', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 600);
    addTearDown(tester.view.reset);
    final store = (await tester.runAsync(() async {
      final store = await Store.open(
        inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      await store.product({'name': 'Silk'});
      return store;
    }))!;
    addTearDown(() => store.db.close());
    final products = (await tester.runAsync(store.products))!;
    final navigator = GlobalKey<NavigatorState>();
    bool? saved;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                saved = await openInvoiceEditor(
                  context,
                  store,
                  true,
                  products,
                  [],
                  [],
                  [],
                );
              },
              child: const Text('Open invoice'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open invoice'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    for (final (label, value) in [
      ('Quantity', '2'),
      ('Rate (PKR / m)', '10'),
    ]) {
      final field = find.widgetWithText(TextField, label);
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
      await tester.pumpAndSettle();
    }
    final post = find.text('Post & add another');
    await tester.ensureVisible(post);
    await tester.pumpAndSettle();
    expect(post.hitTestable(), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(post);
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pumpAndSettle();
    expect(find.text('Invoice #1 saved'), findsOneWidget);
    await navigator.currentState!.maybePop();
    await tester.pumpAndSettle();
    expect(saved, true);
    expect(tester.takeException(), isNull);
  });
}
