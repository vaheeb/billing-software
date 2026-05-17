import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../auth/auth_controller.dart';
import 'leaves_api.dart';

class LeavesScreen extends ConsumerWidget {
  const LeavesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final canApprove = auth is AuthSignedIn &&
        auth.user.permissions.contains('leave.approve');
    final canRequest = auth is AuthSignedIn &&
        auth.user.permissions.contains('leave.request');

    return DefaultTabController(
      length: canApprove ? 2 : 1,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Leave Requests',
                          style: TextStyle(
                              fontSize: 24, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(
                        canApprove
                            ? 'Approve or reject leave requests from your staff.'
                            : 'Request leave and see the status of your requests.',
                        style: TextStyle(
                            fontSize: 13, color: context.palette.muted),
                      ),
                    ],
                  ),
                ),
                if (canRequest)
                  FilledButton.icon(
                    onPressed: () => _openRequestDialog(context, ref),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Request leave'),
                  ),
              ],
            ),
          ),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              const Tab(text: 'My requests'),
              if (canApprove) const Tab(text: 'All (approve)'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                const _MyLeavesTab(),
                if (canApprove) const _OwnerLeavesTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MyLeavesTab extends ConsumerWidget {
  const _MyLeavesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myLeavesProvider);
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(myLeavesProvider),
      child: async.when(
        loading: () => const Center(
          child: CircularProgressIndicator(
              strokeWidth: 2, color: VybixColors.primary),
        ),
        error: (e, _) => Center(child: Text('$e')),
        data: (rows) => rows.isEmpty
            ? _Empty(
                icon: Icons.beach_access_outlined,
                text: 'No leave requests yet.')
            : ListView.builder(
                padding: const EdgeInsets.all(24),
                itemCount: rows.length,
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _LeaveCard(
                    leave: rows[i],
                    canCancel: rows[i].status == 'PENDING',
                    onCancel: () async {
                      await ref.read(leavesApiProvider).cancel(rows[i].id);
                      ref.invalidate(myLeavesProvider);
                    },
                  ),
                ),
              ),
      ),
    );
  }
}

class _OwnerLeavesTab extends ConsumerStatefulWidget {
  const _OwnerLeavesTab();
  @override
  ConsumerState<_OwnerLeavesTab> createState() => _OwnerLeavesTabState();
}

class _OwnerLeavesTabState extends ConsumerState<_OwnerLeavesTab> {
  String _filter = 'PENDING';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(allLeavesProvider(_filter));
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(allLeavesProvider(_filter)),
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final f in const [
                ('PENDING', 'Pending'),
                ('APPROVED', 'Approved'),
                ('REJECTED', 'Rejected'),
                ('ALL', 'All'),
              ])
                ChoiceChip(
                  label: Text(f.$2),
                  selected: _filter == f.$1,
                  onSelected: (_) => setState(() => _filter = f.$1),
                  selectedColor:
                      VybixColors.primary.withValues(alpha: 0.15),
                ),
            ],
          ),
          const SizedBox(height: 14),
          async.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: VybixColors.primary)),
            ),
            error: (e, _) => Text('$e'),
            data: (rows) {
              if (rows.isEmpty) {
                return _Empty(
                  icon: Icons.inbox_outlined,
                  text: 'No requests in this filter.',
                );
              }
              return Column(
                children: [
                  for (final r in rows) ...[
                    _LeaveCard(
                      leave: r,
                      showUser: true,
                      canApprove: r.status == 'PENDING',
                      onApprove: () => _review(r.id, 'APPROVED'),
                      onReject: () => _review(r.id, 'REJECTED'),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _review(String id, String status) async {
    final note = await _askNote(status);
    try {
      await ref.read(leavesApiProvider).review(id, status: status, note: note);
      ref.invalidate(allLeavesProvider);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<String?> _askNote(String status) async {
    final ctrl = TextEditingController();
    return showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(status == 'APPROVED' ? 'Approve leave?' : 'Reject leave?'),
        content: TextField(
          controller: ctrl,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Optional note to staff',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, null),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: Text(status == 'APPROVED' ? 'Approve' : 'Reject'),
          ),
        ],
      ),
    );
  }
}

class _LeaveCard extends StatelessWidget {
  final LeaveRequest leave;
  final bool showUser;
  final bool canApprove;
  final bool canCancel;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;
  final VoidCallback? onCancel;

  const _LeaveCard({
    required this.leave,
    this.showUser = false,
    this.canApprove = false,
    this.canCancel = false,
    this.onApprove,
    this.onReject,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _TypeBadge(type: leave.leaveType),
                const SizedBox(width: 8),
                _StatusBadge(status: leave.status),
                const Spacer(),
                Text('${leave.days} day${leave.days == 1 ? '' : 's'}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: palette.muted,
                    )),
              ],
            ),
            const SizedBox(height: 10),
            if (showUser && leave.userName != null) ...[
              Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor:
                        VybixColors.primary.withValues(alpha: 0.15),
                    child: Text(
                      leave.userName!.substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        color: VybixColors.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(leave.userName!,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 13)),
                  if (leave.userPhone != null) ...[
                    const SizedBox(width: 6),
                    Text('· ${leave.userPhone}',
                        style: TextStyle(
                            fontSize: 12, color: palette.muted)),
                  ],
                ],
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                Icon(Icons.calendar_today_outlined,
                    size: 14, color: palette.muted),
                const SizedBox(width: 6),
                Text(
                  '${DateFormat('d MMM yyyy').format(leave.startDate)} → ${DateFormat('d MMM yyyy').format(leave.endDate)}',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(leave.reason,
                style:
                    TextStyle(fontSize: 13, color: palette.muted, height: 1.4)),
            if (leave.reviewerName != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: palette.surface2,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Reviewed by ${leave.reviewerName} · ${leave.reviewedAt != null ? DateFormat('d MMM, HH:mm').format(leave.reviewedAt!) : ""}',
                      style: TextStyle(
                          fontSize: 11.5,
                          color: palette.muted,
                          fontWeight: FontWeight.w600),
                    ),
                    if (leave.reviewNote != null &&
                        leave.reviewNote!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(leave.reviewNote!,
                          style: const TextStyle(fontSize: 12.5)),
                    ],
                  ],
                ),
              ),
            ],
            if (canApprove || canCancel) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  if (canApprove) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onReject,
                        icon: const Icon(Icons.close, size: 16),
                        label: const Text('Reject'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFEF4444),
                          side: const BorderSide(color: Color(0xFFEF4444)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: onApprove,
                        icon: const Icon(Icons.check, size: 16),
                        label: const Text('Approve'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF22C55E),
                        ),
                      ),
                    ),
                  ],
                  if (canCancel)
                    OutlinedButton.icon(
                      onPressed: onCancel,
                      icon: const Icon(Icons.cancel_outlined, size: 16),
                      label: const Text('Cancel request'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TypeBadge extends StatelessWidget {
  final String type;
  const _TypeBadge({required this.type});
  @override
  Widget build(BuildContext context) {
    final label = switch (type) {
      'CASUAL' => 'Casual',
      'SICK' => 'Sick',
      'HALF_DAY' => 'Half day',
      'UNPAID' => 'Unpaid',
      'EMERGENCY' => 'Emergency',
      _ => 'Other',
    };
    final color = switch (type) {
      'SICK' => const Color(0xFFEF4444),
      'EMERGENCY' => const Color(0xFFF59E0B),
      'UNPAID' => const Color(0xFF9CA3AF),
      _ => VybixColors.primary,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 11,
              color: color,
              fontWeight: FontWeight.w700)),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String status;
  const _StatusBadge({required this.status});
  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'APPROVED' => ('Approved', const Color(0xFF22C55E)),
      'REJECTED' => ('Rejected', const Color(0xFFEF4444)),
      'CANCELLED' => ('Cancelled', const Color(0xFF9CA3AF)),
      _ => ('Pending', const Color(0xFFF59E0B)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 11,
              color: color,
              fontWeight: FontWeight.w700)),
    );
  }
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Empty({required this.icon, required this.text});
  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 60),
          child: Column(
            children: [
              Icon(icon, size: 40, color: context.palette.muted),
              const SizedBox(height: 10),
              Text(text,
                  style: TextStyle(color: context.palette.muted)),
            ],
          ),
        ),
      ],
    );
  }
}

