import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../auth/auth_controller.dart';
import '../billing/billing_api.dart';
import 'exchange_api.dart';

class ExchangeScreen extends ConsumerStatefulWidget {
  const ExchangeScreen({super.key});
  @override
  ConsumerState<ExchangeScreen> createState() => _ExchangeScreenState();
}

enum _ExchangeFilter { all, customerPaid, evenSwap, shopRefunded, thisMonth }

const _filterColors = <_ExchangeFilter, Color>{
  _ExchangeFilter.all: VybixColors.primary,
  _ExchangeFilter.customerPaid: Color(0xFF22C55E),
  _ExchangeFilter.evenSwap: Color(0xFF06B6D4),
  _ExchangeFilter.shopRefunded: Color(0xFFEF4444),
  _ExchangeFilter.thisMonth: Color(0xFF8B5CF6),
};

const _filterLabels = <_ExchangeFilter, String>{
  _ExchangeFilter.all: 'All',
  _ExchangeFilter.customerPaid: 'Customer paid',
  _ExchangeFilter.evenSwap: 'Even swap',
  _ExchangeFilter.shopRefunded: 'Shop refunded',
  _ExchangeFilter.thisMonth: 'This month',
};

class _ExchangeScreenState extends ConsumerState<ExchangeScreen> {
  String? _search;
  Timer? _debounce;
  final _searchCtrl = TextEditingController();
  _ExchangeFilter _filter = _ExchangeFilter.all;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onSearch);
  }

  @override
  void dispose() {
    _searchCtrl.removeListener(_onSearch);
    _searchCtrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearch() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 260), () {
      setState(() {
        _search =
            _searchCtrl.text.trim().isEmpty ? null : _searchCtrl.text.trim();
      });
    });
  }

  List<ExchangeSummary> _applyFilter(List<ExchangeSummary> all) {
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    switch (_filter) {
      case _ExchangeFilter.all:
        return all;
      case _ExchangeFilter.customerPaid:
        return all.where((e) => e.priceDifference > 0.5).toList();
      case _ExchangeFilter.evenSwap:
        return all.where((e) => e.priceDifference.abs() <= 0.5).toList();
      case _ExchangeFilter.shopRefunded:
        return all.where((e) => e.priceDifference < -0.5).toList();
      case _ExchangeFilter.thisMonth:
        return all.where((e) => e.createdAt.isAfter(monthStart)).toList();
    }
  }

  int _filterCount(List<ExchangeSummary> all, _ExchangeFilter f) {
    final saved = _filter;
    _filter = f;
    final n = _applyFilter(all).length;
    _filter = saved;
    return n;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final auth = ref.watch(authControllerProvider);
    final canCreate = auth is AuthSignedIn &&
        auth.user.permissions.contains('exchange.create');
    final async = ref.watch(exchangesListProvider(_search));
    return Container(
      color: palette.bg,
      child: RefreshIndicator(
        onRefresh: () async =>
            ref.invalidate(exchangesListProvider(_search)),
        child: ListView(
          padding: const EdgeInsets.all(24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            // ── Title row ──────────────────────────────
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Phone Exchange',
                          style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4)),
                      const SizedBox(height: 2),
                      Text(
                        'Trade-in old phones, sell new ones — all in a single ticket.',
                        style: TextStyle(
                            fontSize: 13, color: palette.muted),
                      ),
                    ],
                  ),
                ),
                if (canCreate)
                  FilledButton.icon(
                    onPressed: () async {
                      await showDialog<void>(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) => const NewExchangeDialog(),
                      );
                      ref.invalidate(exchangesListProvider);
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('New exchange'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            // ── Hero ───────────────────────────────────
            async.when(
              loading: () => const _HeroSkeleton(),
              error: (_, _) => const SizedBox.shrink(),
              data: (rows) => _ExchangeHero(rows: rows),
            ),
            const SizedBox(height: 16),
            // ── Search ─────────────────────────────────
            TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText:
                    'Search by IMEI, brand, customer name or invoice no.',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () => _searchCtrl.clear(),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 12),
            // ── Filter pills ───────────────────────────
            async.maybeWhen(
              data: (rows) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in _ExchangeFilter.values)
                    _FilterPill(
                      label: _filterLabels[f]!,
                      color: _filterColors[f]!,
                      count: _filterCount(rows, f),
                      active: _filter == f,
                      onTap: () => setState(() => _filter = f),
                    ),
                ],
              ),
              orElse: () => const SizedBox.shrink(),
            ),
            const SizedBox(height: 16),
            // ── List ───────────────────────────────────
            async.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: VybixColors.primary),
                ),
              ),
              error: (e, _) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('$e'),
                ),
              ),
              data: (allRows) {
                final rows = _applyFilter(allRows);
                if (rows.isEmpty) {
                  return _EmptyState(
                    hasFilter: _search != null ||
                        _filter != _ExchangeFilter.all,
                  );
                }
                return Column(
                  children: [
                    for (final ex in rows) ...[
                      _ExchangeCard(exchange: ex),
                      const SizedBox(height: 12),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton placeholder shown while the hero data loads.
class _HeroSkeleton extends StatelessWidget {
  const _HeroSkeleton();
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 120,
      decoration: BoxDecoration(
        color: VybixColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final bool hasFilter;
  const _EmptyState({required this.hasFilter});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF06B6D4).withValues(alpha: 0.18),
                  const Color(0xFF8B5CF6).withValues(alpha: 0.18),
                ],
              ),
            ),
            child: const Icon(Icons.swap_horiz_rounded,
                size: 36, color: Color(0xFF06B6D4)),
          ),
          const SizedBox(height: 12),
          Text(
            hasFilter ? 'Nothing matches' : 'No exchanges yet',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            hasFilter
                ? 'Try clearing the filters or search.'
                : 'Hit "New exchange" when a customer brings an old phone to trade.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: palette.muted),
          ),
        ],
      ),
    );
  }
}

