import 'dart:io';

import 'package:win32_registry/win32_registry.dart';

import 'install_paths.dart';

/// Writes the standard Windows registry entries:
///
///  • Add/Remove Programs entry (Control Panel ➝ "Uninstall a program").
///  • Optional autostart entry (`HKCU\…\Run`).
///  • App User Model ID under
///    `HKCU\Software\Classes\AppUserModelId\<aumid>` so toast notifications
///    and taskbar grouping use our display name + icon.
class RegistryService {
  static const _runPath =
      r'Software\Microsoft\Windows\CurrentVersion\Run';

  /// Writes the Add/Remove Programs entry under HKCU (no admin needed).
  void writeUninstallEntry({required int installSizeKb}) {
    final key = Registry.currentUser.createKey(AppMeta.uninstallKey);
    try {
      key.createValue(
          const RegistryValue.string('DisplayName', AppMeta.productName));
      key.createValue(
          RegistryValue.string('DisplayIcon', InstallPaths.exePath()));
      key.createValue(
          const RegistryValue.string('DisplayVersion', AppMeta.version));
      key.createValue(
          const RegistryValue.string('Publisher', AppMeta.publisher));
      key.createValue(RegistryValue.string(
          'InstallLocation', InstallPaths.installRoot()));
      key.createValue(RegistryValue.string(
          'UninstallString', '"${InstallPaths.uninstallExe()}"'));
      key.createValue(RegistryValue.string('QuietUninstallString',
          '"${InstallPaths.uninstallExe()}" /SILENT'));
      key.createValue(
          const RegistryValue.string('URLInfoAbout', AppMeta.supportUrl));
      key.createValue(const RegistryValue.int32('NoModify', 1));
      key.createValue(const RegistryValue.int32('NoRepair', 1));
      key.createValue(
          RegistryValue.int32('EstimatedSize', installSizeKb));
    } finally {
      key.close();
    }
  }

  /// HKCU autostart so Windows launches the POS at user login.
  void enableAutostart() {
    final key = Registry.currentUser.createKey(_runPath);
    try {
      key.createValue(RegistryValue.string(
        AppMeta.appUserModelId,
        '"${InstallPaths.exePath()}"',
      ));
    } finally {
      key.close();
    }
  }

  void disableAutostart() {
    try {
      final key = Registry.openPath(
        RegistryHive.currentUser,
        path: _runPath,
        desiredAccessRights: AccessRights.allAccess,
      );
      try {
        key.deleteValue(AppMeta.appUserModelId);
      } catch (_) {}
      key.close();
    } catch (_) {}
  }

  /// Registers the AppUserModelID with a friendly display name + icon so
  /// toast notifications + the taskbar use our branding.
  void registerAppUserModelId() {
    final path =
        r'Software\Classes\AppUserModelId\${AUMID}'.replaceAll(
            r'${AUMID}', AppMeta.appUserModelId);
    final key = Registry.currentUser.createKey(path);
    try {
      key.createValue(
          const RegistryValue.string('DisplayName', AppMeta.productName));
      key.createValue(
          RegistryValue.string('IconUri', InstallPaths.exePath()));
      // Vybix indigo for the toast accent strip
      key.createValue(const RegistryValue.string(
          'IconBackgroundColor', 'FF6366F1'));
    } finally {
      key.close();
    }
  }

  /// Best-effort cleanup. Caller should ignore any thrown errors.
  void removeAll() {
    try {
      try {
        Registry.currentUser
            .deleteKey(AppMeta.uninstallKey, recursive: true);
      } catch (_) {}
      disableAutostart();
    } catch (e) {
      stderr.writeln('Registry cleanup: $e');
    }
  }
}
