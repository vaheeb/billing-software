import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

/// ─── Data models ─────────────────────────────────────────────────
class PlatformStats {
  final int total;
  final int trial;
  final int active;
  final int suspended;
  final int cancelled;
  final List<ShopSummary> recentShops;

  const PlatformStats({
    required this.total,
    required this.trial,
    required this.active,
    required this.suspended,
    required this.cancelled,
    required this.recentShops,
  });

  factory PlatformStats.fromJson(Map<String, dynamic> j) {
    final c = (j['counts'] as Map).cast<String, dynamic>();
    final recent = ((j['recentShops'] as List?) ?? [])
        .map((x) => ShopSummary.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
    return PlatformStats(
      total: c['total'] as int,
      trial: c['trial'] as int,
      active: c['active'] as int,
      suspended: c['suspended'] as int,
      cancelled: c['cancelled'] as int,
      recentShops: recent,
    );
  }
}

class ShopSummary {
  final String id;
  final String name;
  final String? logoUrl;
  final String shopType; // 'MOBILE' | 'COMPUTER' | 'BOTH'
  final String ownerName;
  final String ownerPhone;
  final String? city;
  final String subscriptionStatus;
  final DateTime createdAt;
  final int branchesCount;
  final int usersCount;
  final String? onboardedByName;

  const ShopSummary({
    required this.id,
    required this.name,
    required this.ownerName,
    required this.ownerPhone,
    required this.subscriptionStatus,
    required this.createdAt,
    this.shopType = 'BOTH',
    this.logoUrl,
    this.city,
    this.branchesCount = 0,
    this.usersCount = 0,
    this.onboardedByName,
  });

  factory ShopSummary.fromJson(Map<String, dynamic> j) {
    final count = j['_count'] as Map?;
    final ob = j['onboardedBy'] as Map?;
    return ShopSummary(
      id: j['id'] as String,
      name: j['name'] as String,
      logoUrl: j['logoUrl'] as String?,
      shopType: (j['shopType'] as String?) ?? 'BOTH',
      ownerName: j['ownerName'] as String,
      ownerPhone: j['ownerPhone'] as String,
      city: j['city'] as String?,
      subscriptionStatus: j['subscriptionStatus'] as String,
      createdAt: DateTime.parse(j['createdAt'] as String),
      branchesCount: (count?['branches'] as int?) ?? 0,
      usersCount: (count?['users'] as int?) ?? 0,
      onboardedByName: ob?['name'] as String?,
    );
  }
}

/// Helper: human-readable label + icon for a shop type.
({String label, IconData icon}) shopTypeMeta(String type) {
  switch (type) {
    case 'MOBILE':
      return (label: 'Mobile Shop', icon: Icons.smartphone);
    case 'COMPUTER':
      return (label: 'Computer Shop', icon: Icons.laptop_mac);
    case 'BOTH':
    default:
      return (label: 'Mobile & Computer', icon: Icons.devices_other);
  }
}

class OnboardRequest {
  final String shopName;
  final String shopType; // 'MOBILE' | 'COMPUTER' | 'BOTH'
  final String? gstin;
  final String? city;
  final String? pincode;
  final String? addressLine;
  final String branchName;
  final String branchCode;
  final String ownerName;
  final String ownerPhone;
  final String? ownerEmail;
  final String ownerPassword;

  OnboardRequest({
    required this.shopName,
    required this.shopType,
    required this.branchName,
    required this.branchCode,
    required this.ownerName,
    required this.ownerPhone,
    required this.ownerPassword,
    this.gstin,
    this.city,
    this.pincode,
    this.addressLine,
    this.ownerEmail,
  });