/// Filter pill with count badge — same pattern as the customers screen.
class _FilterPill extends StatelessWidget {
  final String label;
  final Color color;
  final int count;
  final bool active;
  final VoidCallback onTap;
  const _FilterPill({
    required this.label,
    required this.color,
    required this.count,
    required this.active,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: active ? color.withValues(alpha: 0.15) : Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: active ? color : palette.border,
              width: active ? 1.4 : 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: active ? color : palette.muted,
                  )),
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: active
                      ? color.withValues(alpha: 0.2)
                      : palette.muted.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('$count',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: active ? color : palette.muted,
                    )),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hero card for the Exchange screen.
/// Big gradient panel with 4 stat tiles + a stylized phone-swap motif on
/// the right that gives the page its signature visual.
class _ExchangeHero extends StatelessWidget {
  final List<ExchangeSummary> rows;
  const _ExchangeHero({required this.rows});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.compactCurrency(locale: 'en_IN', symbol: '₹');
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    var thisMonth = 0;
    var tradeInTotal = 0.0;
    var soldTotal = 0.0;
    var refunded = 0.0;
    for (final e in rows) {
      if (e.createdAt.isAfter(monthStart)) thisMonth++;
      tradeInTotal += e.oldValuation;
      soldTotal += e.invoiceTotal;
      if (e.priceDifference < 0) refunded += -e.priceDifference;
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF0EA5E9),
            Color(0xFF6366F1),
            Color(0xFFA855F7),
            Color(0xFFEC4899),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withValues(alpha: 0.32),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            // Decorative phones in the background
            const Positioned(
              right: -16,
              top: -10,
              child: Opacity(
                opacity: 0.18,
                child: Icon(Icons.smartphone,
                    size: 160, color: Colors.white),
              ),
            ),
            const Positioned(
              right: 80,
              bottom: -20,
              child: Opacity(
                opacity: 0.12,
                child: Icon(Icons.swap_horiz_rounded,
                    size: 220, color: Colors.white),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: LayoutBuilder(builder: (context, c) {
                final wide = c.maxWidth > 720;
                final tiles = [
                  _tile(Icons.swap_horiz_rounded, 'Exchanges',
                      '${rows.length}',
                      '$thisMonth this month'),
                  _tile(Icons.smartphone, 'Phones taken',
                      fmt.format(tradeInTotal), 'trade-in value'),
                  _tile(Icons.point_of_sale_outlined, 'Sold out',
                      fmt.format(soldTotal),
                      'invoice totals'),
                  _tile(Icons.south_west_rounded, 'Refunded',
                      fmt.format(refunded),
                      refunded > 0 ? 'cash given back' : 'all swaps clean'),
                ];
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < tiles.length; i++) ...[
                        Expanded(child: tiles[i]),
                        if (i < tiles.length - 1)
                          Container(
                            width: 1,
                            height: 56,
                            margin: const EdgeInsets.symmetric(
                                horizontal: 12),
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                      ],
                    ],
                  );
                }
                // Narrow → 2x2 grid
                return Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: tiles[0]),
                        const SizedBox(width: 12),
                        Expanded(child: tiles[1]),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: tiles[2]),
                        const SizedBox(width: 12),
                        Expanded(child: tiles[3]),
                      ],
                    ),
                  ],
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(IconData icon, String label, String value, String sub) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                    width: 0.6),
              ),
              child: Icon(icon, color: Colors.white, size: 16),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(label,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.92),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  )),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            )),
        const SizedBox(height: 1),
        Text(sub,
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.78),
                fontSize: 10.5,
                fontWeight: FontWeight.w600)),
      ],
    );
  }
}

/// Visual exchange card.
///
/// Layout: header strip with invoice no + customer + diff badge, then a
/// "device-to-device" swap row showing the OLD phone tile (orange) on the
/// left, a circular center badge with the price difference (color-coded
/// to who paid whom), and the NEW phone tile (green) on the right.
class _ExchangeCard extends StatelessWidget {
  final ExchangeSummary exchange;
  const _ExchangeCard({required this.exchange});

