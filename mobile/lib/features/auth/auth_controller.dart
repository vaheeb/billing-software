import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

/// User model, covers both platform + shop users.
class AuthUser {
  final String id;
  final String name;
  final String phone;
  final String? email;
  final String kind; // 'platform' | 'shop'
  final String? platformRole; // for platform users
  final Map<String, dynamic>? shop;
  final Map<String, dynamic>? branch;
  final Map<String, dynamic>? role; // shop role (name, permissions)

  const AuthUser({
    required this.id,
    required this.name,
    required this.phone,
    required this.kind,
    this.email,
    this.platformRole,
    this.shop,
    this.branch,
    this.role,
  });

  factory AuthUser.fromJson(Map<String, dynamic> j) => AuthUser(
        id: j['id'] as String,
        name: j['name'] as String,
        phone: j['phone'] as String,
        email: j['email'] as String?,
        kind: j['kind'] as String,
        platformRole: j['role'] is String ? j['role'] as String : null,
        shop: j['shop'] is Map ? (j['shop'] as Map).cast<String, dynamic>() : null,
        branch: j['branch'] is Map
            ? (j['branch'] as Map).cast<String, dynamic>()
            : null,
        role: j['role'] is Map
            ? (j['role'] as Map).cast<String, dynamic>()
            : null,
      );

  List<String> get permissions =>
      (role?['permissions'] as List?)?.cast<String>() ?? const [];
  String get roleLabel {
    if (kind == 'platform') return platformRole ?? 'Platform';
    return role?['name'] as String? ?? 'Staff';
  }
}

/// Auth state
sealed class AuthState {
  const AuthState();
}

class AuthLoading extends AuthState {
  const AuthLoading();
}

class AuthSignedOut extends AuthState {
  const AuthSignedOut();
}

class AuthSignedIn extends AuthState {
  final AuthUser user;
  const AuthSignedIn(this.user);
}

/// ─── Controller ─────────────────────────────────────────────────
final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    // Kick off boot without blocking the Notifier.build return value.
    Future.microtask(_boot);
    return const AuthLoading();
  }

  Future<void> _boot() async {
    final store = ref.read(tokenStoreProvider);
    final token = await store.access();
    if (token == null || token.isEmpty) {
      state = const AuthSignedOut();
      return;
    }
    // Try to fetch /me with the stored token.
    try {
      final dio = ref.read(dioProvider);
      final res = await dio.get('/me');
      if (res.statusCode == 200 && res.data is Map) {
        state = AuthSignedIn(
            AuthUser.fromJson((res.data as Map).cast<String, dynamic>()));
        return;
      }
    } catch (_) {}
    await store.clear();
    state = const AuthSignedOut();
  }

  /// Returns null on success, or a user-facing error message.
  ///
  /// `remember` controls token persistence:
  ///   true  → saved to SharedPreferences (auto-login on next launch).
  ///   false → kept in-memory only (good for shared shop PCs).
  Future<String?> login({
    required String phone,
    required String password,
    bool remember = true,
  }) async {
    final dio = ref.read(dioProvider);
    final store = ref.read(tokenStoreProvider);
    try {
      final res = await dio.post(
        '/auth/login',
        data: {'phone': phone, 'password': password},
      );
      if (res.statusCode == 200 && res.data is Map) {
        final data = (res.data as Map).cast<String, dynamic>();
        await store.save(
          access: data['accessToken'] as String,
          refresh: data['refreshToken'] as String,
          persistent: remember,
        );
        state = AuthSignedIn(
            AuthUser.fromJson((data['user'] as Map).cast<String, dynamic>()));
        return null;
      }
      if (res.statusCode == 401) {
        return 'Phone number or password is incorrect.';
      }
      return 'Login failed (${res.statusCode}).';
    } on DioException catch (e) {
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.connectionError) {
        return 'Cannot reach server. Is the API running?';
      }
      return 'Network error: ${e.message ?? 'unknown'}';
    } catch (e) {
      return 'Unexpected error: $e';
    }
  }

  Future<void> logout() async {
    await ref.read(tokenStoreProvider).clear();
    state = const AuthSignedOut();
  }

  /// Re-fetch /me to refresh the user object (after profile edits).
  Future<void> reloadMe() async {
    try {
      final dio = ref.read(dioProvider);
      final res = await dio.get('/me');
      if (res.statusCode == 200 && res.data is Map) {
        state = AuthSignedIn(
            AuthUser.fromJson((res.data as Map).cast<String, dynamic>()));
      }
    } catch (_) {}
  }
}
