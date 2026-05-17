import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../app/active_branch.dart';
import '../billing/billing_subscription_api.dart' as billing;
import '../billing/plan_lock_chip.dart';
import 'branches_api.dart';

class BranchesScreen extends ConsumerWidget {
  const BranchesScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final async = ref.watch(branchesListProvider);
    final active = ref.watch(activeBranchProvider);
    final multiBranchUnlocked =
        isPlanAtLeast(ref, billing.ShopPlan.enterprise);
    return Container(
      color: palette.bg,
      child: RefreshIndicator(
        onRefresh: () async => ref.invalidate(branchesListProvider),
        child: ListView(
          padding: const EdgeInsets.all(24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (active != null) ...[
              _ActiveBranchBanner(active: active),
              const SizedBox(height: 16),
            ],
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Branches',
                          style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(
                        'Multiple locations under your shop. Track staff, sales and stock per branch.',
                        style: TextStyle(
                            fontSize: 13, color: palette.muted),
                      ),
                    ],
                  ),
                ),
                if (!multiBranchUnlocked) ...[
                  const PlanLockChip(requiredPlan: 'Enterprise'),
                  const SizedBox(width: 8),
                ],
                FilledButton.icon(
                  onPressed: !multiBranchUnlocked
                      ? null
                      : () async {
                          await showDialog<void>(
                            context: context,
                            barrierDismissible: false,
                            builder: (_) => const _BranchFormDialog(),
                          );
                          ref.invalidate(branchesListProvider);
                        },
                  icon: const Icon(Icons.add_business, size: 18),
                  label: const Text('Add branch'),
                ),
              ],
            ),
            const SizedBox(height: 20),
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
                return Column(
                  children: [
                    _SummaryStrip(branches: rows),
                    const SizedBox(height: 16),
                    if (rows.isEmpty)
                      Card(
                        child: Padding(
                          padding:
                              const EdgeInsets.symmetric(vertical: 48),
                          child: Center(
                            child: Column(
                              children: [
                                Icon(Icons.account_tree_outlined,
                                    size: 40, color: palette.muted),
                                const SizedBox(height: 10),
                                Text('No branches yet',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: palette.muted,
                                    )),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      for (final b in rows) ...[
                        _BranchCard(branch: b),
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

/// Yellow alert strip that tells the owner / manager they're currently
/// "inside" a specific branch — every read/write on the rest of the app
/// is being scoped to this branch via the X-Active-Branch header until
/// they hit "Exit branch session".
class _ActiveBranchBanner extends ConsumerWidget {
  final ActiveBranch active;
  const _ActiveBranchBanner({required this.active});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF59E0B), Color(0xFFEF4444)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.travel_explore,
              color: Colors.white, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Branch session active',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    )),
                Text(
                  '${active.name} (${active.code}) — every screen is filtered to this branch.',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: () async {
              await ref.read(activeBranchProvider.notifier).exit();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Exited branch session')),
              );
            },
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            icon: const Icon(Icons.logout, size: 16),
            label: const Text('Exit branch'),
          ),
        ],
      ),
    );
  }
}

class _SummaryStrip extends StatelessWidget {
  final List<Branch> branches;
  const _SummaryStrip({required this.branches});
  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    int active = branches.where((b) => b.active).length;
    int inactive = branches.length - active;
    double salesThisMonth = 0;
    int staff = 0;
    int units = 0;
    for (final b in branches) {
      if (b.stats != null) {
        salesThisMonth += b.stats!.salesThisMonth;
        staff += b.stats!.userCount;
        units += b.stats!.phoneUnitsInStock + b.stats!.accessoriesUnits;
      }
    }
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            VybixColors.primary,
            Color(0xFF7C3AED),
            VybixColors.accent,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: VybixColors.primary.withValues(alpha: 0.3),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth > 560;
        final cells = [
          _cell(Icons.account_tree, 'Branches',
              '${branches.length}',
              '$active active${inactive > 0 ? " · $inactive off" : ""}'),
          _cell(Icons.people_alt_outlined, 'Team', '$staff',
              'active staff'),
          _cell(Icons.inventory_2_outlined, 'Units in stock',
              '$units', ''),
          _cell(Icons.currency_rupee, 'This month',
              fmt.format(salesThisMonth), 'in sales'),
        ];
        if (wide) {
          return Row(
            children: [
              for (int i = 0; i < cells.length; i++) ...[
                Expanded(child: cells[i]),
                if (i < cells.length - 1)
                  Container(
                    width: 1,
                    height: 46,
                    color: Colors.white.withValues(alpha: 0.2),
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                  ),
              ],
            ],
          );
        }
        return Column(
          children: [
            Row(children: [
              Expanded(child: cells[0]),
              Expanded(child: cells[1]),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: cells[2]),
              Expanded(child: cells[3]),
            ]),
          ],
        );
      }),
    );
  }

  Widget _cell(IconData icon, String label, String value, String sub) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, color: Colors.white, size: 16),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  )),
              const SizedBox(height: 3),
              Text(value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                  overflow: TextOverflow.ellipsis),
              if (sub.isNotEmpty)
                Text(sub,
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 10.5)),
            ],
          ),
        ),
      ],
    );
  }
}

