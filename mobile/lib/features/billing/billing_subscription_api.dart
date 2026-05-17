import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

/// Mirrors `ShopPlan` enum on the server.
enum ShopPlan { growth, business, enterprise }

ShopPlan planFromWire(String s) => switch (s) {
      'GROWTH' => ShopPlan.growth,
      'BUSINESS' => ShopPlan.business,
      'ENTERPRISE' => ShopPlan.enterprise,
      _ => ShopPlan.growth,
    };

extension ShopPlanWire on ShopPlan {
  String get wire => switch (this) {
        ShopPlan.growth => 'GROWTH',
        ShopPlan.business => 'BUSINESS',
        ShopPlan.enterprise => 'ENTERPRISE',
      };
  String get label => switch (this) {
        ShopPlan.growth => 'Growth',
        ShopPlan.business => 'Business',
        ShopPlan.enterprise => 'Enterprise',
      };
}

enum WhatsAppAddon { none, basic, pro, advanced }

WhatsAppAddon addonFromWire(String s) => switch (s) {
      'BASIC' => WhatsAppAddon.basic,
      'PRO' => WhatsAppAddon.pro,
      'ADVANCED' => WhatsAppAddon.advanced,
      _ => WhatsAppAddon.none,
    };

extension WhatsAppAddonWire on WhatsAppAddon {
  String get wire => switch (this) {
        WhatsAppAddon.none => 'NONE',
        WhatsAppAddon.basic => 'BASIC',
        WhatsAppAddon.pro => 'PRO',
        WhatsAppAddon.advanced => 'ADVANCED',
      };
  String get label => switch (this) {
        WhatsAppAddon.none => 'No add-on',
        WhatsAppAddon.basic => 'WhatsApp Basic',
        WhatsAppAddon.pro => 'WhatsApp Pro',
        WhatsAppAddon.advanced => 'WhatsApp Advanced',
      };
}

enum BillingCycle { monthly, annual }

BillingCycle cycleFromWire(String s) =>
    s == 'ANNUAL' ? BillingCycle.annual : BillingCycle.monthly;

extension BillingCycleWire on BillingCycle {
  String get wire => switch (this) {
        BillingCycle.monthly => 'MONTHLY',
        BillingCycle.annual => 'ANNUAL',
      };
}

/// Bundle returned by `GET /billing/plans` — the full price table
/// + the resolved (post-offer) prices for THIS shop.
class PlansBundle {
  final Map<ShopPlan, Map<BillingCycle, double>> listPlanPrices;
  final Map<WhatsAppAddon, Map<BillingCycle, double>> listAddonPrices;
  final Map<ShopPlan, Map<BillingCycle, double>> resolvedPlanPrices;
  final ShopOffer? offer;
  final ShopBillingState? currentShop;
  const PlansBundle({
    required this.listPlanPrices,
    required this.listAddonPrices,
    required this.resolvedPlanPrices,
    this.offer,
    this.currentShop,
  });
  factory PlansBundle.fromJson(Map<String, dynamic> j) {
    Map<ShopPlan, Map<BillingCycle, double>> readPlan(Map<String, dynamic> m) {
      final out = <ShopPlan, Map<BillingCycle, double>>{};
      for (final p in ShopPlan.values) {
        final inner = (m[p.wire] as Map?)?.cast<String, dynamic>() ?? {};
        out[p] = {
          for (final c in BillingCycle.values)
            c: double.tryParse('${inner[c.wire] ?? 0}') ?? 0,
        };
      }
      return out;
    }

    Map<WhatsAppAddon, Map<BillingCycle, double>> readAddon(
        Map<String, dynamic> m) {
      final out = <WhatsAppAddon, Map<BillingCycle, double>>{};
      for (final a in WhatsAppAddon.values) {
        final inner = (m[a.wire] as Map?)?.cast<String, dynamic>() ?? {};
        out[a] = {
          for (final c in BillingCycle.values)
            c: double.tryParse('${inner[c.wire] ?? 0}') ?? 0,
        };
      }
      return out;
    }

    final offer = j['offer'] is Map
        ? ShopOffer.fromJson((j['offer'] as Map).cast<String, dynamic>())
        : null;
    final shop = j['currentShop'] is Map
        ? ShopBillingState.fromJson(
            (j['currentShop'] as Map).cast<String, dynamic>())
        : null;
    return PlansBundle(
      listPlanPrices:
          readPlan((j['listPrices'] as Map).cast<String, dynamic>()),
      listAddonPrices:
          readAddon((j['addonPrices'] as Map).cast<String, dynamic>()),
      resolvedPlanPrices: readPlan(
          (j['resolvedPlanPrices'] as Map).cast<String, dynamic>()),
      offer: offer,
      currentShop: shop,
    );
  }
}

