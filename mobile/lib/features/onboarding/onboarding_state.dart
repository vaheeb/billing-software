import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether the first-install tutorial has been seen.
/// Null = unknown (still loading); true/false after boot.
final onboardingSeenProvider =
    NotifierProvider<OnboardingNotifier, bool?>(OnboardingNotifier.new);

class OnboardingNotifier extends Notifier<bool?> {
  static const _key = 'onboarding.seen';

  @override
  bool? build() {
    Future.microtask(_load);
    return null;
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    state = p.getBool(_key) ?? false;
  }

  Future<void> markSeen() async {
    state = true;
    final p = await SharedPreferences.getInstance();
    await p.setBool(_key, true);
  }

  Future<void> reset() async {
    state = false;
    final p = await SharedPreferences.getInstance();
    await p.remove(_key);
  }
}
