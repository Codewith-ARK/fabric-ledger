import 'dart:math' as math;

import 'package:flutter/material.dart';

typedef Record = Map<String, Object?>;
int amount(Record r, String key) => (r[key] as num?)?.toInt() ?? 0;
String rupees(num n) => 'Rs. ${(n / 100).toStringAsFixed(2)}';
DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
List<Record> periodRows(List<Record> rows, DateTime start, DateTime end) =>
    rows.where((r) {
      final d = DateTime.tryParse('${r['date']}')?.toLocal();
      return d != null && !d.isBefore(start) && d.isBefore(end);
    }).toList();
int total(List<Record> rows, String key) =>
    rows.fold(0, (a, r) => a + amount(r, key));

class Dashboard extends StatefulWidget {
  final List<Record> products, sales, purchases;
  final VoidCallback onSale, onPurchase, onAdd, onInventory, onSales;
  final ValueChanged<int> onRestock;
  const Dashboard({
    super.key,
    required this.products,
    required this.sales,
    required this.purchases,
    required this.onSale,
    required this.onPurchase,
    required this.onAdd,
    required this.onInventory,
    required this.onSales,
    required this.onRestock,
  });
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  int days = 7;
  Widget card(String title, Widget body, {Widget? action}) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (action != null) action,
            ],
          ),
          const SizedBox(height: 16),
          body,
        ],
      ),
    ),
  );
  Widget metric(
    String title,
    int value,
    IconData icon,
    String subtitle, {
    bool length = false,
  }) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: theme.textTheme.labelLarge)),
                Icon(icon, color: theme.colorScheme.primary, size: 20),
              ],
            ),
            const SizedBox(height: 14),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: value.toDouble()),
              duration: MediaQuery.of(context).disableAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 650),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  length ? '${(v / 1000).toStringAsFixed(2)} m' : rupees(v),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(subtitle, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = day(DateTime.now()),
        end = DateTime(now.year, now.month, now.day + 1),
        start = DateTime(now.year, now.month, now.day - days + 1);
    final rows = periodRows(widget.sales, start, end);
    final revenue = total(rows, 'total'),
        profit = revenue - total(rows, 'cost');
    final active = widget.products
        .where((p) => amount(p, 'archived') == 0)
        .toList();
    final low =
        active
            .where((p) => amount(p, 'stock') <= amount(p, 'threshold'))
            .toList()
          ..sort((a, b) => amount(a, 'stock').compareTo(amount(b, 'stock')));
    final scheme = Theme.of(context).colorScheme;
    final buckets = List.generate(days, (i) {
      final d = DateTime(start.year, start.month, start.day + i);
      final r = periodRows(rows, d, DateTime(d.year, d.month, d.day + 1));
      return (total(r, 'total'), total(r, 'total') - total(r, 'cost'));
    });
    final ranked =
        active
            .map(
              (p) => (
                p,
                total(
                  rows.where((r) => r['product'] == p['id']).toList(),
                  'total',
                ),
              ),
            )
            .where((r) => r.$2 > 0)
            .toList()
          ..sort((a, b) => b.$2.compareTo(a.$2));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: scheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Wrap(
              spacing: 20,
              runSpacing: 14,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      active.isEmpty
                          ? 'Start your inventory'
                          : 'Your business at a glance',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      active.isEmpty
                          ? 'Add a fabric, then record its opening purchase.'
                          : '${low.length} fabrics need stock attention · ${rows.length} sales in this period',
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                  ],
                ),
                if (active.isEmpty)
                  FilledButton.icon(
                    onPressed: widget.onAdd,
                    icon: const Icon(Icons.add),
                    label: const Text('Add first fabric'),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: widget.onInventory,
                    icon: const Icon(Icons.inventory_2_outlined),
                    label: const Text('View inventory'),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 10,
          children: [
            Text('Performance', style: Theme.of(context).textTheme.titleLarge),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 7, label: Text('7 days')),
                ButtonSegment(value: 30, label: Text('30 days')),
              ],
              selected: {days},
              onSelectionChanged: (s) => setState(() => days = s.first),
            ),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, c) {
            final n = c.maxWidth >= 850
                ? 4
                : c.maxWidth >= 400
                ? 2
                : 1;
            final w = (c.maxWidth - (n - 1) * 12) / n;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final child in [
                  metric(
                    'Revenue',
                    revenue,
                    Icons.payments_outlined,
                    'Selected period',
                  ),
                  metric(
                    'Gross profit',
                    profit,
                    Icons.trending_up,
                    revenue == 0
                        ? 'No sales yet'
                        : '${(profit / revenue * 100).toStringAsFixed(1)}% gross margin',
                  ),
                  metric(
                    'Inventory value',
                    total(widget.products, 'value'),
                    Icons.account_balance_wallet_outlined,
                    'Current carrying cost',
                  ),
                  metric(
                    'Available stock',
                    total(widget.products, 'stock'),
                    Icons.inventory_2_outlined,
                    'Current stock',
                    length: true,
                  ),
                ])
                  SizedBox(width: w, child: child),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        card(
          'Revenue & gross profit',
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 16,
                children: [
                  legend(scheme.primary, 'Revenue'),
                  legend(scheme.tertiary, 'Gross profit'),
                ],
              ),
              const SizedBox(height: 12),
              if (rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'No sales in this period. Record a sale to see trends.',
                  ),
                )
              else
                SalesBars(buckets: buckets, start: start),
              const SizedBox(height: 8),
              Text(
                'Daily totals · PKR · gross profit may be negative',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          action: TextButton(
            onPressed: widget.onSales,
            child: const Text('Sales'),
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, c) {
            final children = [
              card(
                'Stock attention',
                low.isEmpty
                    ? const Text('No low-stock fabrics.')
                    : Column(
                        children: [
                          for (final p in low.take(5))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text('${p['name']}'),
                              subtitle: Text(
                                '${amount(p, 'stock') / 1000} m available · target ${amount(p, 'threshold') / 1000} m',
                              ),
                              trailing: IconButton(
                                tooltip: 'Restock ${p['name']}',
                                onPressed: () =>
                                    widget.onRestock(amount(p, 'id')),
                                icon: const Icon(Icons.add_shopping_cart),
                              ),
                            ),
                        ],
                      ),
                action: TextButton(
                  onPressed: widget.onInventory,
                  child: const Text('View all'),
                ),
              ),
              card(
                'Top fabrics by revenue',
                ranked.isEmpty
                    ? const Text('No recorded revenue in this period.')
                    : Column(
                        children: [
                          for (final r in ranked.take(5))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text('${r.$1['name']} · ${rupees(r.$2)}'),
                                  const SizedBox(height: 6),
                                  TweenAnimationBuilder<double>(
                                    tween: Tween(
                                      begin: 0.0,
                                      end: r.$2 / ranked.first.$2,
                                    ),
                                    duration:
                                        MediaQuery.of(context).disableAnimations
                                        ? Duration.zero
                                        : const Duration(milliseconds: 550),
                                    builder: (_, v, __) =>
                                        LinearProgressIndicator(value: v),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
            ];
            return c.maxWidth >= 750
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: children[0]),
                      const SizedBox(width: 12),
                      Expanded(child: children[1]),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      children[0],
                      const SizedBox(height: 12),
                      children[1],
                    ],
                  );
          },
        ),
        const SizedBox(height: 16),
        card(
          'Recent sales',
          widget.sales.isEmpty
              ? const Text('Your sales will appear here.')
              : Column(
                  children: [
                    for (final r in widget.sales.take(5))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: scheme.secondaryContainer,
                          child: Icon(
                            Icons.receipt_long,
                            color: scheme.onSecondaryContainer,
                          ),
                        ),
                        title: Text('${r['name']}'),
                        subtitle: Text(
                          '${amount(r, 'quantity') / 1000} m · ${r['contact_name'] ?? 'Walk-in'}',
                        ),
                        trailing: Text(rupees(amount(r, 'total'))),
                      ),
                  ],
                ),
          action: TextButton(
            onPressed: widget.onSales,
            child: const Text('View all'),
          ),
        ),
      ],
    );
  }

  Widget legend(Color c, String s) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.square_rounded, color: c, size: 12),
      const SizedBox(width: 6),
      Text(s),
    ],
  );
}

