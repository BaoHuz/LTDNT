import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/responsive.dart';
import '../models/models.dart';
import '../repositories/repositories.dart';
import 'dashboard_page.dart';

class ReportPage extends StatefulWidget {
  const ReportPage({super.key});

  @override
  ReportPageState createState() => ReportPageState();
}

class ReportPageState extends State<ReportPage>
    with SingleTickerProviderStateMixin {
  DateTime _month = DateTime.now();
  String _period = 'month';
  MonthlyReport? _report;
  List<MonthlyTrend> _trends = [];
  bool _loading = true;
  String? _error;

  String _compareMode = 'month';
  late DateTime _compareA = DateTime(DateTime.now().year, DateTime.now().month - 1, 1);
  late DateTime _compareB = DateTime(DateTime.now().year, DateTime.now().month, 1);
  MonthlyReport? _compareReportA;
  MonthlyReport? _compareReportB;
  bool _loadingCompare = false;

  final List<Color> _palette = const [
    Color(0xFF2E7D32),
    Color(0xFF1976D2),
    Color(0xFFE65100),
    Color(0xFF8E24AA),
    Color(0xFF00897B),
    Color(0xFFD81B60),
    Color(0xFF3949AB),
    Color(0xFFFBC02D),
    Color(0xFF5D4037),
    Color(0xFF546E7A),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        FinanceRepository.monthlyReport(_month, period: _period),
        FinanceRepository.trend(months: 6),
        FinanceRepository.monthlyReport(_compareA, period: _compareMode),
        FinanceRepository.monthlyReport(_compareB, period: _compareMode),
      ]);
      if (mounted) {
        setState(() {
          _report = results[0] as MonthlyReport;
          _trends = results[1] as List<MonthlyTrend>;
          _compareReportA = results[2] as MonthlyReport;
          _compareReportB = results[3] as MonthlyReport;
          _error = null;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadComparisonOnly() async {
    setState(() => _loadingCompare = true);
    try {
      final results = await Future.wait([
        FinanceRepository.monthlyReport(_compareA, period: _compareMode),
        FinanceRepository.monthlyReport(_compareB, period: _compareMode),
      ]);
      if (mounted) {
        setState(() {
          _compareReportA = results[0];
          _compareReportB = results[1];
          _loadingCompare = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingCompare = false);
    }
  }

  Future<void> refresh() => _load();

  void _changeMonth(int offset) {
    DateTime next;
    if (_period == 'day') {
      next = _month.add(Duration(days: offset));
    } else if (_period == 'year') {
      next = DateTime(_month.year + offset, _month.month, _month.day);
    } else {
      next = DateTime(_month.year, _month.month + offset, 1);
    }
    if (next.isAfter(DateTime.now().add(const Duration(days: 1)))) return;
    setState(() => _month = next);
    _load();
  }

  String _periodTitle() {
    if (_period == 'day') {
      return 'Ngày ${_month.day.toString().padLeft(2, '0')}/${_month.month.toString().padLeft(2, '0')}/${_month.year}';
    }
    if (_period == 'year') {
      return 'Năm ${_month.year}';
    }
    return 'Tháng ${_month.month.toString().padLeft(2, '0')}/${_month.year}';
  }

  Future<void> _saveExportFile(String type) async {
    final report = _report;
    if (report == null) return;
    final tag = '${_month.year}_${_month.month.toString().padLeft(2, '0')}';
    try {
      String fileName;
      String content;
      if (type == 'excel') {
        fileName = 'BaoCao_ThuChi_$tag.csv';
        final sb = StringBuffer('\uFEFF');
        sb.writeln('BÁO CÁO TÀI CHÍNH CÁ NHÂN - ${_periodTitle().toUpperCase()}');
        sb.writeln('Chỉ tiêu,Số tiền (VND)');
        sb.writeln('Tổng thu nhập,${report.totalIncome.toStringAsFixed(0)}');
        sb.writeln('Tổng chi tiêu,${report.totalExpense.toStringAsFixed(0)}');
        sb.writeln('Số dư (Thu - Chi),${report.net.toStringAsFixed(0)}');
        sb.writeln('');
        sb.writeln('CHI TIẾT CHI TIÊU THEO DANH MỤC');
        sb.writeln('Danh mục,Số tiền (VND),Tỷ lệ (%)');
        for (final cat in report.expenseByCategory) {
          final name = (cat['categoryName'] ?? '').toString().replaceAll(',', ' ');
          final amt = (cat['amount'] as num? ?? 0).toDouble();
          final pct = report.totalExpense <= 0 ? 0.0 : (amt / report.totalExpense * 100);
          sb.writeln('$name,${amt.toStringAsFixed(0)},${pct.toStringAsFixed(1)}%');
        }
        content = sb.toString();
      } else {
        fileName = 'BaoCao_ThuChi_$tag.html';
        final rows = report.expenseByCategory.map((cat) {
          final name = cat['categoryName'] ?? '';
          final amt = (cat['amount'] as num? ?? 0).toDouble();
          final pct = report.totalExpense <= 0 ? 0.0 : (amt / report.totalExpense * 100);
          return '<tr><td>$name</td><td>${moneyFormat.format(amt)}</td><td>${pct.toStringAsFixed(1)}%</td></tr>';
        }).join();
        content = '''
<!DOCTYPE html>
<html lang="vi">
<head>
<meta charset="UTF-8">
<title>Báo cáo Tài chính - ${_periodTitle()}</title>
<style>
  body { font-family: Arial, sans-serif; padding: 24px; color: #222; }
  h1 { color: #1B5E20; }
  table { width: 100%; border-collapse: collapse; margin-top: 16px; }
  th, td { border: 1px solid #ccc; padding: 10px; text-align: left; }
  th { background-color: #E8F5E9; color: #1B5E20; }
</style>
</head>
<body>
  <h1>Báo cáo Thu Chi - ${_periodTitle()}</h1>
  <p><b>Tổng thu nhập:</b> ${moneyFormat.format(report.totalIncome)}</p>
  <p><b>Tổng chi tiêu:</b> ${moneyFormat.format(report.totalExpense)}</p>
  <p><b>Số dư (Thu - Chi):</b> ${moneyFormat.format(report.net)}</p>
  <h2>Chi tiết chi tiêu theo danh mục</h2>
  <table>
    <thead><tr><th>Danh mục</th><th>Số tiền</th><th>Tỷ lệ</th></tr></thead>
    <tbody>$rows</tbody>
  </table>
</body>
</html>
''';
      }

      String savedPath = fileName;
      if (!kIsWeb) {
        final file = File('${Directory.current.path}${Platform.pathSeparator}$fileName');
        await file.writeAsString(content, encoding: utf8);
        savedPath = file.path;
      }
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã xuất file: $savedPath')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi xuất báo cáo: $e'), backgroundColor: Colors.red),
      );
    }
  }

  void _exportReport() {
    final report = _report;
    if (report == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.summarize, color: Color(0xFF1B5E20), size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Báo cáo Thu Chi (${_periodTitle()})',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 12),
                _summaryRow('Tổng thu nhập', moneyFormat.format(report.totalIncome), Colors.green),
                _summaryRow('Tổng chi tiêu', moneyFormat.format(report.totalExpense), Colors.red),
                _summaryRow('Số dư (Thu - Chi)', moneyFormat.format(report.net), report.net >= 0 ? Colors.green : Colors.red),
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 16),
                Text(
                  'Tỷ lệ tiết kiệm: ${report.totalIncome <= 0 ? "0%" : "${((report.net / report.totalIncome) * 100).clamp(-100, 100).toStringAsFixed(1)}%"}',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => _saveExportFile('excel'),
                  icon: const Icon(Icons.table_view),
                  label: const Text('Xuất file Excel (.CSV UTF-8)'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => _saveExportFile('pdf'),
                  icon: const Icon(Icons.picture_as_pdf, color: Color(0xFF1B5E20)),
                  label: const Text('Xuất bản in PDF/HTML (.HTML)'),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _summaryRow(String title, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, color: Colors.black87),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    return Scaffold(
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : (_error != null || report == null)
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Lỗi: ${_error ?? "Không thể tải báo cáo"}', style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 8),
                      FilledButton(onPressed: _load, child: const Text('Thử lại')),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ResponsiveContainer(
                    maxWidth: 1150,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: ListView(
                      padding: EdgeInsets.zero,
                      children: [
                        _buildPeriodControls(context),
                        const SizedBox(height: 14),
                        _buildSummaryBanner(report),
                        const SizedBox(height: 16),
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(double.infinity, 48),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                side: const BorderSide(color: Color(0xFF1B5E20)),
                              ),
                              onPressed: _exportReport,
                              icon: const Icon(Icons.picture_as_pdf, color: Color(0xFF1B5E20)),
                              label: const Text(
                                'Xem tóm tắt & Xuất báo cáo',
                                style: TextStyle(color: Color(0xFF1B5E20), fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),

                        LayoutBuilder(
                          builder: (context, constraints) {
                            final isWide = constraints.maxWidth >= 900;
                            if (isWide) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [

                                  Expanded(
                                    flex: 5,
                                    child: _buildPieChartCard(report),
                                  ),
                                  const SizedBox(width: 18),
                                  Expanded(
                                    flex: 6,
                                    child: _buildTrendBarCard(),
                                  ),
                                ],
                              );
                            }


                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildPieChartCard(report),
                                const SizedBox(height: 20),
                                _buildTrendBarCard(),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 24),
                        _buildTwoPeriodComparisonSection(context),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _buildPeriodControls(BuildContext context) {
    final isCompact = MediaQuery.sizeOf(context).width < 390;
    return Column(
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SegmentedButton<String>(
                showSelectedIcon: !isCompact,
                style: SegmentedButton.styleFrom(
                  visualDensity: isCompact ? VisualDensity.compact : VisualDensity.standard,
                  padding: EdgeInsets.symmetric(horizontal: isCompact ? 10 : 14),
                ),
                segments: const [
                  ButtonSegment(value: 'day', label: Text('Theo Ngày'), icon: Icon(Icons.today, size: 16)),
                  ButtonSegment(value: 'month', label: Text('Theo Tháng'), icon: Icon(Icons.calendar_view_month, size: 16)),
                  ButtonSegment(value: 'year', label: Text('Theo Năm'), icon: Icon(Icons.event_note, size: 16)),
                ],
                selected: {_period},
                onSelectionChanged: (v) {
                  setState(() => _period = v.first);
                  _load();
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton.filledTonal(
              tooltip: 'Kỳ trước',
              onPressed: () => _changeMonth(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _month,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now(),
                    initialDatePickerMode: _period == 'year'
                        ? DatePickerMode.year
                        : DatePickerMode.day,
                  );
                  if (picked != null) {
                    setState(() => _month = picked);
                    _load();
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.calendar_month, color: Color(0xFF1B5E20), size: 20),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _periodTitle(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filledTonal(
              tooltip: 'Kỳ sau',
              onPressed: () => _changeMonth(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSummaryBanner(MonthlyReport report) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1B5E20), Color(0xFF2E7D32)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1B5E20).withValues(alpha: 0.25),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Số dư (${_periodTitle()}) = Tổng thu - Tổng chi',
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 4),
          FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text(
              moneyFormat.format(report.net),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.arrow_downward, color: Colors.greenAccent, size: 16),
                          SizedBox(width: 4),
                          Text('Tổng thu', style: TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: Text(
                          moneyFormat.format(report.totalIncome),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.arrow_upward, color: Colors.orangeAccent, size: 16),
                          SizedBox(width: 4),
                          Text('Tổng chi', style: TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: Text(
                          moneyFormat.format(report.totalExpense),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPieChartCard(MonthlyReport report) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Biểu đồ tròn chi tiêu theo danh mục',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (report.expenseByCategory.isEmpty)
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: Text('Không có chi tiêu trong kỳ này')),
            ),
          )
        else
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  SizedBox(
                    height: 190,
                    child: CustomPaint(
                      size: const Size(190, 190),
                      painter: _CategoryPieChartPainter(
                        items: report.expenseByCategory,
                        total: report.totalExpense,
                        palette: _palette,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ...report.expenseByCategory.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final cat = entry.value;
                    final name = cat['categoryName'] ?? '';
                    final amt = (cat['amount'] as num? ?? 0).toDouble();
                    final pct = report.totalExpense <= 0
                        ? 0.0
                        : (amt / report.totalExpense * 100);
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: _palette[idx % _palette.length],
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(name, style: const TextStyle(fontWeight: FontWeight.w500)),
                          ),
                          Text(
                            '${pct.toStringAsFixed(1)}%',
                            style: const TextStyle(color: Colors.grey, fontSize: 13),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            moneyFormat.format(amt),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTrendBarCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Biểu đồ cột thu chi theo thời gian (6 tháng)',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Card(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(width: 12, height: 12, decoration: BoxDecoration(color: Colors.green, borderRadius: BorderRadius.circular(3))),
                        const SizedBox(width: 6),
                        const Text('Thu nhập', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(width: 12, height: 12, decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(3))),
                        const SizedBox(width: 6),
                        const Text('Chi tiêu', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_trends.isEmpty)
                  const Center(child: Padding(padding: EdgeInsets.all(16), child: Text('Chưa có dữ liệu xu hướng')))
                else ...[
                  SizedBox(
                    height: 180,
                    child: Builder(
                      builder: (context) {
                        final maxVal = _trends.fold<double>(
                          1.0,
                          (m, item) => math.max(m, math.max(item.income, item.expense)),
                        );
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: _trends.map((t) {
                            final incHeight = ((t.income / maxVal).clamp(0.0, 1.0) * 130).clamp(4.0, 130.0);
                            final expHeight = ((t.expense / maxVal).clamp(0.0, 1.0) * 130).clamp(4.0, 130.0);
                            return Flexible(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Tooltip(
                                        message: 'Thu: ${moneyFormat.format(t.income)}',
                                        child: Container(
                                          width: 12,
                                          height: t.income > 0 ? incHeight : 4,
                                          decoration: BoxDecoration(
                                            color: Colors.green,
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Tooltip(
                                        message: 'Chi: ${moneyFormat.format(t.expense)}',
                                        child: Container(
                                          width: 12,
                                          height: t.expense > 0 ? expHeight : 4,
                                          decoration: BoxDecoration(
                                            color: Colors.red,
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'T${t.month.month}/${t.month.year % 100}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        );
                      },
                    ),
                  ),
                  const Divider(height: 24),
                  const Text(
                    'So sánh chi tiết giữa các tháng',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  ..._trends.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final t = entry.value;
                    final prev = idx > 0 ? _trends[idx - 1] : null;
                    String diffText = '';
                    if (prev != null) {
                      final expDiff = t.expense - prev.expense;
                      final sign = expDiff >= 0 ? '+' : '';
                      diffText = ' • So với T${prev.month.month}: Chi $sign${moneyFormat.format(expDiff)}';
                    }
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Tháng ${t.month.month}/${t.month.year}$diffText',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              '+${moneyFormat.format(t.income)} / -${moneyFormat.format(t.expense)}',
                              textAlign: TextAlign.right,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _formatCompareLabel(DateTime dt) {
    if (_compareMode == 'year') {
      return 'Năm ${dt.year}';
    }
    return 'Tháng ${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  Future<void> _pickComparePeriod(bool isFirst) async {
    final current = isFirst ? _compareA : _compareB;
    final now = DateTime.now();
    int selectedYear = current.year;
    int selectedMonth = current.month;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text(
            _compareMode == 'year'
                ? 'Chọn năm (${isFirst ? "Kỳ 1" : "Kỳ 2"})'
                : 'Chọn tháng/năm (${isFirst ? "Kỳ 1" : "Kỳ 2"})',
          ),
          content: SingleChildScrollView(
            child: Row(
              children: [
                if (_compareMode == 'month') ...[
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: selectedMonth,
                      decoration: const InputDecoration(labelText: 'Tháng'),
                      items: List.generate(
                        12,
                        (i) => DropdownMenuItem(
                          value: i + 1,
                          child: Text('Tháng ${i + 1}'),
                        ),
                      ),
                      onChanged: (v) {
                        if (v != null) setDialog(() => selectedMonth = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: selectedYear,
                    decoration: const InputDecoration(labelText: 'Năm'),
                    items: List.generate(10, (i) {
                      final y = now.year - 7 + i;
                      return DropdownMenuItem(
                        value: y,
                        child: Text('Năm $y'),
                      );
                    }),
                    onChanged: (v) {
                      if (v != null) setDialog(() => selectedYear = v);
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Áp dụng'),
            ),
          ],
        ),
      ),
    );

    if (ok != true || !mounted) return;
    setState(() {
      final picked = _compareMode == 'year'
          ? DateTime(selectedYear, 1, 1)
          : DateTime(selectedYear, selectedMonth, 1);
      if (isFirst) {
        _compareA = picked;
      } else {
        _compareB = picked;
      }
    });
    await _loadComparisonOnly();
  }

  void _shiftComparePeriod(bool isFirst, int offset) {
    setState(() {
      final cur = isFirst ? _compareA : _compareB;
      final next = _compareMode == 'year'
          ? DateTime(cur.year + offset, 1, 1)
          : DateTime(cur.year, cur.month + offset, 1);
      if (isFirst) {
        _compareA = next;
      } else {
        _compareB = next;
      }
    });
    _loadComparisonOnly();
  }

  Widget _buildTwoPeriodComparisonSection(BuildContext context) {
    final repA = _compareReportA ??
        const MonthlyReport(
          totalIncome: 0,
          totalExpense: 0,
          incomeByCategory: [],
          expenseByCategory: [],
          dailyBreakdown: [],
        );
    final repB = _compareReportB ??
        const MonthlyReport(
          totalIncome: 0,
          totalExpense: 0,
          incomeByCategory: [],
          expenseByCategory: [],
          dailyBreakdown: [],
        );

    final labelA = _formatCompareLabel(_compareA);
    final labelB = _formatCompareLabel(_compareB);

    final expDiff = repB.totalExpense - repA.totalExpense;
    final expPct = repA.totalExpense <= 0
        ? (repB.totalExpense > 0 ? 100.0 : 0.0)
        : (expDiff / repA.totalExpense * 100);

    final incDiff = repB.totalIncome - repA.totalIncome;
    final incPct = repA.totalIncome <= 0
        ? (repB.totalIncome > 0 ? 100.0 : 0.0)
        : (incDiff / repA.totalIncome * 100);

    final netDiff = repB.net - repA.net;


    final catMapA = <String, double>{};
    for (final c in repA.expenseByCategory) {
      final name = (c['categoryName'] ?? 'Khác').toString();
      catMapA[name] = (catMapA[name] ?? 0) + (c['amount'] as num? ?? 0).toDouble();
    }
    final catMapB = <String, double>{};
    for (final c in repB.expenseByCategory) {
      final name = (c['categoryName'] ?? 'Khác').toString();
      catMapB[name] = (catMapB[name] ?? 0) + (c['amount'] as num? ?? 0).toDouble();
    }
    final allCatNames = <String>{...catMapA.keys, ...catMapB.keys}.toList()
      ..sort((a, b) {
        final maxA = math.max(catMapA[a] ?? 0, catMapB[a] ?? 0);
        final maxB = math.max(catMapA[b] ?? 0, catMapB[b] ?? 0);
        return maxB.compareTo(maxA);
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'So sánh chi tiêu giữa 2 Tháng / 2 Năm',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ),
            if (_loadingCompare)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Card(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: SegmentedButton<String>(
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: const [
                      ButtonSegment(
                        value: 'month',
                        icon: Icon(Icons.calendar_view_month, size: 16),
                        label: Text('So sánh 2 Tháng'),
                      ),
                      ButtonSegment(
                        value: 'year',
                        icon: Icon(Icons.event_note, size: 16),
                        label: Text('So sánh 2 Năm'),
                      ),
                    ],
                    selected: {_compareMode},
                    onSelectionChanged: (v) {
                      final mode = v.first;
                      if (mode == _compareMode) return;
                      final now = DateTime.now();
                      setState(() {
                        _compareMode = mode;
                        if (mode == 'year') {
                          _compareA = DateTime(now.year - 1, 1, 1);
                          _compareB = DateTime(now.year, 1, 1);
                        } else {
                          _compareA = DateTime(now.year, now.month - 1, 1);
                          _compareB = DateTime(now.year, now.month, 1);
                        }
                      });
                      _loadComparisonOnly();
                    },
                  ),
                ),
                const SizedBox(height: 14),


                LayoutBuilder(
                  builder: (context, constraints) {
                    final selectorA = _buildPeriodSelectorBox(
                      title: 'Kỳ 1 (Mốc gốc)',
                      label: labelA,
                      color: Colors.blueGrey.shade700,
                      onPrev: () => _shiftComparePeriod(true, -1),
                      onNext: () => _shiftComparePeriod(true, 1),
                      onTap: () => _pickComparePeriod(true),
                    );
                    final selectorB = _buildPeriodSelectorBox(
                      title: 'Kỳ 2 (Kỳ đối chiếu)',
                      label: labelB,
                      color: const Color(0xFF1B5E20),
                      onPrev: () => _shiftComparePeriod(false, -1),
                      onNext: () => _shiftComparePeriod(false, 1),
                      onTap: () => _pickComparePeriod(false),
                    );

                    if (constraints.maxWidth < 340) {
                      return Column(
                        children: [
                          selectorA,
                          const SizedBox(height: 8),
                          selectorB,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: selectorA),
                        const SizedBox(width: 10),
                        Expanded(child: selectorB),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),

                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: (expDiff > 0 ? Colors.red : Colors.green)
                        .withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: (expDiff > 0 ? Colors.red : Colors.green)
                          .withValues(alpha: 0.25),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            expDiff > 0
                                ? Icons.trending_up
                                : (expDiff < 0 ? Icons.trending_down : Icons.trending_flat),
                            color: expDiff > 0
                                ? Colors.red.shade700
                                : Colors.green.shade700,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              expDiff > 0
                                  ? 'Chi tiêu $labelB TĂNG ${moneyFormat.format(expDiff)} (+${expPct.toStringAsFixed(1)}%) so với $labelA'
                                  : expDiff < 0
                                      ? 'Chi tiêu $labelB GIẢM ${moneyFormat.format(expDiff.abs())} (${expPct.toStringAsFixed(1)}%) so với $labelA'
                                      : 'Chi tiêu $labelB KHÔNG ĐỔI so với $labelA',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: expDiff > 0
                                    ? Colors.red.shade800
                                    : Colors.green.shade800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 18),
                      _buildCompareMetricRow(
                        label: 'Tổng chi tiêu',
                        valA: repA.totalExpense,
                        valB: repB.totalExpense,
                        diff: expDiff,
                        pct: expPct,
                        invertGood: true,
                      ),
                      const SizedBox(height: 8),
                      _buildCompareMetricRow(
                        label: 'Tổng thu nhập',
                        valA: repA.totalIncome,
                        valB: repB.totalIncome,
                        diff: incDiff,
                        pct: incPct,
                        invertGood: false,
                      ),
                      const SizedBox(height: 8),
                      _buildCompareMetricRow(
                        label: 'Số dư (Thu - Chi)',
                        valA: repA.net,
                        valB: repB.net,
                        diff: netDiff,
                        pct: null,
                        invertGood: false,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),
                const Text(
                  'So sánh chi tiêu theo từng danh mục',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 8),
                if (allCatNames.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(
                      child: Text(
                        'Chưa có dữ liệu chi tiêu ở cả 2 kỳ được chọn.',
                        style: TextStyle(color: Colors.black54),
                      ),
                    ),
                  )
                else
                  ...allCatNames.map((catName) {
                    final amtA = catMapA[catName] ?? 0;
                    final amtB = catMapB[catName] ?? 0;
                    final diff = amtB - amtA;
                    final maxCat = math.max(1.0, math.max(amtA, amtB));
                    final pctChange = amtA <= 0
                        ? (amtB > 0 ? 100.0 : 0.0)
                        : (diff / amtA * 100);
                    final diffColor = diff > 0
                        ? Colors.red.shade700
                        : (diff < 0 ? Colors.green.shade700 : Colors.grey.shade700);

                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7F9F6),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE8ECE5)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  catName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: diffColor.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  diff == 0
                                      ? 'Không đổi'
                                      : '${diff > 0 ? "+" : ""}${moneyFormat.format(diff)} (${diff > 0 ? "+" : ""}${pctChange.toStringAsFixed(0)}%)',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: diffColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              SizedBox(
                                width: 85,
                                child: Text(
                                  labelA,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.black54,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: (amtA / maxCat).clamp(0.0, 1.0),
                                    minHeight: 7,
                                    color: Colors.blueGrey.shade400,
                                    backgroundColor: Colors.grey.shade200,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 92,
                                child: Text(
                                  moneyFormat.format(amtA),
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              SizedBox(
                                width: 85,
                                child: Text(
                                  labelB,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF1B5E20),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: (amtB / maxCat).clamp(0.0, 1.0),
                                    minHeight: 7,
                                    color: diff > 0
                                        ? Colors.red.shade600
                                        : const Color(0xFF1B5E20),
                                    backgroundColor: Colors.grey.shade200,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 92,
                                child: Text(
                                  moneyFormat.format(amtB),
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: diff > 0
                                        ? Colors.red.shade700
                                        : const Color(0xFF1B5E20),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPeriodSelectorBox({
    required String title,
    required String label,
    required Color color,
    required VoidCallback onPrev,
    required VoidCallback onNext,
    required VoidCallback onTap,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                padding: EdgeInsets.zero,
                onPressed: onPrev,
                icon: Icon(Icons.chevron_left, size: 18, color: color),
              ),
              Expanded(
                child: InkWell(
                  onTap: onTap,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: color,
                          ),
                        ),
                      ),
                      Icon(Icons.arrow_drop_down, size: 16, color: color),
                    ],
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                padding: EdgeInsets.zero,
                onPressed: onNext,
                icon: Icon(Icons.chevron_right, size: 18, color: color),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompareMetricRow({
    required String label,
    required double valA,
    required double valB,
    required double diff,
    required double? pct,
    required bool invertGood,
  }) {
    final isPositiveDiff = diff > 0;
    final diffColor = diff == 0
        ? Colors.grey.shade700
        : (invertGood
            ? (isPositiveDiff ? Colors.red.shade700 : Colors.green.shade700)
            : (isPositiveDiff ? Colors.green.shade700 : Colors.red.shade700));

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          flex: 4,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(
          flex: 5,
          child: Text(
            '${moneyFormat.format(valA)} → ${moneyFormat.format(valB)}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Colors.black87),
          ),
        ),
        Expanded(
          flex: 4,
          child: Text(
            diff == 0
                ? '0 ₫'
                : '${diff > 0 ? "+" : ""}${moneyFormat.format(diff)}${pct != null ? " (${diff > 0 ? "+" : ""}${pct.toStringAsFixed(0)}%)" : ""}',
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: diffColor,
            ),
          ),
        ),
      ],
    );
  }
}

class _CategoryPieChartPainter extends CustomPainter {
  final List<Map<String, dynamic>> items;
  final double total;
  final List<Color> palette;

  const _CategoryPieChartPainter({
    required this.items,
    required this.total,
    required this.palette,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 8;
    final rect = Rect.fromCircle(center: center, radius: radius);

    if (total <= 0 || items.isEmpty) {
      final paint = Paint()
        ..color = Colors.grey.shade300
        ..style = PaintingStyle.stroke
        ..strokeWidth = 28;
      canvas.drawCircle(center, radius - 14, paint);
      return;
    }

    var startAngle = -math.pi / 2;
    for (var i = 0; i < items.length; i++) {
      final amt = (items[i]['amount'] as num? ?? 0).toDouble();
      if (amt <= 0) continue;
      final sweepAngle = (amt / total) * 2 * math.pi;
      final paint = Paint()
        ..color = palette[i % palette.length]
        ..style = PaintingStyle.fill;
      canvas.drawArc(rect, startAngle, sweepAngle, true, paint);
      startAngle += sweepAngle;
    }

    final holePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius * 0.52, holePaint);
  }

  @override
  bool shouldRepaint(covariant _CategoryPieChartPainter oldDelegate) =>
      oldDelegate.total != total || oldDelegate.items != items;
}

