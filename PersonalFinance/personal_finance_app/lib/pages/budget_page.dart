import 'package:flutter/material.dart';

import '../core/responsive.dart';
import '../models/models.dart';
import '../repositories/repositories.dart';
import 'dashboard_page.dart';

class BudgetPage extends StatefulWidget {
  const BudgetPage({super.key});
  @override
  BudgetPageState createState() => BudgetPageState();
}

class BudgetPageState extends State<BudgetPage> {
  List<Budget> _items = [];
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final v = await FinanceRepository.budgets(_month);
      if (mounted) {
        setState(() {
          _items = v;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> refresh() => _load();

  void _changeMonth(int offset) {
    final nextMonth = DateTime(_month.year, _month.month + offset);
    final currentMonth = DateTime(DateTime.now().year, DateTime.now().month);
    if (nextMonth.isAfter(currentMonth)) return;
    setState(() => _month = nextMonth);
    _load();
  }

  Future<void> _edit([Budget? item]) async {
    final categories = await FinanceRepository.categories(
      type: TransactionType.expense,
    );
    if (!mounted) return;
    int? categoryId = item?.categoryId;
    final amount = TextEditingController(
      text: item?.limit.toStringAsFixed(0) ?? '',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text(item == null ? 'Đặt ngân sách chi tiêu' : 'Sửa hạn mức ngân sách'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<int?>(
                    isExpanded: true,
                    initialValue: categoryId,
                    decoration: const InputDecoration(labelText: 'Phạm vi ngân sách'),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text(
                          '★ Tổng ngân sách tháng (Tất cả)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ...categories.map(
                        (e) => DropdownMenuItem<int?>(
                          value: e.id,
                          child: Text(
                            e.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (v) => setDialog(() => categoryId = v),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amount,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Hạn mức chi tiêu tháng',
                      suffixText: 'VND',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) {
      amount.dispose();
      return;
    }
    if (ok != true) {
      amount.dispose();
      return;
    }
    final limit = double.tryParse(amount.text.replaceAll(',', '').replaceAll('.', ''));
    if (limit == null || limit <= 0) {
      amount.dispose();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Hạn mức phải lớn hơn 0.')),
      );
      return;
    }
    await FinanceRepository.saveBudget(
      Budget(id: 0, categoryId: categoryId, monthStart: _month, limit: limit),
    );
    await _load();
  }

  Future<void> _deleteBudget(Budget budget) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa ngân sách?'),
        content: Text('Bạn có chắc muốn xóa ngân sách cho "${budget.categoryName}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await FinanceRepository.deleteBudget(budget.id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ResponsiveContainer(
                maxWidth: 1100,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton.filledTonal(
                          tooltip: 'Tháng trước',
                          onPressed: () => _changeMonth(-1),
                          icon: const Icon(Icons.chevron_left),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.savings, color: Color(0xFF1B5E20), size: 20),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Ngân sách Tháng ${_month.month.toString().padLeft(2, '0')}/${_month.year}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton.filledTonal(
                          tooltip: 'Tháng sau',
                          onPressed: () => _changeMonth(1),
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    if (_items.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 100),
                        child: Center(
                          child: Column(
                            children: [
                              Icon(Icons.savings_outlined, size: 64, color: Colors.grey),
                              SizedBox(height: 12),
                              Text(
                                'Chưa đặt ngân sách cho tháng này.\nBấm nút bên dưới để tạo ngân sách cảnh báo.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.black54),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isWide = constraints.maxWidth >= 720;
                          if (isWide) {
                            return Wrap(
                              spacing: 14,
                              runSpacing: 10,
                              children: _items.map((b) {
                                return SizedBox(
                                  width: (constraints.maxWidth - 14) / 2,
                                  child: _buildBudgetCard(b),
                                );
                              }).toList(),
                            );
                          }
                          return Column(
                            children: _items.map(_buildBudgetCard).toList(),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_budget',
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        onPressed: _edit,
        icon: const Icon(Icons.add),
        label: const Text('Thêm ngân sách'),
      ),
    );
  }

  Widget _buildBudgetCard(Budget b) {
    final p = b.percent.clamp(0.0, 1.0);
    final isOver = b.spent > b.limit;
    final isExact = b.spent == b.limit && b.limit > 0;
    final isNear = b.percent >= 0.8 && !isOver && !isExact;
    final statusColor = isOver
        ? Colors.red
        : (isExact
            ? Colors.deepOrange
            : (isNear ? Colors.orange : Colors.green));

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isOver
              ? Colors.red.shade300
              : (isExact ? Colors.deepOrange.shade300 : const Color(0xFFE8ECE5)),
          width: isOver || isExact ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: statusColor.withValues(alpha: 0.12),
                  child: Icon(Icons.pie_chart, color: statusColor, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.categoryName,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'Đã chi: ${moneyFormat.format(b.spent)} / Hạn mức: ${moneyFormat.format(b.limit)}',
                        style: const TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  onPressed: () => _edit(b),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.delete_outline, size: 20, color: Colors.red),
                  onPressed: () => _deleteBudget(b),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: p,
                minHeight: 8,
                color: statusColor,
                backgroundColor: statusColor.withValues(alpha: 0.15),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    isOver
                        ? '⚠️ Đã vượt ${moneyFormat.format(b.spent - b.limit)}'
                        : isExact
                            ? '⚠️ Đã dùng hết ngân sách'
                            : isNear
                                ? '⚠️ Sắp chạm mức (còn ${moneyFormat.format(b.remaining)})'
                                : '✓ Còn lại: ${moneyFormat.format(b.remaining)}',
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${(b.percent * 100).toStringAsFixed(0)}%',
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
