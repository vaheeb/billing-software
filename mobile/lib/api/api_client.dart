import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/active_branch.dart';

/// ─── Base URL selection ─────────────────────────────────────────
/// Windows / web → localhost
/// Android emulator → 10.0.2.2 (loopback to host's localhost)
/// Physical Android device → set to your LAN IP (e.g. http://192.168.1.5:4000)
///
/// Override at run-time with:
///   flutter run --dart-define=API_URL=http://192.168.1.5:4000
const _envUrl = String.fromEnvironment('API_URL');

String resolveBaseUrl() {
  if (_envUrl.isNotEmpty) return _envUrl;
  if (kIsWeb) return 'http://localhost:4000';
  if (defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:4000';
  }
  return 'http://localhost:4000';
}

/// Given a server-relative path like "/uploads/shop-logos/x.png",
/// return an absolute URL the client can load. Returns null for null input.
String? absoluteUrl(String? pathOrUrl) {
  if (pathOrUrl == null || pathOrUrl.isEmpty) return null;
  if (pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')) {
    return pathOrUrl;
  }
  final base = resolveBaseUrl();
  if (pathOrUrl.startsWith('/')) return '$base$pathOrUrl';
  return '$base/$pathOrUrl';
}

/// ─── Token storage ──────────────────────────────────────────────
///
/// Two persistence modes:
///   • persistent  — tokens written to SharedPreferences (default; the
///                   "Remember me" checkbox on login). Survive app restart.
///   • session     — tokens kept only in-memory; gone the moment the
///                   process exits. Used when the user UNticks "Remember me"
///                   so a shared shop PC won't auto-login the next day.
///
/// On every save we also clear the OTHER store so a previous "remember me"
/// session can't leak into a fresh "remember me OFF" login.
class TokenStore {
  static const _kAccess = 'auth.access';
  static const _kRefresh = 'auth.refresh';

  String? _memAccess;
  String? _memRefresh;

  Future<void> save({
    required String access,
    required String refresh,
    bool persistent = true,
  }) async {
    final p = await SharedPreferences.getInstance();
    if (persistent) {
      await p.setString(_kAccess, access);
      await p.setString(_kRefresh, refresh);
      _memAccess = null;
      _memRefresh = null;
    } else {
      // Wipe any leftover persistent tokens so a previous remember-me
      // session doesn't outlive the user's current choice.
      await p.remove(_kAccess);
      await p.remove(_kRefresh);
      _memAccess = access;
      _memRefresh = refresh;
    }
  }

  Future<String?> access() async {
    if (_memAccess != null) return _memAccess;
    return (await SharedPreferences.getInstance()).getString(_kAccess);
  }

  Future<String?> refresh() async {
    if (_memRefresh != null) return _memRefresh;
    return (await SharedPreferences.getInstance()).getString(_kRefresh);
  }

  Future<void> clear() async {
    _memAccess = null;
    _memRefresh = null;
    final p = await SharedPreferences.getInstance();
    await p.remove(_kAccess);
    await p.remove(_kRefresh);
  }
}

final tokenStoreProvider = Provider<TokenStore>((_) => TokenStore());

/// ─── Dio client ─────────────────────────────────────────────────
final dioProvider = Provider<Dio>((ref) {
  final store = ref.read(tokenStoreProvider);
  final activeHolder = ref.read(activeBranchHeaderHolderProvider);

  // Keep the holder synchronised with the active-branch state so that every
  // outgoing Dio request can stamp the X-Active-Branch header without
  // touching the Riverpod ref inside the interceptor.
  ref.listen<ActiveBranch?>(activeBranchProvider, (prev, next) {
    activeHolder.branchId = next?.id;
  }, fireImmediately: true);

  final dio = Dio(BaseOptions(
    baseUrl: resolveBaseUrl(),
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
    sendTimeout: const Duration(seconds: 20),
    headers: {'Content-Type': 'application/json'},
    validateStatus: (s) => s != null && s < 500,
  ));

  dio.interceptors.add(InterceptorsWrapper(
    onRequest: (options, handler) async {
      final t = await store.access();
      if (t != null && t.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $t';
      }
      // Owner / Manager "switch into branch" context — server validates
      // membership + role before honouring the override.
      final activeBranchId = activeHolder.branchId;
      if (activeBranchId != null && activeBranchId.isNotEmpty) {
        options.headers['X-Active-Branch'] = activeBranchId;
      }
      handler.next(options);
    },
    onResponse: (response, handler) async {
      // Refresh on 401 for non-auth endpoints
      if (response.statusCode == 401 &&
          !response.requestOptions.path.startsWith('/auth/')) {
        final refreshed = await _tryRefresh(dio, store);
        if (refreshed) {
          final req = response.requestOptions;
          final newToken = await store.access();
          req.headers['Authorization'] = 'Bearer $newToken';
          final retry = await dio.fetch(req);
          return handler.resolve(retry);
        }
      }
      handler.next(response);
    },
  ));

  return dio;
});

Future<bool> _tryRefresh(Dio dio, TokenStore store) async {
  final rt = await store.refresh();
  if (rt == null) return false;
  try {
    final res = await Dio(BaseOptions(baseUrl: resolveBaseUrl())).post(
      '/auth/refresh',
      data: {'refreshToken': rt},
    );
    if (res.statusCode == 200 && res.data is Map) {
      final access = res.data['accessToken'] as String?;
      if (access != null) {
        await store.save(access: access, refresh: rt);
        return true;
      }
    }
  } catch (_) {}
  return false;
}