  static const _orange = Color(0xFFF59E0B);
  static const _green = Color(0xFF22C55E);
  static const _red = Color(0xFFEF4444);
  static const _cyan = Color(0xFF06B6D4);

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final palette = context.palette;
    final diff = exchange.priceDifference;
    final customerPays = diff > 0.5;
    final shopRefunds = diff < -0.5;
    final centerColor = customerPays
        ? _green
        : (shopRefunds ? _red : _cyan);
    final centerLabel = customerPays
        ? 'Customer paid'
        : (shopRefunds ? 'Shop refunded' : 'Even swap');
    final centerValue = diff.abs() < 0.5 ? '₹0' : fmt.format(diff.abs());
    final centerIcon = customerPays
        ? Icons.south_west_rounded
        : (shopRefunds ? Icons.north_east_rounded : Icons.compare_arrows);

    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border, width: 0.6),
        boxShadow: [
          BoxShadow(
            color: centerColor.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Header strip ──────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    centerColor.withValues(alpha: 0.10),
                    centerColor.withValues(alpha: 0.02),
                  ],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                border: Border(
                  bottom: BorderSide(color: palette.border, width: 0.5),
                ),
              ),
              child: Row(
                children: [
                  // Customer avatar
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          centerColor.withValues(alpha: 0.8),
                          centerColor.withValues(alpha: 0.5),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      _initial(exchange.displayCustomer),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(exchange.displayCustomer,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            )),
                        const SizedBox(height: 1),
                        Row(
                          children: [
                            Icon(Icons.receipt_long_outlined,
                                size: 11, color: palette.muted),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(exchange.invoiceNo,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: palette.muted,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: 'monospace',
                                  )),
                            ),
                            const SizedBox(width: 8),
                            Icon(Icons.schedule,
                                size: 11, color: palette.muted),
                            const SizedBox(width: 4),
                            Text(
                                DateFormat('d MMM, h:mm a')
                                    .format(exchange.createdAt),
                                style: TextStyle(
                                    fontSize: 11, color: palette.muted)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  // Status pill
                  _statusPill(exchange.invoiceStatus),
                ],
              ),
            ),

            // ── Device swap row ───────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
              child: LayoutBuilder(builder: (context, c) {
                final wide = c.maxWidth > 480;
                final oldTile = _DeviceTile(
                  variant: _DeviceVariant.tradeIn,
                  brand: exchange.oldBrand,
                  model: exchange.oldModel,
                  imei: exchange.oldImei1,
                  condition: exchange.oldCondition,
                  amount: fmt.format(exchange.oldValuation),
                  amountLabel: 'Trade-in value',
                );
                final newTile = _DeviceTile(
                  variant: _DeviceVariant.soldOut,
                  brand: 'New phone',
                  model: '',
                  imei: exchange.inboundImei,
                  condition: exchange.inboundCondition,
                  amount: fmt.format(exchange.invoiceTotal),
                  amountLabel:
                      'Paid ${fmt.format(exchange.invoiceAmountPaid)}',
                );
                final centerBadge = _SwapBadge(
                  color: centerColor,
                  icon: centerIcon,
                  label: centerLabel,
                  value: centerValue,
                );
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: oldTile),
                      Padding(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 10),
                        child: centerBadge,
                      ),
                      Expanded(child: newTile),
                    ],
                  );
                }
                return Column(
                  children: [
                    oldTile,
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: centerBadge,
                    ),
                    newTile,
                  ],
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  static String _initial(String name) =>
      name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();

  Widget _statusPill(String status) {
    final (label, color) = switch (status) {
      'PAID' => ('Paid', _green),
      'PARTIALLY_PAID' => ('Partial', _orange),
      'ISSUED' => ('Open', VybixColors.primary),
      'CANCELLED' => ('Void', Color(0xFF94A3B8)),
      _ => (status, Color(0xFF64748B)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
            color: color,
          )),
    );
  }
}

enum _DeviceVariant { tradeIn, soldOut }

class _DeviceTile extends StatelessWidget {
  final _DeviceVariant variant;
  final String brand;
  final String model;
  final String? imei;
  final String? condition;
  final String amount;
  final String amountLabel;
  const _DeviceTile({
    required this.variant,
    required this.brand,
    required this.model,
    required this.imei,
    required this.condition,
    required this.amount,
    required this.amountLabel,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isTradeIn = variant == _DeviceVariant.tradeIn;
    final color = isTradeIn
        ? const Color(0xFFF59E0B) // orange — old phone in
        : const Color(0xFF22C55E); // green — new phone out
    final tag = isTradeIn ? 'TAKEN IN' : 'SOLD OUT';
    final tagIcon = isTradeIn
        ? Icons.south_east_rounded
        : Icons.north_west_rounded;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Phone-shaped icon block
          Container(
            width: 38,
            height: 54,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  color,
                  Color.lerp(color, Colors.white, 0.25)!,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(7),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.4),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 32,
                  height: 44,
                  margin: const EdgeInsets.only(top: 1),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                const Icon(Icons.smartphone,
                    size: 22, color: Colors.white),
              ],
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(tagIcon, size: 10, color: color),
                    const SizedBox(width: 3),
                    Text(tag,
                        style: TextStyle(
                          fontSize: 9.5,
                          letterSpacing: 0.7,
                          fontWeight: FontWeight.w800,
                          color: color,
                        )),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  model.isEmpty ? brand : '$brand $model',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (imei != null && imei!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(imei!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: palette.muted,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w600,
                        )),
                  ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(amount,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: color,
                          letterSpacing: -0.2,
                        )),
                    const SizedBox(width: 6),
                    if (condition != null && condition!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: palette.muted.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(condition!,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: palette.muted,
                            )),
                      ),
                  ],
                ),
                Text(amountLabel,
                    style: TextStyle(
                        fontSize: 10.5,
                        color: palette.muted,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SwapBadge extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String label;
  final String value;
  const _SwapBadge({
    required this.color,
    required this.icon,
    required this.label,
    required this.value,
  });
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [
                color,
                Color.lerp(color, Colors.white, 0.2)!,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.45),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
        const SizedBox(height: 6),
        Text(value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: color,
              letterSpacing: -0.2,
            )),
        Text(label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: color.withValues(alpha: 0.85),
              letterSpacing: 0.4,
            )),
      ],
    );
  }
}