class ShopOffer {
  final String kind; // PERCENT_OFF / FLAT_OFF / FIXED_PRICE
  final double value;
  final bool appliesToPlan;
  final bool appliesToWhatsApp;
  final DateTime? expiresAt;
  final String? note;
  const ShopOffer({
    required this.kind,
    required this.value,
    required this.appliesToPlan,
    required this.appliesToWhatsApp,
    this.expiresAt,
    this.note,
  });
  factory ShopOffer.fromJson(Map<String, dynamic> j) => ShopOffer(
        kind: j['kind'] as String,
        value: double.tryParse('${j['value']}') ?? 0,
        appliesToPlan: (j['appliesToPlan'] as bool?) ?? false,
        appliesToWhatsApp: (j['appliesToWhatsApp'] as bool?) ?? false,
        expiresAt: j['expiresAt'] != null
            ? DateTime.parse(j['expiresAt'] as String)
            : null,
        note: j['note'] as String?,
      );
  String get label => switch (kind) {
        'PERCENT_OFF' => '${value.toStringAsFixed(0)}% off',
        'FLAT_OFF' => '₹${value.toStringAsFixed(0)} off',
        'FIXED_PRICE' => 'Fixed ₹${value.toStringAsFixed(0)}',
        _ => 'Special price',
      };
}

class ShopBillingState {
  final ShopPlan plan;
  final WhatsAppAddon addon;
  final BillingCycle cycle;
  final DateTime? planRenewsAt;
  final double planCredits;
  final String subscriptionStatus;
  const ShopBillingState({
    required this.plan,
    required this.addon,
    required this.cycle,
    required this.planCredits,
    required this.subscriptionStatus,
    this.planRenewsAt,
  });
  factory ShopBillingState.fromJson(Map<String, dynamic> j) =>
      ShopBillingState(
        plan: planFromWire(j['plan'] as String? ?? 'GROWTH'),
        addon: addonFromWire(j['whatsappAddon'] as String? ?? 'NONE'),
        cycle: cycleFromWire(j['billingCycle'] as String? ?? 'MONTHLY'),
        planRenewsAt: j['planRenewsAt'] != null
            ? DateTime.parse(j['planRenewsAt'] as String)
            : null,
        planCredits: double.tryParse('${j['planCredits'] ?? 0}') ?? 0,
        subscriptionStatus:
            j['subscriptionStatus'] as String? ?? 'FREE_TRIAL',
      );
}

class UpgradeQuote {
  final ShopPlan toPlan;
  final BillingCycle toCycle;
  final WhatsAppAddon toAddon;
  final double newCyclePrice;
  final double unusedCredit;
  final double rolledOverCredit;
  final double amountDue;
  final double surplusCredit;
  const UpgradeQuote({
    required this.toPlan,
    required this.toCycle,
    required this.toAddon,
    required this.newCyclePrice,
    required this.unusedCredit,
    required this.rolledOverCredit,
    required this.amountDue,
    required this.surplusCredit,
  });
  factory UpgradeQuote.fromJson(Map<String, dynamic> j) => UpgradeQuote(
        toPlan: planFromWire(j['toPlan'] as String),
        toCycle: cycleFromWire(j['toCycle'] as String),
        toAddon: addonFromWire(j['toAddon'] as String? ?? 'NONE'),
        newCyclePrice:
            double.tryParse('${j['newCyclePrice'] ?? 0}') ?? 0,
        unusedCredit:
            double.tryParse('${j['unusedCredit'] ?? 0}') ?? 0,
        rolledOverCredit:
            double.tryParse('${j['rolledOverCredit'] ?? 0}') ?? 0,
        amountDue: double.tryParse('${j['amountDue'] ?? 0}') ?? 0,
        surplusCredit:
            double.tryParse('${j['surplusCredit'] ?? 0}') ?? 0,
      );
}

