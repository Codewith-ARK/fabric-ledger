import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Shared spacing scale. Keep new layouts on these steps so pages line up.
abstract final class LedgerSpace {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;
}

/// One radius scale for controls, cards and overlays.
abstract final class LedgerRadius {
  static const control = 10.0;
  static const card = 14.0;
  static const overlay = 18.0;
}

ThemeData ledgerTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff365c49),
        brightness: brightness,
      ).copyWith(
        surface: dark ? const Color(0xff171b19) : const Color(0xffffffff),
        surfaceContainerLowest: dark
            ? const Color(0xff111413)
            : const Color(0xfffafbf8),
        surfaceContainerLow: dark
            ? const Color(0xff1c211e)
            : const Color(0xfff4f6f2),
        surfaceContainer: dark
            ? const Color(0xff222723)
            : const Color(0xffeef1ec),
        surfaceContainerHigh: dark
            ? const Color(0xff292f2b)
            : const Color(0xffe8ebe5),
        surfaceContainerHighest: dark
            ? const Color(0xff313833)
            : const Color(0xffe1e5df),
        outlineVariant: dark
            ? const Color(0xff3a413c)
            : const Color(0xffd8ddd6),
      );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
  );

  final text = base.textTheme.copyWith(
    headlineMedium: base.textTheme.headlineMedium?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
      height: 1.2,
    ),
    headlineSmall: base.textTheme.headlineSmall?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.2,
      height: 1.2,
    ),
    titleLarge: base.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.1,
    ),
    titleMedium: base.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w600,
    ),
    titleSmall: base.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w600,
    ),
    labelLarge: base.textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
    ),
    labelMedium: base.textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
    ),
    bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.45),
    bodySmall: base.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
      height: 1.4,
    ),
  );

  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(LedgerRadius.control),
  );
  final buttonText = text.labelLarge?.copyWith(fontWeight: FontWeight.w600);

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    textTheme: text,
    scaffoldBackgroundColor: dark
        ? const Color(0xff101312)
        : const Color(0xfff5f7f3),
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.standard,
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LedgerRadius.card),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    appBarTheme: AppBarThemeData(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      toolbarHeight: 64,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: scheme.secondaryContainer,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LedgerRadius.control),
      ),
      selectedIconTheme: IconThemeData(color: scheme.onSecondaryContainer),
      unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
      selectedLabelTextStyle: text.labelMedium?.copyWith(
        color: scheme.onSurface,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelTextStyle: text.labelMedium?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
      minWidth: 82,
      groupAlignment: -1,
    ),
    navigationDrawerTheme: NavigationDrawerThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.secondaryContainer,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LedgerRadius.control),
      ),
      tileHeight: 52,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return text.labelLarge?.copyWith(
          color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        );
      }),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: scheme.surfaceContainerLowest,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      helperStyle: text.bodySmall,
      labelStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      floatingLabelStyle: text.bodySmall?.copyWith(color: scheme.primary),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(LedgerRadius.control),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(LedgerRadius.control),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(LedgerRadius.control),
        borderSide: BorderSide(color: scheme.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(LedgerRadius.control),
        borderSide: BorderSide(color: scheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(LedgerRadius.control),
        borderSide: BorderSide(color: scheme.error, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: shape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: shape,
        side: BorderSide(color: scheme.outlineVariant),
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: shape,
        textStyle: buttonText,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(44, 44),
        foregroundColor: scheme.onSurfaceVariant,
        hoverColor: scheme.surfaceContainerHigh,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: scheme.surface,
      selectedColor: scheme.secondaryContainer,
      disabledColor: scheme.surfaceContainerHigh,
      side: BorderSide(color: scheme.outlineVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      labelStyle: text.labelMedium?.copyWith(color: scheme.onSurface),
      secondaryLabelStyle: text.labelMedium?.copyWith(
        color: scheme.onSecondaryContainer,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      showCheckmark: false,
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: scheme.onSurfaceVariant,
      textColor: scheme.onSurface,
      titleTextStyle: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
      subtitleTextStyle: text.bodySmall,
      minVerticalPadding: 8,
      horizontalTitleGap: 12,
    ),
    dataTableTheme: DataTableThemeData(
      headingRowColor: WidgetStatePropertyAll(scheme.surfaceContainerLow),
      headingRowHeight: 44,
      headingTextStyle: text.labelMedium?.copyWith(
        color: scheme.onSurfaceVariant,
        fontWeight: FontWeight.w600,
      ),
      dataTextStyle: text.bodyMedium,
      dataRowMinHeight: 52,
      dataRowMaxHeight: 76,
      horizontalMargin: 16,
      columnSpacing: 24,
      dividerThickness: 1,
      dataRowColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.hovered)) {
          return scheme.surfaceContainerLow;
        }
        return null;
      }),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LedgerRadius.overlay),
      ),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyMedium,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(LedgerRadius.overlay),
        ),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      textStyle: text.bodyMedium,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      insetPadding: const EdgeInsets.all(LedgerSpace.md),
      showCloseIcon: true,
      closeIconColor: scheme.onInverseSurface,
      contentTextStyle: text.bodyMedium?.copyWith(
        color: scheme.onInverseSurface,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LedgerRadius.control),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 450),
      decoration: BoxDecoration(
        color: dark ? scheme.surfaceContainerHighest : const Color(0xff2b302d),
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: text.bodySmall?.copyWith(
        color: dark ? scheme.onSurface : Colors.white,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(8),
      crossAxisMargin: 2,
      thumbColor: WidgetStatePropertyAll(
        scheme.onSurfaceVariant.withValues(alpha: 0.35),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.surfaceContainerHighest,
      circularTrackColor: scheme.surfaceContainerHighest,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      elevation: 1,
      focusElevation: 1,
      hoverElevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LedgerRadius.control),
      ),
    ),
  );
}

