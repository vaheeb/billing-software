import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/smart_invoice_logo.dart';
import '../../app/theme.dart';
import 'auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  bool _remember = true;

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;
    setState(() => _loading = true);
    final err = await ref.read(authControllerProvider.notifier).login(
          phone: _phone.text.trim(),
          password: _password.text,
          remember: _remember,
        );
    if (!mounted) return;
    setState(() => _loading = false);
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
    // On success the auth state changes → router redirects automatically.
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 960;

    return Scaffold(
      body: Stack(
        children: [
          const _AnimatedBackdrop(),
          // Theme toggle
          Positioned(top: 16, right: 16, child: _ThemeToggle()),
          // Content
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints:
                    BoxConstraints(maxWidth: isWide ? 1060 : 440),
                child: isWide ? _buildWide() : _buildCompact(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompact() {
    return _GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: _LoginForm(
          phone: _phone,
          password: _password,
          obscure: _obscure,
          remember: _remember,
          loading: _loading,
          onToggleObscure: () => setState(() => _obscure = !_obscure),
          onToggleRemember: (v) => setState(() => _remember = v),
          onSubmit: _submit,
          showLogo: true,
        ),
      ),
    );
  }

  Widget _buildWide() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.palette.surface,
          border: Border.all(color: context.palette.border),
          borderRadius: BorderRadius.circular(24),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 6, child: _HeroPanel()),
              Expanded(
                flex: 5,
                child: Padding(
                  padding: const EdgeInsets.all(44),
                  child: Center(
                    child: _LoginForm(
                      phone: _phone,
                      password: _password,
                      obscure: _obscure,
                      remember: _remember,
                      loading: _loading,
                      onToggleObscure: () =>
                          setState(() => _obscure = !_obscure),
                      onToggleRemember: (v) =>
                          setState(() => _remember = v),
                      onSubmit: _submit,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ─── Animated backdrop ─────────────────────────────────────────────
class _AnimatedBackdrop extends StatelessWidget {
  const _AnimatedBackdrop();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        // base
        Positioned.fill(
          child: ColoredBox(color: palette.bg),
        ),
        // glowing orbs (cheap "mesh gradient" with radial gradients)
        _Orb(
          alignment: const Alignment(-0.95, -0.9),
          size: 560,
          color: VybixColors.primary.withValues(alpha: isDark ? 0.35 : 0.25),
        ),
        _Orb(
          alignment: const Alignment(0.95, -0.8),
          size: 460,
          color: const Color(0xFF7C3AED).withValues(alpha: isDark ? 0.28 : 0.18),
        ),
        _Orb(
          alignment: const Alignment(0.9, 0.95),
          size: 520,
          color: VybixColors.accent.withValues(alpha: isDark ? 0.30 : 0.20),
        ),
        _Orb(
          alignment: const Alignment(-0.9, 0.95),
          size: 380,
          color: const Color(0xFFEC4899).withValues(alpha: isDark ? 0.20 : 0.12),
        ),
        // dot grid overlay
        Positioned.fill(
          child: CustomPaint(
            painter: _DotGridPainter(
              color: palette.muted.withValues(alpha: isDark ? 0.08 : 0.12),
            ),
          ),
        ),
        // soften with a vignette
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 1.1,
                colors: [
                  Colors.transparent,
                  palette.bg.withValues(alpha: 0.6),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Orb extends StatelessWidget {
  final Alignment alignment;
  final double size;
  final Color color;
  const _Orb({
    required this.alignment,
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [color, color.withValues(alpha: 0)],
            ),
          ),
        ),
      ),
    );
  }
}

class _DotGridPainter extends CustomPainter {
  final Color color;
  _DotGridPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    const step = 28.0;
    const radius = 1.0;
    for (double y = 0; y < size.height; y += step) {
      for (double x = 0; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotGridPainter old) => old.color != color;
}

/// ─── Glass card ────────────────────────────────────────────────────
class _GlassCard extends StatelessWidget {
  final Widget child;
  const _GlassCard({required this.child});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: palette.surface.withValues(alpha: isDark ? 0.72 : 0.82),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: Colors.white.withValues(alpha: isDark ? 0.06 : 0.5),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.08),
                blurRadius: 40,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

/// ─── Hero panel (wide layout) ──────────────────────────────────────
class _HeroPanel extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF4338CA),
            Color(0xFF6366F1),
            Color(0xFF7C3AED),
            Color(0xFF0891B2),
          ],
          stops: [0.0, 0.35, 0.7, 1.0],
        ),
      ),
      child: Stack(
        children: [
          // Decorative blurred glow
          Positioned(
            top: -80,
            left: -80,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  Colors.white.withValues(alpha: 0.25),
                  Colors.transparent,
                ]),
              ),
            ),
          ),
          Positioned(
            bottom: -100,
            right: -60,
            child: Container(
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  VybixColors.accent.withValues(alpha: 0.45),
                  Colors.transparent,
                ]),
              ),
            ),
          ),
          // Subtle noise-like dot pattern
          Positioned.fill(
            child: CustomPaint(
              painter: _DotGridPainter(
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),

          // The previous `Spacer()` inside an IntrinsicHeight Column caused
          // a 22-px bottom overflow when the form pane on the right was
          // shorter than the hero's natural content height. Replaced with
          // fixed gaps + tighter padding so total height matches the form's
          // intrinsic and IntrinsicHeight no longer compresses us.
          Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Brand
                Row(
                  children: [
                    const SmartInvoiceLogo(size: 44, shadow: false),
                    const SizedBox(width: 12),
                    const Text(
                      'SmartInvoice',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),

                // Fixed gap (was Spacer — Spacer + IntrinsicHeight overflows
                // whenever the right-pane form is shorter than the hero's
                // intrinsic content height).
                const SizedBox(height: 36),

                // Floating mini invoice preview
                const _FloatingInvoicePreview(),

                const SizedBox(height: 28),
                const Text(
                  'Run your shop\nlike a pro.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'For mobile shops, computer shops, or both. IMEI / serial tracking, offline billing, GST invoices, exchanges, and multi-branch — all in one app.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 13.5,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: const [
                    _FeatureChip('IMEI & Serial'),
                    _FeatureChip('Offline Billing'),
                    _FeatureChip('GST Ready'),
                    _FeatureChip('Multi-Branch'),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    _AvatarStack(),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Trusted by shops across Kerala',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingInvoicePreview extends StatelessWidget {
  const _FloatingInvoicePreview();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Invoice · INV-1042',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.78),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF22C55E).withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: const Color(0xFF22C55E).withValues(alpha: 0.6),
                  ),
                ),
                child: const Text(
                  'PAID',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(Icons.smartphone,
                    size: 18, color: Colors.white),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'iPhone 15 · 128GB · Blue',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'IMEI · 3556 6412 8972 554',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const Text(
                '₹ 82,000',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AvatarStack extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    const size = 28.0;
    final chars = ['A', 'S', 'R', 'M'];
    final colors = [
      const Color(0xFFF59E0B),
      const Color(0xFF22D3EE),
      const Color(0xFFEC4899),
      const Color(0xFF22C55E),
    ];
    return SizedBox(
      width: (size - 8) * chars.length + 8,
      height: size,
      child: Stack(
        children: [
          for (int i = 0; i < chars.length; i++)
            Positioned(
              left: i * (size - 8),
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colors[i],
                  border:
                      Border.all(color: Colors.white.withValues(alpha: 0.5), width: 2),
                ),
                alignment: Alignment.center,
                child: Text(
                  chars[i],
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FeatureChip extends StatelessWidget {
  final String label;
  const _FeatureChip(this.label);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check_circle_outline,
              size: 13, color: Colors.white),
          const SizedBox(width: 6),
          Text(label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              )),
        ],
      ),
    );
  }
}

/// ─── Login form ────────────────────────────────────────────────────
class _LoginForm extends StatelessWidget {
  final TextEditingController phone;
  final TextEditingController password;
  final bool obscure;
  final bool remember;
  final bool loading;
  final VoidCallback onToggleObscure;
  final ValueChanged<bool> onToggleRemember;
  final VoidCallback onSubmit;
  final bool showLogo;

  const _LoginForm({
    required this.phone,
    required this.password,
    required this.obscure,
    required this.remember,
    required this.loading,
    required this.onToggleObscure,
    required this.onToggleRemember,
    required this.onSubmit,
    this.showLogo = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showLogo) ...[
          const Center(child: SmartInvoiceLogo(size: 64)),
          const SizedBox(height: 20),
        ],
        Text(
          showLogo ? 'Welcome back' : 'Sign in',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
          ),
          textAlign: showLogo ? TextAlign.center : TextAlign.left,
        ),
        const SizedBox(height: 6),
        Text(
          'Enter your credentials to access your shop.',
          style: theme.textTheme.bodyMedium?.copyWith(color: palette.muted),
          textAlign: showLogo ? TextAlign.center : TextAlign.left,
        ),
        const SizedBox(height: 28),
        _Label('Phone number'),
        const SizedBox(height: 6),
        TextField(
          controller: phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            hintText: '+91 98XXX XXXXX',
            prefixIcon: Icon(Icons.phone_outlined, size: 20),
          ),
        ),
        const SizedBox(height: 16),
        _Label('Password'),
        const SizedBox(height: 6),
        TextField(
          controller: password,
          obscureText: obscure,
          decoration: InputDecoration(
            hintText: '••••••••',
            prefixIcon: const Icon(Icons.lock_outline, size: 20),
            suffixIcon: IconButton(
              icon: Icon(
                obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 20,
              ),
              onPressed: onToggleObscure,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: Checkbox(
                value: remember,
                onChanged: (v) => onToggleRemember(v ?? false),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(width: 8),
            Text('Remember me',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w500,
                )),
            const Spacer(),
            TextButton(
              onPressed: () {},
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(40, 30),
              ),
              child: const Text('Forgot password?'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _GradientButton(onTap: loading ? null : onSubmit, loading: loading),
        const SizedBox(height: 20),
        Center(
          child: Text.rich(
            TextSpan(
              style: theme.textTheme.bodySmall?.copyWith(color: palette.muted),
              children: [
                const TextSpan(text: "Don't have an account? "),
                TextSpan(
                  text: 'Contact support',
                  style: const TextStyle(
                    color: VybixColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: context.palette.muted,
        letterSpacing: 0.1,
      ),
    );
  }
}

class _GradientButton extends StatelessWidget {
  final VoidCallback? onTap;
  final bool loading;
  const _GradientButton({required this.onTap, required this.loading});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: Material(
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: onTap == null
                    ? [
                        VybixColors.primary.withValues(alpha: 0.6),
                        VybixColors.accent.withValues(alpha: 0.6),
                      ]
                    : const [
                        VybixColors.primary,
                        Color(0xFF7C3AED),
                        VybixColors.accent,
                      ],
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: VybixColors.primary.withValues(alpha: 0.45),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Center(
              child: loading
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Sign in',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(Icons.arrow_forward_rounded,
                            color: Colors.white, size: 18),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeToggle extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final isDark = mode == ThemeMode.dark;
    return Tooltip(
      message: isDark ? 'Switch to light mode' : 'Switch to dark mode',
      child: Container(
        decoration: BoxDecoration(
          color: context.palette.surface.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: context.palette.border),
        ),
        child: IconButton(
          icon: Icon(
              isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
          onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
        ),
      ),
    );
  }
}
