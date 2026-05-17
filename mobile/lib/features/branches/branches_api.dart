import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

class BranchStats {
  final int userCount;
  final int invoicesThisMonth;
  final double salesThisMonth;
  final int invoicesAll;
  final int phoneUnitsInStock;
  final int accessoriesUnits;
  const BranchStats({
    required this.userCount,
    required this.invoicesThisMonth,
    required this.salesThisMonth,
    required this.invoicesAll,
    required this.phoneUnitsInStock,
    required this.accessoriesUnits,
  });
  factory BranchStats.fromJson(Map<String, dynamic> j) => BranchStats(
        userCount: (j['userCount'] as int?) ?? 0,
        invoicesThisMonth: (j['invoicesThisMonth'] as int?) ?? 0,
        salesThisMonth: double.tryParse('${j['salesThisMonth']}') ?? 0,
        invoicesAll: (j['invoicesAll'] as int?) ?? 0,
        phoneUnitsInStock: (j['phoneUnitsInStock'] as int?) ?? 0,
        accessoriesUnits: (j['accessoriesUnits'] as int?) ?? 0,
      );
}

class BranchAdmin {
  final String id;
  final String name;
  final String phone;
  final String role;
  final String roleType; // OWNER / MANAGER
  const BranchAdmin({
    required this.id,
    required this.name,
    required this.phone,
    required this.role,
    required this.roleType,
  });
  factory BranchAdmin.fromJson(Map<String, dynamic> j) => BranchAdmin(
        id: j['id'] as String,
        name: j['name'] as String,
        phone: j['phone'] as String,
        role: j['role'] as String? ?? '',
        roleType: j['roleType'] as String? ?? 'MANAGER',
      );
}

class Branch {
  final String id;
  final String name;
  final String code;
  final String? address;
  final String? phone;
  final bool isMain;
  final bool active;
  final DateTime createdAt;
  final BranchStats? stats;
  final List<BranchAdmin> admins;

  const Branch({
    required this.id,
    required this.name,
    required this.code,
    required this.isMain,
    required this.active,
    required this.createdAt,
    this.address,
    this.phone,
    this.stats,
    this.admins = const [],
  });

  factory Branch.fromJson(Map<String, dynamic> j) {
    final s = j['stats'];
    final ads = (j['admins'] as List?) ?? const [];
    return Branch(
      id: j['id'] as String,
      name: j['name'] as String,
      code: j['code'] as String,
      address: j['address'] as String?,
      phone: j['phone'] as String?,
      isMain: (j['isMain'] as bool?) ?? false,
      active: (j['active'] as bool?) ?? true,
      createdAt: DateTime.parse(j['createdAt'] as String),
      stats: s is Map
          ? BranchStats.fromJson(s.cast<String, dynamic>())
          : null,
      admins: ads
          .map((x) =>
              BranchAdmin.fromJson((x as Map).cast<String, dynamic>()))
          .toList(),
    );
  }
}

class BranchesApi {
  final Dio _dio;
  BranchesApi(this._dio);

  Future<List<Branch>> list() async {
    final res = await _dio.get('/branches');
    return (res.data['branches'] as List)
        .map((x) => Branch.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<Branch> create(Map<String, dynamic> body) async {
    final res = await _dio.post('/branches', data: body);
    return Branch.fromJson(
        (res.data['branch'] as Map).cast<String, dynamic>());
  }

  Future<Branch> update(String id, Map<String, dynamic> patch) async {
    final res = await _dio.patch('/branches/$id', data: patch);
    return Branch.fromJson(
        (res.data['branch'] as Map).cast<String, dynamic>());
  }

  Future<void> setMain(String id) async {
    await _dio.post('/branches/$id/set-main');
  }

  Future<void> delete(String id) async {
    await _dio.delete('/branches/$id');
  }
}

final branchesApiProvider =
    Provider<BranchesApi>((ref) => BranchesApi(ref.read(dioProvider)));

final branchesListProvider =
    FutureProvider<List<Branch>>((ref) async {
  return ref.read(branchesApiProvider).list();
});
