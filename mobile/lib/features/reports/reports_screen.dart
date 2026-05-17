import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import 'reports_api.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});
  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  String _period = '30d';

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final summary = ref.watch(reportSummaryProvider(_period));
    final series = ref.watch(salesByDayProvider(_period));
    final top = ref.watch(topProductsProvider(_period));

    return Container(
      color: palette.bg,
      child: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(reportSummaryProvider(_period));
          ref.invalidate(salesByDayProvider(_period));
          ref.invalidate(topProductsProvider(_period));
        },
        child: ListView(
          padding: const EdgeInsets.all(24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Reports',
                          style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text('Sales, profit and outstanding insights.',
                          style: TextStyle(
                              fontSize: 13, color: palette.muted)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _PeriodSelector(
              selected: _period,
              onChanged: (v) => setState(() => _period = v),
            ),
            const SizedBox(height: 16),
            summary.when(
              loading: () => const _LoadingBlock(),
              error: (e, _) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('$e'),
                ),
              ),
              data: (s) => Column(
                children: [
                  _HeroStats(summary: s),
                  const SizedBox(height: 14),
                  _ProfitCard(summary: s),
                  const SizedBox(height: 14),
                  _TaxCard(summary: s),
                  const SizedBox(height: 14),
                  _OutstandingCard(summary: s),
                  const SizedBox(height: 14),
                  series.when(
                    loading: () => const _LoadingBlock(height: 220),
                    error: (_, _) => const SizedBox.shrink(),
                    data: (pts) =>
                        _SalesChartCard(points: pts, period: _period),
                  ),
                  const SizedBox(height: 14),
                  top.when(
                    loading: () => const _LoadingBlock(height: 180),
                    error: (_, _) => const SizedBox.shrink(),
                    data: (rows) => _TopProductsCard(rows: rows),
                  ),
                  const SizedBox(height: 14),
                  _TopProfitCard(period: _period),
                  const SizedBox(height: 14),
                  _TopCustomersCard(period: _period),
                  const SizedBox(height: 14),
                  _HighReturnsCard(period: _period),
                  const SizedBox(height: 14),
                  const _DeadStockCard(),
                  const SizedBox(height: 14),
                  _PaymentBreakdownCard(summary: s),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadingBlock extends StatelessWidget {
  final double height;
  const _LoadingBlock({this.height = 120});
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: const Center(
        child: CircularProgressIndicator(
            strokeWidth: 2, color: VybixColors.primary),
      ),
    );
  }
}

class _PeriodSelector extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onChanged;
  const _PeriodSelector(
      {required this.selected, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final p in const [
            ('today', 'Today'),
            ('7d', 'Last 7 days'),
            ('30d', 'Last 30 days'),
            ('mtd', 'This month'),
            ('ytd', 'This year'),
          ]) ...[
            ChoiceChip(
              label: Text(p.$2),
              selected: selected == p.$1,
              onSelected: (_) => onChanged(p.$1),
              selectedColor:
                  VybixColors.primary.withValues(alpha: 0.15),
              labelStyle: TextStyle(
                fontWeight: FontWeight.w700,
                color: selected == p.$1
                    ? VybixColors.primary
                    : null,
              ),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }
}

class _HeroStats extends StatelessWidget {
  final ReportSummary summary;
  const _HeroStats({required this.summary});
  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final s = summary.sales;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            VybixColors.primary,
            Color(0xFF7C3AED),
            VybixColors.accent,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: VybixColors.primary.withValues(alpha: 0.3),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth > 640;
        final cells = [
          _cell(Icons.receipt_long, 'Revenue',
              fmt.format(s.total), '${s.invoiceCount} bills'),
          _cell(Icons.check_circle_outline, 'Collected',
              fmt.format(s.paid), ''),
          _cell(Icons.speed, 'Avg bill', fmt.format(s.avgBill),
              ''),
          _cell(Icons.show_chart, 'Net profit',
              fmt.format(summary.profit.net),
              summary.profit.net >= 0 ? 'positive' : 'loss'),
        ];
        if (wide) {
          return Row(
            children: [
              for (int i = 0; i < cells.length; i++) ...[
                Expanded(child: cells[i]),
                if (i < cells.length - 1)
                  Container(
                    width: 1,
                    height: 54,
                    color: Colors.white.withValues(alpha: 0.2),
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                  ),
              ],
            ],
          );
        }
        return Column(
          children: [
            Row(children: [
              Expanded(child: cells[0]),
              Expanded(child: cells[1])
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: cells[2]),
              Expanded(child: cells[3])
            ]),
          ],
        );
      }),
    );
  }

  Widget _cell(IconData icon, String label, String value, String sub) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: Colors.white, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  )),
              const SizedBox(height: 3),
              Text(value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                  overflow: TextOverflow.ellipsis),
              if (sub.isNotEmpty)
                Text(sub,
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 10.5)),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfitCard extends StatelessWidget {
  final ReportSummary summary;
  const _ProfitCard({required this.summary});
  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final s = summary.sales;
    final p = summary.profit;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: const [
              Icon(Icons.insights, size: 16),
              SizedBox(width: 6),
              Text('Profit & Loss',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 10),
            _row(context, 'Revenue (excl tax)', fmt.format(s.subtotal)),
            _row(context, 'Cost of goods sold',
                '- ${fmt.format(p.cogs)}'),
            _row(context, 'Discounts given', '- ${fmt.format(s.discount)}'),
            Divider(color: context.palette.border, height: 14),
            _row(context, 'Gross profit', fmt.format(p.gross), bold: true),
            _row(context, 'Expenses',
                '- ${fmt.format(summary.expensesTotal)}'),
            _row(context, 'Other income', fmt.format(summary.incomeTotal)),
            Divider(color: context.palette.border, height: 14),
            Row(
              children: [
                Text('NET PROFIT',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: context.palette.muted,
                      letterSpacing: 0.5,
                    )),
                const Spacer(),
                Text(fmt.format(p.net),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: p.net >= 0
                          ? const Color(0xFF22C55E)
                          : const Color(0xFFEF4444),
                    )),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, String k, String v, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k,
              style: TextStyle(
                fontSize: bold ? 13 : 12.5,
                color: bold ? null : context.palette.muted,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              )),
          Text(v,
              style: TextStyle(
                  fontSize: bold ? 14 : 13,
                  fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

class _TaxCard extends StatelessWidget {
  final ReportSummary summary;
  const _TaxCard({required this.summary});
  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final s = summary.sales;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: const [
              Icon(Icons.receipt, size: 16),
              SizedBox(width: 6),
              Text('GST collected',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _taxCell(
                      'CGST', fmt.format(s.cgst), const Color(0xFF6366F1)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _taxCell(
                      'SGST', fmt.format(s.sgst), const Color(0xFF06B6D4)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _taxCell(
                      'IGST', fmt.format(s.igst), const Color(0xFF8B5CF6)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _taxCell(
                      'Total',
                      fmt.format(s.tax),
                      const Color(0xFF22C55E),
                      big: true),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _taxCell(String label, String value, Color color,
      {bool big = false}) {
    return Builder(builder: (context) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: color,
                  letterSpacing: 0.4,
                )),
            const SizedBox(height: 4),
            Text(value,
                style: TextStyle(
                  fontSize: big ? 15 : 13.5,
                  fontWeight: FontWeight.w800,
                  color: big
                      ? color
                      : Theme.of(context).colorScheme.onSurface,
                ),
                overflow: TextOverflow.ellipsis),
          ],
        ),
      );
    });
  }
}

class _OutstandingCard extends StatelessWidget {
  final ReportSummary summary;
  const _OutstandingCard({required this.summary});
  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final o = summary.outstanding;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: const [
              Icon(Icons.account_balance_wallet_outlined, size: 16),
              SizedBox(width: 6),
              Text('Outstanding',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 10),
            LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth > 480;
              final a = _box(
                context,
                Icons.people,
                'Customers owe you',
                fmt.format(o.customersOwe),
                '${o.customersWithBalance} with balance',
                const Color(0xFFEF4444),
              );
              final b = _box(
                context,
                Icons.local_shipping,
                'You owe suppliers',
                fmt.format(o.suppliersOwed),
                '',
                const Color(0xFFF59E0B),
              );
              if (wide) {
                return Row(children: [
                  Expanded(child: a),
                  const SizedBox(width: 12),
                  Expanded(child: b),
                ]);
              }
              return Column(children: [
                a,
                const SizedBox(height: 10),
                b,
              ]);
            }),
          ],
        ),
      ),
    );
  }

  Widget _box(BuildContext context, IconData icon, String label, String value,
      String sub, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label,
                    style: TextStyle(
                      fontSize: 11,
                      color: color,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                    )),
                const SizedBox(height: 3),
                Text(value,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                    overflow: TextOverflow.ellipsis),
                if (sub.isNotEmpty)
                  Text(sub,
                      style: TextStyle(
                          fontSize: 10.5,
                          color: context.palette.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SalesChartCard extends StatelessWidget {
  final List<SalesPoint> points;
  final String period;
  const _SalesChartCard({required this.points, required this.period});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    if (points.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Sales over time',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800)),
              const SizedBox(height: 20),
              Center(
                child: Text('No sales in this period.',
                    style: TextStyle(color: palette.muted)),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      );
    }
    final maxY = points.map((e) => e.total).fold<double>(
        0, (a, b) => b > a ? b : a);
    final yMax = (maxY * 1.2).ceilToDouble().clamp(1, double.infinity);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: const [
              Icon(Icons.show_chart, size: 16),
              SizedBox(width: 6),
              Text('Sales over time',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 14),
            SizedBox(
              height: 200,
              child: LineChart(LineChartData(
                minY: 0,
                maxY: yMax.toDouble(),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: yMax / 4,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: palette.border,
                    strokeWidth: 1,
                    dashArray: const [4, 4],
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 42,
                      interval: yMax / 4,
                      getTitlesWidget: (v, _) => Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text(
                          v >= 1000
                              ? '₹${(v / 1000).toStringAsFixed(0)}k'
                              : '₹${v.toInt()}',
                          style: TextStyle(
                              fontSize: 10, color: palette.muted),
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      interval: (points.length / 6).ceilToDouble(),
                      getTitlesWidget: (v, _) {
                        final idx = v.toInt();
                        if (idx < 0 || idx >= points.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            DateFormat('d MMM').format(points[idx].day),
                            style: TextStyle(
                                fontSize: 9.5, color: palette.muted),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    isCurved: true,
                    curveSmoothness: 0.3,
                    color: VybixColors.primary,
                    barWidth: 3,
                    dotData: FlDotData(
                      show: points.length < 15,
                      getDotPainter: (spot, p, bar, i) =>
                          FlDotCirclePainter(
                        radius: 3,
                        color: VybixColors.primary,
                        strokeColor:
                            Theme.of(context).colorScheme.surface,
                        strokeWidth: 2,
                      ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          VybixColors.primary.withValues(alpha: 0.3),
                          VybixColors.primary.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                    spots: [
                      for (int i = 0; i < points.length; i++)
                        FlSpot(i.toDouble(), points[i].total),
                    ],
                  ),
                ],
              )),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopProductsCard extends StatelessWidget {
  final List<TopProduct> rows;
  const _TopProductsCard({required this.rows});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: const [
              Icon(Icons.emoji_events, size: 16),
              SizedBox(width: 6),
              Text('Top products',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 10),
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text('No sales data yet.',
                      style: TextStyle(color: palette.muted)),
                ),
              )
            else
              for (int i = 0; i < rows.length; i++) ...[
                Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: _rank(i).withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Center(
                        child: Text('${i + 1}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: _rank(i),
                            )),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(rows[i].name ?? '—',
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700),
                              overflow: TextOverflow.ellipsis),
                          if (rows[i].brand != null)
                            Text(rows[i].brand!,
                                style: TextStyle(
                                    fontSize: 11, color: palette.muted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(fmt.format(rows[i].revenue),
                            style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800)),
                        Text('${rows[i].units.toStringAsFixed(0)} sold',
                            style: TextStyle(
                                fontSize: 10.5, color: palette.muted)),
                      ],
                    ),
                  ],
                ),
                if (i < rows.length - 1) const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }

  Color _rank(int i) {
    switch (i) {
      case 0:
        return const Color(0xFFF59E0B); // gold
      case 1:
        return const Color(0xFF9CA3AF); // silver
      case 2:
        return const Color(0xFF92400E); // bronze
      default:
        return VybixColors.primary;
    }
  }
}

class _PaymentBreakdownCard extends StatelessWidget {
  final ReportSummary summary;
  const _PaymentBreakdownCard({required this.summary});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹ ');
    final total = summary.paymentBreakdown
        .fold<double>(0, (a, b) => a + b.total);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: const [
              Icon(Icons.payment, size: 16),
              SizedBox(width: 6),
              Text('Payment modes',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 10),
            if (summary.paymentBreakdown.isEmpty || total == 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text('No payments in this period.',
                      style: TextStyle(color: palette.muted)),
                ),
              )
            else
              for (final p in summary.paymentBreakdown) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(_iconFor(p.mode),
                          size: 16, color: _colorFor(p.mode)),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 100,
                        child: Text(p.mode.replaceAll('_', ' '),
                            style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700)),
                      ),
                      Expanded(
                        child: Stack(
                          children: [
                            Container(
                              height: 10,
                              decoration: BoxDecoration(
                                color: palette.surface2,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            FractionallySizedBox(
                              widthFactor: total == 0
                                  ? 0
                                  : (p.total / total).clamp(0.0, 1.0),
                              child: Container(
                                height: 10,
                                decoration: BoxDecoration(
                                  color: _colorFor(p.mode),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 100,
                        child: Text(fmt.format(p.total),
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                ),
              ],
          ],
        ),
      ),
    );
  }

  IconData _iconFor(String m) => switch (m) {
        'CASH' => Icons.payments,
        'UPI' => Icons.qr_code,
        'CARD' => Icons.credit_card,
        'BANK_TRANSFER' => Icons.account_balance,
        'CREDIT' => Icons.schedule,
        'MIXED' => Icons.layers,
        _ => Icons.attach_money,
      };

  Color _colorFor(String m) => switch (m) {
        'CASH' => const Color(0xFF22C55E),
        'UPI' => const Color(0xFF06B6D4),
        'CARD' => const Color(0xFF8B5CF6),
        'BANK_TRANSFER' => const Color(0xFF6366F1),
        'CREDIT' => const Color(0xFFF59E0B),
        'MIXED' => const Color(0xFF9CA3AF),
        _ => VybixColors.primary,
      };
}

/// ─── Top profit products ────────────────────────────────────
class _TopProfitCard extends ConsumerWidget {
  final String period;
  const _TopProfitCard({required this.period});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final async = ref.watch(topProfitProductsProvider(period));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color:
                        const Color(0xFF10B981).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(Icons.trending_up,
                      size: 18, color: Color(0xFF10B981)),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Top profit products',
                      style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Highest gross margin (revenue minus cost) over the period.',
              style: TextStyle(fontSize: 11.5, color: palette.muted),
            ),
            const SizedBox(height: 12),
            async.when(
              loading: () => const _LoadingBlock(height: 80),
              error: (_, _) =>
                  Text('—', style: TextStyle(color: palette.muted)),
              data: (rows) {
                if (rows.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No sales with cost data yet — set "Cost price" '
                      'on products to see profit rankings.',
                      style: TextStyle(
                          fontSize: 12, color: palette.muted),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final r in rows)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.savings_outlined,
                                  size: 15, color: Color(0xFF10B981)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(r.name,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      overflow: TextOverflow.ellipsis),
                                  Text(
                                    '${r.units.toStringAsFixed(0)} units · '
                                    'rev ${fmt.format(r.revenue)} · '
                                    'cost ${fmt.format(r.cost)}',
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: palette.muted),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.end,
                              children: [
                                Text(
                                  fmt.format(r.profit),
                                  style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF10B981)),
                                ),
                                Text(
                                  '${r.marginPct.toStringAsFixed(1)}% margin',
                                  style: TextStyle(
                                      fontSize: 10.5,
                                      color: palette.muted),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// ─── Most valuable customers ────────────────────────────────
class _TopCustomersCard extends ConsumerWidget {
  final String period;
  const _TopCustomersCard({required this.period});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final async = ref.watch(topCustomersProvider(period));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: VybixColors.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(Icons.workspace_premium,
                      size: 18, color: VybixColors.primary),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Most valuable customers',
                      style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Top spenders by total revenue over the period.',
              style: TextStyle(fontSize: 11.5, color: palette.muted),
            ),
            const SizedBox(height: 12),
            async.when(
              loading: () => const _LoadingBlock(height: 80),
              error: (_, _) =>
                  Text('—', style: TextStyle(color: palette.muted)),
              data: (rows) {
                if (rows.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No tracked customer purchases yet — '
                      'attach customers to bills to see this list.',
                      style: TextStyle(
                          fontSize: 12, color: palette.muted),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (var i = 0; i < rows.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 16,
                              backgroundColor: VybixColors.primary
                                  .withValues(alpha: 0.18),
                              child: Text(
                                '${i + 1}',
                                style: const TextStyle(
                                  color: VybixColors.primary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(rows[i].name ?? '—',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                      overflow: TextOverflow.ellipsis),
                                  Text(
                                    _customerSubLine(rows[i], fmt),
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: palette.muted),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              fmt.format(rows[i].revenue),
                              style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: VybixColors.primary),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  String _customerSubLine(TopCustomer c, NumberFormat fmt) {
    final phone = c.phone ?? 'no phone';
    final billsLabel = c.bills == 1 ? '1 bill' : '${c.bills} bills';
    final outstanding = c.outstanding > 0
        ? ' · ${fmt.format(c.outstanding)} outstanding'
        : '';
    return '$phone · $billsLabel$outstanding';
  }
}

/// ─── High return products ───────────────────────────────────
class _HighReturnsCard extends ConsumerWidget {
  final String period;
  const _HighReturnsCard({required this.period});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final async = ref.watch(highReturnProductsProvider(period));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color:
                        const Color(0xFFEF4444).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(Icons.assignment_return_outlined,
                      size: 18, color: Color(0xFFEF4444)),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('High return products',
                      style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Spot defective batches early — lines with the most refunds.',
              style: TextStyle(fontSize: 11.5, color: palette.muted),
            ),
            const SizedBox(height: 12),
            async.when(
              loading: () => const _LoadingBlock(height: 80),
              error: (_, _) =>
                  Text('—', style: TextStyle(color: palette.muted)),
              data: (rows) {
                if (rows.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No returns in this window. ✓',
                      style: TextStyle(
                          fontSize: 12, color: palette.muted),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final r in rows)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF4444)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(
                                  Icons.warning_amber_rounded,
                                  size: 15,
                                  color: Color(0xFFEF4444)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(r.name,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      overflow: TextOverflow.ellipsis),
                                  Text(
                                    _returnSubLine(r),
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: palette.muted),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '−${fmt.format(r.refundAmount)}',
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFFEF4444)),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  String _returnSubLine(HighReturnProduct r) {
    final eventsLabel =
        r.returnCount == 1 ? '1 event' : '${r.returnCount} events';
    final rate = r.returnRatePct == null
        ? ''
        : ' · ${r.returnRatePct!.toStringAsFixed(1)}% of sales';
    return '${r.unitsReturned.toStringAsFixed(0)} returned in '
        '$eventsLabel$rate';
  }
}

/// ─── Dead stock alert ───────────────────────────────────────
class _DeadStockCard extends ConsumerStatefulWidget {
  const _DeadStockCard();
  @override
  ConsumerState<_DeadStockCard> createState() => _DeadStockCardState();
}

class _DeadStockCardState extends ConsumerState<_DeadStockCard> {
  int _days = 30;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final async = ref.watch(deadStockProvider(_days));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(Icons.inventory_2_outlined,
                      size: 18, color: Color(0xFFF59E0B)),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Dead stock alert',
                      style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800)),
                ),
                for (final d in const [30, 60, 90])
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: ChoiceChip(
                      label: Text('$d d',
                          style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800)),
                      selected: _days == d,
                      onSelected: (_) => setState(() => _days = d),
                      selectedColor: const Color(0xFFF59E0B)
                          .withValues(alpha: 0.18),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Active products with stock on hand but no sales in the chosen window.',
              style: TextStyle(fontSize: 11.5, color: palette.muted),
            ),
            const SizedBox(height: 12),
            async.when(
              loading: () => const _LoadingBlock(height: 80),
              error: (_, _) =>
                  Text('—', style: TextStyle(color: palette.muted)),
              data: (report) {
                if (report.items.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No dead stock in the last ${report.days} days. ✓',
                      style: TextStyle(
                          fontSize: 12, color: palette.muted),
                    ),
                  );
                }
                final more = report.items.length > 15
                    ? report.items.length - 15
                    : 0;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding:
                          const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B)
                            .withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: const Color(0xFFF59E0B)
                                .withValues(alpha: 0.32)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.payments_outlined,
                              size: 16, color: Color(0xFFF59E0B)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _deadStockSummary(report, fmt),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFF59E0B),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final i in report.items.take(15))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: const Color(0xFFF59E0B)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: const Icon(Icons.hourglass_bottom,
                                  size: 14, color: Color(0xFFF59E0B)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(i.name,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      overflow: TextOverflow.ellipsis),
                                  Text(
                                    _idleLabel(i),
                                    style: TextStyle(
                                        fontSize: 10.5,
                                        color: palette.muted),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              fmt.format(i.inventoryValue),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFF59E0B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (more > 0) ...[
                      const SizedBox(height: 6),
                      Text('… and $more more.',
                          style: TextStyle(
                              fontSize: 11, color: palette.muted)),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  String _deadStockSummary(DeadStockReport r, NumberFormat fmt) {
    final n = r.items.length;
    final word = n == 1 ? 'product' : 'products';
    return '$n $word idle. ${fmt.format(r.totalLockedValue)} locked up.';
  }

  String _idleLabel(DeadStockItem i) {
    if (i.daysIdle == null) return '${i.totalUnits} units · never sold';
    return '${i.totalUnits} units · ${i.daysIdle} days idle';
  }
}
