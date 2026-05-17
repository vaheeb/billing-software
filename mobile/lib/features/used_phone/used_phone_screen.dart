import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../_shared/ledger_confirm_dialog.dart';
import '../auth/auth_controller.dart';
import '../billing/billing_subscription_api.dart' as billing;
import '../billing/plan_lock_chip.dart';
import 'used_phone_api.dart';

class UsedPhoneScreen extends ConsumerStatefulWidget {
  const UsedPhoneScreen({super.key});
  @override
  ConsumerState<UsedPhoneScreen> createState() => _UsedPhoneScreenState();
}

class _UsedPhoneScreenState extends ConsumerState<UsedPhoneScreen> {
  String? _search;
  String _status = 'ALL';
  Timer? _debounce;
  final _searchCtrl = TextEditingController();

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
        _search = _searchCtrl.text.trim().isEmpty
            ? null
            : _searchCtrl.text.trim();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final auth = ref.watch(authControllerProvider);
    final canCreate = auth is AuthSignedIn &&
        auth.user.permissions.contains('usedphone.create');
    final canPay = auth is AuthSignedIn &&
        auth.user.permissions.contains('usedphone.pay');
    final query = UsedPhoneQuery(q: _search, status: _status);
    final async = ref.watch(usedPhoneListProvider(query));
    final unlocked = isPlanAtLeast(ref, billing.ShopPlan.business);

