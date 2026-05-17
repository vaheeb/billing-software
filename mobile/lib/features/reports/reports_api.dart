import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';

class ReportSales {
  final double total;
  final double paid;
  final double subtotal;
  final double discount;
  final double tax;
  final double cgst;
  final double sgst;
  final double igst;
  final int invoiceCount;
  final double avgBill;
  const ReportSales({
    required this.total,
    required this.paid,
    required this.subtotal,
    required this.discount,
    required this.tax,
    required this.cgst,
    required this.sgst,
    required this.igst,
    required this.invoiceCount,
    required this.avgBill,
  });
  factory ReportSales.fromJson(Map<String, dynamic> j) => ReportSales(
        total: double.tryParse('${j['total']}') ?? 0,
        paid: double.tryParse('${j['paid']}') ?? 0,
        subtotal: double.tryParse('${j['subtotal']}') ?? 0,
        discount: double.tryParse('${j['discount']}') ?? 0,
        tax: double.tryParse('${j['tax']}') ?? 0,
        cgst: double.tryParse('${j['cgst']}') ?? 0,
        sgst: double.tryParse('${j['sgst']}') ?? 0,
        igst: double.tryParse('${j['igst']}') ?? 0,
        invoiceCount: (j['invoiceCount'] as int?) ?? 0,
        avgBill: double.tryParse('${j['avgBill']}') ?? 0,
      );
}

class ReportProfit {
  final double cogs;
  final double gross;
  final double net;
  const ReportProfit({required this.cogs, required this.gross, required this.net});
  factory ReportProfit.fromJson(Map<String, dynamic> j) => ReportProfit(
        cogs: double.tryParse('${j['cogs']}') ?? 0,
        gross: double.tryParse('${j['gross']}') ?? 0,
        net: double.tryParse('${j['net']}') ?? 0,
      );
}

class ReportOutstanding {
  final double customersOwe;
  final int customersWithBalance;
  final double suppliersOwed;
  const ReportOutstanding({
    required this.customersOwe,
    required this.customersWithBalance,
    required this.suppliersOwed,
  });
  factory ReportOutstanding.fromJson(Map<String, dynamic> j) =>
      ReportOutstanding(
        customersOwe: double.tryParse('${j['customersOwe']}') ?? 0,
        customersWithBalance: (j['customersWithBalance'] as int?) ?? 0,
        suppliersOwed: double.tryParse('${j['suppliersOwed']}') ?? 0,
      );
}

class PaymentBreakdown {
  final String mode;
  final double total;
  final int count;
  const PaymentBreakdown(
      {required this.mode, required this.total, required this.count});
  factory PaymentBreakdown.fromJson(Map<String, dynamic> j) =>
      PaymentBreakdown(
        mode: j['mode'] as String,
        total: double.tryParse('${j['total']}') ?? 0,
        count: (j['count'] as int?) ?? 0,
      );
}

class ReportSummary {
  final DateTime from;
  final DateTime to;
  final String label;
  final ReportSales sales;
  final double expensesTotal;
  final int expensesCount;
  final double incomeTotal;
  final int incomeCount;
  final ReportProfit profit;
  final ReportOutstanding outstanding;
  final List<PaymentBreakdown> paymentBreakdown;

  const ReportSummary({
    required this.from,
    required this.to,
    required this.label,
    required this.sales,
    required this.expensesTotal,
    required this.expensesCount,
    required this.incomeTotal,
    required this.incomeCount,
    required this.profit,
    required this.outstanding,
    required this.paymentBreakdown,
  });

  factory ReportSummary.fromJson(Map<String, dynamic> j) {
    final period = (j['period'] as Map).cast<String, dynamic>();
    final expenses = (j['expenses'] as Map).cast<String, dynamic>();
    final income = (j['income'] as Map).cast<String, dynamic>();
    return ReportSummary(
      from: DateTime.parse(period['from'] as String),
      to: DateTime.parse(period['to'] as String),
      label: period['label'] as String,
      sales:
          ReportSales.fromJson((j['sales'] as Map).cast<String, dynamic>()),
      expensesTotal: double.tryParse('${expenses['total']}') ?? 0,
      expensesCount: (expenses['count'] as int?) ?? 0,
      incomeTotal: double.tryParse('${income['total']}') ?? 0,
      incomeCount: (income['count'] as int?) ?? 0,
      profit: ReportProfit.fromJson(
          (j['profit'] as Map).cast<String, dynamic>()),
      outstanding: ReportOutstanding.fromJson(
          (j['outstanding'] as Map).cast<String, dynamic>()),
      paymentBreakdown: ((j['paymentBreakdown'] as List?) ?? [])
          .map((x) =>
              PaymentBreakdown.fromJson((x as Map).cast<String, dynamic>()))
          .toList(),
    );
  }
}

