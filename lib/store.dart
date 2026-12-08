import 'dart:convert';
import 'package:sqflite/sqflite.dart';

int amountOf(String raw) {
  final v = raw.trim();
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(v)) {
    throw const FormatException(
      'Enter a non-negative PKR amount with up to two decimals',
    );
  }
  final p = v.split('.');
  final whole = int.tryParse(p[0]);
  if (whole == null || whole > 10000000000) {
    throw const FormatException('Amount exceeds supported limit');
  }
  return whole * 100 + (p.length == 2 ? int.parse(p[1].padRight(2, '0')) : 0);
}

int moneyFor(int length, int rate) =>
    ((BigInt.from(length) * BigInt.from(rate) + BigInt.from(500)) ~/
            BigInt.from(1000))
        .toInt();
int lengthOf(String value, String unit) {
  final n = double.tryParse(value);
  if (n == null || !n.isFinite || n <= 0 || n > 10000) {
    throw FormatException('Enter a valid positive quantity');
  }
  final mm = n * (unit == 'cm' ? 10 : 1000);
  if ((mm - mm.round()).abs() > 0.000001 || mm.round() == 0) {
    throw FormatException('Minimum precision is 1 mm');
  }
  return mm.round();
}

int rateOf(String value, String unit) {
  final n = double.tryParse(value);
  if (n == null || !n.isFinite || n < 0 || n > 1000000) {
    throw FormatException('Enter a valid rate');
  }
  final p = n * 100;
  if ((p - p.round()).abs() > 0.000001) {
    throw FormatException('Use at most two currency decimals');
  }
  return p.round() * (unit == 'cm' ? 100 : 1);
}

