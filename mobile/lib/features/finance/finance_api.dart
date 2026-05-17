import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

// ─── Models ──────────────────────────────────────────────────
class MoneyEntry {
  final String id;
  final String category;
  final double amount;
  final String paymentMode;
  final String? note;
  final DateTime at;
  final String? byUserName;
  final String? branchName;
  const MoneyEntry({
    required this.id,
    required this.category,
    required this.amount,
    required this.paymentMode,
    required this.at,
    this.note,
    this.byUserName,
    this.branchName,
  });
  factory MoneyEntry.fromJson(
      Map<String, dynamic> j, String dateField) =>
      MoneyEntry(
        id: j['id'] as String,
        category: j['category'] as String,
        amount: double.tryParse('${j['amount']}') ?? 0,
        paymentMode: j['paymentMode'] as String,
        note: j['note'] as String?,
        at: DateTime.parse(j[dateField] as String),
        byUserName: (j['byUser'] as Map?)?['name'] as String?,
        branchName: (j['branch'] as Map?)?['name'] as String?,
      );
}

class CategoryTotal {
  final String category;
  final double total;
  final int count;
  const CategoryTotal(
      {required this.category, required this.total, required this.count});
  factory CategoryTotal.fromJson(Map<String, dynamic> j) => CategoryTotal(
        category: j['category'] as String,
        total: double.tryParse('${j['total']}') ?? 0,
        count: (j['count'] as int?) ?? 0,
      );
}

class EntryBundle {
  final List<MoneyEntry> entries;
  final List<CategoryTotal> totalsByCategory;
  const EntryBundle({required this.entries, required this.totalsByCategory});
}

// ─── API ─────────────────────────────────────────────────────
class FinanceApi {
  final Dio _dio;
  FinanceApi(this._dio);

  Future<EntryBundle> listExpenses({String? q, String? category}) async {
    final res = await _dio.get('/expenses', queryParameters: {
      if (q != null && q.isNotEmpty) 'q': q,
      if (category != null && category != 'ALL') 'category': category,
    });
    return EntryBundle(
      entries: (res.data['expenses'] as List)
          .map((x) => MoneyEntry.fromJson(
              (x as Map).cast<String, dynamic>(), 'spentAt'))
          .toList(),
      totalsByCategory: ((res.data['totalsByCategory'] as List?) ?? [])
          .map((x) => CategoryTotal.fromJson((x as Map).cast<String, dynamic>()))
          .toList(),
    );
  }

  Future<EntryBundle> listIncomes({String? q, String? category}) async {
    final res = await _dio.get('/incomes', queryParameters: {
      if (q != null && q.isNotEmpty) 'q': q,
      if (category != null && category != 'ALL') 'category': category,
    });
    return EntryBundle(
      entries: (res.data['incomes'] as List)
          .map((x) => MoneyEntry.fromJson(
              (x as Map).cast<String, dynamic>(), 'receivedAt'))
          .toList(),
      totalsByCategory: ((res.data['totalsByCategory'] as List?) ?? [])
          .map((x) => CategoryTotal.fromJson((x as Map).cast<String, dynamic>()))
          .toList(),
    );
  }

  Future<void> createExpense(Map<String, dynamic> body) async {
    await _dio.post('/expenses', data: body);
  }

  Future<void> createIncome(Map<String, dynamic> body) async {
    await _dio.post('/incomes', data: body);
  }

  Future<void> deleteExpense(String id) async {
    await _dio.delete('/expenses/$id');
  }

  Future<void> deleteIncome(String id) async {
    await _dio.delete('/incomes/$id');
  }
}

final financeApiProvider =
    Provider<FinanceApi>((ref) => FinanceApi(ref.read(dioProvider)));

final expensesProvider =
    FutureProvider.family<EntryBundle, ({String? q, String category})>(
        (ref, p) async {
  return ref.read(financeApiProvider).listExpenses(q: p.q, category: p.category);
});

final incomesProvider =
    FutureProvider.family<EntryBundle, ({String? q, String category})>(
        (ref, p) async {
  return ref.read(financeApiProvider).listIncomes(q: p.q, category: p.category);
});
