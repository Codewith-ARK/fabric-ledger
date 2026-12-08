import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fabric_ledger/dashboard.dart';
import 'package:fabric_ledger/design.dart';
void main(){
 test('period includes start and excludes end',(){final start=DateTime(2026,1,1),end=DateTime(2026,1,2);final rows=<Record>[{'date':start.toIso8601String(),'total':100},{'date':end.toIso8601String(),'total':200}];expect(total(periodRows(rows,start,end),'total'),100);});
 for(final width in [360.0,1200.0]){testWidgets('dashboard renders and switches period at $width',(tester)async{await tester.binding.setSurfaceSize(Size(width,1400));addTearDown(()=>tester.binding.setSurfaceSize(null));final now=DateTime.now();await tester.pumpWidget(MaterialApp(theme:ledgerTheme(Brightness.light),home:Scaffold(body:SingleChildScrollView(child:Dashboard(products:[{'id':1,'name':'Silk','stock':40000,'value':20000,'threshold':50000}],sales:[{'product':1,'name':'Silk','quantity':10000,'total':20000,'cost':5000,'date':now.toIso8601String()}],purchases:[],onSale:(){},onPurchase:(){},onAdd:(){},onInventory:(){},onSales:(){},onRestock:(_){})))));await tester.pumpAndSettle();expect(find.text('Rs. 150.00'),findsOneWidget);await tester.tap(find.text('30 days'));await tester.pumpAndSettle();expect(find.text('Revenue & gross profit'),findsOneWidget);expect(tester.takeException(),isNull);});}
}
