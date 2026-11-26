import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/api_client.dart';
import '../core/responsive.dart';
import '../core/session_service.dart';
import '../models/models.dart';
import '../repositories/repositories.dart';
import 'dashboard_page.dart';
import 'transaction_page.dart';

class TransactionDetailPage extends StatefulWidget {
  final MoneyTransaction item;
  const TransactionDetailPage({super.key, required this.item});

  @override
  State<TransactionDetailPage> createState() => _TransactionDetailPageState();
}

class _TransactionDetailPageState extends State<TransactionDetailPage> {
  static const int _relatedPageSize = 3;
  late MoneyTransaction _item;
  List<MoneyTransaction> _related = [];
  int _relatedPage = 1;
  int _relatedTotalPages = 1;
  int _relatedTotalItems = 0;
  bool _loadingRelated = true;
  bool _isAdmin = false;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
    _checkRole();
    _loadRelated();
  }

  Future<void> _checkRole() async {
    final role = await SessionService.role;
    if (mounted) {
      setState(() => _isAdmin = role == 2);
    }
  }

  Future<void> _loadRelated() async {
    setState(() => _loadingRelated = true);
    try {
      final result = await FinanceRepository.transactionsPaged(
        categoryId: _item.categoryId,
        excludeId: _item.id > 0 ? _item.id : null,
        page: _relatedPage,
        pageSize: _relatedPageSize,
      );
      if (mounted) {
        setState(() {
          _related = result.items;
          _relatedTotalPages = result.totalPages;
          _relatedTotalItems = result.totalItems;
          _loadingRelated = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingRelated = false);
    }
  }

  Future<void> _changeRelatedPage(int offset) async {
    final next = _relatedPage + offset;
    if (next < 1 || next > _relatedTotalPages || _loadingRelated) return;
    setState(() => _relatedPage = next);
    await _loadRelated();
  }

  bool get _isApproved => _item.status.toLowerCase() == 'approved';

  Future<void> _edit() async {
    if (!_isAdmin && _isApproved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Giao dịch đã được duyệt, thành viên không thể chỉnh sửa.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => TransactionFormPage(item: _item)),
    );
    if (changed == true && mounted) {
      Navigator.pop(context, true);
    }
  }

  Future<void> _delete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Xóa giao dịch?'),
        content: Text('Bạn có chắc muốn xóa giao dịch "${_item.note.isEmpty ? _item.categoryName : _item.note}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await FinanceRepository.deleteTransaction(_item.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã xóa giao dịch')),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  bool _isLocalFilePath(String path) =>
      !kIsWeb && !path.startsWith('http://') && !path.startsWith('https://') && !path.startsWith('/uploads/');

  void _showImageDialog(String imageSource) {
    final isLocal = _isLocalFilePath(imageSource);
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            InteractiveViewer(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: isLocal
                    ? Image.file(
                        File(imageSource),
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) => Container(
                          padding: const EdgeInsets.all(24),
                          color: Colors.white,
                          child: const Text('Không thể tải ảnh hóa đơn'),
                        ),
                      )
                    : Image.network(
                        imageSource,
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) => Container(
                          padding: const EdgeInsets.all(24),
                          color: Colors.white,
                          child: const Text('Không thể tải ảnh hóa đơn'),
                        ),
                      ),
              ),
            ),
            IconButton.filled(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isIncome = _item.type == TransactionType.income;
    final color = isIncome ? const Color(0xFF2E7D32) : const Color(0xFFC62828);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chi tiết giao dịch'),
        actions: [
          IconButton(
            tooltip: 'Sửa',
            icon: const Icon(Icons.edit_outlined),
            onPressed: _edit,
          ),
          IconButton(
            tooltip: 'Xóa',
            icon: const Icon(Icons.delete_outline, color: Colors.red),
            onPressed: _delete,
          ),
        ],
      ),
      body: ResponsiveContainer(
        maxWidth: 1100,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 820;
                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 6,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildAmountBanner(isIncome, color),
                            const SizedBox(height: 16),
                            _buildInfoCard(color),
                            if (_item.receiptUrl != null && _item.receiptUrl!.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              _buildReceiptSection(context),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        flex: 5,
                        child: _buildRelatedSection(context),
                      ),
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildAmountBanner(isIncome, color),
                    const SizedBox(height: 20),
                    _buildInfoCard(color),
                    if (_item.receiptUrl != null && _item.receiptUrl!.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      _buildReceiptSection(context),
                    ],
                    const SizedBox(height: 24),
                    _buildRelatedSection(context),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAmountBanner(bool isIncome, Color color) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isIncome
              ? [const Color(0xFF1B5E20), const Color(0xFF2E7D32)]
              : [const Color(0xFFB71C1C), const Color(0xFFC62828)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: Colors.white.withValues(alpha: 0.2),
            child: Icon(
              isIncome ? Icons.arrow_downward : Icons.arrow_upward,
              color: Colors.white,
              size: 32,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            isIncome ? 'KHOẢN THU' : 'KHOẢN CHI',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 13,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${isIncome ? '+' : '-'}${moneyFormat.format(_item.amount)}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (_item.note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _item.note,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInfoCard(Color color) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          children: [
            _infoRow(
              icon: Icons.category,
              title: 'Danh mục',
              value: _item.categoryName,
              color: color,
            ),
            const Divider(height: 16),
            _infoRow(
              icon: Icons.calendar_today,
              title: 'Ngày giao dịch',
              value: DateFormat('HH:mm - dd/MM/yyyy').format(_item.date),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReceiptSection(BuildContext context) {
    final rawUrl = _item.receiptUrl!;
    final isLocal = _isLocalFilePath(rawUrl);
    final displaySource = isLocal ? rawUrl : '${ApiClient.baseUrl}$rawUrl';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Hóa đơn / Chứng từ đính kèm',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 8),
        Card(
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: InkWell(
            onTap: () => _showImageDialog(displaySource),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                isLocal
                    ? Image.file(
                        File(rawUrl),
                        height: 200,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Container(
                          height: 120,
                          color: Colors.grey.shade200,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.broken_image, color: Colors.grey),
                              SizedBox(width: 8),
                              Flexible(child: Text('Không tìm thấy ảnh trên thiết bị')),
                            ],
                          ),
                        ),
                      )
                    : Image.network(
                        displaySource,
                        height: 200,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Container(
                          height: 120,
                          color: Colors.grey.shade200,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.broken_image, color: Colors.grey),
                              SizedBox(width: 8),
                              Flexible(child: Text('Không tìm thấy ảnh trên server')),
                            ],
                          ),
                        ),
                      ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
                      const Icon(Icons.zoom_in, size: 18, color: Colors.grey),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Chạm để xem ảnh phóng to',
                          style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRelatedSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.auto_awesome_motion, size: 20, color: Color(0xFF1B5E20)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Giao dịch liên quan (${_item.categoryName})',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_loadingRelated)
          const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
        else if (_related.isEmpty)
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: Text('Không có giao dịch khác trong danh mục này.')),
            ),
          )
        else
          ..._related.map((rel) {
            final isInc = rel.type == TransactionType.income;
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: (isInc ? Colors.green : Colors.red).withValues(alpha: 0.12),
                  child: Icon(
                    isInc ? Icons.south_west : Icons.north_east,
                    color: isInc ? Colors.green : Colors.red,
                    size: 20,
                  ),
                ),
                title: Text(
                  rel.note.isEmpty ? rel.categoryName : rel.note,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(DateFormat('dd/MM/yyyy').format(rel.date)),
                trailing: Text(
                  '${isInc ? '+' : '-'}${moneyFormat.format(rel.amount)}',
                  style: TextStyle(
                    color: isInc ? Colors.green : Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onTap: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(builder: (_) => TransactionDetailPage(item: rel)),
                  );
                },
              ),
            );
          }),
        if (_related.isNotEmpty || _relatedTotalPages > 1) ...[
          const SizedBox(height: 8),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: _relatedPage > 1 && !_loadingRelated
                        ? () => _changeRelatedPage(-1)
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
                          'Trang $_relatedPage/${_relatedTotalPages < 1 ? 1 : _relatedTotalPages}',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        if (_relatedTotalItems > 0)
                          Text(
                            'Tổng $_relatedTotalItems giao dịch',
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
                    onPressed: _relatedPage < _relatedTotalPages && !_loadingRelated
                        ? () => _changeRelatedPage(1)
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

  Widget _infoRow({
    required IconData icon,
    required String title,
    required String value,
    Color? color,
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: (color ?? const Color(0xFF1B5E20)).withValues(alpha: 0.1),
            child: Icon(icon, size: 20, color: color ?? const Color(0xFF1B5E20)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: valueColor ?? Colors.black87,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

