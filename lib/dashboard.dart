import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'design.dart';
import 'format.dart';
import 'ui/layout.dart';

typedef Record = Map<String, Object?>;

int amount(Record r, String key) => (r[key] as num?)?.toInt() ?? 0;
String rupees(num n) => formatPaisa(n);
DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);

List<Record> periodRows(List<Record> rows, DateTime start, DateTime end) {
  return rows.where((r) {
    final d = DateTime.tryParse('${r['date']}')?.toLocal();
    return d != null && !d.isBefore(start) && d.isBefore(end);
  }).toList();
}

int total(List<Record> rows, String key) =>
    rows.fold(0, (sum, r) => sum + amount(r, key));

String _metres(num millimetres) {
  final text = (millimetres / 1000)
      .toStringAsFixed(3)
      .replaceFirst(RegExp(r'\.?0+$'), '');
  return '$text m';
}

class Dashboard extends StatefulWidget {
  final List<Record> products;
  final List<Record> sales;
  final List<Record> purchases;
  final VoidCallback onSale;
  final VoidCallback onPurchase;
  final VoidCallback onAdd;
  final VoidCallback onInventory;
  final VoidCallback onSales;
  final ValueChanged<int> onRestock;
  final ValueChanged<String>? onCategory;
  final int initialDays;
  final DateTimeRange? initialCustom;
  final ValueChanged<(int, DateTimeRange?)>? onPeriodChanged;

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
    this.onCategory,
    this.initialDays = 7,
    this.initialCustom,
    this.onPeriodChanged,
  });

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  late int days;
  DateTimeRange? custom;

  @override
  void initState() {
    super.initState();
    days = widget.initialDays;
    custom = widget.initialCustom;
  }

  DateTime shift(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

  String change(int current, int previous) {
    if (previous == 0) {
      return current == 0
          ? 'No activity in either period'
          : 'No activity in prior period';
    }
    final difference = current - previous;
    final sign = difference >= 0 ? '+' : '';
    return '$sign${(difference * 100 / previous.abs()).toStringAsFixed(1)}% vs prior period';
  }

  Future<void> drill(DateTime start, DateTime end, List<Record> rows) async {
    final label =
        '${start.toString().substring(0, 10)} – ${shift(end, -1).toString().substring(0, 10)}';
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Revenue: ${rupees(total(rows, 'total'))}'),
                Text(
                  'Gross profit: ${rupees(total(rows, 'total') - total(rows, 'cost'))}',
                ),
                const SizedBox(height: LedgerSpace.sm),
                const Divider(),
                if (rows.isEmpty)
                  const EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'No sales in this interval',
                    message: 'Choose another bar or widen the period.',
                  ),
                for (final r in rows)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${r['name']}'),
                    subtitle: Text('${r['date']}'.split('T').first),
                    trailing: Text(rupees(amount(r, 'total'))),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = day(DateTime.now());
    final end = days == 0 && custom != null
        ? shift(custom!.end, 1)
        : days == -1
        ? now
        : shift(now, 1);
    final start = days == 0 && custom != null
        ? day(custom!.start)
        : days == -1
        ? shift(now, -1)
        : shift(now, 1 - days);
    final span = math.max(
      1,
      DateTime.utc(
        end.year,
        end.month,
        end.day,
      ).difference(DateTime.utc(start.year, start.month, start.day)).inDays,
    );

    final rows = periodRows(widget.sales, start, end);
    final previous = periodRows(widget.sales, shift(start, -span), start);
    final buys = periodRows(widget.purchases, start, end);
    final revenue = total(rows, 'total');
    final profit = revenue - total(rows, 'cost');
    final previousRevenue = total(previous, 'total');
    final previousProfit = previousRevenue - total(previous, 'cost');

    final active = widget.products
        .where((p) => amount(p, 'archived') == 0)
        .toList();
    final low =
        active
            .where((p) => amount(p, 'stock') <= amount(p, 'threshold'))
            .toList()
          ..sort((a, b) => amount(a, 'stock').compareTo(amount(b, 'stock')));

    final step = math.max(1, (span / 30).ceil());
    final bucketCount = (span / step).ceil();
    final buckets = List.generate(bucketCount, (i) {
      final d = shift(start, i * step);
      final e = shift(start, math.min(span, (i + 1) * step));
      final bucketRows = periodRows(rows, d, e);
      return (
        total(bucketRows, 'total'),
        total(bucketRows, 'total') - total(bucketRows, 'cost'),
      );
    });
    final volume = List.generate(bucketCount, (i) {
      final d = shift(start, i * step);
      final e = shift(start, math.min(span, (i + 1) * step));
      return (
        total(periodRows(buys, d, e), 'quantity'),
        total(periodRows(rows, d, e), 'quantity'),
      );
    });

    final category = <String, int>{};
    for (final p in active) {
      final raw = '${p['category'] ?? ''}'.trim();
      final key = raw.isEmpty ? 'Uncategorized' : raw;
      category[key] = (category[key] ?? 0) + amount(p, 'value');
    }
    final categoryValues = category.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final profitable =
        widget.products
            .map((p) {
              final productRows = rows
                  .where((x) => x['product'] == p['id'])
                  .toList();
              return (
                p,
                total(productRows, 'total') - total(productRows, 'cost'),
                productRows.isNotEmpty,
              );
            })
            .where((r) => r.$3)
            .toList()
          ..sort((a, b) => b.$2.compareTo(a.$2));

    final losses = rows
        .where(
          (r) =>
              r['kind'] != 'sale_return' &&
              amount(r, 'total') - amount(r, 'cost') < 0,
        )
        .toList();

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
        _OverviewCard(
          hasInventory: active.isNotEmpty,
          lowStock: low.length,
          lossLines: losses.length,
          onAdd: widget.onAdd,
          onInventory: widget.onInventory,
        ),
        const SizedBox(height: LedgerSpace.lg),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: LedgerSpace.md,
          runSpacing: LedgerSpace.xs,
          children: [
            Text('Performance', style: theme.textTheme.titleLarge),
            Wrap(
              spacing: LedgerSpace.xs,
              runSpacing: LedgerSpace.xs,
              children: [
                for (final p in [
                  (1, 'Today'),
                  (-1, 'Yesterday'),
                  (7, '7 days'),
                  (30, '30 days'),
                  (0, 'Custom'),
                ])
                  ChoiceChip(
                    label: Text(p.$2),
                    selected: days == p.$1,
                    onSelected: (_) async {
                      if (p.$1 == 0) {
                        final selected = await showDateRangePicker(
                          context: context,
                          firstDate: DateTime(2000),
                          lastDate: now,
                          initialDateRange: custom,
                        );
                        if (selected != null && mounted) {
                          setState(() {
                            custom = selected;
                            days = 0;
                          });
                          widget.onPeriodChanged?.call((days, custom));
                        }
                      } else {
                        setState(() => days = p.$1);
                        widget.onPeriodChanged?.call((days, custom));
                      }
                    },
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: LedgerSpace.sm),
        _MetricGrid(
          metrics: [
            _MetricData(
              title: 'Revenue',
              value: revenue,
              icon: Icons.payments_outlined,
              caption: change(revenue, previousRevenue),
            ),
            _MetricData(
              title: 'Gross profit',
              value: profit,
              icon: Icons.trending_up,
              caption: change(profit, previousProfit),
            ),
            _MetricData(
              title: 'Inventory value',
              value: total(widget.products, 'value'),
              icon: Icons.account_balance_wallet_outlined,
              caption: 'Current carrying cost',
            ),
            _MetricData(
              title: 'Available stock',
              value: total(widget.products, 'stock'),
              icon: Icons.inventory_2_outlined,
              caption: 'Current stock',
              length: true,
            ),
          ],
        ),
        const SizedBox(height: LedgerSpace.lg),
        SectionCard(
          title: 'Revenue & gross profit',
          action: TextButton(
            onPressed: widget.onSales,
            child: const Text('Sales'),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Legend(
                items: [
                  (scheme.primary, 'Revenue'),
                  (scheme.tertiary, 'Gross profit'),
                ],
              ),
              const SizedBox(height: LedgerSpace.sm),
              if (rows.isEmpty)
                const EmptyState(
                  icon: Icons.show_chart,
                  title: 'No sales in this period',
                  message: 'Record a sale to see trends.',
                )
              else
                SalesBars(
                  buckets: buckets,
                  start: start,
                  bucketDays: step,
                  onSelect: (i) {
                    final d = shift(start, i * step);
                    final e = shift(start, math.min(span, (i + 1) * step));
                    drill(d, e, periodRows(rows, d, e));
                  },
                ),
              const SizedBox(height: LedgerSpace.xs),
              Text(
                '${step == 1 ? 'Daily' : '$step-day'} totals · PKR · Select a bar to inspect records',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(height: LedgerSpace.lg),
        _Pair(
          first: SectionCard(
            title: 'Stock attention',
            action: TextButton(
              onPressed: widget.onInventory,
              child: const Text('View all'),
            ),
            child: low.isEmpty
                ? const EmptyState(
                    icon: Icons.check_circle_outline,
                    title: 'Stock levels look healthy',
                    message: 'No fabric is at or below its threshold.',
                  )
                : Column(
                    children: [
                      for (final p in low.take(5))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            amount(p, 'stock') == 0
                                ? Icons.error_outline
                                : Icons.inventory_2_outlined,
                            color: amount(p, 'stock') == 0
                                ? scheme.error
                                : scheme.onSurfaceVariant,
                          ),
                          title: Text('${p['name']}'),
                          subtitle: Text(
                            '${amount(p, 'stock') == 0 ? 'Out of stock' : 'Low stock'} · ${_metres(amount(p, 'stock'))} / target ${_metres(amount(p, 'threshold'))}',
                          ),
                          trailing: IconButton(
                            tooltip: 'Restock ${p['name']}',
                            onPressed: () => widget.onRestock(amount(p, 'id')),
                            icon: const Icon(Icons.add_shopping_cart),
                          ),
                        ),
                    ],
                  ),
          ),
          second: SectionCard(
            title: 'Top fabrics by revenue',
            child: ranked.isEmpty
                ? const EmptyState(
                    icon: Icons.leaderboard_outlined,
                    title: 'No revenue yet',
                    message: 'Revenue by fabric will appear here.',
                  )
                : Column(
                    children: [
                      for (final r in ranked.take(5))
                        Padding(
                          padding: const EdgeInsets.only(
                            bottom: LedgerSpace.sm,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${r.$1['name']}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: LedgerSpace.xs),
                                  Text(
                                    rupees(r.$2),
                                    style: theme.textTheme.labelMedium,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              TweenAnimationBuilder<double>(
                                tween: Tween(
                                  begin: 0,
                                  end: r.$2 / ranked.first.$2,
                                ),
                                duration:
                                    MediaQuery.of(context).disableAnimations
                                    ? Duration.zero
                                    : const Duration(milliseconds: 550),
                                curve: Curves.easeOutCubic,
                                builder: (_, value, _) =>
                                    LinearProgressIndicator(
                                      value: value,
                                      minHeight: 6,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: LedgerSpace.lg),
        SectionCard(
          title: 'Stock flow',
          subtitle: 'Meters · returns reduce net quantities',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Legend(
                items: [
                  (scheme.primary, 'Net purchased'),
                  (scheme.tertiary, 'Net sold'),
                ],
              ),
              const SizedBox(height: LedgerSpace.sm),
              if (buys.isEmpty && rows.isEmpty)
                const EmptyState(
                  icon: Icons.swap_vert,
                  title: 'No stock flow in this period',
                  message: 'Purchases and sales will appear here.',
                )
              else
                SalesBars(
                  buckets: volume,
                  start: start,
                  bucketDays: step,
                  length: true,
                ),
            ],
          ),
        ),
        const SizedBox(height: LedgerSpace.lg),
        _Pair(
          first: SectionCard(
            title: 'Inventory by category',
            child: categoryValues.isEmpty
                ? const EmptyState(
                    icon: Icons.donut_large_outlined,
                    title: 'No inventory value',
                    message: 'Add fabrics with stock to see the mix.',
                  )
                : CategoryDonut(
                    entries: categoryValues,
                    onCategory: widget.onCategory,
                  ),
          ),
          second: SectionCard(
            title: 'Profitability',
            child: profitable.isEmpty
                ? const EmptyState(
                    icon: Icons.insights_outlined,
                    title: 'No sales in this period',
                    message: 'Gross profit by fabric will appear here.',
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Highest gross profit',
                        style: theme.textTheme.labelMedium,
                      ),
                      for (final p in profitable.take(3))
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('${p.$1['name']}'),
                          trailing: Text(rupees(p.$2)),
                        ),
                      const Divider(height: LedgerSpace.lg),
                      Text(
                        'Lowest gross profit',
                        style: theme.textTheme.labelMedium,
                      ),
                      for (final p in profitable.reversed.take(3))
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('${p.$1['name']}'),
                          trailing: Text(
                            rupees(p.$2),
                            style: TextStyle(
                              color: p.$2 < 0 ? scheme.error : null,
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
        if (losses.isNotEmpty) ...[
          const SizedBox(height: LedgerSpace.lg),
          SectionCard(
            title: 'Margin alerts',
            subtitle: 'Sold below the allocated stock cost',
            child: Column(
              children: [
                for (final r in losses.take(5))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.warning_amber, color: scheme.error),
                    title: Text('${r['name']}'),
                    subtitle: const Text('Sold below allocated stock cost'),
                    trailing: Text(
                      rupees(amount(r, 'total') - amount(r, 'cost')),
                      style: TextStyle(color: scheme.error),
                    ),
                    onTap: widget.onSales,
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: LedgerSpace.lg),
        SectionCard(
          title: 'Recent sales',
          action: TextButton(
            onPressed: widget.onSales,
            child: const Text('View all'),
          ),
          child: widget.sales.isEmpty
              ? const EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'No sales recorded',
                  message: 'Your latest sales will appear here.',
                )
              : Column(
                  children: [
                    for (final r in widget.sales.take(5))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: scheme.secondaryContainer,
                          child: Icon(
                            Icons.receipt_long,
                            size: 20,
                            color: scheme.onSecondaryContainer,
                          ),
                        ),
                        title: Text('${r['name']}'),
                        subtitle: Text(
                          '${_metres(amount(r, 'quantity'))} · ${r['contact_name'] ?? 'Walk-in'}',
                        ),
                        trailing: Text(rupees(amount(r, 'total'))),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _MetricData {
  final String title;
  final int value;
  final IconData icon;
  final String caption;
  final bool length;

  const _MetricData({
    required this.title,
    required this.value,
    required this.icon,
    required this.caption,
    this.length = false,
  });
}

class _MetricGrid extends StatelessWidget {
  final List<_MetricData> metrics;

  const _MetricGrid({required this.metrics});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 850
            ? 4
            : constraints.maxWidth >= 400
            ? 2
            : 1;
        final width =
            (constraints.maxWidth - (columns - 1) * LedgerSpace.sm) / columns;
        return Wrap(
          spacing: LedgerSpace.sm,
          runSpacing: LedgerSpace.sm,
          children: [
            for (final metric in metrics)
              SizedBox(
                width: width,
                child: _MetricCard(metric: metric),
              ),
          ],
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  final _MetricData metric;

  const _MetricCard({required this.metric});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(LedgerSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(metric.title, style: theme.textTheme.labelLarge),
                ),
                Icon(metric.icon, size: 18, color: scheme.onSurfaceVariant),
              ],
            ),
            const SizedBox(height: LedgerSpace.sm + 2),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: metric.value.toDouble()),
              duration: MediaQuery.of(context).disableAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 650),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  metric.length
                      ? '${(value / 1000).toStringAsFixed(2)} m'
                      : rupees(value),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              metric.caption,
              style: theme.textTheme.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _OverviewCard extends StatelessWidget {
  final bool hasInventory;
  final int lowStock;
  final int lossLines;
  final VoidCallback onAdd;
  final VoidCallback onInventory;

  const _OverviewCard({
    required this.hasInventory,
    required this.lowStock,
    required this.lossLines,
    required this.onAdd,
    required this.onInventory,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(LedgerSpace.lg),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final showIcon = constraints.maxWidth >= 380;
            final copy = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  hasInventory
                      ? 'Your business at a glance'
                      : 'Start your inventory',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: LedgerSpace.xxs),
                Text(
                  hasInventory
                      ? '$lowStock fabrics need stock attention · $lossLines negative-margin lines in this period'
                      : 'Add a fabric, then record its opening purchase.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onPrimaryContainer.withValues(alpha: 0.82),
                  ),
                ),
              ],
            );
            final action = hasInventory
                ? OutlinedButton.icon(
                    onPressed: onInventory,
                    icon: const Icon(Icons.inventory_2_outlined),
                    label: const Text('View inventory'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: scheme.onPrimaryContainer,
                      side: BorderSide(
                        color: scheme.onPrimaryContainer.withValues(
                          alpha: 0.28,
                        ),
                      ),
                    ),
                  )
                : FilledButton.icon(
                    onPressed: onAdd,
                    icon: const Icon(Icons.add),
                    label: const Text('Add first fabric'),
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.onPrimaryContainer,
                      foregroundColor: scheme.primaryContainer,
                    ),
                  );

            return Wrap(
              spacing: LedgerSpace.lg,
              runSpacing: LedgerSpace.md,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (showIcon)
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: scheme.onPrimaryContainer.withValues(alpha: 0.10),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      hasInventory
                          ? Icons.insights_outlined
                          : Icons.inventory_2_outlined,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: copy,
                ),
                action,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final List<(Color, String)> items;

  const _Legend({required this.items});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: LedgerSpace.md,
      runSpacing: LedgerSpace.xs,
      children: [
        for (final item in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: item.$1,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 6),
              Text(item.$2, style: theme.textTheme.bodySmall),
            ],
          ),
      ],
    );
  }
}

class _Pair extends StatelessWidget {
  final Widget first;
  final Widget second;

  const _Pair({required this.first, required this.second});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 750) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              first,
              const SizedBox(height: LedgerSpace.lg),
              second,
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: first),
              const SizedBox(width: LedgerSpace.lg),
              Expanded(child: second),
            ],
          ),
        );
      },
    );
  }
}

