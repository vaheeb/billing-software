import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../whatsapp/whatsapp_api.dart';

const _waGreen = Color(0xFF25D366);

/// Super Admin → WhatsApp Config.
///
/// Holds the platform-wide Meta Cloud API credentials that every shop in
/// SHARED mode uses. Only Super Admins can reach this screen via the
/// router; the API double-checks server-side.
class AdminWhatsAppScreen extends ConsumerStatefulWidget {
  const AdminWhatsAppScreen({super.key});
  @override
  ConsumerState<AdminWhatsAppScreen> createState() =>
      _AdminWhatsAppScreenState();
}

enum _WaAdminTab { config, usage, templates }

class _AdminWhatsAppScreenState
    extends ConsumerState<AdminWhatsAppScreen> {
  _WaAdminTab _tab = _WaAdminTab.config;
  final _phoneId = TextEditingController();
  final _wabaId = TextEditingController();
  final _token = TextEditingController();
  final _verifyToken = TextEditingController();
  final _rateLimit = TextEditingController(text: '20');
  bool _enabled = false;
  bool _hydrated = false;
  bool _saving = false;
  bool _showToken = false;

  @override
  void dispose() {
    _phoneId.dispose();
    _wabaId.dispose();
    _token.dispose();
    _verifyToken.dispose();
    _rateLimit.dispose();
    super.dispose();
  }

  void _hydrate(WhatsAppPlatformConfig cfg) {
    if (_hydrated) return;
    _phoneId.text = cfg.phoneNumberId;
    _wabaId.text = cfg.businessAccountId;
    _verifyToken.text = cfg.webhookVerifyToken;
    _rateLimit.text = '${cfg.rateLimitPerSecond}';
    _enabled = cfg.enabled;
    _hydrated = true;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      // Empty token field = leave existing value alone.
      final patch = <String, dynamic>{
        'enabled': _enabled,
        'phoneNumberId': _phoneId.text.trim(),
        'businessAccountId': _wabaId.text.trim(),
        'webhookVerifyToken': _verifyToken.text.trim(),
        'rateLimitPerSecond':
            int.tryParse(_rateLimit.text.trim()) ?? 20,
      };
      if (_token.text.trim().isNotEmpty) {
        patch['accessToken'] = _token.text.trim();
      }
      await ref.read(whatsappApiProvider).updatePlatformConfig(patch);
      ref.invalidate(whatsAppPlatformConfigProvider);
      _token.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('WhatsApp platform config saved'),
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
    final async = ref.watch(whatsAppPlatformConfigProvider);
    return Container(
      color: palette.bg,
      child: async.when(
        loading: () => const Center(
          child: CircularProgressIndicator(
              strokeWidth: 2, color: VybixColors.primary),
        ),
        error: (e, _) => Center(
          child: Text('$e',
              style: TextStyle(color: palette.muted)),
        ),
        data: (cfg) {
          _hydrate(cfg);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 24, 28, 0),
                child: const _Header(),
              ),
              const SizedBox(height: 14),
              _TabStrip(
                current: _tab,
                onChange: (t) => setState(() => _tab = t),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: switch (_tab) {
                  _WaAdminTab.config => ListView(
                      padding:
                          const EdgeInsets.fromLTRB(28, 0, 28, 28),
                      children: [
                        _MasterToggleCard(
                          enabled: _enabled,
                          onChanged: (v) =>
                              setState(() => _enabled = v),
                        ),
                        const SizedBox(height: 14),
                        _CredentialsCard(
                          phoneId: _phoneId,
                          wabaId: _wabaId,
                          token: _token,
                          verifyToken: _verifyToken,
                          rateLimit: _rateLimit,
                          tokenSet: cfg.accessTokenSet,
                          tokenLast6: cfg.accessTokenLast6,
                          showToken: _showToken,
                          onToggleShowToken: () => setState(
                              () => _showToken = !_showToken),
                        ),
                        const SizedBox(height: 14),
                        _SaveButton(
                          saving: _saving,
                          onPressed: _saving ? null : _save,
                        ),
                        const SizedBox(height: 20),
                        _RunbookCard(),
                      ],
                    ),
                  _WaAdminTab.usage => const _UsagePanel(),
                  _WaAdminTab.templates => const _TemplatesPanel(),
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TabStrip extends StatelessWidget {
  final _WaAdminTab current;
  final ValueChanged<_WaAdminTab> onChange;
  const _TabStrip({required this.current, required this.onChange});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tabs = const [
      (_WaAdminTab.config, 'Configuration', Icons.tune),
      (_WaAdminTab.usage, 'Usage', Icons.bar_chart),
      (_WaAdminTab.templates, 'Templates', Icons.text_snippet_outlined),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Row(
        children: [
          for (final t in tabs) ...[
            _TabPill(
              label: t.$2,
              icon: t.$3,
              active: t.$1 == current,
              onTap: () => onChange(t.$1),
              palette: palette,
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  final dynamic palette;
  const _TabPill({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
    required this.palette,
  });
  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? _waGreen.withValues(alpha: 0.15) : palette.surface2,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 14,
                  color: active ? _waGreen : palette.muted),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: active ? _waGreen : palette.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ─── Usage panel ────────────────────────────────────────
class _UsagePanel extends ConsumerStatefulWidget {
  const _UsagePanel();
  @override
  ConsumerState<_UsagePanel> createState() => _UsagePanelState();
}

class _UsagePanelState extends ConsumerState<_UsagePanel> {
  int _days = 30;
  late Future<WhatsAppUsage> _future =
      ref.read(whatsappApiProvider).usage(days: _days);

  void _reload() {
    setState(() {
      _future = ref.read(whatsappApiProvider).usage(days: _days);
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.compact();
    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
      children: [
        Row(
          children: [
            const Text('Window:',
                style:
                    TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(width: 10),
            for (final d in const [7, 30, 90])
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text('$d days'),
                  selected: _days == d,
                  onSelected: (_) {
                    setState(() => _days = d);
                    _reload();
                  },
                  selectedColor: _waGreen.withValues(alpha: 0.18),
                ),
              ),
            const Spacer(),
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh, size: 18),
              onPressed: _reload,
            ),
          ],
        ),
        const SizedBox(height: 14),
        FutureBuilder<WhatsAppUsage>(
          future: _future,
          builder: (_, snap) {
            if (!snap.hasData) {
              return const SizedBox(
                height: 200,
                child: Center(
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: VybixColors.primary)),
              );
            }
            final u = snap.data!;
            return Column(
              children: [
                Row(
                  children: [
                    Expanded(
                        child: _UsageStat(
                            label: 'Total queued',
                            value: fmt.format(u.total),
                            tint: _waGreen)),
                    const SizedBox(width: 10),
                    Expanded(
                        child: _UsageStat(
                            label: 'Sent',
                            value: fmt.format(u.sent),
                            tint: const Color(0xFF06B6D4))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: _UsageStat(
                            label: 'Read',
                            value: fmt.format(u.read),
                            tint: const Color(0xFF22C55E))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: _UsageStat(
                            label: 'Failed',
                            value: fmt.format(u.failed),
                            tint: const Color(0xFFEF4444))),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: palette.border),
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                            16, 14, 16, 8),
                        child: Row(
                          children: [
                            const Expanded(
                              flex: 4,
                              child: Text('Shop',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.6)),
                            ),
                            const Expanded(
                              flex: 2,
                              child: Text('Mode',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.6)),
                            ),
                            for (final h in const [
                              'Total',
                              'Sent',
                              'Delivered',
                              'Read',
                              'Failed'
                            ])
                              Expanded(
                                child: Text(h,
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.6)),
                              ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: palette.border),
                      for (final s in u.shops)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                              16, 10, 16, 10),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 4,
                                child: Text(s.name,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    overflow: TextOverflow.ellipsis),
                              ),
                              Expanded(
                                flex: 2,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: (s.mode == 'DEDICATED'
                                            ? _waGreen
                                            : const Color(0xFF6366F1))
                                        .withValues(alpha: 0.18),
                                    borderRadius:
                                        BorderRadius.circular(4),
                                  ),
                                  child: Text(s.mode,
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.5,
                                        color: s.mode == 'DEDICATED'
                                            ? _waGreen
                                            : const Color(0xFF6366F1),
                                      )),
                                ),
                              ),
                              for (final v in [
                                s.total,
                                s.sent,
                                s.delivered,
                                s.read,
                                s.failed
                              ])
                                Expanded(
                                  child: Text(
                                    fmt.format(v),
                                    textAlign: TextAlign.right,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: palette.muted,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ],
                                    ),
                                  ),
                                ),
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
    );
  }
}

class _UsageStat extends StatelessWidget {
  final String label;
  final String value;
  final Color tint;
  const _UsageStat({
    required this.label,
    required this.value,
    required this.tint,
  });
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tint.withValues(alpha: 0.32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(),
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.7,
                color: tint,
              )),
          const SizedBox(height: 2),
          Text(value,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
              )),
        ],
      ),
    );
  }
}

