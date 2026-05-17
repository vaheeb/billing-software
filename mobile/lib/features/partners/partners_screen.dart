import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../api/api_client.dart';
import '../../app/theme.dart';
import '../auth/auth_controller.dart';
import 'partner_stock_screen.dart';
import 'partners_api.dart';

class PartnersScreen extends ConsumerWidget {
  const PartnersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final canManage = auth is AuthSignedIn &&
        auth.user.permissions.contains('partners.manage');
    final palette = context.palette;

    return DefaultTabController(
      length: canManage ? 3 : 1,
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
                      const Text('Partner Network',
                          style: TextStyle(
                              fontSize: 24, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(
                        'View trusted partner shops\' stock to help your customers.',
                        style:
                            TextStyle(fontSize: 13, color: palette.muted),
                      ),
                    ],
                  ),
                ),
                if (canManage)
                  FilledButton.icon(
                    onPressed: () =>
                        _openSendRequestDialog(context, ref),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Request access'),
                  ),
              ],
            ),
          ),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              const Tab(text: 'My Partners'),
              if (canManage) const Tab(text: 'Sharing with'),
              if (canManage) const Tab(text: 'Requests'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                const _MyPartnersTab(),
                if (canManage) const _SharingWithTab(),
                if (canManage) const _RequestsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shops whose stock I can view (outgoing = ACTIVE).
class _MyPartnersTab extends ConsumerWidget {
  const _MyPartnersTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(outgoingPartnersProvider);
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(outgoingPartnersProvider),
      child: async.when(
        loading: () => const Center(
          child: CircularProgressIndicator(
              strokeWidth: 2, color: VybixColors.primary),
        ),
        error: (e, _) => ListView(children: [
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text('$e',
                style: TextStyle(color: context.palette.muted)),
          ),
        ]),
        data: (links) {
          final active = links.where((l) => l.status == 'ACTIVE').toList();
          if (active.isEmpty) {
            return const _Empty(
              icon: Icons.storefront_outlined,
              title: 'No active partners',
              text:
                  'Send a request to another shop to view their stock when you need to help a customer.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(24),
            itemCount: active.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, i) => _PartnerCard(
              link: active[i],
              side: _CardSide.viewerActive,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        PartnerStockScreen(linkId: active[i].id),
                  ),
                );
              },
              onRevoke: () async {
                await ref
                    .read(partnersApiProvider)
                    .revoke(active[i].id);
                ref.invalidate(outgoingPartnersProvider);
              },
            ),
          );
        },
      ),
    );
  }
}

/// Shops that can view MY stock (incoming = ACTIVE).
class _SharingWithTab extends ConsumerWidget {
  const _SharingWithTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(incomingPartnersProvider);
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(incomingPartnersProvider),
      child: async.when(
        loading: () => const Center(
          child: CircularProgressIndicator(
              strokeWidth: 2, color: VybixColors.primary),
        ),
        error: (e, _) => Center(child: Text('$e')),
        data: (links) {
          final active = links.where((l) => l.status == 'ACTIVE').toList();
          if (active.isEmpty) {
            return const _Empty(
              icon: Icons.visibility_outlined,
              title: 'No one is viewing your stock',
              text: 'When you approve partner requests, they show up here.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(24),
            itemCount: active.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, i) => _PartnerCard(
              link: active[i],
              side: _CardSide.ownerActive,
              onRevoke: () async {
                await ref
                    .read(partnersApiProvider)
                    .revoke(active[i].id);
                ref.invalidate(incomingPartnersProvider);
              },
            ),
          );
        },
      ),
    );
  }
}

