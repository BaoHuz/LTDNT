import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/responsive.dart';
import '../models/models.dart';
import '../repositories/repositories.dart';
import 'dashboard_page.dart';

class SavingGoalPage extends StatefulWidget {
  const SavingGoalPage({super.key});

  @override
  SavingGoalPageState createState() => SavingGoalPageState();
}

class SavingGoalPageState extends State<SavingGoalPage> {
  List<SavingGoal> _items = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await FinanceRepository.savingGoals();
      list.sort((a, b) {
        final dateA = a.createdAt ?? a.deadline ?? DateTime.fromMillisecondsSinceEpoch(0);
        final dateB = b.createdAt ?? b.deadline ?? DateTime.fromMillisecondsSinceEpoch(0);
        return dateB.compareTo(dateA);
      });
      if (mounted) {
        setState(() {
          _items = list;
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

  Future<void> _editGoal([SavingGoal? item]) async {
    final nameCtrl = TextEditingController(text: item?.name ?? '');
    final targetCtrl = TextEditingController(
      text: item != null ? item.targetAmount.toStringAsFixed(0) : '',
    );
    final savedCtrl = TextEditingController(
      text: item != null ? item.savedAmount.toStringAsFixed(0) : '0',
    );
    DateTime? deadline =
        item?.deadline ?? DateTime.now().add(const Duration(days: 90));

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text(
            item == null ? 'Tạo mục tiêu tiết kiệm' : 'Sửa mục tiêu tiết kiệm',
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Tên mục tiêu',
                    hintText: 'Ví dụ: Mua Laptop, Quỹ khẩn cấp...',
                    prefixIcon: Icon(Icons.flag_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: targetCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Số tiền mục tiêu',
                    suffixText: 'VND',
                    prefixIcon: Icon(Icons.track_changes),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: savedCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Số tiền đã tiết kiệm',
                    suffixText: 'VND',
                    prefixIcon: Icon(Icons.savings_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event, color: Color(0xFF1B5E20)),
                  title: const Text('Thời hạn mục tiêu'),
                  subtitle: Text(
                    deadline != null
                        ? DateFormat('dd/MM/yyyy').format(deadline!)
                        : 'Không giới hạn',
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate:
                            deadline ??
                            DateTime.now().add(const Duration(days: 30)),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setDialog(() => deadline = picked);
                      }
                    },
                    child: const Text('Chọn ngày'),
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

    if (ok != true || !mounted) return;
    final name = nameCtrl.text.trim();
    final target =
        double.tryParse(
          targetCtrl.text.replaceAll(',', '').replaceAll('.', ''),
        ) ??
        0;
    final saved =
        double.tryParse(
          savedCtrl.text.replaceAll(',', '').replaceAll('.', ''),
        ) ??
        0;
    if (name.isEmpty || target <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng nhập tên mục tiêu và số tiền mục tiêu > 0.'),
        ),
      );
      return;
    }

    final isDuplicate = _items.any((g) =>
        g.id != (item?.id ?? 0) &&
        g.name.trim().toLowerCase() == name.toLowerCase());
    if (isDuplicate) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Tên mục tiêu "$name" đã tồn tại. Vui lòng đặt tên khác.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final goal = SavingGoal(
        id: item?.id ?? 0,
        name: name,
        targetAmount: target,
        savedAmount: saved < 0 ? 0 : saved,
        deadline: deadline,
      );
      if (item == null) {
        await FinanceRepository.addSavingGoal(goal);
      } else {
        await FinanceRepository.updateSavingGoal(goal);
      }
      await _load();
      if (mounted && goal.isCompleted) {
        _showCompletedCelebration(goal);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addSavings(SavingGoal goal) async {
    final addCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Cập nhật tiết kiệm: ${goal.name}'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hiện có: ${moneyFormat.format(goal.savedAmount)} / ${moneyFormat.format(goal.targetAmount)}',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: addCtrl,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Số tiền cộng thêm (+)',
                    suffixText: 'VND',
                    prefixIcon: Icon(Icons.add_card),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Ghi chú (tùy chọn)',
                    hintText: 'Ví dụ: Tiết kiệm lương tháng này...',
                    prefixIcon: Icon(Icons.edit_note),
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
            child: const Text('Cập nhật'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final added =
        double.tryParse(addCtrl.text.replaceAll(',', '').replaceAll('.', '')) ??
        0;
    if (added <= 0) return;

    final updated = SavingGoal(
      id: goal.id,
      name: goal.name,
      targetAmount: goal.targetAmount,
      savedAmount: goal.savedAmount + added,
      deadline: goal.deadline,
      note: noteCtrl.text.trim().isEmpty
          ? 'Nạp thêm tiền tiết kiệm'
          : noteCtrl.text.trim(),
    );
    try {
      await FinanceRepository.updateSavingGoal(updated);
      await _load();
      if (mounted) {
        if (updated.isCompleted) {
          _showCompletedCelebration(updated);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Đã cộng thêm ${moneyFormat.format(added)} vào "${goal.name}" (${(updated.percent * 100).toStringAsFixed(1)}%).',
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  void _showCompletedCelebration(SavingGoal goal) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: Colors.green.shade800,
        content: Text('🎉 Chúc mừng! Bạn đã đạt 100% mục tiêu "${goal.name}"!'),
      ),
    );
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.emoji_events, color: Colors.amber, size: 32),
            SizedBox(width: 8),
            Expanded(child: Text('Hoàn thành mục tiêu!')),
          ],
        ),
        content: Text(
          'Chúc mừng bạn đã tích lũy đủ ${moneyFormat.format(goal.savedAmount)} / ${moneyFormat.format(goal.targetAmount)} cho mục tiêu "${goal.name}"!',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tuyệt vời!'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteGoal(SavingGoal goal) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa mục tiêu?'),
        content: Text('Bạn có chắc chắn muốn xóa mục tiêu "${goal.name}"?'),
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
    if (ok != true) return;
    await FinanceRepository.deleteSavingGoal(goal.id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final totalSaved = _items.fold<double>(0, (sum, g) => sum + g.savedAmount);
    final completedCount = _items.where((g) => g.isCompleted).length;

    return Scaffold(
      body: _loading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Đang tải mục tiêu tiết kiệm...'),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ResponsiveContainer(
                maxWidth: 1100,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF1B5E20), Color(0xFF2E7D32)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Tổng tích lũy các mục tiêu',
                            style: TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              moneyFormat.format(totalSaved),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  'Hoàn thành: $completedCount / ${_items.length} mục tiêu',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  backgroundColor: Colors.white.withValues(alpha: 0.16),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => SavingHistoryPage(
                                        allGoals: _items,
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.history, size: 18, color: Colors.white),
                                label: const Text(
                                  'Lịch sử tiết kiệm',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_error != null)
                      Card(
                        color: Colors.red.shade50,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: Colors.red.shade200),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              const Icon(Icons.error_outline, color: Colors.red),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: const TextStyle(color: Colors.red, fontSize: 13),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: _load,
                                icon: const Icon(Icons.refresh, size: 16),
                                label: const Text('Thử lại'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (_saving) const LinearProgressIndicator(),
                    if (_items.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 80),
                        child: Center(
                          child: Column(
                            children: [
                              Icon(
                                Icons.flag_circle_outlined,
                                size: 64,
                                color: Colors.grey,
                              ),
                              SizedBox(height: 12),
                              Text(
                                'Chưa có mục tiêu tiết kiệm nào.\nBấm nút bên dưới để đặt mục tiêu đầu tiên!',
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
                              children: _items.map((g) {
                                return SizedBox(
                                  width: (constraints.maxWidth - 14) / 2,
                                  child: _buildGoalCard(g),
                                );
                              }).toList(),
                            );
                          }
                          return Column(
                            children: _items.map(_buildGoalCard).toList(),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_saving_goal',
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        onPressed: _saving ? null : () => _editGoal(),
        icon: const Icon(Icons.add),
        label: Text(_saving ? 'Đang lưu...' : 'Tạo mục tiêu'),
      ),
    );
  }

  void _openGoalHistory(SavingGoal goal) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SavingHistoryPage(
          initialGoal: goal,
          allGoals: _items,
        ),
      ),
    );
  }

  Widget _buildGoalCard(SavingGoal g) {
    final pct = g.percent.clamp(0.0, 1.0);
    final done = g.isCompleted;
    final color = done
        ? Colors.green.shade700
        : const Color(0xFF1B5E20);

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: done
              ? Colors.green.shade400
              : const Color(0xFFE8ECE5),
          width: done ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: () => _openGoalHistory(g),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: color.withValues(
                      alpha: 0.12,
                    ),
                    child: Icon(
                      done ? Icons.emoji_events : Icons.flag,
                      color: done ? Colors.amber.shade800 : color,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment:
                          CrossAxisAlignment.start,
                      children: [
                        Text(
                          g.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          g.deadline != null
                              ? 'Hạn: ${DateFormat('dd/MM/yyyy').format(g.deadline!)}'
                              : 'Không thời hạn',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black54,
                          ),
                        ),
                        if (g.createdAt != null)
                          Text(
                            'Ghi nhận: ${DateFormat('dd/MM/yyyy').format(g.createdAt!)}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.grey,
                            ),
                          ),
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(52, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => _addSavings(g),
                    icon: const Icon(Icons.add, size: 15),
                    label: const Text('Nạp', style: TextStyle(fontSize: 13)),
                  ),
                  IconButton(
                    tooltip: 'Xem lịch sử mục tiêu',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    padding: const EdgeInsets.all(5),
                    icon: const Icon(
                      Icons.history,
                      size: 20,
                      color: Color(0xFF1B5E20),
                    ),
                    onPressed: () => _openGoalHistory(g),
                  ),
                  IconButton(
                    tooltip: 'Sửa mục tiêu',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    padding: const EdgeInsets.all(5),
                    icon: const Icon(
                      Icons.edit_outlined,
                      size: 20,
                    ),
                    onPressed: () => _editGoal(g),
                  ),
                  IconButton(
                    tooltip: 'Xóa mục tiêu',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    padding: const EdgeInsets.all(5),
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 20,
                      color: Colors.red,
                    ),
                    onPressed: () => _deleteGoal(g),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: pct,
                  minHeight: 8,
                  color: color,
                  backgroundColor: color.withValues(alpha: 0.15),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Đã có: ${moneyFormat.format(g.savedAmount)} / ${moneyFormat.format(g.targetAmount)}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    '${(g.percent * 100).toStringAsFixed(1)}%',
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      done
                          ? '🎉 Đã hoàn thành mục tiêu tiết kiệm!'
                          : 'Còn thiếu: ${moneyFormat.format(g.remaining)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: done
                            ? Colors.green.shade800
                            : Colors.grey.shade700,
                        fontWeight: done
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.history, size: 14, color: color),
                      const SizedBox(width: 4),
                      Text(
                        'Xem lịch sử',
                        style: TextStyle(
                          fontSize: 12,
                          color: color,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SavingHistoryPage extends StatefulWidget {
  final SavingGoal? initialGoal;
  final List<SavingGoal> allGoals;

  const SavingHistoryPage({
    super.key,
    this.initialGoal,
    this.allGoals = const [],
  });

  @override
  State<SavingHistoryPage> createState() => _SavingHistoryPageState();
}

class _SavingHistoryPageState extends State<SavingHistoryPage> {
  List<SavingGoal> _goals = [];
  List<SavingGoalHistory> _history = [];
  int? _selectedGoalId;
  bool _loading = true;
  String? _error;
  bool _newestFirst = true;

  @override
  void initState() {
    super.initState();
    _goals = List<SavingGoal>.from(widget.allGoals);
    _selectedGoalId = widget.initialGoal?.id;
    _load();
  }

  SavingGoal? get _selectedGoal {
    if (_selectedGoalId == null) return null;
    for (final g in _goals) {
      if (g.id == _selectedGoalId) return g;
    }
    return widget.initialGoal;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final goalsFuture = FinanceRepository.savingGoals();
      List<SavingGoalHistory> historyList = [];
      try {
        historyList = await FinanceRepository.savingGoalHistory(
          goalId: _selectedGoalId,
        );
      } catch (_) {}

      final goals = await goalsFuture;
      if (historyList.isEmpty) {
        final sourceGoals = _selectedGoalId == null
            ? goals
            : goals.where((g) => g.id == _selectedGoalId).toList();
        historyList = sourceGoals
            .where((g) => g.savedAmount > 0 || _selectedGoalId != null)
            .map(
              (g) => SavingGoalHistory(
                id: g.id,
                goalId: g.id,
                goalName: g.name,
                amount: g.savedAmount,
                totalAfter: g.savedAmount,
                note: g.savedAmount > 0
                    ? 'Số tiền tích lũy đã ghi nhận'
                    : 'Khởi tạo mục tiêu tiết kiệm (chưa nạp)',
                createdAt: g.createdAt ?? DateTime.now(),
              ),
            )
            .toList();
      }

      _sortHistory(historyList);
      if (mounted) {
        setState(() {
          _goals = goals;
          _history = historyList;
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

  void _sortHistory(List<SavingGoalHistory> list) {
    list.sort((a, b) {
      final cmp = b.createdAt.compareTo(a.createdAt);
      if (cmp != 0) return _newestFirst ? cmp : -cmp;
      return _newestFirst ? b.id.compareTo(a.id) : a.id.compareTo(b.id);
    });
  }

  void _toggleSort() {
    setState(() {
      _newestFirst = !_newestFirst;
      _sortHistory(_history);
    });
  }

  void _selectGoal(int? goalId) {
    if (_selectedGoalId == goalId) return;
    setState(() => _selectedGoalId = goalId);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final currentGoal = _selectedGoal;
    final totalRecorded = _history.fold<double>(0, (sum, h) => sum + h.amount);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          currentGoal != null
              ? 'Lịch sử: ${currentGoal.name}'
              : 'Lịch sử tiết kiệm',
        ),
        actions: [
          if (_history.isNotEmpty)
            TextButton.icon(
              onPressed: _toggleSort,
              icon: Icon(
                _newestFirst ? Icons.arrow_downward : Icons.arrow_upward,
                size: 16,
                color: const Color(0xFF1B5E20),
              ),
              label: Text(
                _newestFirst ? 'Mới nhất' : 'Cũ nhất',
                style: const TextStyle(color: Color(0xFF1B5E20), fontSize: 13),
              ),
            ),
          IconButton(
            tooltip: 'Tải lại',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_goals.isNotEmpty)
            Container(
              width: double.infinity,
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: ResponsiveContainer(
                maxWidth: 1000,
                padding: EdgeInsets.zero,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Tất cả mục tiêu'),
                        selected: _selectedGoalId == null,
                        onSelected: (_) => _selectGoal(null),
                      ),
                      ..._goals.map(
                        (g) => Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: ChoiceChip(
                            label: Text(g.name),
                            selected: _selectedGoalId == g.id,
                            onSelected: (_) => _selectGoal(g.id),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 12),
                        Text('Đang tải lịch sử tiết kiệm...'),
                      ],
                    ),
                  )
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.error_outline, color: Colors.red, size: 52),
                              const SizedBox(height: 12),
                              const Text(
                                'Không thể tải lịch sử tiết kiệm',
                                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.black54),
                              ),
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: _load,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Thử lại'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ResponsiveContainer(
                          maxWidth: 1000,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: EdgeInsets.zero,
                            children: [
                              if (currentGoal != null)
                                _buildSelectedGoalBanner(currentGoal)
                              else
                                _buildAllGoalsSummaryCard(totalRecorded),
                              const SizedBox(height: 14),
                              Text(
                                currentGoal != null
                                    ? 'Nhật ký tích lũy của "${currentGoal.name}" (${_history.length} lần ghi nhận)'
                                    : 'Tất cả lần ghi nhận tiết kiệm (${_history.length})',
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              if (_history.isEmpty)
                                Card(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(28),
                                    child: Column(
                                      children: [
                                        const Icon(
                                          Icons.history_toggle_off,
                                          size: 56,
                                          color: Colors.grey,
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          currentGoal != null
                                              ? 'Mục tiêu "${currentGoal.name}" chưa có lần nạp tiết kiệm nào.'
                                              : 'Chưa có lịch sử tiết kiệm nào được ghi nhận.',
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(color: Colors.black54),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              else
                                ..._history.map(_buildHistoryCard),
                            ],
                          ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedGoalBanner(SavingGoal g) {
    final pct = g.percent.clamp(0.0, 1.0);
    final done = g.isCompleted;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1B5E20), Color(0xFF2E7D32)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.flag, color: Colors.white, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  g.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${(g.percent * 100).toStringAsFixed(1)}%',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 8,
              color: Colors.greenAccent,
              backgroundColor: Colors.white.withValues(alpha: 0.2),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Đã có: ${moneyFormat.format(g.savedAmount)} / ${moneyFormat.format(g.targetAmount)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  done ? 'Đã hoàn thành' : 'Còn thiếu: ${moneyFormat.format(g.remaining)}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            ],
          ),
          if (g.deadline != null) ...[
            const SizedBox(height: 4),
            Text(
              'Hạn mục tiêu: ${DateFormat('dd/MM/yyyy').format(g.deadline!)}',
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAllGoalsSummaryCard(double totalRecorded) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: const Color(0xFF1B5E20).withValues(alpha: 0.12),
              child: const Icon(Icons.savings, color: Color(0xFF1B5E20)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tổng tích lũy đã ghi nhận',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      moneyFormat.format(totalRecorded),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1B5E20),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Text(
              '${_goals.length} mục tiêu',
              style: const TextStyle(
                fontSize: 13,
                color: Colors.black54,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryCard(SavingGoalHistory item) {
    final isPositive = item.amount >= 0;
    final color = isPositive ? const Color(0xFF2E7D32) : Colors.orange.shade800;
    final timeStr = DateFormat('HH:mm - dd/MM/yyyy').format(item.createdAt.toLocal());

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: color.withValues(alpha: 0.12),
              child: Icon(
                isPositive ? Icons.add_task : Icons.tune,
                color: color,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.goalName,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  if (item.note.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      item.note,
                      style: const TextStyle(fontSize: 13, color: Colors.black87),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    '$timeStr • Lũy kế: ${moneyFormat.format(item.totalAfter)}',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${isPositive ? '+' : ''}${moneyFormat.format(item.amount)}',
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
