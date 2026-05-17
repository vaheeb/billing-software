import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

class PermissionItem {
  final String key;
  final String label;
  final String? hint;
  const PermissionItem(
      {required this.key, required this.label, this.hint});
  factory PermissionItem.fromJson(Map<String, dynamic> j) => PermissionItem(
        key: j['key'] as String,
        label: j['label'] as String,
        hint: j['hint'] as String?,
      );
}

class PermissionGroup {
  final String group;
  final List<PermissionItem> items;
  const PermissionGroup({required this.group, required this.items});
  factory PermissionGroup.fromJson(Map<String, dynamic> j) => PermissionGroup(
        group: j['group'] as String,
        items: ((j['items'] as List?) ?? [])
            .map((x) =>
                PermissionItem.fromJson((x as Map).cast<String, dynamic>()))
            .toList(),
      );
}

class RoleDetail {
  final String id;
  final String name;
  final String type; // OWNER / MANAGER / CASHIER / STAFF / CUSTOM
  final List<String> permissions;
  final int userCount;
  const RoleDetail({
    required this.id,
    required this.name,
    required this.type,
    required this.permissions,
    required this.userCount,
  });
  factory RoleDetail.fromJson(Map<String, dynamic> j) => RoleDetail(
        id: j['id'] as String,
        name: j['name'] as String,
        type: j['type'] as String,
        permissions:
            (j['permissions'] as List?)?.cast<String>() ?? const [],
        userCount: (j['userCount'] as int?) ?? 0,
      );
  bool get isOwner => type == 'OWNER' || name == 'Owner';
}

class RolesApi {
  final Dio _dio;
  RolesApi(this._dio);

  Future<List<PermissionGroup>> catalog() async {
    final res = await _dio.get('/permissions-catalog');
    return ((res.data['catalog'] as List?) ?? [])
        .map(
            (x) => PermissionGroup.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<List<RoleDetail>> list() async {
    final res = await _dio.get('/roles/with-counts');
    return ((res.data['roles'] as List?) ?? [])
        .map((x) => RoleDetail.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<RoleDetail> create(String name, List<String> permissions) async {
    final res = await _dio.post('/roles',
        data: {'name': name, 'permissions': permissions});
    final r = (res.data['role'] as Map).cast<String, dynamic>();
    return RoleDetail(
      id: r['id'] as String,
      name: r['name'] as String,
      type: r['type'] as String,
      permissions: (r['permissions'] as List?)?.cast<String>() ?? const [],
      userCount: 0,
    );
  }

  Future<RoleDetail> update(
    String id, {
    String? name,
    List<String>? permissions,
  }) async {
    final res = await _dio.patch('/roles/$id', data: {
      'name': ?name,
      'permissions': ?permissions,
    });
    final r = (res.data['role'] as Map).cast<String, dynamic>();
    return RoleDetail(
      id: r['id'] as String,
      name: r['name'] as String,
      type: r['type'] as String,
      permissions: (r['permissions'] as List?)?.cast<String>() ?? const [],
      userCount: 0,
    );
  }

  Future<void> delete(String id) async {
    await _dio.delete('/roles/$id');
  }
}

final rolesApiProvider =
    Provider<RolesApi>((ref) => RolesApi(ref.read(dioProvider)));

final permissionsCatalogProvider =
    FutureProvider<List<PermissionGroup>>((ref) async {
  return ref.read(rolesApiProvider).catalog();
});

final rolesListProvider = FutureProvider<List<RoleDetail>>((ref) async {
  return ref.read(rolesApiProvider).list();
});
