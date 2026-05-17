import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../api/api_client.dart';
import '../../app/theme.dart';
import '../auth/auth_controller.dart';
import '../billing/pricing_screen.dart';
import '../print/print_models.dart';
import '../print/print_preview_screen.dart';
import '../whatsapp/whatsapp_settings_section.dart';
import 'shop_settings_api.dart';

/// ─── Top-level Settings shell ──────────────────────────────
///
/// Modern desktop-style settings: a fixed-width left sidebar with
/// grouped categories, a content pane on the right that swaps based on
/// the selected category. On narrow screens (< 920 px) the sidebar
/// collapses into a horizontal rail at the top.
class ShopSettingsScreen extends ConsumerWidget {
  const ShopSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final tab = ref.watch(_settingsTabProvider);
    final isWide = MediaQuery.of(context).size.width >= 920;

    return Container(
      color: palette.bg,
      child: isWide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(width: 248, child: _SettingsSidebar()),
                VerticalDivider(width: 1, color: palette.border),
                Expanded(child: _SettingsContent(tab: tab)),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SettingsHorizontalRail(),
                Divider(height: 1, color: palette.border),
                Expanded(child: _SettingsContent(tab: tab)),
              ],
            ),
    );
  }
}

/// ─── Settings tab state ────────────────────────────────────
enum _SettingsTab {
  profile,
  security,
  shopInfo,
  gst,
  print,
  whatsapp,
  subscription,
  support,
  appearance,
  about,
}

extension _SettingsTabMeta on _SettingsTab {
  String get label => switch (this) {
        _SettingsTab.profile => 'Profile',
        _SettingsTab.security => 'Sign-in & security',
        _SettingsTab.shopInfo => 'Shop information',
        _SettingsTab.gst => 'GST',
        _SettingsTab.print => 'Receipts & print',
        _SettingsTab.whatsapp => 'WhatsApp',
        _SettingsTab.subscription => 'Subscription',
        _SettingsTab.support => 'Help & support',
        _SettingsTab.appearance => 'Appearance',
        _SettingsTab.about => 'About',
      };

  IconData get icon => switch (this) {
        _SettingsTab.profile => Icons.person_outline,
        _SettingsTab.security => Icons.lock_outline,
        _SettingsTab.shopInfo => Icons.storefront_outlined,
        _SettingsTab.gst => Icons.account_balance_outlined,
        _SettingsTab.print => Icons.print_outlined,
        _SettingsTab.whatsapp => Icons.chat_bubble_outline,
        _SettingsTab.subscription => Icons.workspace_premium_outlined,
        _SettingsTab.support => Icons.support_agent_outlined,
        _SettingsTab.appearance => Icons.palette_outlined,
        _SettingsTab.about => Icons.info_outline,
      };

  Color get accent => switch (this) {
        _SettingsTab.profile => VybixColors.primary,
        _SettingsTab.security => const Color(0xFFEF4444),
        _SettingsTab.shopInfo => const Color(0xFF8B5CF6),
        _SettingsTab.gst => const Color(0xFF10B981),
        _SettingsTab.print => const Color(0xFF06B6D4),
        _SettingsTab.whatsapp => const Color(0xFF25D366), // WhatsApp green
        _SettingsTab.subscription => const Color(0xFFF59E0B),
        _SettingsTab.support => const Color(0xFFEC4899),
        _SettingsTab.appearance => const Color(0xFF6366F1),
        _SettingsTab.about => const Color(0xFF64748B),
      };
}

/// Sidebar groupings — each `_TabGroup` is a header with N tabs underneath.
class _TabGroup {
  final String header;
  final List<_SettingsTab> tabs;
  const _TabGroup(this.header, this.tabs);
}

const _settingsGroups = <_TabGroup>[
  _TabGroup('Account', [_SettingsTab.profile, _SettingsTab.security]),
  _TabGroup('Shop', [_SettingsTab.shopInfo, _SettingsTab.gst]),
  _TabGroup('Receipts', [_SettingsTab.print]),
  _TabGroup('Messaging', [_SettingsTab.whatsapp]),
  _TabGroup('Billing', [_SettingsTab.subscription]),
  _TabGroup('Help', [_SettingsTab.support]),
  _TabGroup('App', [_SettingsTab.appearance, _SettingsTab.about]),
];

class _SettingsTabController extends Notifier<_SettingsTab> {
  @override
  _SettingsTab build() => _SettingsTab.profile;
  void go(_SettingsTab t) => state = t;
}

final _settingsTabProvider =
    NotifierProvider<_SettingsTabController, _SettingsTab>(
  _SettingsTabController.new,
);

