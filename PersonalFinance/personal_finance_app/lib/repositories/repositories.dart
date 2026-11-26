import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../core/api_client.dart';
import '../core/session_service.dart';
import '../database/local_database.dart';
import '../models/models.dart';

class AuthRepository {
  static Future<LoginResult> login(String email, String password) async {
    try {
      final data = await ApiClient.post('/api/auth/login', {
        'email': email.trim(),
        'password': password,
      }, authenticated: false);
      final result = LoginResult.fromMap(Map<String, dynamic>.from(data));
      if (result.success && result.token != null) {
        await SessionService.save(
          token: result.token!,
          email: result.email!,
          name: result.displayName!,
          role: result.role ?? 1,
        );
      }
      return result;
    } on ApiException catch (e) {
      if (!e.isNetworkError) rethrow;
      final cleanEmail = email.trim().toLowerCase();
      final displayName = cleanEmail.split('@').first;
      await SessionService.save(
        token: 'offline-local-token',
        email: cleanEmail,
        name: displayName,
        role: 1,
      );
      return LoginResult(
        success: true,
        message: 'Đăng nhập chế độ ngoại tuyến trên điện thoại.',
        token: 'offline-local-token',
        email: cleanEmail,
        displayName: displayName,
        role: 1,
      );
    } catch (_) {
      final cleanEmail = email.trim().toLowerCase();
      final displayName = cleanEmail.split('@').first;
      await SessionService.save(
        token: 'offline-local-token',
        email: cleanEmail,
        name: displayName,
        role: 1,
      );
      return LoginResult(
        success: true,
        message: 'Đăng nhập chế độ ngoại tuyến trên điện thoại.',
        token: 'offline-local-token',
        email: cleanEmail,
        displayName: displayName,
        role: 1,
      );
    }
  }

  static Future<LoginResult> register(
    String name,
    String email,
    String password,
  ) async {
    try {
      final data = await ApiClient.post('/api/auth/register', {
        'displayName': name.trim(),
        'email': email.trim(),
        'password': password,
      }, authenticated: false);
      final result = LoginResult.fromMap(Map<String, dynamic>.from(data));
      if (!result.success) {
        throw ApiException(
          result.message.isNotEmpty
              ? result.message
              : 'Đăng ký tài khoản thất bại.',
          400,
        );
      }
      if (result.token != null) {
        await SessionService.save(
          token: result.token!,
          email: result.email!,
          name: result.displayName!,
          role: result.role ?? 1,
        );
      }
      return result;
    } on ApiException catch (e) {
      if (!e.isNetworkError) rethrow;
      final cleanEmail = email.trim().toLowerCase();
      final cleanName = name.trim().isEmpty
          ? cleanEmail.split('@').first
          : name.trim();
      await SessionService.save(
        token: 'offline-local-token',
        email: cleanEmail,
        name: cleanName,
        role: 1,
      );
      return LoginResult(
        success: true,
        message: 'Tạo tài khoản lưu trực tiếp trên điện thoại.',
        token: 'offline-local-token',
        email: cleanEmail,
        displayName: cleanName,
        role: 1,
      );
    } catch (_) {
      final cleanEmail = email.trim().toLowerCase();
      final cleanName = name.trim().isEmpty
          ? cleanEmail.split('@').first
          : name.trim();
      await SessionService.save(
        token: 'offline-local-token',
        email: cleanEmail,
        name: cleanName,
        role: 1,
      );
      return LoginResult(
        success: true,
        message: 'Tạo tài khoản lưu trực tiếp trên điện thoại.',
        token: 'offline-local-token',
        email: cleanEmail,
        displayName: cleanName,
        role: 1,
      );
    }
  }

  static Future<void> changePassword(String current, String next) =>
      ApiClient.post('/api/auth/change-password', {
        'currentPassword': current,
        'newPassword': next,
      });

  static Future<Map<String, dynamic>> getProfile() async =>
      Map<String, dynamic>.from(await ApiClient.get('/api/auth/profile'));

  static Future<void> updateProfile(String displayName) async {
    try {
      await ApiClient.put('/api/auth/profile', {
        'displayName': displayName.trim(),
      });
    } on ApiException catch (e) {
      if (!e.isNetworkError) rethrow;
    }
    final token = await SessionService.token;
    final email = await SessionService.email;
    final role = await SessionService.role;
    if (token != null && email != null) {
      await SessionService.save(
        token: token,
        email: email,
        name: displayName.trim(),
        role: role,
      );
    }
  }

