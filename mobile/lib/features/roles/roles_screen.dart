import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import 'roles_api.dart';

class RolesScreen extends ConsumerWidget {
  const RolesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final rolesAsync = ref.watch(rolesListProvider);
    final catalogAsync = ref.watch(permissionsCatalogProvider);
    return Container(
      color: palette.bg,
      child: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(rolesListProvider);
          ref.invalidate(permissionsCatalogProvider);
        },
        child: ListView(
          padding: const EdgeInsets.all(24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Roles & Permissions',
                          style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(
                        'Create custom roles and choose exactly what each role can do.',
                        style: TextStyle(
                            fontSize: 13, color: palette.muted),
                      ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  onPressed: () async {
                    final catalog = catalogAsync.whenOrNull(
                      data: (c) => c,
                    );
                    if (catalog == null || !context.mounted) return;
                    await showDialog<void>(
                      context: context,
                      barrierDismissible: false,
                      builder: (_) => _RoleFormDialog(catalog: catalog),
                    );
                    ref.invalidate(rolesListProvider);
                  },
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('New role'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            rolesAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: VybixColors.primary)),
              ),
              error: (e, _) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('$e'),
                ),
              ),
              data: (roles) {
                if (roles.isEmpty) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: Text('No roles yet',
                            style: TextStyle(color: palette.muted)),
                      ),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final r in roles) ...[
                      _RoleCard(
                        role: r,
                        catalog: catalogAsync.whenOrNull(data: (c) => c),
                        onEdit: () async {
                          final catalog = catalogAsync.whenOrNull(
                            data: (c) => c,
                          );
                          if (catalog == null || !context.mounted) return;
                          await showDialog<void>(
                            context: context,
                            barrierDismissible: false,
                            builder: (_) => _RoleFormDialog(
                              catalog: catalog,
                              existing: r,
                            ),
                          );
                          ref.invalidate(rolesListProvider);
                        },
                        onDelete: () async {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (_) => AlertDialog(
                              title: Text('Delete role "${r.name}"?'),
                              content: Text(r.userCount > 0
                                  ? '${r.userCount} staff are assigned to this role. Move them first.'
                                  : 'This cannot be undone.'),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: r.userCount > 0
                                      ? null
                                      : () => Navigator.pop(
                                          context, true),
                                  style: FilledButton.styleFrom(
                                    backgroundColor:
                                        const Color(0xFFEF4444),
                                  ),
                                  child: const Text('Delete'),
                                ),
                              ],
                            ),
                          );
                          if (confirm == true) {
                            try {
                              await ref
                                  .read(rolesApiProvider)
                                  .delete(r.id);
                              ref.invalidate(rolesListProvider);
                            } on DioException catch (e) {
                              if (context.mounted) {
                                final msg = (e.response?.data is Map &&
                                        (e.response!.data['message']
                                            is String))
                                    ? e.response!.data['message']
                                        as String
                                    : 'Delete failed';
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(
                                        content: Text(msg)));
                              }
                            }
                          }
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
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  final RoleDetail role;
  final List<PermissionGroup>? catalog;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _RoleCard({
    required this.role,
    required this.catalog,
    required this.onEdit,
    required this.onDelete,
  });

  int get _totalInCatalog =>
      catalog?.fold<int>(0, (a, g) => a + g.items.length) ?? 0;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final typeColor = role.isOwner
        ? const Color(0xFFEC4899)
        : role.type == 'CASHIER'
            ? const Color(0xFF06B6D4)
            : role.type == 'MANAGER'
                ? const Color(0xFFF59E0B)
                : VybixColors.primary;
    final permCount = role.permissions.length;
    final total = _totalInCatalog;
    final pct = total == 0 ? 0.0 : (permCount / total).clamp(0.0, 1.0);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: role.isOwner
                        ? const LinearGradient(
                            colors: [
                              Color(0xFFEC4899),
                              VybixColors.primary,
                            ],
                          )
                        : null,
                    color: role.isOwner
                        ? null
                        : typeColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    role.isOwner
                        ? Icons.admin_panel_settings
                        : Icons.group_outlined,
                    color: role.isOwner ? Colors.white : typeColor,
                    size: 24,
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
                            child: Text(role.name,
                                style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800),
                                overflow: TextOverflow.ellipsis),
                          ),
                          const SizedBox(width: 8),
                          _chip(_typeLabel(role.type), typeColor),
                          if (role.isOwner) ...[
                            const SizedBox(width: 6),
                            _chip('System', const Color(0xFF9CA3AF)),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${role.userCount} staff · $permCount / $total permissions',
                        style: TextStyle(
                            fontSize: 12, color: palette.muted),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: Icon(Icons.more_vert, color: palette.muted),
                  onSelected: (v) {
                    if (v == 'edit') onEdit();
                    if (v == 'delete') onDelete();
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Row(children: [
                        Icon(Icons.edit, size: 16),
                        SizedBox(width: 8),
                        Text('Edit role'),
                      ]),
                    ),
                    if (!role.isOwner)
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
            const SizedBox(height: 12),
            // Permission progress bar
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: Stack(
                children: [
                  Container(
                    height: 8,
                    color: palette.surface2,
                  ),
                  FractionallySizedBox(
                    widthFactor: pct,
                    child: Container(
                      height: 8,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [typeColor, typeColor.withValues(alpha: 0.6)],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (catalog != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final g in catalog!)
                    _groupCount(
                      g,
                      role.permissions
                          .where((p) =>
                              g.items.any((i) => i.key == p))
                          .length,
                      palette,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _chip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: color,
          )),
    );
  }

  Widget _groupCount(
      PermissionGroup g, int granted, VybixPalette palette) {
    final full = granted == g.items.length && granted > 0;
    final none = granted == 0;
    final color = full
        ? const Color(0xFF22C55E)
        : (none ? palette.muted : const Color(0xFFF59E0B));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            full
                ? Icons.check_circle
                : (none
                    ? Icons.remove_circle_outline
                    : Icons.adjust),
            size: 11,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(g.group,
              style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w700, color: color)),
          const SizedBox(width: 4),
          Text('$granted/${g.items.length}',
              style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: color)),
        ],
      ),
    );
  }

  String _typeLabel(String t) => switch (t) {
        'OWNER' => 'Owner',
        'MANAGER' => 'Manager',
        'CASHIER' => 'Cashier',
        'STAFF' => 'Staff',
        'CUSTOM' => 'Custom',
        _ => t,
      };
}