class _BranchCard extends ConsumerWidget {
  final Branch branch;
  const _BranchCard({required this.branch});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final s = branch.stats;
    final accent = branch.isMain
        ? const Color(0xFFF59E0B)
        : (branch.active
            ? VybixColors.primary
            : const Color(0xFF9CA3AF));

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: branch.active
            ? () async {
                await ref.read(activeBranchProvider.notifier).enter(
                      ActiveBranch(
                        id: branch.id,
                        name: branch.name,
                        code: branch.code,
                      ),
                    );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content:
                        Text('Now working in ${branch.name} (${branch.code})'),
                    backgroundColor: VybixColors.primary,
                  ),
                );
                // Pop to dashboard so the user sees branch-scoped data
                // immediately. The router on / will respect the active
                // branch via the X-Active-Branch header.
                Navigator.of(context).maybePop();
              }
            : null,
        child: Column(
        children: [
          // Top colored strip for main branch
          if (branch.isMain)
            Container(
              height: 6,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFF59E0B), Color(0xFFEF4444)],
                ),
                borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(15)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        gradient: branch.isMain
                            ? const LinearGradient(colors: [
                                Color(0xFFF59E0B),
                                Color(0xFFEF4444),
                              ])
                            : null,
                        color: branch.isMain
                            ? null
                            : accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        Icons.storefront,
                        color: branch.isMain ? Colors.white : accent,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(branch.name,
                                    style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800),
                                    overflow: TextOverflow.ellipsis),
                              ),
                              const SizedBox(width: 8),
                              if (branch.isMain)
                                _badge('Main', Icons.star,
                                    const Color(0xFFF59E0B)),
                              if (!branch.active) ...[
                                const SizedBox(width: 6),
                                _badge('Disabled', Icons.block,
                                    const Color(0xFFEF4444)),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: palette.surface2,
                                  borderRadius:
                                      BorderRadius.circular(4),
                                ),
                                child: Text(branch.code,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      fontFamily: 'monospace',
                                      letterSpacing: 0.5,
                                    )),
                              ),
                              if (branch.phone != null) ...[
                                const SizedBox(width: 8),
                                Icon(Icons.phone_outlined,
                                    size: 12, color: palette.muted),
                                const SizedBox(width: 3),
                                Text(branch.phone!,
                                    style: TextStyle(
                                        fontSize: 11.5,
                                        color: palette.muted)),
                              ],
                            ],
                          ),
                          if (branch.address != null &&
                              branch.address!.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Icon(Icons.place_outlined,
                                    size: 12, color: palette.muted),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(branch.address!,
                                      style: TextStyle(
                                          fontSize: 11.5,
                                          color: palette.muted),
                                      overflow: TextOverflow.ellipsis),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_vert, color: palette.muted),
                      onSelected: (v) async {
                        if (v == 'edit') {
                          await showDialog<void>(
                            context: context,
                            barrierDismissible: false,
                            builder: (_) =>
                                _BranchFormDialog(existing: branch),
                          );
                          ref.invalidate(branchesListProvider);
                        } else if (v == 'main') {
                          try {
                            await ref
                                .read(branchesApiProvider)
                                .setMain(branch.id);
                            ref.invalidate(branchesListProvider);
                          } on DioException catch (e) {
                            if (!context.mounted) return;
                            _showErr(context, e);
                          }
                        } else if (v == 'toggle') {
                          try {
                            await ref
                                .read(branchesApiProvider)
                                .update(branch.id,
                                    {'active': !branch.active});
                            ref.invalidate(branchesListProvider);
                          } on DioException catch (e) {
                            if (!context.mounted) return;
                            _showErr(context, e);
                          }
                        } else if (v == 'delete') {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (_) => AlertDialog(
                              title:
                                  Text('Delete "${branch.name}"?'),
                              content: const Text(
                                  'This cannot be undone. Works only if the branch has no staff, invoices, or stock.'),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: () =>
                                      Navigator.pop(context, true),
                                  style: FilledButton.styleFrom(
                                    backgroundColor:
                                        const Color(0xFFEF4444),
                                  ),
                                  child: const Text('Delete'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            try {
                              await ref
                                  .read(branchesApiProvider)
                                  .delete(branch.id);
                              ref.invalidate(branchesListProvider);
                            } on DioException catch (e) {
                              if (!context.mounted) return;
                              _showErr(context, e);
                            }
                          }
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'edit',
                          child: Row(children: [
                            Icon(Icons.edit, size: 16),
                            SizedBox(width: 8),
                            Text('Edit'),
                          ]),
                        ),
                        if (!branch.isMain && branch.active)
                          const PopupMenuItem(
                            value: 'main',
                            child: Row(children: [
                              Icon(Icons.star,
                                  color: Color(0xFFF59E0B), size: 16),
                              SizedBox(width: 8),
                              Text('Set as main'),
                            ]),
                          ),
                        PopupMenuItem(
                          value: 'toggle',
                          child: Row(children: [
                            Icon(
                                branch.active
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                size: 16),
                            const SizedBox(width: 8),
                            Text(branch.active ? 'Disable' : 'Enable'),
                          ]),
                        ),
                        if (!branch.isMain)
                          const PopupMenuItem(
                            value: 'delete',
                            child: Row(children: [
                              Icon(Icons.delete_outline,
                                  color: Color(0xFFEF4444), size: 16),
                              SizedBox(width: 8),
                              Text('Delete'),
                            ]),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Divider(color: palette.border, height: 1),
                const SizedBox(height: 14),
                if (s == null)
                  Text('—',
                      style: TextStyle(color: palette.muted))
                else
                  LayoutBuilder(builder: (context, c) {
                    final wide = c.maxWidth > 560;
                    final stats = [
                      _stat(context, 'Staff', '${s.userCount}',
                          Icons.people_alt_outlined,
                          VybixColors.primary),
                      _stat(
                        context,
                        'This month',
                        fmt.format(s.salesThisMonth),
                        Icons.trending_up,
                        const Color(0xFF22C55E),
                        sub: '${s.invoicesThisMonth} bills',
                      ),
                      _stat(
                        context,
                        'Phones in stock',
                        '${s.phoneUnitsInStock}',
                        Icons.smartphone,
                        const Color(0xFF06B6D4),
                      ),
                      _stat(
                        context,
                        'Accessories',
                        '${s.accessoriesUnits}',
                        Icons.cable,
                        const Color(0xFFF59E0B),
                      ),
                    ];
                    if (wide) {
                      return Row(
                        children: [
                          for (int i = 0; i < stats.length; i++) ...[
                            Expanded(child: stats[i]),
                            if (i < stats.length - 1)
                              const SizedBox(width: 10),
                          ],
                        ],
                      );
                    }
                    return Column(
                      children: [
                        Row(children: [
                          Expanded(child: stats[0]),
                          const SizedBox(width: 10),
                          Expanded(child: stats[1]),
                        ]),
                        const SizedBox(height: 10),
                        Row(children: [
                          Expanded(child: stats[2]),
                          const SizedBox(width: 10),
                          Expanded(child: stats[3]),
                        ]),
                      ],
                    );
                  }),
                if (branch.admins.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final a in branch.admins)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: VybixColors.primary.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: VybixColors.primary.withValues(alpha: 0.25),
                              width: 0.6,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.person,
                                  size: 11,
                                  color: VybixColors.primary),
                              const SizedBox(width: 4),
                              Text(
                                '${a.name} · ${a.role}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: VybixColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Icon(Icons.touch_app,
                        size: 13, color: palette.muted),
                    const SizedBox(width: 4),
                    Text(
                      branch.active
                          ? 'Tap card to enter this branch'
                          : 'Disabled — re-enable to enter',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: palette.muted),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        ),
      ),
    );
  }

  Widget _badge(String text, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 3),
          Text(text,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: color,
                letterSpacing: 0.3,
              )),
        ],
      ),
    );
  }

  Widget _stat(
    BuildContext context,
    String label,
    String value,
    IconData icon,
    Color color, {
    String? sub,
  }) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.surface2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 5),
              Expanded(
                child: Text(label,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: palette.muted,
                      letterSpacing: 0.3,
                    ),
                    overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(value,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
              ),
              overflow: TextOverflow.ellipsis),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(sub,
                style: TextStyle(
                    fontSize: 10.5, color: palette.muted)),
          ],
        ],
      ),
    );
  }

  void _showErr(BuildContext context, DioException e) {
    final msg = (e.response?.data is Map &&
            (e.response!.data['message'] is String))
        ? e.response!.data['message'] as String
        : 'Action failed';
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    }
  }
}

