import 'package:flutter/material.dart';

import '../../../app/theme.dart';

/// Reusable shop logo avatar â€” shows image if provided, else initials.
class ShopLogo extends StatelessWidget {
  final String? logoUrl;
  final String fallbackName;
  final double size;
  final double radius;

  const ShopLogo({
    super.key,
    required this.fallbackName,
    this.logoUrl,
    this.size = 40,
    this.radius = 10,
  });

  @override
  Widget build(BuildContext context) {
    final letter = fallbackName.isNotEmpty
        ? fallbackName.trim().substring(0, 1).toUpperCase()
        : '?';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: logoUrl == null
            ? const LinearGradient(
                colors: [VybixColors.primary, VybixColors.accent],
              )
            : null,
        color: logoUrl == null ? null : Colors.white,
        borderRadius: BorderRadius.circular(radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: logoUrl != null
          ? Image.network(
              logoUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _Fallback(letter: letter),
            )
          : _Fallback(letter: letter, whiteText: true),
    );
  }
}

class _Fallback extends StatelessWidget {
  final String letter;
  final bool whiteText;
  const _Fallback({required this.letter, this.whiteText = false});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        letter,
        style: TextStyle(
          color: whiteText ? Colors.white : VybixColors.primary,
          fontWeight: FontWeight.w800,
          fontSize: 15,
        ),
      ),
    );
  }
}