  static Future<LoginResult> googleLogin({
    String? idToken,
    String? accessToken,
  }) async {
    final data = await ApiClient.post('/api/auth/google', {
      if (idToken != null && idToken.isNotEmpty) 'idToken': idToken,
      if (accessToken != null && accessToken.isNotEmpty)
        'accessToken': accessToken,
    }, authenticated: false);
    final result = LoginResult.fromMap(Map<String, dynamic>.from(data));
    if (!result.success) {
      throw ApiException(
        result.message.isNotEmpty
            ? result.message
            : 'Đăng nhập Google thất bại.',
        401,
      );
    }
    if (result.token != null) {
      await SessionService.save(
        token: result.token!,
        email: result.email!,
        name: result.displayName!,
        role: result.role ?? 1,
      );
    }
    return result;
  }

  static Future<Map<String, dynamic>> forgotPassword(String email) async =>
      Map<String, dynamic>.from(
        await ApiClient.post('/api/auth/forgot-password', {
          'email': email.trim(),
        }, authenticated: false),
      );

  static Future<void> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) => ApiClient.post('/api/auth/reset-password', {
    'email': email.trim(),
    'otp': otp.trim(),
    'newPassword': newPassword,
  }, authenticated: false);
}

class FinanceRepository {
  static final _db = LocalDatabase.instance;

  static Future<List<FinanceCategory>> categories({
    TransactionType? type,
  }) async {
    try {
      final suffix = type == null ? '' : '?type=${typeToApi(type)}';
      final data = List<dynamic>.from(
        await ApiClient.get('/api/categories$suffix'),
      );
      final values = data
          .map((e) => FinanceCategory.fromMap(Map<String, dynamic>.from(e)))
          .toList();
      if (type == null && values.isNotEmpty) {
        try {
          await _db.replaceCategories(values);
        } catch (_) {}
      }
      final localAll = await _db.categories(type: type);
      return localAll.isNotEmpty ? localAll : values;
    } catch (_) {
      return await _db.categories(type: type);
    }
  }

  static Future<void> addCategory(FinanceCategory value) async {
    await _db.saveCategory(value);
    final token = await SessionService.token;
    if (ApiClient.isOffline || token == null || token == 'offline-local-token') {
      return;
    }
    try {
      await ApiClient.post('/api/categories', value.toApi());
    } catch (_) {}
  }

  static Future<void> addSystemCategory(FinanceCategory value) async {
    await _db.saveCategory(value);
    final token = await SessionService.token;
    if (ApiClient.isOffline || token == null || token == 'offline-local-token') {
      return;
    }
    try {
      await ApiClient.post('/api/categories/system', value.toApi());
    } catch (_) {}
  }

  static Future<void> updateCategory(FinanceCategory value) async {
    await _db.saveCategory(value);
    if (value.id < 0) return;
    final token = await SessionService.token;
    if (ApiClient.isOffline || token == null || token == 'offline-local-token') {
      return;
    }
    try {
      await ApiClient.put('/api/categories/${value.id}', value.toApi());
    } catch (_) {}
  }

  static Future<void> deleteCategory(int id) async {
    await _db.deleteCategory(id);
    if (id < 0) return;
    final token = await SessionService.token;
    if (ApiClient.isOffline || token == null || token == 'offline-local-token') {
      return;
    }
    try {
      await ApiClient.delete('/api/categories/$id');
    } catch (_) {}
  }

