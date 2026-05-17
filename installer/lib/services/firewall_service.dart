import 'dart:io';

import 'install_paths.dart';

/// Adds an inbound + outbound `netsh advfirewall` rule for the installed
/// exe so it can reach the Vybix backend without Windows Defender Firewall
/// blocking the first request.
///
/// netsh requires admin for true rule creation. When run as a normal user
/// it fails silently — the app still works, Windows just shows the
/// standard prompt on the first network call.
class FirewallService {
  static const _ruleName = 'Vybix Smart Invoice';

  Future<void> addAllowRule() async {
    final exe = InstallPaths.exePath();
    await _netsh([
      'advfirewall',
      'firewall',
      'add',
      'rule',
      'name=$_ruleName',
      'dir=in',
      'action=allow',
      'program=$exe',
      'enable=yes',
      'profile=any',
    ]);
    await _netsh([
      'advfirewall',
      'firewall',
      'add',
      'rule',
      'name=$_ruleName',
      'dir=out',
      'action=allow',
      'program=$exe',
      'enable=yes',
      'profile=any',
    ]);
  }

  Future<void> removeAllowRule() async {
    await _netsh([
      'advfirewall',
      'firewall',
      'delete',
      'rule',
      'name=$_ruleName',
    ]);
  }

  Future<void> _netsh(List<String> args) async {
    try {
      await Process.run('netsh', args, runInShell: false);
    } catch (_) {
      // Without admin rights netsh refuses — non-fatal.
    }
  }
}