/// ─── Sidebar (wide layout) ─────────────────────────────────
class _SettingsSidebar extends ConsumerWidget {
  const _SettingsSidebar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final selected = ref.watch(_settingsTabProvider);
    return Container(
      color: palette.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Settings',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Account, shop, and app preferences.',
                  style:
                      TextStyle(fontSize: 12, color: palette.muted),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 24),
              children: [
                for (final group in _settingsGroups) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 12, 10, 6),
                    child: Text(
                      group.header.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        color: palette.muted,
                      ),
                    ),
                  ),
                  for (final t in group.tabs)
                    _SidebarTile(
                      tab: t,
                      selected: t == selected,
                      onTap: () =>
                          ref.read(_settingsTabProvider.notifier).go(t),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarTile extends StatefulWidget {
  final _SettingsTab tab;
  final bool selected;
  final VoidCallback onTap;
  const _SidebarTile({
    required this.tab,
    required this.selected,
    required this.onTap,
  });
  @override
  State<_SidebarTile> createState() => _SidebarTileState();
}

class _SidebarTileState extends State<_SidebarTile> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final selected = widget.selected;
    final accent = widget.tab.accent;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: const EdgeInsets.symmetric(
              horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.12)
                : (_hover
                    ? palette.surface2.withValues(alpha: 0.6)
                    : Colors.transparent),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: selected
                      ? accent.withValues(alpha: 0.18)
                      : palette.surface2.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  widget.tab.icon,
                  size: 15,
                  color: selected ? accent : palette.muted,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.tab.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight:
                        selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected
                        ? Theme.of(context).textTheme.bodyLarge?.color
                        : palette.muted,
                  ),
                ),
              ),
              if (selected)
                Container(
                  width: 4,
                  height: 18,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [accent, accent.withValues(alpha: 0.4)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ─── Horizontal rail (narrow layout) ───────────────────────
class _SettingsHorizontalRail extends ConsumerWidget {
  const _SettingsHorizontalRail();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final selected = ref.watch(_settingsTabProvider);
    final flat = _settingsGroups.expand((g) => g.tabs).toList();
    return Container(
      color: palette.surface,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Text(
              'Settings',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: flat.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final t = flat[i];
                final on = t == selected;
                return GestureDetector(
                  onTap: () =>
                      ref.read(_settingsTabProvider.notifier).go(t),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: on
                          ? t.accent.withValues(alpha: 0.16)
                          : palette.surface2,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: on
                            ? t.accent.withValues(alpha: 0.5)
                            : palette.border,
                        width: on ? 1.0 : 0.6,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(t.icon,
                            size: 14,
                            color: on ? t.accent : palette.muted),
                        const SizedBox(width: 6),
                        Text(
                          t.label,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: on
                                ? t.accent
                                : palette.muted,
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
    );
  }
}

/// ─── Content router ────────────────────────────────────────
///
/// Swaps the appropriate section widget based on the active tab. The
/// shop-info / GST / print / subscription / support sections need the
/// `MyShopBundle` from the API, so when one of those is selected we wrap
/// them in the `myShopProvider` async-gate (loading / error / data).
class _SettingsContent extends ConsumerWidget {
  final _SettingsTab tab;
  const _SettingsContent({required this.tab});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final auth = ref.watch(authControllerProvider);
    final canManage = auth is AuthSignedIn &&
        auth.user.permissions.contains('settings.manage');

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(myShopProvider),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(28, 26, 28, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ContentHeader(tab: tab),
            const SizedBox(height: 18),
            switch (tab) {
              _SettingsTab.profile => const _ProfileSection(),
              _SettingsTab.security => const _SecuritySection(),
              _SettingsTab.appearance => const _AppearanceSection(),
              _SettingsTab.about => const _AboutSection(),
              _SettingsTab.whatsapp =>
                WhatsAppSettingsSection(canManage: canManage),
              _SettingsTab.shopInfo ||
              _SettingsTab.gst ||
              _SettingsTab.print ||
              _SettingsTab.subscription ||
              _SettingsTab.support =>
                _ShopBackedSection(tab: tab, canManage: canManage),
            },
            const SizedBox(height: 30),
            Center(
              child: Text(
                'Tip — pull down to refresh shop data.',
                style: TextStyle(fontSize: 11.5, color: palette.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContentHeader extends StatelessWidget {
  final _SettingsTab tab;
  const _ContentHeader({required this.tab});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: tab.accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(tab.icon, size: 19, color: tab.accent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tab.label,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                _subtitleFor(tab),
                style:
                    TextStyle(fontSize: 12.5, color: palette.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _subtitleFor(_SettingsTab t) => switch (t) {
        _SettingsTab.profile =>
          'Your name, phone and login details for this account.',
        _SettingsTab.security =>
          'Update your password and review active sessions.',
        _SettingsTab.shopInfo =>
          'Shop name, GSTIN, address and contact details printed on receipts.',
        _SettingsTab.gst =>
          'Master switch for tax calculation across every new bill.',
        _SettingsTab.print =>
          'Pick paper size, template and a footer line for printed receipts.',
        _SettingsTab.whatsapp =>
          'Auto-message customers + alerts via WhatsApp Business.',
        _SettingsTab.subscription =>
          'Your current Vybix plan and billing status.',
        _SettingsTab.support =>
          'How to reach the Vybix team for help and feedback.',
        _SettingsTab.appearance =>
          'Theme and display preferences for this device.',
        _SettingsTab.about =>
          'App version, build info and licence credits.',
      };
}

/// Wrapper that resolves `myShopProvider` once and renders the selected
/// shop-backed section on success.
class _ShopBackedSection extends ConsumerWidget {
  final _SettingsTab tab;
  final bool canManage;
  const _ShopBackedSection({required this.tab, required this.canManage});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myShopProvider);
    return async.when(
      loading: () => const _LoadingCard(),
      error: (e, _) => _ErrorCard('$e'),
      data: (b) => switch (tab) {
        _SettingsTab.shopInfo =>
          _ShopSection(bundle: b, editable: canManage),
        _SettingsTab.gst => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _GstSection(shop: b.shop, editable: canManage),
              const SizedBox(height: 14),
              _DiscountAlertSection(
                  shop: b.shop, editable: canManage),
            ],
          ),
        _SettingsTab.print => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PrintSetupSection(shop: b.shop, editable: canManage),
              const SizedBox(height: 14),
              _PrintersSection(shop: b.shop, editable: canManage),
            ],
          ),
        _SettingsTab.subscription => _SubscriptionSection(shop: b.shop),
        _SettingsTab.support => _SupportSection(platform: b.platform),
        _ => const SizedBox.shrink(),
      },
    );
  }
}

/// ─── Shared building blocks ─────────────────────────────────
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
  const _KVRow({required this.label, required this.value, this.trailing});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Text(label,
                style: TextStyle(
                    fontSize: 12.5,
                    color: context.palette.muted,
                    fontWeight: FontWeight.w600)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w700),
                overflow: TextOverflow.ellipsis),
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
              color: context.palette.muted)),
    );
  }
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard();
  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 36),
        child: Center(
          child: CircularProgressIndicator(
              strokeWidth: 2, color: VybixColors.primary),
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  final String msg;
  const _ErrorCard(this.msg);
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(msg,
            style: TextStyle(color: context.palette.muted)),
      ),
    );
  }
}

