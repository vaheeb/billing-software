import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

/// Mirrors `WhatsAppMode` enum on the server.
enum WhatsAppMode { shared, dedicated }

WhatsAppMode _modeFromWire(String s) =>
    s == 'DEDICATED' ? WhatsAppMode.dedicated : WhatsAppMode.shared;

/// Mirrors `WhatsAppMessageStatus`.
enum WhatsAppStatus { queued, sent, delivered, read, failed }

WhatsAppStatus _statusFromWire(String s) => switch (s) {
      'QUEUED' => WhatsAppStatus.queued,
      'SENT' => WhatsAppStatus.sent,
      'DELIVERED' => WhatsAppStatus.delivered,
      'READ' => WhatsAppStatus.read,
      'FAILED' => WhatsAppStatus.failed,
      _ => WhatsAppStatus.queued,
    };

class WhatsAppShopConfig {
  final String id;
  final WhatsAppMode mode;
  final bool enabled;
  final String? phoneNumberId;
  final String? businessAccountId;
  final bool accessTokenSet;
  final String? accessTokenLast6;
  final bool notifyInvoice;
  final bool notifyPayment;
  final bool notifyReturn;
  final bool notifyServiceStatus;
  final bool notifyOwnerAlerts;
  final bool notifyDailyDigest;
  final bool notifyMarketing;
  final String? ownerPhoneOverride;
  const WhatsAppShopConfig({
    required this.id,
    required this.mode,
    required this.enabled,
    required this.accessTokenSet,
    required this.notifyInvoice,
    required this.notifyPayment,
    required this.notifyReturn,
    required this.notifyServiceStatus,
    required this.notifyOwnerAlerts,
    required this.notifyDailyDigest,
    required this.notifyMarketing,
    this.phoneNumberId,
    this.businessAccountId,
    this.accessTokenLast6,
    this.ownerPhoneOverride,
  });
  factory WhatsAppShopConfig.fromJson(Map<String, dynamic> j) =>
      WhatsAppShopConfig(
        id: j['id'] as String,
        mode: _modeFromWire(j['mode'] as String? ?? 'SHARED'),
        enabled: (j['enabled'] as bool?) ?? true,
        phoneNumberId: j['phoneNumberId'] as String?,
        businessAccountId: j['businessAccountId'] as String?,
        accessTokenSet: (j['accessTokenSet'] as bool?) ?? false,
        accessTokenLast6: j['accessTokenLast6'] as String?,
        notifyInvoice: (j['notifyInvoice'] as bool?) ?? true,
        notifyPayment: (j['notifyPayment'] as bool?) ?? true,
        notifyReturn: (j['notifyReturn'] as bool?) ?? true,
        notifyServiceStatus:
            (j['notifyServiceStatus'] as bool?) ?? true,
        notifyOwnerAlerts: (j['notifyOwnerAlerts'] as bool?) ?? true,
        notifyDailyDigest: (j['notifyDailyDigest'] as bool?) ?? false,
        notifyMarketing: (j['notifyMarketing'] as bool?) ?? false,
        ownerPhoneOverride: j['ownerPhoneOverride'] as String?,
      );
}

class WhatsAppConfigBundle {
  final WhatsAppShopConfig config;
  final bool platformEnabled;
  const WhatsAppConfigBundle({
    required this.config,
    required this.platformEnabled,
  });
}

class WhatsAppMessage {
  final String id;
  final String recipient;
  final String? recipientName;
  final String? templateName;
  final String category;
  final String bodyPreview;
  final WhatsAppStatus status;
  final String? errorMessage;
  final String? errorCode;
  final DateTime createdAt;
  final DateTime? sentAt;
  final DateTime? deliveredAt;
  final DateTime? readAt;
  final DateTime? failedAt;
  const WhatsAppMessage({
    required this.id,
    required this.recipient,
    required this.category,
    required this.bodyPreview,
    required this.status,
    required this.createdAt,
    this.recipientName,
    this.templateName,
    this.errorMessage,
    this.errorCode,
    this.sentAt,
    this.deliveredAt,
    this.readAt,
    this.failedAt,
  });
  factory WhatsAppMessage.fromJson(Map<String, dynamic> j) => WhatsAppMessage(
        id: j['id'] as String,
        recipient: j['recipient'] as String,
        recipientName: j['recipientName'] as String?,
        templateName: j['templateName'] as String?,
        category: j['category'] as String? ?? 'OTHER',
        bodyPreview: j['bodyPreview'] as String? ?? '',
        status: _statusFromWire(j['status'] as String? ?? 'QUEUED'),
        errorMessage: j['errorMessage'] as String?,
        errorCode: j['errorCode'] as String?,
        createdAt: DateTime.parse(j['createdAt'] as String),
        sentAt: j['sentAt'] != null
            ? DateTime.parse(j['sentAt'] as String)
            : null,
        deliveredAt: j['deliveredAt'] != null
            ? DateTime.parse(j['deliveredAt'] as String)
            : null,
        readAt: j['readAt'] != null
            ? DateTime.parse(j['readAt'] as String)
            : null,
        failedAt: j['failedAt'] != null
            ? DateTime.parse(j['failedAt'] as String)
            : null,
      );
}

