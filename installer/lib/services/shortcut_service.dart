import 'dart:io';

import 'package:path/path.dart' as p;

import 'install_paths.dart';

/// Creates Windows `.lnk` shortcuts via the WScript Shell COM object. We
/// shell out to PowerShell because spinning up COM directly through Dart
/// FFI requires far more boilerplate (and Dart's `win32` package's COM
/// helpers don't cover IShellLink completely on every Flutter SDK).
class ShortcutService {
  Future<void> createDesktopShortcut() async {
    await _createLnk(
      lnkPath: InstallPaths.desktopShortcut(),
      target: InstallPaths.exePath(),
      workingDir: InstallPaths.installRoot(),
      description: 'Vybix Smart Invoice — POS, billing & inventory',
      iconPath: InstallPaths.exePath(),
    );
  }

  Future<void> createStartMenuShortcut() async {
    final lnk = InstallPaths.startMenuShortcut();
    final folder = Directory(p.dirname(lnk));
    if (!folder.existsSync()) {
      await folder.create(recursive: true);
    }
    await _createLnk(
      lnkPath: lnk,
      target: InstallPaths.exePath(),
      workingDir: InstallPaths.installRoot(),
      description: 'Vybix Smart Invoice',
      iconPath: InstallPaths.exePath(),
    );
  }

  Future<void> _createLnk({
    required String lnkPath,
    required String target,
    required String workingDir,
    required String description,
    required String iconPath,
  }) async {
    final parent = Directory(p.dirname(lnkPath));
    if (!parent.existsSync()) {
      await parent.create(recursive: true);
    }
    final ps = '''
\$ws = New-Object -ComObject WScript.Shell
\$lnk = \$ws.CreateShortcut('${_psQuote(lnkPath)}')
\$lnk.TargetPath = '${_psQuote(target)}'
\$lnk.WorkingDirectory = '${_psQuote(workingDir)}'
\$lnk.IconLocation = '${_psQuote(iconPath)},0'
\$lnk.Description = '${_psQuote(description)}'
\$lnk.WindowStyle = 1
\$lnk.Save()
''';
    await _runPowerShell(ps);
  }

  /// Sends a "Pin to taskbar" verb to the freshly-installed exe. Windows 11
  /// disables the legacy verb so we use the dynamic-method workaround. If
  /// pinning fails on a given OS build we silently continue — it's a nice-
  /// to-have, not a blocker.
  Future<bool> pinToTaskbar() async {
    final exe = InstallPaths.exePath();
    final ps = r'''
$exe = "''' +
        exe +
        r'''"
try {
  $shell = New-Object -ComObject Shell.Application
  $folder = $shell.Namespace((Split-Path $exe))
  $item = $folder.ParseName((Split-Path $exe -Leaf))
  $verb = $item.Verbs() | Where-Object {
    $_.Name -match 'Pin to tas[kc]bar' -or $_.Name -match 'taskbar'
  } | Select-Object -First 1
  if ($verb) { $verb.DoIt(); Write-Output "PINNED" }
  else { Write-Output "NO_VERB" }
} catch { Write-Output "FAIL" }
''';
    final out = await _runPowerShell(ps);
    return out.contains('PINNED');
  }

  Future<String> _runPowerShell(String script) async {
    final r = await Process.run(
      'powershell',
      [
        '-NoProfile',
        '-NonInteractive',
        '-ExecutionPolicy',
        'Bypass',
        '-Command',
        script,
      ],
      runInShell: false,
    );
    return '${r.stdout}\n${r.stderr}';
  }

  String _psQuote(String s) => s.replaceAll("'", "''");
}