/// ─── New Exchange Dialog ────────────────────────────────────
class NewExchangeDialog extends ConsumerStatefulWidget {
  const NewExchangeDialog({super.key});
  @override
  ConsumerState<NewExchangeDialog> createState() =>
      _NewExchangeDialogState();
}

class _NewExchangeDialogState extends ConsumerState<NewExchangeDialog> {
  // Customer
  BillCustomer? _customer;
  String? _walkInName;
  String? _walkInPhone;

  // Old phone
  final _oldBrand = TextEditingController();
  final _oldModel = TextEditingController();
  final _oldImei1 = TextEditingController();
  final _oldImei2 = TextEditingController();
  final _oldColor = TextEditingController();
  final _oldStorage = TextEditingController();
  final _oldRam = TextEditingController();
  final _valuation = TextEditingController();
  final _oldNotes = TextEditingController();
  String _oldCondition = 'USED';

  // New phone
  BillProduct? _newProduct;
  PhoneUnit? _newUnit;
  final _newPriceOverride = TextEditingController();

  // Payment
  final _amountPaid = TextEditingController();
  String _paymentMode = 'CASH';
  final _paymentRef = TextEditingController();
  final _notes = TextEditingController();

  bool _loading = false;

  @override
  void dispose() {
    for (final c in [
      _oldBrand,
      _oldModel,
      _oldImei1,
      _oldImei2,
      _oldColor,
      _oldStorage,
      _oldRam,
      _valuation,
      _oldNotes,
      _newPriceOverride,
      _amountPaid,
      _paymentMode,
      _paymentRef,
      _notes,
    ]) {
      if (c is TextEditingController) c.dispose();
    }
    super.dispose();
  }

  double get _newPrice {
    final override = double.tryParse(_newPriceOverride.text.trim());
    if (override != null && override > 0) return override;
    if (_newUnit != null) {
      // no sellingPrice field on _newUnit in billing model; fall back to product
    }
    return _newProduct?.unitPrice ?? 0;
  }

  double get _oldValuation =>
      double.tryParse(_valuation.text.trim()) ?? 0;

  double get _tax {
    final rate = _newProduct?.taxRatePct ?? 0;
    return _newPrice * rate / 100;
  }

  double get _totalDue => _newPrice + _tax - _oldValuation;
  double get _customerPays => _totalDue.clamp(0, double.infinity);
  double get _priceDifference => _newPrice - _oldValuation;

