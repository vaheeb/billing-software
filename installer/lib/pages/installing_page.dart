import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../state/install_controller.dart';
import '../state/install_state.dart';
import '../theme/installer_theme.dart';
import '../widgets/page_chrome.dart';
import '../widgets/vybix_logo.dart';

const _tips = <String>[
  'Tip — Press F2 in the bill screen to focus the IMEI scanner instantly.',
  'Tip — Owners can hop between branches with one tap; staff stay on theirs.',
  'Tip — Every refund asks "log to expense?" so your books always balance.',
  'Tip — Pick from five print templates in Settings → Print Setup.',
  'Tip — Daily attendance resets at midnight India time, not UTC.',
  'Tip — Used-phone intake supports outright, deposit-then-balance and consignment.',
];

class InstallingPage extends ConsumerStatefulWidget {
  const InstallingPage({super.key});
  @override
  ConsumerState<InstallingPage> createState() => _InstallingPageState();
}

class _InstallingPageState extends ConsumerState<InstallingPage>
    with TickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..repeat();
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);
  Timer? _tipTimer;
  int _tip = 0;
  bool _kicked = false;

  @override
  void initState() {
    super.initState();
    _tipTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted) return;
      setState(() => _tip = (_tip + 1) % _tips.length);
    });
    // Kick off the actual install on first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_kicked) return;
      _kicked = true;
      ref.read(installRunnerProvider).runInstall();
    });
  }

  @override
  void dispose() {
    _spin.dispose();
    _pulse.dispose();
    _tipTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(progressProvider);
    return PageChrome(
      currentStep: 3,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedBuilder(
              animation: Listenable.merge([_spin, _pulse]),
              builder: (_, _) => Transform.scale(
                scale: 1 + (_pulse.value * 0.04),
                child: VybixLogo(
                  size: 110,
                  rotation: _spin.value * 6.28,
                ),
              ),
            ),
            const SizedBox(height: 28),
            ShaderMask(
              shaderCallback: (b) => kPrimaryGradient.createShader(b),
              child: Text(
                'Installing Vybix Smart Invoice…',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.4,
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: 520,
              child: Text(
                p.phase.isEmpty ? 'Getting ready…' : p.phase,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: VybixColors.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 22),
            _ProgressTrack(fraction: p.fraction),
            const SizedBox(height: 6),
            SizedBox(
              width: 520,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${(p.fraction * 100).toStringAsFixed(0)}%',
                    style: const TextStyle(
                      color: VybixColors.muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Text(
                    'Vybix Smart Invoice  ·  v1.0.0',
                    style: TextStyle(
                      color: VybixColors.muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 380),
              transitionBuilder: (c, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.12),
                    end: Offset.zero,
                  ).animate(a),
                  child: c,
                ),
              ),
              child: Container(
                key: ValueKey(_tip),
                width: 520,
                padding: const EdgeInsets.symmetric(
                    horizontal: 18, vertical: 12),
                decoration: BoxDecoration(
                  color: VybixColors.surface.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: VybixColors.border),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.lightbulb_rounded,
                        size: 16, color: VybixColors.amber),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _tips[_tip],
                        style: const TextStyle(
                          color: VybixColors.text,
                          fontSize: 12.5,
                          height: 1.4,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressTrack extends StatelessWidget {
  final double fraction;
  const _ProgressTrack({required this.fraction});
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 520,
      height: 10,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: Stack(
          children: [
            Container(color: VybixColors.surface2),
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: 520 * fraction.clamp(0.0, 1.0),
              decoration: const BoxDecoration(gradient: kPrimaryGradient),
            ),
          ],
        ),
      ),
    );
  }
}