/// ─── Templates panel ────────────────────────────────────
class _TemplatesPanel extends ConsumerStatefulWidget {
  const _TemplatesPanel();
  @override
  ConsumerState<_TemplatesPanel> createState() => _TemplatesPanelState();
}

class _TemplatesPanelState extends ConsumerState<_TemplatesPanel> {
  late Future<List<WhatsAppTemplate>> _future =
      ref.read(whatsappApiProvider).listTemplates();

  void _reload() {
    setState(() {
      _future = ref.read(whatsappApiProvider).listTemplates();
    });
  }

  Future<void> _toggle(WhatsAppTemplate t) async {
    try {
      await ref
          .read(whatsappApiProvider)
          .updateTemplate(t.id, {'enabled': !t.enabled});
      _reload();
    } on DioException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${e.response?.data}'),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    }
  }

  Future<void> _delete(WhatsAppTemplate t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Delete "${t.name}"?'),
        content: const Text(
            'This cannot be undone. Custom templates only — system '
            'templates are protected.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(whatsappApiProvider).deleteTemplate(t.id);
      _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$e'),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    }
  }

  Future<void> _openCreate() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => const _TemplateFormDialog(),
    );
    if (created == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Match these word-for-word in Meta\'s Template Manager. '
                'System templates can only be enabled/disabled — never '
                'edit their bodies.',
                style: TextStyle(fontSize: 12),
              ),
            ),
            FilledButton.icon(
              onPressed: _openCreate,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('New template'),
              style: FilledButton.styleFrom(
                backgroundColor: _waGreen,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        FutureBuilder<List<WhatsAppTemplate>>(
          future: _future,
          builder: (_, snap) {
            if (!snap.hasData) {
              return const SizedBox(
                height: 200,
                child: Center(
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: VybixColors.primary)),
              );
            }
            final rows = snap.data!;
            return Column(
              children: [
                for (final t in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      padding:
                          const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: palette.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: t.isSystem
                                      ? _waGreen.withValues(alpha: 0.18)
                                      : VybixColors.primary
                                          .withValues(alpha: 0.18),
                                  borderRadius:
                                      BorderRadius.circular(999),
                                ),
                                child: Text(
                                  t.isSystem ? 'SYSTEM' : 'CUSTOM',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.6,
                                    color: t.isSystem
                                        ? _waGreen
                                        : VybixColors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(t.name,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w900,
                                    fontFamily: 'monospace',
                                  )),
                              const SizedBox(width: 8),
                              Text(
                                  '${t.language} · ${t.category}',
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: palette.muted)),
                              const Spacer(),
                              Switch(
                                value: t.enabled,
                                onChanged: (_) => _toggle(t),
                                activeThumbColor: _waGreen,
                              ),
                              if (!t.isSystem)
                                IconButton(
                                  tooltip: 'Delete',
                                  icon: const Icon(Icons.delete_outline,
                                      size: 18,
                                      color: Color(0xFFEF4444)),
                                  onPressed: () => _delete(t),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(t.body,
                              style: const TextStyle(
                                  fontSize: 12.5, height: 1.4)),
                          if (t.variables.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              children: [
                                for (var i = 0;
                                    i < t.variables.length;
                                    i++)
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
                                      '{{${i + 1}}} = ${t.variables[i]}',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: palette.muted,
                                        fontFamily: 'monospace',
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _TemplateFormDialog extends ConsumerStatefulWidget {
  const _TemplateFormDialog();
  @override
  ConsumerState<_TemplateFormDialog> createState() =>
      _TemplateFormDialogState();
}

class _TemplateFormDialogState
    extends ConsumerState<_TemplateFormDialog> {
  final _name = TextEditingController();
  final _body = TextEditingController();
  final _vars = TextEditingController();
  String _category = 'UTILITY';
  String _language = 'en';
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _body.dispose();
    _vars.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(whatsappApiProvider).createTemplate({
        'name': _name.text.trim(),
        'language': _language,
        'category': _category,
        'body': _body.text.trim(),
        'variables': _vars.text
            .split(',')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList(),
      });
      if (!mounted) return;
      Navigator.pop(context, true);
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
    return Dialog(
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Text('New template',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900)),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'Name (lowercase + underscores)',
                    hintText: 'e.g. festival_offer_2026',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _category,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                              value: 'UTILITY', child: Text('Utility')),
                          DropdownMenuItem(
                              value: 'MARKETING',
                              child: Text('Marketing')),
                          DropdownMenuItem(
                              value: 'AUTHENTICATION',
                              child: Text('Authentication')),
                        ],
                        onChanged: (v) => setState(
                            () => _category = v ?? 'UTILITY'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 120,
                      child: DropdownButtonFormField<String>(
                        initialValue: _language,
                        decoration: const InputDecoration(
                          labelText: 'Language',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                              value: 'en', child: Text('English')),
                          DropdownMenuItem(
                              value: 'ml', child: Text('Malayalam')),
                          DropdownMenuItem(
                              value: 'hi', child: Text('Hindi')),
                        ],
                        onChanged: (v) => setState(
                            () => _language = v ?? 'en'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _body,
                  minLines: 4,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    labelText: 'Body',
                    hintText:
                        'Hi {{1}}, your order {{2}} is ready! — {{3}}',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _vars,
                  decoration: const InputDecoration(
                    labelText:
                        'Variables (comma-separated, in order)',
                    hintText:
                        'customer_name, order_no, shop_name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white),
                            )
                          : const Icon(Icons.check, size: 16),
                      label: Text(_saving ? 'Saving…' : 'Save'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _waGreen,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();
  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF25D366), Color(0xFF128C7E)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.chat_bubble_rounded,
              color: Colors.white, size: 22),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('WhatsApp Business — Platform Config',
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.4)),
              SizedBox(height: 2),
              Text(
                'Central Meta Cloud API credentials shared by every shop '
                'in SHARED mode. Shops in DEDICATED mode bring their own.',
                style: TextStyle(fontSize: 13, height: 1.4),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MasterToggleCard extends StatelessWidget {
  final bool enabled;
  final ValueChanged<bool> onChanged;
  const _MasterToggleCard(
      {required this.enabled, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
      decoration: BoxDecoration(
        gradient: enabled
            ? const LinearGradient(
                colors: [Color(0xFF25D366), Color(0xFF128C7E)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        color: enabled ? null : palette.surface,
        border: enabled ? null : Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            enabled ? Icons.power_settings_new_rounded : Icons.toggle_off,
            color: enabled ? Colors.white : palette.muted,
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(enabled ? 'Central WABA is LIVE' : 'Central WABA is OFF',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: enabled ? Colors.white : palette.muted,
                      letterSpacing: -0.3,
                    )),
                Text(
                  enabled
                      ? 'Every SHARED shop can send via the credentials below.'
                      : 'Toggle on once you have valid Meta credentials saved.',
                  style: TextStyle(
                      fontSize: 12,
                      color: enabled
                          ? Colors.white.withValues(alpha: 0.9)
                          : palette.muted,
                      height: 1.45),
                ),
              ],
            ),
          ),
          Switch(
            value: enabled,
            onChanged: onChanged,
            activeThumbColor: Colors.white,
          ),
        ],
      ),
    );
  }
}

class _CredentialsCard extends StatelessWidget {
  final TextEditingController phoneId;
  final TextEditingController wabaId;
  final TextEditingController token;
  final TextEditingController verifyToken;
  final TextEditingController rateLimit;
  final bool tokenSet;
  final String? tokenLast6;
  final bool showToken;
  final VoidCallback onToggleShowToken;
  const _CredentialsCard({
    required this.phoneId,
    required this.wabaId,
    required this.token,
    required this.verifyToken,
    required this.rateLimit,
    required this.tokenSet,
    required this.tokenLast6,
    required this.showToken,
    required this.onToggleShowToken,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Meta Cloud API credentials',
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(
            'Get these from developers.facebook.com → your WhatsApp '
            'Business app → API Setup. Token must be a permanent '
            'system-user token, not the temporary one in the dashboard.',
            style:
                TextStyle(fontSize: 11.5, color: palette.muted),
          ),
          const SizedBox(height: 16),
          _Field(
            label: 'Phone Number ID',
            hint: 'e.g. 123456789012345',
            controller: phoneId,
          ),
          _Field(
            label: 'WhatsApp Business Account ID (optional)',
            hint: 'e.g. 109876543210987',
            controller: wabaId,
          ),
          _Field(
            label: tokenSet
                ? 'Access token  ·  current ends in •••${tokenLast6 ?? ''}'
                : 'Access token',
            hint: tokenSet
                ? 'Leave blank to keep the saved one'
                : 'Paste the permanent token from Meta',
            controller: token,
            obscure: !showToken,
            trailing: IconButton(
              icon: Icon(showToken ? Icons.visibility_off : Icons.visibility,
                  size: 18),
              onPressed: onToggleShowToken,
            ),
          ),
          _Field(
            label: 'Webhook verify token',
            hint: 'Random secret string — paste this into Meta\'s webhook config',
            controller: verifyToken,
            trailing: IconButton(
              tooltip: 'Generate random',
              icon: const Icon(Icons.auto_awesome, size: 18),
              onPressed: () {
                verifyToken.text = _randomToken(28);
              },
            ),
          ),
          _Field(
            label: 'Rate limit (messages / second)',
            hint: '20 is the default for tier 1',
            controller: rateLimit,
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 8),
          _CopyableHint(
            label: 'Webhook URL to paste in Meta\'s app config:',
            value: '<your-server>/whatsapp/webhook',
          ),
        ],
      ),
    );
  }

  String _randomToken(int n) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final now = DateTime.now().millisecondsSinceEpoch;
    final rand = StringBuffer();
    for (var i = 0; i < n; i++) {
      rand.write(chars[(now ~/ (i + 1)) % chars.length]);
    }
    return rand.toString();
  }
}

class _Field extends StatelessWidget {
  final String label;
  final String hint;
  final TextEditingController controller;
  final bool obscure;
  final TextInputType? keyboardType;
  final Widget? trailing;
  const _Field({
    required this.label,
    required this.hint,
    required this.controller,
    this.obscure = false,
    this.keyboardType,
    this.trailing,
  });
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: context.palette.muted)),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            obscureText: obscure,
            keyboardType: keyboardType,
            decoration: InputDecoration(
              hintText: hint,
              suffixIcon: trailing,
              border: const OutlineInputBorder(),
            ),
          ),
        ],
      ),
    );
  }
}

