import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:fabric_ledger/store.dart';
void main(){
  sqfliteFfiInit();
  test('large money calculations remain exact', () {
    expect(moneyFor(9999999, 9999999900), 99999989000000);
  });
  test('unit normalization',(){expect(lengthOf('100','cm'),1000);expect(rateOf('0.05','cm'),500);expect(()=>lengthOf('0','m'),throwsFormatException);});
  test('FIFO, overselling and atomic stock',()async{final s=await Store.open(inMemoryDatabasePath,factory:databaseFactoryFfi);try{await s.product({'name':'Silk'});await s.purchase(1,50000,500);await s.sale(1,10000,2000);expect((await s.sales()).first['cost'],5000);expect((await s.products()).first['stock'],40000);await s.purchase(1,10000,800);await s.sale(1,45000,2000);expect((await s.sales()).first['cost'],24000);await expectLater(s.sale(1,6000,2000),throwsStateError);expect((await s.products()).first['stock'],5000);expect((await s.products()).first['value'],4000);expect((await s.sales()).length,2);}finally{await s.db.close();}});
  test('rounding preserves batch cost',()async{final s=await Store.open(inMemoryDatabasePath,factory:databaseFactoryFfi);try{await s.product({'name':'Silk'});await s.purchase(1,1000,1);for(var i=0;i<10;i++){await s.sale(1,100,1);}expect((await s.sales()).fold<int>(0,(a,r)=>a+(r['cost'] as int)),1);expect((await s.products()).first['value'],0);}finally{await s.db.close();}});
}