/// Pending requests (incoming needs approval, outgoing waiting).
class _RequestsTab extends ConsumerWidget {
  const _RequestsTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final incomingAsync = ref.watch(incomingPartnersProvider);
    final outgoingAsync = ref.watch(outgoingPartnersProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(incomingPartnersProvider);
        ref.invalidate(outgoingPartnersProvider);
      },
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const _SectionLabel(
            icon: Icons.inbox_outlined,
            text: 'Incoming — need your approval',
          ),
          const SizedBox(height: 10),
          incomingAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: VybixColors.primary)),
            ),
            error: (e, _) => Text('$e'),
            data: (links) {
              final pending =
                  links.where((l) => l.status == 'PENDING').toList();
              if (pending.isEmpty) {
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: Text('No incoming requests.',
                          style: TextStyle(color: context.palette.muted)),
                    ),
                  ),
                );
              }
              return Column(
                children: [
                  for (final l in pending) ...[
                    _PartnerCard(
                      link: l,
                      side: _CardSide.ownerPending,
                      onApprove: () async {
                        await ref.read(partnersApiProvider).approve(l.id);
                        ref.invalidate(incomingPartnersProvider);
                      },
                      onReject: () async {
                        await ref.read(partnersApiProvider).reject(l.id);
                        ref.invalidate(incomingPartnersProvider);
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          const _SectionLabel(
            icon: Icons.outbox_outlined,
            text: 'Outgoing — waiting for approval',
          ),
          const SizedBox(height: 10),
          outgoingAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: VybixColors.primary)),
            ),
            error: (e, _) => Text('$e'),
            data: (links) {
              final pending =
                  links.where((l) => l.status == 'PENDING').toList();
              if (pending.isEmpty) {
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: Text('No outgoing requests.',
                          style: TextStyle(color: context.palette.muted)),
                    ),
                  ),
                );
              }
              return Column(
                children: [
                  for (final l in pending) ...[
                    _PartnerCard(
                      link: l,
                      side: _CardSide.viewerPending,
                      onRevoke: () async {
                        await ref
                            .read(partnersApiProvider)
                            .revoke(l.id);
                        ref.invalidate(outgoingPartnersProvider);
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final IconData icon;
  final String text;
  const _SectionLabel({required this.icon, required this.text});
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: context.palette.muted),
        const SizedBox(width: 6),
        Text(text,
            style: TextStyle(
              fontSize: 12,
              color: context.palette.muted,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
            )),
      ],
    );
  }
}

enum _CardSide { viewerActive, viewerPending, ownerActive, ownerPending }

class _PartnerCard extends StatelessWidget {
  final PartnerLink link;
  final _CardSide side;
  final VoidCallback? onTap;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;
  final VoidCallback? onRevoke;

  const _PartnerCard({
    required this.link,
    required this.side,
    this.onTap,
    this.onApprove,
    this.onReject,
    this.onRevoke,
  });

  PartnerShopInfo? get otherShop =>
      side == _CardSide.viewerActive || side == _CardSide.viewerPending
          ? link.ownerShop
          : link.viewerShop;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final shop = otherShop;
    if (shop == null) return const SizedBox.shrink();
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: side == _CardSide.viewerActive ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _ShopAvatar(
                      url: absoluteUrl(shop.logoUrl), name: shop.name),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(shop.name,
                            style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700),
                            overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 2),
                        Text(
                          '${shop.ownerName}  ·  ${shop.ownerPhone}${shop.city != null ? "  ·  ${shop.city}" : ""}',
                          style: TextStyle(
                              fontSize: 12, color: palette.muted),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (side == _CardSide.viewerActive)
                    const Icon(Icons.chevron_right, size: 20),
                ],
              ),
              if (link.requestMessage != null &&
                  link.requestMessage!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: palette.surface2,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '"${link.requestMessage}"',
                    style: const TextStyle(
                        fontStyle: FontStyle.italic, fontSize: 12.5),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  _StatusPill(status: link.status),
                  const Spacer(),
                  Text(
                    _dateLabel(link),
                    style: TextStyle(
                        fontSize: 11.5, color: palette.muted),
                  ),
                ],
              ),
              if (side == _CardSide.ownerPending) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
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
                ),
              ],
              if (side == _CardSide.viewerActive ||
                  side == _CardSide.ownerActive ||
                  side == _CardSide.viewerPending) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: onRevoke,
                    icon: const Icon(Icons.link_off, size: 14),
                    label: Text(
                      side == _CardSide.viewerPending
                          ? 'Cancel request'
                          : 'Revoke access',
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFEF4444),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _dateLabel(PartnerLink l) {
    switch (l.status) {
      case 'ACTIVE':
        return l.approvedAt == null
            ? 'Active'
            : 'Active since ${DateFormat('d MMM yyyy').format(l.approvedAt!)}';
      case 'PENDING':
        return 'Requested ${DateFormat('d MMM yyyy').format(l.requestedAt)}';
      case 'REJECTED':
        return l.approvedAt == null
            ? 'Rejected'
            : 'Rejected ${DateFormat('d MMM yyyy').format(l.approvedAt!)}';
      case 'REVOKED':
        return l.revokedAt == null
            ? 'Revoked'
            : 'Revoked ${DateFormat('d MMM yyyy').format(l.revokedAt!)}';
      default:
        return '';
    }
  }
}

