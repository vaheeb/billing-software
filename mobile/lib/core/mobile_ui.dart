import 'package:flutter/material.dart';

import '../app/theme.dart';

/// ────────────────────────────────────────────────────────────────
/// VYBIX MOBILE DESIGN SYSTEM
/// ────────────────────────────────────────────────────────────────
///
/// Reusable mobile-first widgets every redesigned screen consumes.
/// One shared visual language across the whole app:
///   • Glass surface cards with 1px border
///   • 18-22px corner radius
///   • Soft shadows, gradient brand accents
///   • Big bold w900 numerics with negative letter-spacing
///   • Pill chips for filters/status (rounded full)
///
/// Anywhere you see "redesigned for mobile" in this codebase, it's
/// using these primitives.

/// Standard mobile screen wrapper.
///
/// Provides a tall sticky header (title + optional subtitle + optional
/// trailing pill) and a body. Pull-to-refresh aware via [onRefresh].
class MobileScaffold extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget body;
  final List<Widget>? actions;
  final Future<void> Function()? onRefresh;
  final Color? heroColor;
  const MobileScaffold({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.actions,
    this.onRefresh,
    this.heroColor,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hero = heroColor ?? VybixColors.primary;
    final content = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      children: [
        // Title block — bold, generous spacing.
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 4,
                height: 36,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  gradient: LinearGradient(
                    colors: [hero, hero.withValues(alpha: 0.4)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (actions != null) ...actions!,
            ],
          ),
        ),
        body,
      ],
    );
    if (onRefresh == null) return content;
    return RefreshIndicator(
      onRefresh: onRefresh!,
      color: VybixColors.primary,
      child: content,
    );
  }
}

/// Pill-shaped search field. Shows a clear-X on the right when there's
/// text, and an optional barcode-scan button if [onScan] is provided.
class MobileSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final VoidCallback? onScan;
  final EdgeInsets padding;
  const MobileSearchBar({
    super.key,
    required this.controller,
    this.hint = 'Search…',
    this.onScan,
    this.padding = const EdgeInsets.fromLTRB(20, 0, 20, 12),
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: padding,
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: palette.border),
        ),
        child: Row(
          children: [
            const SizedBox(width: 14),
            Icon(Icons.search_rounded, size: 18, color: palette.muted),
            const SizedBox(width: 8),
            Expanded(
              child: ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                builder: (_, v, _) => TextField(
                  controller: controller,
                  decoration: InputDecoration(
                    hintText: hint,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    hintStyle: TextStyle(
                      color: palette.muted,
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (_, v, _) {
                if (v.text.isEmpty) return const SizedBox(width: 0);
                return IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close_rounded,
                      size: 18, color: palette.muted),
                  onPressed: () => controller.clear(),
                );
              },
            ),
            if (onScan != null)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.qr_code_scanner_rounded,
                      size: 20, color: VybixColors.primary),
                  onPressed: onScan,
                ),
              )
            else
              const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }
}

/// Generic pill-filter row. Pass options + selected key.
///
/// ```dart
///   MobilePillFilters\<String\>(
///     options: [
///       PillOption(key: 'all', label: 'All', color: VybixColors.primary),
///       PillOption(key: 'paid', label: 'Paid', color: green),
///     ],
///     value: 'all',
///     onChanged: (k) => setState(() => _filter = k),
///   );
/// ```
class PillOption<T> {
  final T key;
  final String label;
  final Color color;
  final IconData? icon;
  final int? badge;
  const PillOption({
    required this.key,
    required this.label,
    required this.color,
    this.icon,
    this.badge,
  });
}

class MobilePillFilters<T> extends StatelessWidget {
  final List<PillOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;
  final EdgeInsets padding;
  const MobilePillFilters({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 8),
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SizedBox(
      height: 38,
      child: ListView.separated(
        padding: padding,
        scrollDirection: Axis.horizontal,
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final o = options[i];
          final active = o.key == value;
          return Material(
            color: active
                ? o.color.withValues(alpha: 0.15)
                : palette.surface,
            borderRadius: BorderRadius.circular(99),
            child: InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: () => onChanged(o.key),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: active ? o.color : palette.border,
                    width: active ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (o.icon != null) ...[
                      Icon(o.icon,
                          size: 14,
                          color: active ? o.color : palette.muted),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      o.label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: active ? o.color : palette.muted,
                        letterSpacing: 0.1,
                      ),
                    ),
                    if (o.badge != null && o.badge! > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: o.color.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '${o.badge}',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            color: o.color,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Beautifully-designed mobile list row with leading badge, title,
/// subtitle, optional trailing widget. Tappable.
class MobileListCard extends StatelessWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final String? subtitle2;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? accent;
  const MobileListCard({
    super.key,
    required this.title,
    this.leading,
    this.subtitle,
    this.subtitle2,
    this.trailing,
    this.onTap,
    this.accent,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: accent != null
                  ? accent!.withValues(alpha: 0.28)
                  : palette.border,
              width: 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.1,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (subtitle2 != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle2!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: palette.muted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 10),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Coloured icon badge — used as `leading` in [MobileListCard].
class MobileIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const MobileIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 44,
  });
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: 0.28),
            color.withValues(alpha: 0.12),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Icon(icon, color: color, size: size * 0.46),
    );
  }
}

/// Initial-letter avatar — used for customer/staff/supplier rows.
class MobileLetterAvatar extends StatelessWidget {
  final String name;
  final Color? color;
  final double size;
  const MobileLetterAvatar({
    super.key,
    required this.name,
    this.color,
    this.size = 44,
  });
  @override
  Widget build(BuildContext context) {
    final letter = name.isNotEmpty ? name.trim()[0].toUpperCase() : '?';
    final hash = name.codeUnits.fold(0, (a, b) => a + b);
    final picks = const [
      Color(0xFF6366F1), Color(0xFFEC4899), Color(0xFF22C55E),
      Color(0xFFF59E0B), Color(0xFF06B6D4), Color(0xFF8B5CF6),
      Color(0xFFEF4444), Color(0xFF10B981),
    ];
    final c = color ?? picks[hash % picks.length];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [c, c.withValues(alpha: 0.55)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.40,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

/// Status pill — small colored chip for "Paid", "Partial", etc.
class MobileStatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  const MobileStatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w900,
              fontSize: 10.5,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

/// Empty / error / "no results" state.
class MobileEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final String? ctaLabel;
  final VoidCallback? onCta;
  final Color color;
  const MobileEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.ctaLabel,
    this.onCta,
    this.color = VybixColors.primary,
  });
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 60, 24, 60),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  color.withValues(alpha: 0.22),
                  color.withValues(alpha: 0.06),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Icon(icon, color: color, size: 38),
          ),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.3,
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 8),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                color: palette.muted,
                fontWeight: FontWeight.w600,
                height: 1.45,
              ),
            ),
          ],
          if (ctaLabel != null && onCta != null) ...[
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onCta,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(ctaLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

/// Brand-gradient FAB — drop-in replacement for FloatingActionButton.
class MobileGradientFab extends StatelessWidget {
  final IconData icon;
  final String? label;
  final VoidCallback onTap;
  const MobileGradientFab({
    super.key,
    required this.icon,
    required this.onTap,
    this.label,
  });
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(99),
        gradient: const LinearGradient(
          colors: [VybixColors.primary, VybixColors.accent],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: VybixColors.primary.withValues(alpha: 0.45),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(99),
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: label == null ? 18 : 22,
              vertical: 14,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: Colors.white, size: 22),
                if (label != null) ...[
                  const SizedBox(width: 8),
                  Text(
                    label!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
