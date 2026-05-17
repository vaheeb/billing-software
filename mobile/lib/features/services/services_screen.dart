import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../auth/auth_controller.dart';
import '../billing/billing_subscription_api.dart' as billing;
import '../billing/plan_lock_chip.dart';
import 'services_api.dart';

const _statusFlow = [
  ('RECEIVED', 'Received'),
  ('IN_DIAGNOSIS', 'Diagnosing'),
  ('WAITING_FOR_PARTS', 'Waiting parts'),
  ('IN_REPAIR', 'In repair'),
  ('READY_FOR_PICKUP', 'Ready'),
  ('DELIVERED', 'Delivered'),
  ('CANCELLED', 'Cancelled'),
];

Color _statusColor(String s) {
  return switch (s) {
    'RECEIVED' => const Color(0xFF6366F1),
    'IN_DIAGNOSIS' => const Color(0xFF06B6D4),
    'WAITING_FOR_PARTS' => const Color(0xFFF59E0B),
    'IN_REPAIR' => const Color(0xFF8B5CF6),
    'READY_FOR_PICKUP' => const Color(0xFF22C55E),
    'DELIVERED' => const Color(0xFF10B981),
    'CANCELLED' => const Color(0xFFEF4444),
    _ => const Color(0xFF9CA3AF),
  };
}

String _statusLabel(String s) {
  for (final sf in _statusFlow) {
    if (sf.$1 == s) return sf.$2;
  }
  return s;
}

IconData _deviceIcon(String t) {
  return switch (t) {
    'PHONE' => Icons.smartphone,
    'LAPTOP' => Icons.laptop_mac,
    'DESKTOP' => Icons.desktop_windows,
    'TABLET' => Icons.tablet_mac,
    'PRINTER' => Icons.print,
    _ => Icons.devices_other,
  };
}

class ServicesScreen extends ConsumerStatefulWidget {
  const ServicesScreen({super.key});
  @override
  ConsumerState<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends ConsumerState<ServicesScreen> {
  String _status = 'ALL';
  String? _search;

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final canCreate = auth is AuthSignedIn &&
        auth.user.permissions.contains('service.create');
    final canEdit = auth is AuthSignedIn &&
        auth.user.permissions.contains('service.edit');

    final q = ServicesQuery(status: _status, search: _search);
    final async = ref.watch(servicesListProvider(q));

    final unlocked = isPlanAtLeast(ref, billing.ShopPlan.business);
    return PlanGateOverlay(
      isLocked: !unlocked,
      requiredPlan: 'Business',
      child: RefreshIndicator(
      onRefresh: () async => ref.invalidate(servicesListProvider(q)),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Service & Repair',
                          style: TextStyle(
                              fontSize: 24, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(
                        'Devices received for repair. Track issue, diagnosis, and return time.',
                        style: TextStyle(
                            fontSize: 13, color: context.palette.muted),
                      ),
                    ],
                  ),
                ),
                if (canCreate)
                  FilledButton.icon(
                    onPressed: () async {
                      await _openNewJobDialog(context, ref);
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('New job'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _Filters(
              status: _status,
              onStatus: (v) => setState(() => _status = v),
              onSearch: (v) => setState(() => _search = v.isEmpty ? null : v),
            ),
            const SizedBox(height: 14),
            async.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: VybixColors.primary),
                ),
              ),
              error: (e, _) => Text('$e'),
              data: (jobs) {
                if (jobs.isEmpty) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(Icons.build_outlined,
                                size: 40, color: context.palette.muted),
                            const SizedBox(height: 10),
                            Text('No service jobs yet',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: context.palette.muted,
                                )),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final j in jobs) ...[
                      _JobCard(
                        job: j,
                        canEdit: canEdit,
                        onTap: canEdit
                            ? () async {
                                await _openJobDetail(context, ref, j);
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

class _Filters extends StatelessWidget {
  final String status;
  final ValueChanged<String> onStatus;
  final ValueChanged<String> onSearch;
  const _Filters({
    required this.status,
    required this.onStatus,
    required this.onSearch,
  });
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth > 640;
      final search = SizedBox(
        width: wide ? 320 : double.infinity,
        child: TextField(
          onChanged: onSearch,
          decoration: const InputDecoration(
            hintText: 'Search job / customer / IMEI',
            prefixIcon: Icon(Icons.search, size: 20),
            contentPadding:
                EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
        ),
      );
      final chips = Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final f in const [
            ('ALL', 'All'),
            ('RECEIVED', 'Received'),
            ('IN_DIAGNOSIS', 'Diagnosing'),
            ('WAITING_FOR_PARTS', 'Waiting'),
            ('IN_REPAIR', 'In repair'),
            ('READY_FOR_PICKUP', 'Ready'),
            ('DELIVERED', 'Delivered'),
          ])
            ChoiceChip(
              label: Text(f.$2),
              selected: status == f.$1,
              onSelected: (_) => onStatus(f.$1),
              selectedColor:
                  VybixColors.primary.withValues(alpha: 0.15),
            ),
        ],
      );
      if (wide) {
        return Row(children: [search, const SizedBox(width: 16), Expanded(child: chips)]);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [search, const SizedBox(height: 10), chips],
      );
    });
  }
}