class _ShopAvatar extends StatelessWidget {
  final String? url;
  final String name;
  const _ShopAvatar({required this.url, required this.name});
  @override
  Widget build(BuildContext context) {
    final letter = name.isNotEmpty ? name[0].toUpperCase() : '?';
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        gradient: url == null
            ? const LinearGradient(
                colors: [VybixColors.primary, VybixColors.accent],
              )
            : null,
        color: url == null ? null : Colors.white,
        borderRadius: BorderRadius.circular(11),
      ),
      clipBehavior: Clip.antiAlias,
      child: url != null
          ? Image.network(url!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Center(
                    child: Text(letter,
                        style: const TextStyle(
                            color: VybixColors.primary,
                            fontWeight: FontWeight.w800)),
                  ))
          : Center(
              child: Text(letter,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 18)),
            ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String status;
  const _StatusPill({required this.status});
  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'ACTIVE' => ('Active', const Color(0xFF22C55E)),
      'PENDING' => ('Pending', const Color(0xFFF59E0B)),
      'REJECTED' => ('Rejected', const Color(0xFFEF4444)),
      'REVOKED' => ('Revoked', const Color(0xFF9CA3AF)),
      _ => (status, const Color(0xFF9CA3AF)),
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
  final String title;
  final String text;
  const _Empty({
    required this.icon,
    required this.title,
    required this.text,
  });
  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 80),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                children: [
                  Icon(icon, size: 46, color: context.palette.muted),
                  const SizedBox(height: 12),
                  Text(title,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(text,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 12.5,
                            color: context.palette.muted,
                            height: 1.5)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// ─── Send-request dialog ────────────────────────────────────
Future<void> _openSendRequestDialog(
    BuildContext context, WidgetRef ref) async {
  await showDialog<void>(
    context: context,
    builder: (_) => const _SendRequestDialog(),
  );
  ref.invalidate(outgoingPartnersProvider);
}

class _SendRequestDialog extends ConsumerStatefulWidget {
  const _SendRequestDialog();
  @override
  ConsumerState<_SendRequestDialog> createState() =>
      _SendRequestDialogState();
}

class _SendRequestDialogState extends ConsumerState<_SendRequestDialog> {
  final _phone = TextEditingController();
  final _message = TextEditingController();
  bool _loading = false;
  LookupResult? _found;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    setState(() {
      _loading = true;
      _found = null;
      _error = null;
    });
    try {
      final res = await ref
          .read(partnersApiProvider)
          .lookup(_phone.text.trim());
      if (res == null) {
        setState(() => _error = 'No shop found with that owner phone.');
      } else {
        setState(() => _found = res);
      }
    } on DioException catch (e) {
      setState(() => _error = e.message ?? 'Lookup failed');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    if (_found == null) return;
    setState(() => _loading = true);
    try {
      await ref.read(partnersApiProvider).sendRequest(
            _found!.shop.id,
            message: _message.text.trim().isEmpty
                ? null
                : _message.text.trim(),
          );
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Request sent')),
        );
      }
    } on DioException catch (e) {
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Could not send request.';
      if (mounted) {
        setState(() => _error = msg);
      }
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.storefront, size: 20),
                  const SizedBox(width: 8),
                  const Text('Request partner access',
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Enter the owner phone of the shop you want to partner with. They\'ll need to approve your request.',
                style: TextStyle(
                    fontSize: 12, color: context.palette.muted),
              ),
              const SizedBox(height: 14),
              Text('Partner owner phone',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: context.palette.muted)),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(12),
                      ],
                      decoration: const InputDecoration(
                          hintText: '10-digit phone'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      onPressed: _loading ? null : _lookup,
                      child: const Text('Look up'),
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color:
                        const Color(0xFFEF4444).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline,
                          color: Color(0xFFEF4444), size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(_error!,
                            style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ),
              ],
              if (_found != null) ...[
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        _ShopAvatar(
                            url: absoluteUrl(_found!.shop.logoUrl),
                            name: _found!.shop.name),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_found!.shop.name,
                                  style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700)),
                              Text(
                                  '${_found!.shop.ownerName}${_found!.shop.city != null ? " · ${_found!.shop.city}" : ""}',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: context.palette.muted)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text('Optional message',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: context.palette.muted)),
                const SizedBox(height: 6),
                TextField(
                  controller: _message,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: "Hi, would like to view your stock.",
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: _loading ? null : _submit,
                    icon: _loading
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.send),
                    label: Text(_loading ? 'Sending…' : 'Send request'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
