import 'package:sqflite/sqflite.dart';

int moneyFor(int length, int rate) => ((BigInt.from(length) * BigInt.from(rate) + BigInt.from(500)) ~/ BigInt.from(1000)).toInt();
int lengthOf(String value, String unit) {
  final n = double.tryParse(value);
  if (n == null || !n.isFinite || n <= 0 || n > 10000) throw FormatException('Enter a valid positive quantity');
  final mm = n * (unit == 'cm' ? 10 : 1000);
  if ((mm - mm.round()).abs() > 0.000001 || mm.round() == 0) throw FormatException('Minimum precision is 1 mm');
  return mm.round();
}
int rateOf(String value, String unit) {
  final n = double.tryParse(value);
  if (n == null || !n.isFinite || n < 0 || n > 1000000) throw FormatException('Enter a valid rate');
  final p = n * 100;
  if ((p-p.round()).abs() > 0.000001) throw FormatException('Use at most two currency decimals');
  return p.round() * (unit == 'cm' ? 100 : 1);
}
class Store {
  final Database db;
  Store(this.db);
  static Future<Store> open(String path, {DatabaseFactory? factory}) async {
    final d = await (factory ?? databaseFactory).openDatabase(path, options: OpenDatabaseOptions(version: 1, onConfigure: (d) async {await d.execute('PRAGMA foreign_keys=ON');}, onCreate: (d,v) async {
      for(final sql in [
        'CREATE TABLE products(id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE COLLATE NOCASE, sku TEXT NOT NULL DEFAULT \'\', category TEXT NOT NULL DEFAULT \'\', threshold INTEGER NOT NULL DEFAULT 0, archived INTEGER NOT NULL DEFAULT 0)',
        'CREATE TABLE contacts(id INTEGER PRIMARY KEY, name TEXT NOT NULL, kind TEXT NOT NULL, phone TEXT NOT NULL DEFAULT \'\')',
        'CREATE TABLE batches(id INTEGER PRIMARY KEY, product INTEGER NOT NULL REFERENCES products(id), quantity INTEGER NOT NULL CHECK(quantity>0), remaining INTEGER NOT NULL CHECK(remaining>=0 AND remaining<=quantity), rate INTEGER NOT NULL CHECK(rate>=0), total INTEGER NOT NULL, date TEXT NOT NULL, contact INTEGER REFERENCES contacts(id), note TEXT NOT NULL, kind TEXT NOT NULL DEFAULT \'purchase\')',
        'CREATE TABLE sales(id INTEGER PRIMARY KEY, product INTEGER NOT NULL REFERENCES products(id), quantity INTEGER NOT NULL CHECK(quantity>0), rate INTEGER NOT NULL CHECK(rate>=0), total INTEGER NOT NULL, cost INTEGER NOT NULL, date TEXT NOT NULL, contact INTEGER REFERENCES contacts(id), note TEXT NOT NULL, kind TEXT NOT NULL DEFAULT \'sale\')',
        'CREATE TABLE allocations(id INTEGER PRIMARY KEY, sale INTEGER NOT NULL REFERENCES sales(id), batch INTEGER NOT NULL REFERENCES batches(id), quantity INTEGER NOT NULL, cost INTEGER NOT NULL)',
        'CREATE INDEX batch_fifo ON batches(product,id)',
        'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)'
      ]) {await d.execute(sql);}
    }));
    return Store(d);
  }
  Future<List<Map<String,Object?>>> products() => db.rawQuery('SELECT p.*, COALESCE(SUM(b.remaining),0) stock, COALESCE(SUM(b.total - CAST((b.quantity-b.remaining)*b.rate+500 AS INTEGER)/1000),0) value FROM products p LEFT JOIN batches b ON b.product=p.id GROUP BY p.id ORDER BY p.name');
  Future<List<Map<String,Object?>>> contacts() => db.query('contacts',orderBy:'name');
  Future<List<Map<String,Object?>>> purchases() => db.rawQuery('SELECT b.*,p.name,c.name contact_name FROM batches b JOIN products p ON p.id=b.product LEFT JOIN contacts c ON c.id=b.contact ORDER BY b.id DESC');
  Future<List<Map<String,Object?>>> sales() => db.rawQuery('SELECT s.*,p.name,c.name contact_name FROM sales s JOIN products p ON p.id=s.product LEFT JOIN contacts c ON c.id=s.contact ORDER BY s.id DESC');
  Future<void> product(Map<String,Object?> data, [int? id]) async {if(id==null){await db.insert('products',data);}else{await db.update('products',data,where:'id=?',whereArgs:[id]);}}
  Future<void> contact(Map<String,Object?> data,[int? id]) async {if(id==null){await db.insert('contacts',data);}else{await db.update('contacts',data,where:'id=?',whereArgs:[id]);}}
  Future<void> purchase(int product,int qty,int rate,{int? contact,String note='',String kind='purchase'}) async {
    if(qty<=0 || rate<0) throw StateError('Invalid quantity or rate');
    await db.transaction((t) async {
      final p=await t.query('products',where:'id=? AND archived=0',whereArgs:[product]); if(p.isEmpty) throw StateError('Product is unavailable');
      await t.insert('batches',{'product':product,'quantity':qty,'remaining':qty,'rate':rate,'total':moneyFor(qty,rate),'date':DateTime.now().toIso8601String(),'contact':contact,'note':note,'kind':kind});
    });
  }
  Future<void> sale(int product,int qty,int rate,{int? contact,String note='',String kind='sale'}) async {
    if(qty<=0 || rate<0) throw StateError('Invalid quantity or rate');
    await db.transaction((t) async {
      final p=await t.query('products',where:'id=? AND archived=0',whereArgs:[product]); if(p.isEmpty) throw StateError('Product is unavailable');
      final batches=await t.query('batches',where:'product=? AND remaining>0',whereArgs:[product],orderBy:'id');
      final stock=batches.fold<int>(0,(a,b)=>a+(b['remaining'] as int));
      if(stock<qty) throw StateError('Insufficient stock. Available: ${stock/1000} m');
      int left=qty,cost=0; final allocations=<Map<String,Object?>>[];
      for(final b in batches){if(left==0)break; final rem=b['remaining'] as int; final take=left<rem?left:rem; final used=(b['quantity'] as int)-rem; final r=b['rate'] as int; final c=moneyFor(used+take,r)-moneyFor(used,r); cost+=c; left-=take;
        await t.update('batches',{'remaining':rem-take},where:'id=?',whereArgs:[b['id']]); allocations.add({'batch':b['id'],'quantity':take,'cost':c});}
      final id=await t.insert('sales',{'product':product,'quantity':qty,'rate':rate,'total':moneyFor(qty,rate),'cost':cost,'date':DateTime.now().toIso8601String(),'contact':contact,'note':note,'kind':kind});
      for(final a in allocations){await t.insert('allocations',{...a,'sale':id});}
    });
  }
  Future<String> setting(String key,String fallback) async {final r=await db.query('settings',where:'key=?',whereArgs:[key]);return r.isEmpty?fallback:r.first['value'] as String;}
  Future<void> setSetting(String key,String value) async {await db.insert('settings',{'key':key,'value':value},conflictAlgorithm:ConflictAlgorithm.replace);}
}
