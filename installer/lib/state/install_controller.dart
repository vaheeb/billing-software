import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/firewall_service.dart';
import '../services/install_paths.dart';
import '../services/payload_service.dart';
import '../services/registry_service.dart';
import '../services/shortcut_service.dart';
import 'install_state.dart';

/// Runs every install phase end-to-end, pushing live progress back to the
/// `progressProvider`. Designed so the UI just calls `runInstall(ref)` and
/// listens to progress.
class InstallRunner {
  final Ref ref;
  InstallRunner(this.ref);

  Future<void> runInstall() async {
    final progress = ref.read(progressProvider.notifier);
    final opts = ref.read(optionsProvider);
    try {
      // ── 0..05: prepare folders ─────────────────────────────────
      progress.update(const InstallProgress(
        fraction: 0.02,
        phase: 'Preparing install folder…',
      ));
      final root = InstallPaths.installRoot();
      final dir = Directory(root);
      if (dir.existsSync()) {
        // Best-effort clean of previous install (non-recursive force on
        // file conflicts so we don't blow away user data outside our root).
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      }
      await dir.create(recursive: true);
      ref.read(installPathProvider.notifier).state = root;

      // ── 05..70: extract payload ────────────────────────────────
      progress.update(const InstallProgress(
        fraction: 0.06,
        phase: 'Unpacking app files…',
      ));
      final payload = PayloadService();
      await payload.extract(
        root,
        onProgress: (f, file) {
          progress.update(InstallProgress(
            fraction: 0.06 + (f * 0.64),
            phase: 'Unpacking ${_short(file)}',
          ));
        },
      );

      // ── 70..78: shortcuts ──────────────────────────────────────
      final shortcuts = ShortcutService();
      if (opts.desktopShortcut) {
        progress.update(const InstallProgress(
          fraction: 0.71,
          phase: 'Creating desktop shortcut…',
        ));
        await shortcuts.createDesktopShortcut();
      }
      if (opts.startMenuShortcut) {
        progress.update(const InstallProgress(
          fraction: 0.74,
          phase: 'Adding to Start Menu…',
        ));
        await shortcuts.createStartMenuShortcut();
      }
      if (opts.pinTaskbar) {
        progress.update(const InstallProgress(
          fraction: 0.77,
          phase: 'Pinning to taskbar…',
        ));
        await shortcuts.pinToTaskbar();
      }

      // ── 78..90: registry ───────────────────────────────────────
      progress.update(const InstallProgress(
        fraction: 0.80,
        phase: 'Registering with Windows…',
      ));
      final reg = RegistryService();
      reg.writeUninstallEntry(installSizeKb: await _sizeKb(dir));
      reg.registerAppUserModelId();
      if (opts.autostart) {
        progress.update(const InstallProgress(
          fraction: 0.85,
          phase: 'Enabling start with Windows…',
        ));
        reg.enableAutostart();
      } else {
        reg.disableAutostart();
      }

      // ── 90..96: firewall ───────────────────────────────────────
      if (opts.firewallAllow) {
        progress.update(const InstallProgress(
          fraction: 0.92,
          phase: 'Configuring Windows Firewall…',
        ));
        await FirewallService().addAllowRule();
      }

      // ── 96..100: finalise ──────────────────────────────────────
      progress.update(const InstallProgress(
        fraction: 0.99,
        phase: 'Almost there…',
      ));
      await Future<void>.delayed(const Duration(milliseconds: 320));
      progress.update(const InstallProgress(
        fraction: 1.0,
        phase: 'Installed',
      ));
      ref.read(stageProvider.notifier).go(InstallStage.finished);
    } catch (e, st) {
      progress.update(InstallProgress(
        fraction: 0,
        phase: 'Install failed',
        error: '$e\n$st',
      ));
      ref.read(stageProvider.notifier).go(InstallStage.failed);
    }
  }

  Future<int> _sizeKb(Directory dir) async {
    var bytes = 0;
    try {
      await for (final f
          in dir.list(recursive: true, followLinks: false)) {
        if (f is File) {
          try {
            bytes += await f.length();
          } catch (_) {}
        }
      }
    } catch (_) {}
    return (bytes / 1024).round();
  }

  String _short(String s) {
    if (s.length <= 48) return s;
    return '…${s.substring(s.length - 47)}';
  }
}

final installRunnerProvider =
    Provider<InstallRunner>((ref) => InstallRunner(ref));