class SalesBars extends StatelessWidget {
  final List<(int, int)> buckets;
  final DateTime start;
  const SalesBars({super.key, required this.buckets, required this.start});
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxValue = buckets.fold<int>(
      1,
      (m, b) => math.max(m, math.max(b.$1, b.$2)),
    );
    final minValue = buckets.fold<int>(0, (m, b) => math.min(m, b.$2));
    return Semantics(
      label: 'Daily revenue and gross profit chart',
      child: SizedBox(
        height: 200,
        child: LayoutBuilder(
          builder: (context, c) {
            final step = c.maxWidth / buckets.length;
            return TweenAnimationBuilder<double>(
              key: ValueKey(buckets.toString()),
              tween: Tween(begin: 0, end: 1),
              duration: MediaQuery.of(context).disableAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (context, t, _) => Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < buckets.length; i++)
                    Expanded(
                      child: Tooltip(
                        message:
                            '${DateTime(start.year, start.month, start.day + i).toString().substring(0, 10)}\nRevenue: ${rupees(buckets[i].$1)}\nGross profit: ${rupees(buckets[i].$2)}',
                        child: Column(
                          children: [
                            Expanded(
                              child: CustomPaint(
                                size: Size(step, 170),
                                painter: _Bars(
                                  buckets[i],
                                  minValue,
                                  maxValue,
                                  t,
                                  scheme,
                                ),
                              ),
                            ),
                            if (step >= 18 &&
                                (buckets.length <= 7 || i % 5 == 0))
                              Text(
                                '${DateTime(start.year, start.month, start.day + i).day}',
                                style: Theme.of(context).textTheme.labelSmall,
                              )
                            else
                              const SizedBox(height: 16),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Bars extends CustomPainter {
  final (int, int) values;
  final int min, max;
  final double t;
  final ColorScheme scheme;
  _Bars(this.values, this.min, this.max, this.t, this.scheme);
  @override
  void paint(Canvas canvas, Size size) {
    final range = max - min;
    final zero = size.height * max / range;
    final w = math.min(14.0, size.width * .28);
    canvas.drawLine(
      Offset(0, zero),
      Offset(size.width, zero),
      Paint()..color = scheme.outlineVariant,
    );
    for (var i = 0; i < 2; i++) {
      final v = i == 0 ? values.$1 : values.$2;
      final y = zero - v / range * size.height * t;
      final x =
          size.width / 2 + (i == 0 ? -w - size.width * .04 : size.width * .04);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(x, math.min(y, zero), x + w, math.max(y, zero)),
          const Radius.circular(3),
        ),
        Paint()..color = i == 0 ? scheme.primary : scheme.tertiary,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Bars old) => true;
}
