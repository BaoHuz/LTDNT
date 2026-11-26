import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../core/responsive.dart';
import '../database/local_database.dart';
import '../models/models.dart';
import '../repositories/repositories.dart';
import 'dashboard_page.dart';
import 'transaction_detail_page.dart';

class TransactionPage extends StatefulWidget {
  final int? initialCategoryId;
  const TransactionPage({super.key, this.initialCategoryId});
  @override
  State<TransactionPage> createState() => TransactionPageState();
}

class TransactionPageState extends State<TransactionPage> {
  final _search = TextEditingController();
  static const _pageSize = 20;
  List<MoneyTransaction> _items = [];
  List<FinanceCategory> _categories = [];
  int _page = 1;
  int _totalPages = 1;
  int? _categoryId;
  TransactionType? _type;
  DateTime? _from;
  DateTime? _to;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _categoryId = widget.initialCategoryId;
    _loadCategories();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void filterByCategory(int? categoryId) {
    setState(() {
      _categoryId = categoryId;
      _page = 1;
    });
    _load();
  }

  Future<void> _loadCategories() async {
    try {
      final cats = await FinanceRepository.categories();
      if (mounted) {
        setState(() => _categories = cats);
      }
    } catch (_) {}
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final result = await FinanceRepository.transactionsPaged(
        search: _search.text,
        page: _page,
        pageSize: _pageSize,
        type: _type,
        categoryId: _categoryId,
        from: _from,
        to: _to,
      );
      if (mounted) {
        setState(() {
          _items = result.items;
          _totalPages = result.totalPages;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _setType(TransactionType? type) {
    setState(() {
      _type = type;
      _page = 1;
    });
    _load();
  }

  void _setCategory(int? categoryId) {
    setState(() {
      _categoryId = categoryId;
      _page = 1;
    });
    _load();
  }

  Future<void> _selectDates() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: _from == null || _to == null
          ? null
          : DateTimeRange(start: _from!, end: _to!),
    );
    if (!mounted || range == null) return;
    setState(() {
      _from = range.start;
      _to = range.end;
      _page = 1;
    });
    _load();
  }

  Future<void> _selectSingleDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _from ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (!mounted || picked == null) return;
    setState(() {
      _from = DateTime(picked.year, picked.month, picked.day);
      _to = DateTime(picked.year, picked.month, picked.day);
      _page = 1;
    });
    _load();
  }

  Future<void> _selectMonth() async {
    final now = DateTime.now();
    int selectedYear = (_from ?? now).year;
    int selectedMonth = (_from ?? now).month;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('Lọc theo tháng/năm'),
          content: SingleChildScrollView(
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: selectedMonth,
                    decoration: const InputDecoration(labelText: 'Tháng'),
                    items: List.generate(
                      12,
                      (i) => DropdownMenuItem(
                        value: i + 1,
                        child: Text('Tháng ${i + 1}', overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    onChanged: (v) {
                      if (v != null) setDialog(() => selectedMonth = v);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: selectedYear,
                    decoration: const InputDecoration(labelText: 'Năm'),
                    items: List.generate(
                      7,
                      (i) {
                        final y = now.year - 5 + i;
                        return DropdownMenuItem(
                          value: y,
                          child: Text('$y', overflow: TextOverflow.ellipsis),
                        );
                      },
                    ),
                    onChanged: (v) {
                      if (v != null) setDialog(() => selectedYear = v);
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hủy')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Áp dụng')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _from = DateTime(selectedYear, selectedMonth, 1);
      _to = DateTime(selectedYear, selectedMonth + 1, 0);
      _page = 1;
    });
    _load();
  }

  Future<void> _selectYear() async {
    final now = DateTime.now();
    int selectedYear = (_from ?? now).year;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('Lọc theo năm'),
          content: DropdownButtonFormField<int>(
            isExpanded: true,
            initialValue: selectedYear,
            decoration: const InputDecoration(labelText: 'Chọn năm'),
            items: List.generate(
              7,
              (i) {
                final y = now.year - 5 + i;
                return DropdownMenuItem(value: y, child: Text('Năm $y'));
              },
            ),
            onChanged: (v) {
              if (v != null) setDialog(() => selectedYear = v);
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hủy')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Áp dụng')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _from = DateTime(selectedYear, 1, 1);
      _to = DateTime(selectedYear, 12, 31);
      _page = 1;
    });
    _load();
  }

  void _clearDates() {
    setState(() {
      _from = null;
      _to = null;
      _page = 1;
    });
    _load();
  }

  void _changePage(int offset) {
    final nextPage = _page + offset;
    if (nextPage < 1) return;
    setState(() => _page = nextPage);
    _load();
  }

  Future<void> _openCreate() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const TransactionFormPage()),
    );
    if (changed == true) _load();
  }