    return PlanGateOverlay(
      isLocked: !unlocked,
      requiredPlan: 'Business',
      child: Container(
      color: palette.bg,
      child: RefreshIndicator(
        onRefresh: () async => ref.invalidate(usedPhoneListProvider(query)),
        child: ListView(
          padding: const EdgeInsets.all(24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            // ── Title row ──
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Second-hand Phones',
                          style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4)),
                      const SizedBox(height: 2),
                      Text(
                        'Buy used phones from customers — pay full now, partial, or only after resale.',
                        style:
                            TextStyle(fontSize: 13, color: palette.muted),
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
                        builder: (_) => const NewIntakeDialog(),
                      );
                      ref.invalidate(usedPhoneListProvider);
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Buy used phone'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            async.when(
              loading: () => const _HeroSkeleton(),
              error: (_, _) => const SizedBox.shrink(),
              data: (rows) => _Hero(rows: rows),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText:
                    'Search by IMEI, brand, seller name or intake no.',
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
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _StatusPill(
                    label: 'All',
                    color: VybixColors.primary,
                    active: _status == 'ALL',
                    onTap: () => setState(() => _status = 'ALL')),
                _StatusPill(
                    label: 'Money owed',
                    color: const Color(0xFFEF4444),
                    active: _status == 'OPEN',
                    onTap: () => setState(() => _status = 'OPEN')),
                _StatusPill(
                    label: 'Settled',
                    color: const Color(0xFF22C55E),
                    active: _status == 'SETTLED',
                    onTap: () => setState(() => _status = 'SETTLED')),
                _StatusPill(
                    label: 'Cancelled',
                    color: const Color(0xFF94A3B8),
                    active: _status == 'CANCELLED',
                    onTap: () => setState(() => _status = 'CANCELLED')),
              ],
            ),
            const SizedBox(height: 16),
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
              data: (rows) {
                if (rows.isEmpty) {
                  return _Empty(
                    hasFilter:
                        _search != null || _status != 'ALL',
                  );
                }
                return Column(
                  children: [
                    for (final r in rows) ...[
                      _IntakeCard(
                        intake: r,
                        canPay: canPay,
                        onPay: canPay
                            ? () async {
                                await showDialog<void>(
                                  context: context,
                                  builder: (_) =>
                                      RecordPaymentDialog(intake: r),
                                );
                                ref.invalidate(usedPhoneListProvider);
                              }
                            : null,
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
      ),
    );
  }
}

/// ─── Hero ───────────────────────────────────────────────────
class _Hero extends StatelessWidget {
  final List<UsedPhoneIntake> rows;
  const _Hero({required this.rows});
  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.compactCurrency(locale: 'en_IN', symbol: '₹');
    var totalOwed = 0.0;
    var totalPaid = 0.0;
    var openCount = 0;
    var inStockCount = 0;
    for (final r in rows) {
      totalPaid += r.amountPaid;
      if (r.status == UsedIntakeStatus.open) {
        openCount++;
        totalOwed += r.balance;
      }
      if (r.phoneItemStatus == 'IN_STOCK') inStockCount++;
    }
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF14B8A6),
            Color(0xFF0EA5E9),
            Color(0xFF8B5CF6),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0EA5E9).withValues(alpha: 0.32),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            const Positioned(
              right: -10,
              top: -10,
              child: Opacity(
                opacity: 0.18,
                child: Icon(Icons.smartphone,
                    size: 160, color: Colors.white),
              ),
            ),
            const Positioned(
              right: 90,
              bottom: -30,
              child: Opacity(
                opacity: 0.10,
                child: Icon(Icons.savings_outlined,
                    size: 200, color: Colors.white),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: LayoutBuilder(builder: (_, c) {
                final wide = c.maxWidth > 720;
                final tiles = [
                  _tile(Icons.smartphone, 'Used phones',
                      '${rows.length}', '${rows.where((r) => r.status != UsedIntakeStatus.cancelled).length} active'),
                  _tile(Icons.inventory_2_outlined, 'In stock',
                      '$inStockCount', 'ready to resell'),
                  _tile(Icons.payments_outlined, 'Paid out',
                      fmt.format(totalPaid),
                      'to sellers all-time'),
                  _tile(Icons.hourglass_bottom, 'Owed',
                      fmt.format(totalOwed),
                      openCount == 1
                          ? '1 open intake'
                          : '$openCount open intakes'),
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
                return Column(
                  children: [
                    Row(children: [
                      Expanded(child: tiles[0]),
                      const SizedBox(width: 12),
                      Expanded(child: tiles[1]),
                    ]),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(child: tiles[2]),
                      const SizedBox(width: 12),
                      Expanded(child: tiles[3]),
                    ]),
                  ],
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(IconData icon, String label, String value, String sub) =>
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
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
          ]),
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

class _HeroSkeleton extends StatelessWidget {
  const _HeroSkeleton();
  @override
  Widget build(BuildContext context) => Container(
        height: 120,
        decoration: BoxDecoration(
          color: const Color(0xFF0EA5E9).withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
        ),
      );
}

class _Empty extends StatelessWidget {
  final bool hasFilter;
  const _Empty({required this.hasFilter});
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
              gradient: LinearGradient(colors: [
                const Color(0xFF14B8A6).withValues(alpha: 0.2),
                const Color(0xFF8B5CF6).withValues(alpha: 0.2),
              ]),
            ),
            child: const Icon(Icons.smartphone,
                size: 36, color: Color(0xFF0EA5E9)),
          ),
          const SizedBox(height: 12),
          Text(
              hasFilter ? 'Nothing matches' : 'No second-hand purchases yet',
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
              hasFilter
                  ? 'Try clearing the filters or search.'
                  : 'When a customer brings a used phone to sell, hit "Buy used phone".',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: palette.muted)),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final bool active;
  final VoidCallback onTap;
  const _StatusPill({
    required this.label,
    required this.color,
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
          child: Text(label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: active ? color : palette.muted,
              )),
        ),
      ),
    );
  }
}

