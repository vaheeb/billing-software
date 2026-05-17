import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../state/install_state.dart';
import '../theme/installer_theme.dart';
import '../widgets/gradient_button.dart';
import '../widgets/page_chrome.dart';

class _Feature {
  final IconData icon;
  final List<Color> tint;
  final String title;
  final String body;
  const _Feature(this.icon, this.tint, this.title, this.body);
}

const _features = <_Feature>[
  _Feature(
    Icons.bolt_rounded,
    [Color(0xFFF59E0B), Color(0xFFEF4444)],
    'Lightning-fast billing',
    'Scan an IMEI, drop the phone in the cart, take payment and print '
        'a GST invoice — all in under ten seconds. Built for the busiest '
        'shop floor.',
  ),
  _Feature(
    Icons.account_tree_rounded,
    [Color(0xFF6366F1), Color(0xFF8B5CF6)],
    'Run every branch from one screen',
    'Owners switch into any branch with a single tap. Staff stay locked '
        'to theirs. Per-branch invoice numbering, stock and reports — out '
        'of the box.',
  ),
  _Feature(
    Icons.auto_graph_rounded,
    [Color(0xFF10B981), Color(0xFF06B6D4)],
    'Books that write themselves',
    'Every refund, supplier payment, salary or used-phone payout asks '
        '"log this to expenses?" and the ledger is updated automatically. '
        'No more end-of-month catch-up.',
  ),
  _Feature(
    Icons.smartphone_rounded,
    [Color(0xFF06B6D4), Color(0xFF6366F1)],
    'Phones tracked unit by unit',
    'IMEI, colour, storage, condition, warranty — every handset has '
        'its own paper trail through stock, sale, exchange or return. '
        'Used-phone intake and consignment built in.',
  ),
  _Feature(
    Icons.build_circle_rounded,
    [Color(0xFFEC4899), Color(0xFFF59E0B)],
    'Repair workshop, included',
    'Receive devices, log diagnostics, assign technicians, take '
        'advances, deliver — every service ticket is auto-numbered '
        'and customer-searchable.',
  ),
  _Feature(
    Icons.print_rounded,
    [Color(0xFF8B5CF6), Color(0xFFEC4899)],
    'Beautiful prints, your branding',
    'Five templates from minimal-thermal to premium A4, your logo, '
        'GSTIN and footer baked in. Reprint any invoice from history '
        'in one tap.',
  ),
];

class FeaturesPage extends ConsumerStatefulWidget {
  const FeaturesPage({super.key});
  @override
  ConsumerState<FeaturesPage> createState() => _FeaturesPageState();
}

class _FeaturesPageState extends ConsumerState<FeaturesPage> {
  final _pageCtrl = PageController(viewportFraction: 0.86);
  Timer? _ticker;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(milliseconds: 4200), (_) {
      if (!mounted) return;
      final next = (_index + 1) % _features.length;
      _pageCtrl.animateToPage(
        next,
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageChrome(
      currentStep: 1,
      leading: GhostButton(
        label: 'Back',
        icon: Icons.arrow_back_rounded,
        onPressed: () => ref
            .read(stageProvider.notifier)
            .go(InstallStage.welcome),
      ),
      trailing: GradientButton(
        label: 'Continue',
        icon: Icons.arrow_forward_rounded,
        onPressed: () => ref
            .read(stageProvider.notifier)
            .go(InstallStage.permissions),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          ShaderMask(
            shaderCallback: (b) => kPrimaryGradient.createShader(b),
            child: const Text(
              'Built for shop owners.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.6,
              ),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Six things you\'ll do every day, made effortless.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: VybixColors.muted,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 22),
          Expanded(
            child: PageView.builder(
              controller: _pageCtrl,
              itemCount: _features.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) {
                final active = i == _index;
                return AnimatedScale(
                  scale: active ? 1.0 : 0.94,
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  child: AnimatedOpacity(
                    opacity: active ? 1.0 : 0.55,
                    duration: const Duration(milliseconds: 320),
                    child: _FeatureCard(feature: _features[i]),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (int i = 0; i < _features.length; i++) ...[
                AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  width: i == _index ? 22 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    gradient: i == _index ? kPrimaryGradient : null,
                    color: i == _index
                        ? null
                        : VybixColors.surface2,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                if (i < _features.length - 1) const SizedBox(width: 6),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _FeatureCard extends StatelessWidget {
  final _Feature feature;
  const _FeatureCard({required this.feature});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Container(
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: VybixColors.surface.withValues(alpha: 0.78),
          border: Border.all(color: VybixColors.border),
          boxShadow: [
            BoxShadow(
              color: feature.tint.first.withValues(alpha: 0.45),
              blurRadius: 60,
              spreadRadius: -10,
              offset: const Offset(0, 22),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: feature.tint,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: feature.tint.first.withValues(alpha: 0.55),
                    blurRadius: 30,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Icon(feature.icon, color: Colors.white, size: 44),
            ),
            const SizedBox(width: 24),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    feature.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.4,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    feature.body,
                    style: const TextStyle(
                      color: VybixColors.text,
                      fontSize: 13.5,
                      height: 1.55,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
