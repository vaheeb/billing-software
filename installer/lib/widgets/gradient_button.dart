import 'package:flutter/material.dart';
import '../theme/installer_theme.dart';

/// Branded primary action button — gradient fill, soft glow, icon + label.
/// Disabled state collapses to a dim flat surface.
class GradientButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final double width;
  final double height;
  final bool dense;
  const GradientButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.width = 180,
    this.height = 50,
    this.dense = false,
  });

  @override
  State<GradientButton> createState() => _GradientButtonState();
}

class _GradientButtonState extends State<GradientButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    return MouseRegion(
      cursor: enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.forbidden,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: widget.width,
          height: widget.dense ? 40 : widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: enabled ? kPrimaryGradient : null,
            color: enabled ? null : VybixColors.surface2,
            boxShadow: enabled
                ? [
                    BoxShadow(
                      color: VybixColors.primary
                          .withValues(alpha: _hover ? 0.55 : 0.35),
                      blurRadius: _hover ? 28 : 18,
                      offset: Offset(0, _hover ? 14 : 8),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  color: enabled
                      ? Colors.white
                      : VybixColors.muted,
                  size: widget.dense ? 16 : 18,
                ),
                const SizedBox(width: 8),
              ],
              Text(
                widget.label,
                style: TextStyle(
                  color: enabled
                      ? Colors.white
                      : VybixColors.muted,
                  fontWeight: FontWeight.w800,
                  fontSize: widget.dense ? 13 : 14.5,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Subtle outlined "Back" / "Skip" button.
class GhostButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  const GhostButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
  });
  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: icon != null
          ? Icon(icon, size: 16, color: VybixColors.muted)
          : const SizedBox.shrink(),
      label: Text(
        label,
        style: const TextStyle(
          color: VybixColors.muted,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
