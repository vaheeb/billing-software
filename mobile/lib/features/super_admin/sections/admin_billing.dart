import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../billing/billing_subscription_api.dart';

/// Super-Admin → Billing.
///
/// Two sub-views — toggled via a pill strip:
///   1. Razorpay — central credentials, TEST/LIVE toggle.
///   2. Shops — every shop's plan + billing details, manual override
///      lever, per-shop offer editor.
class AdminBillingScreen extends ConsumerStatefulWidget {
  const AdminBillingScreen({super.key});
  @override
  ConsumerState<AdminBillingScreen> createState() =>
      _AdminBillingScreenState();
}

enum _BillingTab { razorpay, shops }

class _AdminBillingScreenState
    extends ConsumerState<AdminBillingScreen> {
  _BillingTab _tab = _BillingTab.razorpay;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      color: palette.bg,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6366F1), Color(0xFFEC4899)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.workspace_premium,
                      color: Colors.white, size: 22),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Billing & Plans',
                          style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.4)),
                      SizedBox(height: 2),
                      Text(
                        'Razorpay credentials, per-shop manual upgrades, '
                        'and custom offers / discounts.',
                        style: TextStyle(fontSize: 13, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Row(
              children: [
                _Pill(
                  label: 'Razorpay',
                  icon: Icons.account_balance,
                  active: _tab == _BillingTab.razorpay,
                  onTap: () =>
                      setState(() => _tab = _BillingTab.razorpay),
                ),
                const SizedBox(width: 8),
                _Pill(
                  label: 'Shops',
                  icon: Icons.storefront,
                  active: _tab == _BillingTab.shops,
                  onTap: () => setState(() => _tab = _BillingTab.shops),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: switch (_tab) {
              _BillingTab.razorpay => const _RazorpayPanel(),
              _BillingTab.shops => const _ShopsBillingPanel(),
            },
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  const _Pill({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: active
          ? VybixColors.primary.withValues(alpha: 0.15)
          : palette.surface2,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 14,
                  color: active
                      ? VybixColors.primary
                      : palette.muted),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: active
                        ? VybixColors.primary
                        : palette.muted,
                  )),
            ],
          ),
        ),
      ),
    );
  }
}

/// ─── Razorpay panel ────────────────────────────────────────
class _RazorpayPanel extends ConsumerStatefulWidget {
  const _RazorpayPanel();
  @override
  ConsumerState<_RazorpayPanel> createState() => _RazorpayPanelState();
}

class _RazorpayPanelState extends ConsumerState<_RazorpayPanel> {
  final _testKeyId = TextEditingController();
  final _testSecret = TextEditingController();
  final _liveKeyId = TextEditingController();
  final _liveSecret = TextEditingController();
  final _webhookSecret = TextEditingController();
  final _callback = TextEditingController();
  bool _enabled = false;
  String _mode = 'TEST';
  bool _hydrated = false;
  bool _saving = false;
  late Future<Map<String, dynamic>> _future =
      ref.read(billingApiProvider).razorpayConfig();

  @override
  void dispose() {
    _testKeyId.dispose();
    _testSecret.dispose();
    _liveKeyId.dispose();
    _liveSecret.dispose();
    _webhookSecret.dispose();
    _callback.dispose();
    super.dispose();
  }

