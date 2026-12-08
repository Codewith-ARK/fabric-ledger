import 'dart:convert';
import 'dart:math' as math;
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'format.dart';
import 'platform/platform.dart' as platform;
import 'store.dart';
import 'design.dart';
import 'ui/layout.dart';
import 'dashboard.dart';
import 'commerce.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Startup());
}

class Startup extends StatefulWidget {
  const Startup({super.key});
  @override
  State<Startup> createState() => _StartupState();
}

class _StartupState extends State<Startup> {
  late Future<Store> opening;
  @override
  void initState() {
    super.initState();
    opening = platform.openStore();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Store>(
    future: opening,
    builder: (context, snapshot) {
      if (snapshot.hasData) return Ledger(snapshot.data!);
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Fabric Ledger',
        home: Scaffold(
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Fabric Ledger',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (snapshot.hasError) ...[
                      const Text('Could not open local inventory storage.'),
                      const SizedBox(height: 12),
                      SelectableText(snapshot.error.toString()),
                      const SizedBox(height: 12),
                      const Text(
                        'On web, run dart run sqflite_common_ffi_web:setup and restart Flutter. Do not clear existing site data.',
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () =>
                            setState(() => opening = platform.openStore()),
                        child: const Text('Retry'),
                      ),
                    ] else ...[
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      const Text('Opening local inventory storage...'),
                      const SizedBox(height: 8),
                      const Text(
                        'If this does not finish, check the browser console and SQLite setup.',
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

String cash(num n) => formatPaisa(n);
String metres(num n) =>
    '${(n / 1000).toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '')} m';
int val(Map<String, Object?> r, String k) => r[k] as int? ?? 0;
String str(Map<String, Object?> r, String k) => r[k]?.toString() ?? '';
String date(Map<String, Object?> r) =>
    str(r, 'date').replaceFirst('T', ' ').split('.').first;

class Ledger extends StatefulWidget {
  final Store store;
  const Ledger(this.store, {super.key});
  @override
  State<Ledger> createState() => _LedgerState();
}

class _LedgerState extends State<Ledger> {
  bool dark = false, demo = false;
  Store? demoStore;
  bool switching = false;
  @override
  void initState() {
    super.initState();
    loadTheme();
  }

  Future<void> loadTheme() async {
    try {
      final setting = await widget.store.setting('theme', 'light');
      if (mounted) setState(() => dark = setting == 'dark');
    } catch (_) {}
  }

  Future<void> toggleTheme() async {
    setState(() => dark = !dark);
    try {
      await widget.store.setSetting('theme', dark ? 'dark' : 'light');
    } catch (_) {}
  }

  Future<void> toggleDemo() async {
    if (switching) return;
    if (demo) {
      setState(() => demo = false);
      return;
    }
    setState(() => switching = true);
    try {
      demoStore ??= await platform.openStore(demo: true);
      await seedDemo(demoStore!);
      if (mounted) setState(() => demo = true);
    } catch (e) {
      rethrow;
    } finally {
      if (mounted) setState(() => switching = false);
    }
  }

  @override
  void dispose() {
    demoStore?.db.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Fabric Ledger',
    theme: theme(false),
    darkTheme: theme(true),
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    home: Home(
      demo ? demoStore! : widget.store,
      key: ValueKey(demo),
      demo: demo,
      onDemo: toggleDemo,
      onTheme: toggleTheme,
    ),
  );
  ThemeData theme(bool dark) =>
      ledgerTheme(dark ? Brightness.dark : Brightness.light);
}

class Home extends StatefulWidget {
  final Store store;
  final VoidCallback onTheme;
  final Future<void> Function() onDemo;
  final bool demo;
  const Home(
    this.store, {
    required this.onTheme,
    required this.onDemo,
    this.demo = false,
    super.key,
  });
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  static const names = [
    'Overview',
    'Inventory',
    'Purchases',
    'Sales',
    'Contacts',
    'Stock movements',
    'Reports',
    'Settings',
  ];
  static const icons = [
    Icons.dashboard_outlined,
    Icons.inventory_2_outlined,
    Icons.shopping_bag_outlined,
    Icons.receipt_long_outlined,
    Icons.people_outline,
    Icons.swap_vert,
    Icons.bar_chart,
    Icons.settings_outlined,
  ];
  int page = 0, searchEpoch = 0;
  bool loading = true, onboardingDismissed = false, backupRunning = false;
  String? error;
  String stockFilter = 'Active', sort = 'Name';
  String search = '', business = 'Fabric Ledger';
  String logo = '';
  Timer? backupTimer;
  DateTimeRange? range, dashboardRange;
  int dashboardDays = 7;
  final ScrollController scroll = ScrollController();
  static const subtitles = [
    'Monitor your textile business',
    'Manage fabric catalog and availability',
    'Record incoming fabric batches',
    'Record outgoing fabric and revenue',
    'Manage suppliers and customers',
    'Audit all inventory changes',
    'Understand revenue and gross margin',
    'Manage your local workspace',
  ];
  List<Map<String, Object?>> products = [],
      purchases = [],
      sales = [],
      contacts = [],
      expenses = [],
      invoices = [],
      activity = [];
  Store get store => widget.store;
  @override
  void initState() {
    super.initState();
    reload();
    if (!widget.demo) {
      unawaited(autoBackup());
      backupTimer = Timer.periodic(
        const Duration(hours: 1),
        (_) => unawaited(autoBackup()),
      );
    }
  }

  @override
  void dispose() {
    backupTimer?.cancel();
    scroll.dispose();
    super.dispose();
  }

  Future<void> autoBackup() async {
    if (backupRunning) return;
    backupRunning = true;
    try {
      final enabled = await store.setting('auto_backup', 'yes');
      final retention =
          int.tryParse(await store.setting('backup_retention', '7')) ?? 7;
      if (enabled == 'yes') {
        await platform.autoBackup(store, retention.clamp(1, 30).toInt());
      }
    } catch (e) {
      message('Automatic backup failed: $e', error: true);
    } finally {
      backupRunning = false;
    }
  }

  Future<void> reload() async {
    try {
      final a = await store.products(),
          b = await store.purchases(),
          c = await store.sales(),
          d = await store.contacts(),
          e = await store.setting('business', 'Fabric Ledger'),
          f = await store.expenses(),
          g = await store.invoices(),
          h = await store.activity(),
          sf = await store.setting('stock_filter', 'Active'),
          so = await store.setting('inventory_sort', 'Name'),
          lg = await store.setting('business_logo', ''),
          currency = await store.setting('currency_label', 'Rs.'),
          onboard = await store.setting('onboarding_dismissed', 'no'),
          dd = await store.setting('dashboard_days', '7'),
          ds = await store.setting('dashboard_start', ''),
          de = await store.setting('dashboard_end', ''),
          rs = await store.setting('report_start', ''),
          re = await store.setting('report_end', '');
      if (!mounted) return;
      currencyLabel = currency == 'PKR' ? 'PKR' : 'Rs.';
      setState(() {
        products = a;
        purchases = b;
        sales = c;
        contacts = d;
        business = e;
        expenses = f;
        invoices = g;
        activity = h;
        stockFilter =
            ['Active', 'Low stock', 'Archived', 'Favorites', 'All'].contains(sf)
            ? sf
            : 'Active';
        sort = ['Name', 'Stock', 'Value', 'Profit', 'Recent'].contains(so)
            ? so
            : 'Name';
        logo = lg;
        onboardingDismissed = onboard == 'yes';
        dashboardRange = parseRange(ds, de);
        dashboardDays = [-1, 0, 1, 7, 30].contains(int.tryParse(dd))
            ? int.parse(dd)
            : 7;
        if (dashboardDays == 0 && dashboardRange == null) dashboardDays = 7;
        range = parseRange(rs, re);
        loading = false;
        error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          loading = false;
        });
      }
    }
  }

  void go(int i) {
    setState(() {
      page = i;
      search = '';
      searchEpoch++;
    });
    resetScroll();
  }

  void goSearch(int i, String q) {
    setState(() {
      page = i;
      search = q;
      searchEpoch++;
    });
    resetScroll();
  }

  void resetScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) scroll.jumpTo(0);
    });
  }

  void message(String text, {bool success = false, bool error = false}) {
    if (!mounted) return;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final foreground = error
        ? scheme.onErrorContainer
        : scheme.onInverseSurface;
    final width = MediaQuery.sizeOf(context).width;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          width: width >= 600 ? 480 : null,
          backgroundColor: error
              ? scheme.errorContainer
              : scheme.inverseSurface,
          closeIconColor: foreground,
          duration: Duration(seconds: error ? 8 : 4),
          content: Row(
            children: [
              if (success || error) ...[
                Icon(
                  error ? Icons.error_outline : Icons.check_circle_outline,
                  color: foreground,
                  size: 20,
                ),
                const SizedBox(width: LedgerSpace.sm),
              ],
              Expanded(
                child: Text(text, style: TextStyle(color: foreground)),
              ),
            ],
          ),
        ),
        snackBarAnimationStyle: MediaQuery.disableAnimationsOf(context)
            ? AnimationStyle.noAnimation
            : const AnimationStyle(
                duration: Duration(milliseconds: 250),
                reverseDuration: Duration(milliseconds: 200),
              ),
      );
  }

  Future<void> run(Future<void> Function() f) async {
    try {
      await f();
      await reload();
      message('Saved successfully', success: true);
    } catch (e) {
      message(e.toString(), error: true);
    }
  }

  Widget nav(bool drawer) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return NavigationDrawer(
      selectedIndex: page,
      onDestinationSelected: (i) {
        go(i);
        if (drawer) Navigator.pop(context);
      },
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            LedgerSpace.lg,
            LedgerSpace.lg,
            LedgerSpace.lg,
            LedgerSpace.md,
          ),
          child: Row(
            children: [
              brandMark(size: 38),
              const SizedBox(width: LedgerSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      business,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.demo ? 'Demo workspace' : 'Local workspace',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(),
        const SizedBox(height: LedgerSpace.xs),
        for (int i = 0; i < names.length; i++)
          NavigationDrawerDestination(
            icon: Icon(icons[i]),
            label: Text(names[i]),
          ),
        const SizedBox(height: LedgerSpace.sm),
        const Divider(),
        Padding(
          padding: const EdgeInsets.all(LedgerSpace.lg),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: widget.demo ? scheme.tertiary : scheme.primary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: LedgerSpace.xs),
              Expanded(
                child: Text(
                  widget.demo ? 'Demo · fictional data' : 'Offline · PKR',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget brandMark({double size = 30}) {
    final scheme = Theme.of(context).colorScheme;
    Widget fallback() => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        Icons.layers_rounded,
        size: size * 0.6,
        color: scheme.onPrimaryContainer,
      ),
    );
    if (logo.isEmpty) return fallback();
    try {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.memory(
          base64Decode(logo),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback(),
        ),
      );
    } catch (_) {
      return fallback();
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 1100;
    final rail = size.width >= 720 && !wide && size.height >= 650;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            globalSearch(),
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
            globalSearch(),
        const SingleActivator(
          LogicalKeyboardKey.keyN,
          control: true,
          shift: true,
        ): () =>
            transaction(false),
        const SingleActivator(
          LogicalKeyboardKey.keyP,
          control: true,
          shift: true,
        ): () =>
            transaction(true),
        const SingleActivator(LogicalKeyboardKey.digit1, alt: true): () =>
            go(0),
        const SingleActivator(LogicalKeyboardKey.digit2, alt: true): () =>
            go(1),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          drawer: wide || rail ? null : nav(true),
          appBar: wide || rail
              ? null
              : AppBar(
                  title: Row(
                    children: [
                      brandMark(size: 26),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          business,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    IconButton(
                      tooltip: 'Search (Ctrl+K)',
                      onPressed: globalSearch,
                      icon: const Icon(Icons.search),
                    ),
                    IconButton(
                      tooltip: 'Toggle appearance',
                      onPressed: widget.onTheme,
                      icon: const Icon(Icons.contrast),
                    ),
                  ],
                ),
          body: SafeArea(
            top: wide || rail,
            child: Row(
              children: [
                if (wide) SizedBox(width: 252, child: nav(false)),
                if (rail)
                  NavigationRail(
                    selectedIndex: page,
                    onDestinationSelected: go,
                    labelType: NavigationRailLabelType.none,
                    leading: Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 16),
                      child: Tooltip(
                        message: business,
                        child: brandMark(size: 34),
                      ),
                    ),
                    destinations: [
                      for (int i = 0; i < names.length; i++)
                        NavigationRailDestination(
                          icon: Tooltip(
                            message: names[i],
                            child: Icon(icons[i]),
                          ),
                          label: Text(names[i]),
                        ),
                    ],
                  ),
                if (wide || rail) const VerticalDivider(width: 1),
                Expanded(
                  child: buildBody(wide: wide, rail: rail),
                ),
              ],
            ),
          ),
          floatingActionButton: loading || error != null
              ? null
              : FloatingActionButton.small(
                  tooltip: 'Quick actions',
                  onPressed: quickActions,
                  child: const Icon(Icons.add),
                ),
        ),
      ),
    );
  }

  Widget buildBody({required bool wide, required bool rail}) {
    if (loading) return const LedgerSkeleton();
    if (error != null) {
      final theme = Theme.of(context);
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(LedgerSpace.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 32,
                    color: theme.colorScheme.error,
                  ),
                  const SizedBox(height: LedgerSpace.sm),
                  Text(
                    'Could not load workspace',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: LedgerSpace.xs),
                  Text(
                    error!,
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: LedgerSpace.md),
                  FilledButton(onPressed: reload, child: const Text('Retry')),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final width = MediaQuery.sizeOf(context).width;
    final horizontal = wide
        ? LedgerSpace.xl
        : width >= 720
        ? LedgerSpace.lg
        : LedgerSpace.md;
    return Scrollbar(
      controller: scroll,
      child: SingleChildScrollView(
        controller: scroll,
        padding: EdgeInsets.fromLTRB(
          horizontal,
          LedgerSpace.lg,
          horizontal,
          104,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1280),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: widget.demo ? 'Demo · ${names[page]}' : names[page],
                  subtitle: subtitles[page],
                  actions: pageActions(showChrome: wide || rail),
                ),
                const SizedBox(height: LedgerSpace.lg),
                Column(
                  key: ValueKey(page),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: content(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> pageActions({required bool showChrome}) => [
    if (showChrome)
      IconButton(
        tooltip: 'Global search (Ctrl+K)',
        onPressed: globalSearch,
        icon: const Icon(Icons.search),
      ),
    if (showChrome)
      IconButton(
        tooltip: 'Toggle appearance',
        onPressed: widget.onTheme,
        icon: const Icon(Icons.contrast),
      ),
    if (page == 0 || page == 3)
      FilledButton.icon(
        onPressed: () => transaction(false),
        icon: const Icon(Icons.add),
        label: const Text('New sale'),
      ),
    if (page == 2 || page == 3)
      OutlinedButton.icon(
        onPressed: () => invoiceHistory(page == 2),
        icon: const Icon(Icons.receipt_long),
        label: const Text('Invoices & drafts'),
      ),
    if (page == 0 || page == 2)
      OutlinedButton.icon(
        onPressed: () => transaction(true),
        icon: const Icon(Icons.add),
        label: const Text('Purchase'),
      ),
    if (page == 1)
      FilledButton.icon(
        onPressed: () => productForm(),
        icon: const Icon(Icons.add),
        label: const Text('Add fabric'),
      ),
    if (page == 4)
      FilledButton.icon(
        onPressed: () => contactForm(),
        icon: const Icon(Icons.add),
        label: const Text('Add contact'),
      ),
    if (page == 5)
      OutlinedButton.icon(
        onPressed: () => transaction(true, adjust: true),
        icon: const Icon(Icons.add),
        label: const Text('Stock in'),
      ),
    if (page == 5)
      OutlinedButton.icon(
        onPressed: () => transaction(false, adjust: true),
        icon: const Icon(Icons.remove),
        label: const Text('Stock out'),
      ),
  ];
  int sum(List<Map<String, Object?>> rows, String key) =>
      rows.fold(0, (a, r) => a + val(r, key));
  List<Map<String, Object?>> get realSales => sales
      .where((r) => r['kind'] == 'sale' || r['kind'] == 'sale_return')
      .map(
        (r) => r['kind'] == 'sale_return'
            ? {...r, 'quantity': -val(r, 'quantity')}
            : r,
      )
      .toList();
  List<Map<String, Object?>> get realPurchases =>
      purchases.where((r) => r['kind'] == 'purchase').toList();
  List<Map<String, Object?>> filter(List<Map<String, Object?>> rows) => rows
      .where(
        (r) => r.entries
            .where((e) => e.key != 'image')
            .map((e) => e.value)
            .join(' ')
            .toLowerCase()
            .contains(search.toLowerCase()),
      )
      .toList();
  List<Map<String, Object?>> get visibleProducts {
    final rows = filter(products)
        .where(
          (r) =>
              stockFilter == 'All' ||
              (stockFilter == 'Archived'
                  ? val(r, 'archived') == 1
                  : val(r, 'archived') == 0 &&
                        (stockFilter != 'Low stock' ||
                            val(r, 'stock') <= val(r, 'threshold')) &&
                        (stockFilter != 'Favorites' ||
                            val(r, 'favorite') == 1)),
        )
        .toList();
    int profit(Map<String, Object?> r) => realSales
        .where((x) => x['product'] == r['id'])
        .fold<int>(0, (a, b) => a + val(b, 'total') - val(b, 'cost'));
    String latest(Map<String, Object?> r) =>
        ([...purchases, ...sales]
                .where((x) => x['product'] == r['id'])
                .map((x) => str(x, 'date'))
                .toList()
              ..sort())
            .lastOrNull ??
        '';
    rows.sort(
      (a, b) => switch (sort) {
        'Stock' => val(b, 'stock').compareTo(val(a, 'stock')),
        'Value' => val(b, 'value').compareTo(val(a, 'value')),
        'Profit' => profit(b).compareTo(profit(a)),
        'Recent' => latest(b).compareTo(latest(a)),
        _ => str(
          a,
          'name',
        ).toLowerCase().compareTo(str(b, 'name').toLowerCase()),
      },
    );
    return rows;
  }

  Widget stockFilters() => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: LedgerSpace.md,
    runSpacing: LedgerSpace.xs,
    children: [
      Wrap(
        spacing: LedgerSpace.xs,
        runSpacing: LedgerSpace.xs,
        children: [
          for (final f in [
            'Active',
            'Low stock',
            'Archived',
            'Favorites',
            'All',
          ])
            ChoiceChip(
              label: Text(f),
              selected: stockFilter == f,
              onSelected: (_) async {
                setState(() => stockFilter = f);
                await store.setSetting('stock_filter', f);
              },
            ),
        ],
      ),
      Wrap(
        spacing: LedgerSpace.xs,
        runSpacing: LedgerSpace.xs,
        children: [
          PopupMenuButton<String>(
            tooltip: 'Sort inventory',
            onSelected: (v) async {
              setState(() => sort = v);
              await store.setSetting('inventory_sort', v);
            },
            itemBuilder: (_) => [
              for (final v in ['Name', 'Stock', 'Value', 'Profit', 'Recent'])
                CheckedPopupMenuItem(
                  value: v,
                  checked: sort == v,
                  child: Text(v),
                ),
            ],
            child: Chip(
              label: Text('Sort: $sort'),
              avatar: const Icon(Icons.sort, size: 18),
            ),
          ),
          OutlinedButton.icon(
            onPressed: bulkProducts,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Bulk edit'),
          ),
        ],
      ),
    ],
  );

  Widget searchBox() => Padding(
    padding: const EdgeInsets.only(bottom: LedgerSpace.md),
    child: TextFormField(
      key: ValueKey('$page-$searchEpoch'),
      initialValue: search,
      textInputAction: TextInputAction.search,
      onChanged: (v) => setState(() => search = v),
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search),
        hintText: 'Search records',
        suffixIcon: search.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                onPressed: () {
                  setState(() {
                    search = '';
                    searchEpoch++;
                  });
                },
                icon: const Icon(Icons.close),
              ),
      ),
    ),
  );

  Widget panel(
    String title,
    Widget child, {
    String? subtitle,
    Widget? action,
  }) => SectionCard(
    title: title,
    subtitle: subtitle,
    action: action,
    child: child,
  );

  Widget metrics(List<(String, String)> items) => LayoutBuilder(
    builder: (context, c) {
      final theme = Theme.of(context);
      final count = c.maxWidth >= 720
          ? 3
          : c.maxWidth >= 480
          ? 2
          : 1;
      final width = (c.maxWidth - (count - 1) * LedgerSpace.sm) / count;
      return Wrap(
        spacing: LedgerSpace.sm,
        runSpacing: LedgerSpace.sm,
        children: [
          for (final item in items)
            SizedBox(
              width: width,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(LedgerSpace.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.$1,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: LedgerSpace.xs),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          item.$2,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
  Widget table(List<String> headers, List<List<Widget>> rows) => LedgerTable(
    headers,
    rows,
    key: ValueKey('$page-${headers.join()}-$search-$stockFilter'),
  );
  List<Widget> cells(List<Object?> v) =>
      v.map((x) => Text(x?.toString() ?? '—')).toList();
  Widget salesTable(List<Map<String, Object?>> rows) => table(
    [
      'Fabric',
      'Length',
      'Rate / m',
      'Revenue',
      'Cost',
      'Gross profit',
      'Contact',
      'Recorded',
      'Type',
      'Actions',
    ],
    [
      for (final r in rows)
        [
          ...cells([
            r['name'],
            metres(val(r, 'quantity')),
            cash(val(r, 'rate')),
            cash(val(r, 'total')),
            cash(val(r, 'cost')),
            cash(val(r, 'total') - val(r, 'cost')),
            r['contact_name'],
            date(r),
            r['kind'],
          ]),
          if (r['kind'] == 'sale')
            TextButton(
              onPressed: () => returnLine(r, false),
              child: const Text('Return'),
            )
          else
            const Text('—'),
        ],
    ],
  );
  List<Widget> content() {
    switch (page) {
      case 0:
        return [
          if (!widget.demo &&
              !onboardingDismissed &&
              realPurchases.isEmpty) ...[
            onboardingCard(),
            const SizedBox(height: LedgerSpace.lg),
          ],
          Dashboard(
            initialDays: dashboardDays,
            initialCustom: dashboardRange,
            onPeriodChanged: saveDashboardRange,
            products: products,
            sales: realSales,
            purchases: [
              ...realPurchases,
              ...sales
                  .where((r) => r['kind'] == 'purchase_return')
                  .map((r) => {...r, 'quantity': -val(r, 'quantity')}),
            ],
            onSale: () => transaction(false),
            onPurchase: () => transaction(true),
            onAdd: () => productForm(),
            onInventory: () => go(1),
            onCategory: (c) => goSearch(1, c == 'Uncategorized' ? '' : c),
            onSales: () => go(3),
            onRestock: (id) => transaction(true, productId: id),
          ),
        ];
      case 1:
        {
          final rows = visibleProducts;
          return [
            searchBox(),
            stockFilters(),
            const SizedBox(height: LedgerSpace.sm),
            panel(
              'Fabric catalog',
              table(
                [
                  'Fabric',
                  'SKU',
                  'Category',
                  'Available',
                  'Value',
                  'Status',
                  'Actions',
                ],
                [
                  for (final r in rows)
                    [
                      TextButton(
                        onPressed: () => fabricDetails(r),
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 4,
                          children: [
                            if (str(r, 'image').isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: Image.memory(
                                    base64Decode(str(r, 'image')),
                                    width: 30,
                                    height: 30,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => const Icon(
                                      Icons.image_not_supported,
                                      size: 20,
                                    ),
                                  ),
                                ),
                              ),
                            if (val(r, 'favorite') == 1)
                              const Icon(Icons.star, size: 14),
                            Text(str(r, 'name')),
                          ],
                        ),
                      ),
                      ...cells([
                        r['sku'],
                        r['category'],
                        metres(val(r, 'stock')),
                        cash(val(r, 'value')),
                        val(r, 'archived') == 1
                            ? 'Archived'
                            : val(r, 'stock') <= val(r, 'threshold')
                            ? 'Low stock'
                            : 'Available',
                      ]),
                      PopupMenuButton<String>(
                        tooltip: 'Fabric actions',
                        onSelected: (v) {
                          if (v == 'edit') {
                            productForm(record: r);
                          } else if (v == 'purchase') {
                            transaction(true, productId: val(r, 'id'));
                          } else if (v == 'sale') {
                            transaction(false, productId: val(r, 'id'));
                          } else if (v == 'favorite') {
                            run(
                              () => store.product({
                                'favorite': val(r, 'favorite') == 1 ? 0 : 1,
                              }, val(r, 'id')),
                            );
                          } else {
                            run(
                              () => store.product({
                                'archived': val(r, 'archived') == 1 ? 0 : 1,
                              }, val(r, 'id')),
                            );
                          }
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: 'edit',
                            child: Text('Edit'),
                          ),
                          PopupMenuItem(
                            value: 'favorite',
                            child: Text(
                              val(r, 'favorite') == 1
                                  ? 'Remove favorite'
                                  : 'Favorite',
                            ),
                          ),
                          PopupMenuItem(
                            value: 'purchase',
                            enabled: val(r, 'archived') == 0,
                            child: const Text('Record purchase'),
                          ),
                          PopupMenuItem(
                            value: 'sale',
                            enabled:
                                val(r, 'archived') == 0 && val(r, 'stock') > 0,
                            child: const Text('Record sale'),
                          ),
                          PopupMenuItem(
                            value: 'archive',
                            enabled:
                                val(r, 'stock') == 0 || val(r, 'archived') == 1,
                            child: Text(
                              val(r, 'archived') == 1 ? 'Restore' : 'Archive',
                            ),
                          ),
                        ],
                      ),
                    ],
                ],
              ),
              subtitle:
                  '${rows.length} ${rows.length == 1 ? 'fabric' : 'fabrics'} shown',
            ),
          ];
        }
      case 2:
        {
          final rows = filter(realPurchases);
          return [
            searchBox(),
            panel(
              'Purchase history',
              table(
                [
                  'Fabric',
                  'Purchased',
                  'Remaining',
                  'Rate / m',
                  'Total',
                  'Supplier',
                  'Recorded',
                  'Roll',
                  'Actions',
                ],
                [
                  for (final r in rows)
                    [
                      ...cells([
                        r['name'],
                        metres(val(r, 'quantity')),
                        metres(val(r, 'remaining')),
                        cash(val(r, 'rate')),
                        cash(val(r, 'total')),
                        r['contact_name'],
                        date(r),
                        str(r, 'roll_code').isEmpty
                            ? 'Batch #${r['id']}'
                            : r['roll_code'],
                      ]),
                      TextButton(
                        onPressed: val(r, 'remaining') > 0
                            ? () => returnLine(r, true)
                            : null,
                        child: const Text('Return'),
                      ),
                    ],
                ],
              ),
              subtitle:
                  '${rows.length} ${rows.length == 1 ? 'purchase' : 'purchases'} shown',
            ),
          ];
        }
      case 3:
        {
          final rows = filter(realSales);
          return [
            searchBox(),
            panel(
              'Sales history',
              salesTable(rows),
              subtitle:
                  '${rows.length} ${rows.length == 1 ? 'sale' : 'sales'} shown',
            ),
          ];
        }
      case 4:
        {
          final rows = filter(contacts);
          return [
            searchBox(),
            panel(
              'Contacts',
              table(
                ['Name', 'Type', 'Phone', 'Actions'],
                [
                  for (final r in rows)
                    [
                      TextButton(
                        onPressed: () => showContactLedger(
                          context,
                          store,
                          r,
                          purchases,
                          sales,
                          invoices,
                        ),
                        child: Text(str(r, 'name')),
                      ),
                      ...cells([r['kind'], r['phone']]),
                      IconButton(
                        tooltip: 'Edit contact',
                        onPressed: () => contactForm(r),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                    ],
                ],
              ),
              subtitle:
                  '${rows.length} ${rows.length == 1 ? 'contact' : 'contacts'} shown',
            ),
          ];
        }
      case 5:
        {
          final moves = [
            ...purchases.map((r) => {...r, 'direction': 'In'}),
            ...sales
                .where((r) => r['kind'] != 'sale_return')
                .map((r) => {...r, 'direction': 'Out'}),
          ]..sort((a, b) => str(b, 'date').compareTo(str(a, 'date')));
          final rows = filter(moves);
          return [
            searchBox(),
            panel(
              'Stock ledger',
              table(
                ['Date', 'Fabric', 'Direction', 'Type', 'Length', 'Note'],
                [
                  for (final r in rows)
                    cells([
                      date(r),
                      r['name'],
                      r['direction'],
                      r['kind'],
                      metres(val(r, 'quantity')),
                      r['note'],
                    ]),
                ],
              ),
              subtitle: '${rows.length} movements',
            ),
          ];
        }
      case 6:
        {
          final s = realSales.where(inRange).toList();
          final b = realPurchases.where(inRange).toList();
          final w = sales
              .where((r) => r['kind'] == 'adjustment_out' && inRange(r))
              .toList();
          final rev = sum(s, 'total');
          final cost = sum(s, 'cost');
          final ex = sum(expenses.where(inRange).toList(), 'amount');
          final refund = sum(
            sales
                .where((r) => r['kind'] == 'purchase_return' && inRange(r))
                .toList(),
            'total',
          );
          return [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: LedgerSpace.lg,
              runSpacing: LedgerSpace.xs,
              children: [
                Wrap(
                  spacing: LedgerSpace.xs,
                  runSpacing: LedgerSpace.xs,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        final d = await showDateRangePicker(
                          context: context,
                          firstDate: DateTime(2000),
                          lastDate: DateTime.now(),
                          initialDateRange: range,
                        );
                        if (d != null && mounted) await setReportRange(d);
                      },
                      icon: const Icon(Icons.calendar_today),
                      label: Text(
                        range == null
                            ? 'All time'
                            : '${range!.start.toString().substring(0, 10)} – ${range!.end.toString().substring(0, 10)}',
                      ),
                    ),
                    OutlinedButton(
                      onPressed: () => setReportRange(
                        DateTimeRange(
                          start: DateUtils.dateOnly(DateTime.now()),
                          end: DateUtils.dateOnly(DateTime.now()),
                        ),
                      ),
                      child: const Text('Today'),
                    ),
                    if (range != null)
                      TextButton(
                        onPressed: () => setReportRange(null),
                        child: const Text('Clear'),
                      ),
                  ],
                ),
                Wrap(
                  spacing: LedgerSpace.xs,
                  runSpacing: LedgerSpace.xs,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => exportCsv(s),
                      icon: const Icon(Icons.table_view_outlined),
                      label: const Text('Export CSV'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => reportExport(s, false),
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('PDF report'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => reportExport(s, true),
                      icon: const Icon(Icons.grid_on_outlined),
                      label: const Text('Excel report'),
                    ),
                    FilledButton.icon(
                      onPressed: expenseForm,
                      icon: const Icon(Icons.add),
                      label: const Text('Expense'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: LedgerSpace.lg),
            metrics([
              ('Revenue', cash(rev)),
              ('Cost of goods sold', cash(cost)),
              ('Gross profit', cash(rev - cost)),
              (
                'Gross margin',
                rev == 0
                    ? '—'
                    : '${((rev - cost) * 100 / rev).toStringAsFixed(1)}%',
              ),
              ('Net purchases', cash(sum(b, 'total') + refund)),
              ('Stock write-offs', cash(sum(w, 'cost'))),
              ('Expenses', cash(ex)),
              ('Operating result', cash(rev - cost - ex - sum(w, 'cost'))),
              ('Inventory value', cash(sum(products, 'value'))),
            ]),
            const SizedBox(height: LedgerSpace.lg),
            panel(
              'Sales by fabric',
              table(
                ['Fabric', 'Length', 'Revenue', 'Cost', 'Gross profit'],
                [
                  for (final r in products)
                    if (s.any((x) => x['product'] == r['id']))
                      cells([
                        r['name'],
                        metres(
                          sum(
                            s.where((x) => x['product'] == r['id']).toList(),
                            'quantity',
                          ),
                        ),
                        cash(
                          sum(
                            s.where((x) => x['product'] == r['id']).toList(),
                            'total',
                          ),
                        ),
                        cash(
                          sum(
                            s.where((x) => x['product'] == r['id']).toList(),
                            'cost',
                          ),
                        ),
                        cash(
                          sum(
                                s
                                    .where((x) => x['product'] == r['id'])
                                    .toList(),
                                'total',
                              ) -
                              sum(
                                s
                                    .where((x) => x['product'] == r['id'])
                                    .toList(),
                                'cost',
                              ),
                        ),
                      ]),
                ],
              ),
            ),
            const SizedBox(height: LedgerSpace.lg),
            panel(
              'Remaining inventory valuation',
              table(
                ['Fabric', 'Available', 'Carrying value'],
                [
                  for (final p in products)
                    cells([
                      p['name'],
                      metres(val(p, 'stock')),
                      cash(val(p, 'value')),
                    ]),
                ],
              ),
            ),
            const SizedBox(height: LedgerSpace.lg),
            panel(
              'FIFO / roll cost detail',
              table(
                [
                  'Fabric',
                  'Roll / batch',
                  'Remaining',
                  'Carrying value',
                  'Cost basis',
                ],
                [
                  for (final b in purchases.where(
                    (b) => val(b, 'remaining') > 0,
                  ))
                    cells([
                      b['name'],
                      str(b, 'roll_code').isEmpty
                          ? '#${b['id']}'
                          : b['roll_code'],
                      metres(val(b, 'remaining')),
                      cash(
                        val(b, 'total') -
                            Store.consumedCost(
                              b,
                              val(b, 'quantity') - val(b, 'remaining'),
                            ),
                      ),
                      b['cost_mode'],
                    ]),
                ],
              ),
            ),
            const SizedBox(height: LedgerSpace.lg),
            panel(
              'Expenses',
              table(
                ['Date', 'Category', 'Amount', 'Note'],
                [
                  for (final r in expenses.where(inRange))
                    cells([
                      date(r),
                      r['category'],
                      cash(val(r, 'amount')),
                      r['note'],
                    ]),
                ],
              ),
            ),
          ];
        }
      default:
        return [
          SectionCard(
            title: 'Workspace',
            subtitle: widget.demo
                ? 'Isolated demo data'
                : 'Local, offline storage',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: LedgerSpace.md,
                  runSpacing: LedgerSpace.md,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    brandMark(size: 56),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            business,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: LedgerSpace.xxs),
                          Text(
                            widget.demo
                                ? 'Demo — isolated fictional data'
                                : 'Currency: PKR · Costing: FIFO · Base unit: millimeters',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: LedgerSpace.xxs),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  'Database: ${store.db.path}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                              const SizedBox(width: LedgerSpace.xxs),
                              IconButton(
                                tooltip: 'Copy database path',
                                visualDensity: VisualDensity.compact,
                                iconSize: 16,
                                onPressed: () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: store.db.path),
                                  );
                                  message('Database path copied');
                                },
                                icon: const Icon(Icons.copy_rounded),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: LedgerSpace.md),
                Wrap(
                  spacing: LedgerSpace.xs,
                  runSpacing: LedgerSpace.xs,
                  children: [
                    OutlinedButton.icon(
                      onPressed: settingsForm,
                      icon: const Icon(Icons.storefront_outlined),
                      label: const Text('Business profile'),
                    ),
                    OutlinedButton.icon(
                      onPressed: backupSettings,
                      icon: const Icon(Icons.settings_backup_restore),
                      label: const Text('Backup settings'),
                    ),
                    OutlinedButton.icon(
                      onPressed: changeWorkspace,
                      icon: const Icon(Icons.swap_horiz),
                      label: Text(
                        widget.demo
                            ? 'Return to real workspace'
                            : 'Open demo workspace',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: LedgerSpace.sm),
                Text(
                  platform.storageHelp,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: LedgerSpace.lg),
          SectionCard(
            title: 'Data & backup',
            subtitle: 'Keep a copy outside this device.',
            child: Wrap(
              spacing: LedgerSpace.xs,
              runSpacing: LedgerSpace.xs,
              children: [
                OutlinedButton.icon(
                  onPressed: jsonBackup,
                  icon: const Icon(Icons.file_download_outlined),
                  label: const Text('Export portable backup'),
                ),
                OutlinedButton.icon(
                  onPressed: restoreBackup,
                  icon: const Icon(Icons.file_upload_outlined),
                  label: const Text('Restore portable backup'),
                ),
                OutlinedButton.icon(
                  onPressed: backup,
                  icon: const Icon(Icons.storage_outlined),
                  label: const Text('Export SQLite backup'),
                ),
                OutlinedButton.icon(
                  onPressed: importStock,
                  icon: const Icon(Icons.table_chart_outlined),
                  label: const Text('Import CSV / Excel'),
                ),
              ],
            ),
          ),
          const SizedBox(height: LedgerSpace.lg),
          panel(
            'Activity log',
            table(
              ['Date', 'Action', 'Details'],
              [
                for (final r in activity)
                  cells([date(r), r['action'], r['detail']]),
              ],
            ),
            subtitle: 'Newest changes first',
          ),
        ];
    }
  }

  Future<void> fabricDetails(Map<String, Object?> r) async {
    final id = val(r, 'id');
    final history = realSales.where((x) => val(x, 'product') == id).toList();
    final timeline =
        [
            ...purchases,
            ...sales.where((x) => x['kind'] != 'sale_return'),
          ].where((x) => val(x, 'product') == id).toList()
          ..sort((a, b) => str(b, 'date').compareTo(str(a, 'date')));
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(str(r, 'name')),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (str(r, 'image').isNotEmpty)
                  Image.memory(
                    base64Decode(str(r, 'image')),
                    height: 130,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.image_not_supported),
                  ),
                Text(
                  [
                    str(r, 'category'),
                    str(r, 'color'),
                    str(r, 'pattern'),
                    str(r, 'material'),
                    if (val(r, 'width_mm') > 0)
                      '${val(r, 'width_mm') / 10} cm wide',
                  ].where((v) => v.isNotEmpty).join(' · '),
                ),
                const SizedBox(height: 8),
                Text(
                  'Available: ${metres(val(r, 'stock'))}',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                Text('Stock value: ${cash(val(r, 'value'))}'),
                Text('Lifetime revenue: ${cash(sum(history, 'total'))}'),
                Text(
                  'Lifetime gross profit: ${cash(sum(history, 'total') - sum(history, 'cost'))}',
                ),
                const Divider(),
                const Text('Remaining purchase batches'),
                for (final b in purchases.where(
                  (b) => val(b, 'product') == id && val(b, 'remaining') > 0,
                ))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${str(b, 'roll_code').isEmpty ? 'Batch #${b['id']}' : str(b, 'roll_code')} · ${metres(val(b, 'remaining'))}',
                    ),
                    subtitle: Text(
                      '${cash(val(b, 'total') - Store.consumedCost(b, val(b, 'quantity') - val(b, 'remaining')))} remaining cost · ${date(b)}',
                    ),
                  ),
                const Divider(),
                const Text('Transaction timeline'),
                for (final x in timeline.take(30))
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${str(x, 'kind')} · ${metres(val(x, 'quantity'))}',
                    ),
                    subtitle: Text(date(x)),
                    trailing: Text(cash(val(x, 'total'))),
                  ),
                const Divider(),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: val(r, 'archived') == 1
                          ? null
                          : () {
                              Navigator.pop(ctx);
                              transaction(true, productId: id);
                            },
                      child: const Text('Restock'),
                    ),
                    FilledButton(
                      onPressed: val(r, 'archived') == 1 || val(r, 'stock') == 0
                          ? null
                          : () {
                              Navigator.pop(ctx);
                              transaction(false, productId: id);
                            },
                      child: const Text('Sell fabric'),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        productForm(record: r);
                      },
                      child: const Text('Edit fabric'),
                    ),
                  ],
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

  bool inRange(Map<String, Object?> r) {
    if (range == null) return true;
    final d = DateTime.parse(str(r, 'date'));
    return !d.isBefore(range!.start) &&
        d.isBefore(range!.end.add(const Duration(days: 1)));
  }

  Future<void> saveFile(String name, List<int> bytes) async {
    try {
      if (await platform.saveExport(name, bytes)) message('Export requested');
    } catch (e) {
      message(e.toString(), error: true);
    }
  }

  Future<void> backup() async {
    try {
      await saveFile(
        platform.backupFilename,
        await platform.backupBytes(store),
      );
    } catch (e) {
      message(e.toString(), error: true);
    }
  }

  Future<void> exportCsv(List<Map<String, Object?>> rows) async {
    String q(Object? v) {
      var s = v?.toString() ?? '';
      if (RegExp(r'^[=+\-@\t\r]').hasMatch(s)) s = "'$s";
      return '"${s.replaceAll('"', '""')}"';
    }

    final lines = [
      'Fabric,Length (m),Rate (PKR/m),Revenue (PKR),Cost (PKR),Gross profit (PKR),Date',
      for (final r in rows)
        [
          r['name'],
          val(r, 'quantity') / 1000,
          val(r, 'rate') / 100,
          val(r, 'total') / 100,
          val(r, 'cost') / 100,
          (val(r, 'total') - val(r, 'cost')) / 100,
          r['date'],
        ].map(q).join(','),
    ];
    await saveFile('sales.csv', utf8.encode(lines.join('\r\n')));
  }

  Future<void> dialog(
    String title,
    List<Widget> Function(StateSetter, ValueChanged<String>) fields,
    Future<void> Function() save,
  ) async {
    bool busy = false;
    String? err;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...fields(
                    (update) {
                      if (ctx.mounted) set(update);
                    },
                    (message) {
                      if (ctx.mounted) set(() => err = message);
                    },
                  ),
                  if (err != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          err!,
                          style: TextStyle(
                            color: Theme.of(ctx).colorScheme.error,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      set(() => busy = true);
                      try {
                        await save();
                        if (ctx.mounted) Navigator.pop(ctx);
                        await reload();
                        message('Saved successfully', success: true);
                      } catch (e) {
                        if (ctx.mounted) {
                          set(() {
                            busy = false;
                            err = e.toString();
                          });
                        }
                      }
                    },
              child: busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Widget field(
    TextEditingController c,
    String label, {
    bool number = false,
    void Function(String)? change,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: LedgerSpace.sm),
    child: TextField(
      controller: c,
      onChanged: change,
      textInputAction: TextInputAction.next,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(labelText: label),
    ),
  );

  Widget drop<T>(
    String label,
    T value,
    List<DropdownMenuItem<T>> items,
    ValueChanged<T?> change,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: LedgerSpace.sm),
    child: DropdownButtonFormField<T>(
      key: ValueKey('$label-$value'),
      initialValue: value,
      isExpanded: true,
      items: items,
      onChanged: change,
      decoration: InputDecoration(labelText: label),
    ),
  );
  Future<void> productForm({
    Map<String, Object?>? record,
    bool requiredForTransaction = false,
  }) async {
    final n = TextEditingController(text: record?['name']?.toString()),
        sku = TextEditingController(text: record?['sku']?.toString()),
        cat = TextEditingController(text: record?['category']?.toString()),
        threshold = TextEditingController(
          text: ((record?['threshold'] as int? ?? 0) / 1000).toString(),
        ),
        color = TextEditingController(text: record?['color']?.toString()),
        pattern = TextEditingController(text: record?['pattern']?.toString()),
        material = TextEditingController(text: record?['material']?.toString()),
        width = TextEditingController(
          text: ((record?['width_mm'] as int? ?? 0) / 10).toString(),
        );
    String image = record?['image'] as String? ?? '';
    try {
      await dialog(
        requiredForTransaction
            ? 'Add a fabric first'
            : record == null
            ? 'Add fabric'
            : 'Edit fabric',
        (set, reportError) => [
          if (image.isNotEmpty)
            Image.memory(
              base64Decode(image),
              height: 100,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Icon(Icons.image_not_supported),
            ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () async {
                  try {
                    final v = await pickImage();
                    if (v != null) set(() => image = v);
                  } catch (e) {
                    reportError('$e');
                  }
                },
                icon: const Icon(Icons.image),
                label: const Text('Choose image'),
              ),
              if (image.isNotEmpty)
                TextButton(
                  onPressed: () => set(() => image = ''),
                  child: const Text('Remove image'),
                ),
            ],
          ),
          field(n, 'Fabric name (unique per variant)'),
          field(sku, 'SKU (optional)'),
          field(cat, 'Category (optional)'),
          field(color, 'Color'),
          field(pattern, 'Pattern'),
          field(material, 'Material'),
          field(width, 'Width (cm)', number: true),
          field(threshold, 'Low stock threshold (m)', number: true),
        ],
        () async {
          if (n.text.trim().isEmpty) {
            throw FormatException('Fabric name is required');
          }
          final t = double.tryParse(threshold.text),
              w = double.tryParse(width.text);
          if (t == null ||
              !t.isFinite ||
              t < 0 ||
              w == null ||
              !w.isFinite ||
              w < 0) {
            throw FormatException('Invalid threshold or width');
          }
          await store.product({
            'name': n.text.trim(),
            'sku': sku.text.trim(),
            'category': cat.text.trim(),
            'threshold': t == 0 ? 0 : lengthOf(threshold.text, 'm'),
            'color': color.text.trim(),
            'pattern': pattern.text.trim(),
            'material': material.text.trim(),
            'width_mm': w == 0 ? 0 : lengthOf(width.text, 'cm'),
            'image': image,
          }, record?['id'] as int?);
        },
      );
    } finally {
      for (final c in [
        n,
        sku,
        cat,
        threshold,
        color,
        pattern,
        material,
        width,
      ]) {
        c.dispose();
      }
    }
  }

  Future<void> contactForm([Map<String, Object?>? r]) async {
    final n = TextEditingController(text: r?['name']?.toString()),
        phone = TextEditingController(text: r?['phone']?.toString());
    String kind = r?['kind'] as String? ?? 'Customer';
    try {
      await dialog(
        'Contact',
        (set, _) => [
          field(n, 'Name'),
          drop('Type', kind, [
            for (final k in ['Customer', 'Supplier', 'Both'])
              DropdownMenuItem(value: k, child: Text(k)),
          ], (v) => set(() => kind = v!)),
          field(phone, 'Phone (optional)'),
        ],
        () async {
          if (n.text.trim().isEmpty) throw FormatException('Name is required');
          await store.contact({
            'name': n.text.trim(),
            'phone': phone.text.trim(),
            'kind': kind,
          }, r?['id'] as int?);
        },
      );
    } finally {
      n.dispose();
      phone.dispose();
    }
  }

  Future<void> settingsForm() async {
    final n = TextEditingController(text: business),
        address = TextEditingController(
          text: await store.setting('business_address', ''),
        ),
        phone = TextEditingController(
          text: await store.setting('business_phone', ''),
        ),
        prefix = TextEditingController(
          text: await store.setting('invoice_prefix', 'FL'),
        );
    String image = logo,
        unit = await store.setting('default_unit', 'm'),
        currency = await store.setting('currency_label', 'Rs.');
    try {
      if (!mounted) return;
      await dialog(
        'Business profile & preferences',
        (set, reportError) => [
          if (image.isNotEmpty)
            Image.memory(
              base64Decode(image),
              height: 80,
              errorBuilder: (_, _, _) => const Icon(Icons.business),
            ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: () async {
                  try {
                    final v = await pickImage();
                    if (v != null) set(() => image = v);
                  } catch (e) {
                    reportError('$e');
                  }
                },
                child: const Text('Choose logo'),
              ),
              if (image.isNotEmpty)
                TextButton(
                  onPressed: () => set(() => image = ''),
                  child: const Text('Remove logo'),
                ),
            ],
          ),
          field(n, 'Business name'),
          field(address, 'Address'),
          field(phone, 'Contact number'),
          field(prefix, 'Invoice prefix (future invoices)'),
          drop('Default quantity unit', unit, [
            const DropdownMenuItem(value: 'm', child: Text('Meters')),
            const DropdownMenuItem(value: 'cm', child: Text('Centimeters')),
          ], (v) => set(() => unit = v!)),
          drop('Currency display', currency, [
            const DropdownMenuItem(value: 'Rs.', child: Text('Rs. (PKR)')),
            const DropdownMenuItem(value: 'PKR', child: Text('PKR')),
          ], (v) => set(() => currency = v!)),
        ],
        () async {
          if (n.text.trim().isEmpty ||
              !RegExp(r'^[A-Za-z0-9-]{1,12}$').hasMatch(prefix.text.trim())) {
            throw FormatException(
              'Business name and valid invoice prefix required',
            );
          }
          await store.setProfile({
            'business': n.text.trim(),
            'business_address': address.text.trim(),
            'business_phone': phone.text.trim(),
            'invoice_prefix': prefix.text.trim(),
            'business_logo': image,
            'default_unit': unit,
            'currency_label': currency,
          });
        },
      );
    } finally {
      for (final c in [n, address, phone, prefix]) {
        c.dispose();
      }
    }
  }

  Future<void> transaction(
    bool incoming, {
    bool adjust = false,
    int? productId,
  }) async {
    var active = products.where((r) => val(r, 'archived') == 0).toList();
    if (active.isEmpty) {
      await productForm(requiredForTransaction: true);
      if (!mounted) return;
      active = products.where((r) => val(r, 'archived') == 0).toList();
      if (active.isEmpty) return;
    }
    if (!adjust) {
      await invoiceEditor(incoming, productId: productId);
      return;
    }
    int id = active.any((r) => val(r, 'id') == productId)
            ? productId!
            : val(active.first, 'id'),
        contact = 0;
    int? batchId;
    String unit = await store.setting('default_unit', 'm'), rateUnit = 'm';
    if (!mounted) return;
    final previous = (incoming ? realPurchases : realSales)
        .where((r) => val(r, 'product') == id)
        .firstOrNull;
    final qty = TextEditingController(),
        rate = TextEditingController(
          text: !adjust && previous != null
              ? (val(previous, 'rate') / 100).toStringAsFixed(2)
              : '',
        ),
        note = TextEditingController(),
        roll = TextEditingController();
    try {
      await dialog(
        adjust
            ? (incoming ? 'Stock adjustment in' : 'Stock adjustment out')
            : (incoming ? 'New purchase' : 'New sale'),
        (set, _) {
          String total = '—';
          try {
            total = cash(
              moneyFor(lengthOf(qty.text, unit), rateOf(rate.text, rateUnit)),
            );
          } catch (_) {}
          final selected = active.firstWhere((r) => val(r, 'id') == id);
          int? requested;
          try {
            requested = lengthOf(qty.text, unit);
          } catch (_) {}
          final rollRows = purchases
              .where((b) => val(b, 'product') == id && val(b, 'remaining') > 0)
              .toList();
          final available = batchId == null
              ? val(selected, 'stock')
              : sum(
                  rollRows.where((b) => val(b, 'id') == batchId).toList(),
                  'remaining',
                );
          final insufficient =
              !incoming && requested != null && requested > available;
          int? estimatedCost;
          if (!incoming && requested != null && !insufficient) {
            int remaining = requested;
            var cost = 0;
            for (final b in purchases.reversed.where(
              (b) =>
                  val(b, 'product') == id &&
                  val(b, 'remaining') > 0 &&
                  (batchId == null || val(b, 'id') == batchId),
            )) {
              final available = val(b, 'remaining');
              final take = remaining < available ? remaining : available;
              final used = val(b, 'quantity') - available;
              cost +=
                  Store.consumedCost(b, used + take) -
                  Store.consumedCost(b, used);
              remaining -= take;
              if (remaining == 0) break;
            }
            if (remaining == 0) estimatedCost = cost;
          }
          return [
            drop(
              'Fabric',
              id,
              [
                for (final r in active)
                  DropdownMenuItem(
                    value: val(r, 'id'),
                    child: Text(str(r, 'name')),
                  ),
              ],
              (v) => set(() {
                id = v!;
                batchId = null;
                rateUnit = 'm';
                final last = (incoming ? realPurchases : realSales)
                    .where((r) => val(r, 'product') == id)
                    .firstOrNull;
                rate.text = !adjust && last != null
                    ? (val(last, 'rate') / 100).toStringAsFixed(2)
                    : '';
              }),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text('Available: ${metres(available)}'),
            ),
            if (!incoming)
              drop('Stock source', batchId ?? 0, [
                const DropdownMenuItem(value: 0, child: Text('Automatic FIFO')),
                for (final b in rollRows)
                  DropdownMenuItem(
                    value: val(b, 'id'),
                    child: Text(
                      '${str(b, 'roll_code').isEmpty ? 'Batch #${b['id']}' : str(b, 'roll_code')} · ${metres(val(b, 'remaining'))}',
                    ),
                  ),
              ], (v) => set(() => batchId = v == 0 ? null : v)),
            if (incoming) field(roll, 'Roll identifier (optional)'),
            if (insufficient)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'Insufficient stock for this quantity',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (!incoming && requested != null && !insufficient)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'Stock after transaction: ${metres(available - requested)}',
                ),
              ),
            field(qty, 'Quantity', number: true, change: (_) => set(() {})),
            drop('Quantity unit', unit, [
              for (final u in ['m', 'cm'])
                DropdownMenuItem(value: u, child: Text(u)),
            ], (v) => set(() => unit = v!)),
            if (!adjust || incoming) ...[
              field(
                rate,
                'Rate (PKR) · previous rate if available',
                number: true,
                change: (_) => set(() {}),
              ),
              drop('Rate per', rateUnit, [
                for (final u in ['m', 'cm'])
                  DropdownMenuItem(value: u, child: Text(u)),
              ], (v) => set(() => rateUnit = v!)),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Total: $total',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (estimatedCost != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text('Estimated FIFO cost: ${cash(estimatedCost)}'),
              ),
            if (estimatedCost != null && !adjust && total != '—')
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'Estimated gross profit: ${cash(moneyFor(requested!, rateOf(rate.text, rateUnit)) - estimatedCost)}',
                ),
              ),
            if (!adjust)
              drop('Contact', contact, [
                const DropdownMenuItem(value: 0, child: Text('None / walk-in')),
                for (final r in contacts.where(
                  (r) =>
                      r['kind'] == 'Both' ||
                      r['kind'] == (incoming ? 'Supplier' : 'Customer'),
                ))
                  DropdownMenuItem(
                    value: val(r, 'id'),
                    child: Text(str(r, 'name')),
                  ),
              ], (v) => set(() => contact = v!)),
            field(note, adjust ? 'Reason (required)' : 'Note (optional)'),
          ];
        },
        () async {
          final q = lengthOf(qty.text, unit),
              r = adjust && !incoming ? 0 : rateOf(rate.text, rateUnit);
          if (adjust && note.text.trim().isEmpty) {
            throw FormatException('Adjustment reason required');
          }
          if (incoming) {
            await store.purchase(
              id,
              q,
              r,
              contact: contact == 0 ? null : contact,
              note: note.text,
              kind: adjust ? 'adjustment_in' : 'purchase',
              roll: roll.text.trim(),
            );
          } else {
            await store.sale(
              id,
              q,
              r,
              contact: contact == 0 ? null : contact,
              note: note.text,
              kind: adjust ? 'adjustment_out' : 'sale',
              batchId: batchId,
            );
          }
        },
      );
    } finally {
      for (final c in [qty, rate, note, roll]) {
        c.dispose();
      }
    }
  }

  Future<void> invoiceEditor(
    bool incoming, {
    int? productId,
    Map<String, Object?>? draft,
  }) async {
    final unit = await store.setting('default_unit', 'm');
    if (!mounted) return;
    final ok = await openInvoiceEditor(
      context,
      store,
      incoming,
      products,
      contacts,
      purchases,
      sales,
      productId: productId,
      draft: draft,
      defaultUnit: unit,
    );
    if (ok == true && mounted) {
      await reload();
      message('Transaction saved', success: true);
    }
  }

  Future<void> invoiceHistory(bool incoming) => showInvoices(
    context,
    store,
    incoming,
    business,
    (r) => invoiceEditor(incoming, draft: r),
    reload,
  );
  Future<void> returnLine(Map<String, Object?> r, bool incoming) async {
    if (await returnDialog(context, store, r, incoming)) {
      await reload();
      message('Return recorded', success: true);
    }
  }

  Future<void> quickActions() async {
    final a = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: Duration(milliseconds: 280),
              reverseDuration: Duration(milliseconds: 220),
            ),
      builder: (ctx) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          primary: false,
          children: [
            for (final item in [
              ('sale', 'New sale', Icons.receipt_long),
              ('purchase', 'New purchase', Icons.shopping_bag),
              ('product', 'Add fabric', Icons.inventory_2),
              ('expense', 'Record expense', Icons.payments),
              ('search', 'Global search', Icons.search),
            ])
              ListTile(
                leading: Icon(item.$3),
                title: Text(item.$2),
                onTap: () => Navigator.pop(ctx, item.$1),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (a) {
      case 'sale':
        await transaction(false);
        break;
      case 'purchase':
        await transaction(true);
        break;
      case 'product':
        await productForm();
        break;
      case 'expense':
        await expenseForm();
        break;
      case 'search':
        await globalSearch();
        break;
    }
  }

  Future<void> globalSearch() async {
    if (loading) return;
    String q = '';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final all = <({int page, String type, Map<String, Object?> row})>[
            for (final r in products) (page: 1, type: 'Fabric', row: r),
            for (final r in realPurchases) (page: 2, type: 'Purchase', row: r),
            for (final r in realSales) (page: 3, type: 'Sale', row: r),
            for (final r in contacts) (page: 4, type: 'Contact', row: r),
          ];
          final matches = all
              .where(
                (x) => x.row.entries
                    .where((e) => e.key != 'image')
                    .map((e) => e.value)
                    .join(' ')
                    .toLowerCase()
                    .contains(q.toLowerCase()),
              )
              .take(40)
              .toList();
          return AlertDialog(
            title: const Text('Search workspace'),
            content: SizedBox(
              width: 520,
              height: math.max(
                220.0,
                math.min(440.0, MediaQuery.sizeOf(context).height - 260),
              ),
              child: Column(
                children: [
                  TextField(
                    autofocus: true,
                    onChanged: (v) => set(() => q = v),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Fabric, contact or transaction',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final x in matches)
                          ListTile(
                            title: Text(str(x.row, 'name')),
                            subtitle: Text(
                              '${x.type}${x.page == 2 || x.page == 3 ? ' · ${date(x.row)} · ${cash(val(x.row, 'total'))}' : ''}',
                            ),
                            onTap: () {
                              Navigator.pop(ctx);
                              goSearch(x.page, str(x.row, 'name'));
                              if (x.page == 1) fabricDetails(x.row);
                              if (x.page == 4) {
                                showContactLedger(
                                  context,
                                  store,
                                  x.row,
                                  purchases,
                                  sales,
                                  invoices,
                                );
                              }
                              if (x.page == 2 || x.page == 3) {
                                recordDetails(x.row, x.page == 2);
                              }
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> bulkProducts() async {
    final selected = <int>{}, category = TextEditingController();
    try {
      await dialog(
        'Bulk edit fabrics',
        (set, _) => [
          const Text(
            'Select fabrics. Category updates all selected; archiving is only allowed for zero-stock items.',
          ),
          for (final p in visibleProducts.take(200))
            CheckboxListTile(
              value: selected.contains(val(p, 'id')),
              title: Text(str(p, 'name')),
              onChanged: (v) => set(() {
                if (v == true) {
                  selected.add(val(p, 'id'));
                } else {
                  selected.remove(val(p, 'id'));
                }
              }),
            ),
          field(category, 'New category (or enter ARCHIVE)'),
        ],
        () async {
          if (selected.isEmpty || category.text.trim().isEmpty) {
            throw StateError('Select fabrics and enter a category or ARCHIVE');
          }
          await store.bulkProducts(selected, category.text.trim());
        },
      );
    } finally {
      category.dispose();
    }
  }

  Future<void> expenseForm() async {
    final cat = TextEditingController(),
        amount = TextEditingController(),
        note = TextEditingController();
    try {
      await dialog(
        'Record expense',
        (_, _) => [
          field(cat, 'Category (e.g. transport)'),
          field(amount, 'Amount (PKR)', number: true),
          field(note, 'Notes'),
        ],
        () async {
          await store.expense(cat.text, amountOf(amount.text), note.text);
        },
      );
    } finally {
      cat.dispose();
      amount.dispose();
      note.dispose();
    }
  }

  Future<void> reportExport(List<Map<String, Object?>> rows, bool excel) async {
    try {
      String decimal(int n) => (n / 100).toStringAsFixed(2);
      final expenseRows = expenses.where(inRange).toList(),
          buy = realPurchases.where(inRange).toList(),
          out = sales
              .where((r) => r['kind'] == 'adjustment_out' && inRange(r))
              .toList(),
          returns = sales
              .where((r) => r['kind'] == 'purchase_return' && inRange(r))
              .toList();
      final revenue = sum(rows, 'total'),
          cogs = sum(rows, 'cost'),
          ex = sum(expenseRows, 'amount'),
          writeoff = sum(out, 'cost');
      final sections = [
        ReportSection(
          'Summary',
          ['Metric', 'PKR'],
          [
            ['Net sales', decimal(revenue)],
            ['Cost of goods sold', decimal(cogs)],
            ['Gross profit', decimal(revenue - cogs)],
            [
              'Net purchases',
              decimal(sum(buy, 'total') + sum(returns, 'total')),
            ],
            ['Operating expenses', decimal(ex)],
            ['Stock write-offs', decimal(writeoff)],
            ['Operating result', decimal(revenue - cogs - ex - writeoff)],
            ['Current inventory value', decimal(sum(products, 'value'))],
          ],
          numeric: {1},
        ),
        ReportSection(
          'Sales',
          [
            'Date',
            'Fabric',
            'Type',
            'Length (m)',
            'Revenue PKR',
            'Cost PKR',
            'Gross profit PKR',
          ],
          [
            for (final r in rows)
              [
                date(r),
                str(r, 'name'),
                str(r, 'kind'),
                (val(r, 'quantity') / 1000).toString(),
                decimal(val(r, 'total')),
                decimal(val(r, 'cost')),
                decimal(val(r, 'total') - val(r, 'cost')),
              ],
          ],
          numeric: {3, 4, 5, 6},
        ),
        ReportSection(
          'Purchases',
          ['Date', 'Fabric', 'Type', 'Length (m)', 'Amount PKR'],
          [
            for (final r in [...buy, ...returns])
              [
                date(r),
                str(r, 'name'),
                str(r, 'kind'),
                ((r['kind'] == 'purchase_return'
                            ? -val(r, 'quantity')
                            : val(r, 'quantity')) /
                        1000)
                    .toString(),
                decimal(val(r, 'total')),
              ],
          ],
          numeric: {3, 4},
        ),
        ReportSection(
          'Inventory',
          ['Fabric', 'Roll or batch', 'Remaining (m)', 'Carrying value PKR'],
          [
            for (final b in purchases.where((r) => val(r, 'remaining') > 0))
              [
                str(b, 'name'),
                str(b, 'roll_code').isEmpty
                    ? '#${b['id']}'
                    : str(b, 'roll_code'),
                (val(b, 'remaining') / 1000).toString(),
                decimal(
                  val(b, 'total') -
                      Store.consumedCost(
                        b,
                        val(b, 'quantity') - val(b, 'remaining'),
                      ),
                ),
              ],
          ],
          numeric: {2, 3},
        ),
        ReportSection(
          'Expenses',
          ['Date', 'Category', 'Amount PKR', 'Note'],
          [
            for (final r in expenseRows)
              [
                date(r),
                str(r, 'category'),
                decimal(val(r, 'amount')),
                str(r, 'note'),
              ],
          ],
          numeric: {2},
        ),
      ];
      await exportReportBundle(
        sections,
        excel: excel,
        business: business,
        note: range == null
            ? 'All time; inventory is current, not historical.'
            : '${range!.start.toString().substring(0, 10)} to ${range!.end.toString().substring(0, 10)}; inventory is current.',
        logo: logo,
        address: await store.setting('business_address', ''),
        phone: await store.setting('business_phone', ''),
      );
    } catch (e) {
      message('$e', error: true);
    }
  }

  Future<void> jsonBackup() async {
    try {
      await saveFile('fabric-backup.json', utf8.encode(await store.snapshot()));
    } catch (e) {
      message('$e', error: true);
    }
  }

  Future<void> restoreBackup() async {
    try {
      final bytes = await pickBytes(['json']);
      if (bytes == null) return;
      if (bytes.length > 100 * 1024 * 1024) {
        throw StateError('Backup is too large');
      }
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Replace this workspace?'),
          content: const Text(
            'This replaces all current records. Export a backup first. Invalid backups are rejected without changing existing data.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Restore'),
            ),
          ],
        ),
      );
      if (ok == true) {
        await store.restore(utf8.decode(bytes));
        await reload();
        message('Backup restored', success: true);
      }
    } catch (e) {
      message('$e', error: true);
    }
  }

  Future<void> importStock() async {
    try {
      final n = await importOpeningStock(context, store);
      if (n != null) {
        await reload();
        message('$n products imported', success: true);
      }
    } catch (e) {
      message('$e', error: true);
    }
  }

  Future<void> backupSettings() async {
    final enabled = await store.setting('auto_backup', 'yes');
    if (!mounted) return;
    bool auto = enabled == 'yes';
    final retention = TextEditingController(
      text: await store.setting('backup_retention', '7'),
    );
    try {
      if (!mounted) return;
      await dialog(
        'Automatic backups',
        (set, _) => [
          SwitchListTile(
            value: auto,
            onChanged: (v) => set(() => auto = v),
            title: const Text('Daily local backup (native devices)'),
            subtitle: const Text(
              'Runs while the app is open. Browser requires manual export.',
            ),
          ),
          field(retention, 'Keep last N daily backups', number: true),
        ],
        () async {
          final n = int.tryParse(retention.text);
          if (n == null || n < 1 || n > 30) {
            throw StateError('Retention must be 1–30');
          }
          await store.setSetting('auto_backup', auto ? 'yes' : 'no');
          await store.setSetting('backup_retention', '$n');
          if (auto && !widget.demo) await autoBackup();
        },
      );
    } finally {
      retention.dispose();
    }
  }

  Future<void> changeWorkspace() async {
    try {
      await widget.onDemo();
    } catch (e) {
      message('Could not open demo workspace: $e', error: true);
    }
  }

  Widget onboardingCard() => SectionCard(
    title: 'Get started',
    subtitle: 'Three steps to start tracking your fabrics.',
    action: TextButton(
      onPressed: () async {
        await store.setSetting('onboarding_dismissed', 'yes');
        if (mounted) setState(() => onboardingDismissed = true);
      },
      child: const Text('Dismiss'),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            business != 'Fabric Ledger'
                ? Icons.check_circle
                : Icons.business_outlined,
          ),
          title: const Text('Set up your business'),
          subtitle: const Text('Name, contact details and invoice prefix.'),
          trailing: TextButton(
            onPressed: settingsForm,
            child: Text(business != 'Fabric Ledger' ? 'Edit' : 'Profile'),
          ),
        ),
        const Divider(),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            products.isNotEmpty
                ? Icons.check_circle
                : Icons.inventory_2_outlined,
          ),
          title: const Text('Add your first fabric'),
          subtitle: const Text('Create a catalog record for each fabric.'),
          trailing: TextButton(
            onPressed: productForm,
            child: Text(products.isNotEmpty ? 'Add another' : 'Add'),
          ),
        ),
        const Divider(),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            realPurchases.isNotEmpty
                ? Icons.check_circle
                : Icons.shopping_bag_outlined,
          ),
          title: const Text('Record opening stock'),
          subtitle: const Text(
            'Enter the quantity and cost of your first roll.',
          ),
          trailing: TextButton(
            onPressed: () => transaction(true),
            child: Text(realPurchases.isNotEmpty ? 'Add stock' : 'Purchase'),
          ),
        ),
      ],
    ),
  );

  DateTimeRange? parseRange(String a, String b) {
    final start = DateTime.tryParse(a), end = DateTime.tryParse(b);
    if (start == null ||
        end == null ||
        start.isAfter(end) ||
        end.isAfter(DateTime.now())) {
      return null;
    }
    return DateTimeRange(start: start, end: end);
  }

  Future<void> setReportRange(DateTimeRange? value) async {
    setState(() => range = value);
    await store.setSetting(
      'report_start',
      value?.start.toIso8601String() ?? '',
    );
    await store.setSetting('report_end', value?.end.toIso8601String() ?? '');
  }

  void saveDashboardRange((int, DateTimeRange?) value) {
    dashboardDays = value.$1;
    dashboardRange = value.$2;
    unawaited(store.setSetting('dashboard_days', '${value.$1}'));
    unawaited(
      store.setSetting(
        'dashboard_start',
        value.$2?.start.toIso8601String() ?? '',
      ),
    );
    unawaited(
      store.setSetting('dashboard_end', value.$2?.end.toIso8601String() ?? ''),
    );
  }

  Future<void> recordDetails(Map<String, Object?> r, bool incoming) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${incoming ? 'Purchase' : 'Sale'} #${r['id']}'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(str(r, 'name'), style: Theme.of(ctx).textTheme.titleLarge),
                Text(date(r)),
                const SizedBox(height: 12),
                Text('Type: ${str(r, 'kind')}'),
                Text('Quantity: ${metres(val(r, 'quantity'))}'),
                Text('Rate: ${cash(val(r, 'rate'))} / m'),
                Text('Amount: ${cash(val(r, 'total'))}'),
                if (incoming)
                  Text('Remaining: ${metres(val(r, 'remaining'))}')
                else
                  Text(
                    'Gross profit: ${cash(val(r, 'total') - val(r, 'cost'))}',
                  ),
                Text('Contact: ${r['contact_name'] ?? 'None'}'),
                if (r['invoice_id'] != null)
                  Text('Invoice #${r['invoice_id']}'),
                if (str(r, 'note').isNotEmpty) Text('Note: ${str(r, 'note')}'),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          if ((incoming && val(r, 'remaining') > 0) ||
              (!incoming && r['kind'] == 'sale'))
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                returnLine(r, incoming);
              },
              child: const Text('Return fabric'),
            ),
        ],
      ),
    );
  }
}