  static Future<String> uploadCategoryImage(XFile file) async {
    final token = await SessionService.token;
    if (ApiClient.isOffline || token == null || token == 'offline-local-token') {
      return file.path;
    }
    final resolved = await ApiClient.resolveBaseUrl();
    if (resolved == null) {
      return file.path;
    }
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$resolved/api/categories/image'),
      );
      final token = await SessionService.token;
      request.headers['authorization'] = 'Bearer $token';
      final bytes = await file.readAsBytes();
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: file.name.isEmpty ? 'category.jpg' : file.name,
        ),
      );
      final response = await http.Response.fromStream(
        await request.send().timeout(const Duration(seconds: 6)),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        String message = 'Không thể tải ảnh danh mục.';
        try {
          final decoded = jsonDecode(
            utf8.decode(response.bodyBytes, allowMalformed: true),
          );
          if (decoded is Map && decoded['message'] != null) {
            message = decoded['message'].toString();
          }
        } catch (_) {}
        throw ApiException(message, response.statusCode);
      }
      final decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
      return decoded['url'].toString();
    } on ApiException {
      rethrow;
    } catch (_) {
      return file.path;
    }
  }

  static Future<PagedResult<MoneyTransaction>> transactionsPaged({
    String search = '',
    int page = 1,
    int pageSize = 20,
    TransactionType? type,
    int? categoryId,
    int? excludeId,
    DateTime? from,
    DateTime? to,
  }) async {
    try {
      await syncPending();
      final query = Uri(
        queryParameters: {
          'page': '$page',
          'pageSize': '$pageSize',
          if (search.trim().isNotEmpty) 'search': search.trim(),
          if (type != null) 'type': '${typeToApi(type)}',
          if (categoryId != null) 'categoryId': '$categoryId',
          if (excludeId != null) 'excludeId': '$excludeId',
          if (from != null) 'from': from.toIso8601String(),
          if (to != null) 'to': to.toIso8601String(),
        },
      ).query;
      final data = Map<String, dynamic>.from(
        await ApiClient.get('/api/transactions?$query'),
      );
      final values = List<dynamic>.from(data['items'])
          .map((e) => MoneyTransaction.fromMap(Map<String, dynamic>.from(e)))
          .toList();
      try {
        await _db.cacheTransactions(values);
      } catch (_) {}
      final totalItems = (data['totalItems'] as num? ?? values.length).toInt();
      final totalPages =
          (data['totalPages'] as num? ??
                  (pageSize <= 0 ? 1 : (totalItems / pageSize).ceil()))
              .toInt();
      return PagedResult<MoneyTransaction>(
        items: values,
        page: (data['page'] as num? ?? page).toInt(),
        pageSize: (data['pageSize'] as num? ?? pageSize).toInt(),
        totalItems: totalItems,
        totalPages: totalPages < 1 ? 1 : totalPages,
      );
    } catch (_) {
      try {
        var cached = await _db.transactions();
        final term = search.trim().toLowerCase();
        if (term.isNotEmpty) {
          cached = cached
              .where(
                (item) =>
                    item.note.toLowerCase().contains(term) ||
                    item.categoryName.toLowerCase().contains(term),
              )
              .toList();
        }
        if (type != null) {
          cached = cached.where((item) => item.type == type).toList();
        }
        if (categoryId != null) {
          cached = cached
              .where((item) => item.categoryId == categoryId)
              .toList();
        }
        if (excludeId != null) {
          cached = cached.where((item) => item.id != excludeId).toList();
        }
        if (from != null) {
          cached = cached.where((item) => !item.date.isBefore(from)).toList();
        }
        if (to != null) {
          cached = cached
              .where(
                (item) => !item.date.isAfter(to.add(const Duration(days: 1))),
              )
              .toList();
        }
        final totalItems = cached.length;
        final totalPages = pageSize <= 0 ? 1 : (totalItems / pageSize).ceil();
        final pagedItems = cached
            .skip((page - 1) * pageSize)
            .take(pageSize)
            .toList();
        return PagedResult<MoneyTransaction>(
          items: pagedItems,
          page: page,
          pageSize: pageSize,
          totalItems: totalItems,
          totalPages: totalPages < 1 ? 1 : totalPages,
        );
      } catch (_) {
        return PagedResult<MoneyTransaction>(
          items: const [],
          page: page,
          pageSize: pageSize,
          totalItems: 0,
          totalPages: 1,
        );
      }
    }
  }

  static Future<List<MoneyTransaction>> transactions({
    String search = '',
    int page = 1,
    int pageSize = 20,
    TransactionType? type,
    int? categoryId,
    int? excludeId,
    DateTime? from,
    DateTime? to,
  }) async => (await transactionsPaged(
    search: search,
    page: page,
    pageSize: pageSize,
    type: type,
    categoryId: categoryId,
    excludeId: excludeId,
    from: from,
    to: to,
  )).items;

  static Future<bool> addTransaction(MoneyTransaction value) async {
    final localValue = MoneyTransaction(
      id: value.id,
      clientId: value.clientId,
      categoryId: value.categoryId,
      categoryName: value.categoryName,
      type: value.type,
      amount: value.amount,
      note: value.note,
      date: value.date,
      receiptUrl: value.receiptUrl,
      status: value.status,
      updatedAt: value.updatedAt,
      synced: false,
    );
    await _db.saveTransaction(localValue);

    final token = await SessionService.token;
    if (ApiClient.isOffline || token == null || token == 'offline-local-token') {
      return false;
    }

    try {
      final data = Map<String, dynamic>.from(
        await ApiClient.post('/api/transactions', value.toApi()),
      );
      await _db.markSynced(value.clientId, (data['transactionId'] as num).toInt());
      return true;
    } catch (_) {

      return false;
    }
  }

  static Future<bool> updateTransaction(MoneyTransaction value) async {
    final nowUtc = DateTime.now().toUtc();
    final localValue = MoneyTransaction(
      id: value.id,
      clientId: value.clientId,
      categoryId: value.categoryId,
      categoryName: value.categoryName,
      type: value.type,
      amount: value.amount,
      note: value.note,
      date: value.date,
      receiptUrl: value.receiptUrl,
      status: value.status,
      updatedAt: nowUtc,
      synced: false,
    );
    await _db.saveTransaction(localValue);

    final token = await SessionService.token;
    if (ApiClient.isOffline || token == null || token == 'offline-local-token') {
      return false;
    }

    try {
      if (value.id > 0) {
        await ApiClient.put(
          '/api/transactions/${value.id}',
          localValue.toApi(),
        );
        await _db.saveTransaction(
          MoneyTransaction(
            id: value.id,
            clientId: value.clientId,
            categoryId: value.categoryId,
            categoryName: value.categoryName,
            type: value.type,
            amount: value.amount,
            note: value.note,
            date: value.date,
            receiptUrl: value.receiptUrl,
            status: value.status,
            updatedAt: nowUtc,
            synced: true,
          ),
        );
        return true;
      } else {
        final data = Map<String, dynamic>.from(
          await ApiClient.post('/api/transactions', localValue.toApi()),
        );
        await _db.markSynced(
          value.clientId,
          (data['transactionId'] as num).toInt(),
        );
        return true;
      }
    } catch (_) {
      return false;
    }
  }

  static Future<void> deleteTransaction(int id) async {
    await _db.deleteTransaction(id);
    if (id <= 0) return;
    final token = await SessionService.token;
    if (ApiClient.isOffline || token == null || token == 'offline-local-token') {
      return;
    }
    try {
      await ApiClient.delete('/api/transactions/$id');
    } catch (_) {}
  }

  static Future<int> syncPending() async {
    final token = await SessionService.token;
    if (ApiClient.isOffline || token == null || token == 'offline-local-token') {
      return 0;
    }
    var count = 0;
    for (final value in await _db.transactions(pendingOnly: true)) {
      try {
        final data = Map<String, dynamic>.from(
          await ApiClient.post('/api/transactions', value.toApi()),
        );
        await _db.markSynced(
          value.clientId,
          (data['transactionId'] as num).toInt(),
        );
        count++;
      } catch (_) {
        break;
      }
    }
    return count;
  }

  static Future<String> uploadReceipt(XFile file) async {
    final token = await SessionService.token;
    if (ApiClient.isOffline || token == null || token == 'offline-local-token') {
      return file.path;
    }
    final resolved = await ApiClient.resolveBaseUrl();
    if (resolved == null) {

      return file.path;
    }
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$resolved/api/transactions/receipt'),
      );
      final token = await SessionService.token;
      request.headers['authorization'] = 'Bearer $token';
      final bytes = await file.readAsBytes();
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: file.name.isEmpty ? 'receipt.jpg' : file.name,
        ),
      );
      final response = await http.Response.fromStream(
        await request.send().timeout(const Duration(seconds: 6)),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        String message = 'Không thể tải ảnh hóa đơn.';
        try {
          final decoded = jsonDecode(
            utf8.decode(response.bodyBytes, allowMalformed: true),
          );
          if (decoded is Map && decoded['message'] != null) {
            message = decoded['message'].toString();
          }
        } catch (_) {}
        throw ApiException(message, response.statusCode);
      }
      final decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
      return decoded['url'].toString();
    } on ApiException {
      rethrow;
    } catch (_) {
      return file.path;
    }
  }

  static Future<List<Budget>> budgets(DateTime month) async {
    try {
      final value =
          '${month.year}-${month.month.toString().padLeft(2, '0')}-01';
      final data = List<dynamic>.from(
        await ApiClient.get('/api/budgets?month=$value'),
      );
      final list = data
          .map((e) => Budget.fromMap(Map<String, dynamic>.from(e)))
          .toList();
      await _db.replaceBudgets(month, list);
      return list;
    } catch (_) {
      return await _db.budgets(month);
    }
  }

  static Future<void> saveBudget(Budget value) async {
    await _db.saveBudget(value);
    final token = await SessionService.token;
    if (ApiClient.isOffline || token == null || token == 'offline-local-token') {
      return;
    }
    try {
      await ApiClient.post('/api/budgets', value.toApi());
    } catch (_) {}
  }

  static Future<void> deleteBudget(int id) async {
    await _db.deleteBudget(id);
    if (id <= 0) return;
    final token = await SessionService.token;
    if (ApiClient.isOffline || token == null || token == 'offline-local-token') {
      return;
    }
    try {
      await ApiClient.delete('/api/budgets/$id');
    } catch (_) {}
  }

  static Future<List<SavingGoal>> savingGoals() async {
    try {
      final response = await ApiClient.get('/api/saving-goals');
      final data = List<dynamic>.from(response);
      final list = data
          .map((e) => SavingGoal.fromMap(Map<String, dynamic>.from(e)))
          .toList();
      await _db.replaceSavingGoals(list);
      return await _db.savingGoals();
    } catch (_) {
      return await _db.savingGoals();
    }
  }

  static Future<List<SavingGoalHistory>> savingGoalHistory({
    int? goalId,
  }) async {
    try {
      if (goalId != null && goalId < 0) {
        return await _db.savingGoalHistory(goalId: goalId);
      }
      final path = goalId != null
          ? '/api/saving-goals/$goalId/history'
          : '/api/saving-goals/history';
      final response = await ApiClient.get(path);
      final data = List<dynamic>.from(response);
      final list = data
          .map((e) => SavingGoalHistory.fromMap(Map<String, dynamic>.from(e)))
          .toList();
      await _db.replaceSavingGoalHistory(list, goalId: goalId);
      return await _db.savingGoalHistory(goalId: goalId);
    } catch (_) {
      return await _db.savingGoalHistory(goalId: goalId);
    }
  }

  static Future<void> addSavingGoal(SavingGoal value) async {
    final token = await SessionService.token;
    if (ApiClient.isOffline || token == null || token == 'offline-local-token') {
      await _db.saveSavingGoal(value);
      return;
    }
    try {
      final res = await ApiClient.post('/api/saving-goals', value.toApi());
      int serverId = 0;
      if (res is Map && res['goalId'] != null) {
        serverId = (res['goalId'] as num).toInt();
      }
      final savedGoal = SavingGoal(
        id: serverId,
        name: value.name,
        targetAmount: value.targetAmount,
        savedAmount: value.savedAmount,
        deadline: value.deadline,
        note: value.note,
        createdAt: value.createdAt,
      );
      await _db.saveSavingGoal(savedGoal);
    } on ApiException {
      rethrow;
    } catch (_) {
      await _db.saveSavingGoal(value);
    }
  }

  static Future<void> updateSavingGoal(SavingGoal value) async {
    final token = await SessionService.token;
    if (ApiClient.isOffline || token == null || token == 'offline-local-token') {
      await _db.saveSavingGoal(value);
      return;
    }
    try {
      if (value.id > 0) {
        await ApiClient.put('/api/saving-goals/${value.id}', value.toApi());
        await _db.saveSavingGoal(value);
      } else {
        await ApiClient.post('/api/saving-goals', value.toApi());
      }
    } on ApiException {
      rethrow;
    } catch (_) {
      await _db.saveSavingGoal(value);
    }
  }

  static Future<void> deleteSavingGoal(int id) async {
    await _db.deleteSavingGoal(id);
    if (id < 0) return;
    final token = await SessionService.token;
    if (ApiClient.isOffline || token == null || token == 'offline-local-token') {
      return;
    }
    try {
      await ApiClient.delete('/api/saving-goals/$id');
    } catch (_) {}
  }

  static Future<DashboardData> dashboard(DateTime month) async {
    try {
      await syncPending();
      final value =
          '${month.year}-${month.month.toString().padLeft(2, '0')}-01';
      return DashboardData.fromMap(
        Map<String, dynamic>.from(
          await ApiClient.get('/api/dashboard?month=$value'),
        ),
      );
    } catch (_) {
      return await _db.computeDashboard(month);
    }
  }

  static Future<MonthlyReport> monthlyReport(
    DateTime date, {
    String period = 'month',
  }) async {
    try {
      await syncPending();
      final value =
          '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
      return MonthlyReport.fromMap(
        Map<String, dynamic>.from(
          await ApiClient.get(
            '/api/reports/monthly?month=$value&period=$period',
          ),
        ),
      );
    } catch (_) {
      return await _db.computeMonthlyReport(date, period: period);
    }
  }

  static Future<List<MonthlyTrend>> trend({int months = 6}) async {
    try {
      await syncPending();
      final data = List<dynamic>.from(
        await ApiClient.get('/api/reports/trend?months=$months'),
      );
      return data
          .map((e) => MonthlyTrend.fromMap(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return await _db.computeTrend(months: months);
    }
  }

  static Future<Map<String, dynamic>> exportBackup() async {
    try {
      return Map<String, dynamic>.from(
        await ApiClient.get('/api/backup/export'),
      );
    } catch (_) {
      final cats = await _db.categories();
      final txs = await _db.transactions();
      final goals = await _db.savingGoals();
      return {
        'exportedAt': DateTime.now().toUtc().toIso8601String(),
        'customCategories': cats
            .where((c) => !c.system)
            .map((c) => c.toApi())
            .toList(),
        'transactions': txs.map((t) => t.toApi()).toList(),
        'savingGoals': goals.map((g) => g.toApi()).toList(),
      };
    }
  }

  static Future<Map<String, dynamic>> restoreBackup(
    Map<String, dynamic> payload,
  ) async {
    try {
      return Map<String, dynamic>.from(
        await ApiClient.post('/api/backup/restore', payload),
      );
    } catch (_) {
      final txList = List<dynamic>.from(payload['transactions'] ?? const []);
      for (final raw in txList) {
        final m = Map<String, dynamic>.from(raw as Map);
        await _db.saveTransaction(MoneyTransaction.fromMap(m));
      }
      return {'message': 'Đã khôi phục dữ liệu trực tiếp vào bộ nhớ điện thoại!'};
    }
  }

  static String newClientId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final h = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }
}

