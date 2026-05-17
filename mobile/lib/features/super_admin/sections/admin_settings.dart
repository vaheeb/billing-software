import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../auth/auth_controller.dart';
import '../platform_api.dart';

class AdminSettingsScreen extends ConsumerWidget {
  const AdminSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final auth = ref.watch(authControllerProvider);
    final isSuper =
        auth is AuthSignedIn && auth.user.platformRole == 'SUPER_ADMIN';

    return Container(
      color: palette.bg,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('Settings',
              style:
                  TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(
            'Manage your account, platform configuration, and support details.',
            style: TextStyle(fontSize: 13, color: palette.muted),
          ),
          const SizedBox(height: 20),
          const _ProfileSection(),
          const SizedBox(height: 16),
          const _SecuritySection(),
          const SizedBox(height: 16),
          _PlatformSection(editable: isSuper),
          const SizedBox(height: 16),
          const _AppearanceSection(),
          const SizedBox(height: 16),
          const _AboutSection(),
          const SizedBox(height: 16),
          const _DangerSection(),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

/// ─── Shared section scaffolding ───────────────────────────────
class _Section extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  final Color iconColor;
  final List<Widget> children;
  final List<Widget>? actions;
  const _Section({
    required this.title,
    required this.icon,
    required this.children,
    this.iconColor = VybixColors.primary,
    this.subtitle,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, color: iconColor, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700)),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(subtitle!,
                            style: TextStyle(
                                fontSize: 12,
                                color: context.palette.muted)),
                      ],
                    ],
                  ),
                ),
                if (actions != null) ...actions!,
              ],
            ),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _KVRow extends StatelessWidget {
  final String label;
  final String value;
  final Widget? trailing;
  const _KVRow(
      {required this.label, required this.value, this.trailing});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Text(label,
                style: TextStyle(
                  fontSize: 12.5,
                  color: palette.muted,
                  fontWeight: FontWeight.w600,
                )),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                  fontSize: 13.5, fontWeight: FontWeight.w700),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: context.palette.muted,
          )),
    );
  }
}

/// ─── Profile section ─────────────────────────────────────────
class _ProfileSection extends ConsumerWidget {
  const _ProfileSection();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    if (auth is! AuthSignedIn) return const SizedBox.shrink();
    final user = auth.user;
    final roleLabel = user.platformRole == 'SUPER_ADMIN'
        ? 'Super Admin'
        : 'Platform Admin';
    return _Section(
      title: 'My Profile',
      subtitle: 'Your personal details.',
      icon: Icons.person_outline,
      actions: [
        TextButton.icon(
          onPressed: () => _openEditProfileDialog(context, ref, user),
          icon: const Icon(Icons.edit, size: 16),
          label: const Text('Edit'),
        ),
      ],
      children: [
        _KVRow(label: 'Name', value: user.name),
        Divider(color: context.palette.border, height: 1),
        _KVRow(label: 'Email', value: user.email ?? '—'),
        Divider(color: context.palette.border, height: 1),
        _KVRow(label: 'Phone', value: user.phone),
        Divider(color: context.palette.border, height: 1),
        _KVRow(
          label: 'Role',
          value: roleLabel,
          trailing: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: (user.platformRole == 'SUPER_ADMIN'
                      ? const Color(0xFFEC4899)
                      : VybixColors.primary)
                  .withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(roleLabel,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: user.platformRole == 'SUPER_ADMIN'
                      ? const Color(0xFFEC4899)
                      : VybixColors.primary,
                )),
          ),
        ),
      ],
    );
  }
}

