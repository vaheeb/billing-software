import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../auth/auth_controller.dart';
import 'trial_state.dart';

/// Slim banner pinned across the top of the home shell. Hidden when the
/// shop is on a paid plan. Yellow during ok-trial, red during warning,
/// dark-red on expired (and the expired block screen takes over the
/// rest of the body anyway).
class TrialBanner extends ConsumerWidget {
  const TrialBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trialControllerProvider);
    final phase = t.phase();
    if (phase == TrialPhase.notTrial) return const SizedBox.shrink();

    final days = t.daysRemaining();
    final (bg, fg, label, icon) = switch (phase) {
      TrialPhase.trialOk => (
        const Color(0xFFF59E0B),
        Colors.white,
        'Free trial — ${days ?? "?"} day${days == 1 ? "" : "s"} left. Upgrade anytime.',
        Icons.access_time_filled_rounded,
      ),
      TrialPhase.trialWarning => (
        const Color(0xFFEF4444),
        Colors.white,
        days != null && days >= 0
            ? 'Trial ends in $days day${days == 1 ? "" : "s"}. Please upgrade to keep using Vybix.'
            : 'Your trial is ending. Please upgrade to keep using Vybix.',
        Icons.warning_rounded,
      ),
      TrialPhase.trialExpired => (
        const Color(0xFF7F1D1D),
        Colors.white,
        'Trial expired. Contact support to upgrade and unlock Vybix.',
        Icons.lock_outline_rounded,
      ),
      TrialPhase.unknown => (
        const Color(0xFF6366F1),
        Colors.white,
        'Free trial active.',
        Icons.access_time_filled_rounded,
      ),
      TrialPhase.notTrial => (
        const Color(0xFF10B981),
        Colors.white,
        '',
        Icons.check_circle_outline,
      ),
    };

    return Material(
      color: bg,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Icon(icon, size: 16, color: fg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: fg,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (phase != TrialPhase.trialExpired)
                _UpgradeChip(onWhite: false),
            ],
          ),
        ),
      ),
    );
  }
}

/// Once-per-launch popup. Shown the first time the user reaches the
/// home shell when `trialWarning` (≤ 4 days remaining). Dismissable
/// but reappears on the next app launch as long as the warning holds.
class TrialWarningGate extends ConsumerStatefulWidget {
  final Widget child;
  const TrialWarningGate({super.key, required this.child});
  @override
  ConsumerState<TrialWarningGate> createState() => _TrialWarningGateState();
}

class _TrialWarningGateState extends ConsumerState<TrialWarningGate> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShow());
  }

  void _maybeShow() {
    if (_shown || !mounted) return;
    final t = ref.read(trialControllerProvider);
    if (t.phase() != TrialPhase.trialWarning) return;
    _shown = true;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _TrialWarningDialog(days: t.daysRemaining() ?? 0),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Re-trigger on phase changes (e.g. trial just slid into warning).
    ref.listen<TrialSnapshot>(trialControllerProvider, (prev, next) {
      if (prev?.phase() != next.phase() &&
          next.phase() == TrialPhase.trialWarning) {
        _shown = false;
        _maybeShow();
      }
    });
    return widget.child;
  }
}

class _TrialWarningDialog extends StatelessWidget {
  final int days;
  const _TrialWarningDialog({required this.days});
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFEF4444).withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.warning_rounded,
                color: Color(0xFFEF4444), size: 22),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Your trial is almost over',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              days > 0
                  ? 'You\'re using Vybix on the free trial. '
                      '$days day${days == 1 ? "" : "s"} left.'
                  : 'Your trial ends today.',
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            const Text(
              'Once it ends, billing, reports, and stock screens will be '
              'locked until your shop is upgraded to a paid plan. Reach '
              'out to your Vybix support contact to upgrade — it takes a '
              'minute.',
              style: TextStyle(fontSize: 13, height: 1.55),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Remind me later'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.workspace_premium, size: 16),
          label: const Text('Got it'),
          style: FilledButton.styleFrom(
            backgroundColor: VybixColors.primary,
          ),
        ),
      ],
    );
  }
}

/// Full-screen lock when the trial is past its `subscriptionUntil`.
/// Kept friendly — clear what to do, no panic — but nothing else on
/// the app is reachable until support unlocks the shop.
class TrialExpiredBlock extends ConsumerWidget {
  const TrialExpiredBlock({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B1020),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFFEF4444),
                          Color(0xFFF59E0B),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFEF4444).withValues(alpha: 0.45),
                          blurRadius: 28,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.lock_outline_rounded,
                        color: Colors.white, size: 38),
                  ),
                  const SizedBox(height: 20),
                  ShaderMask(
                    shaderCallback: (b) => const LinearGradient(
                      colors: [Color(0xFFEF4444), Color(0xFFF59E0B)],
                    ).createShader(b),
                    child: const Text(
                      'Trial ended',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.6,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Your free Vybix Smart Invoice trial has ended. To '
                    'unlock billing, reports, stock and everything else, '
                    'please contact your Vybix support team to upgrade.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFFE9EDFB),
                      fontSize: 14,
                      height: 1.6,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'How to upgrade',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            letterSpacing: 0.4,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          '1. Contact your Vybix support representative.\n'
                          '2. Confirm your plan + billing details.\n'
                          '3. Once support marks your shop ACTIVE, this '
                          'screen disappears the next time you open Vybix '
                          '(no reinstall needed).',
                          style: TextStyle(
                            color: Color(0xFFC7CDE7),
                            fontSize: 12.5,
                            height: 1.65,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () =>
                            ref.read(authControllerProvider.notifier).logout(),
                        icon: const Icon(Icons.logout, size: 16),
                        label: const Text('Sign out'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: BorderSide(
                              color: Colors.white.withValues(alpha: 0.4)),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 14),
                        ),
                      ),
                      const SizedBox(width: 12),
                      _UpgradeChip(onWhite: true, big: true),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UpgradeChip extends StatelessWidget {
  final bool onWhite;
  final bool big;
  const _UpgradeChip({required this.onWhite, this.big = false});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: big ? 16 : 10, vertical: big ? 12 : 4),
      decoration: BoxDecoration(
        color: onWhite ? Colors.white : Colors.white.withValues(alpha: 0.20),
        borderRadius: BorderRadius.circular(big ? 14 : 999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.workspace_premium,
            size: big ? 16 : 12,
            color: onWhite
                ? const Color(0xFFEF4444)
                : Colors.white,
          ),
          SizedBox(width: big ? 8 : 4),
          Text(
            'Upgrade',
            style: TextStyle(
              color: onWhite
                  ? const Color(0xFFEF4444)
                  : Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: big ? 14 : 11,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}
