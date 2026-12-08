"""SQLite schema smoke checks using the DDL in lib/store.dart (not a Dart runtime test)."""
import re
import sqlite3
from pathlib import Path

src=(Path(__file__).resolve().parents[1]/'lib/store.dart').read_text()
legacy=src.split('for(final sql in [',1)[1].split(']) {await d.execute(sql);}',1)[0]
upgrade=src.split('static Future<void> _upgrade',1)[1].split('for(final sql in [',1)[1].split(']) {await d.execute(sql);}',1)[0]

def ddl(text):
    rows=[]
    for line in text.splitlines():
        v=line.strip().rstrip(',')
        if v.startswith(('\'CREATE','"CREATE','"ALTER')):
            rows.append(v[1:-1].replace("\\'","'"))
    return rows

old,new=ddl(legacy),ddl(upgrade)
assert len(old)==7 and len(new)>=15, (len(old),len(new))

def open_db():
    con=sqlite3.connect(':memory:')
    con.execute('PRAGMA foreign_keys=ON')
    for sql in old: con.execute(sql)
    return con

fresh=open_db()
for sql in new: fresh.execute(sql)
assert fresh.execute('PRAGMA foreign_key_check').fetchall()==[]
print('PASS fresh schema')

c=open_db()
c.execute("INSERT INTO products(id,name) VALUES(1,'Silk')")
c.execute("INSERT INTO contacts(id,name,kind) VALUES(1,'Buyer','Customer')")
c.execute("INSERT INTO batches(id,product,quantity,remaining,rate,total,date,note) VALUES(1,1,50000,40000,500,25000,'2026-01-01','')")
c.execute("INSERT INTO sales(id,product,quantity,rate,total,cost,date,note) VALUES(1,1,10000,2000,20000,5000,'2026-01-02','')")
c.execute('INSERT INTO allocations(sale,batch,quantity,cost) VALUES(1,1,10000,5000)')
c.commit()
for sql in new: c.execute(sql)
c.commit()
assert c.execute('SELECT quantity,remaining,total,cost_mode FROM batches').fetchone()==(50000,40000,25000,'rate')
assert c.execute('SELECT quantity,total,cost FROM sales').fetchone()==(10000,20000,5000)
assert c.execute('SELECT archived,favorite FROM products').fetchone()==(0,0)
assert c.execute('PRAGMA foreign_key_check').fetchall()==[]
print('PASS populated v1 migration preserves legacy records')

try:
    with c:
        c.execute("INSERT INTO invoices(id,kind,date,note,payment) VALUES(1,'sale','2026-01-02','','Cash')")
        c.execute("INSERT INTO payments(invoice,date,amount,method,note) VALUES(1,'2026-01-02',100,'Cash','')")
        c.execute('UPDATE batches SET remaining=-1 WHERE id=1')
except sqlite3.IntegrityError: pass
else: raise AssertionError('Expected stock constraint failure')
assert c.execute('SELECT COUNT(*) FROM invoices').fetchone()[0]==0
assert c.execute('SELECT COUNT(*) FROM payments').fetchone()[0]==0
assert c.execute('SELECT remaining FROM batches WHERE id=1').fetchone()[0]==40000
print('PASS representative SQLite atomic rollback')

# Verify return relationships and the restore deletion order, including self-referencing sales.
with c:
    c.execute("INSERT INTO sales(id,product,quantity,rate,total,cost,date,note,kind,original_sale) VALUES(2,1,1000,2000,-2000,-500,'2026-01-03','','sale_return',1)")
    c.execute("INSERT INTO batches(id,product,quantity,remaining,rate,total,date,note,kind,cost_mode,roll_code) VALUES(2,1,1000,1000,500,500,'2026-01-03','','sale_return_in','total','RETURN-2-1')")
    c.execute('INSERT INTO return_parts(allocation,sale_return,returned_batch,quantity,cost) VALUES(1,2,2,1000,500)')
assert c.execute('PRAGMA foreign_key_check').fetchall()==[]
with c:
    for table in ['audit','settings','expenses','payments','return_parts','allocations','sales','batches','invoices','contacts','products']:
        c.execute('DELETE FROM '+table)
assert c.execute('PRAGMA foreign_key_check').fetchall()==[]
print('PASS return links and restore deletion order')