/// ─── Role form (create / edit) ───────────────────────────────
class _RoleFormDialog extends ConsumerStatefulWidget {
  final List<PermissionGroup> catalog;
  final RoleDetail? existing;
  const _RoleFormDialog({required this.catalog, this.existing});
  @override
  ConsumerState<_RoleFormDialog> createState() => _RoleFormDialogState();
}

class _RoleFormDialogState extends ConsumerState<_RoleFormDialog> {
  late final _name =
      TextEditingController(text: widget.existing?.name);
  late Set<String> _granted =
      widget.existing?.permissions.toSet() ?? <String>{};
  bool _loading = false;

  bool get _ownerLocked => widget.existing?.isOwner ?? false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _toggleGroup(PermissionGroup g, bool on) {
    setState(() {
      for (final i in g.items) {
        if (on) {
          _granted.add(i.key);
        } else {
          _granted.remove(i.key);
        }
      }
    });
  }

  void _togglePerm(String key, bool on) {
    setState(() {
      if (on) {
        _granted.add(key);
      } else {
        _granted.remove(key);
      }
    });
  }

  Future<void> _submit() async {
    if (_name.text.trim().length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a role name')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      if (widget.existing == null) {
        await ref
            .read(rolesApiProvider)
            .create(_name.text.trim(), _granted.toList());
      } else {
        await ref.read(rolesApiProvider).update(
              widget.existing!.id,
              name: _name.text.trim(),
              permissions: _ownerLocked ? null : _granted.toList(),
            );
      }
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(widget.existing == null
                ? 'Role created'
                : 'Role updated')),
      );
    } on DioException catch (e) {
      final msg = (e.response?.data is Map &&
              (e.response!.data['message'] is String))
          ? e.response!.data['message'] as String
          : 'Save failed';
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int get _total =>
      widget.catalog.fold<int>(0, (a, g) => a + g.items.length);

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isEdit = widget.existing != null;
    final totalGranted = _granted.length;
    final total = _total;
    return Dialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 700),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 10),
              child: Row(
                children: [
                  const Icon(Icons.admin_panel_settings, size: 20),
                  const SizedBox(width: 8),
                  Text(isEdit ? 'Edit role' : 'Create role',
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, size: 20)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: TextField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Role name',
                  hintText: 'e.g. Senior cashier, Technician',
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (_ownerLocked)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B)
                        .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFFF59E0B)
                          .withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: const [
                      Icon(Icons.lock_outline,
                          color: Color(0xFFF59E0B), size: 16),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          "Owner is a system role — all permissions are always granted and cannot be edited. You can still rename it.",
                          style: TextStyle(fontSize: 12, height: 1.45),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Row(
                children: [
                  Text('Permissions',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: palette.muted,
                        letterSpacing: 0.4,
                      )),
                  const Spacer(),
                  Text('$totalGranted / $total granted',
                      style: TextStyle(
                          fontSize: 12,
                          color: palette.muted,
                          fontWeight: FontWeight.w700)),
                  if (!_ownerLocked) ...[
                    const SizedBox(width: 10),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _granted = widget.catalog
                              .expand((g) => g.items.map((i) => i.key))
                              .toSet();
                        });
                      },
                      child: const Text('Select all'),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _granted.clear()),
                      child: const Text('Clear'),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
                children: [
                  for (final g in widget.catalog) ...[
                    _GroupBlock(
                      group: g,
                      granted: _granted,
                      locked: _ownerLocked,
                      onToggleGroup: (on) => _toggleGroup(g, on),
                      onToggle: _togglePerm,
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 4, 22, 18),
              child: SizedBox(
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
                      : (isEdit ? 'Save changes' : 'Create role')),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupBlock extends StatelessWidget {
  final PermissionGroup group;
  final Set<String> granted;
  final bool locked;
  final ValueChanged<bool> onToggleGroup;
  final void Function(String key, bool on) onToggle;
  const _GroupBlock({
    required this.group,
    required this.granted,
    required this.locked,
    required this.onToggleGroup,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final count =
        group.items.where((i) => granted.contains(i.key)).length;
    final all = count == group.items.length && count > 0;
    final some = count > 0 && !all;
    return Container(
      decoration: BoxDecoration(
        color: palette.surface2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(group.group,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800)),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: VybixColors.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text('$count/${group.items.length}',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: VybixColors.primary,
                    )),
              ),
              const Spacer(),
              if (!locked)
                Transform.scale(
                  scale: 0.85,
                  child: Switch(
                    value: all,
                    onChanged: (_) => onToggleGroup(!all),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final i in group.items)
                _PermChip(
                  label: i.label,
                  granted: granted.contains(i.key),
                  locked: locked,
                  onChanged: (v) => onToggle(i.key, v),
                ),
            ],
          ),
          if (some && !all)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Partial access',
                  style: TextStyle(
                      fontSize: 11,
                      color: palette.muted,
                      fontWeight: FontWeight.w600)),
            ),
        ],
      ),
    );
  }
}

class _PermChip extends StatelessWidget {
  final String label;
  final bool granted;
  final bool locked;
  final ValueChanged<bool> onChanged;
  const _PermChip({
    required this.label,
    required this.granted,
    required this.locked,
    required this.onChanged,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color =
        granted ? const Color(0xFF22C55E) : palette.muted;
    return InkWell(
      onTap: locked ? null : () => onChanged(!granted),
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(
            horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: granted
              ? const Color(0xFF22C55E).withValues(alpha: 0.12)
              : palette.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: granted
                ? const Color(0xFF22C55E).withValues(alpha: 0.4)
                : palette.border,
            width: granted ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              granted
                  ? Icons.check_circle
                  : Icons.radio_button_unchecked,
              size: 14,
              color: color,
            ),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: granted
                      ? Theme.of(context).colorScheme.onSurface
                      : palette.muted,
                )),
          ],
        ),
      ),
    );
  }
}
