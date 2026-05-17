import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../billing/plan_lock_chip.dart';
import 'whatsapp_api.dart';

const _waGreen = Color(0xFF25D366);

class WhatsAppSettingsSection extends ConsumerWidget {
  final bool canManage;
  const WhatsAppSettingsSection({super.key, required this.canManage});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myWhatsAppConfigProvider);
    final messagesAsync = ref.watch(whatsAppRecentMessagesProvider);
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(myWhatsAppConfigProvider);
        ref.invalidate(whatsAppRecentMessagesProvider);
      },
      child: async.when(
        loading: () => const _LoadingBlock(),
        error: (e, _) => _ErrorBlock('$e'),
        data: (b) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StatusCard(bundle: b),
            const SizedBox(height: 14),
            _NotificationTogglesCard(
              config: b.config,
              canManage: canManage,
            ),
            const SizedBox(height: 14),
            _OwnerPhoneCard(
              config: b.config,
              canManage: canManage,
            ),
            const SizedBox(height: 14),
            _SendTestCard(canManage: canManage),
            const SizedBox(height: 14),
            _MarketingCard(
              canManage: canManage,
              marketingEnabled: b.config.notifyMarketing,
            ),
            const SizedBox(height: 14),
            _RecentMessagesCard(messages: messagesAsync),
          ],
        ),
      ),
    );
  }
}