class _JobCard extends StatelessWidget {
  final ServiceJob job;
  final bool canEdit;
  final VoidCallback? onTap;
  const _JobCard(
      {required this.job, required this.canEdit, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = _statusColor(job.status);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(_deviceIcon(job.deviceType),
                        color: color, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(job.jobNumber,
                                  style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800),
                                  overflow: TextOverflow.ellipsis),
                            ),
                            const SizedBox(width: 8),
                            _StatusPill(status: job.status),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            job.deviceBrand,
                            job.deviceModel,
                            if (job.serialOrImei != null)
                                'IMEI ${job.serialOrImei}',
                          ].where((e) => e != null && e.isNotEmpty).join(' · '),
                          style: TextStyle(fontSize: 12, color: palette.muted),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (job.customerName != null)
                Row(
                  children: [
                    Icon(Icons.person_outline,
                        size: 14, color: palette.muted),
                    const SizedBox(width: 6),
                    Text(
                      '${job.customerName}${job.customerPhone != null ? " · ${job.customerPhone}" : ""}',
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              const SizedBox(height: 6),
              Text(
                job.issueDescription,
                style: const TextStyle(fontSize: 13),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _Meta(
                    icon: Icons.calendar_today,
                    label: 'In ${DateFormat('d MMM').format(job.submittedAt)}',
                  ),
                  const SizedBox(width: 10),
                  if (job.expectedReturnAt != null)
                    _Meta(
                      icon: Icons.event_available,
                      label:
                          'Return ${DateFormat('d MMM').format(job.expectedReturnAt!)}',
                    ),
                  const Spacer(),
                  if (job.estimatedCost != null)
                    Text('₹ ${job.estimatedCost!.toStringAsFixed(0)}',
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w800)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String status;
  const _StatusPill({required this.status});
  @override
  Widget build(BuildContext context) {
    final c = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(_statusLabel(status),
          style: TextStyle(
              fontSize: 10.5,
              color: c,
              fontWeight: FontWeight.w700)),
    );
  }
}

class _Meta extends StatelessWidget {
  final IconData icon;
  final String label;
  const _Meta({required this.icon, required this.label});
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: context.palette.muted),
        const SizedBox(width: 4),
        Text(label,
            style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: context.palette.muted)),
      ],
    );
  }
}

/// ─── New job dialog ────────────────────────────────────────────
Future<void> _openNewJobDialog(BuildContext context, WidgetRef ref) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _NewJobDialog(),
  );
  ref.invalidate(servicesListProvider);
}

class _NewJobDialog extends ConsumerStatefulWidget {
  const _NewJobDialog();
  @override
  ConsumerState<_NewJobDialog> createState() => _NewJobDialogState();
}

