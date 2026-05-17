import 'package:flutter/material.dart';

class StatusChip extends StatelessWidget {
  final String status;
  const StatusChip({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    late final Color color;
    late final String label;
    switch (status) {
      case 'ACTIVE':
        color = const Color(0xFF22C55E);
        label = 'Active';
        break;
      case 'FREE_TRIAL':
        color = const Color(0xFFF59E0B);
        label = 'Trial';
        break;
      case 'SUSPENDED':
        color = const Color(0xFFEF4444);
        label = 'Suspended';
        break;
      case 'CANCELLED':
        color = const Color(0xFF9CA3AF);
        label = 'Cancelled';
        break;
      default:
        color = const Color(0xFF9CA3AF);
        label = status;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: color,
          )),
    );
  }
}