class SalesPoint {
  final DateTime day;
  final double total;
  final int count;
  const SalesPoint(
      {required this.day, required this.total, required this.count});
  factory SalesPoint.fromJson(Map<String, dynamic> j) => SalesPoint(
        day: DateTime.parse(j['day'] as String),
        total: double.tryParse('${j['total']}') ?? 0,
        count: (j['count'] as int?) ?? 0,
      );
}

class TopProduct {
  final String? productId;
  final String? name;
  final String? brand;
  final String? category;
  final double units;
  final double revenue;
  const TopProduct({
    required this.units,
    required this.revenue,
    this.productId,
    this.name,
    this.brand,
    this.category,
  });
  factory TopProduct.fromJson(Map<String, dynamic> j) => TopProduct(
        productId: j['productId'] as String?,
        name: j['name'] as String?,
        brand: j['brand'] as String?,
        category: j['category'] as String?,
        units: double.tryParse('${j['units']}') ?? 0,
        revenue: double.tryParse('${j['revenue']}') ?? 0,
      );
}

class ReportsApi {
  final Dio _dio;
  ReportsApi(this._dio);

  Future<ReportSummary> summary(String period) async {
    final res =
        await _dio.get('/reports/summary', queryParameters: {'period': period});
    return ReportSummary.fromJson(
        (res.data as Map).cast<String, dynamic>());
  }