class LedgerTable extends StatefulWidget {
  final List<String> headers;
  final List<List<Widget>> rows;
  const LedgerTable(this.headers, this.rows, {super.key});

  @override
  State<LedgerTable> createState() => _LedgerTableState();
}

class _LedgerTableState extends State<LedgerTable> {
  static const pageSize = 10;

  int current = 0;
  final ScrollController horizontal = ScrollController();

  int get pageCount => math.max(1, (widget.rows.length / pageSize).ceil());

  @override
  void dispose() {
    horizontal.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant LedgerTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (current * pageSize >= widget.rows.length) current = 0;
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    if (rows.isEmpty) return const _EmptyRecords();

    final start = current * pageSize;
    final end = math.min(start + pageSize, rows.length);
    final visible = rows.sublist(start, end);

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 640;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (compact)
              Column(
                children: [
                  for (var i = 0; i < visible.length; i++)
                    Padding(
                      padding: EdgeInsets.only(
                        top: i == 0 ? 0 : LedgerSpace.xs,
                      ),
                      child: _MobileRecord(
                        headers: widget.headers,
                        row: visible[i],
                      ),
                    ),
                ],
              )
            else
              _DesktopTable(
                controller: horizontal,
                headers: widget.headers,
                rows: visible,
                minWidth: constraints.maxWidth,
              ),
            const SizedBox(height: LedgerSpace.md),
            const Divider(),
            Padding(
              padding: const EdgeInsets.only(top: LedgerSpace.sm),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: LedgerSpace.sm,
                runSpacing: LedgerSpace.xs,
                children: [
                  Text(
                    '${start + 1}–$end of ${rows.length} records',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Page ${current + 1} of $pageCount',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const SizedBox(width: LedgerSpace.xs),
                      IconButton(
                        tooltip: 'Previous page',
                        onPressed: current == 0
                            ? null
                            : () => setState(() => current--),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      IconButton(
                        tooltip: 'Next page',
                        onPressed: end == rows.length
                            ? null
                            : () => setState(() => current++),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DesktopTable extends StatelessWidget {
  final ScrollController controller;
  final List<String> headers;
  final List<List<Widget>> rows;
  final double minWidth;

  const _DesktopTable({
    required this.controller,
    required this.headers,
    required this.rows,
    required this.minWidth,
  });

  @override
  Widget build(BuildContext context) {
    return Scrollbar(
      controller: controller,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: controller,
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: minWidth),
          child: DataTable(
            showCheckboxColumn: false,
            columns: [
              for (final header in headers) DataColumn(label: Text(header)),
            ],
            rows: [
              for (final row in rows)
                DataRow(cells: [for (final cell in row) DataCell(cell)]),
            ],
          ),
        ),
      ),
    );
  }
}

class _MobileRecord extends StatelessWidget {
  final List<String> headers;
  final List<Widget> row;

  const _MobileRecord({required this.headers, required this.row});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(LedgerRadius.control),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: LedgerSpace.md,
          vertical: LedgerSpace.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < row.length; i++)
              Padding(
                padding: EdgeInsets.symmetric(
                  vertical: i == 0 ? 2 : LedgerSpace.xs - 1,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 104,
                      child: Text(
                        headers[i],
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: LedgerSpace.sm),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: row[i],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyRecords extends StatelessWidget {
  const _EmptyRecords();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: LedgerSpace.lg,
        vertical: LedgerSpace.xxl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHigh,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.inbox_outlined,
              size: 22,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: LedgerSpace.sm),
          Text('No matching records', style: theme.textTheme.titleSmall),
          const SizedBox(height: LedgerSpace.xxs),
          Text(
            'Add a record or change your search.',
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class LedgerSkeleton extends StatelessWidget {
  const LedgerSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fill = theme.colorScheme.surfaceContainerHighest;

    Widget block({double? width, required double height, double radius = 12}) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(radius),
        ),
      );
    }

    return Semantics(
      label: 'Loading workspace',
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(LedgerSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: block(width: 180, height: 28, radius: 8),
            ),
            const SizedBox(height: LedgerSpace.lg),
            LayoutBuilder(
              builder: (context, box) {
                final columns = box.maxWidth > 700 ? 4 : 2;
                final width =
                    (box.maxWidth - (columns - 1) * LedgerSpace.sm) / columns;
                return Wrap(
                  spacing: LedgerSpace.sm,
                  runSpacing: LedgerSpace.sm,
                  children: [
                    for (var i = 0; i < 4; i++)
                      block(width: width, height: 112),
                  ],
                );
              },
            ),
            const SizedBox(height: LedgerSpace.lg),
            block(height: 240, radius: LedgerRadius.card),
            const SizedBox(height: LedgerSpace.lg),
            const LinearProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
