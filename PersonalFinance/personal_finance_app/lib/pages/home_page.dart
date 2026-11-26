import 'package:flutter/material.dart';

import '../core/responsive.dart';
import '../core/session_service.dart';
import '../database/local_database.dart';
import 'admin_page.dart';
import 'auth_pages.dart';
import 'budget_page.dart';
import 'category_page.dart';
import 'dashboard_page.dart';
import 'profile_page.dart';
import 'report_page.dart';
import 'saving_goal_page.dart';
import 'transaction_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _index = 0;
  int _pendingSyncCount = 0;
  final _dashboardKey = GlobalKey<DashboardPageState>();
  final _budgetKey = GlobalKey<BudgetPageState>();
  final _savingGoalKey = GlobalKey<SavingGoalPageState>();
  final _reportKey = GlobalKey<ReportPageState>();
  final _transactionKey = GlobalKey<TransactionPageState>();

  late final List<Widget> _pages = [
    DashboardPage(
      key: _dashboardKey,
      onOpenTransactions: () => setState(() => _index = 1),
      onSelectCategory: (categoryId) {
        setState(() => _index = 1);
        _transactionKey.currentState?.filterByCategory(categoryId);
      },
    ),
    TransactionPage(key: _transactionKey),
    BudgetPage(key: _budgetKey),
    SavingGoalPage(key: _savingGoalKey),
    ReportPage(key: _reportKey),
  ];

  final _titles = const [
    'Tổng quan tài chính',
    'Lịch sử giao dịch',
    'Ngân sách chi tiêu',
    'Mục tiêu tiết kiệm',
    'Báo cáo & Phân tích',
  ];

  @override
  void initState() {
    super.initState();
    _checkPendingSync();
  }

  Future<void> _checkPendingSync() async {
    try {
      final list = await LocalDatabase.instance.transactions(pendingOnly: true);
      if (mounted) setState(() => _pendingSyncCount = list.length);
    } catch (_) {}
  }

  void _onSelectTab(int value) {
    setState(() => _index = value);
    if (value == 0) _dashboardKey.currentState?.refresh();
    if (value == 2) _budgetKey.currentState?.refresh();
    if (value == 3) _savingGoalKey.currentState?.refresh();
    if (value == 4) _reportKey.currentState?.refresh();
    _checkPendingSync();
  }

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Đăng xuất?'),
        content: const Text('Bạn có chắc chắn muốn đăng xuất khỏi ứng dụng?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
              minimumSize: const Size(110, 44),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    await SessionService.clear();
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = Responsive.isWide(context);
    final isDesktop = Responsive.isDesktop(context);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            if (isWide) ...[
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B5E20).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.account_balance_wallet, color: Color(0xFF1B5E20), size: 20),
              ),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: Text(
                _titles[_index],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          if (isWide) ...[
            TextButton.icon(
              icon: const Icon(Icons.category_outlined, size: 18),
              label: const Text('Danh mục'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CategoryPage()),
              ),
            ),
            FutureBuilder<int>(
              future: SessionService.role,
              builder: (context, snapshot) => snapshot.data == 2
                  ? TextButton.icon(
                      icon: const Icon(Icons.admin_panel_settings_outlined, size: 18, color: Colors.indigo),
                      label: const Text('Quản trị', style: TextStyle(color: Colors.indigo)),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const AdminPage()),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            const SizedBox(width: 4),
          ],
          IconButton(
            tooltip: 'Hồ sơ cá nhân',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ProfilePage()),
            ),
          ),
          if (isWide) ...[
            IconButton(
              tooltip: 'Đăng xuất',
              icon: const Icon(Icons.logout, color: Colors.red),
              onPressed: _logout,
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
      drawer: isWide
          ? null
          : Drawer(
              child: SafeArea(
                child: Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: EdgeInsets.zero,
                        children: [

                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(24),
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [Color(0xFF1B5E20), Color(0xFF2E7D32)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  radius: 32,
                                  backgroundColor: Colors.white.withValues(alpha: 0.2),
                                  child: const Icon(Icons.person, size: 36, color: Colors.white),
                                ),
                                const SizedBox(height: 12),
                                FutureBuilder<String?>(
                                  future: SessionService.name,
                                  builder: (_, s) => Text(
                                    s.data ?? 'Người dùng',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                FutureBuilder<String?>(
                                  future: SessionService.email,
                                  builder: (_, s) => Text(
                                    s.data ?? '',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                FutureBuilder<int>(
                                  future: SessionService.role,
                                  builder: (_, s) => Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: s.data == 2 ? Colors.amber : Colors.white24,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      s.data == 2 ? 'QUẢN TRỊ VIÊN' : 'THÀNH VIÊN',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: s.data == 2 ? Colors.black87 : Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ListTile(
                            leading: const Icon(Icons.category, color: Color(0xFF1B5E20)),
                            title: const Text('Danh mục thu/chi'),
                            onTap: () {
                              Navigator.pop(context);
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const CategoryPage()),
                              );
                            },
                          ),
                          ListTile(
                            leading: const Icon(Icons.person, color: Color(0xFF1B5E20)),
                            title: const Text('Thông tin tài khoản'),
                            onTap: () {
                              Navigator.pop(context);
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const ProfilePage()),
                              );
                            },
                          ),
                          FutureBuilder<int>(
                            future: SessionService.role,
                            builder: (context, snapshot) => snapshot.data == 2
                                ? ListTile(
                                    leading: const Icon(Icons.admin_panel_settings, color: Colors.indigo),
                                    title: const Text('Quản trị hệ thống'),
                                    onTap: () {
                                      Navigator.pop(context);
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(builder: (_) => const AdminPage()),
                                      );
                                    },
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),

                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.logout, color: Colors.red),
                      title: const Text('Đăng xuất', style: TextStyle(color: Colors.red)),
                      onTap: _logout,
                    ),
                    const SizedBox(height: 4),
                  ],
                ),
              ),
            ),
      body: isWide
          ? Row(
              children: [
                NavigationRail(
                  extended: isDesktop,
                  minExtendedWidth: 180,
                  selectedIndex: _index,
                  labelType: isDesktop ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                  onDestinationSelected: _onSelectTab,
                  destinations: [
                    const NavigationRailDestination(
                      icon: Icon(Icons.dashboard_outlined),
                      selectedIcon: Icon(Icons.dashboard),
                      label: Text('Tổng quan'),
                    ),
                    NavigationRailDestination(
                      icon: Badge(
                        isLabelVisible: _pendingSyncCount > 0,
                        label: Text('$_pendingSyncCount'),
                        backgroundColor: Colors.orange,
                        child: const Icon(Icons.receipt_long_outlined),
                      ),
                      selectedIcon: Badge(
                        isLabelVisible: _pendingSyncCount > 0,
                        label: Text('$_pendingSyncCount'),
                        backgroundColor: Colors.orange,
                        child: const Icon(Icons.receipt_long),
                      ),
                      label: const Text('Giao dịch'),
                    ),
                    const NavigationRailDestination(
                      icon: Icon(Icons.savings_outlined),
                      selectedIcon: Icon(Icons.savings),
                      label: Text('Ngân sách'),
                    ),
                    const NavigationRailDestination(
                      icon: Icon(Icons.flag_outlined),
                      selectedIcon: Icon(Icons.flag),
                      label: Text('Tiết kiệm'),
                    ),
                    const NavigationRailDestination(
                      icon: Icon(Icons.bar_chart_outlined),
                      selectedIcon: Icon(Icons.bar_chart),
                      label: Text('Báo cáo'),
                    ),
                  ],
                ),
                const VerticalDivider(thickness: 1, width: 1),
                Expanded(
                  child: IndexedStack(index: _index, children: _pages),
                ),
              ],
            )
          : IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: isWide
          ? null
          : LayoutBuilder(
              builder: (context, constraints) {
                final isCompactWidth = constraints.maxWidth < 360;
                final isShortHeight = MediaQuery.sizeOf(context).height < 520;
                return NavigationBarTheme(
                  data: Theme.of(context).navigationBarTheme.copyWith(
                    height: isShortHeight ? 58 : (isCompactWidth ? 64 : 70),
                    labelTextStyle: WidgetStateProperty.resolveWith(
                      (states) => TextStyle(
                        fontSize: isCompactWidth ? 11 : 12,
                        overflow: TextOverflow.ellipsis,
                        fontWeight: states.contains(WidgetState.selected)
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: states.contains(WidgetState.selected)
                            ? const Color(0xFF1B5E20)
                            : Colors.grey.shade600,
                      ),
                    ),
                  ),
                  child: NavigationBar(
                    selectedIndex: _index,
                    onDestinationSelected: _onSelectTab,
                    labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                    destinations: [
                      const NavigationDestination(
                        icon: Icon(Icons.dashboard_outlined),
                        selectedIcon: Icon(Icons.dashboard),
                        label: 'Tổng quan',
                      ),
                      NavigationDestination(
                        icon: Badge(
                          isLabelVisible: _pendingSyncCount > 0,
                          label: Text('$_pendingSyncCount'),
                          backgroundColor: Colors.orange,
                          child: const Icon(Icons.receipt_long_outlined),
                        ),
                        selectedIcon: Badge(
                          isLabelVisible: _pendingSyncCount > 0,
                          label: Text('$_pendingSyncCount'),
                          backgroundColor: Colors.orange,
                          child: const Icon(Icons.receipt_long),
                        ),
                        label: 'Giao dịch',
                      ),
                      const NavigationDestination(
                        icon: Icon(Icons.savings_outlined),
                        selectedIcon: Icon(Icons.savings),
                        label: 'Ngân sách',
                      ),
                      const NavigationDestination(
                        icon: Icon(Icons.flag_outlined),
                        selectedIcon: Icon(Icons.flag),
                        label: 'Tiết kiệm',
                      ),
                      const NavigationDestination(
                        icon: Icon(Icons.bar_chart_outlined),
                        selectedIcon: Icon(Icons.bar_chart),
                        label: 'Báo cáo',
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