class WhatsAppPlatformConfig {
  final bool enabled;
  final String phoneNumberId;
  final String businessAccountId;
  final bool accessTokenSet;
  final String? accessTokenLast6;
  final String webhookVerifyToken;
  final int rateLimitPerSecond;
  const WhatsAppPlatformConfig({
    required this.enabled,
    required this.phoneNumberId,
    required this.businessAccountId,
    required this.accessTokenSet,
    required this.webhookVerifyToken,
    required this.rateLimitPerSecond,
    this.accessTokenLast6,
  });
  factory WhatsAppPlatformConfig.fromJson(Map<String, dynamic> j) =>
      WhatsAppPlatformConfig(
        enabled: (j['enabled'] as bool?) ?? false,
        phoneNumberId: j['phoneNumberId'] as String? ?? '',
        businessAccountId: j['businessAccountId'] as String? ?? '',
        accessTokenSet: (j['accessTokenSet'] as bool?) ?? false,
        accessTokenLast6: j['accessTokenLast6'] as String?,
        webhookVerifyToken: j['webhookVerifyToken'] as String? ?? '',
        rateLimitPerSecond:
            (j['rateLimitPerSecond'] as num?)?.toInt() ?? 20,
      );
}

class WhatsAppApi {
  final Dio _dio;
  WhatsAppApi(this._dio);

  // ── Shop side ─────────────────────────────────────────────
  Future<WhatsAppConfigBundle> myConfig() async {
    final res = await _dio.get('/whatsapp/config');
    return WhatsAppConfigBundle(
      config: WhatsAppShopConfig.fromJson(
          (res.data['config'] as Map).cast<String, dynamic>()),
      platformEnabled: (res.data['platformEnabled'] as bool?) ?? false,
    );
  }

  Future<WhatsAppShopConfig> updateMyConfig(
      Map<String, dynamic> patch) async {
    final res = await _dio.patch('/whatsapp/config', data: patch);
    return WhatsAppShopConfig.fromJson(
        (res.data['config'] as Map).cast<String, dynamic>());
  }