/// ─── Intake card ────────────────────────────────────────────
class _IntakeCard extends StatelessWidget {
  final UsedPhoneIntake intake;
  final bool canPay;
  final VoidCallback? onPay;
  const _IntakeCard({
    required this.intake,
    required this.canPay,
    this.onPay,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final (statusLabel, statusColor) = switch (intake.status) {
      UsedIntakeStatus.open => ('Open', const Color(0xFFEF4444)),
      UsedIntakeStatus.settled => ('Settled', const Color(0xFF22C55E)),
      UsedIntakeStatus.cancelled => ('Cancelled', const Color(0xFF94A3B8)),
    };
    final (termLabel, termColor) = switch (intake.term) {
      UsedIntakeTerm.immediateFull => ('Paid in full', const Color(0xFF22C55E)),
      UsedIntakeTerm.partial => ('Partial', const Color(0xFFF59E0B)),
      UsedIntakeTerm.onResale => ('Pay on resale', const Color(0xFF8B5CF6)),
    };
    final stockLabel = switch (intake.phoneItemStatus) {
      'IN_STOCK' => 'In stock',
      'SOLD' => 'Resold',
      'DAMAGED' => 'Damaged',
      _ => intake.phoneItemStatus ?? '',
    };
    final stockColor = switch (intake.phoneItemStatus) {
      'IN_STOCK' => const Color(0xFF06B6D4),
      'SOLD' => const Color(0xFF22C55E),
      'DAMAGED' => const Color(0xFF94A3B8),
      _ => palette.muted,
    };
    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border, width: 0.6),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    statusColor.withValues(alpha: 0.10),
                    statusColor.withValues(alpha: 0.02),
                  ],
                ),
                border: Border(
                    bottom:
                        BorderSide(color: palette.border, width: 0.5)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 54,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          statusColor,
                          Color.lerp(statusColor, Colors.white, 0.25)!,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(7),
                      boxShadow: [
                        BoxShadow(
                          color: statusColor.withValues(alpha: 0.4),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.smartphone,
                        color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                  '${intake.brand} ${intake.model}',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  )),
                            ),
                            const SizedBox(width: 8),
                            _miniPill(termLabel, termColor),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(Icons.numbers,
                                size: 11, color: palette.muted),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(intake.intakeNo,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.w700,
                                    color: palette.muted,
                                  )),
                            ),
                            const SizedBox(width: 8),
                            Icon(Icons.schedule,
                                size: 11, color: palette.muted),
                            const SizedBox(width: 4),
                            Text(
                                DateFormat('d MMM, h:mm a')
                                    .format(intake.createdAt),
                                style: TextStyle(
                                    fontSize: 11,
                                    color: palette.muted)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _miniPill(statusLabel, statusColor),
                      const SizedBox(height: 4),
                      _miniPill(stockLabel, stockColor),
                    ],
                  ),
                ],
              ),
            ),
            // Body
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Seller
                  Row(
                    children: [
                      Icon(Icons.person_outline,
                          size: 14, color: palette.muted),
                      const SizedBox(width: 6),
                      Text(intake.sellerName,
                          style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(width: 10),
                      Icon(Icons.call_outlined,
                          size: 12, color: palette.muted),
                      const SizedBox(width: 4),
                      Text(intake.sellerPhone,
                          style: TextStyle(
                              fontSize: 12,
                              color: palette.muted,
                              fontWeight: FontWeight.w600)),
                      const Spacer(),
                      if (intake.imei1 != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color:
                                palette.muted.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text('IMEI ${intake.imei1}',
                              style: TextStyle(
                                  fontSize: 10.5,
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w700,
                                  color: palette.muted)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Money row
                  Row(
                    children: [
                      Expanded(
                        child: _moneyTile(
                          context,
                          icon: Icons.handshake_outlined,
                          color: const Color(0xFF6366F1),
                          label: 'Agreed',
                          value: fmt.format(intake.agreedPrice),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _moneyTile(
                          context,
                          icon: Icons.payments_outlined,
                          color: const Color(0xFF22C55E),
                          label: 'Paid',
                          value: fmt.format(intake.amountPaid),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _moneyTile(
                          context,
                          icon: Icons.hourglass_bottom,
                          color: intake.balance > 0.005
                              ? const Color(0xFFEF4444)
                              : const Color(0xFF22C55E),
                          label: 'Balance',
                          value: fmt.format(intake.balance),
                          highlight: intake.balance > 0.005,
                        ),
                      ),
                    ],
                  ),
                  if (canPay &&
                      intake.status == UsedIntakeStatus.open) ...[
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.icon(
                        onPressed: onPay,
                        icon: const Icon(Icons.payments, size: 16),
                        label: const Text('Pay seller'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _moneyTile(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String label,
    required String value,
    bool highlight = false,
  }) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: highlight ? 0.13 : 0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: color.withValues(alpha: highlight ? 0.4 : 0.2),
          width: 0.6,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
            Text(label,
                style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 0.5,
                    fontWeight: FontWeight.w800,
                    color: palette.muted)),
          ]),
          const SizedBox(height: 4),
          Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: color,
                letterSpacing: -0.3,
              )),
        ],
      ),
    );
  }

  Widget _miniPill(String label, Color color) => Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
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