class _NewJobDialogState extends ConsumerState<_NewJobDialog> {
  final _form = GlobalKey<FormState>();
  String _device = 'PHONE';
  final _brand = TextEditingController();
  final _model = TextEditingController();
  final _serial = TextEditingController();
  final _accessories = TextEditingController();
  final _issue = TextEditingController();
  final _custName = TextEditingController();
  final _custPhone = TextEditingController();
  final _estCost = TextEditingController();
  final _advance = TextEditingController();
  final _notes = TextEditingController();
  DateTime? _expectedReturn;
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [
      _brand, _model, _serial, _accessories, _issue, _custName,
      _custPhone, _estCost, _advance, _notes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await ref.read(servicesApiProvider).create(CreateServiceJob(
            deviceType: _device,
            deviceBrand: _brand.text.trim(),
            deviceModel: _model.text.trim(),
            serialOrImei: _serial.text.trim(),
            accessories: _accessories.text.trim(),
            issueDescription: _issue.text.trim(),
            customerNameCache: _custName.text.trim(),
            customerPhoneCache: _custPhone.text.trim(),
            expectedReturnAt: _expectedReturn,
            estimatedCost: double.tryParse(_estCost.text.trim()),
            advancePaid: double.tryParse(_advance.text.trim()),
            notes: _notes.text.trim(),
          ));
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Service job created')),
      );
    } on DioException catch (e) {
      if (!mounted) return;
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Failed to create';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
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
                      const Icon(Icons.build, size: 20),
                      const SizedBox(width: 8),
                      const Text('New service job',
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w800)),
                      const Spacer(),
                      IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close, size: 20)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const _Label('Device type'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final d in const [
                        ('PHONE', 'Phone', Icons.smartphone),
                        ('LAPTOP', 'Laptop', Icons.laptop_mac),
                        ('DESKTOP', 'Desktop', Icons.desktop_windows),
                        ('TABLET', 'Tablet', Icons.tablet_mac),
                        ('PRINTER', 'Printer', Icons.print),
                        ('OTHER', 'Other', Icons.devices_other),
                      ])
                        ChoiceChip(
                          avatar: Icon(d.$3, size: 14,
                              color: _device == d.$1
                                  ? VybixColors.primary
                                  : null),
                          label: Text(d.$2),
                          selected: _device == d.$1,
                          onSelected: (_) => setState(() => _device = d.$1),
                          selectedColor:
                              VybixColors.primary.withValues(alpha: 0.15),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _row([
                    _fld('Brand', _brand, hint: 'Apple / Dell / HP'),
                    _fld('Model', _model, hint: 'iPhone 15 / Inspiron 15'),
                  ]),
                  _row([
                    _fld('IMEI / Serial', _serial,
                        hint: '3556 6412 8972 554'),
                    _fld('Accessories', _accessories,
                        hint: 'Charger, case, box'),
                  ]),
                  _fld('Issue description *', _issue,
                      maxLines: 3, required: true,
                      hint: 'What the customer reports — e.g. screen not turning on'),
                  const SizedBox(height: 4),
                  const _Label('Customer'),
                  const SizedBox(height: 6),
                  _row([
                    _fld('Name', _custName),
                    _fldPhone('Phone', _custPhone),
                  ]),
                  _row([
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _Label('Expected return'),
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: () async {
                            final d = await showDatePicker(
                              context: context,
                              initialDate: _expectedReturn ??
                                  DateTime.now()
                                      .add(const Duration(days: 2)),
                              firstDate: DateTime.now(),
                              lastDate: DateTime.now()
                                  .add(const Duration(days: 365)),
                            );
                            if (d != null) {
                              setState(() => _expectedReturn = d);
                            }
                          },
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              suffixIcon:
                                  Icon(Icons.calendar_today, size: 18),
                            ),
                            child: Text(
                              _expectedReturn == null
                                  ? 'Pick a date'
                                  : DateFormat('d MMM yyyy')
                                      .format(_expectedReturn!),
                              style: TextStyle(
                                color: _expectedReturn == null
                                    ? context.palette.muted
                                    : null,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    _fld('Estimated cost (₹)', _estCost,
                        number: true),
                  ]),
                  _row([
                    _fld('Advance paid (₹)', _advance, number: true),
                    _fld('Internal notes', _notes),
                  ]),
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
                          : const Icon(Icons.check),
                      label: Text(_loading ? 'Creating…' : 'Create job'),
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

  Widget _fld(String label, TextEditingController ctrl,
      {String? hint,
      int maxLines = 1,
      bool required = false,
      bool number = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(label),
        const SizedBox(height: 6),
        TextFormField(
          controller: ctrl,
          maxLines: maxLines,
          keyboardType: number
              ? const TextInputType.numberWithOptions(decimal: true)
              : null,
          validator: required
              ? (v) =>
                  (v == null || v.trim().length < 3) ? 'Required' : null
              : null,
          decoration: InputDecoration(hintText: hint),
        ),
        const SizedBox(height: 10),
      ],
    );
  }

  Widget _fldPhone(String label, TextEditingController ctrl) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(label),
        const SizedBox(height: 6),
        TextFormField(
          controller: ctrl,
          keyboardType: TextInputType.phone,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(12),
          ],
        ),
        const SizedBox(height: 10),
      ],
    );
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

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);
  @override
  Widget build(BuildContext context) {
    return Text(text,
        style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: context.palette.muted));
  }
}

/// ─── Job detail / edit dialog ──────────────────────────────────
Future<void> _openJobDetail(
    BuildContext context, WidgetRef ref, ServiceJob job) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _JobDetailDialog(job: job),
  );
  ref.invalidate(servicesListProvider);
}

class _JobDetailDialog extends ConsumerStatefulWidget {
  final ServiceJob job;
  const _JobDetailDialog({required this.job});
  @override
  ConsumerState<_JobDetailDialog> createState() => _JobDetailDialogState();
}