  Future<void> _pickCustomer() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _CustomerPickerDialog(
        onPickExisting: (c) => setState(() {
          _customer = c;
          _walkInName = null;
          _walkInPhone = null;
        }),
        onWalkIn: (name, phone) => setState(() {
          _customer = null;
          _walkInName = name;
          _walkInPhone = phone;
        }),
      ),
    );
  }

  Future<void> _pickNewPhone() async {
    final picked = await showDialog<({BillProduct product, PhoneUnit unit})>(
      context: context,
      builder: (_) => const _NewPhonePickerDialog(),
    );
    if (picked != null) {
      setState(() {
        _newProduct = picked.product;
        _newUnit = picked.unit;
        _newPriceOverride.text = picked.product.unitPrice.toStringAsFixed(0);
      });
    }
  }

  /// Cash the shop owes the customer (old phone valued higher than new).
  /// max(0, oldValuation − newPrice − tax). Drives the "record as Expense?"
  /// confirm dialog and the matching server flag.
  double get _customerRefund => (-_totalDue).clamp(0, double.infinity);

  Future<void> _submit() async {
    if (_oldBrand.text.trim().isEmpty ||
        _oldModel.text.trim().isEmpty ||
        _oldValuation <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Fill in old phone brand, model and valuation')),
      );
      return;
    }
    if (_newUnit == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pick the new phone from stock')),
      );
      return;
    }

    // ── Refund-to-customer confirmation ─────────────────────────
    // When the customer's old phone is worth more than the new one, the
    // shop is paying them back in cash. Ask the cashier whether to log
    // that refund as an Expense entry so the books stay reconciled.
    bool recordRefundAsExpense = false;
    if (_customerRefund > 0.5) {
      final choice = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _RefundConfirmDialog(
          refundAmount: _customerRefund,
          paymentMode: _paymentMode,
        ),
      );
      // Cashier hit the system close (X) — abort the whole save.
      if (choice == null) return;
      recordRefundAsExpense = choice;
    }

    setState(() => _loading = true);
    try {
      final body = <String, dynamic>{
        'customerId': _customer?.id,
        if (_customer == null)
          'customerNameCache': _walkInName,
        if (_customer == null)
          'customerPhoneCache': _walkInPhone,
        'oldPhone': {
          'brand': _oldBrand.text.trim(),
          'model': _oldModel.text.trim(),
          if (_oldImei1.text.trim().isNotEmpty)
            'imei1': _oldImei1.text.trim(),
          if (_oldImei2.text.trim().isNotEmpty)
            'imei2': _oldImei2.text.trim(),
          if (_oldColor.text.trim().isNotEmpty)
            'color': _oldColor.text.trim(),
          if (_oldStorage.text.trim().isNotEmpty)
            'storageGb': int.tryParse(_oldStorage.text.trim()),
          if (_oldRam.text.trim().isNotEmpty)
            'ramGb': int.tryParse(_oldRam.text.trim()),
          'condition': _oldCondition,
          'valuation': _oldValuation,
          if (_oldNotes.text.trim().isNotEmpty)
            'notes': _oldNotes.text.trim(),
        },
        'newPhoneItemId': _newUnit!.id,
        'newPriceOverride': _newPrice,
        'amountPaid':
            double.tryParse(_amountPaid.text.trim()) ?? _customerPays,
        'paymentMode': _paymentMode,
        if (_paymentRef.text.trim().isNotEmpty)
          'paymentReference': _paymentRef.text.trim(),
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
        // Refund + expense linkage
        'customerRefundAmount': _customerRefund,
        'recordRefundAsExpense': recordRefundAsExpense,
      };
      await ref.read(exchangesApiProvider).create(body);
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _customerRefund > 0
                ? (recordRefundAsExpense
                    ? 'Exchange recorded · ₹${_customerRefund.toStringAsFixed(0)} refund logged as Expense'
                    : 'Exchange recorded · ₹${_customerRefund.toStringAsFixed(0)} refund NOT logged as Expense')
                : 'Exchange recorded',
          ),
        ),
      );
    } on DioException catch (e) {
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Failed to create exchange';
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(msg),
            backgroundColor: Theme.of(context).colorScheme.error),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    return Dialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780, maxHeight: 760),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
              child: Row(
                children: [
                  const Icon(Icons.swap_horiz, size: 20),
                  const SizedBox(width: 8),
                  const Text('New phone exchange',
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Customer
                    _Section(
                      title: 'Customer',
                      icon: Icons.person_outline,
                      child: _CustomerChip(
                        customer: _customer,
                        walkInName: _walkInName,
                        walkInPhone: _walkInPhone,
                        onPick: _pickCustomer,
                        onClear: () => setState(() {
                          _customer = null;
                          _walkInName = null;
                          _walkInPhone = null;
                        }),
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Old phone
                    _Section(
                      title: 'Phone taken in (trade-in)',
                      icon: Icons.input_rounded,
                      child: Column(
                        children: [
                          _row([
                            _fld('Brand *', _oldBrand,
                                hint: 'iPhone / Samsung'),
                            _fld('Model *', _oldModel,
                                hint: 'iPhone 13 / Galaxy S22'),
                          ]),
                          _row([
                            _fld('IMEI 1', _oldImei1, digits: true),
                            _fld('IMEI 2', _oldImei2, digits: true),
                          ]),
                          _row([
                            _fld('Color', _oldColor),
                            _fld('Storage (GB)', _oldStorage,
                                keyboardType: TextInputType.number),
                            _fld('RAM (GB)', _oldRam,
                                keyboardType: TextInputType.number),
                          ]),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                _label('Condition'),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  children: [
                                    for (final c in const [
                                      ('NEW', 'New'),
                                      ('USED', 'Used'),
                                      ('REFURBISHED', 'Refurbished'),
                                    ])
                                      ChoiceChip(
                                        label: Text(c.$2),
                                        selected: _oldCondition == c.$1,
                                        onSelected: (_) => setState(
                                            () => _oldCondition = c.$1),
                                        selectedColor: VybixColors.primary
                                            .withValues(alpha: 0.15),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          _fld('Agreed valuation (₹) *',
                              _valuation,
                              number: true,
                              onChanged: () => setState(() {})),
                          _fld('Notes', _oldNotes),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    // New phone
                    _Section(
                      title: 'Phone sold out (from stock)',
                      icon: Icons.output_rounded,
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: palette.surface2,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: palette.border),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.smartphone, size: 22),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _newUnit == null
                                      ? Text('No phone selected',
                                          style: TextStyle(
                                              color: palette.muted,
                                              fontSize: 13))
                                      : Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              _newProduct!.name,
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight:
                                                    FontWeight.w800,
                                              ),
                                              overflow:
                                                  TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'IMEI ${_newUnit!.identifier}',
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontFamily: 'monospace',
                                              ),
                                              overflow:
                                                  TextOverflow.ellipsis,
                                            ),
                                            Text(
                                              [
                                                if (_newUnit!.color != null)
                                                  _newUnit!.color!,
                                                if (_newUnit!.storageGb !=
                                                    null)
                                                  '${_newUnit!.storageGb}GB',
                                              ].join(' · '),
                                              style: TextStyle(
                                                  fontSize: 11,
                                                  color: palette.muted),
                                            ),
                                          ],
                                        ),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _pickNewPhone,
                                  icon: const Icon(Icons.qr_code_scanner,
                                      size: 16),
                                  label: Text(_newUnit == null
                                      ? 'Pick phone'
                                      : 'Change'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          _fld('Selling price (₹)', _newPriceOverride,
                              number: true,
                              onChanged: () => setState(() {})),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Summary
                    _SummaryPanel(
                      oldValuation: _oldValuation,
                      newPrice: _newPrice,
                      tax: _tax,
                      totalDue: _totalDue,
                      customerPays: _customerPays,
                      priceDifference: _priceDifference,
                    ),
                    const SizedBox(height: 10),
                    // Payment
                    _Section(
                      title: 'Payment',
                      icon: Icons.payments_outlined,
                      child: Column(
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final m in const [
                                ('CASH', 'Cash'),
                                ('UPI', 'UPI'),
                                ('CARD', 'Card'),
                                ('BANK_TRANSFER', 'Bank'),
                                ('CREDIT', 'Credit'),
                                ('MIXED', 'Mixed'),
                              ])
                                ChoiceChip(
                                  label: Text(m.$2),
                                  selected: _paymentMode == m.$1,
                                  onSelected: (_) => setState(
                                      () => _paymentMode = m.$1),
                                  selectedColor: VybixColors.primary
                                      .withValues(alpha: 0.15),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _row([
                            _fldCtrl(
                                'Amount paid (₹)', _amountPaid,
                                hint: _customerPays > 0
                                    ? _customerPays.toStringAsFixed(0)
                                    : '0',
                                number: true),
                            _fldCtrl('Reference', _paymentRef,
                                hint: 'UPI txn / card last 4'),
                          ]),
                          _fldCtrl('Notes', _notes),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 20),
              child: SizedBox(
                height: 52,
                child: FilledButton.icon(
                  onPressed: _loading ? null : _submit,
                  icon: _loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_circle_outline, size: 20),
                  label: Text(_loading
                      ? 'Saving…'
                      : 'Record exchange  ·  ${fmt.format(_customerPays)}'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── helpers ──
  Widget _label(String t) => Text(t,
      style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: context.palette.muted));

  Widget _fld(
    String label,
    TextEditingController ctrl, {
    String? hint,
    bool number = false,
    bool digits = false,
    TextInputType? keyboardType,
    VoidCallback? onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label(label),
          const SizedBox(height: 6),
          TextField(
            controller: ctrl,
            keyboardType: keyboardType ??
                (number
                    ? const TextInputType.numberWithOptions(decimal: true)
                    : (digits ? TextInputType.number : null)),
            inputFormatters: [
              if (digits) FilteringTextInputFormatter.digitsOnly,
            ],
            decoration: InputDecoration(hintText: hint),
            onChanged: onChanged == null ? null : (_) => onChanged(),
          ),
        ],
      ),
    );
  }

  Widget _fldCtrl(
    String label,
    TextEditingController ctrl, {
    String? hint,
    bool number = false,
  }) {
    return _fld(label, ctrl, hint: hint, number: number);
  }

  Widget _row(List<Widget> children) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 440) return Column(children: children);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < children.length; i++) ...[
            Expanded(child: children[i]),
            if (i < children.length - 1) const SizedBox(width: 14),
          ],
        ],
      );
    });
  }
}