/// ─── Profile ─────────────────────────────────────────────────
class _ProfileSection extends ConsumerWidget {
  const _ProfileSection();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    if (auth is! AuthSignedIn) return const SizedBox.shrink();
    final user = auth.user;
    final roleName = user.roleLabel;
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
        _KVRow(label: 'Phone', value: user.phone),
        Divider(color: context.palette.border, height: 1),
        _KVRow(label: 'Email', value: user.email ?? '—'),
        Divider(color: context.palette.border, height: 1),
        _KVRow(
          label: 'Role',
          value: roleName,
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: VybixColors.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(roleName,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: VybixColors.primary,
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
                        onPressed: () => Navigator.pop(ctx)),
                  ],
                ),
                const SizedBox(height: 10),
                const _FieldLabel('Name *'),
                TextField(controller: name),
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
                const SizedBox(height: 12),
                const _FieldLabel('Email'),
                TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress),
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
                                  .read(shopSettingsApiProvider)
                                  .updateProfile(
                                    name: name.text.trim(),
                                    email: email.text.trim(),
                                    phone: phone.text.trim(),
                                  );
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

/// ─── Security ───────────────────────────────────────────────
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
          subtitle: Text('Rotate every few months.',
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
            child: const Icon(Icons.logout,
                color: Color(0xFFEF4444), size: 18),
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
                foregroundColor: const Color(0xFFEF4444)),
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
                            fontSize: 17, fontWeight: FontWeight.w800)),
                    const Spacer(),
                    IconButton(
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: () => Navigator.pop(ctx)),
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
                    child: Row(children: [
                      const Icon(Icons.error_outline,
                          color: Color(0xFFEF4444), size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(error!,
                              style: const TextStyle(fontSize: 12))),
                    ]),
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
                              setState(() => error = 'Passwords do not match.');
                              return;
                            }
                            setState(() => loading = true);
                            try {
                              await ref
                                  .read(shopSettingsApiProvider)
                                  .changePassword(
                                    currentPassword: current.text,
                                    newPassword: pw1.text,
                                  );
                              if (ctx.mounted) {
                                Navigator.pop(ctx);
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  const SnackBar(
                                      content: Text('Password changed')),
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

/// ─── Shop info (owner editable) ─────────────────────────────
class _ShopSection extends ConsumerWidget {
  final MyShopBundle bundle;
  final bool editable;
  const _ShopSection({required this.bundle, required this.editable});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shop = bundle.shop;
    final palette = context.palette;
    final logoUrl = absoluteUrl(shop.logoUrl);
    final typeMeta = switch (shop.shopType) {
      'MOBILE' => (label: 'Mobile Shop', icon: Icons.smartphone),
      'COMPUTER' => (label: 'Computer Shop', icon: Icons.laptop_mac),
      _ => (label: 'Mobile & Computer', icon: Icons.devices_other),
    };

    return _Section(
      title: 'Shop Information',
      subtitle: 'Details shown on invoices and to customers.',
      icon: Icons.storefront_outlined,
      iconColor: const Color(0xFF22C55E),
      actions: editable
          ? [
              TextButton.icon(
                onPressed: () => _openEditShopDialog(context, ref, shop),
                icon: const Icon(Icons.edit, size: 16),
                label: const Text('Edit'),
              ),
            ]
          : null,
      children: [
        // Logo row
        Row(
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: logoUrl == null ? null : Colors.white,
                gradient: logoUrl == null
                    ? const LinearGradient(colors: [
                        VybixColors.primary,
                        VybixColors.accent,
                      ])
                    : null,
                border: Border.all(color: palette.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: logoUrl != null
                  ? Image.network(
                      logoUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Center(
                        child: Text(
                          shop.name[0].toUpperCase(),
                          style: const TextStyle(
                              color: VybixColors.primary,
                              fontSize: 28,
                              fontWeight: FontWeight.w800),
                        ),
                      ),
                    )
                  : Center(
                      child: Text(
                        shop.name[0].toUpperCase(),
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w800),
                      ),
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(shop.name,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800),
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color:
                          VybixColors.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(typeMeta.icon,
                            size: 12, color: VybixColors.primary),
                        const SizedBox(width: 4),
                        Text(typeMeta.label,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: VybixColors.primary,
                            )),
                      ],
                    ),
                  ),
                  if (editable) ...[
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      onPressed: () => _changeLogo(context, ref),
                      icon: const Icon(Icons.photo_camera, size: 14),
                      label: const Text('Change logo'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 32),
                        padding:
                            const EdgeInsets.symmetric(horizontal: 10),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Divider(color: palette.border, height: 1),
        _KVRow(label: 'GSTIN', value: shop.gstin ?? '—'),
        Divider(color: palette.border, height: 1),
        _KVRow(label: 'Owner name', value: shop.ownerName),
        Divider(color: palette.border, height: 1),
        _KVRow(label: 'Owner phone', value: shop.ownerPhone),
        Divider(color: palette.border, height: 1),
        _KVRow(label: 'Owner email', value: shop.ownerEmail ?? '—'),
        Divider(color: palette.border, height: 1),
        _KVRow(label: 'Address', value: shop.addressLine ?? '—'),
        Divider(color: palette.border, height: 1),
        _KVRow(
            label: 'City',
            value:
                '${shop.city ?? "—"}${shop.pincode != null ? " · ${shop.pincode}" : ""}'),
        Divider(color: palette.border, height: 1),
        _KVRow(label: 'State', value: shop.state),
        Divider(color: palette.border, height: 1),
        Row(
          children: [
            const Icon(Icons.account_tree_outlined, size: 14),
            const SizedBox(width: 6),
            Text('${shop.branchCount} branch${shop.branchCount == 1 ? "" : "es"}',
                style: TextStyle(fontSize: 12, color: palette.muted)),
            const SizedBox(width: 14),
            const Icon(Icons.people_alt_outlined, size: 14),
            const SizedBox(width: 6),
            Text('${shop.userCount} user${shop.userCount == 1 ? "" : "s"}',
                style: TextStyle(fontSize: 12, color: palette.muted)),
            const SizedBox(width: 14),
            const Icon(Icons.receipt_long_outlined, size: 14),
            const SizedBox(width: 6),
            Text('${shop.invoiceCount} invoice${shop.invoiceCount == 1 ? "" : "s"}',
                style: TextStyle(fontSize: 12, color: palette.muted)),
          ],
        ),
        if (!editable) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.info_outline,
                  size: 14, color: palette.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Only users with the "Settings" permission can edit shop info.',
                  style: TextStyle(fontSize: 11.5, color: palette.muted),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

Future<void> _changeLogo(BuildContext context, WidgetRef ref) async {
  final res = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
    withData: true,
  );
  final file = res?.files.firstOrNull;
  if (file == null || file.bytes == null) return;
  if (file.bytes!.length > 2 * 1024 * 1024) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Logo must be under 2 MB')),
      );
    }
    return;
  }
  try {
    await ref
        .read(shopSettingsApiProvider)
        .uploadLogo(file.bytes!, file.name);
    ref.invalidate(myShopProvider);
    await ref.read(authControllerProvider.notifier).reloadMe();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Logo updated')),
      );
    }
  } on DioException catch (e) {
    if (context.mounted) {
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Upload failed';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(msg)));
    }
  }
}