/// ─── Request leave dialog ───────────────────────────────────────
Future<void> _openRequestDialog(BuildContext context, WidgetRef ref) async {
  await showDialog<void>(
    context: context,
    builder: (_) => const _RequestDialog(),
  );
  ref.invalidate(myLeavesProvider);
  ref.invalidate(allLeavesProvider);
}

class _RequestDialog extends ConsumerStatefulWidget {
  const _RequestDialog();
  @override
  ConsumerState<_RequestDialog> createState() => _RequestDialogState();
}

class _RequestDialogState extends ConsumerState<_RequestDialog> {
  String _type = 'CASUAL';
  DateTime? _start;
  DateTime? _end;
  final _reason = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_start == null || _end == null || _reason.text.trim().length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pick dates and enter a reason')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(leavesApiProvider).create(CreateLeaveRequest(
            leaveType: _type,
            startDate: _start!,
            endDate: _end!,
            reason: _reason.text.trim(),
          ));
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Leave requested')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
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
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.event_available, size: 20),
                  const SizedBox(width: 8),
                  const Text('Request leave',
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text('Leave type',
                  style: TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in const [
                    ('CASUAL', 'Casual'),
                    ('SICK', 'Sick'),
                    ('HALF_DAY', 'Half day'),
                    ('UNPAID', 'Unpaid'),
                    ('EMERGENCY', 'Emergency'),
                    ('OTHER', 'Other'),
                  ])
                    ChoiceChip(
                      label: Text(t.$2),
                      selected: _type == t.$1,
                      onSelected: (_) => setState(() => _type = t.$1),
                      selectedColor:
                          VybixColors.primary.withValues(alpha: 0.15),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _DateField(
                      label: 'From',
                      value: _start,
                      onPick: (d) => setState(() => _start = d),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _DateField(
                      label: 'To',
                      value: _end,
                      onPick: (d) => setState(() => _end = d),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text('Reason',
                  style: TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              TextField(
                controller: _reason,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: "Why do you need this leave?",
                ),
              ),
              const SizedBox(height: 16),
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
                      : const Icon(Icons.send),
                  label: Text(_loading ? 'Submitting…' : 'Submit request'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onPick;
  const _DateField(
      {required this.label, required this.value, required this.onPick});
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 12.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        InkWell(
          onTap: () async {
            final d = await showDatePicker(
              context: context,
              initialDate: value ?? DateTime.now(),
              firstDate: DateTime.now()
                  .subtract(const Duration(days: 30)),
              lastDate:
                  DateTime.now().add(const Duration(days: 365)),
            );
            if (d != null) onPick(d);
          },
          child: InputDecorator(
            decoration: const InputDecoration(
              suffixIcon: Icon(Icons.calendar_today, size: 18),
            ),
            child: Text(
              value == null
                  ? 'Pick a date'
                  : DateFormat('d MMM yyyy').format(value!),
              style: TextStyle(
                color: value == null ? context.palette.muted : null,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