class _Section extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  const _Section({
    required this.title,
    required this.icon,
    required this.child,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 16),
              const SizedBox(width: 6),
              Text(title,
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _CustomerChip extends StatelessWidget {
  final BillCustomer? customer;
  final String? walkInName;
  final String? walkInPhone;
  final VoidCallback onPick;
  final VoidCallback onClear;
  const _CustomerChip({
    required this.customer,
    required this.walkInName,
    required this.walkInPhone,
    required this.onPick,
    required this.onClear,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hasSomeone = customer != null ||
        (walkInName != null && walkInPhone != null);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.surface2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor:
                VybixColors.primary.withValues(alpha: 0.15),
            child: const Icon(Icons.person_outline,
                color: VybixColors.primary, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: hasSomeone
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(customer?.name ?? walkInName ?? '',
                          style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800)),
                      Text(
                          customer?.phone ??
                              walkInPhone ??
                              '',
                          style: TextStyle(
                              fontSize: 11.5, color: palette.muted)),
                    ],
                  )
                : Text('Walk-in (no customer saved)',
                    style: TextStyle(
                        fontSize: 13,
                        color: palette.muted,
                        fontWeight: FontWeight.w600)),
          ),
          if (hasSomeone)
            IconButton(
              icon: const Icon(Icons.close, size: 16),
              onPressed: onClear,
            ),
          TextButton.icon(
            onPressed: onPick,
            icon: const Icon(Icons.edit, size: 14),
            label: Text(hasSomeone ? 'Change' : 'Select'),
          ),
        ],
      ),
    );
  }
}