/// ─── Status banner — mode + platform health ───────────────
class _StatusCard extends StatelessWidget {
  final WhatsAppConfigBundle bundle;
  const _StatusCard({required this.bundle});
  @override
  Widget build(BuildContext context) {
    final c = bundle.config;
    final dedicated = c.mode == WhatsAppMode.dedicated;
    final live = c.enabled &&
        (dedicated
            ? (c.phoneNumberId != null && c.accessTokenSet)
            : bundle.platformEnabled);
    final tint = live ? _waGreen : const Color(0xFFF59E0B);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: live
            ? const LinearGradient(
                colors: [Color(0xFF25D366), Color(0xFF128C7E)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        color: live ? null : context.palette.surface,
        border: live
            ? null
            : Border.all(color: tint.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: live
                  ? Colors.white.withValues(alpha: 0.22)
                  : tint.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              live ? Icons.chat_bubble_rounded : Icons.warning_amber_rounded,
              color: live ? Colors.white : tint,
              size: 20,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  live ? 'WhatsApp is live' : 'WhatsApp is not live yet',
                  style: TextStyle(
                    color: live ? Colors.white : tint,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _statusLine(bundle),
                  style: TextStyle(
                    color: live
                        ? Colors.white.withValues(alpha: 0.92)
                        : context.palette.muted,
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: live
                  ? Colors.white.withValues(alpha: 0.22)
                  : tint.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              dedicated ? 'DEDICATED' : 'SHARED',
              style: TextStyle(
                color: live ? Colors.white : tint,
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.8,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _statusLine(WhatsAppConfigBundle b) {
    final c = b.config;
    if (c.mode == WhatsAppMode.dedicated) {
      if (!c.accessTokenSet || c.phoneNumberId == null) {
        return 'Dedicated number selected, but the Vybix team hasn\'t '
            'finished adding credentials yet.';
      }
      return 'Sending from your shop\'s dedicated WhatsApp number.';
    }
    if (!b.platformEnabled) {
      return 'The Vybix central WhatsApp is currently offline. Sit '
          'tight — we\'ll have it back shortly.';
    }
    if (!c.enabled) {
      return 'You have WhatsApp turned off for this shop. Toggle '
          '"Enable WhatsApp" below to start sending.';
    }
    return 'Sending via the shared Vybix WhatsApp number — no setup '
        'needed on your side.';
  }
}

/// ─── Notification toggles ────────────────────────────────
class _NotificationTogglesCard extends ConsumerStatefulWidget {
  final WhatsAppShopConfig config;
  final bool canManage;
  const _NotificationTogglesCard({
    required this.config,
    required this.canManage,
  });
  @override
  ConsumerState<_NotificationTogglesCard> createState() =>
      _NotificationTogglesCardState();
}

class _NotificationTogglesCardState
    extends ConsumerState<_NotificationTogglesCard> {
  bool _busyKey(String _) => _busy != null;
  String? _busy;

  Future<void> _flip(String field, bool current) async {
    if (!widget.canManage) return;
    setState(() => _busy = field);
    try {
      await ref
          .read(whatsappApiProvider)
          .updateMyConfig({field: !current});
      ref.invalidate(myWhatsAppConfigProvider);
    } on DioException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text((e.response?.data is Map &&
                e.response!.data['message'] is String)
            ? e.response!.data['message'] as String
            : 'Could not save'),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final c = widget.config;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Auto-messages',
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(
            'Toggle which events fire a WhatsApp message. Customers see '
            'invoices and updates the moment you save them in Vybix.',
            style:
                TextStyle(fontSize: 11.5, color: palette.muted),
          ),
          const SizedBox(height: 14),
          _ToggleRow(
            icon: Icons.power_settings_new_rounded,
            tint: _waGreen,
            title: 'Enable WhatsApp for this shop',
            sub: 'Master switch — overrides every event below.',
            value: c.enabled,
            busy: _busyKey('enabled'),
            disabled: !widget.canManage,
            onTap: () => _flip('enabled', c.enabled),
          ),
          const Divider(height: 24),
          _ToggleRow(
            icon: Icons.receipt_long_outlined,
            tint: const Color(0xFF6366F1),
            title: 'Invoice ready',
            sub: 'Customers get the invoice number + total instantly.',
            value: c.notifyInvoice,
            busy: _busyKey('notifyInvoice'),
            disabled: !widget.canManage || !c.enabled,
            onTap: () => _flip('notifyInvoice', c.notifyInvoice),
          ),
          _ToggleRow(
            icon: Icons.payments_outlined,
            tint: const Color(0xFF22C55E),
            title: 'Payment received',
            sub: 'Confirmation when you record a payment.',
            value: c.notifyPayment,
            busy: _busyKey('notifyPayment'),
            disabled: !widget.canManage || !c.enabled,
            onTap: () => _flip('notifyPayment', c.notifyPayment),
          ),
          _ToggleRow(
            icon: Icons.assignment_return_outlined,
            tint: const Color(0xFFEF4444),
            title: 'Return / refund',
            sub: 'Receipt of refund + reason.',
            value: c.notifyReturn,
            busy: _busyKey('notifyReturn'),
            disabled: !widget.canManage || !c.enabled,
            onTap: () => _flip('notifyReturn', c.notifyReturn),
          ),
          _ToggleRow(
            icon: Icons.build_outlined,
            tint: const Color(0xFFF59E0B),
            title: 'Service status updates',
            sub: 'Received → in progress → ready → delivered.',
            value: c.notifyServiceStatus,
            busy: _busyKey('notifyServiceStatus'),
            disabled: !widget.canManage || !c.enabled,
            onTap: () => _flip('notifyServiceStatus', c.notifyServiceStatus),
          ),
          const Divider(height: 24),
          _ToggleRow(
            icon: Icons.shield_outlined,
            tint: const Color(0xFFEC4899),
            title: 'Owner alerts',
            sub: 'Unusual discounts, voided bills, stock mismatches.',
            value: c.notifyOwnerAlerts,
            busy: _busyKey('notifyOwnerAlerts'),
            disabled: !widget.canManage || !c.enabled,
            onTap: () => _flip('notifyOwnerAlerts', c.notifyOwnerAlerts),
          ),
          _ToggleRow(
            icon: Icons.bar_chart_outlined,
            tint: const Color(0xFF06B6D4),
            title: 'Daily profit digest',
            sub: 'Yesterday\'s sales, profit and outstanding — every '
                'morning.',
            value: c.notifyDailyDigest,
            busy: _busyKey('notifyDailyDigest'),
            disabled: !widget.canManage || !c.enabled,
            onTap: () => _flip('notifyDailyDigest', c.notifyDailyDigest),
          ),
          _ToggleRow(
            icon: Icons.campaign_outlined,
            tint: const Color(0xFF8B5CF6),
            title: 'Marketing campaigns',
            sub: 'Festival offers + promotions. Requires customer '
                'opt-in (Meta rule).',
            value: c.notifyMarketing,
            busy: _busyKey('notifyMarketing'),
            disabled: !widget.canManage || !c.enabled,
            onTap: () => _flip('notifyMarketing', c.notifyMarketing),
          ),
          if (!widget.canManage) ...[
            const SizedBox(height: 8),
            Text(
              'Only the shop owner can change these toggles.',
              style: TextStyle(fontSize: 11.5, color: palette.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  final IconData icon;
  final Color tint;
  final String title;
  final String sub;
  final bool value;
  final bool busy;
  final bool disabled;
  final VoidCallback onTap;
  const _ToggleRow({
    required this.icon,
    required this.tint,
    required this.title,
    required this.sub,
    required this.value,
    required this.busy,
    required this.disabled,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: tint.withValues(
                  alpha: disabled ? 0.06 : (value ? 0.16 : 0.10)),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              icon,
              size: 16,
              color: disabled
                  ? palette.muted
                  : (value ? tint : palette.muted),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: disabled
                          ? palette.muted
                          : Theme.of(context).textTheme.bodyLarge?.color,
                    )),
                Text(sub,
                    style:
                        TextStyle(fontSize: 11, color: palette.muted)),
              ],
            ),
          ),
          if (busy)
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: VybixColors.primary),
            )
          else
            Switch(
              value: value,
              onChanged: disabled ? null : (_) => onTap(),
              activeThumbColor: tint,
            ),
        ],
      ),
    );
  }
}

/// ─── Owner phone override card ────────────────────────────
class _OwnerPhoneCard extends ConsumerStatefulWidget {
  final WhatsAppShopConfig config;
  final bool canManage;
  const _OwnerPhoneCard(
      {required this.config, required this.canManage});
  @override
  ConsumerState<_OwnerPhoneCard> createState() => _OwnerPhoneCardState();
}

class _OwnerPhoneCardState extends ConsumerState<_OwnerPhoneCard> {
  late final _ctrl = TextEditingController(
      text: widget.config.ownerPhoneOverride ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final v = _ctrl.text.trim();
      await ref.read(whatsappApiProvider).updateMyConfig({
        'ownerPhoneOverride': v.isEmpty ? null : v,
      });
      ref.invalidate(myWhatsAppConfigProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Owner phone saved'),
        behavior: SnackBarBehavior.floating,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$e'),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final dirty = _ctrl.text.trim() !=
        (widget.config.ownerPhoneOverride ?? '');
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Owner phone for alerts',
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(
            'Owner alerts (unusual discount / voided bill / stock mismatch / '
            'daily digest) go to this number. Leave blank to fall back to '
            'the owner phone in Shop info.',
            style:
                TextStyle(fontSize: 11.5, color: palette.muted),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  enabled: widget.canManage,
                  onChanged: (_) => setState(() {}),
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    prefixText: '+',
                    hintText: '91xxxxxxxxxx (country code + number)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed:
                    (!widget.canManage || !dirty || _saving) ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check, size: 16),
                label: Text(_saving ? 'Saving…' : 'Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// ─── Send-test card ───────────────────────────────────────
class _SendTestCard extends ConsumerStatefulWidget {
  final bool canManage;
  const _SendTestCard({required this.canManage});
  @override
  ConsumerState<_SendTestCard> createState() => _SendTestCardState();
}

class _SendTestCardState extends ConsumerState<_SendTestCard> {
  final _ctrl = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final to = _ctrl.text.replaceAll(RegExp(r'\D+'), '');
    if (to.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Enter a full phone number with country code.'),
      ));
      return;
    }
    setState(() => _sending = true);
    try {
      final res =
          await ref.read(whatsappApiProvider).sendTest(to);
      ref.invalidate(whatsAppRecentMessagesProvider);
      if (!mounted) return;
      final ok = res['ok'] == true;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok
            ? 'Test sent — check the recipient\'s WhatsApp.'
            : 'Send failed: ${res['reason'] ?? 'unknown'}'),
        backgroundColor: ok
            ? null
            : Theme.of(context).colorScheme.error,
        behavior: SnackBarBehavior.floating,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$e'),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Send a test message',
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(
            'Sends the "owner_alert" template to any number — useful '
            'to verify your setup end-to-end.',
            style:
                TextStyle(fontSize: 11.5, color: palette.muted),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  enabled: widget.canManage,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    prefixText: '+',
                    hintText: 'Test phone (incl. country code)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed:
                    (!widget.canManage || _sending) ? null : _send,
                icon: _sending
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.send, size: 16),
                label: Text(_sending ? 'Sending…' : 'Send test'),
                style: FilledButton.styleFrom(
                  backgroundColor: _waGreen,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// ─── Recent messages list ─────────────────────────────────
/// ─── Marketing campaign card ───────────────────────────────
class _MarketingCard extends ConsumerStatefulWidget {
  final bool canManage;
  final bool marketingEnabled;
  const _MarketingCard({
    required this.canManage,
    required this.marketingEnabled,
  });
  @override
  ConsumerState<_MarketingCard> createState() => _MarketingCardState();
}

class _MarketingCardState extends ConsumerState<_MarketingCard> {
  final _templateName = TextEditingController();
  final _vars = TextEditingController();
  String _segment = 'ALL';
  bool _busy = false;

  @override
  void dispose() {
    _templateName.dispose();
    _vars.dispose();
    super.dispose();
  }

  Future<void> _go({required bool dryRun}) async {
    if (_templateName.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Pick an approved marketing template name first.'),
      ));
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await ref.read(whatsappApiProvider).sendCampaign(
            templateName: _templateName.text.trim(),
            bodyVariables: _vars.text
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList(),
            segment: _segment,
            dryRun: dryRun,
          );
      ref.invalidate(whatsAppRecentMessagesProvider);
      if (!mounted) return;
      if (dryRun) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Dry run: ${res['recipients']} recipients would be messaged.'),
          behavior: SnackBarBehavior.floating,
        ));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Queued ${res['queued']} messages.'),
          behavior: SnackBarBehavior.floating,
        ));
      }
    } on DioException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text((e.response?.data is Map &&
                e.response!.data['message'] is String)
            ? e.response!.data['message'] as String
            : 'Send failed'),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final disabled = !widget.canManage || !widget.marketingEnabled;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const PlanLockChip(requiredPlan: 'WhatsApp Advanced'),
              const SizedBox(width: 8),
              const Text('Marketing campaign',
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(width: 8),
              if (!widget.marketingEnabled)
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color:
                        const Color(0xFFEF4444).withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text('OFF',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.6,
                        color: Color(0xFFEF4444),
                      )),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Send a Meta-approved marketing template to a customer '
            'segment. Always preview with "Dry run" first to see how '
            'many people you\'re about to message.',
            style:
                TextStyle(fontSize: 11.5, color: palette.muted),
          ),
          if (!widget.marketingEnabled) ...[
            const SizedBox(height: 8),
            Text(
              'Enable "Marketing campaigns" in the toggles above before '
              'using this. Customers must opt in, per Meta rules.',
              style: TextStyle(
                  fontSize: 11.5,
                  color: const Color(0xFFEF4444),
                  fontWeight: FontWeight.w700),
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            controller: _templateName,
            enabled: !disabled,
            decoration: const InputDecoration(
              labelText: 'Template name (must be APPROVED on Meta)',
              hintText: 'e.g. festival_offer_2026',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _vars,
            enabled: !disabled,
            decoration: const InputDecoration(
              labelText:
                  'Body variables (comma-separated, after customer name)',
              hintText: 'e.g. Diwali, 30% off',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              for (final s in const [
                ('ALL', 'All customers'),
                ('WITH_RECENT_PURCHASE', 'Bought in last 30d'),
                ('NO_PURCHASE_30D', 'Haven\'t bought 30d+'),
              ])
                ChoiceChip(
                  label: Text(s.$2),
                  selected: _segment == s.$1,
                  onSelected:
                      disabled ? null : (_) => setState(() => _segment = s.$1),
                  selectedColor:
                      _waGreen.withValues(alpha: 0.18),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton.icon(
                onPressed:
                    (disabled || _busy) ? null : () => _go(dryRun: true),
                icon: const Icon(Icons.preview, size: 16),
                label: const Text('Dry run'),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed:
                    (disabled || _busy) ? null : () => _go(dryRun: false),
                icon: _busy
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.campaign, size: 16),
                label: Text(_busy ? 'Sending…' : 'Send campaign'),
                style: FilledButton.styleFrom(
                  backgroundColor: _waGreen,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RecentMessagesCard extends StatelessWidget {
  final AsyncValue<List<WhatsAppMessage>> messages;
  const _RecentMessagesCard({required this.messages});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = DateFormat('d MMM, HH:mm');
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Recent messages',
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(
            'Last 50 outgoing messages — colour-coded by delivery status.',
            style:
                TextStyle(fontSize: 11.5, color: palette.muted),
          ),
          const SizedBox(height: 14),
          messages.when(
            loading: () => const _LoadingBlock(height: 80),
            error: (e, _) => _ErrorBlock('$e'),
            data: (rows) {
              if (rows.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'No messages sent yet — they\'ll appear here as '
                    'soon as the first invoice goes out.',
                    style: TextStyle(
                        fontSize: 12, color: palette.muted),
                  ),
                );
              }
              return Column(
                children: [
                  for (final m in rows)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          _StatusDot(status: m.status),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding:
                                          const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1),
                                      decoration: BoxDecoration(
                                        color: palette.surface2,
                                        borderRadius:
                                            BorderRadius.circular(5),
                                      ),
                                      child: Text(
                                        m.category,
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight:
                                              FontWeight.w800,
                                          color: palette.muted,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        m.recipientName ??
                                            '+${m.recipient}',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                        ),
                                        overflow:
                                            TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  m.bodyPreview,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color: palette.muted),
                                ),
                                if (m.errorMessage != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'Failed: ${m.errorMessage}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFFEF4444),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            fmt.format(m.createdAt.toLocal()),
                            style: TextStyle(
                              fontSize: 11,
                              color: palette.muted,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  final WhatsAppStatus status;
  const _StatusDot({required this.status});
  @override
  Widget build(BuildContext context) {
    final c = switch (status) {
      WhatsAppStatus.queued => const Color(0xFF94A3B8),
      WhatsAppStatus.sent => const Color(0xFF06B6D4),
      WhatsAppStatus.delivered => const Color(0xFF22C55E),
      WhatsAppStatus.read => _waGreen,
      WhatsAppStatus.failed => const Color(0xFFEF4444),
    };
    final ic = switch (status) {
      WhatsAppStatus.queued => Icons.schedule,
      WhatsAppStatus.sent => Icons.done,
      WhatsAppStatus.delivered => Icons.done_all,
      WhatsAppStatus.read => Icons.done_all,
      WhatsAppStatus.failed => Icons.error_outline,
    };
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Icon(ic, size: 15, color: c),
    );
  }
}

class _LoadingBlock extends StatelessWidget {
  final double height;
  const _LoadingBlock({this.height = 120});
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: const Center(
        child: CircularProgressIndicator(
            strokeWidth: 2, color: VybixColors.primary),
      ),
    );
  }
}

class _ErrorBlock extends StatelessWidget {
  final String text;
  const _ErrorBlock(this.text);
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEF4444).withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: const Color(0xFFEF4444).withValues(alpha: 0.45)),
      ),
      child: Text(text,
          style: const TextStyle(color: Color(0xFFEF4444))),
    );
  }
}