  Map<String, dynamic> toJson() => {
        'shopName': shopName,
        'shopType': shopType,
        if (gstin != null && gstin!.isNotEmpty) 'gstin': gstin,
        if (city != null && city!.isNotEmpty) 'city': city,
        if (pincode != null && pincode!.isNotEmpty) 'pincode': pincode,
        if (addressLine != null && addressLine!.isNotEmpty)
          'addressLine': addressLine,
        'branchName': branchName,
        'branchCode': branchCode,
        'ownerName': ownerName,
        'ownerPhone': ownerPhone,
        if (ownerEmail != null && ownerEmail!.isNotEmpty)
          'ownerEmail': ownerEmail,
        'ownerPassword': ownerPassword,
      };
}

class OnboardResult {
  final ShopSummary shop;
  final String ownerPhone;
  OnboardResult({required this.shop, required this.ownerPhone});
}

/// ─── API ─────────────────────────────────────────────────────────
class PlatformAdmin {
  final String id;
  final String name;
  final String email;
  final String phone;
  final String role; // SUPER_ADMIN | PLATFORM_ADMIN
  final bool active;
  final DateTime createdAt;
  final String? createdByName;

  const PlatformAdmin({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    required this.active,
    required this.createdAt,
    this.createdByName,
  });

  factory PlatformAdmin.fromJson(Map<String, dynamic> j) {
    final cb = j['createdBy'] as Map?;
    return PlatformAdmin(
      id: j['id'] as String,
      name: j['name'] as String,
      email: j['email'] as String,
      phone: j['phone'] as String,
      role: j['role'] as String,
      active: (j['active'] as bool?) ?? true,
      createdAt: DateTime.parse(j['createdAt'] as String),
      createdByName: cb?['name'] as String?,
    );
  }

  bool get isSuper => role == 'SUPER_ADMIN';
}

class PlatformSettings {
  final String platformName;
  final String? supportEmail;
  final String? supportPhone;
  final String? supportWebsite;
  final int trialDays;
  final String? termsUrl;
  final String? privacyUrl;
  const PlatformSettings({
    required this.platformName,
    required this.trialDays,
    this.supportEmail,
    this.supportPhone,
    this.supportWebsite,
    this.termsUrl,
    this.privacyUrl,
  });
  factory PlatformSettings.fromJson(Map<String, dynamic> j) =>
      PlatformSettings(
        platformName: j['platformName'] as String? ?? 'SmartInvoice',
        supportEmail: j['supportEmail'] as String?,
        supportPhone: j['supportPhone'] as String?,
        supportWebsite: j['supportWebsite'] as String?,
        trialDays: (j['trialDays'] as int?) ?? 14,
        termsUrl: j['termsUrl'] as String?,
        privacyUrl: j['privacyUrl'] as String?,
      );
}

class UpdatePlatformSettingsRequest {
  final String? platformName;
  final String? supportEmail;
  final String? supportPhone;
  final String? supportWebsite;
  final int? trialDays;
  final String? termsUrl;
  final String? privacyUrl;
  UpdatePlatformSettingsRequest({
    this.platformName,
    this.supportEmail,
    this.supportPhone,
    this.supportWebsite,
    this.trialDays,
    this.termsUrl,
    this.privacyUrl,
  });
  Map<String, dynamic> toJson() => {
        if (platformName != null) 'platformName': platformName,
        'supportEmail': supportEmail,
        'supportPhone': supportPhone,
        'supportWebsite': supportWebsite,
        if (trialDays != null) 'trialDays': trialDays,
        'termsUrl': termsUrl,
        'privacyUrl': privacyUrl,
      };
}

class CreatePlatformAdminRequest {
  final String name;
  final String email;
  final String phone;
  final String password;
  CreatePlatformAdminRequest({
    required this.name,
    required this.email,
    required this.phone,
    required this.password,
  });
  Map<String, dynamic> toJson() => {
        'name': name,
        'email': email,
        'phone': phone,
        'password': password,
      };
}

class PlatformApi {
  final Dio _dio;
  PlatformApi(this._dio);

  Future<PlatformStats> stats() async {
    final res = await _dio.get('/platform/stats');
    return PlatformStats.fromJson((res.data as Map).cast<String, dynamic>());
  }