class _SummaryPanel extends StatelessWidget {
  final double oldValuation;
  final double newPrice;
  final double tax;
  final double totalDue;
  final double customerPays;
  final double priceDifference;
  const _SummaryPanel({
    required this.oldValuation,
    required this.newPrice,
    required this.tax,
    required this.totalDue,
    required this.customerPays,
    required this.priceDifference,
  });
  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final negative = totalDue < 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          colors: negative
              ? const [Color(0xFFEF4444), Color(0xFFF59E0B)]
              : const [VybixColors.primary, Color(0xFF7C3AED)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.functions, color: Colors.white, size: 16),
              SizedBox(width: 6),
              Text('Summary',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  )),
            ],
          ),
          const SizedBox(height: 10),
          _row('New phone price', fmt.format(newPrice)),
          _row('GST', fmt.format(tax)),
          _row('Trade-in credit', '- ${fmt.format(oldValuation)}'),
          Container(
              height: 1,
              color: Colors.white.withValues(alpha: 0.3),
              margin: const EdgeInsets.symmetric(vertical: 6)),
          Row(
            children: [
              Text(
                negative ? 'Shop refunds' : 'Customer pays',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
              const Spacer(),
              Text(
                fmt.format(negative ? totalDue.abs() : customerPays),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            priceDifference == 0
                ? 'Straight swap — equal value'
                : priceDifference > 0
                    ? 'New phone is ${fmt.format(priceDifference)} more than trade-in'
                    : 'Trade-in is ${fmt.format(priceDifference.abs())} more than new phone',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              )),
          Text(v,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              )),
        ],
      ),
    );
  }
}

/// ─── New phone picker (product + IMEI unit) ────────────────
class _NewPhonePickerDialog extends ConsumerStatefulWidget {
  const _NewPhonePickerDialog();
  @override
  ConsumerState<_NewPhonePickerDialog> createState() =>
      _NewPhonePickerDialogState();
}

