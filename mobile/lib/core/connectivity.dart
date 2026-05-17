import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// True when the device has some network connection (WiFi/mobile/ethernet).
///
/// Stream emits on every connectivity change. Initial value seeded from a
/// one-shot check so widgets don't flash "offline" during startup.
final onlineProvider = StreamProvider<bool>((ref) async* {
  final connectivity = Connectivity();

  bool fromResults(List<ConnectivityResult> results) {
    if (results.isEmpty) return false;
    return results.any((r) => r != ConnectivityResult.none);
  }

  // Initial check
  try {
    final initial = await connectivity.checkConnectivity();
    yield fromResults(initial);
  } catch (_) {
    yield true; // assume online if check fails
  }

  await for (final results in connectivity.onConnectivityChanged) {
    yield fromResults(results);
  }
});
