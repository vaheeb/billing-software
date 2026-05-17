import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

/// ─── Models ──────────────────────────────────────────────────────
class StaffMember {
  final String id;
  final String name;
  final String phone;
  final String? email;
  final bool active;
  final String? roleId;
  final String? roleName;
  final String? branchId;
  final String? branchName;
  final DateTime? joinedOn;
  final double? monthlySalary;
  final double workingHoursPerDay;
  final double hoursThisMonth;
  final double paidThisMonth;
  final String period;

  const StaffMember({
    required this.id,
    required this.name,
    required this.phone,
    required this.active,
    required this.workingHoursPerDay,
    required this.hoursThisMonth,
    required this.paidThisMonth,
    required this.period,
    this.email,
    this.roleId,
    this.roleName,
    this.branchId,
    this.branchName,
    this.joinedOn,
    this.monthlySalary,
  });

  factory StaffMember.fromJson(Map<String, dynamic> j) {
    final role = j['role'] as Map?;
    final branch = j['branch'] as Map?;
    final tm = (j['thisMonth'] as Map?) ?? const {};
    return StaffMember(
      id: j['id'] as String,
      name: j['name'] as String,
      phone: j['phone'] as String,
      email: j['email'] as String?,
      active: (j['active'] as bool?) ?? true,
      roleId: role?['id'] as String?,
      roleName: role?['name'] as String?,
      branchId: branch?['id'] as String?,
      branchName: branch?['name'] as String?,
      joinedOn:
          j['joinedOn'] != null ? DateTime.parse(j['joinedOn'] as String) : null,
      monthlySalary: j['monthlySalary'] != null
          ? double.tryParse('${j['monthlySalary']}')
          : null,
      workingHoursPerDay:
          double.tryParse('${j['workingHoursPerDay']}') ?? 9,
      hoursThisMonth:
          double.tryParse('${tm['hoursWorked'] ?? 0}') ?? 0,
      paidThisMonth: double.tryParse('${tm['salaryPaid'] ?? 0}') ?? 0,
      period: tm['period'] as String? ?? '',
    );
  }
}

class ShopRole {
  final String id;
  final String name;
  final String type;
  final List<String> permissions;
  const ShopRole({
    required this.id,
    required this.name,
    required this.type,
    required this.permissions,
  });
  factory ShopRole.fromJson(Map<String, dynamic> j) => ShopRole(
        id: j['id'] as String,
        name: j['name'] as String,
        type: j['type'] as String,
        permissions:
            (j['permissions'] as List?)?.cast<String>() ?? const [],
      );
}

class SalaryPayment {
  final String id;
  final String period;
  final double amount;
  final String mode;
  final String? reference;
  final String? notes;
  final DateTime paidAt;
  const SalaryPayment({
    required this.id,
    required this.period,
    required this.amount,
    required this.mode,
    required this.paidAt,
    this.reference,
    this.notes,
  });
  factory SalaryPayment.fromJson(Map<String, dynamic> j) => SalaryPayment(
        id: j['id'] as String,
        period: j['period'] as String,
        amount: double.tryParse('${j['amount']}') ?? 0,
        mode: j['mode'] as String,
        reference: j['reference'] as String?,
        notes: j['notes'] as String?,
        paidAt: DateTime.parse(j['paidAt'] as String),
      );
}

class CreateStaffRequest {
  final String name;
  final String phone;
  final String? email;
  final String password;
  final String roleId;
  final String? branchId;
  final DateTime? joinedOn;
  final double? monthlySalary;
  final double? workingHoursPerDay;

  CreateStaffRequest({
    required this.name,
    required this.phone,
    required this.password,
    required this.roleId,
    this.email,
    this.branchId,
    this.joinedOn,
    this.monthlySalary,
    this.workingHoursPerDay,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'phone': phone,
        if (email != null && email!.isNotEmpty) 'email': email,
        'password': password,
        'roleId': roleId,
        if (branchId != null) 'branchId': branchId,
        if (joinedOn != null)
          'joinedOn': joinedOn!.toIso8601String().split('T').first,
        if (monthlySalary != null) 'monthlySalary': monthlySalary,
        if (workingHoursPerDay != null)
          'workingHoursPerDay': workingHoursPerDay,
      };
}

class RecordPaymentRequest {
  final String period;
  final double amount;
  final String mode;
  final String? reference;
  final String? notes;
  /// When true the server creates a matching Expense row (category="Salary").
  final bool recordAsExpense;
  RecordPaymentRequest({
    required this.period,
    required this.amount,
    required this.mode,
    this.reference,
    this.notes,
    this.recordAsExpense = false,
  });
  Map<String, dynamic> toJson() => {
        'period': period,
        'amount': amount,
        'mode': mode,
        if (reference != null && reference!.isNotEmpty) 'reference': reference,
        if (notes != null && notes!.isNotEmpty) 'notes': notes,
        'recordAsExpense': recordAsExpense,
      };
}

/// ─── API client ──────────────────────────────────────────────────
class StaffApi {
  final Dio _dio;
  StaffApi(this._dio);

  Future<List<StaffMember>> list() async {
    final res = await _dio.get('/staff');
    return (res.data['staff'] as List)
        .map((x) => StaffMember.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<List<ShopRole>> roles() async {
    final res = await _dio.get('/roles');
    return (res.data['roles'] as List)
        .map((x) => ShopRole.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<void> create(CreateStaffRequest req) async {
    await _dio.post('/staff', data: req.toJson());
  }

  Future<void> setActive(String id, bool active) async {
    await _dio.patch('/staff/$id', data: {'active': active});
  }

  Future<List<SalaryPayment>> listPayments(String staffId) async {
    final res = await _dio.get('/staff/$staffId/salary-payments');
    return (res.data['payments'] as List)
        .map((x) => SalaryPayment.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<void> recordPayment(String staffId, RecordPaymentRequest req) async {
    await _dio.post('/staff/$staffId/salary-payments', data: req.toJson());
  }
}

final staffApiProvider = Provider<StaffApi>((ref) {
  return StaffApi(ref.read(dioProvider));
});

final staffListProvider = FutureProvider<List<StaffMember>>((ref) async {
  return ref.read(staffApiProvider).list();
});

final shopRolesProvider = FutureProvider<List<ShopRole>>((ref) async {
  return ref.read(staffApiProvider).roles();
});

final salaryPaymentsProvider =
    FutureProvider.family<List<SalaryPayment>, String>((ref, staffId) async {
  return ref.read(staffApiProvider).listPayments(staffId);
});
