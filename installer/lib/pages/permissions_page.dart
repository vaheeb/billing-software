import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../state/install_state.dart';
import '../theme/installer_theme.dart';
import '../widgets/gradient_button.dart';
import '../widgets/page_chrome.dart';

class PermissionsPage extends ConsumerWidget {
  const PermissionsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final opts = ref.watch(optionsProvider);
    return PageChrome(
      currentStep: 2,
      leading: GhostButton(
        label: 'Back',
        icon: Icons.arrow_back_rounded,
        onPressed: () => ref
            .read(stageProvider.notifier)
            .go(InstallStage.features),
      ),
      trailing: GradientButton(
        label: 'Install now',
        icon: Icons.download_rounded,
        onPressed: () => ref
            .read(stageProvider.notifier)
            .go(InstallStage.installing),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 6),
          ShaderMask(
            shaderCallback: (b) => kPrimaryGradient.createShader(b),
            child: const Text(
              'A few quick permissions',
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
            'All recommended for the best experience — uncheck only if '
            'you really know you don\'t want it.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: VybixColors.muted,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 22),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                _PermTile(
                  icon: Icons.desktop_windows_rounded,
                  tint: const [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                  title: 'Desktop shortcut',
                  body:
                      'Add a Vybix Smart Invoice icon to the desktop for one-click access.',
                  value: opts.desktopShortcut,
                  recommended: true,
                  onChanged: (v) => ref
                      .read(optionsProvider.notifier)
                      .update(opts.copyWith(desktopShortcut: v)),
                ),
                _PermTile(
                  icon: Icons.menu_book_rounded,
                  tint: const [Color(0xFF8B5CF6), Color(0xFFEC4899)],
                  title: 'Start Menu entry',
                  body:
                      'Group the app under "Vybix" in Windows Start Menu for easy launching.',
                  value: opts.startMenuShortcut,
                  onChanged: (v) => ref
                      .read(optionsProvider.notifier)
                      .update(opts.copyWith(startMenuShortcut: v)),
                ),
                _PermTile(
                  icon: Icons.push_pin_rounded,
                  tint: const [Color(0xFF06B6D4), Color(0xFF6366F1)],
                  title: 'Pin to taskbar',
                  body:
                      'Keep Vybix one click away on your Windows taskbar.',
                  value: opts.pinTaskbar,
                  onChanged: (v) => ref
                      .read(optionsProvider.notifier)
                      .update(opts.copyWith(pinTaskbar: v)),
                ),
                _PermTile(
                  icon: Icons.notifications_active_rounded,
                  tint: const [Color(0xFFF59E0B), Color(0xFFEF4444)],
                  title: 'Desktop notifications',
                  body:
                      'Show toast alerts for low stock, pending repairs, refund confirmations and more.',
                  value: opts.toastNotifications,
                  onChanged: (v) => ref
                      .read(optionsProvider.notifier)
                      .update(opts.copyWith(toastNotifications: v)),
                ),
                _PermTile(
                  icon: Icons.power_settings_new_rounded,
                  tint: const [Color(0xFF10B981), Color(0xFF06B6D4)],
                  title: 'Start with Windows',
                  body:
                      'Auto-launch Vybix when you turn the shop PC on so you\'re ready before the first customer.',
                  value: opts.autostart,
                  onChanged: (v) => ref
                      .read(optionsProvider.notifier)
                      .update(opts.copyWith(autostart: v)),
                ),
                _PermTile(
                  icon: Icons.shield_rounded,
                  tint: const [Color(0xFFEC4899), Color(0xFF8B5CF6)],
                  title: 'Allow through Windows Firewall',
                  body:
                      'Let the app reach your Vybix server so bills and reports sync without prompts.',
                  value: opts.firewallAllow,
                  onChanged: (v) => ref
                      .read(optionsProvider.notifier)
                      .update(opts.copyWith(firewallAllow: v)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PermTile extends StatefulWidget {
  final IconData icon;
  final List<Color> tint;
  final String title;
  final String body;
  final bool value;
  final bool recommended;
  final ValueChanged<bool> onChanged;
  const _PermTile({
    required this.icon,
    required this.tint,
    required this.title,
    required this.body,
    required this.value,
    required this.onChanged,
    this.recommended = false,
  });

  @override
  State<_PermTile> createState() => _PermTileState();
}

class _PermTileState extends State<_PermTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: () => widget.onChanged(!widget.value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(
                horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: VybixColors.surface.withValues(
                  alpha: _hover ? 0.92 : 0.78),
              border: Border.all(
                color: widget.value
                    ? widget.tint.first.withValues(alpha: 0.55)
                    : VybixColors.border,
                width: widget.value ? 1.2 : 0.8,
              ),
              boxShadow: widget.value
                  ? [
                      BoxShadow(
                        color: widget.tint.first
                            .withValues(alpha: 0.32),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: widget.value
                          ? widget.tint
                          : [
                              VybixColors.surface2,
                              VybixColors.surface2
                            ],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    widget.icon,
                    color:
                        widget.value ? Colors.white : VybixColors.muted,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              widget.title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (widget.recommended) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF10B981),
                                    Color(0xFF06B6D4),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.star_rounded,
                                    size: 11,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 3),
                                  Text(
                                    'Recommended',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        widget.body,
                        style: const TextStyle(
                          color: VybixColors.muted,
                          fontSize: 12,
                          height: 1.45,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                _Toggle(value: widget.value, tint: widget.tint),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  final bool value;
  final List<Color> tint;
  const _Toggle({required this.value, required this.tint});
  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: 46,
      height: 26,
      decoration: BoxDecoration(
        gradient: value
            ? LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: tint)
            : null,
        color: value ? null : VybixColors.surface2,
        borderRadius: BorderRadius.circular(999),
      ),
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.all(3),
          width: 20,
          height: 20,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