/// ─── Branch form dialog ────────────────────────────────────
class _BranchFormDialog extends ConsumerStatefulWidget {
  final Branch? existing;
  const _BranchFormDialog({this.existing});
  @override
  ConsumerState<_BranchFormDialog> createState() =>
      _BranchFormDialogState();
}

class _BranchFormDialogState extends ConsumerState<_BranchFormDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _code = TextEditingController(text: widget.existing?.code);
  late final _address =
      TextEditingController(text: widget.existing?.address);
  late final _phone = TextEditingController(text: widget.existing?.phone);
  late bool _isMain = widget.existing?.isMain ?? false;
  bool _loading = false;

  // ── Optional "create login for this branch" section (create-mode only)
  bool _createLogin = false;
  final _adminName = TextEditingController();
  final _adminPhone = TextEditingController();
  final _adminEmail = TextEditingController();
  final _adminPassword = TextEditingController();
  bool _showPassword = false;

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _address.dispose();
    _phone.dispose();
    _adminName.dispose();
    _adminPhone.dispose();
    _adminEmail.dispose();
    _adminPassword.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      if (widget.existing == null) {
        Map<String, dynamic>? admin;
        if (_createLogin) {
          admin = {
            'name': _adminName.text.trim(),
            'phone': _adminPhone.text.trim(),
            'password': _adminPassword.text,
            if (_adminEmail.text.trim().isNotEmpty)
              'email': _adminEmail.text.trim(),
          };
        }
        await ref.read(branchesApiProvider).create({
          'name': _name.text.trim(),
          'code': _code.text.trim(),
          if (_address.text.trim().isNotEmpty)
            'address': _address.text.trim(),
          if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
          'isMain': _isMain,
          'admin': ?admin,
        });
      } else {
        await ref.read(branchesApiProvider).update(
          widget.existing!.id,
          {
            'name': _name.text.trim(),
            'code': _code.text.trim(),
            'address':
                _address.text.trim().isEmpty ? null : _address.text.trim(),
            'phone':
                _phone.text.trim().isEmpty ? null : _phone.text.trim(),
          },
        );
        // Also set as main if toggled on and wasn't before
        if (_isMain && !widget.existing!.isMain) {
          await ref
              .read(branchesApiProvider)
              .setMain(widget.existing!.id);
        }
      }
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(widget.existing == null
                ? 'Branch added'
                : 'Branch updated')),
      );
    } on DioException catch (e) {
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Save failed';
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _suggestCode() {
    final n = _name.text.trim().toUpperCase();
    if (n.isEmpty) return '';
    final prefix = n.length >= 3 ? n.substring(0, 3) : n;
    return '${prefix}01';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isEdit = widget.existing != null;
    return Dialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.storefront, size: 20),
                      const SizedBox(width: 8),
                      Text(isEdit ? 'Edit branch' : 'Add branch',
                          style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800)),
                      const Spacer(),
                      IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close, size: 20)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _label('Branch name *'),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _name,
                    validator: (v) =>
                        (v == null || v.trim().length < 2)
                            ? 'Required'
                            : null,
                    decoration: const InputDecoration(
                      hintText: 'e.g. Kochi Main, Thrissur Branch',
                    ),
                  ),
                  const SizedBox(height: 12),
                  _label('Branch code *'),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _code,
                    textCapitalization: TextCapitalization.characters,
                    validator: (v) =>
                        (v == null || v.trim().length < 2)
                            ? 'Required'
                            : null,
                    decoration: InputDecoration(
                      hintText: 'e.g. KCH01',
                      suffixIcon: IconButton(
                        tooltip: 'Suggest',
                        icon: const Icon(Icons.auto_awesome, size: 18),
                        onPressed: () {
                          setState(() {
                            _code.text = _suggestCode();
                          });
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _label('Phone'),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(15),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _label('Address'),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _address,
                    maxLines: 2,
                  ),
                  const SizedBox(height: 14),
                  Container(
                    decoration: BoxDecoration(
                      color: palette.surface2,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: palette.border),
                    ),
                    child: SwitchListTile(
                      value: _isMain,
                      onChanged: (v) => setState(() => _isMain = v),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12),
                      title: const Text('Main branch',
                          style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700)),
                      subtitle: Text(
                        _isMain
                            ? 'This will become the primary branch. Other branches will be demoted.'
                            : 'Mark the primary branch for your shop. Only one can be main.',
                        style: TextStyle(
                            fontSize: 11.5, color: palette.muted),
                      ),
                    ),
                  ),
                  if (!isEdit) ...[
                    const SizedBox(height: 12),
                    Container(
                      decoration: BoxDecoration(
                        color: palette.surface2,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: palette.border),
                      ),
                      child: Column(
                        children: [
                          SwitchListTile(
                            value: _createLogin,
                            onChanged: (v) =>
                                setState(() => _createLogin = v),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12),
                            title: Row(
                              children: const [
                                Icon(Icons.lock_outline, size: 16),
                                SizedBox(width: 6),
                                Text('Create a login for this branch',
                                    style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700)),
                              ],
                            ),
                            subtitle: Text(
                              _createLogin
                                  ? 'A Branch Manager account will be created. They can log in and only see this branch.'
                                  : 'Skip if you only want to add the branch now and create staff accounts later from Staff.',
                              style: TextStyle(
                                  fontSize: 11.5, color: palette.muted),
                            ),
                          ),
                          if (_createLogin) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                  14, 0, 14, 14),
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  _label('Manager name *'),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: _adminName,
                                    validator: (v) => _createLogin &&
                                            (v == null ||
                                                v.trim().length < 2)
                                        ? 'Required'
                                        : null,
                                    decoration: const InputDecoration(
                                      hintText: 'e.g. Rahul Menon',
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  _label('Login phone *'),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: _adminPhone,
                                    keyboardType: TextInputType.phone,
                                    inputFormatters: [
                                      FilteringTextInputFormatter
                                          .digitsOnly,
                                      LengthLimitingTextInputFormatter(15),
                                    ],
                                    validator: (v) => _createLogin &&
                                            (v == null ||
                                                v.trim().length < 6)
                                        ? 'Enter a valid phone'
                                        : null,
                                    decoration: const InputDecoration(
                                      hintText:
                                          'Used to sign in to this branch',
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  _label('Email (optional)'),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: _adminEmail,
                                    keyboardType:
                                        TextInputType.emailAddress,
                                  ),
                                  const SizedBox(height: 10),
                                  _label('Password *'),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: _adminPassword,
                                    obscureText: !_showPassword,
                                    validator: (v) => _createLogin &&
                                            (v == null || v.length < 8)
                                        ? 'Min 8 characters'
                                        : null,
                                    decoration: InputDecoration(
                                      hintText: 'At least 8 characters',
                                      suffixIcon: IconButton(
                                        icon: Icon(
                                          _showPassword
                                              ? Icons.visibility_off
                                              : Icons.visibility,
                                          size: 18,
                                        ),
                                        onPressed: () => setState(
                                            () => _showPassword =
                                                !_showPassword),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'You can change or add more staff later from the Staff screen.',
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: palette.muted,
                                        fontStyle: FontStyle.italic),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: _loading ? null : _submit,
                      icon: _loading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.check),
                      label: Text(_loading
                          ? 'Saving…'
                          : (isEdit ? 'Save changes' : 'Add branch')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(String t) => Text(t,
      style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: context.palette.muted));
}