/// ════════════════════════════════════════════════════════════
/// NEW INTAKE DIALOG
/// ════════════════════════════════════════════════════════════
class NewIntakeDialog extends ConsumerStatefulWidget {
  const NewIntakeDialog({super.key});
  @override
  ConsumerState<NewIntakeDialog> createState() =>
      _NewIntakeDialogState();
}

class _NewIntakeDialogState extends ConsumerState<NewIntakeDialog> {
  final _form = GlobalKey<FormState>();
  final _sellerName = TextEditingController();
  final _sellerPhone = TextEditingController();
  final _brand = TextEditingController();
  final _model = TextEditingController();
  final _imei = TextEditingController();
  final _color = TextEditingController();
  final _storage = TextEditingController();
  final _agreedPrice = TextEditingController();
  final _amountNow = TextEditingController(text: '0');
  final _notes = TextEditingController();
  String _condition = 'USED';
  UsedIntakeTerm _term = UsedIntakeTerm.immediateFull;
  String _paymentMode = 'CASH';
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [
      _sellerName,
      _sellerPhone,
      _brand,
      _model,
      _imei,
      _color,
      _storage,
      _agreedPrice,
      _amountNow,
      _notes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  double get _agreed => double.tryParse(_agreedPrice.text) ?? 0;
  double get _payNow {
    if (_term == UsedIntakeTerm.immediateFull) return _agreed;
    if (_term == UsedIntakeTerm.onResale) return 0;
    return (double.tryParse(_amountNow.text) ?? 0).clamp(0, _agreed);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;

    // Ask whether to auto-log this payout as an Expense — only when
    // there is actually cash going out today (PARTIAL or IMMEDIATE_FULL
    // with payNow > 0). For ON_RESALE we skip the prompt.
    bool recordAsExpense = false;
    if (_payNow > 0) {
      final ans = await showLedgerConfirmDialog(
        context,
        kind: LedgerKind.expense,
        amount: _payNow,
        paymentMode: _paymentMode,
        category: 'Used Phone Purchase',
        summary:
            'Paid ${_sellerName.text.trim()} for ${_brand.text.trim()} ${_model.text.trim()}',
      );
      if (ans == null) return; // cashier cancelled — abort save
      recordAsExpense = ans;
    }

    setState(() => _saving = true);
    try {
      await ref.read(usedPhoneApiProvider).create({
        'sellerName': _sellerName.text.trim(),
        'sellerPhone': _sellerPhone.text.trim(),
        'brand': _brand.text.trim(),
        'model': _model.text.trim(),
        if (_imei.text.trim().isNotEmpty) 'imei1': _imei.text.trim(),
        if (_color.text.trim().isNotEmpty) 'color': _color.text.trim(),
        if (_storage.text.trim().isNotEmpty)
          'storageGb': int.tryParse(_storage.text.trim()),
        'condition': _condition,
        'agreedPrice': _agreed,
        'term': _term.wire,
        'amountPaid': _payNow,
        'paymentMode': _paymentMode,
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
        'recordAsExpense': recordAsExpense,
      });
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _payNow > 0
                ? (recordAsExpense
                    ? 'Used phone added · ₹${_payNow.toStringAsFixed(0)} logged as Expense'
                    : 'Used phone added · payment NOT logged as Expense')
                : 'Used phone added to stock',
          ),
        ),
      );
    } on DioException catch (e) {
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Save failed';
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final balance = (_agreed - _payNow).clamp(0, double.infinity);
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 720),
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.fromLTRB(20, 18, 14, 18),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF14B8A6), Color(0xFF0EA5E9)],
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
                      ),
                      child: const Icon(Icons.smartphone,
                          color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Buy used phone',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              )),
                          Text(
                              'Customer is selling their phone — just buy it (no concurrent sale).',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              )),
                        ],
                      ),
                    ),
                    IconButton(
                      icon:
                          const Icon(Icons.close, color: Colors.white),
                      onPressed:
                          _saving ? null : () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              // Body
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _section('Seller'),
                      Row(children: [
                        Expanded(
                          child: TextFormField(
                            controller: _sellerName,
                            decoration: const InputDecoration(
                                labelText: 'Seller name *'),
                            validator: (v) =>
                                (v == null || v.trim().isEmpty)
                                    ? 'Required'
                                    : null,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _sellerPhone,
                            keyboardType: TextInputType.phone,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(12),
                            ],
                            decoration: const InputDecoration(
                                labelText: 'Phone *'),
                            validator: (v) =>
                                (v == null || v.trim().length < 6)
                                    ? 'Enter a valid phone'
                                    : null,
                          ),
                        ),
                      ]),
                      const SizedBox(height: 14),
                      _section('Phone details'),
                      Row(children: [
                        Expanded(
                          child: TextFormField(
                            controller: _brand,
                            decoration: const InputDecoration(
                                labelText: 'Brand *',
                                hintText: 'iPhone / Samsung / Xiaomi'),
                            validator: (v) =>
                                (v == null || v.trim().isEmpty)
                                    ? 'Required'
                                    : null,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _model,
                            decoration: const InputDecoration(
                                labelText: 'Model *',
                                hintText: '15 / S24 / Note 13'),
                            validator: (v) =>
                                (v == null || v.trim().isEmpty)
                                    ? 'Required'
                                    : null,
                          ),
                        ),
                      ]),
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(
                          child: TextFormField(
                            controller: _imei,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(15),
                            ],
                            decoration: const InputDecoration(
                                labelText: 'IMEI'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _color,
                            decoration: const InputDecoration(
                                labelText: 'Color'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _storage,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                                labelText: 'Storage (GB)'),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final c in const [
                            'NEW',
                            'USED',
                            'REFURBISHED'
                          ])
                            ChoiceChip(
                              label: Text(c),
                              selected: _condition == c,
                              onSelected: (_) =>
                                  setState(() => _condition = c),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _section('Money'),
                      TextFormField(
                        controller: _agreedPrice,
                        keyboardType:
                            const TextInputType.numberWithOptions(
                                decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Agreed price (₹) *',
                          hintText: 'What you are buying it for',
                        ),
                        validator: (v) {
                          final n = double.tryParse(v ?? '');
                          if (n == null || n <= 0) return 'Enter price';
                          return null;
                        },
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 12),
                      Text('Payment terms',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: palette.muted,
                              letterSpacing: 0.4)),
                      const SizedBox(height: 6),
                      Column(
                        children: [
                          for (final t in UsedIntakeTerm.values)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => setState(() => _term = t),
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    borderRadius:
                                        BorderRadius.circular(10),
                                    border: Border.all(
                                      color: _term == t
                                          ? VybixColors.primary
                                          : palette.border,
                                      width: _term == t ? 1.4 : 0.7,
                                    ),
                                    color: _term == t
                                        ? VybixColors.primary
                                            .withValues(alpha: 0.06)
                                        : null,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _term == t
                                            ? Icons.radio_button_checked
                                            : Icons.radio_button_off,
                                        size: 18,
                                        color: _term == t
                                            ? VybixColors.primary
                                            : palette.muted,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(t.label,
                                                style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight:
                                                        FontWeight.w800)),
                                            const SizedBox(height: 1),
                                            Text(t.description,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: palette.muted,
                                                )),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (_term == UsedIntakeTerm.partial) ...[
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _amountNow,
                          keyboardType:
                              const TextInputType.numberWithOptions(
                                  decimal: true),
                          decoration: InputDecoration(
                            labelText: 'Pay now (₹)',
                            hintText: 'Less than ${fmt.format(_agreed)}',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ],
                      if (_payNow > 0) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final m in const [
                              'CASH',
                              'UPI',
                              'CARD',
                              'BANK_TRANSFER',
                            ])
                              ChoiceChip(
                                label: Text(m.replaceAll('_', ' ')),
                                selected: _paymentMode == m,
                                onSelected: (_) =>
                                    setState(() => _paymentMode = m),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 14),
                      _section('Notes (optional)'),
                      TextFormField(
                        controller: _notes,
                        maxLines: 2,
                        maxLength: 240,
                        decoration: const InputDecoration(
                          hintText:
                              'e.g. Box + charger included. Light scratches on back.',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Footer summary
              Container(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                decoration: BoxDecoration(
                  color: palette.muted.withValues(alpha: 0.06),
                  border: Border(
                      top: BorderSide(color: palette.border, width: 0.6)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Pay now',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: palette.muted,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.4)),
                          const SizedBox(height: 2),
                          Text(fmt.format(_payNow),
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF22C55E),
                              )),
                        ],
                      ),
                    ),
                    Container(
                        height: 30,
                        width: 1,
                        color: palette.border),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Owe seller',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: palette.muted,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.4)),
                          const SizedBox(height: 2),
                          Text(fmt.format(balance),
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: balance > 0.005
                                    ? const Color(0xFFEF4444)
                                    : const Color(0xFF22C55E),
                              )),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed:
                          _saving ? null : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 6),
                    FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.save, size: 18),
                      label:
                          Text(_saving ? 'Saving…' : 'Buy phone'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(title.toUpperCase(),
            style: TextStyle(
              fontSize: 10,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w800,
              color: context.palette.muted,
            )),
      );
}