class AdminRepository {
  static Future<List<Map<String, dynamic>>> members({
    String search = '',
  }) async {
    final query = search.trim().isEmpty
        ? ''
        : '?search=${Uri.encodeQueryComponent(search.trim())}';
    return List<dynamic>.from(await ApiClient.get('/api/admin/members$query'))
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  static Future<void> setRole(String memberId, int role) =>
      ApiClient.put('/api/admin/members/$memberId/role', role);
  static Future<void> setActive(String memberId, bool active) =>
      ApiClient.put('/api/admin/members/$memberId/active', active);
  static Future<void> setPassword(String memberId, String newPassword) =>
      ApiClient.put('/api/admin/members/$memberId/password', {
        'newPassword': newPassword,
      });

  static Future<void> deleteMember(String memberId) =>
      ApiClient.delete('/api/admin/members/$memberId');

  static Future<AdminStats> dashboard() async {
    final data = await ApiClient.get('/api/admin/dashboard');
    return AdminStats.fromMap(Map<String, dynamic>.from(data));
  }

  static Future<PagedResult<AdminTransaction>> transactions({
    int page = 1,
    int pageSize = 15,
    String search = '',
    String? status,
    DateTime? from,
    DateTime? to,
  }) async {
    final query = Uri(
      queryParameters: {
        'page': '$page',
        'pageSize': '$pageSize',
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (status != null && status.isNotEmpty) 'status': status,
        if (from != null) 'from': from.toIso8601String(),
        if (to != null) 'to': to.toIso8601String(),
      },
    ).query;
    final data = Map<String, dynamic>.from(
      await ApiClient.get('/api/admin/transactions?$query'),
    );
    final items = List<dynamic>.from(data['items'] ?? const [])
        .map((e) => AdminTransaction.fromMap(Map<String, dynamic>.from(e)))
        .toList();
    final totalItems = (data['totalItems'] as num? ?? items.length).toInt();
    final totalPages =
        (data['totalPages'] as num? ??
                (pageSize <= 0 ? 1 : (totalItems / pageSize).ceil()))
            .toInt();
    return PagedResult<AdminTransaction>(
      items: items,
      page: (data['page'] as num? ?? page).toInt(),
      pageSize: (data['pageSize'] as num? ?? pageSize).toInt(),
      totalItems: totalItems,
      totalPages: totalPages < 1 ? 1 : totalPages,
    );
  }

  static Future<void> updateTransactionStatus(int id, String status) =>
      ApiClient.put('/api/admin/transactions/$id/status', {'status': status});
}