Future<void> _openEditShopDialog(
    BuildContext context, WidgetRef ref, MyShop shop) async {
  final name = TextEditingController(text: shop.name);
  final gstin = TextEditingController(text: shop.gstin ?? '');
  final ownerName = TextEditingController(text: shop.ownerName);
  final ownerPhone = TextEditingController(text: shop.ownerPhone);
  final ownerEmail = TextEditingController(text: shop.ownerEmail ?? '');
  final address = TextEditingController(text: shop.addressLine ?? '');
  final city = TextEditingController(text: shop.city ?? '');
  final state = TextEditingController(text: shop.state);
  final pincode = TextEditingController(text: shop.pincode ?? '');
  String type = shop.shopType;
  bool loading = false;

  await showDialog<void>(
    context: context,
    builder: (_) => StatefulBuilder(builder: (ctx, setState) {
      Widget label(String t) => Padding(
            padding: const EdgeInsets.only(bottom: 6, top: 10),
            child: Text(t,
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: ctx.palette.muted)),
          );
      Widget row(List<Widget> children) {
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

      return Dialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.storefront, size: 20),
                      const SizedBox(width: 8),
                      const Text('Edit shop information',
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
                  label('Shop name *'),
                  TextField(controller: name),
                  label('What does this shop sell?'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in const [
                        ('MOBILE', 'Mobile Shop', Icons.smartphone),
                        ('COMPUTER', 'Computer Shop', Icons.laptop_mac),
                        ('BOTH', 'Mobile & Computer',
                            Icons.devices_other),
                      ])
                        ChoiceChip(
                          avatar: Icon(t.$3,
                              size: 14,
                              color: type == t.$1
                                  ? VybixColors.primary
                                  : null),
                          label: Text(t.$2),
                          selected: type == t.$1,
                          onSelected: (_) =>
                              setState(() => type = t.$1),
                          selectedColor:
                              VybixColors.primary.withValues(alpha: 0.15),
                        ),
                    ],
                  ),
                  label('GSTIN'),
                  TextField(controller: gstin),
                  row([
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label('Owner name *'),
                        TextField(controller: ownerName),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label('Owner phone *'),
                        TextField(
                          controller: ownerPhone,
                          keyboardType: TextInputType.phone,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(12),
                          ],
                        ),
                      ],
                    ),
                  ]),
                  label('Owner email'),
                  TextField(
                      controller: ownerEmail,
                      keyboardType: TextInputType.emailAddress),
                  label('Address'),
                  TextField(controller: address),
                  row([
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label('City'),
                        TextField(controller: city),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label('State'),
                        TextField(controller: state),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label('Pincode'),
                        TextField(
                            controller: pincode,
                            keyboardType: TextInputType.number),
                      ],
                    ),
                  ]),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: loading
                          ? null
                          : () async {
                              setState(() => loading = true);
                              try {
                                await ref
                                    .read(shopSettingsApiProvider)
                                    .updateShop({
                                  'name': name.text.trim(),
                                  'shopType': type,
                                  'gstin':
                                      gstin.text.trim().isEmpty ? null : gstin.text.trim(),
                                  'ownerName': ownerName.text.trim(),
                                  'ownerPhone': ownerPhone.text.trim(),
                                  'ownerEmail': ownerEmail.text.trim().isEmpty
                                      ? null
                                      : ownerEmail.text.trim(),
                                  'addressLine':
                                      address.text.trim().isEmpty
                                          ? null
                                          : address.text.trim(),
                                  'city': city.text.trim().isEmpty
                                      ? null
                                      : city.text.trim(),
                                  'state': state.text.trim(),
                                  'pincode':
                                      pincode.text.trim().isEmpty
                                          ? null
                                          : pincode.text.trim(),
                                });
                                ref.invalidate(myShopProvider);
                                await ref
                                    .read(authControllerProvider.notifier)
                                    .reloadMe();
                                if (ctx.mounted) {
                                  Navigator.pop(ctx);
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    const SnackBar(
                                        content: Text(
                                            'Shop info updated')),
                                  );
                                }
                              } on DioException catch (e) {
                                final msg = (e.response?.data is Map &&
                                        (e.response!.data['message']
                                            is String))
                                    ? e.response!.data['message']
                                        as String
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
                      label: Text(loading ? 'Saving…' : 'Save shop info'),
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

/// ─── Print Setup ───────────────────────────────────────────
/// Lets the owner pick paper size + template + receipt footer.
/// Tapping "Preview & test" opens the live PDF preview screen
/// where they can also test-print to their printer.
/// ─── GST master switch ──────────────────────────────────────
/// Controls whether bills calculate CGST/SGST. Some shops aren't
/// GST-registered — this is their toggle. Owner-only edit.
class _GstSection extends ConsumerStatefulWidget {
  final MyShop shop;
  final bool editable;
  const _GstSection({required this.shop, required this.editable});
  @override
  ConsumerState<_GstSection> createState() => _GstSectionState();
}

class _GstSectionState extends ConsumerState<_GstSection> {
  bool _saving = false;

  Future<void> _toggle(bool v) async {
    if (!widget.editable || _saving) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(shopSettingsApiProvider)
          .updateShop({'gstEnabled': v});
      ref.invalidate(myShopProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          v
              ? 'GST is ON — invoices will calculate CGST/SGST.'
              : 'GST is OFF — new invoices will be billed without tax.',
        ),
        behavior: SnackBarBehavior.floating,
      ));
    } on DioException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.response?.data is Map &&
                (e.response!.data['message'] is String)
            ? e.response!.data['message'] as String
            : 'Could not update GST setting'),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final on = widget.shop.gstEnabled;
    return _Section(
      title: 'GST',
      subtitle:
          'Switch CGST / SGST on or off for every new bill. Existing bills are not affected.',
      icon: Icons.account_balance_outlined,
      iconColor: const Color(0xFF10B981),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: on
                ? const Color(0xFF10B981).withValues(alpha: 0.10)
                : palette.surface2,
            border: Border.all(
              color: on
                  ? const Color(0xFF10B981).withValues(alpha: 0.4)
                  : palette.border,
              width: on ? 1.0 : 0.6,
            ),
          ),
          child: Row(
            children: [
              Icon(
                on ? Icons.check_circle : Icons.toggle_off_outlined,
                size: 22,
                color: on
                    ? const Color(0xFF10B981)
                    : palette.muted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      on ? 'GST is ON' : 'GST is OFF',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      on
                          ? 'Each line picks up its product\'s tax rate. CGST + SGST appear on every bill.'
                          : 'No tax is added on new bills. Useful when the shop isn\'t GST-registered.',
                      style: TextStyle(
                          fontSize: 11.5,
                          color: palette.muted,
                          height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (_saving)
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: VybixColors.primary),
                )
              else
                Switch(
                  value: on,
                  onChanged: widget.editable ? _toggle : null,
                  activeThumbColor: const Color(0xFF10B981),
                ),
            ],
          ),
        ),
        if (!widget.editable) ...[
          const SizedBox(height: 8),
          Text(
            'Only the shop owner / a settings manager can change this.',
            style: TextStyle(fontSize: 11.5, color: palette.muted),
          ),
        ],
      ],
    );
  }
}

