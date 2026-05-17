import 'dart:io';
import 'package:path/path.dart' as p;

/// Branded constants used everywhere — change in one place to rebrand.
class AppMeta {
  static const productName = 'Vybix Smart Invoice';
  static const publisher = 'Vybix DevStudio Pvt Ltd';
  static const appUserModelId = 'in.vybix.SmartInvoice';
  static const exeName = 'vybix_pos.exe';
  static const installFolder = 'Vybix Smart Invoice';
  static const startMenuFolder = 'Vybix';
  static const version = '1.0.0';
  static const supportUrl = 'https://vybix.in/support';
  // Registry path used for both the Add/Remove Programs entry AND the
  // installer's internal "where am I installed" record.
  static const uninstallKey =
      r'Software\Microsoft\Windows\CurrentVersion\Uninstall\VybixSmartInvoice';
}

class InstallPaths {
  /// `%LOCALAPPDATA%\Programs\Vybix Smart Invoice` — non-admin install
  /// location, mirrors what Discord / VS Code / Slack do on Windows.
  static String installRoot() {
    final localApp =
        Platform.environment['LOCALAPPDATA'] ?? Platform.environment['APPDATA']!;
    return p.join(localApp, 'Programs', AppMeta.installFolder);
  }

  static String exePath() => p.join(installRoot(), AppMeta.exeName);

  static String desktopShortcut() {
    final pub =
        Platform.environment['PUBLIC'] ?? r'C:\Users\Public';
    final user = Platform.environment['USERPROFILE'] ?? pub;
    return p.join(user, 'Desktop', '${AppMeta.productName}.lnk');
  }

  static String startMenuShortcut() {
    final appData = Platform.environment['APPDATA']!;
    return p.join(
      appData,
      r'Microsoft\Windows\Start Menu\Programs',
      AppMeta.startMenuFolder,
      '${AppMeta.productName}.lnk',
    );
  }

  static String uninstallExe() => p.join(installRoot(), 'Uninstall.exe');
}
