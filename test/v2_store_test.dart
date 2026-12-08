import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:fabric_ledger/store.dart';

void main(){
 sqfliteFfiInit();
 late Store s;
 setUp(()async{ s=await Store.open(inMemoryDatabasePath,factory:databaseFactoryFfi);await s.product({'name':'Silk'});await s.product({'name':'Lawn'});await s.contact({'name':'Buyer','kind':'Customer'}); });
 tearDown(()async=>s.db.close());
 test('failed multi-line sale rolls back every line and payment',()async{
   await s.purchase(1,50000,500);await s.purchase(2,1000,700);
   await expectLater(s.invoice(false,[const InvoiceLine(1,10000,2000),const InvoiceLine(2,2000,1000)],contact:1),throwsStateError);
   expect((await s.sales()).isEmpty,true);expect((await s.invoices()).isEmpty,true);
   final p=(await s.products()).firstWhere((r)=>r['id']==1);expect(p['stock'],50000);expect(p['value'],25000);
 });
 test('draft can be incomplete and does not change inventory',()async{
   await s.purchase(1,50000,500);final id=await s.saveRawDraft(false,{'lines':[{'product':1,'qty':'','rate':''}]},contact:1);
   expect((await s.sales()).isEmpty,true);expect((await s.invoices()).single['status'],'draft');
   await s.invoice(false,[const InvoiceLine(1,10000,2000)],contact:1,draftId:id);
   expect((await s.invoices()).single['status'],'posted');expect((await s.sales()).single['invoice_id'],id);
   expect((await s.products()).firstWhere((r)=>r['id']==1)['stock'],40000);
 });
 test('discounted batch preserves carrying cost and explicit roll selection',()async{
   await s.invoice(true,[const InvoiceLine(1,10000,500,discount:1000,roll:'R1'),const InvoiceLine(1,10000,1000,roll:'R2')]);
   final rows=await s.purchases();final r2=rows.firstWhere((r)=>r['roll_code']=='R2')['id'] as int;
   await s.invoice(false,[InvoiceLine(1,5000,2000,batch:r2)],contact:1);
   expect((await s.sales()).single['cost'],5000);expect((await s.products()).firstWhere((r)=>r['id']==1)['value'],9000);
   await s.sale(1,10000,2000);expect((await s.sales()).first['cost'],4000);
 });
 test('partial return and reversal restore allocated cost and reconcile refunds',()async{
   await s.purchase(1,10000,500);await s.purchase(1,10000,800);
   final id=await s.invoice(false,[const InvoiceLine(1,15000,2000,discount:1000)],contact:1,paid:20000);
   final sale=(await s.sales()).single;expect(sale['total'],29000);expect(sale['cost'],9000);
   expect((await s.invoiceBalance(id))['balance'],9000);
   await s.recordPayment(id,9000,'Cash');expect((await s.invoiceBalance(id))['balance'],0);
   await s.returnSale(sale['id'] as int,5000,'Returned fabric');
   expect((await s.sales()).first['cost'],-2500);
   expect((await s.invoiceBalance(id))['net'],19333);
   await s.recordPayment(id,9667,'Cash',refund:true);
   await s.reverseInvoice(id,'Cancel remainder');
   final b=await s.invoiceBalance(id);expect(b['net'],0);expect(b['balance'],-19333);
   await s.recordPayment(id,19333,'Cash',refund:true);expect((await s.invoiceBalance(id))['balance'],0);
   final p=(await s.products()).firstWhere((r)=>r['id']==1);expect(p['stock'],20000);expect(p['value'],13000);
   await expectLater(s.returnSale(sale['id'] as int,1,'Duplicate'),throwsStateError);
 });
 test('purchase reversal refuses to remove already sold stock',()async{
   final id=await s.invoice(true,[const InvoiceLine(1,10000,500)]);
   await s.sale(1,1000,2000);await expectLater(s.reverseInvoice(id,'Mistake'),throwsStateError);
   expect((await s.invoices()).single['status'],'posted');expect((await s.products()).firstWhere((r)=>r['id']==1)['stock'],9000);
   final b=(await s.purchases()).single;await s.returnPurchase(b['id'] as int,1000,'Supplier return');expect((await s.invoiceBalance(id))['balance'],-500);
 });
 test('portable backup restores and rejects broken allocations atomically',()async{
   await s.purchase(1,10000,500);await s.sale(1,1000,2000);final sale=(await s.sales()).single;await s.returnSale(sale['id'] as int,500,'Return');
   final saved=await s.snapshot();await s.expense('Transport',10000,'Delivery');await s.restore(saved);expect((await s.expenses()).isEmpty,true);
   final data=jsonDecode(saved) as Map;final batches=data['tables']['batches'] as List;(batches.first as Map)['remaining']=0;
   await expectLater(s.restore(jsonEncode(data)),throwsStateError);expect((await s.products()).firstWhere((r)=>r['id']==1)['stock'],9500);
 });
 test('bulk archive cannot hide stocked products and import is atomic',()async{
   await s.purchase(1,1000,500);await expectLater(s.bulkProducts({1,2},'ARCHIVE'),throwsStateError);
   expect((await s.products()).every((r)=>r['archived']==0),true);
   await expectLater(s.importStock([{'name':'New fabric','quantity_m':'2','rate_pkr_m':'5'},{'name':'Silk','quantity_m':'1','rate_pkr_m':'5'}]),throwsA(anything));
   expect((await s.products()).length,2);
 });
 test('cash input has exact cents',(){expect(amountOf('125.10'),12510);expect(()=>amountOf('1.001'),throwsFormatException);});
}
