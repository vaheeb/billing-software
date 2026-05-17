import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../auth/auth_controller.dart';
import '../platform_api.dart';

class PlatformAdminsScreen extends ConsumerWidget {
  const PlatformAdminsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    return Container(
      color: palette.bg,
      child: RefreshIndicator(
        onRefresh: () async => ref.invalidate(platformAdminsProvider),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            _Header(),
            const SizedBox(height: 20),
            _AdminsList(),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final isSuper = auth is AuthSignedIn &&
        auth.user.platformRole == 'SUPER_ADMIN';
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Platform Admins',
                    style: TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'People on your team who can onboard new shops.',
                    style:
                        TextStyle(fontSize: 13, color: palette.muted),
                  ),
                ],
              ),
            ),
            if (isSuper)
              FilledButton.icon(
                onPressed: () async {
                  await _openAddDialog(context, ref);
                },
                icon: const Icon(Icons.person_add, size: 18),
                label: const Text('Invite admin'),
              ),
          ],
        ),
        if (!isSuper) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(Icons.lock_outline,
                      color: palette.muted, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Only Super Admins can add or disable platform admins.',
                      style: TextStyle(
                          fontSize: 12.5, color: palette.muted),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _AdminsList extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final isSuper = auth is AuthSignedIn &&
        auth.user.platformRole == 'SUPER_ADMIN';
    final async = ref.watch(platformAdminsProvider);

    return async.when(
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
          child: Row(
            children: [
              const Icon(Icons.error_outline, color: Color(0xFFEF4444)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Could not load admins: $e',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              TextButton(
                onPressed: () =>
                    ref.invalidate(platformAdminsProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      data: (admins) {
        if (admins.isEmpty) return const _EmptyCard();
        return Column(
          children: [
            for (int i = 0; i < admins.length; i++) ...[
              _AdminCard(
                admin: admins[i],
                canModify: isSuper && !admins[i].isSuper,
                onToggleActive: () async {
                  await ref
                      .read(platformApiProvider)
                      .updateAdmin(admins[i].id, active: !admins[i].active);
                  ref.invalidate(platformAdminsProvider);
                },
                onResetPassword: () async {
                  await _openResetDialog(context, ref, admins[i]);
                },
              ),
              if (i < admins.length - 1) const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard();
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: Column(
            children: [
              Icon(Icons.admin_panel_settings_outlined,
                  size: 40, color: context.palette.muted),
              const SizedBox(height: 10),
              Text('No platform admins yet.',
                  style: TextStyle(color: context.palette.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdminCard extends StatelessWidget {
  final PlatformAdmin admin;
  final bool canModify;
  final VoidCallback onToggleActive;
  final VoidCallback onResetPassword;

  const _AdminCard({
    required this.admin,
    required this.canModify,
    required this.onToggleActive,
    required this.onResetPassword,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isSuper = admin.isSuper;
    final accent = isSuper ? const Color(0xFFEC4899) : VybixColors.primary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: isSuper
                    ? const LinearGradient(
                        colors: [Color(0xFFEC4899), VybixColors.primary],
                      )
                    : null,
                color: isSuper
                    ? null
                    : VybixColors.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(
                isSuper
                    ? Icons.shield_outlined
                    : Icons.admin_panel_settings_outlined,
                color: isSuper ? Colors.white : VybixColors.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          admin.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _Chip(
                          label: isSuper ? 'Super Admin' : 'Platform Admin',
                          color: accent),
                      if (!admin.active) ...[
                        const SizedBox(width: 6),
                        const _Chip(
                            label: 'Disabled',
                            color: Color(0xFFEF4444)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${admin.email}  ·  ${admin.phone}',
                    style: TextStyle(fontSize: 12, color: palette.muted),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Since ${DateFormat('d MMM yyyy').format(admin.createdAt)}'
                    '${admin.createdByName != null ? "  ·  invited by ${admin.createdByName}" : ""}',
                    style: TextStyle(fontSize: 11, color: palette.muted),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (canModify)
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert, color: palette.muted),
                onSelected: (v) {
                  if (v == 'toggle') onToggleActive();
                  if (v == 'reset') onResetPassword();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'toggle',
                    child: Text(admin.active ? 'Disable' : 'Enable'),
                  ),
                  const PopupMenuItem(
                    value: 'reset',
                    child: Text('Reset password'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final Color color;
  const _Chip({required this.label, required this.color});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

/// ─── Add platform admin dialog ─────────────────────────────────
Future<void> _openAddDialog(BuildContext context, WidgetRef ref) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _AddDialog(),
  );
  ref.invalidate(platformAdminsProvider);
}

class _AddDialog extends ConsumerStatefulWidget {
  const _AddDialog();
  @override
  ConsumerState<_AddDialog> createState() => _AddDialogState();
}

class _AddDialogState extends ConsumerState<_AddDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;

  String _gen() {
    const chars =
        'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';
    final rand = DateTime.now().millisecondsSinceEpoch;
    final buf = StringBuffer();
    for (int i = 0; i < 10; i++) {
      buf.write(chars[(rand + i * 31) % chars.length]);
    }
    return buf.toString();
  }

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await ref.read(platformApiProvider).createAdmin(
            CreatePlatformAdminRequest(
              name: _name.text.trim(),
              email: _email.text.trim(),
              phone: _phone.text.trim(),
              password: _password.text,
            ),
          );
      if (!mounted) return;
      final phone = _phone.text.trim();
      final pw = _password.text;
      Navigator.pop(context);
      await _showCreds(context, phone, pw);
    } on DioException catch (e) {
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Failed to create platform admin.';
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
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
        constraints: const BoxConstraints(maxWidth: 460),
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
                    const Icon(Icons.admin_panel_settings, size: 20),
                    const SizedBox(width: 8),
                    const Text('Invite platform admin',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800)),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Platform admins can onboard new shops on your behalf. They cannot manage other admins.',
                  style: TextStyle(
                      fontSize: 12, color: context.palette.muted),
                ),
                const SizedBox(height: 14),
                _FormLabel('Full name *'),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _name,
                  validator: (v) =>
                      (v == null || v.trim().length < 2) ? 'Required' : null,
                ),
                const SizedBox(height: 10),
                _FormLabel('Email *'),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) {
                    final t = v?.trim() ?? '';
                    if (t.isEmpty) return 'Required';
                    if (!t.contains('@') || !t.contains('.')) {
                      return 'Enter a valid email';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                _FormLabel('Phone *'),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(12),
                  ],
                  validator: (v) =>
                      (v == null || v.trim().length < 6)
                          ? 'Enter a valid phone'
                          : null,
                ),
                const SizedBox(height: 10),
                _FormLabel('Temporary password *'),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _password,
                  validator: (v) =>
                      (v == null || v.length < 6) ? 'Min 6 chars' : null,
                  decoration: InputDecoration(
                    suffixIcon: IconButton(
                      tooltip: 'Generate',
                      icon: const Icon(Icons.password, size: 18),
                      onPressed: () =>
                          setState(() => _password.text = _gen()),
                    ),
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
                        : const Icon(Icons.check),
                    label: Text(_loading ? 'Creating…' : 'Create admin'),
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

Future<void> _showCreds(
    BuildContext context, String phone, String password) async {
  await showDialog<void>(
    context: context,
    builder: (_) => AlertDialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: const [
          Icon(Icons.check_circle, color: Color(0xFF22C55E)),
          SizedBox(width: 10),
          Text('Platform admin created'),
        ],
      ),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Share these credentials. They can change the password after first login.',
              style: TextStyle(fontSize: 13.5, height: 1.5),
            ),
            const SizedBox(height: 14),
            _CopyRow(label: 'Phone', value: phone),
            const SizedBox(height: 8),
            _CopyRow(label: 'Password', value: password),
          ],
        ),
      ),
      actions: [
        FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done')),
      ],
    ),
  );
}

class _CopyRow extends StatelessWidget {
  final String label;
  final String value;
  const _CopyRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: context.palette.surface2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.palette.border),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 78,
            child: Text(label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: context.palette.muted,
                )),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                fontFamily: 'monospace',
              ),
            ),
          ),
          IconButton(
            tooltip: 'Copy',
            icon: const Icon(Icons.copy, size: 16),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: value));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('$label copied'),
                    behavior: SnackBarBehavior.floating,
                    duration: const Duration(seconds: 1),
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }
}

/// ─── Reset password dialog ─────────────────────────────────────
Future<void> _openResetDialog(
    BuildContext context, WidgetRef ref, PlatformAdmin a) async {
  final ctrl = TextEditingController();
  const chars =
      'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';
  final rand = DateTime.now().millisecondsSinceEpoch;
  final buf = StringBuffer();
  for (int i = 0; i < 10; i++) {
    buf.write(chars[(rand + i * 31) % chars.length]);
  }
  ctrl.text = buf.toString();

  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('Reset password for ${a.name}'),
      content: SizedBox(
        width: 360,
        child: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'New password'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Reset'),
        ),
      ],
    ),
  );
  if (ok != true) return;

  try {
    await ref
        .read(platformApiProvider)
        .updateAdmin(a.id, password: ctrl.text);
    if (context.mounted) {
      ref.invalidate(platformAdminsProvider);
      await _showCreds(context, a.phone, ctrl.text);
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$e')));
    }
  }
}

class _FormLabel extends StatelessWidget {
  final String text;
  const _FormLabel(this.text);
  @override
  Widget build(BuildContext context) {
    return Text(text,
        style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: context.palette.muted));
  }
}