  void _hydrate(Map<String, dynamic> cfg) {
    if (_hydrated) return;
    _testKeyId.text = (cfg['testKeyId'] as String?) ?? '';
    _liveKeyId.text = (cfg['liveKeyId'] as String?) ?? '';
    _callback.text = (cfg['callbackUrl'] as String?) ?? '';
    _enabled = (cfg['enabled'] as bool?) ?? false;
    _mode = (cfg['mode'] as String?) ?? 'TEST';
    _hydrated = true;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final patch = <String, dynamic>{
        'enabled': _enabled,
        'mode': _mode,
        'testKeyId': _testKeyId.text.trim(),
        'liveKeyId': _liveKeyId.text.trim(),
        'callbackUrl': _callback.text.trim(),
      };
      // Empty secret = leave existing alone; non-empty = overwrite.
      if (_testSecret.text.trim().isNotEmpty) {
        patch['testKeySecret'] = _testSecret.text.trim();
      }
      if (_liveSecret.text.trim().isNotEmpty) {
        patch['liveKeySecret'] = _liveSecret.text.trim();
      }
      if (_webhookSecret.text.trim().isNotEmpty) {
        patch['webhookSecret'] = _webhookSecret.text.trim();
      }
      await ref.read(billingApiProvider).updateRazorpayConfig(patch);
      _testSecret.clear();
      _liveSecret.clear();
      _webhookSecret.clear();
      setState(() {
        _hydrated = false;
        _future = ref.read(billingApiProvider).razorpayConfig();
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Razorpay config saved'),
        behavior: SnackBarBehavior.floating,
      ));
    } on DioException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text((e.response?.data is Map &&
                e.response!.data['message'] is String)
            ? e.response!.data['message'] as String
            : 'Save failed'),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (_, snap) {
        if (!snap.hasData) {
          return const Center(
            child: CircularProgressIndicator(
                strokeWidth: 2, color: VybixColors.primary),
          );
        }
        final cfg = snap.data!;
        _hydrate(cfg);
        return ListView(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
          children: [
            // Master toggle
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
              decoration: BoxDecoration(
                gradient: _enabled
                    ? const LinearGradient(colors: [
                        Color(0xFF528FF0),
                        Color(0xFF3F51B5),
                      ])
                    : null,
                color: _enabled ? null : palette.surface,
                border: _enabled
                    ? null
                    : Border.all(color: palette.border),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(Icons.account_balance,
                      color:
                          _enabled ? Colors.white : palette.muted,
                      size: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _enabled
                              ? 'Razorpay is LIVE ($_mode mode)'
                              : 'Razorpay is OFF',
                          style: TextStyle(
                            color: _enabled
                                ? Colors.white
                                : palette.muted,
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.3,
                          ),
                        ),
                        Text(
                          _enabled
                              ? 'Self-serve checkout works for every shop.'
                              : 'Toggle on once you have valid Razorpay keys.',
                          style: TextStyle(
                            color: _enabled
                                ? Colors.white.withValues(alpha: 0.9)
                                : palette.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: _enabled,
                    onChanged: (v) => setState(() => _enabled = v),
                    activeThumbColor: Colors.white,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // Mode toggle
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Active credential set',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      ChoiceChip(
                        label: const Text('TEST'),
                        selected: _mode == 'TEST',
                        onSelected: (_) =>
                            setState(() => _mode = 'TEST'),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('LIVE'),
                        selected: _mode == 'LIVE',
                        onSelected: (_) =>
                            setState(() => _mode = 'LIVE'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Start in TEST while Razorpay approval is pending. '
                    'Switch to LIVE the moment your account is approved — '
                    'no redeploy needed.',
                    style: TextStyle(
                        fontSize: 11.5, color: palette.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // Test creds
            _CredentialsCard(
              title: 'TEST credentials',
              subtitle:
                  'Use Razorpay\'s rzp_test_xxx key while you\'re still in their test sandbox.',
              keyIdCtrl: _testKeyId,
              secretCtrl: _testSecret,
              secretSet: (cfg['testKeySecretSet'] as bool?) ?? false,
              secretLast4: cfg['testKeySecretLast4'] as String?,
            ),
            const SizedBox(height: 14),
            // Live creds
            _CredentialsCard(
              title: 'LIVE credentials',
              subtitle:
                  'Filled in once your Razorpay business account is approved.',
              keyIdCtrl: _liveKeyId,
              secretCtrl: _liveSecret,
              secretSet: (cfg['liveKeySecretSet'] as bool?) ?? false,
              secretLast4: cfg['liveKeySecretLast4'] as String?,
            ),
            const SizedBox(height: 14),
            // Webhook + callback
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Webhook & callback',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _webhookSecret,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: (cfg['webhookSecretSet'] as bool?) ==
                              true
                          ? 'Webhook secret  ·  saved (leave blank to keep)'
                          : 'Webhook secret',
                      hintText:
                          'From Razorpay → Settings → Webhooks → secret',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _callback,
                    decoration: const InputDecoration(
                      labelText: 'Callback URL (optional)',
                      hintText: 'https://your-server/billing/return',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _CopyableValue(
                    label: 'Webhook URL to paste in Razorpay:',
                    value:
                        '<your-server>/billing/razorpay/webhook',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check, size: 16),
                label: Text(_saving ? 'Saving…' : 'Save Razorpay config'),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CredentialsCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final TextEditingController keyIdCtrl;
  final TextEditingController secretCtrl;
  final bool secretSet;
  final String? secretLast4;
  const _CredentialsCard({
    required this.title,
    required this.subtitle,
    required this.keyIdCtrl,
    required this.secretCtrl,
    required this.secretSet,
    this.secretLast4,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(subtitle,
              style: TextStyle(fontSize: 11.5, color: palette.muted)),
          const SizedBox(height: 12),
          TextField(
            controller: keyIdCtrl,
            decoration: const InputDecoration(
              labelText: 'Key ID',
              hintText: 'rzp_test_… or rzp_live_…',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: secretCtrl,
            obscureText: true,
            decoration: InputDecoration(
              labelText: secretSet
                  ? 'Key Secret  ·  current ends in •••${secretLast4 ?? ''} (leave blank to keep)'
                  : 'Key Secret',
              border: const OutlineInputBorder(),
            ),
          ),
        ],
      ),
    );
  }
}

class _CopyableValue extends StatelessWidget {
  final String label;
  final String value;
  const _CopyableValue({required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: VybixColors.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: VybixColors.primary.withValues(alpha: 0.32)),
      ),
      child: Row(
        children: [
          const Icon(Icons.link, size: 14, color: VybixColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700)),
                Text(value,
                    style: const TextStyle(
                      fontSize: 12,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w800,
                      color: VybixColors.primary,
                    )),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copy',
            icon: const Icon(Icons.copy, size: 14),
            onPressed: () => Clipboard.setData(ClipboardData(text: value)),
          ),
        ],
      ),
    );
  }
}

/// ─── Per-shop billing panel ───────────────────────────────
class _ShopsBillingPanel extends ConsumerStatefulWidget {
  const _ShopsBillingPanel();
  @override
  ConsumerState<_ShopsBillingPanel> createState() =>
      _ShopsBillingPanelState();
}

class _ShopsBillingPanelState extends ConsumerState<_ShopsBillingPanel> {
  String? _selectedShopId;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
      child: Container(
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.border),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Per-shop billing',
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              'Use the Shops tab to find a shop, then come here to '
              'manually upgrade plan, set offers, top up credits, or '
              'extend their subscription.',
              style: TextStyle(
                  fontSize: 12, color: palette.muted, height: 1.5),
            ),
            const SizedBox(height: 16),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Shop ID',
                hintText: 'Paste a shop\'s ULID',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (v) =>
                  setState(() => _selectedShopId = v.trim().isEmpty ? null : v.trim()),
            ),
            const SizedBox(height: 14),
            if (_selectedShopId != null)
              _ShopBillingEditor(
                key: ValueKey(_selectedShopId),
                shopId: _selectedShopId!,
              ),
          ],
        ),
      ),
    );
  }
}