class Store {
  final Database db;
  Store(this.db);
  static Future<Store> open(String path, {DatabaseFactory? factory}) async {
    final d = await (factory ?? databaseFactory).openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onUpgrade: (d, oldVersion, newVersion) async {
          if (oldVersion < 2) await _upgrade(d);
        },
        onConfigure: (d) async {
          await d.execute('PRAGMA foreign_keys=ON');
        },
        onCreate: (d, v) async {
          for (final sql in [
            'CREATE TABLE products(id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE COLLATE NOCASE, sku TEXT NOT NULL DEFAULT \'\', category TEXT NOT NULL DEFAULT \'\', threshold INTEGER NOT NULL DEFAULT 0, archived INTEGER NOT NULL DEFAULT 0)',
            'CREATE TABLE contacts(id INTEGER PRIMARY KEY, name TEXT NOT NULL, kind TEXT NOT NULL, phone TEXT NOT NULL DEFAULT \'\')',
            'CREATE TABLE batches(id INTEGER PRIMARY KEY, product INTEGER NOT NULL REFERENCES products(id), quantity INTEGER NOT NULL CHECK(quantity>0), remaining INTEGER NOT NULL CHECK(remaining>=0 AND remaining<=quantity), rate INTEGER NOT NULL CHECK(rate>=0), total INTEGER NOT NULL, date TEXT NOT NULL, contact INTEGER REFERENCES contacts(id), note TEXT NOT NULL, kind TEXT NOT NULL DEFAULT \'purchase\')',
            'CREATE TABLE sales(id INTEGER PRIMARY KEY, product INTEGER NOT NULL REFERENCES products(id), quantity INTEGER NOT NULL CHECK(quantity>0), rate INTEGER NOT NULL CHECK(rate>=0), total INTEGER NOT NULL, cost INTEGER NOT NULL, date TEXT NOT NULL, contact INTEGER REFERENCES contacts(id), note TEXT NOT NULL, kind TEXT NOT NULL DEFAULT \'sale\')',
            'CREATE TABLE allocations(id INTEGER PRIMARY KEY, sale INTEGER NOT NULL REFERENCES sales(id), batch INTEGER NOT NULL REFERENCES batches(id), quantity INTEGER NOT NULL, cost INTEGER NOT NULL)',
            'CREATE INDEX batch_fifo ON batches(product,id)',
            'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          ]) {
            await d.execute(sql);
          }
          await _upgrade(d);
        },
      ),
    );
    return Store(d);
  }

  static Future<void> _upgrade(DatabaseExecutor d) async {
    for (final sql in [
      "CREATE TABLE invoices(id INTEGER PRIMARY KEY, kind TEXT NOT NULL CHECK(kind IN ('purchase','sale')), date TEXT NOT NULL, contact INTEGER REFERENCES contacts(id), note TEXT NOT NULL, payment TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'posted', draft TEXT NOT NULL DEFAULT '', number TEXT NOT NULL DEFAULT '', paid_hint INTEGER)",
      "ALTER TABLE products ADD COLUMN color TEXT NOT NULL DEFAULT ''",
      "ALTER TABLE products ADD COLUMN pattern TEXT NOT NULL DEFAULT ''",
      "ALTER TABLE products ADD COLUMN material TEXT NOT NULL DEFAULT ''",
      "ALTER TABLE products ADD COLUMN width_mm INTEGER NOT NULL DEFAULT 0",
      "ALTER TABLE products ADD COLUMN image TEXT NOT NULL DEFAULT ''",
      "ALTER TABLE products ADD COLUMN favorite INTEGER NOT NULL DEFAULT 0",
      "ALTER TABLE batches ADD COLUMN invoice_id INTEGER REFERENCES invoices(id)",
      "ALTER TABLE batches ADD COLUMN roll_code TEXT NOT NULL DEFAULT ''",
      "ALTER TABLE batches ADD COLUMN cost_mode TEXT NOT NULL DEFAULT 'rate'",
      "ALTER TABLE sales ADD COLUMN invoice_id INTEGER REFERENCES invoices(id)",
      "ALTER TABLE sales ADD COLUMN original_sale INTEGER REFERENCES sales(id)",
      "CREATE TABLE return_parts(id INTEGER PRIMARY KEY, allocation INTEGER NOT NULL REFERENCES allocations(id), sale_return INTEGER NOT NULL REFERENCES sales(id), returned_batch INTEGER NOT NULL REFERENCES batches(id), quantity INTEGER NOT NULL CHECK(quantity>0), cost INTEGER NOT NULL)",
      "CREATE TABLE payments(id INTEGER PRIMARY KEY, invoice INTEGER NOT NULL REFERENCES invoices(id), date TEXT NOT NULL, amount INTEGER NOT NULL CHECK(amount<>0), method TEXT NOT NULL, note TEXT NOT NULL)",
      "CREATE TABLE expenses(id INTEGER PRIMARY KEY, date TEXT NOT NULL, category TEXT NOT NULL, amount INTEGER NOT NULL CHECK(amount>0), note TEXT NOT NULL)",
      "CREATE TABLE audit(id INTEGER PRIMARY KEY, date TEXT NOT NULL, action TEXT NOT NULL, detail TEXT NOT NULL)",
      "CREATE INDEX invoice_batch ON batches(invoice_id)",
      "CREATE INDEX invoice_sale ON sales(invoice_id)",
      "CREATE INDEX returns_allocation ON return_parts(allocation)",
      "CREATE UNIQUE INDEX roll_label ON batches(product,roll_code) WHERE roll_code<>''",
    ]) {
      await d.execute(sql);
    }
  }

  static String now() => DateTime.now().toIso8601String();
  static int iv(Map<String, Object?> row, String k) =>
      (row[k] as num?)?.toInt() ?? 0;
  // Use exact cumulative cost for returns and discounted batches; preserve legacy rate rounding.
  static int consumedCost(Map<String, Object?> b, int used) =>
      b['cost_mode'] == 'total'
      ? proportional(iv(b, 'total'), used, iv(b, 'quantity'))
      : moneyFor(used, iv(b, 'rate'));
  static int proportional(int amount, int quantity, int original) {
    if (original <= 0 || quantity < 0 || quantity > original || amount < 0) {
      throw StateError('Invalid cost allocation');
    }
    return ((BigInt.from(amount) * BigInt.from(quantity) +
                BigInt.from(original ~/ 2)) ~/
            BigInt.from(original))
        .toInt();
  }

  static Future<void> audit(
    DatabaseExecutor d,
    String action,
    String detail,
  ) async {
    await d.insert('audit', {
      'date': now(),
      'action': action,
      'detail': detail,
    });
  }

  Future<List<Map<String, Object?>>> products() async {
    final rows = await db.query('products', orderBy: 'name');
    final batches = await db.query('batches');
    final stocks = <int, int>{}, values = <int, int>{};
    for (final b in batches) {
      final id = iv(b, 'product'), remaining = iv(b, 'remaining');
      stocks[id] = (stocks[id] ?? 0) + remaining;
      values[id] =
          (values[id] ?? 0) +
          iv(b, 'total') -
          consumedCost(b, iv(b, 'quantity') - remaining);
    }
    return [
      for (final r in rows)
        {
          ...r,
          'stock': stocks[iv(r, 'id')] ?? 0,
          'value': values[iv(r, 'id')] ?? 0,
        },
    ];
  }

  Future<List<Map<String, Object?>>> contacts() =>
      db.query('contacts', orderBy: 'name');
  Future<List<Map<String, Object?>>> purchases() => db.rawQuery(
    'SELECT b.*,p.name,c.name contact_name FROM batches b JOIN products p ON p.id=b.product LEFT JOIN contacts c ON c.id=b.contact ORDER BY b.id DESC',
  );
  Future<List<Map<String, Object?>>> sales() => db.rawQuery(
    'SELECT s.*,p.name,c.name contact_name FROM sales s JOIN products p ON p.id=s.product LEFT JOIN contacts c ON c.id=s.contact ORDER BY s.id DESC',
  );
  Future<List<Map<String, Object?>>> invoices() => db.rawQuery(
    'SELECT i.*,c.name contact_name FROM invoices i LEFT JOIN contacts c ON c.id=i.contact ORDER BY i.id DESC',
  );
  Future<List<Map<String, Object?>>> expenses() =>
      db.query('expenses', orderBy: 'id DESC');
  Future<List<Map<String, Object?>>> activity() =>
      db.query('audit', orderBy: 'id DESC');
  Future<void> product(Map<String, Object?> data, [int? id]) async {
    await db.transaction((t) async {
      if (id == null) {
        id = await t.insert('products', data);
      } else {
        if (data['archived'] == 1) {
          final r = await t.rawQuery(
            'SELECT COALESCE(SUM(remaining),0) q FROM batches WHERE product=?',
            [id],
          );
          if (iv(r.first, 'q') > 0) {
            throw StateError('Cannot archive fabric with remaining stock');
          }
        }
        await t.update('products', data, where: 'id=?', whereArgs: [id]);
      }
      await audit(t, 'Fabric updated', 'Fabric #$id');
    });
  }

  Future<void> contact(Map<String, Object?> data, [int? id]) async {
    await db.transaction((t) async {
      if (id == null) {
        id = await t.insert('contacts', data);
      } else {
        await t.update('contacts', data, where: 'id=?', whereArgs: [id]);
      }
      await audit(t, 'Contact updated', 'Contact #$id');
    });
  }

  Future<void> expense(String category, int amount, String note) async {
    if (category.trim().isEmpty || amount <= 0) {
      throw StateError('Enter a category and positive amount');
    }
    await db.transaction((t) async {
      await t.insert('expenses', {
        'date': now(),
        'category': category.trim(),
        'amount': amount,
        'note': note,
      });
      await audit(t, 'Expense recorded', category);
    });
  }

  Future<void> purchase(
    int product,
    int qty,
    int rate, {
    int? contact,
    String note = '',
    String kind = 'purchase',
    String roll = '',
  }) async {
    await db.transaction((t) async {
      await _purchase(
        t,
        product,
        qty,
        rate,
        contact: contact,
        note: note,
        kind: kind,
        roll: roll,
      );
      await audit(t, kind, 'Fabric #$product · $qty mm');
    });
  }

  Future<void> sale(
    int product,
    int qty,
    int rate, {
    int? contact,
    String note = '',
    String kind = 'sale',
    int? batchId,
  }) async {
    await db.transaction((t) async {
      await _sale(
        t,
        product,
        qty,
        rate,
        contact: contact,
        note: note,
        kind: kind,
        batchId: batchId,
      );
      await audit(t, kind, 'Fabric #$product · $qty mm');
    });
  }

  static Future<void> _available(
    DatabaseExecutor t,
    int product,
    int qty,
    int rate,
  ) async {
    if (qty <= 0 || rate < 0) throw StateError('Invalid quantity or rate');
    if ((await t.query(
      'products',
      where: 'id=? AND archived=0',
      whereArgs: [product],
    )).isEmpty) {
      throw StateError('Product is unavailable');
    }
  }

  Future<int> _purchase(
    DatabaseExecutor t,
    int product,
    int qty,
    int rate, {
    int? contact,
    String note = '',
    String kind = 'purchase',
    int? invoice,
    int discount = 0,
    String roll = '',
  }) async {
    await _available(t, product, qty, rate);
    final total = moneyFor(qty, rate) - discount;
    if (discount < 0 || total < 0) throw StateError('Invalid discount');
    if (roll.toUpperCase().startsWith('RETURN-')) {
      throw StateError('RETURN- is reserved for generated return batches');
    }
    return t.insert('batches', {
      'product': product,
      'quantity': qty,
      'remaining': qty,
      'rate': rate,
      'total': total,
      'date': now(),
      'contact': contact,
      'note': note,
      'kind': kind,
      'invoice_id': invoice,
      'roll_code': roll,
      'cost_mode': discount == 0 ? 'rate' : 'total',
    });
  }

  Future<int> _sale(
    DatabaseExecutor t,
    int product,
    int qty,
    int rate, {
    int? contact,
    String note = '',
    String kind = 'sale',
    int? invoice,
    int discount = 0,
    int? batchId,
  }) async {
    await _available(t, product, qty, rate);
    final total = moneyFor(qty, rate) - discount;
    if (discount < 0 || total < 0) throw StateError('Invalid discount');
    final batches = await t.query(
      'batches',
      where: batchId == null
          ? 'product=? AND remaining>0'
          : 'product=? AND remaining>0 AND id=?',
      whereArgs: [product, ?batchId],
      orderBy: 'id',
    );
    final stock = batches.fold<int>(0, (a, b) => a + iv(b, 'remaining'));
    if (stock < qty) {
      throw StateError('Insufficient stock. Available: ${stock / 1000} m');
    }
    int left = qty, cost = 0;
    final allocations = <Map<String, Object?>>[];
    for (final b in batches) {
      if (left == 0) break;
      final rem = iv(b, 'remaining'),
          take = left < rem ? left : rem,
          used = iv(b, 'quantity') - rem;
      final c = consumedCost(b, used + take) - consumedCost(b, used);
      cost += c;
      left -= take;
      await t.update(
        'batches',
        {'remaining': rem - take},
        where: 'id=?',
        whereArgs: [b['id']],
      );
      allocations.add({'batch': b['id'], 'quantity': take, 'cost': c});
    }
    final id = await t.insert('sales', {
      'product': product,
      'quantity': qty,
      'rate': rate,
      'total': total,
      'cost': cost,
      'date': now(),
      'contact': contact,
      'note': note,
      'kind': kind,
      'invoice_id': invoice,
    });
    for (final a in allocations) {
      await t.insert('allocations', {...a, 'sale': id});
    }
    return id;
  }

  // A draft never changes inventory; posting validates all lines in one transaction.
  Future<int> invoice(
    bool incoming,
    List<InvoiceLine> lines, {
    int? contact,
    String note = '',
    String payment = 'Cash',
    bool draft = false,
    int? draftId,
    int? paid,
  }) async {
    if (lines.isEmpty || lines.length > 100) {
      throw StateError('An invoice needs 1–100 fabric lines');
    }
    if (!['Cash', 'Bank transfer', 'Other'].contains(payment)) {
      throw StateError('Invalid payment method');
    }
    return db.transaction((t) async {
      if (contact != null) {
        final c = (await t.query(
          'contacts',
          where: 'id=?',
          whereArgs: [contact],
        )).firstOrNull;
        if (c == null ||
            !(c['kind'] == 'Both' ||
                c['kind'] == (incoming ? 'Supplier' : 'Customer'))) {
          throw StateError(
            'Choose a valid ${incoming ? 'supplier' : 'customer'}',
          );
        }
      }
      for (final l in lines) {
        await _available(t, l.product, l.quantity, l.rate);
        if (l.discount < 0 || l.discount > moneyFor(l.quantity, l.rate)) {
          throw StateError('Invalid discount');
        }
      }
      final exact = lines.fold<BigInt>(
        BigInt.zero,
        (a, l) => a + BigInt.from(moneyFor(l.quantity, l.rate) - l.discount),
      );
      if (exact > BigInt.from(9007199254740991)) {
        throw StateError('Invoice total exceeds supported precision');
      }
      final total = exact.toInt(), settled = paid ?? total;
      if (settled < 0 ||
          settled > total ||
          incoming && settled != total ||
          settled < total && contact == null) {
        throw StateError(
          'Partial payments require a customer; purchases must be paid in full',
        );
      }
      final fields = {
        'kind': incoming ? 'purchase' : 'sale',
        'date': now(),
        'contact': contact,
        'note': note,
        'payment': payment,
        'status': draft ? 'draft' : 'posted',
        'draft': draft ? jsonEncode(lines.map((l) => l.toJson()).toList()) : '',
        'paid_hint': draft ? paid : null,
      };
      final int id;
      if (draftId != null) {
        if ((await t.update(
              'invoices',
              fields,
              where: 'id=? AND status=?',
              whereArgs: [draftId, 'draft'],
            )) !=
            1) {
          throw StateError('Draft is no longer available');
        }
        id = draftId;
      } else {
        id = await t.insert('invoices', fields);
      }
      if (!draft) {
        final prefix =
            (await t.query(
                  'settings',
                  where: 'key=?',
                  whereArgs: ['invoice_prefix'],
                )).firstOrNull?['value']
                as String? ??
            'FL';
        await t.update(
          'invoices',
          {
            'number':
                '$prefix-${incoming ? 'P' : 'S'}-${id.toString().padLeft(5, '0')}',
          },
          where: 'id=?',
          whereArgs: [id],
        );
        if (settled > 0) {
          await t.insert('payments', {
            'invoice': id,
            'date': now(),
            'amount': settled,
            'method': payment,
            'note': 'Initial payment',
          });
        }
        for (final l in lines) {
          if (incoming) {
            await _purchase(
              t,
              l.product,
              l.quantity,
              l.rate,
              contact: contact,
              note: note,
              invoice: id,
              discount: l.discount,
              roll: l.roll,
            );
          } else {
            await _sale(
              t,
              l.product,
              l.quantity,
              l.rate,
              contact: contact,
              note: note,
              invoice: id,
              discount: l.discount,
              batchId: l.batch,
            );
          }
        }
      }
      await audit(t, draft ? 'Draft saved' : 'Invoice posted', 'Invoice #$id');
      return id;
    });
  }

  Future<int> saveRawDraft(
    bool incoming,
    Map<String, Object?> payload, {
    int? contact,
    String note = '',
    String payment = 'Cash',
    int? draftId,
  }) async {
    final encoded = jsonEncode(payload);
    if (encoded.length > 100000 ||
        !['Cash', 'Bank transfer', 'Other'].contains(payment)) {
      throw StateError('Invalid draft');
    }
    return db.transaction((t) async {
      final fields = {
        'kind': incoming ? 'purchase' : 'sale',
        'date': now(),
        'contact': contact,
        'note': note,
        'payment': payment,
        'status': 'draft',
        'draft': encoded,
        'paid_hint': null,
      };
      final int id;
      if (draftId == null) {
        id = await t.insert('invoices', fields);
      } else {
        if ((await t.update(
              'invoices',
              fields,
              where: 'id=? AND status=?',
              whereArgs: [draftId, 'draft'],
            )) !=
            1) {
          throw StateError('Draft is no longer available');
        }
        id = draftId;
      }
      await audit(t, 'Draft saved', 'Draft #$id');
      return id;
    });
  }

  Future<void> discardDraft(int id) async {
    await db.transaction((t) async {
      if (await t.delete(
            'invoices',
            where: 'id=? AND status=?',
            whereArgs: [id, 'draft'],
          ) !=
          1) {
        throw StateError('Draft is no longer available');
      }
      await audit(t, 'Draft discarded', 'Draft #$id');
    });
  }

  Future<Map<String, int>> invoiceBalance(int id) async =>
      db.transaction((t) => _invoiceBalance(t, id));
  static Future<Map<String, int>> _invoiceBalance(
    DatabaseExecutor t,
    int id,
  ) async {
    final i = (await t.query(
      'invoices',
      where: 'id=?',
      whereArgs: [id],
    )).firstOrNull;
    if (i == null || i['status'] == 'draft') {
      throw StateError('Invoice not posted');
    }
    final bool incoming = i['kind'] == 'purchase';
    final rows = await t.query(
      incoming ? 'batches' : 'sales',
      where: 'invoice_id=?',
      whereArgs: [id],
    );
    final gross = rows.fold<int>(0, (s, r) => s + iv(r, 'total'));
    final returns = await t.rawQuery(
      incoming
          ? "SELECT COALESCE(SUM(s.total),0) amount FROM sales s JOIN allocations a ON a.sale=s.id JOIN batches b ON b.id=a.batch WHERE b.invoice_id=? AND s.kind='purchase_return'"
          : "SELECT COALESCE(SUM(r.total),0) amount FROM sales r JOIN sales o ON o.id=r.original_sale WHERE o.invoice_id=? AND r.kind='sale_return'",
      [id],
    );
    final paid = await t.rawQuery(
      'SELECT COALESCE(SUM(amount),0) amount FROM payments WHERE invoice=?',
      [id],
    );
    final net = gross + iv(returns.first, 'amount'),
        settled = iv(paid.first, 'amount');
    return {
      'gross': gross,
      'net': net,
      'paid': settled,
      'balance': net - settled,
    };
  }

  Future<List<Map<String, Object?>>> paymentHistory(int id) => db.query(
    'payments',
    where: 'invoice=?',
    whereArgs: [id],
    orderBy: 'id DESC',
  );
  Future<void> recordPayment(
    int id,
    int amount,
    String method, {
    bool refund = false,
    String note = '',
  }) async {
    if (amount <= 0 || !['Cash', 'Bank transfer', 'Other'].contains(method)) {
      throw StateError('Invalid payment');
    }
    await db.transaction((t) async {
      final b = await _invoiceBalance(t, id);
      final due = b['balance']!;
      if (refund ? (due >= 0 || amount > -due) : (due <= 0 || amount > due)) {
        throw StateError('Payment or refund exceeds current balance');
      }
      await t.insert('payments', {
        'invoice': id,
        'date': now(),
        'amount': refund ? -amount : amount,
        'method': method,
        'note': note,
      });
      await audit(
        t,
        refund ? 'Refund recorded' : 'Payment recorded',
        'Invoice #$id',
      );
    });
  }

  // Returned fabric gets a new stock batch with the original allocated cost, preserving past FIFO history.
  Future<void> returnSale(int saleId, int qty, String reason) async {
    await db.transaction((t) async {
      await _returnSale(t, saleId, qty, reason);
    });
  }

  Future<void> _returnSale(
    DatabaseExecutor t,
    int saleId,
    int qty,
    String reason,
  ) async {
    if (qty <= 0 || reason.trim().isEmpty) {
      throw StateError('Enter a return quantity and reason');
    }
    final original = (await t.query(
      'sales',
      where: 'id=? AND kind=?',
      whereArgs: [saleId, 'sale'],
    )).firstOrNull;
    if (original == null) throw StateError('Original sale not found');
    final returns = await t.query(
      'sales',
      where: 'original_sale=? AND kind=?',
      whereArgs: [saleId, 'sale_return'],
    );
    final already = returns.fold<int>(0, (a, r) => a + iv(r, 'quantity'));
    final originalQty = iv(original, 'quantity');
    if (already + qty > originalQty) {
      throw StateError('Return exceeds sold quantity');
    }
    final credit =
        proportional(iv(original, 'total'), already + qty, originalQty) -
        proportional(iv(original, 'total'), already, originalQty);
    final rid = await t.insert('sales', {
      'product': original['product'],
      'quantity': qty,
      'rate': original['rate'],
      'total': -credit,
      'cost': 0,
      'date': now(),
      'contact': original['contact'],
      'note': reason,
      'kind': 'sale_return',
      'original_sale': saleId,
    });
    int left = qty, cost = 0;
    final allocations = await t.query(
      'allocations',
      where: 'sale=?',
      whereArgs: [saleId],
      orderBy: 'id',
    );
    for (final a in allocations) {
      if (left == 0) break;
      final parts = await t.query(
        'return_parts',
        where: 'allocation=?',
        whereArgs: [a['id']],
      );
      final used = parts.fold<int>(0, (s, r) => s + iv(r, 'quantity')),
          available = iv(a, 'quantity') - used;
      if (available <= 0) continue;
      final take = left < available ? left : available;
      final c =
          proportional(iv(a, 'cost'), used + take, iv(a, 'quantity')) -
          proportional(iv(a, 'cost'), used, iv(a, 'quantity'));
      cost += c;
      left -= take;
      final b = (await t.query(
        'batches',
        where: 'id=?',
        whereArgs: [a['batch']],
      )).first;
      final returnedBatch = await t.insert('batches', {
        'product': original['product'],
        'quantity': take,
        'remaining': take,
        'rate': b['rate'],
        'total': c,
        'date': now(),
        'contact': original['contact'],
        'note': 'Return of sale #$saleId: $reason',
        'kind': 'sale_return_in',
        'cost_mode': 'total',
        'roll_code': 'RETURN-$rid-${a['id']}',
      });
      await t.insert('return_parts', {
        'allocation': a['id'],
        'sale_return': rid,
        'returned_batch': returnedBatch,
        'quantity': take,
        'cost': c,
      });
    }
    if (left != 0) {
      throw StateError('Original stock allocations are incomplete');
    }
    await t.update(
      'products',
      {'archived': 0},
      where: 'id=?',
      whereArgs: [original['product']],
    );
    await t.update('sales', {'cost': -cost}, where: 'id=?', whereArgs: [rid]);
    await audit(t, 'Sale returned', 'Sale #$saleId · $qty mm · $reason');
  }

  // Supplier return only removes unsold length from the original batch.
  Future<void> returnPurchase(int batchId, int qty, String reason) async {
    await db.transaction((t) async {
      await _returnPurchase(t, batchId, qty, reason);
    });
  }

  Future<void> _returnPurchase(
    DatabaseExecutor t,
    int batchId,
    int qty,
    String reason,
  ) async {
    final b = (await t.query(
      'batches',
      where: 'id=? AND kind=?',
      whereArgs: [batchId, 'purchase'],
    )).firstOrNull;
    if (b == null ||
        qty <= 0 ||
        qty > iv(b, 'remaining') ||
        reason.trim().isEmpty) {
      throw StateError(
        'Return must be within the original unsold batch and have a reason',
      );
    }
    final used = iv(b, 'quantity') - iv(b, 'remaining'),
        cost = consumedCost(b, used + qty) - consumedCost(b, used);
    await t.update(
      'batches',
      {'remaining': iv(b, 'remaining') - qty},
      where: 'id=?',
      whereArgs: [batchId],
    );
    final id = await t.insert('sales', {
      'product': b['product'],
      'quantity': qty,
      'rate': b['rate'],
      'total': -cost,
      'cost': cost,
      'date': now(),
      'contact': b['contact'],
      'note': reason,
      'kind': 'purchase_return',
    });
    await t.insert('allocations', {
      'sale': id,
      'batch': batchId,
      'quantity': qty,
      'cost': cost,
    });
    await audit(t, 'Purchase returned', 'Batch #$batchId · $qty mm · $reason');
  }

  Future<void> reverseInvoice(int id, String reason) async {
    if (reason.trim().isEmpty) throw StateError('Enter a reversal reason');
    await db.transaction((t) async {
      final i = (await t.query(
        'invoices',
        where: 'id=? AND status=?',
        whereArgs: [id, 'posted'],
      )).firstOrNull;
      if (i == null) throw StateError('Invoice is not posted');
      if (i['kind'] == 'sale') {
        final rows = await t.query(
          'sales',
          where: 'invoice_id=? AND kind=?',
          whereArgs: [id, 'sale'],
        );
        for (final r in rows) {
          final returned = await t.query(
            'sales',
            where: 'original_sale=?',
            whereArgs: [r['id']],
          );
          final left =
              iv(r, 'quantity') -
              returned.fold<int>(0, (a, b) => a + iv(b, 'quantity'));
          if (left > 0) await _returnSale(t, iv(r, 'id'), left, reason);
        }
      } else {
        final rows = await t.query(
          'batches',
          where: 'invoice_id=? AND kind=?',
          whereArgs: [id, 'purchase'],
        );
        for (final r in rows) {
          final allocated = await t.rawQuery(
            "SELECT COALESCE(SUM(a.quantity),0) q FROM allocations a JOIN sales s ON s.id=a.sale WHERE a.batch=? AND s.kind='purchase_return'",
            [r['id']],
          );
          final left = iv(r, 'quantity') - iv(allocated.first, 'q');
          if (left > iv(r, 'remaining')) {
            throw StateError(
              'Cannot reverse a purchase with fabric already sold or adjusted',
            );
          }
          if (left > 0) await _returnPurchase(t, iv(r, 'id'), left, reason);
        }
      }
      await t.update(
        'invoices',
        {'status': 'reversed'},
        where: 'id=?',
        whereArgs: [id],
      );
      await audit(t, 'Invoice reversed', 'Invoice #$id · $reason');
    });
  }

  static const backupTables = [
    'products',
    'contacts',
    'invoices',
    'batches',
    'sales',
    'allocations',
    'return_parts',
    'payments',
    'expenses',
    'settings',
    'audit',
  ];
  bool get demoWorkspace => db.path.endsWith('fabric-demo.sqlite');
  Future<String> snapshot() => db.transaction(
    (t) async => jsonEncode({
      'format': 'fabric-ledger',
      'version': 2,
      'workspace': demoWorkspace ? 'demo' : 'real',
      'tables': {for (final table in backupTables) table: await t.query(table)},
    }),
  );
  Future<void> restore(String text) async {
    final data = jsonDecode(text);
    if (data is! Map ||
        data['format'] != 'fabric-ledger' ||
        data['version'] != 2 ||
        data['workspace'] != (demoWorkspace ? 'demo' : 'real') ||
        data['tables'] is! Map) {
      throw FormatException('Unsupported backup');
    }
    final tables = data['tables'] as Map;
    await db.transaction((t) async {
      for (final table in backupTables) {
        if (tables[table] is! List) {
          throw FormatException('Missing table $table');
        }
      }
      // Self-referencing sales rows reference earlier IDs; export and restore in ID order.
      for (final table in backupTables.reversed) {
        await t.delete(table);
      }
      for (final table in backupTables) {
        final rows = (tables[table] as List)
            .map((r) => Map<String, Object?>.from(r as Map))
            .toList();
        if (table != 'settings') {
          rows.sort((a, b) => iv(a, 'id').compareTo(iv(b, 'id')));
        }
        for (final row in rows) {
          await t.insert(table, row);
        }
      }
      if ((await t.rawQuery('PRAGMA foreign_key_check')).isNotEmpty) {
        throw StateError('Invalid references in backup');
      }
      for (final b in await t.query('batches')) {
        final allocated = await t.rawQuery(
          'SELECT COALESCE(SUM(quantity),0) q,COALESCE(SUM(cost),0) cost FROM allocations WHERE batch=?',
          [b['id']],
        );
        final used = iv(b, 'quantity') - iv(b, 'remaining');
        if (used != iv(allocated.first, 'q') ||
            iv(b, 'total') < 0 ||
            iv(allocated.first, 'cost') != consumedCost(b, used) ||
            !['rate', 'total'].contains(b['cost_mode'])) {
          throw StateError('Invalid batch balance in backup');
        }
        if (b['cost_mode'] == 'rate' &&
            iv(b, 'total') != moneyFor(iv(b, 'quantity'), iv(b, 'rate'))) {
          throw StateError('Invalid legacy batch cost');
        }
      }
      for (final r in await t.query('sales')) {
        final isReturn = r['kind'] == 'sale_return';
        final sums = await t.rawQuery(
          isReturn
              ? 'SELECT COALESCE(SUM(quantity),0) q,COALESCE(SUM(cost),0) cost FROM return_parts WHERE sale_return=?'
              : 'SELECT COALESCE(SUM(quantity),0) q,COALESCE(SUM(cost),0) cost FROM allocations WHERE sale=?',
          [r['id']],
        );
        if (iv(sums.first, 'q') != iv(r, 'quantity') ||
            iv(sums.first, 'cost') !=
                (isReturn ? -iv(r, 'cost') : iv(r, 'cost'))) {
          throw StateError('Invalid sale allocation in backup');
        }
      }
      for (final a in await t.query('allocations')) {
        final parts = await t.rawQuery(
          'SELECT COALESCE(SUM(quantity),0) q,COALESCE(SUM(cost),0) cost FROM return_parts WHERE allocation=?',
          [a['id']],
        );
        if (iv(a, 'quantity') <= 0 ||
            iv(a, 'cost') < 0 ||
            iv(parts.first, 'q') > iv(a, 'quantity') ||
            iv(parts.first, 'cost') > iv(a, 'cost')) {
          throw StateError('Invalid return allocation');
        }
      }
      for (final part in await t.query('return_parts')) {
        final b = (await t.query(
          'batches',
          where: 'id=?',
          whereArgs: [part['returned_batch']],
        )).first;
        if (b['kind'] != 'sale_return_in' ||
            iv(b, 'quantity') != iv(part, 'quantity') ||
            iv(b, 'total') != iv(part, 'cost')) {
          throw StateError('Invalid returned batch');
        }
      }
      for (final r in await t.query('products')) {
        if ('${r['image'] ?? ''}'.isNotEmpty) base64Decode('${r['image']}');
      }
      final settings = await t.query(
        'settings',
        where: 'key=?',
        whereArgs: ['business_logo'],
      );
      if (settings.isNotEmpty && '${settings.first['value']}'.isNotEmpty) {
        base64Decode('${settings.first['value']}');
      }
      for (final table in [
        'batches',
        'sales',
        'invoices',
        'expenses',
        'payments',
        'audit',
      ]) {
        for (final r in await t.query(table)) {
          if (DateTime.tryParse('${r['date']}') == null) {
            throw StateError('Invalid date in $table');
          }
        }
      }
      for (final i in await t.query('invoices')) {
        if (!['posted', 'draft', 'reversed'].contains(i['status'])) {
          throw StateError('Invalid invoice status');
        }
        if (i['status'] != 'draft') {
          final bal = await _invoiceBalance(t, iv(i, 'id'));
          if (bal['net']! < 0 || bal['paid']! < 0) {
            throw StateError('Invalid invoice settlement');
          }
        }
      }

      await audit(t, 'Backup restored', 'Validated local workspace');
    });
  }

  Future<void> importStock(List<Map<String, String>> rows) async {
    if (rows.length > 5000) throw StateError('Import limited to 5000 rows');
    await db.transaction((t) async {
      for (final r in rows) {
        final name = r['name']?.trim() ?? '';
        if (name.isEmpty) throw StateError('Fabric name required');
        final id = await t.insert('products', {
          'name': name,
          'sku': r['sku'] ?? '',
          'category': r['category'] ?? '',
        });
        final raw = r['quantity_m'] ?? '';
        if (double.tryParse(raw) == 0) continue;
        await _purchase(
          t,
          id,
          lengthOf(raw, 'm'),
          rateOf(r['rate_pkr_m'] ?? '', 'm'),
          note: 'Opening stock import',
          roll: r['roll_code'] ?? '',
        );
      }
      await audit(t, 'Opening stock imported', '${rows.length} rows');
    });
  }

  Future<void> bulkProducts(Set<int> ids, String category) async {
    await db.transaction((t) async {
      for (final id in ids) {
        if (category.toUpperCase() == 'ARCHIVE') {
          final r = await t.rawQuery(
            'SELECT COALESCE(SUM(remaining),0) q FROM batches WHERE product=?',
            [id],
          );
          if (iv(r.first, 'q') != 0) {
            throw StateError('Cannot archive stocked fabric #$id');
          }
          await t.update(
            'products',
            {'archived': 1},
            where: 'id=?',
            whereArgs: [id],
          );
        } else {
          await t.update(
            'products',
            {'category': category},
            where: 'id=?',
            whereArgs: [id],
          );
        }
      }
      await audit(t, 'Bulk fabric update', '${ids.length} fabrics');
    });
  }

  Future<String> setting(String key, String fallback) async {
    final r = await db.query('settings', where: 'key=?', whereArgs: [key]);
    return r.isEmpty ? fallback : r.first['value'] as String;
  }

  Future<void> setSetting(String key, String value) async {
    await db.insert('settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> setProfile(Map<String, String> values) async {
    await db.transaction((t) async {
      for (final e in values.entries) {
        await t.insert('settings', {
          'key': e.key,
          'value': e.value,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await audit(t, 'Business profile updated', 'Profile and preferences');
    });
  }
}

class InvoiceLine {
  final int product, quantity, rate, discount;
  final String roll;
  final int? batch;
  const InvoiceLine(
    this.product,
    this.quantity,
    this.rate, {
    this.discount = 0,
    this.roll = '',
    this.batch,
  });
  Map<String, Object?> toJson() => {
    'product': product,
    'quantity': quantity,
    'rate': rate,
    'discount': discount,
    'roll': roll,
    'batch': batch,
  };
  factory InvoiceLine.fromJson(Map<String, Object?> m) => InvoiceLine(
    m['product'] as int,
    m['quantity'] as int,
    m['rate'] as int,
    discount: m['discount'] as int? ?? 0,
    roll: m['roll'] as String? ?? '',
    batch: m['batch'] as int?,
  );
}

Future<void> seedDemo(Store store) async {
  if (await store.setting('demo_seeded', 'no') == 'yes') return;
  if ((await store.products()).isNotEmpty) {
    await store.setSetting('demo_seeded', 'yes');
    return;
  }
  await store.db.transaction((t) async {
    final supplier = await t.insert('contacts', {
      'name': 'Example Textiles',
      'kind': 'Supplier',
      'phone': '',
    });
    final customer = await t.insert('contacts', {
      'name': 'Demo Customer',
      'kind': 'Customer',
      'phone': '',
    });
    final ids = <int>[];
    for (final entry in [
      ('Premium Silk', 'Silk', 45000, 75000, 50000, 15000),
      ('Lawn Cotton', 'Cotton', 18000, 32000, 120000, 20000),
      ('Pure Chiffon', 'Chiffon', 28000, 48000, 40000, 15000),
      ('Italian Linen', 'Linen', 35000, 60000, 75000, 10000),
      ('Classic Velvet', 'Velvet', 52000, 85000, 20000, 10000),
    ]) {
      final id = await t.insert('products', {
        'name': entry.$1,
        'sku': 'DEMO-${ids.length + 1}',
        'category': entry.$2,
        'threshold': entry.$6,
        'favorite': ids.length < 2 ? 1 : 0,
      });
      ids.add(id);
      await store._purchase(
        t,
        id,
        entry.$5,
        entry.$3,
        contact: supplier,
        roll: 'DEMO-R${ids.length}',
      );
      final quantities = [10000, 28000, 28000, 12000, 12000];
      await store._sale(
        t,
        id,
        quantities[ids.length - 1],
        entry.$4,
        contact: customer,
      );
    }
    final now = DateTime.now();
    final batchRows = await t.query('batches');
    for (final b in batchRows) {
      await t.update(
        'batches',
        {'date': now.subtract(const Duration(days: 12)).toIso8601String()},
        where: 'id=?',
        whereArgs: [b['id']],
      );
    }
    final saleRows = await t.query('sales', orderBy: 'id');
    for (var i = 0; i < saleRows.length; i++) {
      await t.update(
        'sales',
        {'date': now.subtract(Duration(days: 4 - i)).toIso8601String()},
        where: 'id=?',
        whereArgs: [saleRows[i]['id']],
      );
    }
    await t.insert('expenses', {
      'date': Store.now(),
      'category': 'Transport',
      'amount': 120000,
      'note': 'Fictional demo expense',
    });
    await t.insert('settings', {
      'key': 'business',
      'value': 'Fabric Ledger Demo',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await t.insert('settings', {
      'key': 'demo_seeded',
      'value': 'yes',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await Store.audit(t, 'Demo seeded', 'Fictional records only');
  });
}
