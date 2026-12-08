import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fabric_ledger/design.dart';

void main() {
  for (final width in [360.0, 1200.0]) {
    testWidgets('adaptive table at $width with pagination', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(theme: ledgerTheme(Brightness.light), home: Scaffold(body: SingleChildScrollView(child: LedgerTable(['Fabric'], List.generate(11, (i) => [Text('Fabric $i')]))))));
      expect(find.text('Fabric 0'), findsOneWidget);
      expect(find.text('Fabric 10'), findsNothing);
      await tester.ensureVisible(find.byTooltip('Next page'));
      await tester.tap(find.byTooltip('Next page'));
      await tester.pumpAndSettle();
      expect(find.text('Fabric 10'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
