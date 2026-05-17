import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Single source of truth for which page is showing.
enum InstallStage {
  welcome,
  features,
  permissions,
  installing,
  finished,
  failed,
}

/// User-toggled options on the Permissions page. Every toggle defaults to
/// `true` because we tell the user "Recommended for the best experience".
class InstallOptions {
  final bool desktopShortcut;
  final bool startMenuShortcut;
  final bool pinTaskbar;
  final bool toastNotifications;
  final bool autostart;
  final bool firewallAllow;

  const InstallOptions({
    this.desktopShortcut = true,
    this.startMenuShortcut = true,
    this.pinTaskbar = true,
    this.toastNotifications = true,
    this.autostart = true,
    this.firewallAllow = true,
  });

  InstallOptions copyWith({
    bool? desktopShortcut,
    bool? startMenuShortcut,
    bool? pinTaskbar,
    bool? toastNotifications,
    bool? autostart,
    bool? firewallAllow,
  }) {
    return InstallOptions(
      desktopShortcut: desktopShortcut ?? this.desktopShortcut,
      startMenuShortcut: startMenuShortcut ?? this.startMenuShortcut,
      pinTaskbar: pinTaskbar ?? this.pinTaskbar,
      toastNotifications: toastNotifications ?? this.toastNotifications,
      autostart: autostart ?? this.autostart,
      firewallAllow: firewallAllow ?? this.firewallAllow,
    );
  }
}

/// Phase-by-phase status for the Installing page progress bar.
class InstallProgress {
  final double fraction; // 0.0 .. 1.0
  final String phase;
  final String? error;
  const InstallProgress({
    this.fraction = 0,
    this.phase = '',
    this.error,
  });
}

/// Riverpod controllers
class StageController extends Notifier<InstallStage> {
  @override
  InstallStage build() => InstallStage.welcome;
  void go(InstallStage s) => state = s;
}

final stageProvider =
    NotifierProvider<StageController, InstallStage>(StageController.new);

class OptionsController extends Notifier<InstallOptions> {
  @override
  InstallOptions build() => const InstallOptions();
  void update(InstallOptions o) => state = o;
}

final optionsProvider =
    NotifierProvider<OptionsController, InstallOptions>(
  OptionsController.new,
);

class ProgressController extends Notifier<InstallProgress> {
  @override
  InstallProgress build() => const InstallProgress();
  void update(InstallProgress p) => state = p;
}

final progressProvider =
    NotifierProvider<ProgressController, InstallProgress>(
  ProgressController.new,
);

/// Installation root path on disk. Resolved once at startup.
class _InstallPath extends Notifier<String?> {
  @override
  String? build() => null;
  @override
  set state(String? v) => super.state = v;
}

final installPathProvider =
    NotifierProvider<_InstallPath, String?>(_InstallPath.new);