/// ─── Unusual-discount alert thresholds ─────────────────────
///
/// Both fields are independent — exceeding EITHER triggers an
/// `UNUSUAL_DISCOUNT` ALERT row in the activity log. Setting both to
/// 0 effectively disables the alert.
class _DiscountAlertSection extends ConsumerStatefulWidget {
  final MyShop shop;
  final bool editable;
  const _DiscountAlertSection({required this.shop, required this.editable});
  @override
  ConsumerState<_DiscountAlertSection> createState() =>
      _DiscountAlertSectionState();
}

class _DiscountAlertSectionState
    extends ConsumerState<_DiscountAlertSection> {
  late final _pctCtrl = TextEditingController(
      text: widget.shop.unusualDiscountPct.toStringAsFixed(0));
  late final _amtCtrl = TextEditingController(
      text: widget.shop.unusualDiscountAmount.toStringAsFixed(0));
  bool _saving = false;

  @override
  void dispose() {
    _pctCtrl.dispose();
    _amtCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(shopSettingsApiProvider).updateShop({
        'unusualDiscountPct':
            double.tryParse(_pctCtrl.text.trim()) ?? 0,
        'unusualDiscountAmount':
            double.tryParse(_amtCtrl.text.trim()) ?? 0,
      });
      ref.invalidate(myShopProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Discount alert thresholds saved'),
        behavior: SnackBarBehavior.floating,
      ));
    } on DioException catch (e) {
      if (!mounted) return;
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Could not save';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final dirty = (double.tryParse(_pctCtrl.text) ?? -1) !=
            widget.shop.unusualDiscountPct ||
        (double.tryParse(_amtCtrl.text) ?? -1) !=
            widget.shop.unusualDiscountAmount;
    return _Section(
      title: 'Unusual discount alerts',
      subtitle:
          'When a cashier applies a discount above either limit, the bill '
          'is flagged in Activity Logs. Set both to 0 to disable.',
      icon: Icons.local_offer_outlined,
      iconColor: const Color(0xFFEF4444),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Maximum discount %',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: palette.muted)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _pctCtrl,
                    enabled: widget.editable,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      suffixText: '%',
                      hintText: 'e.g. 15',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Maximum discount amount',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: palette.muted)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _amtCtrl,
                    enabled: widget.editable,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      prefixText: '₹ ',
                      hintText: 'e.g. 500',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFEF4444).withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: const Color(0xFFEF4444).withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              const Icon(Icons.warning_amber_rounded,
                  size: 16, color: Color(0xFFEF4444)),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Bills with discounts above either limit show up in '
                  'Activity Logs as ALERT entries. Owners can drill in to '
                  'see who created them.',
                  style:
                      TextStyle(fontSize: 11.5, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed:
                (!widget.editable || !dirty || _saving) ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.check, size: 16),
            label: Text(_saving ? 'Saving…' : 'Save thresholds'),
          ),
        ),
        if (!widget.editable) ...[
          const SizedBox(height: 8),
          Text(
            'Only the shop owner / a settings manager can change these.',
            style: TextStyle(fontSize: 11.5, color: palette.muted),
          ),
        ],
      ],
    );
  }
}

class _PrintSetupSection extends ConsumerWidget {
  final MyShop shop;
  final bool editable;
  const _PrintSetupSection({required this.shop, required this.editable});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = PrintSize.fromWire(shop.printSize);
    final tpl = PrintTemplate.fromWire(shop.printTemplate);
    return _Section(
      title: 'Receipt & Invoice Print',
      subtitle:
          'Choose your printer paper size and the receipt template the shop uses.',
      icon: Icons.print_outlined,
      iconColor: const Color(0xFF06B6D4),
      children: [
        _KVRow(label: 'Paper size', value: size.label),
        _KVRow(label: 'Template', value: tpl.label),
        _KVRow(
          label: 'Receipt footer',
          value: shop.receiptFooter?.isNotEmpty == true
              ? shop.receiptFooter!
              : 'Not set',
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _openPreview(context, ref, sample: true),
                icon: const Icon(Icons.visibility_outlined, size: 18),
                label: const Text('Preview & test'),
              ),
            ),
            if (editable) ...[
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _editFooter(context, ref),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit footer'),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  void _openPreview(BuildContext context, WidgetRef ref,
      {required bool sample}) {
    final sampleData = buildSampleInvoice(shopJson: shop.toJson());
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PrintPreviewScreen(
        data: sampleData,
        initialSize: PrintSize.fromWire(shop.printSize),
        initialTemplate: PrintTemplate.fromWire(shop.printTemplate),
        title: 'Sample receipt',
        onSaveDefaults: editable
            ? (size, tpl) async {
                await ref.read(shopSettingsApiProvider).updateShop({
                  'printSize': size.wire,
                  'printTemplate': tpl.wire,
                });
                ref.invalidate(myShopProvider);
              }
            : null,
      ),
    ));
  }

  Future<void> _editFooter(BuildContext context, WidgetRef ref) async {
    final ctrl =
        TextEditingController(text: shop.receiptFooter ?? '');
    final saved = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Receipt footer'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'A short message printed at the bottom of every receipt. '
              'Leave blank to use the default.',
              style: TextStyle(fontSize: 12.5, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              maxLength: 240,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Thank you. Goods once sold cannot be returned.',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, null),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == null) return;
    await ref.read(shopSettingsApiProvider).updateShop({
      'receiptFooter': saved.isEmpty ? null : saved,
    });
    ref.invalidate(myShopProvider);
  }
}

