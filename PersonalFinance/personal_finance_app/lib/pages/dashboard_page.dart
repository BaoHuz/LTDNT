import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/responsive.dart';
import '../core/session_service.dart';
import '../models/models.dart';
import '../repositories/repositories.dart';
import 'auth_pages.dart';
import 'transaction_detail_page.dart';

final moneyFormat = NumberFormat.currency(
  locale: 'vi_VN',
  symbol: '₫',
  decimalDigits: 0,
);

class DashboardPage extends StatefulWidget {
  final VoidCallback? onOpenTransactions;
  final ValueChanged<int>? onSelectCategory;
  const DashboardPage({
    super.key,
    this.onOpenTransactions,
    this.onSelectCategory,
  });

  @override
  DashboardPageState createState() => DashboardPageState();
}

class DashboardPageState extends State<DashboardPage> {
  static const int _recentPageSize = 5;
  DashboardData? _data;
  List<MoneyTransaction> _recent = [];
  List<Budget> _budgetAlerts = [];
  int _recentPage = 1;
  int _recentTotalPages = 1;
  int _recentTotalItems = 0;
  bool _loadingRecent = false;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _hideBalance = false;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final value = await FinanceRepository.dashboard(_month);
      PagedResult<MoneyTransaction> recentResult = const PagedResult(
        items: [],
        page: 1,
        pageSize: _recentPageSize,
        totalItems: 0,
        totalPages: 1,
      );
      try {
        recentResult = await FinanceRepository.transactionsPaged(
          page: _recentPage,
          pageSize: _recentPageSize,
        );
      } catch (_) {}
      List<Budget> alerts = [];
      try {
        final budgets = await FinanceRepository.budgets(_month);
        alerts = budgets.where((b) => b.percent >= 0.8).toList();
      } catch (_) {}
      if (mounted) {
        setState(() {
          _data = value;
          _recent = recentResult.items;
          _recentTotalPages = recentResult.totalPages;
          _recentTotalItems = recentResult.totalItems;
          _budgetAlerts = alerts;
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

  Future<void> refresh() => _load();

  Future<void> _changeRecentPage(int offset) async {
    final nextPage = _recentPage + offset;
    if (nextPage < 1 || nextPage > _recentTotalPages || _loadingRecent) return;
    setState(() {
      _recentPage = nextPage;
      _loadingRecent = true;
    });
    try {
      final result = await FinanceRepository.transactionsPaged(
        page: _recentPage,
        pageSize: _recentPageSize,
      );
      if (mounted) {
        setState(() {
          _recent = result.items;
          _recentTotalPages = result.totalPages;
          _recentTotalItems = result.totalItems;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingRecent = false);
    }
  }

  void _changeMonth(int difference) {
    final currentMonth = DateTime(DateTime.now().year, DateTime.now().month);
    final nextMonth = DateTime(_month.year, _month.month + difference);
    if (nextMonth.isAfter(currentMonth)) return;
    setState(() => _month = nextMonth);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _data == null) {
      final is401 = _error!.contains('401') || _error!.toLowerCase().contains('hết hạn');
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                is401 ? Icons.lock_clock_outlined : Icons.error_outline,
                color: is401 ? Colors.orange : Colors.red,
                size: 56,
              ),
              const SizedBox(height: 16),
              Text(
                is401 ? 'Phiên đăng nhập đã hết hạn' : 'Đã xảy ra lỗi tải dữ liệu',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                is401
                    ? 'Mã thông báo (Token) đã hết hiệu lực. Vui lòng đăng nhập lại để tiếp tục.'
                    : 'Lỗi: $_error',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 20),
              if (is401)
                FilledButton.icon(
                  onPressed: () async {
                    await SessionService.clear();
                    if (!context.mounted) return;
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(builder: (_) => const LoginPage()),
                      (_) => false,
                    );
                  },
                  icon: const Icon(Icons.login),
                  label: const Text('Đăng nhập lại'),
                )
              else
                FilledButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Thử lại'),
                ),
            ],
          ),
        ),
      );
    }

    final data = _data!;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPad = screenWidth < 360 ? 12.0 : 16.0;

    return SafeArea(
      top: false,
      child: RefreshIndicator(
        onRefresh: _load,
        child: ResponsiveContainer(
          maxWidth: 1200,
          padding: EdgeInsets.symmetric(horizontal: horizontalPad, vertical: 12),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            children: [
              _buildMonthSelector(context),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= 850) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 6,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildBalanceCard(context, data),
                              const SizedBox(height: 14),
                              _buildIncomeExpenseRow(data),
                              const SizedBox(height: 20),
                              _buildCategorySpending(context, data),
                            ],
                          ),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          flex: 5,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_budgetAlerts.isNotEmpty) ...[
                                _buildBudgetAlerts(),
                                const SizedBox(height: 16),
                              ],
                              _buildRecentTransactions(context),
                            ],
                          ),
                        ),
                      ],
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildBalanceCard(context, data),
                      const SizedBox(height: 14),
                      _buildIncomeExpenseRow(data),
                      if (_budgetAlerts.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _buildBudgetAlerts(),
                      ],
                      const SizedBox(height: 20),
                      _buildCategorySpending(context, data),
                      const SizedBox(height: 20),
                      _buildRecentTransactions(context),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMonthSelector(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              const Icon(Icons.calendar_month, color: Color(0xFF1B5E20), size: 20),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Tháng ${_month.month.toString().padLeft(2, '0')}/${_month.year}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
            ],
          ),
        ),
        IconButton.filledTonal(
          tooltip: 'Tháng trước',
          onPressed: () => _changeMonth(-1),
          icon: const Icon(Icons.chevron_left, size: 20),
        ),
        const SizedBox(width: 6),
        IconButton.filledTonal(
          tooltip: 'Tháng sau',
          onPressed: () => _changeMonth(1),
          icon: const Icon(Icons.chevron_right, size: 20),
        ),
      ],
    );
  }

  Widget _buildBalanceCard(BuildContext context, DashboardData data) {
    final isCompact = MediaQuery.sizeOf(context).width < 360;
    return Container(
      padding: EdgeInsets.all(isCompact ? 16 : 22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1B5E20), Color(0xFF2E7D32)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1B5E20).withValues(alpha: 0.3),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Tổng số dư khả dụng',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w500),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  _hideBalance ? Icons.visibility_off : Icons.visibility,
                  color: Colors.white70,
                  size: 20,
                ),
                onPressed: () => setState(() => _hideBalance = !_hideBalance),
              ),
            ],
          ),
          FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text(
              _hideBalance ? '•••••••• ₫' : moneyFormat.format(data.totalBalance),
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    fontSize: 32,
                  ),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.trending_up, color: Colors.greenAccent, size: 18),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Ròng tháng này: ${data.income - data.expense >= 0 ? "+" : ""}${moneyFormat.format(data.income - data.expense)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIncomeExpenseRow(DashboardData data) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final incomeCard = _SummaryCard(
          title: 'Thu tháng này',
          amount: data.income,
          color: const Color(0xFF2E7D32),
          icon: Icons.south_west,
          bgGradient: [const Color(0xFFE8F5E9), const Color(0xFFC8E6C9)],
        );
        final expenseCard = _SummaryCard(
          title: 'Chi tháng này',
          amount: data.expense,
          color: const Color(0xFFC62828),
          icon: Icons.north_east,
          bgGradient: [const Color(0xFFFFEBEE), const Color(0xFFFFCDD2)],
        );

        if (constraints.maxWidth < 260) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              incomeCard,
              const SizedBox(height: 10),
              expenseCard,
            ],
          );
        }

        final spacing = constraints.maxWidth < 340 ? 8.0 : 12.0;
        return Row(
          children: [
            Expanded(child: incomeCard),
            SizedBox(width: spacing),
            Expanded(child: expenseCard),
          ],
        );
      },
    );
  }

  Widget _buildBudgetAlerts() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _budgetAlerts.map((b) {
        final isOver = b.spent > b.limit;
        final isExact = b.spent == b.limit && b.limit > 0;
        final alertColor = isOver
            ? Colors.red.shade700
            : (isExact ? Colors.deepOrange.shade700 : Colors.orange.shade800);
        final bgColor = isOver
            ? Colors.red.shade50
            : (isExact ? Colors.deepOrange.shade50 : Colors.orange.shade50);
        final borderColor = isOver
            ? Colors.red.shade200
            : (isExact ? Colors.deepOrange.shade200 : Colors.orange.shade200);

        String alertText;
        if (isOver) {
          alertText =
              'Vượt ngân sách "${b.categoryName}": Đã chi ${moneyFormat.format(b.spent)} / ${moneyFormat.format(b.limit)} (${(b.percent * 100).toStringAsFixed(0)}% - Vượt ${moneyFormat.format(b.spent - b.limit)})';
        } else if (isExact) {
          alertText =
              'Hết ngân sách "${b.categoryName}": Đã chi hết 100% (${moneyFormat.format(b.spent)} / ${moneyFormat.format(b.limit)})';
        } else {
          alertText =
              'Sắp chạm ngân sách "${b.categoryName}": Đã chi ${(b.percent * 100).toStringAsFixed(0)}% (Còn ${moneyFormat.format(b.remaining)})';
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Icon(
                isOver
                    ? Icons.warning_amber_rounded
                    : (isExact ? Icons.error_outline : Icons.notifications_active_outlined),
                color: alertColor,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  alertText,
                  style: TextStyle(
                    color: alertColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildCategorySpending(BuildContext context, DashboardData data) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Chi tiêu theo danh mục',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            if (data.spending.isNotEmpty) ...[
              const SizedBox(width: 8),
              Text(
                '${data.spending.length} danh mục',
                style: const TextStyle(color: Colors.grey, fontSize: 13),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        if (data.spending.isEmpty)
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text('Chưa có khoản chi nào trong tháng này.', style: TextStyle(color: Colors.black54)),
              ),
            ),
          )
        else
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: data.spending.map((entry) {
                  final categoryId = (entry['categoryId'] as num?)?.toInt();
                  final amount = (entry['amount'] as num? ?? 0).toDouble();
                  final fraction = data.expense <= 0
                      ? 0.0
                      : (amount / data.expense).clamp(0.0, 1.0).toDouble();
                  final percent = (fraction * 100).toStringAsFixed(1);
                  return ListTile(
                    onTap: categoryId != null && widget.onSelectCategory != null
                        ? () => widget.onSelectCategory!(categoryId)
                        : null,
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFF1B5E20).withValues(alpha: 0.1),
                      child: const Icon(Icons.category, color: Color(0xFF1B5E20), size: 20),
                    ),
                    trailing: categoryId != null && widget.onSelectCategory != null
                        ? const Icon(Icons.chevron_right, size: 18, color: Colors.grey)
                        : null,
                    title: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            entry['categoryName'] ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            moneyFormat.format(amount),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                        ),
                      ],
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LinearProgressIndicator(
                            value: fraction,
                            minHeight: 6,
                            borderRadius: BorderRadius.circular(4),
                            color: const Color(0xFF1B5E20),
                            backgroundColor: const Color(0xFF1B5E20).withValues(alpha: 0.1),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$percent% tổng chi tiêu • Chạm để xem giao dịch',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildRecentTransactions(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Giao dịch gần đây',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            TextButton.icon(
              onPressed: widget.onOpenTransactions,
              icon: const Icon(Icons.arrow_forward, size: 16),
              label: const Text('Xem tất cả'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_recent.isEmpty)
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text('Chưa có giao dịch gần đây.', style: TextStyle(color: Colors.black54)),
              ),
            ),
          )
        else
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _recent.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final transaction = _recent[i];
                final isIncome = transaction.type == TransactionType.income;
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: (isIncome ? Colors.green : Colors.red).withValues(alpha: 0.12),
                    child: Icon(
                      isIncome ? Icons.south_west : Icons.north_east,
                      color: isIncome ? Colors.green : Colors.red,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    transaction.note.isEmpty ? transaction.categoryName : transaction.note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${transaction.categoryName} • ${DateFormat('dd/MM/yyyy').format(transaction.date)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 130),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${isIncome ? '+' : '-'}${moneyFormat.format(transaction.amount)}',
                        style: TextStyle(
                          color: isIncome ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                  onTap: () async {
                    final updated = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TransactionDetailPage(item: transaction),
                      ),
                    );
                    if (updated == true) _load();
                  },
                );
              },
            ),
          ),
        if (_recent.isNotEmpty || _recentTotalPages > 1) ...[
          const SizedBox(height: 10),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: _recentPage > 1 && !_loadingRecent
                        ? () => _changeRecentPage(-1)
                        : null,
                    icon: const Icon(Icons.chevron_left, size: 18),
                    label: const Text('Trước'),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Trang $_recentPage/${_recentTotalPages < 1 ? 1 : _recentTotalPages}',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        if (_recentTotalItems > 0)
                          Text(
                            'Tổng $_recentTotalItems giao dịch',
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: _recentPage < _recentTotalPages && !_loadingRecent
                        ? () => _changeRecentPage(1)
                        : null,
                    icon: const Icon(Icons.chevron_right, size: 18),
                    label: const Text('Sau'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String title;
  final double amount;
  final Color color;
  final IconData icon;
  final List<Color> bgGradient;

  const _SummaryCard({
    required this.title,
    required this.amount,
    required this.color,
    required this.icon,
    required this.bgGradient,
  });

  @override
  Widget build(BuildContext context) {
    final isCompact = MediaQuery.sizeOf(context).width < 360;
    return Container(
      padding: EdgeInsets.all(isCompact ? 12 : 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: bgGradient),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color.withValues(alpha: 0.9),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              CircleAvatar(
                radius: 14,
                backgroundColor: color.withValues(alpha: 0.2),
                child: Icon(icon, color: color, size: 16),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              moneyFormat.format(amount),
              style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 18),
            ),
          ),
        ],
      ),
    );
  }
}
