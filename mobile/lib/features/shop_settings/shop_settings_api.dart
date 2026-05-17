import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

class MyShop {
  final String id;
  final String name;
  final String? logoUrl;
  final String shopType;
  final String? gstin;
  final String ownerName;
  final String ownerPhone;
  final String? ownerEmail;
  final String? addressLine;
  final String? city;
  final String state;
  final String? pincode;
  final String subscriptionStatus;
  final DateTime? subscriptionUntil;
  final int branchCount;
  final int userCount;
  final int invoiceCount;
  // Print preferences
  final String printSize;       // PrintSize wire enum value
  final String printTemplate;   // PrintTemplate wire enum value
  final String? receiptFooter;
  // Master GST switch — when false the server zeroes all line tax rates
  // and the bill screen hides CGST/SGST rows.
  final bool gstEnabled;
  // Saved Windows printer names. When set, the desktop client routes
  // prints straight to that printer; otherwise it shows the OS chooser.
  // [thermalPrinterName] takes priority for THERMAL_58 / 80 paper sizes.
  final String? defaultPrinterName;
  final String? thermalPrinterName;
  // Owner-set thresholds for "UNUSUAL_DISCOUNT" alerts. Either limit
  // exceeded triggers an entry in the activity log.
  final double unusualDiscountPct;
  final double unusualDiscountAmount;
  // Subscription plan + add-on (drives feature gates client-side).
  final String plan;
  final String whatsappAddon;
  final String billingCycle;

  const MyShop({
    required this.id,
    required this.name,
    required this.shopType,
    required this.ownerName,
    required this.ownerPhone,
    required this.state,
    required this.subscriptionStatus,
    required this.branchCount,
    required this.userCount,
    required this.invoiceCount,
    this.logoUrl,
    this.gstin,
    this.ownerEmail,
    this.addressLine,
    this.city,
    this.pincode,
    this.subscriptionUntil,
    this.printSize = 'THERMAL_80',
    this.printTemplate = 'MODERN_COMPACT',
    this.receiptFooter,
    this.gstEnabled = true,
    this.defaultPrinterName,
    this.thermalPrinterName,
    this.unusualDiscountPct = 15,
    this.unusualDiscountAmount = 500,
    this.plan = 'GROWTH',
    this.whatsappAddon = 'NONE',
    this.billingCycle = 'MONTHLY',
  });

  factory MyShop.fromJson(Map<String, dynamic> j) {
    final c = (j['_count'] as Map?)?.cast<String, dynamic>();
    return MyShop(
      id: j['id'] as String,
      name: j['name'] as String,
      logoUrl: j['logoUrl'] as String?,
      shopType: j['shopType'] as String? ?? 'BOTH',
      gstin: j['gstin'] as String?,
      ownerName: j['ownerName'] as String,
      ownerPhone: j['ownerPhone'] as String,
      ownerEmail: j['ownerEmail'] as String?,
      addressLine: j['addressLine'] as String?,
      city: j['city'] as String?,
      state: j['state'] as String? ?? 'Kerala',
      pincode: j['pincode'] as String?,
      subscriptionStatus: j['subscriptionStatus'] as String,
      subscriptionUntil: j['subscriptionUntil'] != null
          ? DateTime.parse(j['subscriptionUntil'] as String)
          : null,
      branchCount: (c?['branches'] as int?) ?? 0,
      userCount: (c?['users'] as int?) ?? 0,
      invoiceCount: (c?['invoices'] as int?) ?? 0,
      printSize: j['printSize'] as String? ?? 'THERMAL_80',
      printTemplate: j['printTemplate'] as String? ?? 'MODERN_COMPACT',
      receiptFooter: j['receiptFooter'] as String?,
      gstEnabled: (j['gstEnabled'] as bool?) ?? true,
      defaultPrinterName: j['defaultPrinterName'] as String?,
      thermalPrinterName: j['thermalPrinterName'] as String?,
      unusualDiscountPct:
          double.tryParse('${j['unusualDiscountPct'] ?? 15}') ?? 15,
      unusualDiscountAmount:
          double.tryParse('${j['unusualDiscountAmount'] ?? 500}') ?? 500,
      plan: j['plan'] as String? ?? 'GROWTH',
      whatsappAddon: j['whatsappAddon'] as String? ?? 'NONE',
      billingCycle: j['billingCycle'] as String? ?? 'MONTHLY',
    );
  }