  Future<List<WhatsAppMessage>> recentMessages({
    int limit = 50,
    String? status,
  }) async {
    final res = await _dio.get('/whatsapp/messages', queryParameters: {
      'limit': '$limit',
      'status': ?status,
    });
    return (res.data['messages'] as List)
        .map((x) =>
            WhatsAppMessage.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<Map<String, dynamic>> sendTest(String to) async {
    final res = await _dio.post('/whatsapp/test', data: {'to': to});
    return (res.data as Map).cast<String, dynamic>();
  }

  // ── Platform side ─────────────────────────────────────────
  Future<WhatsAppPlatformConfig> platformConfig() async {
    final res = await _dio.get('/platform/whatsapp/config');
    return WhatsAppPlatformConfig.fromJson(
        (res.data['config'] as Map).cast<String, dynamic>());
  }

  Future<WhatsAppPlatformConfig> updatePlatformConfig(
      Map<String, dynamic> patch) async {
    final res =
        await _dio.patch('/platform/whatsapp/config', data: patch);
    return WhatsAppPlatformConfig.fromJson(
        (res.data['config'] as Map).cast<String, dynamic>());
  }

  Future<WhatsAppShopConfig> updateShopOverride(
    String shopId,
    Map<String, dynamic> patch,
  ) async {
    final res = await _dio
        .patch('/platform/whatsapp/shops/$shopId', data: patch);
    return WhatsAppShopConfig.fromJson(
        (res.data['config'] as Map).cast<String, dynamic>());
  }

  // ── Usage dashboard ───────────────────────────────────────
  Future<WhatsAppUsage> usage({int days = 30}) async {
    final res = await _dio.get('/platform/whatsapp/usage',
        queryParameters: {'days': '$days'});
    return WhatsAppUsage.fromJson(
        (res.data as Map).cast<String, dynamic>());
  }

  // ── Templates CRUD ────────────────────────────────────────
  Future<List<WhatsAppTemplate>> listTemplates() async {
    final res = await _dio.get('/platform/whatsapp/templates');
    return (res.data['templates'] as List)
        .map((x) =>
            WhatsAppTemplate.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<WhatsAppTemplate> createTemplate(
      Map<String, dynamic> body) async {
    final res =
        await _dio.post('/platform/whatsapp/templates', data: body);
    return WhatsAppTemplate.fromJson(
        (res.data['template'] as Map).cast<String, dynamic>());
  }

  Future<WhatsAppTemplate> updateTemplate(
      String id, Map<String, dynamic> patch) async {
    final res = await _dio
        .patch('/platform/whatsapp/templates/$id', data: patch);
    return WhatsAppTemplate.fromJson(
        (res.data['template'] as Map).cast<String, dynamic>());
  }

  Future<void> deleteTemplate(String id) async {
    await _dio.delete('/platform/whatsapp/templates/$id');
  }

  // ── Marketing campaign ────────────────────────────────────
  Future<Map<String, dynamic>> sendCampaign({
    required String templateName,
    List<String> bodyVariables = const [],
    String segment = 'ALL',
    bool dryRun = false,
  }) async {
    final res = await _dio.post('/whatsapp/campaigns', data: {
      'templateName': templateName,
      'bodyVariables': bodyVariables,
      'segment': segment,
      'dryRun': dryRun,
    });
    return (res.data as Map).cast<String, dynamic>();
  }
}

class WhatsAppUsageRow {
  final String shopId;
  final String name;
  final String mode;
  final bool enabled;
  final int total;
  final int sent;
  final int delivered;
  final int read;
  final int failed;
  const WhatsAppUsageRow({
    required this.shopId,
    required this.name,
    required this.mode,
    required this.enabled,
    required this.total,
    required this.sent,
    required this.delivered,
    required this.read,
    required this.failed,
  });
  factory WhatsAppUsageRow.fromJson(Map<String, dynamic> j) =>
      WhatsAppUsageRow(
        shopId: j['shopId'] as String,
        name: j['name'] as String,
        mode: j['mode'] as String? ?? 'SHARED',
        enabled: (j['enabled'] as bool?) ?? true,
        total: (j['total'] as num?)?.toInt() ?? 0,
        sent: (j['sent'] as num?)?.toInt() ?? 0,
        delivered: (j['delivered'] as num?)?.toInt() ?? 0,
        read: (j['read'] as num?)?.toInt() ?? 0,
        failed: (j['failed'] as num?)?.toInt() ?? 0,
      );
}

class WhatsAppUsage {
  final int days;
  final int total;
  final int sent;
  final int delivered;
  final int read;
  final int failed;
  final List<WhatsAppUsageRow> shops;
  const WhatsAppUsage({
    required this.days,
    required this.total,
    required this.sent,
    required this.delivered,
    required this.read,
    required this.failed,
    required this.shops,
  });
  factory WhatsAppUsage.fromJson(Map<String, dynamic> j) {
    final t = (j['totals'] as Map?)?.cast<String, dynamic>() ?? {};
    return WhatsAppUsage(
      days: (j['days'] as num?)?.toInt() ?? 30,
      total: (t['total'] as num?)?.toInt() ?? 0,
      sent: (t['sent'] as num?)?.toInt() ?? 0,
      delivered: (t['delivered'] as num?)?.toInt() ?? 0,
      read: (t['read'] as num?)?.toInt() ?? 0,
      failed: (t['failed'] as num?)?.toInt() ?? 0,
      shops: ((j['shops'] as List?) ?? [])
          .map((x) =>
              WhatsAppUsageRow.fromJson((x as Map).cast<String, dynamic>()))
          .toList(),
    );
  }
}

class WhatsAppTemplate {
  final String id;
  final String name;
  final String language;
  final String category;
  final String body;
  final List<String> variables;
  final String metaStatus;
  final bool enabled;
  final bool isSystem;
  const WhatsAppTemplate({
    required this.id,
    required this.name,
    required this.language,
    required this.category,
    required this.body,
    required this.variables,
    required this.metaStatus,
    required this.enabled,
    required this.isSystem,
  });
  factory WhatsAppTemplate.fromJson(Map<String, dynamic> j) =>
      WhatsAppTemplate(
        id: j['id'] as String,
        name: j['name'] as String,
        language: j['language'] as String? ?? 'en',
        category: j['category'] as String? ?? 'UTILITY',
        body: j['body'] as String? ?? '',
        variables: ((j['variables'] as List?) ?? [])
            .map((x) => x.toString())
            .toList(),
        metaStatus: j['metaStatus'] as String? ?? 'APPROVED',
        enabled: (j['enabled'] as bool?) ?? true,
        isSystem: (j['isSystem'] as bool?) ?? false,
      );
}

final whatsappApiProvider =
    Provider<WhatsAppApi>((ref) => WhatsAppApi(ref.read(dioProvider)));

final myWhatsAppConfigProvider =
    FutureProvider<WhatsAppConfigBundle>((ref) async {
  return ref.read(whatsappApiProvider).myConfig();
});

final whatsAppRecentMessagesProvider =
    FutureProvider<List<WhatsAppMessage>>((ref) async {
  return ref.read(whatsappApiProvider).recentMessages();
});

final whatsAppPlatformConfigProvider =
    FutureProvider<WhatsAppPlatformConfig>((ref) async {
  return ref.read(whatsappApiProvider).platformConfig();
});