Future<void> _openEditProfileDialog(
    BuildContext context, WidgetRef ref, AuthUser user) async {
  final name = TextEditingController(text: user.name);
  final email = TextEditingController(text: user.email ?? '');
  final phone = TextEditingController(text: user.phone);
  bool loading = false;

  await showDialog<void>(
    context: context,
    builder: (_) => StatefulBuilder(builder: (ctx, setState) {
      return Dialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.edit, size: 20),
                    const SizedBox(width: 8),
                    const Text('Edit profile',
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800)),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const _FieldLabel('Name *'),
                TextField(controller: name),
                const SizedBox(height: 12),
                const _FieldLabel('Email *'),
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 12),
                const _FieldLabel('Phone *'),
                TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(12),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 46,
                  child: FilledButton.icon(
                    onPressed: loading
                        ? null
                        : () async {
                            setState(() => loading = true);
                            try {
                              await ref
                                  .read(platformApiProvider)
                                  .updateProfile(
                                    name: name.text.trim(),
                                    email: email.text.trim(),
                                    phone: phone.text.trim(),
                                  );
                              // Refresh user via auth boot
                              await ref
                                  .read(authControllerProvider.notifier)
                                  .reloadMe();
                              if (ctx.mounted) {
                                Navigator.pop(ctx);
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  const SnackBar(
                                      content: Text('Profile updated')),
                                );
                              }
                            } on DioException catch (e) {
                              final msg = (e.response?.data is Map &&
                                      (e.response!.data['message']
                                          is String))
                                  ? e.response!.data['message'] as String
                                  : 'Update failed';
                              if (ctx.mounted) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(content: Text(msg)));
                              }
                            } finally {
                              if (ctx.mounted) {
                                setState(() => loading = false);
                              }
                            }
                          },
                    icon: loading
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.check),
                    label: Text(loading ? 'Saving…' : 'Save'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }),
  );
}

/// ─── Security section ────────────────────────────────────────
class _SecuritySection extends ConsumerWidget {
  const _SecuritySection();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _Section(
      title: 'Security',
      subtitle: 'Protect your account.',
      icon: Icons.lock_outline,
      iconColor: const Color(0xFFF59E0B),
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: context.palette.surface2,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.key,
                color: context.palette.muted, size: 18),
          ),
          title: const Text('Change password',
              style: TextStyle(
                  fontSize: 13.5, fontWeight: FontWeight.w700)),
          subtitle: Text('Rotate every few months for best security.',
              style: TextStyle(
                  fontSize: 11.5, color: context.palette.muted)),
          trailing: TextButton(
            onPressed: () => _openChangePasswordDialog(context, ref),
            child: const Text('Change'),
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: context.palette.surface2,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.logout,
                color: const Color(0xFFEF4444), size: 18),
          ),
          title: const Text('Sign out',
              style: TextStyle(
                  fontSize: 13.5, fontWeight: FontWeight.w700)),
          subtitle: Text('End your session on this device.',
              style: TextStyle(
                  fontSize: 11.5, color: context.palette.muted)),
          trailing: TextButton(
            onPressed: () =>
                ref.read(authControllerProvider.notifier).logout(),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFEF4444),
            ),
            child: const Text('Sign out'),
          ),
        ),
      ],
    );
  }
}

