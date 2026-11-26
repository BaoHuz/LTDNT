import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api_client.dart';
import '../core/responsive.dart';
import '../core/session_service.dart';
import '../models/models.dart';
import '../repositories/repositories.dart';

class CategoryPage extends StatefulWidget {
  const CategoryPage({super.key});
  @override
  State<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends State<CategoryPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<FinanceCategory> _items = [];
  bool _loading = true;
  bool _isAdmin = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _checkRole();
    _load();
  }

  Future<void> _checkRole() async {
    final role = await SessionService.role;
    if (mounted) {
      setState(() => _isAdmin = role == 2);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final v = await FinanceRepository.categories();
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

  Color _parseColor(String hex) {
    try {
      return Color(int.parse(hex.replaceFirst('#', '0xFF')));
    } catch (_) {
      return const Color(0xFF607D8B);
    }
  }

  Future<void> _edit([FinanceCategory? item]) async {
    final name = TextEditingController(text: item?.name);
    var type = item?.type ?? (_tabController.index == 0 ? TransactionType.expense : TransactionType.income);
    var isSystemCategory = item?.system ?? false;
    var currentImageUrl = item?.imageUrl;
    XFile? pickedImage;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text(item == null ? 'Thêm danh mục mới' : 'Sửa danh mục'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(
                    labelText: 'Tên danh mục',
                    hintText: 'Ví dụ: Cà phê, Tiền điện...',
                  ),
                ),
                const SizedBox(height: 16),
                SegmentedButton<TransactionType>(
                  style: SegmentedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  segments: const [
                    ButtonSegment(
                      value: TransactionType.expense,
                      label: Text('Khoản chi'),
                    ),
                    ButtonSegment(
                      value: TransactionType.income,
                      label: Text('Khoản thu'),
                    ),
                  ],
                  selected: {type},
                  onSelectionChanged: (v) => setDialog(() => type = v.first),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Hình ảnh danh mục (tùy chọn)',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      if (pickedImage != null)
                        Row(
                          children: [
                            const Icon(Icons.check_circle, color: Colors.green, size: 18),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                pickedImage!.name,
                                style: const TextStyle(fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Bỏ ảnh vừa chọn',
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () => setDialog(() => pickedImage = null),
                            ),
                          ],
                        )
                      else if (currentImageUrl != null && currentImageUrl!.isNotEmpty)
                        Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                '${ApiClient.baseUrl}$currentImageUrl',
                                width: 42,
                                height: 42,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const Icon(Icons.image, size: 32),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Đang có ảnh danh mục',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Xóa ảnh hiện tại',
                              icon: const Icon(Icons.delete_outline, color: Colors.red, size: 18),
                              onPressed: () => setDialog(() => currentImageUrl = null),
                            ),
                          ],
                        ),
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final file = await ImagePicker().pickImage(
                            source: ImageSource.gallery,
                            imageQuality: 80,
                          );
                          if (file != null) {
                            setDialog(() => pickedImage = file);
                          }
                        },
                        icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                        label: Text(
                          pickedImage != null || (currentImageUrl != null && currentImageUrl!.isNotEmpty)
                              ? 'Chọn ảnh khác'
                              : 'Chọn ảnh từ thư viện',
                        ),
                      ),
                    ],
                  ),
                ),
                if (_isAdmin && item == null) ...[
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Danh mục hệ thống (dùng chung)',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Hiển thị cho tất cả thành viên',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: isSystemCategory,
                    onChanged: (val) => setDialog(() => isSystemCategory = val),
                  ),
                ],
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
    if (ok != true || name.text.trim().isEmpty) return;
    try {
      var finalImageUrl = currentImageUrl;
      if (pickedImage != null) {
        finalImageUrl = await FinanceRepository.uploadCategoryImage(pickedImage!);
      }
      final value = FinanceCategory(
        id: item?.id ?? 0,
        name: name.text.trim(),
        type: type,
        icon: item?.icon ?? 'category',
        colorHex: item?.colorHex ?? '#2E7D32',
        system: isSystemCategory,
        imageUrl: finalImageUrl,
      );
      if (item == null) {
        if (_isAdmin && isSystemCategory) {
          await FinanceRepository.addSystemCategory(value);
        } else {
          await FinanceRepository.addCategory(value);
        }
      } else {
        await FinanceRepository.updateCategory(value);
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _delete(FinanceCategory item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa danh mục?'),
        content: Text(
          'Danh mục "${item.name}" sẽ bị xóa nếu chưa có giao dịch nào sử dụng.',
        ),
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
    if (!mounted || confirmed != true) return;

    try {
      await FinanceRepository.deleteCategory(item.id);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Widget _buildList(TransactionType type) {
    final filtered = _items.where((e) => e.type == type).toList();
    if (filtered.isEmpty) {
      return Center(
        child: Text(
          type == TransactionType.expense ? 'Chưa có danh mục chi nào' : 'Chưa có danh mục thu nào',
          style: const TextStyle(color: Colors.black54),
        ),
      );
    }

    return ResponsiveContainer(
      maxWidth: 1050,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 720;
          if (isWide) {
            return SingleChildScrollView(
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                children: filtered.map((cat) {
                  return SizedBox(
                    width: (constraints.maxWidth - 12) / 2,
                    child: _buildCategoryItem(cat, type),
                  );
                }).toList(),
              ),
            );
          }

          return ListView.builder(
            padding: EdgeInsets.zero,
            itemCount: filtered.length,
            itemBuilder: (_, i) => _buildCategoryItem(filtered[i], type),
          );
        },
      ),
    );
  }

  Widget _buildCategoryItem(FinanceCategory cat, TransactionType type) {
    final catColor = _parseColor(cat.colorHex);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        leading: cat.imageUrl != null && cat.imageUrl!.isNotEmpty
            ? ClipOval(
                child: Image.network(
                  '${ApiClient.baseUrl}${cat.imageUrl}',
                  width: 40,
                  height: 40,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => CircleAvatar(
                    backgroundColor: catColor.withValues(alpha: 0.15),
                    child: Icon(
                      type == TransactionType.income ? Icons.arrow_downward : Icons.arrow_upward,
                      color: catColor,
                      size: 20,
                    ),
                  ),
                ),
              )
            : CircleAvatar(
                backgroundColor: catColor.withValues(alpha: 0.15),
                child: Icon(
                  type == TransactionType.income ? Icons.arrow_downward : Icons.arrow_upward,
                  color: catColor,
                  size: 20,
                ),
              ),
        title: Text(
          cat.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: cat.system && !_isAdmin
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_outlined, size: 20),
                    onPressed: () => _edit(cat),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.delete_outline, size: 20, color: Colors.red),
                    onPressed: () => _delete(cat),
                  ),
                ],
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Danh mục thu/chi'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: const Color(0xFF1B5E20),
          labelColor: const Color(0xFF1B5E20),
          unselectedLabelColor: Colors.grey,
          tabs: const [
            Tab(icon: Icon(Icons.arrow_upward, color: Colors.red), text: 'Khoản chi'),
            Tab(icon: Icon(Icons.arrow_downward, color: Colors.green), text: 'Khoản thu'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildList(TransactionType.expense),
                _buildList(TransactionType.income),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_category',
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Thêm danh mục'),
      ),
    );
  }
}