  Future<List<SalesPoint>> salesByDay(String period) async {
    final res = await _dio.get('/reports/sales-by-day',
        queryParameters: {'period': period});
    return ((res.data['points'] as List?) ?? [])
        .map((x) => SalesPoint.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<List<TopProduct>> topProducts(String period) async {
    final res = await _dio.get('/reports/top-products',
        queryParameters: {'period': period});
    return ((res.data['top'] as List?) ?? [])
        .map((x) => TopProduct.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<List<TopProfitProduct>> topProfitProducts(String period) async {
    final res = await _dio.get('/reports/top-profit-products',
        queryParameters: {'period': period});
    return ((res.data['top'] as List?) ?? [])
        .map((x) =>
            TopProfitProduct.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<DeadStockReport> deadStock({int days = 30}) async {
    final res = await _dio.get('/reports/dead-stock',
        queryParameters: {'days': '$days'});
    return DeadStockReport.fromJson((res.data as Map).cast<String, dynamic>());
  }

  Future<List<HighReturnProduct>> highReturnProducts(String period) async {
    final res = await _dio.get('/reports/high-return-products',
        queryParameters: {'period': period});
    return ((res.data['items'] as List?) ?? [])
        .map((x) =>
            HighReturnProduct.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<List<TopCustomer>> topCustomers(String period) async {
    final res = await _dio.get('/reports/top-customers',
        queryParameters: {'period': period});
    return ((res.data['top'] as List?) ?? [])
        .map((x) =>
            TopCustomer.fromJson((x as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<DailyProfit> dailyProfit({DateTime? date}) async {
    final res = await _dio.get('/reports/daily-profit', queryParameters: {
      if (date != null)
        'date': '${date.year.toString().padLeft(4, '0')}-'
            '${date.month.toString().padLeft(2, '0')}-'
            '${date.day.toString().padLeft(2, '0')}',
    });
    return DailyProfit.fromJson((res.data as Map).cast<String, dynamic>());
  }
}

/// ─── New report DTOs ──────────────────────────────────────────
class TopProfitProduct {
  final String productId;
  final String name;
  final String? brand;
  final String category;
  final double units;
  final double revenue;
  final double cost;
  final double profit;
  final double marginPct;
  const TopProfitProduct({
    required this.productId,
    required this.name,
    required this.category,
    required this.units,
    required this.revenue,
    required this.cost,
    required this.profit,
    required this.marginPct,
    this.brand,
  });
  factory TopProfitProduct.fromJson(Map<String, dynamic> j) =>
      TopProfitProduct(
        productId: j['productId'] as String,
        name: j['name'] as String,
        brand: j['brand'] as String?,
        category: j['category'] as String? ?? 'OTHER',
        units: double.tryParse('${j['units'] ?? 0}') ?? 0,
        revenue: double.tryParse('${j['revenue'] ?? 0}') ?? 0,
        cost: double.tryParse('${j['cost'] ?? 0}') ?? 0,
        profit: double.tryParse('${j['profit'] ?? 0}') ?? 0,
        marginPct: double.tryParse('${j['marginPct'] ?? 0}') ?? 0,
      );
}

class DeadStockItem {
  final String productId;
  final String name;
  final String? brand;
  final String category;
  final double unitPrice;
  final int totalUnits;
  final DateTime? lastSold;
  final int? daysIdle;
  final double inventoryValue;
  const DeadStockItem({
    required this.productId,
    required this.name,
    required this.category,
    required this.unitPrice,
    required this.totalUnits,
    required this.inventoryValue,
    this.brand,
    this.lastSold,
    this.daysIdle,
  });
  factory DeadStockItem.fromJson(Map<String, dynamic> j) => DeadStockItem(
        productId: j['productId'] as String,
        name: j['name'] as String,
        brand: j['brand'] as String?,
        category: j['category'] as String? ?? 'OTHER',
        unitPrice: double.tryParse('${j['unitPrice'] ?? 0}') ?? 0,
        totalUnits: (j['totalUnits'] as num?)?.toInt() ?? 0,
        lastSold: j['lastSold'] != null
            ? DateTime.parse(j['lastSold'] as String)
            : null,
        daysIdle: (j['daysIdle'] as num?)?.toInt(),
        inventoryValue:
            double.tryParse('${j['inventoryValue'] ?? 0}') ?? 0,
      );
}

class DeadStockReport {
  final int days;
  final List<DeadStockItem> items;
  const DeadStockReport({required this.days, required this.items});
  factory DeadStockReport.fromJson(Map<String, dynamic> j) {
    return DeadStockReport(
      days: (j['days'] as num?)?.toInt() ?? 30,
      items: ((j['items'] as List?) ?? [])
          .map((x) =>
              DeadStockItem.fromJson((x as Map).cast<String, dynamic>()))
          .toList(),
    );
  }

  /// Total cash sitting on the shelf gathering dust.
  double get totalLockedValue =>
      items.fold(0.0, (a, i) => a + i.inventoryValue);
}

class HighReturnProduct {
  final String productId;
  final String name;
  final String? brand;
  final String category;
  final double unitsReturned;
  final int returnCount;
  final double refundAmount;
  final double unitsSold;
  final double? returnRatePct;
  const HighReturnProduct({
    required this.productId,
    required this.name,
    required this.category,
    required this.unitsReturned,
    required this.returnCount,
    required this.refundAmount,
    required this.unitsSold,
    this.brand,
    this.returnRatePct,
  });
  factory HighReturnProduct.fromJson(Map<String, dynamic> j) =>
      HighReturnProduct(
        productId: j['productId'] as String,
        name: j['name'] as String,
        brand: j['brand'] as String?,
        category: j['category'] as String? ?? 'OTHER',
        unitsReturned: double.tryParse('${j['unitsReturned'] ?? 0}') ?? 0,
        returnCount: (j['returnCount'] as num?)?.toInt() ?? 0,
        refundAmount: double.tryParse('${j['refundAmount'] ?? 0}') ?? 0,
        unitsSold: double.tryParse('${j['unitsSold'] ?? 0}') ?? 0,
        returnRatePct: j['returnRatePct'] != null
            ? double.tryParse('${j['returnRatePct']}')
            : null,
      );
}

class TopCustomer {
  final String? customerId;
  final String? name;
  final String? phone;
  final double revenue;
  final int bills;
  final double paid;
  final double outstanding;
  final DateTime? lastBill;
  const TopCustomer({
    required this.revenue,
    required this.bills,
    required this.paid,
    required this.outstanding,
    this.customerId,
    this.name,
    this.phone,
    this.lastBill,
  });
  factory TopCustomer.fromJson(Map<String, dynamic> j) => TopCustomer(
        customerId: j['customerId'] as String?,
        name: j['name'] as String?,
        phone: j['phone'] as String?,
        revenue: double.tryParse('${j['revenue'] ?? 0}') ?? 0,
        bills: (j['bills'] as num?)?.toInt() ?? 0,
        paid: double.tryParse('${j['paid'] ?? 0}') ?? 0,
        outstanding: double.tryParse('${j['outstanding'] ?? 0}') ?? 0,
        lastBill: j['lastBill'] != null
            ? DateTime.parse(j['lastBill'] as String)
            : null,
      );
}

class DailyProfit {
  final String date; // YYYY-MM-DD
  final int invoiceCount;
  final double sales;
  final double amountPaid;
  final double cgst;
  final double sgst;
  final double billDiscount;
  final double cogs;
  final double grossProfit;
  final int refundCount;
  final double refunds;
  final int expenseCount;
  final double expenses;
  final double netProfit;
  const DailyProfit({
    required this.date,
    required this.invoiceCount,
    required this.sales,
    required this.amountPaid,
    required this.cgst,
    required this.sgst,
    required this.billDiscount,
    required this.cogs,
    required this.grossProfit,
    required this.refundCount,
    required this.refunds,
    required this.expenseCount,
    required this.expenses,
    required this.netProfit,
  });
  factory DailyProfit.fromJson(Map<String, dynamic> j) => DailyProfit(
        date: j['date'] as String? ?? '',
        invoiceCount: (j['invoiceCount'] as num?)?.toInt() ?? 0,
        sales: double.tryParse('${j['sales'] ?? 0}') ?? 0,
        amountPaid: double.tryParse('${j['amountPaid'] ?? 0}') ?? 0,
        cgst: double.tryParse('${j['cgst'] ?? 0}') ?? 0,
        sgst: double.tryParse('${j['sgst'] ?? 0}') ?? 0,
        billDiscount: double.tryParse('${j['billDiscount'] ?? 0}') ?? 0,
        cogs: double.tryParse('${j['cogs'] ?? 0}') ?? 0,
        grossProfit: double.tryParse('${j['grossProfit'] ?? 0}') ?? 0,
        refundCount: (j['refundCount'] as num?)?.toInt() ?? 0,
        refunds: double.tryParse('${j['refunds'] ?? 0}') ?? 0,
        expenseCount: (j['expenseCount'] as num?)?.toInt() ?? 0,
        expenses: double.tryParse('${j['expenses'] ?? 0}') ?? 0,
        netProfit: double.tryParse('${j['netProfit'] ?? 0}') ?? 0,
      );
}

final reportsApiProvider =
    Provider<ReportsApi>((ref) => ReportsApi(ref.read(dioProvider)));

final reportSummaryProvider =
    FutureProvider.family<ReportSummary, String>((ref, p) async {
  return ref.read(reportsApiProvider).summary(p);
});

final salesByDayProvider =
    FutureProvider.family<List<SalesPoint>, String>((ref, p) async {
  return ref.read(reportsApiProvider).salesByDay(p);
});

final topProductsProvider =
    FutureProvider.family<List<TopProduct>, String>((ref, p) async {
  return ref.read(reportsApiProvider).topProducts(p);
});

final topProfitProductsProvider =
    FutureProvider.family<List<TopProfitProduct>, String>((ref, p) async {
  return ref.read(reportsApiProvider).topProfitProducts(p);
});

final deadStockProvider =
    FutureProvider.family<DeadStockReport, int>((ref, days) async {
  return ref.read(reportsApiProvider).deadStock(days: days);
});

final highReturnProductsProvider =
    FutureProvider.family<List<HighReturnProduct>, String>((ref, p) async {
  return ref.read(reportsApiProvider).highReturnProducts(p);
});

final topCustomersProvider =
    FutureProvider.family<List<TopCustomer>, String>((ref, p) async {
  return ref.read(reportsApiProvider).topCustomers(p);
});

/// Optional date — when null, server returns today's IST profit.
final dailyProfitProvider =
    FutureProvider.family<DailyProfit, DateTime?>((ref, date) async {
  return ref.read(reportsApiProvider).dailyProfit(date: date);
});