  Future<void> _openDetail(MoneyTransaction item) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => TransactionDetailPage(item: item)),
    );
    if (changed == true) _load();
  }

  Future<void> _delete(MoneyTransaction item) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Xóa giao dịch?'),
        content: Text(item.note.isEmpty ? item.categoryName : item.note),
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
    ) ?? false;
    if (!yes) return;
    try {
      await FinanceRepository.deleteTransaction(item.id);
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 750;
          return Column(
            children: [

              ResponsiveContainer(
                maxWidth: 1050,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: isWide
                    ? Row(
                        children: [
                          Expanded(
                            flex: 6,
                            child: _buildSearchField(),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 5,
                            child: _buildCategoryDropdown(),
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          _buildSearchField(),
                          const SizedBox(height: 8),
                          _buildCategoryDropdown(),
                        ],
                      ),
              ),

              ResponsiveContainer(
                maxWidth: 1050,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Tất cả'),
                        selected: _type == null,
                        onSelected: (_) => _setType(null),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Khoản thu'),
                        selected: _type == TransactionType.income,
                        selectedColor: const Color(0xFFC8E6C9),
                        onSelected: (_) => _setType(TransactionType.income),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Khoản chi'),
                        selected: _type == TransactionType.expense,
                        selectedColor: const Color(0xFFFFCDD2),
                        onSelected: (_) => _setType(TransactionType.expense),
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: const Icon(Icons.today, size: 16),
                        label: const Text('Theo ngày'),
                        onPressed: _selectSingleDay,
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: const Icon(Icons.calendar_view_month, size: 16),
                        label: const Text('Theo tháng'),
                        onPressed: _selectMonth,
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: const Icon(Icons.event_note, size: 16),
                        label: const Text('Theo năm'),
                        onPressed: _selectYear,
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: const Icon(Icons.date_range, size: 16),
                        label: Text(
                          _from == null || _to == null
                              ? 'Khoảng ngày'
                              : '${DateFormat('dd/MM/yyyy').format(_from!)} - ${DateFormat('dd/MM/yyyy').format(_to!)}',
                        ),
                        onPressed: _selectDates,
                      ),
                      if (_from != null)
                        IconButton(
                          tooltip: 'Xóa lọc ngày',
                          onPressed: _clearDates,
                          icon: const Icon(Icons.close, size: 18),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),

              if (_loading) const LinearProgressIndicator(),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(_error!, style: const TextStyle(color: Colors.red)),
                ),

              Expanded(
                child: RefreshIndicator(
                  onRefresh: _load,
                  child: _items.isEmpty
                      ? ListView(
                          children: const [
                            SizedBox(height: 120),
                            Icon(Icons.receipt_long, size: 64, color: Colors.grey),
                            SizedBox(height: 12),
                            Center(child: Text('Không tìm thấy giao dịch nào.')),
                          ],
                        )
                      : ResponsiveContainer(
                          maxWidth: 1050,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            itemCount: _items.length,
                            itemBuilder: (_, i) {
                              final item = _items[i];
                              final income = item.type == TransactionType.income;
                              return Dismissible(
                                key: ValueKey('${item.id}-${item.clientId}'),
                                direction: item.id > 0
                                    ? DismissDirection.endToStart
                                    : DismissDirection.none,
                                confirmDismiss: (_) async {
                                  await _delete(item);
                                  return false;
                                },
                                background: Container(
                                  alignment: Alignment.centerRight,
                                  padding: const EdgeInsets.only(right: 24),
                                  margin: const EdgeInsets.symmetric(vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.red,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: const Icon(Icons.delete, color: Colors.white),
                                ),
                                child: Card(
                                  margin: const EdgeInsets.symmetric(vertical: 4),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: ListTile(
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                                    onTap: () => _openDetail(item),
                                    leading: CircleAvatar(
                                      radius: 22,
                                      backgroundColor: (income ? Colors.green : Colors.red)
                                          .withValues(alpha: 0.12),
                                      child: Icon(
                                        income ? Icons.south_west : Icons.north_east,
                                        color: income ? Colors.green : Colors.red,
                                        size: 20,
                                      ),
                                    ),
                                    title: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            item.note.isEmpty ? item.categoryName : item.note,
                                            style: const TextStyle(fontWeight: FontWeight.bold),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (item.receiptUrl != null && item.receiptUrl!.isNotEmpty)
                                          const Padding(
                                            padding: EdgeInsets.only(left: 4),
                                            child: Icon(Icons.receipt, size: 16, color: Colors.blueGrey),
                                          ),
                                      ],
                                    ),
                                    subtitle: Text(
                                      '${item.categoryName} • ${DateFormat('dd/MM/yyyy').format(item.date)}${item.synced ? "" : " • Chờ sync"}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: item.synced ? Colors.black54 : Colors.orange.shade800,
                                      ),
                                    ),
                                    trailing: ConstrainedBox(
                                      constraints: const BoxConstraints(maxWidth: 130),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerRight,
                                        child: Text(
                                          '${income ? '+' : '-'}${moneyFormat.format(item.amount)}',
                                          style: TextStyle(
                                            color: income ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ),
                                    ),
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
                        onPressed: _page > 1 ? () => _changePage(-1) : null,
                        icon: const Icon(Icons.chevron_left, size: 18),
                        label: const Text('Trang trước'),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Trang $_page/${_totalPages < 1 ? 1 : _totalPages}',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: _page < _totalPages ? () => _changePage(1) : null,
                        icon: const Icon(Icons.chevron_right, size: 18),
                        label: const Text('Trang sau'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_transaction',
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        onPressed: _openCreate,
        icon: const Icon(Icons.add),
        label: const Text('Ghi chép'),
      ),
    );
  }

  Widget _buildSearchField() {
    return TextField(
      controller: _search,
      textInputAction: TextInputAction.search,
      onSubmitted: (_) {
        setState(() => _page = 1);
        _load();
      },
      decoration: InputDecoration(
        hintText: 'Tìm theo ghi chú, danh mục...',
        prefixIcon: const Icon(Icons.search),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        suffixIcon: _search.text.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _search.clear();
                  setState(() => _page = 1);
                  _load();
                },
              )
            : IconButton(
                icon: const Icon(Icons.arrow_forward),
                onPressed: () {
                  setState(() => _page = 1);
                  _load();
                },
              ),
      ),
    );
  }

  Widget _buildCategoryDropdown() {
    return DropdownButtonFormField<int?>(
      key: ValueKey(_categoryId),
      isExpanded: true,
      initialValue: _categories.any((c) => c.id == _categoryId) ? _categoryId : null,
      decoration: InputDecoration(
        labelText: 'Lọc theo danh mục',
        prefixIcon: const Icon(Icons.category_outlined, size: 20),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        suffixIcon: _categoryId != null
            ? IconButton(
                tooltip: 'Xóa lọc danh mục',
                icon: const Icon(Icons.clear, size: 18),
                onPressed: () => _setCategory(null),
              )
            : null,
      ),
      items: [
        const DropdownMenuItem<int?>(
          value: null,
          child: Text('Tất cả danh mục', overflow: TextOverflow.ellipsis),
        ),
        ..._categories.map(
          (c) => DropdownMenuItem<int?>(
            value: c.id,
            child: Text(
              '${c.name} (${c.type == TransactionType.income ? "Thu" : "Chi"})',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
      onChanged: _setCategory,
    );
  }
}

class TransactionFormPage extends StatefulWidget {
  final MoneyTransaction? item;
  const TransactionFormPage({super.key, this.item});
  @override
  State<TransactionFormPage> createState() => _TransactionFormPageState();
}

class _TransactionFormPageState extends State<TransactionFormPage> {
  final _key = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  List<FinanceCategory> _categories = [];
  int? _categoryId;
  TransactionType _type = TransactionType.expense;
  DateTime _date = DateTime.now();
  XFile? _receipt;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    if (item != null) {
      _amount.text = item.amount.toStringAsFixed(0);
      _note.text = item.note;
      _categoryId = item.categoryId;
      _type = item.type;
      _date = item.date;
    }
    _loadOptions();
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    var cats = await FinanceRepository.categories(type: _type);
    if (cats.isEmpty) {
      cats = await LocalDatabase.instance.categories(type: _type);
    }
    if (!mounted) return;
    setState(() {
      _categories = cats;
      if (!_categories.any((e) => e.id == _categoryId)) {
        _categoryId = _categories.isEmpty ? null : _categories.first.id;
      }
      _loading = false;
    });
  }

  Future<void> _changeType(TransactionType type) async {
    setState(() {
      _type = type;
      _categoryId = null;
      _loading = true;
    });
    await _loadOptions();
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) {
      return;
    }
    if (_categoryId == null || _categories.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng chọn danh mục cho giao dịch.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      var receiptUrl = widget.item?.receiptUrl;
      if (_receipt != null) {
        receiptUrl = await FinanceRepository.uploadReceipt(_receipt!);
      }
      final category = _categories.firstWhere(
        (e) => e.id == _categoryId,
        orElse: () => _categories.first,
      );
      final value = MoneyTransaction(
        id: widget.item?.id ?? -DateTime.now().microsecondsSinceEpoch,
        clientId: widget.item?.clientId ?? FinanceRepository.newClientId(),
        categoryId: category.id,
        categoryName: category.name,
        type: _type,
        amount: double.parse(_amount.text.replaceAll(',', '').replaceAll('.', '')),
        note: _note.text.trim(),
        date: _date,
        receiptUrl: receiptUrl,
        status: widget.item?.status ?? 'Pending',
        synced: widget.item != null,
      );
      if (widget.item == null) {
        final synced = await FinanceRepository.addTransaction(value);
        if (mounted && !synced) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Đã lưu SQLite, sẽ tự động đồng bộ khi có mạng.'),
            ),
          );
        }
      } else {
        final synced = await FinanceRepository.updateTransaction(value);
        if (mounted && !synced) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Đã lưu bản sửa vào SQLite, sẽ tự động đồng bộ khi có mạng.'),
            ),
          );
        }
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.item == null ? 'Thêm giao dịch mới' : 'Sửa giao dịch'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Card(
                    elevation: 1,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: const BorderSide(color: Color(0xFFE8ECE5)),
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 360 ? 16 : 24),
                      child: Form(
                        key: _key,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [

                            SegmentedButton<TransactionType>(
                              style: SegmentedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                              ),
                              segments: const [
                                ButtonSegment(
                                  value: TransactionType.expense,
                                  label: Text('Khoản chi (-)', style: TextStyle(fontWeight: FontWeight.bold)),
                                  icon: Icon(Icons.arrow_upward, color: Colors.red),
                                ),
                                ButtonSegment(
                                  value: TransactionType.income,
                                  label: Text('Khoản thu (+)', style: TextStyle(fontWeight: FontWeight.bold)),
                                  icon: Icon(Icons.arrow_downward, color: Colors.green),
                                ),
                              ],
                              selected: {_type},
                              onSelectionChanged: (v) => _changeType(v.first),
                            ),
                            const SizedBox(height: 20),


                            TextFormField(
                              controller: _amount,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                              decoration: const InputDecoration(
                                labelText: 'Số tiền',
                                suffixText: 'VND',
                                prefixIcon: Icon(Icons.payments_outlined),
                              ),
                              validator: (v) =>
                                  (double.tryParse(v?.replaceAll(',', '').replaceAll('.', '') ?? '') ?? 0) > 0
                                      ? null
                                      : 'Số tiền phải lớn hơn 0',
                            ),
                            const SizedBox(height: 16),


                            DropdownButtonFormField<int>(
                              isExpanded: true,
                              initialValue: _categoryId,
                              decoration: const InputDecoration(
                                labelText: 'Danh mục',
                                prefixIcon: Icon(Icons.category_outlined),
                              ),
                              items: _categories
                                  .map(
                                    (e) => DropdownMenuItem(
                                      value: e.id,
                                      child: Text(
                                        e.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) => setState(() => _categoryId = v),
                            ),
                            const SizedBox(height: 16),


                            TextFormField(
                              controller: _note,
                              maxLength: 500,
                              decoration: const InputDecoration(
                                labelText: 'Ghi chú (tùy chọn)',
                                prefixIcon: Icon(Icons.edit_note),
                              ),
                            ),
                            const SizedBox(height: 8),


                            Card(
                              elevation: 0,
                              color: const Color(0xFFF7F9F6),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: const BorderSide(color: Color(0xFFE8ECE5)),
                              ),
                              child: ListTile(
                                leading: const Icon(Icons.calendar_month, color: Color(0xFF1B5E20)),
                                title: const Text('Ngày giao dịch'),
                                subtitle: Text(
                                  '${['', 'Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ Nhật'][_date.weekday]}, ${DateFormat('dd/MM/yyyy').format(_date)}',
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () async {
                                  final value = await showDatePicker(
                                    context: context,
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime(2100),
                                    initialDate: _date,
                                  );
                                  if (value != null) setState(() => _date = value);
                                },
                              ),
                            ),
                            const SizedBox(height: 12),


                            Card(
                              elevation: 0,
                              color: const Color(0xFFF7F9F6),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: const BorderSide(color: Color(0xFFE8ECE5)),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Row(
                                      children: [
                                        Icon(Icons.photo_camera_outlined, color: Color(0xFF1B5E20)),
                                        SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Hóa đơn / Chứng từ kèm theo',
                                            style: TextStyle(fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    if (_receipt != null)
                                      Padding(
                                        padding: const EdgeInsets.only(bottom: 8),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.check_circle, color: Colors.green, size: 18),
                                            const SizedBox(width: 6),
                                            Expanded(child: Text(_receipt!.name, style: const TextStyle(fontSize: 13))),
                                            IconButton(
                                              icon: const Icon(Icons.close, size: 18),
                                              onPressed: () => setState(() => _receipt = null),
                                            ),
                                          ],
                                        ),
                                      ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(double.infinity, 44),
                                      ),
                                      onPressed: () async {
                                        final value = await ImagePicker().pickImage(
                                          source: ImageSource.gallery,
                                          imageQuality: 80,
                                        );
                                        if (value != null) setState(() => _receipt = value);
                                      },
                                      icon: const Icon(Icons.add_photo_alternate_outlined),
                                      label: Text(_receipt == null ? 'Chọn ảnh từ thư viện' : 'Thay đổi ảnh khác'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 24),


                            FilledButton.icon(
                              onPressed: _saving ? null : _save,
                              icon: _saving
                                  ? const SizedBox.square(
                                      dimension: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Icon(Icons.save),
                              label: Text(_saving ? 'Đang lưu giao dịch...' : 'Lưu giao dịch'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