class _JobDetailDialogState extends ConsumerState<_JobDetailDialog> {
  late String _status = widget.job.status;
  late final _diagnosis = TextEditingController(text: widget.job.diagnosis);
  late final _actionTaken =
      TextEditingController(text: widget.job.actionTaken);
  late final _actualCost = TextEditingController(
      text:
          widget.job.actualCost == null ? '' : widget.job.actualCost!.toStringAsFixed(0));
  late final _advance = TextEditingController(
      text: widget.job.advancePaid.toStringAsFixed(0));
  bool _loading = false;

  @override
  void dispose() {
    _diagnosis.dispose();
    _actionTaken.dispose();
    _actualCost.dispose();
    _advance.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _loading = true);
    try {
      final patch = <String, dynamic>{
        'status': _status,
        if (_diagnosis.text.trim().isNotEmpty)
          'diagnosis': _diagnosis.text.trim(),
        if (_actionTaken.text.trim().isNotEmpty)
          'actionTaken': _actionTaken.text.trim(),
        if (_actualCost.text.trim().isNotEmpty)
          'actualCost': double.tryParse(_actualCost.text.trim()),
        if (_advance.text.trim().isNotEmpty)
          'advancePaid': double.tryParse(_advance.text.trim()),
      };
      await ref.read(servicesApiProvider).update(widget.job.id, patch);
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final j = widget.job;
    final palette = context.palette;
    return Dialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(_deviceIcon(j.deviceType),
                        color: _statusColor(j.status), size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(j.jobNumber,
                          style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800)),
                    ),
                    IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close, size: 20)),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  [j.deviceBrand, j.deviceModel]
                      .where((e) => e != null && e.isNotEmpty)
                      .join(' '),
                  style: TextStyle(color: palette.muted),
                ),
                const SizedBox(height: 14),

                // Timeline of times
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: palette.surface2,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      _TimeRow(
                        label: 'Submitted',
                        time: j.submittedAt,
                        icon: Icons.input,
                      ),
                      if (j.expectedReturnAt != null)
                        _TimeRow(
                          label: 'Expected return',
                          time: j.expectedReturnAt,
                          icon: Icons.event_available,
                        ),
                      if (j.completedAt != null)
                        _TimeRow(
                          label: 'Completed',
                          time: j.completedAt,
                          icon: Icons.check_circle_outline,
                        ),
                      if (j.deliveredAt != null)
                        _TimeRow(
                          label: 'Delivered',
                          time: j.deliveredAt,
                          icon: Icons.local_shipping_outlined,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                if (j.customerName != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Row(
                      children: [
                        Icon(Icons.person,
                            color: palette.muted, size: 16),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                              '${j.customerName}${j.customerPhone != null ? " · ${j.customerPhone}" : ""}',
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ),

                const _Label('Issue reported'),
                const SizedBox(height: 4),
                Text(j.issueDescription,
                    style: const TextStyle(fontSize: 13.5)),
                const SizedBox(height: 14),

                const _Label('Diagnosis'),
                const SizedBox(height: 6),
                TextField(
                  controller: _diagnosis,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'What did you find?',
                  ),
                ),
                const SizedBox(height: 12),

                const _Label('Action taken'),
                const SizedBox(height: 6),
                TextField(
                  controller: _actionTaken,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'What did you do to fix it?',
                  ),
                ),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _Label('Actual cost'),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _actualCost,
                            keyboardType:
                                const TextInputType.numberWithOptions(decimal: true),
                            decoration:
                                const InputDecoration(prefixText: '₹ '),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _Label('Advance paid'),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _advance,
                            keyboardType:
                                const TextInputType.numberWithOptions(decimal: true),
                            decoration:
                                const InputDecoration(prefixText: '₹ '),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                const _Label('Status'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final s in _statusFlow)
                      ChoiceChip(
                        label: Text(s.$2),
                        selected: _status == s.$1,
                        onSelected: (_) => setState(() => _status = s.$1),
                        selectedColor:
                            _statusColor(s.$1).withValues(alpha: 0.2),
                        labelStyle: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _status == s.$1
                              ? _statusColor(s.$1)
                              : null,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: _loading ? null : _save,
                    icon: _loading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.save),
                    label: Text(_loading ? 'Saving…' : 'Save changes'),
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

class _TimeRow extends StatelessWidget {
  final String label;
  final DateTime? time;
  final IconData icon;
  const _TimeRow(
      {required this.label, required this.time, required this.icon});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 14, color: context.palette.muted),
          const SizedBox(width: 8),
          SizedBox(
            width: 130,
            child: Text(label,
                style: TextStyle(
                  fontSize: 12,
                  color: context.palette.muted,
                  fontWeight: FontWeight.w600,
                )),
          ),
          Expanded(
            child: Text(
              time == null
                  ? '—'
                  : DateFormat('d MMM yyyy, HH:mm').format(time!),
              style: const TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
