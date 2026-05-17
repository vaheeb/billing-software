import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../shop_settings/shop_settings_api.dart';

/// State the trial enforcer can be in.
///
///   • `notTrial`        — shop is on a paid plan; nothing to enforce.
///   • `trialOk`         — > 4 days remain, silent banner only.
///   • `trialWarning`    — ≤ 4 days remain, banner + popup once / launch.
///   • `trialExpired`    — past `subscriptionUntil`, full-screen block.
///   • `unknown`         — first launch, never synced; assume `trialOk`
///                         until the next online refresh.
enum TrialPhase { notTrial, trialOk, trialWarning, trialExpired, unknown }

class TrialSnapshot {
  /// 'FREE_TRIAL' | 'ACTIVE' | 'SUSPENDED' | 'CANCELLED' | null when never seen.
  final String? subscriptionStatus;
  final DateTime? subscriptionUntil;
  /// The most recent server timestamp we've seen — used as the clock
  /// floor when the local clock has been moved backwards.
  final DateTime? lastSeenServerNow;
  /// When this snapshot was last persisted to SharedPreferences.
  final DateTime? cachedAt;

  const TrialSnapshot({
    this.subscriptionStatus,
    this.subscriptionUntil,
    this.lastSeenServerNow,
    this.cachedAt,
  });

  /// Effective "now" — max of (device clock, last-seen server clock,
  /// last cache write). Defends against the user moving their clock
  /// back to extend the trial offline.
  DateTime effectiveNow() {
    final now = DateTime.now();
    DateTime t = now;
    if (lastSeenServerNow != null && lastSeenServerNow!.isAfter(t)) {
      t = lastSeenServerNow!;
    }
    if (cachedAt != null && cachedAt!.isAfter(t)) {
      t = cachedAt!;
    }
    return t;
  }

  /// Days remaining (rounded up — partial day counts). Negative when
  /// expired. Null when we don't have a `subscriptionUntil` yet.
  int? daysRemaining() {
    if (subscriptionUntil == null) return null;
    final ms = subscriptionUntil!.difference(effectiveNow()).inMilliseconds;
    if (ms <= 0) return -((-ms) / (24 * 3600 * 1000)).floor();
    return (ms / (24 * 3600 * 1000)).ceil();
  }

  TrialPhase phase() {
    if (subscriptionStatus == null) return TrialPhase.unknown;
    if (subscriptionStatus != 'FREE_TRIAL') return TrialPhase.notTrial;
    final d = daysRemaining();
    if (d == null) return TrialPhase.unknown;
    if (d < 0) return TrialPhase.trialExpired;
    if (d <= 4) return TrialPhase.trialWarning;
    return TrialPhase.trialOk;
  }
}

/// SharedPreferences-backed cache + Riverpod controller for the trial.
class TrialController extends Notifier<TrialSnapshot> {
  static const _kStatus = 'trial.subscriptionStatus';
  static const _kUntil = 'trial.subscriptionUntil';
  static const _kLastServerNow = 'trial.lastSeenServerNow';
  static const _kCachedAt = 'trial.cachedAt';

  @override
  TrialSnapshot build() {
    // Lazy-hydrate from disk on first build.
    Future.microtask(_load);
    return const TrialSnapshot();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final s = TrialSnapshot(
      subscriptionStatus: p.getString(_kStatus),
      subscriptionUntil: _readDate(p, _kUntil),
      lastSeenServerNow: _readDate(p, _kLastServerNow),
      cachedAt: _readDate(p, _kCachedAt),
    );
    state = s;
  }

  DateTime? _readDate(SharedPreferences p, String k) {
    final s = p.getString(k);
    return s == null ? null : DateTime.tryParse(s);
  }

  /// Called every time `myShopProvider` lands a fresh response. Caches
  /// the new state to disk and bumps the in-memory snapshot.
  Future<void> updateFromBundle(MyShopBundle bundle) async {
    final p = await SharedPreferences.getInstance();
    final shop = bundle.shop;
    final serverNow = bundle.serverNow;
    // Don't let lastSeenServerNow move backwards — protects against
    // a buggy server response or a clock anomaly.
    final priorServerNow = state.lastSeenServerNow;
    final newServerNow = serverNow != null &&
            (priorServerNow == null || serverNow.isAfter(priorServerNow))
        ? serverNow
        : priorServerNow;

    await p.setString(_kStatus, shop.subscriptionStatus);
    if (shop.subscriptionUntil != null) {
      await p.setString(
          _kUntil, shop.subscriptionUntil!.toIso8601String());
    } else {
      await p.remove(_kUntil);
    }
    if (newServerNow != null) {
      await p.setString(_kLastServerNow, newServerNow.toIso8601String());
    }
    final now = DateTime.now();
    await p.setString(_kCachedAt, now.toIso8601String());

    state = TrialSnapshot(
      subscriptionStatus: shop.subscriptionStatus,
      subscriptionUntil: shop.subscriptionUntil,
      lastSeenServerNow: newServerNow,
      cachedAt: now,
    );
  }
}

final trialControllerProvider =
    NotifierProvider<TrialController, TrialSnapshot>(
  TrialController.new,
);