class _CopyableHint extends StatelessWidget {
  final String label;
  final String value;
  const _CopyableHint({required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: _waGreen.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _waGreen.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.link, size: 16, color: _waGreen),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w700)),
                Text(value,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w800,
                      color: _waGreen,
                    )),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copy',
            icon: const Icon(Icons.copy, size: 16),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: value));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Copied')),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SaveButton extends StatelessWidget {
  final bool saving;
  final VoidCallback? onPressed;
  const _SaveButton({required this.saving, required this.onPressed});
  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: FilledButton.icon(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: _waGreen,
          padding: const EdgeInsets.symmetric(
              horizontal: 22, vertical: 14),
        ),
        icon: saving
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.check, size: 16),
        label: Text(
          saving ? 'Saving…' : 'Save platform config',
          style: const TextStyle(
              fontWeight: FontWeight.w800, fontSize: 14),
        ),
      ),
    );
  }
}

class _RunbookCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Setup runbook',
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          for (final step in const [
            '1. Create a Meta Business account at business.facebook.com.',
            '2. In your business account, add the WhatsApp product → '
                'register a phone number → request a permanent system-user token.',
            '3. Apply for and get **5 templates approved**: '
                'invoice_ready, payment_received, service_status, '
                'owner_alert, payment_reminder. (We\'ve seeded the bodies '
                'in the DB — match them word-for-word in Meta\'s portal.)',
            '4. Paste credentials above + flip the master toggle ON.',
            '5. In Meta\'s Webhooks panel, set the callback URL '
                'to <your-server>/whatsapp/webhook and the verify '
                'token to whatever you set above.',
            '6. Subscribe to "messages" and "message_status" '
                'webhook fields.',
            '7. Have a shop in your test environment hit "Send test" '
                'in Settings → WhatsApp — green tick = you\'re live.',
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(step,
                  style: const TextStyle(fontSize: 12.5, height: 1.5)),
            ),
        ],
      ),
    );
  }
}