class _NewPhonePickerDialogState
    extends ConsumerState<_NewPhonePickerDialog> {
  String _search = '';
  Timer? _debounce;
  List<BillProduct> _results = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    try {
      final items = await ref
          .read(billingApiProvider)
          .products(q: _search.isEmpty ? null : _search);
      if (mounted) {
        setState(() => _results =
            items.where((p) => p.isSerialized && p.inStock > 0).toList());
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
              child: Row(
                children: [
                  const Icon(Icons.smartphone, size: 20),
                  const SizedBox(width: 8),
                  const Text('Pick new phone',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: TextField(
                autofocus: true,
                onChanged: (v) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 240), () {
                    setState(() => _search = v);
                    _reload();
                  });
                },
                decoration: const InputDecoration(
                  hintText: 'Search product / IMEI / brand',
                  prefixIcon: Icon(Icons.search, size: 20),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: VybixColors.primary))
                  : _results.isEmpty
                      ? Center(
                          child: Text('No serialized phones in stock',
                              style: TextStyle(
                                  color: context.palette.muted)),
                        )
                      : ListView.separated(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 18),
                          itemCount: _results.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 6),
                          itemBuilder: (_, i) {
                            final p = _results[i];
                            return InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () async {
                                final unit = await _pickUnit(p);
                                if (unit != null && context.mounted) {
                                  Navigator.pop(context,
                                      (product: p, unit: unit));
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color: context.palette.border),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: VybixColors.primary
                                            .withValues(alpha: 0.14),
                                        borderRadius:
                                            BorderRadius.circular(9),
                                      ),
                                      child: const Icon(Icons.smartphone,
                                          size: 18,
                                          color: VybixColors.primary),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(p.name,
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w800,
                                              )),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${p.brand ?? ''} · ${p.sku}',
                                            style: TextStyle(
                                                fontSize: 11,
                                                color: context
                                                    .palette.muted),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                            NumberFormat.currency(
                                                    locale: 'en_IN',
                                                    symbol: '₹ ')
                                                .format(p.unitPrice),
                                            style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight:
                                                    FontWeight.w800)),
                                        Text('${p.inStock} in stock',
                                            style: TextStyle(
                                                fontSize: 10.5,
                                                color: context
                                                    .palette.muted)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
            ),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
  }

  Future<PhoneUnit?> _pickUnit(BillProduct p) async {
    final units = await ref.read(billingApiProvider).units(p.id);
    if (units.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No units in stock')),
        );
      }
      return null;
    }
    if (!mounted) return null;
    return showDialog<PhoneUnit>(
      context: context,
      builder: (_) => Dialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420, maxHeight: 480),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.qr_code_2, size: 18),
                    const SizedBox(width: 6),
                    const Text('Pick unit',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w800)),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: units.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: 6),
                    itemBuilder: (_, i) {
                      final u = units[i];
                      return InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => Navigator.pop(context, u),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: context.palette.border),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.qr_code_2, size: 16),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(u.identifier,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          fontFamily: 'monospace',
                                        )),
                                    Text(
                                      [
                                        if (u.storageGb != null)
                                          '${u.storageGb}GB',
                                        if (u.color != null) u.color!,
                                        if (u.condition != 'NEW')
                                          u.condition,
                                      ].join(' · '),
                                      style: TextStyle(
                                          fontSize: 11,
                                          color:
                                              context.palette.muted),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// ─── Customer picker dialog (lightweight copy from billing) ─
class _CustomerPickerDialog extends ConsumerStatefulWidget {
  final ValueChanged<BillCustomer> onPickExisting;
  final void Function(String name, String phone) onWalkIn;
  const _CustomerPickerDialog({
    required this.onPickExisting,
    required this.onWalkIn,
  });
  @override
  ConsumerState<_CustomerPickerDialog> createState() =>
      _CustomerPickerDialogState();
}

class _CustomerPickerDialogState
    extends ConsumerState<_CustomerPickerDialog> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<BillCustomer> _results = [];
  bool _loading = false;

  final _wName = TextEditingController();
  final _wPhone = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.addListener(() {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 240), () {
        _fetch(_search.text);
      });
    });
    _fetch('');
  }

  @override
  void dispose() {
    _search.dispose();
    _wName.dispose();
    _wPhone.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _fetch(String q) async {
    setState(() => _loading = true);
    try {
      final r = await ref.read(billingApiProvider).customers(q: q);
      if (mounted) setState(() => _results = r);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500, maxHeight: 560),
        child: DefaultTabController(
          length: 2,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.person_search, size: 18),
                    const SizedBox(width: 6),
                    const Text('Select customer',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w800)),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const TabBar(tabs: [
                  Tab(text: 'Existing'),
                  Tab(text: 'Walk-in'),
                ]),
                const SizedBox(height: 8),
                Flexible(
                  child: TabBarView(children: [
                    Column(
                      children: [
                        TextField(
                          controller: _search,
                          autofocus: true,
                          decoration: const InputDecoration(
                            hintText: 'Search by name or phone',
                            prefixIcon: Icon(Icons.search, size: 18),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: _loading
                              ? const Center(
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: VybixColors.primary))
                              : _results.isEmpty
                                  ? Center(
                                      child: Text('No customers found.',
                                          style: TextStyle(
                                              color: context.palette.muted)))
                                  : ListView.separated(
                                      itemCount: _results.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(height: 6),
                                      itemBuilder: (_, i) {
                                        final c = _results[i];
                                        return InkWell(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          onTap: () {
                                            widget.onPickExisting(c);
                                            Navigator.pop(context);
                                          },
                                          child: Container(
                                            padding:
                                                const EdgeInsets.all(10),
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                  color: context
                                                      .palette.border),
                                            ),
                                            child: Row(
                                              children: [
                                                CircleAvatar(
                                                  radius: 14,
                                                  backgroundColor:
                                                      VybixColors.primary
                                                          .withValues(
                                                              alpha: 0.18),
                                                  child: Text(
                                                    c.name[0].toUpperCase(),
                                                    style: const TextStyle(
                                                      color:
                                                          VybixColors.primary,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Column(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(c.name,
                                                          style:
                                                              const TextStyle(
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  fontSize:
                                                                      13)),
                                                      Text(c.phone,
                                                          style: TextStyle(
                                                              fontSize: 11,
                                                              color: context
                                                                  .palette
                                                                  .muted)),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                        ),
                      ],
                    ),
                    SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 8),
                          TextField(
                            controller: _wName,
                            decoration: const InputDecoration(
                                labelText: 'Name *'),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _wPhone,
                            keyboardType: TextInputType.phone,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(12),
                            ],
                            decoration: const InputDecoration(
                                labelText: 'Phone *'),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            height: 44,
                            child: FilledButton.icon(
                              onPressed: () {
                                if (_wName.text.trim().length < 2 ||
                                    _wPhone.text.trim().length < 6) {
                                  ScaffoldMessenger.of(context)
                                      .showSnackBar(const SnackBar(
                                          content: Text(
                                              'Enter name and phone')));
                                  return;
                                }
                                widget.onWalkIn(_wName.text.trim(),
                                    _wPhone.text.trim());
                                Navigator.pop(context);
                              },
                              icon: const Icon(Icons.check, size: 16),
                              label: const Text('Use walk-in'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ]),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// ════════════════════════════════════════════════════════════════
/// REFUND CONFIRMATION DIALOG
///
/// Shown right before saving an exchange where the shop owes the
/// customer money. Asks whether to record the refund as an Expense.
/// Returns:
///   true  — yes, create the Expense entry
///   false — no, just record the exchange (no Expense)
///   null  — cashier dismissed (treated as cancel — abort save)
/// ════════════════════════════════════════════════════════════════
class _RefundConfirmDialog extends StatelessWidget {
  final double refundAmount;
  final String paymentMode;
  const _RefundConfirmDialog({
    required this.refundAmount,
    required this.paymentMode,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      titlePadding: EdgeInsets.zero,
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
      title: Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFEF4444), Color(0xFFF97316)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35),
                    width: 0.6),
              ),
              child: const Icon(Icons.warning_amber_rounded,
                  color: Colors.white, size: 22),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Refund to customer',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      )),
                  SizedBox(height: 2),
                  Text(
                    'The old phone is worth more than the new one — the shop owes the customer.',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFEF4444).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.25),
                  width: 0.6),
            ),
            child: Row(
              children: [
                const Icon(Icons.payments_outlined,
                    size: 18, color: Color(0xFFDC2626)),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text("You're paying the customer",
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700)),
                ),
                Text(fmt.format(refundAmount),
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFDC2626),
                      letterSpacing: -0.4,
                    )),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Should this refund be recorded as an Expense entry?',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Builder(builder: (context) {
            final palette = context.palette;
            return Text(
              "Tap Yes and we'll add ${fmt.format(refundAmount)} under the "
              "Refund category, paid by $paymentMode, and link it to this "
              "exchange in your books. Tap No to skip the Expense and just "
              "record the exchange.",
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: palette.muted,
              ),
            );
          }),
          const SizedBox(height: 8),
        ],
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('No, skip Expense'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, true),
          icon: const Icon(Icons.check_circle_outline, size: 18),
          label: const Text('Yes, log as Expense'),
        ),
      ],
    );
  }
}