/// ════════════════════════════════════════════════════════════
/// RECORD PAYMENT DIALOG
/// ════════════════════════════════════════════════════════════
class RecordPaymentDialog extends ConsumerStatefulWidget {
  final UsedPhoneIntake intake;
  const RecordPaymentDialog({super.key, required this.intake});
  @override
  ConsumerState<RecordPaymentDialog> createState() =>
      _RecordPaymentDialogState();
}

class _RecordPaymentDialogState
    extends ConsumerState<RecordPaymentDialog> {
  late final _amount =
      TextEditingController(text: widget.intake.balance.toStringAsFixed(0));
  final _ref = TextEditingController();
  final _notes = TextEditingController();
  String _mode = 'CASH';
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    _ref.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amount.text) ?? 0;
    if (amount <= 0) return;
    final ans = await showLedgerConfirmDialog(
      context,
      kind: LedgerKind.expense,
      amount: amount,
      paymentMode: _mode,
      category: 'Used Phone Purchase',
      summary:
          'Follow-up payout to ${widget.intake.sellerName} for ${widget.intake.brand} ${widget.intake.model}',
    );
    if (ans == null) return;
    setState(() => _saving = true);
    try {
      await ref.read(usedPhoneApiProvider).recordPayment(widget.intake.id, {
        'amount': amount,
        'mode': _mode,
        if (_ref.text.trim().isNotEmpty) 'reference': _ref.text.trim(),
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
        'recordAsExpense': ans,
      });
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ans
              ? 'Payment recorded · logged as Expense'
              : 'Payment recorded'),
        ),
      );
    } on DioException catch (e) {
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Failed to record payment';
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    return AlertDialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Pay seller'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.muted.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${widget.intake.brand} ${widget.intake.model}',
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(
                    'Seller: ${widget.intake.sellerName} (${widget.intake.sellerPhone})',
                    style:
                        TextStyle(fontSize: 12, color: palette.muted),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _kv('Agreed', fmt.format(widget.intake.agreedPrice)),
                      const SizedBox(width: 14),
                      _kv('Paid', fmt.format(widget.intake.amountPaid)),
                      const SizedBox(width: 14),
                      _kv('Balance', fmt.format(widget.intake.balance),
                          color: const Color(0xFFEF4444)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _amount,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount (₹)',
                prefixText: '₹ ',
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                for (final m in const [
                  'CASH',
                  'UPI',
                  'CARD',
                  'BANK_TRANSFER',
                ])
                  ChoiceChip(
                    label: Text(m.replaceAll('_', ' ')),
                    selected: _mode == m,
                    onSelected: (_) => setState(() => _mode = m),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _ref,
              decoration: const InputDecoration(
                labelText: 'Reference (UPI txn / cheque no)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notes,
              maxLines: 2,
              maxLength: 200,
              decoration: const InputDecoration(labelText: 'Notes'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.save, size: 16),
          label: Text(_saving ? 'Saving…' : 'Record'),
        ),
      ],
    );
  }

  Widget _kv(String label, String value, {Color? color}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 9.5,
                  letterSpacing: 0.5,
                  fontWeight: FontWeight.w700,
                  color: context.palette.muted)),
          Text(value,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: color)),
        ],
      );
}