  Future<List<PlatformAdmin>> listAdmins() async {
    final res = await _dio.get('/platform/admins');
    return (res.data['admins'] as List)
        .map((x) =>
            PlatformAdmin.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<PlatformAdmin> createAdmin(
      CreatePlatformAdminRequest req) async {
    final res = await _dio.post('/platform/admins', data: req.toJson());
    return PlatformAdmin.fromJson(
        (res.data['admin'] as Map).cast<String, dynamic>());
  }

  Future<PlatformAdmin> updateAdmin(
    String id, {
    bool? active,
    String? password,
    String? name,
  }) async {
    final res = await _dio.patch('/platform/admins/$id', data: {
      'active': ?active,
      if (password != null && password.isNotEmpty) 'password': password,
      if (name != null && name.isNotEmpty) 'name': name,
    });
    return PlatformAdmin.fromJson(
        (res.data['admin'] as Map).cast<String, dynamic>());
  }

  Future<PlatformSettings> settings() async {
    final res = await _dio.get('/platform/settings');
    return PlatformSettings.fromJson(
        (res.data['settings'] as Map).cast<String, dynamic>());
  }

  Future<PlatformSettings> updateSettings(
      UpdatePlatformSettingsRequest req) async {
    final res = await _dio.put('/platform/settings', data: req.toJson());
    return PlatformSettings.fromJson(
        (res.data['settings'] as Map).cast<String, dynamic>());
  }

  /// Update own profile (super admin / platform admin).
  Future<void> updateProfile({
    String? name,
    String? email,
    String? phone,
  }) async {
    await _dio.patch('/platform/me', data: {
      if (name != null && name.isNotEmpty) 'name': name,
      if (email != null && email.isNotEmpty) 'email': email,
      if (phone != null && phone.isNotEmpty) 'phone': phone,
    });
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _dio.post('/platform/me/password', data: {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    });
  }

  Future<List<ShopSummary>> listShops({String? q, String? status}) async {
    final res = await _dio.get('/platform/shops', queryParameters: {
      if (q != null && q.isNotEmpty) 'q': q,
      if (status != null && status != 'ALL') 'status': status,
    });
    final shops = (res.data['shops'] as List)
        .map((x) => ShopSummary.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
    return shops;
  }

  Future<OnboardResult> onboardShop(OnboardRequest req) async {
    final res = await _dio.post('/platform/shops', data: req.toJson());
    final shop = ShopSummary.fromJson(
        ((res.data['shop'] as Map).cast<String, dynamic>()));
    return OnboardResult(shop: shop, ownerPhone: req.ownerPhone);
  }

  /// Uploads a logo for the given shop. Accepts bytes + filename.
  Future<ShopSummary> uploadLogo({
    required String shopId,
    required List<int> bytes,
    required String filename,
  }) async {
    final form = FormData.fromMap({
      'logo': MultipartFile.fromBytes(bytes, filename: filename),
    });
    final res = await _dio.post(
      '/platform/shops/$shopId/logo',
      data: form,
      options: Options(contentType: 'multipart/form-data'),
    );
    return ShopSummary.fromJson(
      (res.data['shop'] as Map).cast<String, dynamic>(),
    );
  }

  Future<void> updateStatus(String shopId, String status) async {
    await _dio.patch('/platform/shops/$shopId/status',
        data: {'status': status});
  }
}

final platformApiProvider = Provider<PlatformApi>((ref) {
  return PlatformApi(ref.read(dioProvider));
});

final platformStatsProvider = FutureProvider<PlatformStats>((ref) async {
  return ref.read(platformApiProvider).stats();
});

final shopsListProvider =
    FutureProvider.family<List<ShopSummary>, ShopsListQuery>((ref, q) async {
  return ref.read(platformApiProvider).listShops(q: q.search, status: q.status);
});

class ShopsListQuery {
  final String? search;
  final String status; // 'ALL' | 'FREE_TRIAL' | 'ACTIVE' | 'SUSPENDED' | 'CANCELLED'
  const ShopsListQuery({this.search, this.status = 'ALL'});

  @override
  bool operator ==(Object other) =>
      other is ShopsListQuery &&
      other.search == search &&
      other.status == status;
  @override
  int get hashCode => Object.hash(search, status);
}

final platformAdminsProvider =
    FutureProvider<List<PlatformAdmin>>((ref) async {
  return ref.read(platformApiProvider).listAdmins();
});

final platformSettingsProvider =
    FutureProvider<PlatformSettings>((ref) async {
  return ref.read(platformApiProvider).settings();
});
