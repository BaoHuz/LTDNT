import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/responsive.dart';
import '../models/models.dart';
import '../repositories/repositories.dart';
import 'dashboard_page.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});
  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _search = TextEditingController();
  final _txSearch = TextEditingController();
  List<Map<String, dynamic>> _members = [];
  List<AdminTransaction> _transactions = [];
  int _txPage = 1;
  int _txTotalPages = 1;
  int _txTotalItems = 0;
  static const int _txPageSize = 15;
  DateTime? _txFrom;
  DateTime? _txTo;
  bool _loadingTransactions = true;
  String? _txError;
  AdminStats? _stats;
  bool _loadingMembers = true;
  bool _loadingStats = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadStats();
    _loadMembers();
    _loadTransactions();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _search.dispose();
    _txSearch.dispose();
    super.dispose();
  }

  Future<void> _loadTransactions() async {
    setState(() => _loadingTransactions = true);
    try {
      final result = await AdminRepository.transactions(
        page: _txPage,
        pageSize: _txPageSize,
        search: _txSearch.text,
        from: _txFrom,
        to: _txTo,
      );
      if (mounted) {
        setState(() {
          _transactions = result.items;
          _txTotalPages = result.totalPages;
          _txTotalItems = result.totalItems;
          _txError = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _txError = e.toString());
      }
    } finally {
      if (mounted) setState(() => _loadingTransactions = false);
    }
  }

  Future<void> _loadStats() async {
    setState(() => _loadingStats = true);
    try {
      final s = await AdminRepository.dashboard();
      if (mounted) setState(() => _stats = s);
    } catch (_) {}
    if (mounted) setState(() => _loadingStats = false);
  }

  Future<void> _loadMembers() async {
    setState(() => _loadingMembers = true);
    try {
      final v = await AdminRepository.members(search: _search.text);
      if (mounted) {
        setState(() {
          _members = v;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loadingMembers = false);
    }
  }

  Future<void> _changeMemberPassword(Map<String, dynamic> member) async {
    final newPassword = await showDialog<String>(
      context: context,
      builder: (_) =>
          ChangeMemberPasswordDialog(email: member['email']?.toString() ?? ''),
    );
    if (newPassword == null || !mounted) return;

    try {
      await AdminRepository.setPassword(member['memberId'], newPassword);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã đổi mật khẩu cho ${member['displayName'] ?? member['email']}.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _deleteMember(Map<String, dynamic> member) async {
    final memberId = member['memberId']?.toString() ?? '';
    final name = (member['fullName']?.toString().isNotEmpty == true)
        ? member['fullName'].toString()
        : (member['email']?.toString() ?? '');

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Xác nhận xóa tài khoản?'),
        content: Text(
          'Bạn có chắc chắn muốn xóa tài khoản "$name" không?\n\n'
          'Toàn bộ giao dịch, danh mục, ngân sách và mục tiêu tích lũy của thành viên này sẽ bị xóa vĩnh viễn và không thể khôi phục.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Xóa vĩnh viễn'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await AdminRepository.deleteMember(memberId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã xóa tài khoản "$name" thành công.')),
      );
      await _loadMembers();
      await _loadStats();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi khi xóa tài khoản: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Widget _buildDashboardTab() {
    if (_loadingStats) return const Center(child: CircularProgressIndicator());
    if (_stats == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Không thể tải thống kê máy chủ'),
            const SizedBox(height: 8),
            FilledButton(onPressed: _loadStats, child: const Text('Thử lại')),
          ],
        ),
      );
    }

    final s = _stats!;
    return RefreshIndicator(
      onRefresh: _loadStats,
      child: ResponsiveContainer(
        maxWidth: 1150,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Text(
              'Chỉ số tổng quan hệ thống',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 800;
                if (isWide) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _statCard(
                              title: 'Tổng thành viên',
                              value: '${s.totalMembers}',
                              icon: Icons.people,
                              color: Colors.blue,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _statCard(
                              title: 'Đang hoạt động',
                              value: '${s.activeMembers}',
                              icon: Icons.check_circle,
                              color: Colors.green,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _statCard(
                              title: 'Tổng giao dịch',
                              value: '${s.totalTransactions}',
                              icon: Icons.receipt_long,
                              color: Colors.purple,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _statCard(
                              title: 'Quy mô hệ thống',
                              value: '${s.totalMembers} tài khoản',
                              icon: Icons.storage,
                              color: Colors.teal,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: _buildSystemCashFlowCard(s),
                          ),
                          if (s.trend.isNotEmpty) ...[
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 6,
                              child: _buildSystemTrendCard(context, s),
                            ),
                          ],
                        ],
                      ),
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _statCard(
                            title: 'Tổng thành viên',
                            value: '${s.totalMembers}',
                            icon: Icons.people,
                            color: Colors.blue,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _statCard(
                            title: 'Đang hoạt động',
                            value: '${s.activeMembers}',
                            icon: Icons.check_circle,
                            color: Colors.green,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _statCard(
                            title: 'Tổng giao dịch',
                            value: '${s.totalTransactions}',
                            icon: Icons.receipt_long,
                            color: Colors.purple,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _statCard(
                            title: 'Quy mô hệ thống',
                            value: '${s.totalMembers} tài khoản',
                            icon: Icons.storage,
                            color: Colors.teal,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _buildSystemCashFlowCard(s),
                    if (s.trend.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      _buildSystemTrendCard(context, s),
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

  Widget _buildSystemCashFlowCard(AdminStats s) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Dòng tiền toàn hệ thống tháng này',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(child: Text('Tổng thu ghi nhận:')),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    moneyFormat.format(s.totalIncome),
                    style: const TextStyle(
                      color: Colors.green,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(child: Text('Tổng chi ghi nhận:')),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    moneyFormat.format(s.totalExpense),
                    style: const TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSystemTrendCard(BuildContext context, AdminStats s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Lịch sử dòng tiền theo tháng',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: s.trend.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final t = s.trend[i];
              return ListTile(
                title: Text(
                  'Tháng ${t.month.month}/${t.month.year}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text('Thu: +${moneyFormat.format(t.income)}'),
                trailing: Text(
                  'Chi: -${moneyFormat.format(t.expense)}',
                  style: const TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _statCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: color.withValues(alpha: 0.2),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMembersTab() {
    return Column(
      children: [
        ResponsiveContainer(
          maxWidth: 1050,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _search,
            onSubmitted: (_) => _loadMembers(),
            decoration: InputDecoration(
              hintText: 'Tìm theo tên, email thành viên...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                onPressed: _loadMembers,
                icon: const Icon(Icons.arrow_forward),
              ),
            ),
          ),
        ),
        if (_loadingMembers) const LinearProgressIndicator(),
        if (_error != null)
          Text(_error!, style: const TextStyle(color: Colors.red)),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadMembers,
            child: ResponsiveContainer(
              maxWidth: 1050,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 780;
                  if (isWide) {
                    return SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        children: _members.map((m) {
                          return SizedBox(
                            width: (constraints.maxWidth - 12) / 2,
                            child: _buildMemberCard(m),
                          );
                        }).toList(),
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: _members.length,
                    itemBuilder: (_, i) => _buildMemberCard(_members[i]),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMemberCard(Map<String, dynamic> m) {
    final active = m['isActive'] == true;
    final role = (m['role'] as num?)?.toInt() ?? 1;
    final name = m['displayName'] ?? '';
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor:
              (role == 2 ? Colors.indigo : const Color(0xFF1B5E20))
                  .withValues(alpha: 0.15),
          child: Text(
            name.isNotEmpty
                ? name.substring(0, 1).toUpperCase()
                : '?',
            style: TextStyle(
              color: role == 2
                  ? Colors.indigo
                  : const Color(0xFF1B5E20),
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                name,
                style: const TextStyle(fontWeight: FontWeight.bold),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: active
                    ? Colors.green.shade50
                    : Colors.red.shade50,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                active ? 'Hoạt động' : 'Đã khóa',
                style: TextStyle(
                  color: active
                      ? Colors.green.shade800
                      : Colors.red.shade800,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        subtitle: Text(
          '${m['email']} • Quyền: ${role == 2 ? 'Quản trị viên' : 'Thành viên'}',
          style: const TextStyle(fontSize: 12),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'role') {
              await AdminRepository.setRole(
                m['memberId'],
                role == 2 ? 1 : 2,
              );
            } else if (v == 'active') {
              await AdminRepository.setActive(
                m['memberId'],
                !active,
              );
            } else if (v == 'password') {
              await _changeMemberPassword(m);
              return;
            } else if (v == 'delete') {
              await _deleteMember(m);
              return;
            }
            await _loadMembers();
            await _loadStats();
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'role',
              child: Row(
                children: [
                  Icon(
                    role == 2 ? Icons.person_outline : Icons.security,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    role == 2
                        ? 'Chuyển về Thành viên'
                        : 'Cấp quyền Quản trị viên',
                  ),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'active',
              child: Row(
                children: [
                  Icon(
                    active ? Icons.lock_outline : Icons.lock_open,
                    size: 20,
                    color: active ? Colors.orange.shade800 : Colors.green,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    active ? 'Khóa tài khoản (Đóng)' : 'Mở khóa tài khoản',
                  ),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'password',
              child: Row(
                children: [
                  Icon(Icons.lock_reset, size: 20),
                  SizedBox(width: 12),
                  Text('Đổi mật khẩu'),
                ],
              ),
            ),
            const PopupMenuDivider(),
            const PopupMenuItem(
              value: 'delete',
              child: Row(
                children: [
                  Icon(Icons.delete_forever, size: 20, color: Colors.red),
                  SizedBox(width: 12),
                  Text(
                    'Xóa tài khoản',
                    style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _selectTxDates() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: _txFrom == null || _txTo == null
          ? null
          : DateTimeRange(start: _txFrom!, end: _txTo!),
    );
    if (!mounted || range == null) return;
    setState(() {
      _txFrom = range.start;
      _txTo = range.end;
      _txPage = 1;
    });
    _loadTransactions();
  }

  Widget _buildTransactionsTab() {
    return Column(
      children: [
        ResponsiveContainer(
          maxWidth: 1050,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: TextField(
            controller: _txSearch,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) {
              setState(() => _txPage = 1);
              _loadTransactions();
            },
            decoration: InputDecoration(
              hintText: 'Tìm theo user, ghi chú, danh mục...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                onPressed: () {
                  setState(() => _txPage = 1);
                  _loadTransactions();
                },
                icon: const Icon(Icons.arrow_forward),
              ),
            ),
          ),
        ),
        ResponsiveContainer(
          maxWidth: 1050,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              ActionChip(
                avatar: const Icon(Icons.date_range, size: 16),
                label: Text(
                  _txFrom == null || _txTo == null
                      ? 'Lọc theo ngày'
                      : '${DateFormat('dd/MM').format(_txFrom!)} - ${DateFormat('dd/MM').format(_txTo!)}',
                ),
                onPressed: _selectTxDates,
              ),
              if (_txFrom != null)
                IconButton(
                  tooltip: 'Xóa lọc ngày',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () {
                    setState(() {
                      _txFrom = null;
                      _txTo = null;
                      _txPage = 1;
                    });
                    _loadTransactions();
                  },
                ),
              const Spacer(),
              Text(
                'Tổng: $_txTotalItems ghi chép',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.black54,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        if (_loadingTransactions) const LinearProgressIndicator(),
        if (_txError != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(_txError!, style: const TextStyle(color: Colors.red)),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadTransactions,
            child: _transactions.isEmpty && !_loadingTransactions
                ? ListView(
                    children: const [
                      SizedBox(height: 100),
                      Icon(Icons.receipt_long, size: 56, color: Colors.grey),
                      SizedBox(height: 12),
                      Center(child: Text('Không có giao dịch nào.')),
                    ],
                  )
                : ResponsiveContainer(
                    maxWidth: 1050,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: _transactions.length,
                      itemBuilder: (_, i) {
                        final tx = _transactions[i];
                        final isIncome = tx.type == TransactionType.income;
                        return Card(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 18,
                                      backgroundColor: (isIncome ? Colors.green : Colors.red)
                                          .withValues(alpha: 0.12),
                                      child: Icon(
                                        isIncome ? Icons.south_west : Icons.north_east,
                                        color: isIncome ? Colors.green : Colors.red,
                                        size: 18,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  tx.categoryName,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 15,
                                                  ),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              if (tx.receiptUrl != null && tx.receiptUrl!.isNotEmpty)
                                                const Padding(
                                                  padding: EdgeInsets.only(left: 4),
                                                  child: Icon(Icons.receipt, size: 16, color: Colors.blueGrey),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${tx.memberName} (${tx.memberEmail})',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Colors.black54,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '${isIncome ? '+' : '-'}${moneyFormat.format(tx.amount)}',
                                      style: TextStyle(
                                        color: isIncome
                                            ? const Color(0xFF2E7D32)
                                            : const Color(0xFFC62828),
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade50,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.grey.shade200),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.calendar_today, size: 13, color: Colors.black45),
                                      const SizedBox(width: 6),
                                      Text(
                                        DateFormat('dd/MM/yyyy').format(tx.date),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.black54,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      const Icon(Icons.edit_note, size: 16, color: Color(0xFF1B5E20)),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          tx.note.isNotEmpty ? tx.note : '(Không có ghi chú)',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: tx.note.isNotEmpty ? const Color(0xFF1B5E20) : Colors.black38,
                                            fontWeight: tx.note.isNotEmpty ? FontWeight.w500 : FontWeight.normal,
                                            fontStyle: tx.note.isNotEmpty ? FontStyle.normal : FontStyle.italic,
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Colors.grey.shade200)),
          ),
          child: ResponsiveContainer(
            maxWidth: 1050,
            padding: EdgeInsets.zero,
            child: Row(
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: _txPage > 1 && !_loadingTransactions
                      ? () {
                          setState(() => _txPage--);
                          _loadTransactions();
                        }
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
                        'Trang $_txPage/${_txTotalPages < 1 ? 1 : _txTotalPages}',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'Tổng $_txTotalItems giao dịch',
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
                  onPressed: _txPage < _txTotalPages && !_loadingTransactions
                      ? () {
                          setState(() => _txPage++);
                          _loadTransactions();
                        }
                      : null,
                  icon: const Icon(Icons.chevron_right, size: 18),
                  label: const Text('Sau'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bảng điều khiển Quản trị'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: const Color(0xFF1B5E20),
          labelColor: const Color(0xFF1B5E20),
          unselectedLabelColor: Colors.grey,
          tabs: const [
            Tab(
              icon: Icon(Icons.analytics_outlined),
              text: 'Thống kê',
            ),
            Tab(
              icon: Icon(Icons.manage_accounts_outlined),
              text: 'Thành viên',
            ),
            Tab(
              icon: Icon(Icons.receipt_long_outlined),
              text: 'Giao dịch',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildDashboardTab(),
          _buildMembersTab(),
          _buildTransactionsTab(),
        ],
      ),
    );
  }
}

class ChangeMemberPasswordDialog extends StatefulWidget {
  const ChangeMemberPasswordDialog({super.key, required this.email});

  final String email;

  @override
  State<ChangeMemberPasswordDialog> createState() =>
      _ChangeMemberPasswordDialogState();
}

class _ChangeMemberPasswordDialogState
    extends State<ChangeMemberPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      Navigator.pop(context, _passwordController.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Đổi mật khẩu tài khoản'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.email, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _passwordController,
                  obscureText: true,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Mật khẩu mới',
                    prefixIcon: Icon(Icons.lock_reset),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Vui lòng nhập mật khẩu mới.';
                    }
                    if (value.length < 6) {
                      return 'Mật khẩu phải có ít nhất 6 ký tự.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _confirmController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Xác nhận mật khẩu mới',
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                  onFieldSubmitted: (_) => _submit(),
                  validator: (value) => value == _passwordController.text
                      ? null
                      : 'Mật khẩu xác nhận không khớp.',
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Đổi mật khẩu')),
      ],
    );
  }
}