class SalesBars extends StatelessWidget {
  final List<(int, int)> buckets;
  final DateTime start;
  final int bucketDays;
  final bool length;
  final ValueChanged<int>? onSelect;

  const SalesBars({
    super.key,
    required this.buckets,
    required this.start,
    this.bucketDays = 1,
    this.length = false,
    this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final maxValue = buckets.fold<int>(
      1,
      (m, b) => math.max(m, math.max(b.$1, b.$2)),
    );
    final minValue = buckets.fold<int>(
      0,
      (m, b) => math.min(m, math.min(b.$1, b.$2)),
    );

    String fmt(int n) =>
        length ? '${(n / 1000).toStringAsFixed(2)} m' : rupees(n);
    DateTime when(int i) =>
        DateTime(start.year, start.month, start.day + i * bucketDays);
    final labelEvery = math.max(1, (buckets.length / 6).ceil());

    return Semantics(
      label: length ? 'Net stock flow chart' : 'Revenue and gross profit chart',
      child: SizedBox(
        height: 200,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final step = constraints.maxWidth / buckets.length;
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
                            '${when(i).toString().substring(0, 10)}\n${length ? 'Purchased' : 'Revenue'}: ${fmt(buckets[i].$1)}\n${length ? 'Sold' : 'Gross profit'}: ${fmt(buckets[i].$2)}',
                        child: InkWell(
                          onTap: onSelect == null ? null : () => onSelect!(i),
                          borderRadius: BorderRadius.circular(6),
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
                              SizedBox(
                                height: 16,
                                child:
                                    step >= 18 &&
                                        (i % labelEvery == 0 ||
                                            i == buckets.length - 1)
                                    ? Text(
                                        '${when(i).day}',
                                        style: theme.textTheme.labelSmall,
                                      )
                                    : null,
                              ),
                            ],
                          ),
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

class CategoryDonut extends StatelessWidget {
  final List<MapEntry<String, int>> entries;
  final ValueChanged<String>? onCategory;

  const CategoryDonut({super.key, required this.entries, this.onCategory});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = [
      scheme.primary,
      scheme.tertiary,
      scheme.secondary,
      const Color(0xffb08968),
      const Color(0xff6f8f9e),
      const Color(0xff8a9a5b),
    ];
    final top = entries.take(5).toList();
    if (entries.length > 5) {
      top.add(
        MapEntry(
          'Other',
          entries.skip(5).fold<int>(0, (sum, entry) => sum + entry.value),
        ),
      );
    }
    final sum = top.fold<int>(0, (sum, entry) => sum + entry.value);

    return Column(
      children: [
        SizedBox(
          height: 164,
          width: 164,
          child: Stack(
            alignment: Alignment.center,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: MediaQuery.of(context).disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 650),
                builder: (context, value, _) => CustomPaint(
                  size: const Size(164, 164),
                  painter: _Donut(
                    top.map((entry) => entry.value).toList(),
                    palette,
                    value,
                    scheme.surfaceContainerHighest,
                  ),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Stock value', style: theme.textTheme.labelSmall),
                  const SizedBox(height: 2),
                  SizedBox(
                    width: 112,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        rupees(sum),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: LedgerSpace.sm),
        for (var i = 0; i < top.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: InkWell(
              onTap: onCategory == null || top[i].key == 'Other'
                  ? null
                  : () => onCategory!(top[i].key),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: palette[i],
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(width: LedgerSpace.xs),
                    Expanded(
                      child: Text(
                        top[i].key,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: LedgerSpace.xs),
                    Text(rupees(top[i].value)),
                    const SizedBox(width: LedgerSpace.xs),
                    SizedBox(
                      width: 46,
                      child: Text(
                        '${(top[i].value * 100 / sum).toStringAsFixed(1)}%',
                        textAlign: TextAlign.end,
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Donut extends CustomPainter {
  final List<int> values;
  final List<Color> colors;
  final double t;
  final Color track;

  _Donut(this.values, this.colors, this.t, this.track);

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<int>(0, (sum, value) => sum + value);
    if (total == 0) return;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 14;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = track);

    var angle = -math.pi / 2;
    const gap = 0.025;
    for (var i = 0; i < values.length; i++) {
      final sweep = values[i] / total * math.pi * 2;
      if (sweep <= gap) continue;
      canvas.drawArc(
        rect,
        angle + gap / 2,
        (sweep - gap) * t,
        false,
        paint..color = colors[i],
      );
      angle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _Donut oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.values != values ||
      oldDelegate.colors != colors ||
      oldDelegate.track != track;
}

class _Bars extends CustomPainter {
  final (int, int) values;
  final int min;
  final int max;
  final double t;
  final ColorScheme scheme;

  _Bars(this.values, this.min, this.max, this.t, this.scheme);

  @override
  void paint(Canvas canvas, Size size) {
    final range = math.max(1, max - min);
    final zero = size.height * max / range;
    final width = math.min(14.0, math.max(3.0, size.width * 0.28));

    canvas.drawLine(
      Offset(0, zero),
      Offset(size.width, zero),
      Paint()..color = scheme.outlineVariant,
    );

    for (var i = 0; i < 2; i++) {
      final value = i == 0 ? values.$1 : values.$2;
      if (value == 0) continue;
      final y = zero - value / range * size.height * t;
      final x =
          size.width / 2 +
          (i == 0 ? -width - size.width * 0.04 : size.width * 0.04);
      final top = math.min(y, zero);
      final bottom = math.max(y, zero);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(x, top, x + width, bottom == top ? top + 2 : bottom),
          const Radius.circular(4),
        ),
        Paint()..color = i == 0 ? scheme.primary : scheme.tertiary,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Bars oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.values != values ||
      oldDelegate.min != min ||
      oldDelegate.max != max;
}