Future<void> _openChangePasswordDialog(
    BuildContext context, WidgetRef ref) async {
  final current = TextEditingController();
  final pw1 = TextEditingController();
  final pw2 = TextEditingController();
  bool loading = false;
  String? error;
  await showDialog<void>(
    context: context,
    builder: (_) => StatefulBuilder(builder: (ctx, setState) {
      return Dialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.key, size: 20),
                    const SizedBox(width: 8),
                    const Text('Change password',
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800)),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const _FieldLabel('Current password *'),
                TextField(controller: current, obscureText: true),
                const SizedBox(height: 12),
                const _FieldLabel('New password *'),
                TextField(controller: pw1, obscureText: true),
                const SizedBox(height: 12),
                const _FieldLabel('Confirm new password *'),
                TextField(controller: pw2, obscureText: true),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline,
                            color: Color(0xFFEF4444), size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(error!,
                              style: const TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  height: 46,
                  child: FilledButton.icon(
                    onPressed: loading
                        ? null
                        : () async {
                            setState(() => error = null);
                            if (pw1.text.length < 6) {
                              setState(() =>
                                  error = 'Password must be at least 6 chars.');
                              return;
                            }
                            if (pw1.text != pw2.text) {
                              setState(() =>
                                  error = 'Passwords do not match.');
                              return;
                            }
                            setState(() => loading = true);
                            try {
                              await ref
                                  .read(platformApiProvider)
                                  .changePassword(
                                    currentPassword: current.text,
                                    newPassword: pw1.text,
                                  );
                              if (ctx.mounted) {
                                Navigator.pop(ctx);
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  const SnackBar(
                                    content: Text('Password changed'),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              }
                            } on DioException catch (e) {
                              final msg = (e.response?.data is Map &&
                                      (e.response!.data['message']
                                          is String))
                                  ? e.response!.data['message'] as String
                                  : 'Change failed';
                              setState(() => error = msg);
                            } finally {
                              if (ctx.mounted) {
                                setState(() => loading = false);
                              }
                            }
                          },
                    icon: loading
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.check),
                    label: Text(loading ? 'Saving…' : 'Change password'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }),
  );
}

/// ─── Platform configuration (super-admin editable) ──────────
class _PlatformSection extends ConsumerWidget {
  final bool editable;
  const _PlatformSection({required this.editable});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(platformSettingsProvider);
    return _Section(
      title: 'Platform Configuration',
      subtitle:
          'Defaults used across the platform and support info shown to shops.',
      icon: Icons.tune,
      iconColor: const Color(0xFF06B6D4),
      actions: editable
          ? [
              TextButton.icon(
                onPressed: () => async.whenData(
                    (s) => _openEditPlatformDialog(context, ref, s)),
                icon: const Icon(Icons.edit, size: 16),
                label: const Text('Edit'),
              ),
            ]
          : null,
      children: [
        async.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Center(
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: VybixColors.primary)),
          ),
          error: (e, _) => Text('$e'),
          data: (s) => Column(
            children: [
              _KVRow(label: 'Platform name', value: s.platformName),
              Divider(color: context.palette.border, height: 1),
              _KVRow(
                  label: 'Free trial days', value: '${s.trialDays} days'),
              Divider(color: context.palette.border, height: 1),
              _KVRow(label: 'Support email', value: s.supportEmail ?? '—'),
              Divider(color: context.palette.border, height: 1),
              _KVRow(label: 'Support phone', value: s.supportPhone ?? '—'),
              Divider(color: context.palette.border, height: 1),
              _KVRow(
                  label: 'Support website',
                  value: s.supportWebsite ?? '—'),
              Divider(color: context.palette.border, height: 1),
              _KVRow(label: 'Terms URL', value: s.termsUrl ?? '—'),
              Divider(color: context.palette.border, height: 1),
              _KVRow(label: 'Privacy URL', value: s.privacyUrl ?? '—'),
            ],
          ),
        ),
        if (!editable) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.info_outline,
                  size: 14, color: context.palette.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Only Super Admin can change platform configuration.',
                  style: TextStyle(
                      fontSize: 11.5, color: context.palette.muted),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

Future<void> _openEditPlatformDialog(
    BuildContext context, WidgetRef ref, PlatformSettings s) async {
  final name = TextEditingController(text: s.platformName);
  final trial = TextEditingController(text: '${s.trialDays}');
  final email = TextEditingController(text: s.supportEmail ?? '');
  final phone = TextEditingController(text: s.supportPhone ?? '');
  final web = TextEditingController(text: s.supportWebsite ?? '');
  final terms = TextEditingController(text: s.termsUrl ?? '');
  final privacy = TextEditingController(text: s.privacyUrl ?? '');
  bool loading = false;

  await showDialog<void>(
    context: context,
    builder: (_) => StatefulBuilder(builder: (ctx, setState) {
      return Dialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.tune, size: 20),
                      const SizedBox(width: 8),
                      const Text('Platform configuration',
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800)),
                      const Spacer(),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const _FieldLabel('Platform name'),
                  TextField(controller: name),
                  const SizedBox(height: 12),
                  const _FieldLabel('Free trial days'),
                  TextField(
                    controller: trial,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly
                    ],
                  ),
                  const SizedBox(height: 12),
                  const _FieldLabel('Support email'),
                  TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                  ),
                  const SizedBox(height: 12),
                  const _FieldLabel('Support phone'),
                  TextField(controller: phone),
                  const SizedBox(height: 12),
                  const _FieldLabel('Support website'),
                  TextField(controller: web),
                  const SizedBox(height: 12),
                  const _FieldLabel('Terms of service URL'),
                  TextField(controller: terms),
                  const SizedBox(height: 12),
                  const _FieldLabel('Privacy policy URL'),
                  TextField(controller: privacy),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 46,
                    child: FilledButton.icon(
                      onPressed: loading
                          ? null
                          : () async {
                              setState(() => loading = true);
                              try {
                                await ref
                                    .read(platformApiProvider)
                                    .updateSettings(
                                      UpdatePlatformSettingsRequest(
                                        platformName: name.text.trim(),
                                        trialDays:
                                            int.tryParse(trial.text) ??
                                                s.trialDays,
                                        supportEmail:
                                            email.text.trim().isEmpty
                                                ? null
                                                : email.text.trim(),
                                        supportPhone:
                                            phone.text.trim().isEmpty
                                                ? null
                                                : phone.text.trim(),
                                        supportWebsite:
                                            web.text.trim().isEmpty
                                                ? null
                                                : web.text.trim(),
                                        termsUrl: terms.text.trim().isEmpty
                                            ? null
                                            : terms.text.trim(),
                                        privacyUrl:
                                            privacy.text.trim().isEmpty
                                                ? null
                                                : privacy.text.trim(),
                                      ),
                                    );
                                ref.invalidate(platformSettingsProvider);
                                if (ctx.mounted) {
                                  Navigator.pop(ctx);
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    const SnackBar(
                                        content:
                                            Text('Settings updated')),
                                  );
                                }
                              } on DioException catch (e) {
                                final msg = (e.response?.data is Map &&
                                        (e.response!.data['message']
                                            is String))
                                    ? e.response!.data['message'] as String
                                    : 'Save failed';
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(content: Text(msg)));
                                }
                              } finally {
                                if (ctx.mounted) {
                                  setState(() => loading = false);
                                }
                              }
                            },
                      icon: loading
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.check),
                      label: Text(loading ? 'Saving…' : 'Save settings'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }),
  );
}