  /// Re-serialise the full shop record so we can pass it to print templates
  /// without round-tripping through the API.
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'logoUrl': logoUrl,
        'shopType': shopType,
        'gstin': gstin,
        'ownerName': ownerName,
        'ownerPhone': ownerPhone,
        'ownerEmail': ownerEmail,
        'addressLine': addressLine,
        'city': city,
        'state': state,
        'pincode': pincode,
        'printSize': printSize,
        'printTemplate': printTemplate,
        'receiptFooter': receiptFooter,
        'gstEnabled': gstEnabled,
        'defaultPrinterName': defaultPrinterName,
        'thermalPrinterName': thermalPrinterName,
        'plan': plan,
        'whatsappAddon': whatsappAddon,
        'billingCycle': billingCycle,
      };
}

class PlatformInfo {
  final String platformName;
  final String? supportEmail;
  final String? supportPhone;
  final String? supportWebsite;
  final String? termsUrl;
  final String? privacyUrl;
  const PlatformInfo({
    required this.platformName,
    this.supportEmail,
    this.supportPhone,
    this.supportWebsite,
    this.termsUrl,
    this.privacyUrl,
  });
  factory PlatformInfo.fromJson(Map<String, dynamic> j) => PlatformInfo(
        platformName: j['platformName'] as String? ?? 'SmartInvoice',
        supportEmail: j['supportEmail'] as String?,
        supportPhone: j['supportPhone'] as String?,
        supportWebsite: j['supportWebsite'] as String?,
        termsUrl: j['termsUrl'] as String?,
        privacyUrl: j['privacyUrl'] as String?,
      );
}

class MyShopBundle {
  final MyShop shop;
  final PlatformInfo platform;
  /// Authoritative server clock at the moment this bundle was built.
  /// The trial controller compares this against the device clock to
  /// detect clock-tampering when running offline.
  final DateTime? serverNow;
  const MyShopBundle({
    required this.shop,
    required this.platform,
    this.serverNow,
  });
}

class ShopSettingsApi {
  final Dio _dio;
  ShopSettingsApi(this._dio);

  Future<MyShopBundle> myShop() async {
    final res = await _dio.get('/my-shop');
    final serverNowStr = res.data['serverNow'] as String?;
    return MyShopBundle(
      shop: MyShop.fromJson((res.data['shop'] as Map).cast<String, dynamic>()),
      platform: PlatformInfo.fromJson(
          (res.data['platform'] as Map).cast<String, dynamic>()),
      serverNow:
          serverNowStr != null ? DateTime.parse(serverNowStr) : null,
    );
  }

  Future<void> updateShop(Map<String, dynamic> patch) async {
    await _dio.patch('/my-shop', data: patch);
  }

  Future<void> uploadLogo(Uint8List bytes, String filename) async {
    final form = FormData.fromMap({
      'logo': MultipartFile.fromBytes(bytes, filename: filename),
    });
    await _dio.post('/my-shop/logo',
        data: form,
        options: Options(contentType: 'multipart/form-data'));
  }

  Future<void> updateProfile({
    String? name,
    String? email,
    String? phone,
  }) async {
    await _dio.patch('/shop/me', data: {
      if (name != null && name.isNotEmpty) 'name': name,
      if (email != null) 'email': email.isEmpty ? null : email,
      if (phone != null && phone.isNotEmpty) 'phone': phone,
    });
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _dio.post('/shop/me/password', data: {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    });
  }
}

final shopSettingsApiProvider = Provider<ShopSettingsApi>(
    (ref) => ShopSettingsApi(ref.read(dioProvider)));

final myShopProvider = FutureProvider<MyShopBundle>((ref) async {
  return ref.read(shopSettingsApiProvider).myShop();
});