class CheckoutResult {
  final bool ok;
  final bool freeUpgrade;
  final String? paymentId;
  final String? paymentUrl;
  final double amount;
  const CheckoutResult({
    required this.ok,
    required this.freeUpgrade,
    required this.amount,
    this.paymentId,
    this.paymentUrl,
  });
  factory CheckoutResult.fromJson(Map<String, dynamic> j) => CheckoutResult(
        ok: (j['ok'] as bool?) ?? false,
        freeUpgrade: (j['freeUpgrade'] as bool?) ?? false,
        paymentId: j['paymentId'] as String?,
        paymentUrl: j['paymentUrl'] as String?,
        amount: double.tryParse('${j['amount'] ?? 0}') ?? 0,
      );
}

class BillingApi {
  final Dio _dio;
  BillingApi(this._dio);

  Future<PlansBundle> plans() async {
    final res = await _dio.get('/billing/plans');
    return PlansBundle.fromJson((res.data as Map).cast<String, dynamic>());
  }

  Future<UpgradeQuote> quote({
    required ShopPlan plan,
    required BillingCycle cycle,
    WhatsAppAddon addon = WhatsAppAddon.none,
  }) async {
    final res = await _dio.post('/billing/quote', data: {
      'plan': plan.wire,
      'cycle': cycle.wire,
      'addon': addon.wire,
    });
    return UpgradeQuote.fromJson(
        (res.data['quote'] as Map).cast<String, dynamic>());
  }

  Future<CheckoutResult> checkout({
    required ShopPlan plan,
    required BillingCycle cycle,
    WhatsAppAddon addon = WhatsAppAddon.none,
  }) async {
    final res = await _dio.post('/billing/checkout', data: {
      'plan': plan.wire,
      'cycle': cycle.wire,
      'addon': addon.wire,
    });
    return CheckoutResult.fromJson(
        (res.data as Map).cast<String, dynamic>());
  }

  Future<void> refund({
    required String paymentId,
    required String reason,
  }) async {
    await _dio.post('/billing/refund', data: {
      'paymentId': paymentId,
      'reason': reason,
    });
  }

  Future<List<Map<String, dynamic>>> history() async {
    final res = await _dio.get('/billing/history');
    return ((res.data['payments'] as List?) ?? [])
        .map((x) => (x as Map).cast<String, dynamic>())
        .toList();
  }

  // ── Super Admin ──
  Future<Map<String, dynamic>> razorpayConfig() async {
    final res = await _dio.get('/platform/billing/razorpay');
    return (res.data['config'] as Map).cast<String, dynamic>();
  }

  Future<void> updateRazorpayConfig(Map<String, dynamic> patch) async {
    await _dio.patch('/platform/billing/razorpay', data: patch);
  }

  Future<Map<String, dynamic>> shopBilling(String shopId) async {
    final res = await _dio.get('/platform/billing/shops/$shopId');
    return (res.data as Map).cast<String, dynamic>();
  }

  Future<void> updateShopBilling(
    String shopId,
    Map<String, dynamic> patch,
  ) async {
    await _dio.patch('/platform/billing/shops/$shopId', data: patch);
  }
}

final billingApiProvider =
    Provider<BillingApi>((ref) => BillingApi(ref.read(dioProvider)));

final plansBundleProvider =
    FutureProvider<PlansBundle>((ref) async {
  return ref.read(billingApiProvider).plans();
});