/// ─── Appearance section ─────────────────────────────────────
class _AppearanceSection extends ConsumerWidget {
  const _AppearanceSection();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final isDark = mode == ThemeMode.dark;
    return _Section(
      title: 'Appearance',
      subtitle: 'Theme and display preferences.',
      icon: Icons.palette_outlined,
      iconColor: const Color(0xFF8B5CF6),
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: context.palette.surface2,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isDark ? Icons.dark_mode : Icons.light_mode,
              color: context.palette.muted,
              size: 18,
            ),
          ),
          title: const Text('Theme',
              style: TextStyle(
                  fontSize: 13.5, fontWeight: FontWeight.w700)),
          subtitle: Text(isDark ? 'Dark mode' : 'Light mode',
              style: TextStyle(
                  fontSize: 11.5, color: context.palette.muted)),
          trailing: Switch(
            value: isDark,
            onChanged: (_) =>
                ref.read(themeModeProvider.notifier).toggle(),
          ),
        ),
      ],
    );
  }
}

/// ─── About section ──────────────────────────────────────────
class _AboutSection extends ConsumerWidget {
  const _AboutSection();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(platformStatsProvider);
    return _Section(
      title: 'About',
      subtitle: 'Platform status and version.',
      icon: Icons.info_outline,
      iconColor: const Color(0xFF22C55E),
      children: [
        _KVRow(label: 'App version', value: '0.1.0 (dev)'),
        Divider(color: context.palette.border, height: 1),
        statsAsync.when(
          loading: () => const SizedBox(
            height: 44,
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
          error: (e, _) => _KVRow(label: 'Shops', value: 'error'),
          data: (s) => Column(
            children: [
              _KVRow(label: 'Total shops', value: '${s.total}'),
              Divider(color: context.palette.border, height: 1),
              _KVRow(label: 'Active', value: '${s.active}'),
              Divider(color: context.palette.border, height: 1),
              _KVRow(label: 'On trial', value: '${s.trial}'),
              Divider(color: context.palette.border, height: 1),
              _KVRow(label: 'Suspended', value: '${s.suspended}'),
            ],
          ),
        ),
      ],
    );
  }
}

/// ─── Danger zone ────────────────────────────────────────────
class _DangerSection extends ConsumerWidget {
  const _DangerSection();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color:
                        const Color(0xFFEF4444).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(Icons.warning_amber_rounded,
                      color: Color(0xFFEF4444), size: 18),
                ),
                const SizedBox(width: 10),
                const Text('Danger zone',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFEF4444),
                    )),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Irreversible or destructive actions will live here — exports, account deletion, mass status changes. Coming soon.',
              style: TextStyle(
                  fontSize: 12.5,
                  color: context.palette.muted,
                  height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}