/// ─── Printers (Windows printers + drivers) ─────────────────
///
/// Lists every printer Windows currently knows about (via the `printing`
/// package's `listPrinters()`), lets the owner pick:
///
///   • Default printer — used for every regular invoice print.
///   • Thermal printer — used when the active paper size is THERMAL_58 / 80.
///
/// Owners can also test-print to the chosen printer + open the Windows
/// printers control panel to install a new driver / add a new printer.
class _PrintersSection extends ConsumerStatefulWidget {
  final MyShop shop;
  final bool editable;
  const _PrintersSection({required this.shop, required this.editable});
  @override
  ConsumerState<_PrintersSection> createState() => _PrintersSectionState();
}

class _PrintersSectionState extends ConsumerState<_PrintersSection> {
  List<Printer> _printers = const [];
  bool _loading = true;
  String? _err;
  bool _saving = false;
  bool _testing = false;

  // Local edit copies — only persisted when the user clicks Save.
  String? _defaultName;
  String? _thermalName;

  @override
  void initState() {
    super.initState();
    _defaultName = widget.shop.defaultPrinterName;
    _thermalName = widget.shop.thermalPrinterName;
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final list = await Printing.listPrinters();
      if (!mounted) return;
      setState(() {
        _printers = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _err = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    if (!widget.editable) return;
    setState(() => _saving = true);
    try {
      await ref.read(shopSettingsApiProvider).updateShop({
        'defaultPrinterName': _defaultName,
        'thermalPrinterName': _thermalName,
      });
      ref.invalidate(myShopProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Printer preferences saved'),
        behavior: SnackBarBehavior.floating,
      ));
    } on DioException catch (e) {
      if (!mounted) return;
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Could not save printer preferences';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _testPrint(String? printerName) async {
    if (printerName == null || printerName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content:
            Text('Pick a printer first, then hit Save before testing.'),
      ));
      return;
    }
    final printer = _printers.firstWhere(
      (p) => p.name == printerName,
      orElse: () => _printers.isNotEmpty
          ? _printers.first
          : const Printer(url: '', name: ''),
    );
    if (printer.name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('That printer is no longer available.'),
      ));
      return;
    }
    setState(() => _testing = true);
    try {
      // Tiny test page — branded, dated, with the chosen printer's name.
      final doc = pw.Document();
      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat.a6,
        build: (_) => pw.Center(
          child: pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: [
              pw.Text('Vybix Smart Invoice',
                  style: pw.TextStyle(
                      fontSize: 18, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 6),
              pw.Text('Printer test page',
                  style: const pw.TextStyle(fontSize: 12)),
              pw.SizedBox(height: 18),
              pw.Text('Printer: ${printer.name}',
                  style: const pw.TextStyle(fontSize: 11)),
              pw.SizedBox(height: 4),
              pw.Text(
                  'Time: ${DateTime.now().toIso8601String().split(".").first}',
                  style: const pw.TextStyle(fontSize: 11)),
              pw.SizedBox(height: 18),
              pw.Container(
                width: 120,
                height: 1,
                color: PdfColors.grey,
              ),
              pw.SizedBox(height: 18),
              pw.Text('If you can read this, your shop is ready to bill.',
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(fontSize: 10)),
            ],
          ),
        ),
      ));
      final bytes = await doc.save();
      final ok = await Printing.directPrintPdf(
        printer: printer,
        onLayout: (_) async => bytes,
        name: 'Vybix Test Page',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok
            ? 'Sent test page to ${printer.name}'
            : 'Test print failed — check the printer is online.'),
        behavior: SnackBarBehavior.floating,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Test print failed: $e'),
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  /// Opens the Windows "Printers & scanners" Settings panel so the user
  /// can install a brand-new printer / driver. Falls back to opening the
  /// Control Panel devices page on older Windows.
  Future<void> _openWindowsPrinters() async {
    if (!Platform.isWindows) return;
    try {
      await Process.start(
          'cmd', ['/c', 'start', 'ms-settings:printers'],
          runInShell: true);
    } catch (_) {
      try {
        await Process.start('control.exe', ['printers']);
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Could not open Windows printer settings: $e'),
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final dirty = _defaultName != widget.shop.defaultPrinterName ||
        _thermalName != widget.shop.thermalPrinterName;
    return _Section(
      title: 'Printers',
      subtitle:
          'Pick which Windows printers Vybix should send bills to. '
          'Add new ones from Windows Settings — they appear here instantly.',
      icon: Icons.point_of_sale_outlined,
      iconColor: const Color(0xFF06B6D4),
      children: [
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: VybixColors.primary),
            ),
          )
        else if (_err != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Could not list printers: $_err',
              style: TextStyle(color: palette.muted, fontSize: 12),
            ),
          )
        else ...[
          // ── Detected printers list ──────────────────────────
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: palette.surface2,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.print_outlined,
                    size: 16, color: VybixColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _printers.isEmpty
                        ? 'No printers detected on this PC.'
                        : '${_printers.length} printer'
                            '${_printers.length == 1 ? "" : "s"} detected on this PC.',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh printer list',
                  icon: const Icon(Icons.refresh, size: 18),
                  onPressed: _refresh,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── Default printer picker ──────────────────────────
          _PrinterPicker(
            label: 'Default printer',
            hint:
                'Used for every printed invoice unless the size is thermal.',
            value: _defaultName,
            printers: _printers,
            disabled: !widget.editable,
            onChanged: (v) => setState(() => _defaultName = v),
            onTest: _testing ? null : () => _testPrint(_defaultName),
            testing: _testing,
            tint: const Color(0xFF6366F1),
            icon: Icons.description_outlined,
          ),
          const SizedBox(height: 12),

          // ── Thermal printer picker ──────────────────────────
          _PrinterPicker(
            label: 'Thermal receipt printer',
            hint:
                'Used automatically when the paper size is THERMAL 58 / 80 mm.',
            value: _thermalName,
            printers: _printers,
            disabled: !widget.editable,
            onChanged: (v) => setState(() => _thermalName = v),
            onTest: _testing ? null : () => _testPrint(_thermalName),
            testing: _testing,
            tint: const Color(0xFFF59E0B),
            icon: Icons.receipt_long,
          ),
          const SizedBox(height: 14),

          // ── Action buttons ──────────────────────────────────
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: Platform.isWindows ? _openWindowsPrinters : null,
                  icon: const Icon(Icons.settings_outlined, size: 16),
                  label: const Text('Add a new printer'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed:
                      (!widget.editable || !dirty || _saving) ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check, size: 16),
                  label: Text(_saving ? 'Saving…' : 'Save preferences'),
                ),
              ),
            ],
          ),
          if (!widget.editable) ...[
            const SizedBox(height: 8),
            Text(
              'Only the shop owner can change printer preferences. Each '
              'cashier still sees the saved choice.',
              style: TextStyle(fontSize: 11.5, color: palette.muted),
            ),
          ],
        ],
      ],
    );
  }
}