class _ShopBillingEditor extends ConsumerStatefulWidget {
  final String shopId;
  const _ShopBillingEditor({super.key, required this.shopId});
  @override
  ConsumerState<_ShopBillingEditor> createState() =>
      _ShopBillingEditorState();
}

class _ShopBillingEditorState
    extends ConsumerState<_ShopBillingEditor> {
  late Future<Map<String, dynamic>> _future =
      ref.read(billingApiProvider).shopBilling(widget.shopId);

  void _reload() {
    setState(() {
      _future = ref.read(billingApiProvider).shopBilling(widget.shopId);
    });
  }

  Future<void> _patch(Map<String, dynamic> body) async {
    try {
      await ref
          .read(billingApiProvider)
          .updateShopBilling(widget.shopId, body);
      _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Saved'),
        behavior: SnackBarBehavior.floating,
      ));
    } on DioException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text((e.response?.data is Map &&
                e.response!.data['message'] is String)
            ? e.response!.data['message'] as String
            : 'Save failed'),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    return FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (_, snap) {
        if (!snap.hasData) {
          return const Center(
            child: CircularProgressIndicator(
                strokeWidth: 2, color: VybixColors.primary),
          );
        }
        final shop = (snap.data!['shop'] as Map).cast<String, dynamic>();
        final offer = snap.data!['offer'];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.surface2,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(shop['name'] as String,
                      style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16)),
                  const SizedBox(height: 4),
                  Text(
                    'Plan: ${shop['plan']} · Cycle: ${shop['billingCycle']} · '
                    'Add-on: ${shop['whatsappAddon']} · '
                    'Status: ${shop['subscriptionStatus']}',
                    style: TextStyle(
                        fontSize: 11.5, color: palette.muted),
                  ),
                  Text(
                    'Credits: ${fmt.format(double.tryParse('${shop['planCredits']}') ?? 0)}',
                    style: TextStyle(
                        fontSize: 11.5, color: palette.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // Plan flip
            const Text('Manual plan override',
                style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final p in const [
                  'GROWTH',
                  'BUSINESS',
                  'ENTERPRISE'
                ])
                  ChoiceChip(
                    label: Text(p),
                    selected: shop['plan'] == p,
                    onSelected: (_) => _patch({'plan': p}),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final c in const ['MONTHLY', 'ANNUAL'])
                  ChoiceChip(
                    label: Text(c),
                    selected: shop['billingCycle'] == c,
                    onSelected: (_) => _patch({'billingCycle': c}),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final s in const [
                  'FREE_TRIAL',
                  'ACTIVE',
                  'SUSPENDED',
                  'CANCELLED'
                ])
                  ChoiceChip(
                    label: Text(s),
                    selected: shop['subscriptionStatus'] == s,
                    onSelected: (_) =>
                        _patch({'subscriptionStatus': s}),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            // Credits + extension
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _patch({'creditsDelta': 100}),
                    icon: const Icon(Icons.add, size: 14),
                    label: const Text('+ ₹100 credit'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _patch({'creditsDelta': 500}),
                    icon: const Icon(Icons.add, size: 14),
                    label: const Text('+ ₹500 credit'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _patch({'creditsDelta': -1000}),
                    icon: const Icon(Icons.remove, size: 14),
                    label: const Text('− ₹1000'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Offer editor
            const Text('Custom offer / discount',
                style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            _OfferEditor(
              current: offer is Map
                  ? offer.cast<String, dynamic>()
                  : null,
              onSave: (body) =>
                  _patch({'offer': body}),
              onClear: () => _patch({'offer': null}),
            ),
          ],
        );
      },
    );
  }
}

class _OfferEditor extends StatefulWidget {
  final Map<String, dynamic>? current;
  final ValueChanged<Map<String, dynamic>> onSave;
  final VoidCallback onClear;
  const _OfferEditor({
    required this.current,
    required this.onSave,
    required this.onClear,
  });
  @override
  State<_OfferEditor> createState() => _OfferEditorState();
}

class _OfferEditorState extends State<_OfferEditor> {
  late String _kind = (widget.current?['kind'] as String?) ?? 'PERCENT_OFF';
  late final _value = TextEditingController(
      text: widget.current?['value']?.toString() ?? '10');
  late bool _appliesPlan =
      (widget.current?['appliesToPlan'] as bool?) ?? true;
  late bool _appliesWa =
      (widget.current?['appliesToWhatsApp'] as bool?) ?? false;
  late final _note =
      TextEditingController(text: widget.current?['note'] as String? ?? '');

  @override
  void dispose() {
    _value.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface2,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final k in const [
                ('PERCENT_OFF', '% off'),
                ('FLAT_OFF', '₹ off'),
                ('FIXED_PRICE', 'Fixed ₹'),
              ])
                ChoiceChip(
                  label: Text(k.$2),
                  selected: _kind == k.$1,
                  onSelected: (_) => setState(() => _kind = k.$1),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _value,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: _kind == 'PERCENT_OFF'
                  ? 'Percent off (e.g. 25)'
                  : _kind == 'FLAT_OFF'
                      ? 'Flat ₹ off (e.g. 200)'
                      : 'Fixed ₹ price (e.g. 199)',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            value: _appliesPlan,
            contentPadding: EdgeInsets.zero,
            onChanged: (v) => setState(() => _appliesPlan = v ?? false),
            title: const Text('Applies to plan price'),
          ),
          CheckboxListTile(
            value: _appliesWa,
            contentPadding: EdgeInsets.zero,
            onChanged: (v) => setState(() => _appliesWa = v ?? false),
            title: const Text('Applies to WhatsApp add-on'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _note,
            decoration: const InputDecoration(
              labelText: 'Internal note',
              hintText: 'e.g. "Beta partner discount"',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (widget.current != null)
                OutlinedButton.icon(
                  onPressed: widget.onClear,
                  icon: const Icon(Icons.clear, size: 14),
                  label: const Text('Remove offer'),
                ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () {
                  final v =
                      double.tryParse(_value.text.trim()) ?? 0;
                  widget.onSave({
                    'kind': _kind,
                    'value': v,
                    'appliesToPlan': _appliesPlan,
                    'appliesToWhatsApp': _appliesWa,
                    'note': _note.text.trim().isEmpty
                        ? null
                        : _note.text.trim(),
                  });
                },
                icon: const Icon(Icons.check, size: 14),
                label: const Text('Save offer'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
