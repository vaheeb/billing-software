import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Identity of the branch the user is currently "inside" — set by tapping a
/// branch card on the Branches screen. The shop owner / a branch manager
/// can switch into any branch of their shop; staff are pinned to their
/// primary branch and this provider stays null for them.
///
/// Persisted to SharedPreferences so a Windows POS that reopens after a
/// reboot remembers which branch the cashier was working in.
class ActiveBranch {
  final String id;
  final String name;
  final String code;
  const ActiveBranch({
    required this.id,
    required this.name,
    required this.code,
  });
}

class ActiveBranchController extends Notifier<ActiveBranch?> {
  static const _kId = 'activeBranch.id';
  static const _kName = 'activeBranch.name';
  static const _kCode = 'activeBranch.code';

  @override
  ActiveBranch? build() {
    // Lazily hydrate from disk; the initial value is null and the on-disk
    // value (if any) will land on the next frame.
    Future.microtask(_load);
    return null;
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final id = p.getString(_kId);
    if (id == null || id.isEmpty) return;
    state = ActiveBranch(
      id: id,
      name: p.getString(_kName) ?? '',
      code: p.getString(_kCode) ?? '',
    );
  }

  Future<void> enter(ActiveBranch b) async {
    state = b;
    final p = await SharedPreferences.getInstance();
    await p.setString(_kId, b.id);
    await p.setString(_kName, b.name);
    await p.setString(_kCode, b.code);
  }

  Future<void> exit() async {
    state = null;
    final p = await SharedPreferences.getInstance();
    await p.remove(_kId);
    await p.remove(_kName);
    await p.remove(_kCode);
  }
}

final activeBranchProvider =
    NotifierProvider<ActiveBranchController, ActiveBranch?>(
  ActiveBranchController.new,
);

/// Simple in-memory holder that the Dio interceptor reads on every request.
/// We don't keep a Ref inside Dio, so we keep a tiny side-channel updated
/// by a Riverpod listener.
class ActiveBranchHeaderHolder {
  String? branchId;
}

final activeBranchHeaderHolderProvider =
    Provider<ActiveBranchHeaderHolder>((_) => ActiveBranchHeaderHolder());