class _PrinterPicker extends StatelessWidget {
  final String label;
  final String hint;
  final String? value;
  final List<Printer> printers;
  final bool disabled;
  final ValueChanged<String?> onChanged;
  final VoidCallback? onTest;
  final bool testing;
  final Color tint;
  final IconData icon;
  const _PrinterPicker({
    required this.label,
    required this.hint,
    required this.value,
    required this.printers,
    required this.disabled,
    required this.onChanged,
    required this.tint,
    required this.icon,
    required this.testing,
    this.onTest,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final names = printers.map((p) => p.name).toSet().toList();
    // Saved-but-no-longer-detected printer? Surface it with an "offline"
    // chip so the user understands why prints would fail.
    final missing = value != null && value!.isNotEmpty &&
        !names.contains(value);
    final hasValue = value != null && value!.isNotEmpty;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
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
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 17, color: tint),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        )),
                    Text(hint,
                        style: TextStyle(
                            fontSize: 11.5, color: palette.muted)),
                  ],
                ),
              ),
              if (onTest != null)
                TextButton.icon(
                  onPressed: testing ? null : onTest,
                  icon: testing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: VybixColors.primary),
                        )
                      : const Icon(Icons.print, size: 14),
                  label: Text(testing ? 'Testing…' : 'Test print'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          // ── Selection card + "Change…" / "Choose…" button ─────
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            decoration: BoxDecoration(
              color: palette.surface2,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                Icon(
                  hasValue
                      ? (missing
                          ? Icons.warning_amber_rounded
                          : Icons.check_circle)
                      : Icons.help_outline,
                  size: 16,
                  color: hasValue
                      ? (missing
                          ? const Color(0xFFEF4444)
                          : tint)
                      : palette.muted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        hasValue
                            ? value!
                            : 'Not set — Windows will ask each time',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: hasValue
                              ? null
                              : palette.muted,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (missing)
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Text(
                            'Currently offline / not detected on this PC.',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: Color(0xFFEF4444),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (hasValue && !disabled)
                  IconButton(
                    tooltip: 'Clear — use Windows chooser',
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () => onChanged(null),
                  ),
                TextButton.icon(
                  onPressed: disabled
                      ? null
                      : () async {
                          final picked = await showDialog<String?>(
                            context: context,
                            builder: (_) => _PrinterSearchDialog(
                              currentValue: value,
                              printers: printers,
                              accent: tint,
                              icon: icon,
                              title: label,
                            ),
                          );
                          // Sentinel: empty string ('') = "use chooser" /
                          // null returned by `Cancel` = no change.
                          if (picked == null) return;
                          onChanged(picked.isEmpty ? null : picked);
                        },
                  icon: Icon(
                      hasValue ? Icons.edit : Icons.search,
                      size: 14),
                  label: Text(hasValue ? 'Change' : 'Choose…'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Modal printer search/picker — typeahead filter, marker for the
/// Windows-default printer, big tap targets for desktop. Tap a row to
/// select; tap "Use Windows chooser instead" to clear; tap "Cancel"
/// to leave the current selection alone.
class _PrinterSearchDialog extends StatefulWidget {
  final String? currentValue;
  final List<Printer> printers;
  final Color accent;
  final IconData icon;
  final String title;
  const _PrinterSearchDialog({
    required this.currentValue,
    required this.printers,
    required this.accent,
    required this.icon,
    required this.title,
  });
  @override
  State<_PrinterSearchDialog> createState() =>
      _PrinterSearchDialogState();
}

class _PrinterSearchDialogState extends State<_PrinterSearchDialog> {
  final _query = TextEditingController();
  late List<Printer> _filtered = widget.printers;

  @override
  void initState() {
    super.initState();
    _query.addListener(_apply);
  }

  void _apply() {
    final q = _query.text.trim().toLowerCase();
    setState(() {
      _filtered = q.isEmpty
          ? widget.printers
          : widget.printers
              .where((p) => p.name.toLowerCase().contains(q))
              .toList();
    });
  }

  @override
  void dispose() {
    _query.removeListener(_apply);
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Dialog(
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(maxWidth: 540, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: widget.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(widget.icon,
                        size: 18, color: widget.accent),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Choose a printer',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          widget.title,
                          style: TextStyle(
                              fontSize: 11.5, color: palette.muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _query,
                autofocus: true,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: palette.surface2,
                  hintText:
                      'Search by name (e.g. EPSON, HP, thermal)',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: _query.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () => _query.clear(),
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: palette.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: palette.border),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 12),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _filtered.isEmpty
                          ? widget.printers.isEmpty
                              ? 'No printers detected on this PC.'
                              : 'No printer matches "${_query.text}".'
                          : '${_filtered.length} '
                              'printer${_filtered.length == 1 ? "" : "s"}',
                      style: TextStyle(
                          fontSize: 11.5, color: palette.muted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Flexible(
                child: _filtered.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.print_disabled,
                                  size: 38, color: palette.muted),
                              const SizedBox(height: 10),
                              Text(
                                widget.printers.isEmpty
                                    ? 'No printers installed yet.'
                                    : 'Nothing matches your search.',
                                style: TextStyle(color: palette.muted),
                              ),
                              const SizedBox(height: 12),
                              if (Platform.isWindows)
                                OutlinedButton.icon(
                                  onPressed: () {
                                    Process.start(
                                      'cmd',
                                      [
                                        '/c',
                                        'start',
                                        'ms-settings:printers'
                                      ],
                                      runInShell: true,
                                    );
                                  },
                                  icon: const Icon(
                                      Icons.settings_outlined,
                                      size: 16),
                                  label: const Text(
                                      'Open Windows printer settings'),
                                ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: _filtered.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: 4),
                        itemBuilder: (_, i) {
                          final p = _filtered[i];
                          final selected = p.name == widget.currentValue;
                          return _PrinterRow(
                            printer: p,
                            selected: selected,
                            accent: widget.accent,
                            onTap: () => Navigator.pop(context, p.name),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.pop(context, ''),
                      icon: const Icon(Icons.clear_all, size: 14),
                      label:
                          const Text('Use Windows chooser instead'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrinterRow extends StatefulWidget {
  final Printer printer;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;
  const _PrinterRow({
    required this.printer,
    required this.selected,
    required this.accent,
    required this.onTap,
  });
  @override
  State<_PrinterRow> createState() => _PrinterRowState();
}

class _PrinterRowState extends State<_PrinterRow> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(
              horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: widget.selected
                ? widget.accent.withValues(alpha: 0.14)
                : (_hover
                    ? palette.surface2
                    : palette.surface),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: widget.selected
                  ? widget.accent.withValues(alpha: 0.55)
                  : palette.border,
              width: widget.selected ? 1.0 : 0.6,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: palette.surface2,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.print_outlined,
                  size: 16,
                  color: widget.selected ? widget.accent : palette.muted,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            widget.printer.name,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (widget.printer.isDefault) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF59E0B)
                                  .withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.star,
                                    size: 10,
                                    color: Color(0xFFF59E0B)),
                                SizedBox(width: 3),
                                Text(
                                  'Windows default',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFFF59E0B),
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (widget.printer.url.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        widget.printer.url,
                        style: TextStyle(
                          fontSize: 11,
                          color: palette.muted,
                          fontFamily: 'monospace',
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              if (widget.selected)
                Icon(Icons.check_circle,
                    size: 18, color: widget.accent),
            ],
          ),
        ),
      ),
    );
  }
}

/// ─── Subscription ───────────────────────────────────────────
class _SubscriptionSection extends StatelessWidget {
  final MyShop shop;
  const _SubscriptionSection({required this.shop});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (shop.subscriptionStatus) {
      'ACTIVE' => ('Active', const Color(0xFF22C55E)),
      'FREE_TRIAL' => ('Free trial', const Color(0xFFF59E0B)),
      'SUSPENDED' => ('Suspended', const Color(0xFFEF4444)),
      'CANCELLED' => ('Cancelled', const Color(0xFF9CA3AF)),
      _ => (shop.subscriptionStatus, const Color(0xFF9CA3AF)),
    };
    String? untilText;
    if (shop.subscriptionUntil != null) {
      untilText =
          'Valid until ${DateFormat('d MMM yyyy').format(shop.subscriptionUntil!)}';
    }
    return _Section(
      title: 'Subscription',
      subtitle: untilText ?? 'Your current plan.',
      icon: Icons.card_membership,
      iconColor: const Color(0xFFEC4899),
      children: [
        Row(
          children: [
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(label,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: color)),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const PricingScreen(),
                ),
              );
            },
            icon: const Icon(Icons.workspace_premium, size: 16),
            label: const Text('View plans & upgrade'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ),
      ],
    );
  }
}

/// ─── Support / platform info ────────────────────────────────
class _SupportSection extends StatelessWidget {
  final PlatformInfo platform;
  const _SupportSection({required this.platform});

  @override
  Widget build(BuildContext context) {
    final empty = platform.supportEmail == null &&
        platform.supportPhone == null &&
        platform.supportWebsite == null;
    return _Section(
      title: 'Support',
      subtitle: 'Need help? Reach out to the ${platform.platformName} team.',
      icon: Icons.support_agent,
      iconColor: const Color(0xFF06B6D4),
      children: [
        if (empty)
          Text('Support contact details will appear here.',
              style: TextStyle(
                  fontSize: 12.5, color: context.palette.muted))
        else ...[
          if (platform.supportEmail != null)
            _KVRow(label: 'Email', value: platform.supportEmail!),
          if (platform.supportPhone != null) ...[
            Divider(color: context.palette.border, height: 1),
            _KVRow(label: 'Phone', value: platform.supportPhone!),
          ],
          if (platform.supportWebsite != null) ...[
            Divider(color: context.palette.border, height: 1),
            _KVRow(label: 'Website', value: platform.supportWebsite!),
          ],
        ],
      ],
    );
  }
}

/// ─── Appearance ─────────────────────────────────────────────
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
            child: Icon(isDark ? Icons.dark_mode : Icons.light_mode,
                color: context.palette.muted, size: 18),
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

/// ─── About ──────────────────────────────────────────────────
class _AboutSection extends StatelessWidget {
  const _AboutSection();
  @override
  Widget build(BuildContext context) {
    return _Section(
      title: 'About',
      subtitle: 'App information.',
      icon: Icons.info_outline,
      iconColor: const Color(0xFF22C55E),
      children: const [
        _KVRow(label: 'App version', value: '0.1.0 (dev)'),
      ],
    );
  }
}
