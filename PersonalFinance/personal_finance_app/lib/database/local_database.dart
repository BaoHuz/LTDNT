import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../models/models.dart';

class LocalDatabase {
  LocalDatabase._();
  static final instance = LocalDatabase._();
  Database? _database;

  static const List<Map<String, Object?>> _defaultCategories = [
    {'id': 1, 'name': 'Lương', 'type': 1, 'icon': 'payments', 'color_hex': '#2E7D32', 'is_system': 1, 'image_url': null},
    {'id': 2, 'name': 'Thưởng', 'type': 1, 'icon': 'card_giftcard', 'color_hex': '#00897B', 'is_system': 1, 'image_url': null},
    {'id': 3, 'name': 'Đầu tư', 'type': 1, 'icon': 'trending_up', 'color_hex': '#1565C0', 'is_system': 1, 'image_url': null},
    {'id': 4, 'name': 'Ăn uống', 'type': 2, 'icon': 'restaurant', 'color_hex': '#E53935', 'is_system': 1, 'image_url': null},
    {'id': 5, 'name': 'Di chuyển', 'type': 2, 'icon': 'directions_bus', 'color_hex': '#FB8C00', 'is_system': 1, 'image_url': null},
    {'id': 6, 'name': 'Mua sắm', 'type': 2, 'icon': 'shopping_bag', 'color_hex': '#8E24AA', 'is_system': 1, 'image_url': null},
    {'id': 7, 'name': 'Hóa đơn', 'type': 2, 'icon': 'receipt_long', 'color_hex': '#3949AB', 'is_system': 1, 'image_url': null},
    {'id': 8, 'name': 'Giáo dục', 'type': 2, 'icon': 'school', 'color_hex': '#00897B', 'is_system': 1, 'image_url': null},
    {'id': 9, 'name': 'Y tế', 'type': 2, 'icon': 'medical_services', 'color_hex': '#D81B60', 'is_system': 1, 'image_url': null},
    {'id': 10, 'name': 'Giải trí', 'type': 2, 'icon': 'sports_esports', 'color_hex': '#6D4C41', 'is_system': 1, 'image_url': null},
  ];

  Future<Database> get database async {
    if (_database != null) return _database!;
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final db = await openDatabase(
      join(await getDatabasesPath(), 'personal_finance.db'),
      version: 6,
      onCreate: (db, version) async {
        await _createTables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          try {
            await db.execute('ALTER TABLE category_cache ADD COLUMN image_url TEXT');
          } catch (_) {}
        }
        if (oldVersion < 3) {
          try {
            await db.execute('DROP TABLE IF EXISTS wallet_cache');
            await db.execute('DROP TABLE IF EXISTS transaction_cache');
            await db.execute(
              'CREATE TABLE transaction_cache(id INTEGER PRIMARY KEY,client_id TEXT UNIQUE NOT NULL,category_id INTEGER NOT NULL,category_name TEXT NOT NULL,type INTEGER NOT NULL,amount REAL NOT NULL,note TEXT,transaction_date TEXT NOT NULL,receipt_url TEXT,updated_at TEXT,synced INTEGER NOT NULL)',
            );
          } catch (_) {}
        }
        if (oldVersion < 4) {
          try {
            await db.execute('ALTER TABLE transaction_cache ADD COLUMN updated_at TEXT');
          } catch (_) {}
        }
        if (oldVersion < 6) {
          await _createTables(db);
        }
      },
    );
    await _ensureSeedCategories(db);
    return _database = db;
  }

  Future<void> _createTables(Database db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS category_cache(id INTEGER PRIMARY KEY,name TEXT NOT NULL,type INTEGER NOT NULL,icon TEXT NOT NULL,color_hex TEXT NOT NULL,is_system INTEGER NOT NULL,image_url TEXT)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS transaction_cache(id INTEGER PRIMARY KEY,client_id TEXT UNIQUE NOT NULL,category_id INTEGER NOT NULL,category_name TEXT NOT NULL,type INTEGER NOT NULL,amount REAL NOT NULL,note TEXT,transaction_date TEXT NOT NULL,receipt_url TEXT,updated_at TEXT,synced INTEGER NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS budget_cache(id INTEGER PRIMARY KEY,category_id INTEGER,category_name TEXT NOT NULL,month_start TEXT NOT NULL,limit_amount REAL NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS saving_goal_cache(id INTEGER PRIMARY KEY,name TEXT NOT NULL,target_amount REAL NOT NULL,saved_amount REAL NOT NULL,deadline TEXT,created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS saving_history_cache(id INTEGER PRIMARY KEY AUTOINCREMENT,goal_id INTEGER NOT NULL,goal_name TEXT NOT NULL,amount REAL NOT NULL,total_after REAL NOT NULL,note TEXT NOT NULL,created_at TEXT NOT NULL)',
    );
  }

  Future<void> _ensureSeedCategories(Database db) async {
    final count = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(1) FROM category_cache'),
        ) ??
        0;
    if (count == 0) {
      final batch = db.batch();
      for (final item in _defaultCategories) {
        batch.insert(
          'category_cache',
          item,
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await batch.commit(noResult: true);
    }
  }



  Future<void> replaceCategories(List<FinanceCategory> values) async {
    if (values.isEmpty) return;
    final db = await database;
    final localCustom = await db.query(
      'category_cache',
      where: 'id < 0',
    );
    final batch = db.batch();
    batch.delete('category_cache');
    for (final value in values) {
      batch.insert(
        'category_cache',
        value.toLocal(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    for (final row in localCustom) {
      batch.insert(
        'category_cache',
        row,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<FinanceCategory>> categories({TransactionType? type}) async {
    final db = await database;
    final rows = await db.query(
      'category_cache',
      where: type != null ? 'type = ?' : null,
      whereArgs: type != null ? [typeToApi(type)] : null,
      orderBy: 'type ASC, name ASC',
    );
    return rows.map(FinanceCategory.fromMap).toList();
  }

  Future<int> saveCategory(FinanceCategory value) async {
    final db = await database;
    final id = value.id != 0 ? value.id : -DateTime.now().millisecondsSinceEpoch;
    final toSave = FinanceCategory(
      id: id,
      name: value.name,
      type: value.type,
      icon: value.icon,
      colorHex: value.colorHex,
      system: value.system,
      imageUrl: value.imageUrl,
    );
    await db.insert(
      'category_cache',
      toSave.toLocal(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return id;
  }

  Future<void> deleteCategory(int id) async {
    final db = await database;
    await db.delete('category_cache', where: 'id = ?', whereArgs: [id]);
  }


  Future<void> cacheTransactions(List<MoneyTransaction> values) async {
    final db = await database;
    final pendingRows = await db.query(
      'transaction_cache',
      where: 'synced=0',
    );
    final pendingMap = <String, MoneyTransaction>{
      for (final row in pendingRows)
        MoneyTransaction.fromMap(row).clientId: MoneyTransaction.fromMap(row),
    };
    final batch = db.batch();
    for (final value in values) {
      final localPending = pendingMap[value.clientId];
      if (localPending != null && localPending.updatedAt.isAfter(value.updatedAt)) {
        continue;
      }
      batch.insert(
        'transaction_cache',
        value.toLocal(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> saveTransaction(MoneyTransaction value) async =>
      (await database).insert(
        'transaction_cache',
        value.toLocal(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  Future<void> markSynced(String clientId, int serverId) async =>
      (await database).update(
        'transaction_cache',
        {'id': serverId, 'synced': 1},
        where: 'client_id=?',
        whereArgs: [clientId],
      );

  Future<List<MoneyTransaction>> transactions({
    bool pendingOnly = false,
  }) async =>
      (await (await database).query(
        'transaction_cache',
        where: pendingOnly ? 'synced=0' : null,
        orderBy: 'transaction_date DESC, id DESC',
      ))
          .map(MoneyTransaction.fromMap)
          .toList();

  Future<void> deleteTransaction(int id) async => (await database).delete(
        'transaction_cache',
        where: 'id=?',
        whereArgs: [id],
      );


  String _monthKey(DateTime month) =>
      '${month.year}-${month.month.toString().padLeft(2, '0')}-01';

  Future<void> replaceBudgets(DateTime month, List<Budget> values) async {
    final db = await database;
    final key = _monthKey(month);
    final batch = db.batch();
    batch.delete('budget_cache', where: 'month_start = ?', whereArgs: [key]);
    for (final b in values) {
      batch.insert(
        'budget_cache',
        {
          'id': b.id != 0 ? b.id : -DateTime.now().microsecondsSinceEpoch,
          'category_id': b.categoryId,
          'category_name': b.categoryName,
          'month_start': key,
          'limit_amount': b.limit,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<Budget>> budgets(DateTime month) async {
    final db = await database;
    final key = _monthKey(month);
    final rows = await db.query(
      'budget_cache',
      where: 'month_start = ?',
      whereArgs: [key],
    );
    final allTx = await transactions();
    final monthTx = allTx.where(
      (t) =>
          t.type == TransactionType.expense &&
          t.date.year == month.year &&
          t.date.month == month.month,
    );
    final cats = await categories();

    return rows.map((row) {
      final catId = row['category_id'] as int?;
      final spent = monthTx
          .where((t) => catId == null || t.categoryId == catId)
          .fold<double>(0, (sum, t) => sum + t.amount);
      String catName = (row['category_name']?.toString() ?? '');
      if (catName.isEmpty) {
        if (catId == null) {
          catName = 'Tổng ngân sách tháng';
        } else {
          catName = cats
                  .where((c) => c.id == catId)
                  .map((c) => c.name)
                  .firstOrNull ??
              'Danh mục';
        }
      }
      return Budget(
        id: (row['id'] as num).toInt(),
        categoryId: catId,
        categoryName: catName,
        monthStart: DateTime(month.year, month.month, 1),
        limit: (row['limit_amount'] as num).toDouble(),
        spent: spent,
      );
    }).toList();
  }

  Future<void> saveBudget(Budget value) async {
    final db = await database;
    final key = _monthKey(value.monthStart);
    final existing = await db.query(
      'budget_cache',
      where: value.categoryId == null
          ? 'month_start = ? AND category_id IS NULL'
          : 'month_start = ? AND category_id = ?',
      whereArgs: value.categoryId == null ? [key] : [key, value.categoryId],
    );
    final cats = await categories();
    final catName = value.categoryId == null
        ? 'Tổng ngân sách tháng'
        : (cats
                .where((c) => c.id == value.categoryId)
                .map((c) => c.name)
                .firstOrNull ??
            value.categoryName);

    final id = existing.isNotEmpty
        ? (existing.first['id'] as num).toInt()
        : (value.id != 0 ? value.id : -DateTime.now().millisecondsSinceEpoch);

    await db.insert(
      'budget_cache',
      {
        'id': id,
        'category_id': value.categoryId,
        'category_name': catName,
        'month_start': key,
        'limit_amount': value.limit,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteBudget(int id) async {
    final db = await database;
    await db.delete('budget_cache', where: 'id = ?', whereArgs: [id]);
  }


  Future<void> replaceSavingGoals(List<SavingGoal> values) async {
    final db = await database;
    final localOnly = await db.query('saving_goal_cache', where: 'id < 0');
    final batch = db.batch();
    batch.delete('saving_goal_cache');
    for (final g in values) {
      batch.insert(
        'saving_goal_cache',
        {
          'id': g.id,
          'name': g.name,
          'target_amount': g.targetAmount,
          'saved_amount': g.savedAmount,
          'deadline': g.deadline?.toIso8601String(),
          'created_at': (g.createdAt ?? DateTime.now()).toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    for (final row in localOnly) {
      final rowName = (row['name']?.toString() ?? '').trim().toLowerCase();
      if (values.any((v) => v.name.trim().toLowerCase() == rowName)) {
        continue;
      }
      batch.insert(
        'saving_goal_cache',
        row,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<SavingGoal>> savingGoals() async {
    final db = await database;
    try {
      await db.execute('''
        DELETE FROM saving_goal_cache
        WHERE id < 0 AND LOWER(TRIM(name)) IN (
          SELECT LOWER(TRIM(name)) FROM saving_goal_cache WHERE id > 0
        )
      ''');
    } catch (_) {}

    final rows = await db.query('saving_goal_cache', orderBy: 'created_at DESC');
    final seen = <String>{};
    final list = <SavingGoal>[];
    for (final r in rows) {
      final name = r['name']?.toString() ?? '';
      final key = name.trim().toLowerCase();
      if (!seen.add(key)) continue;
      list.add(
        SavingGoal(
          id: (r['id'] as num).toInt(),
          name: name,
          targetAmount: (r['target_amount'] as num? ?? 0).toDouble(),
          savedAmount: (r['saved_amount'] as num? ?? 0).toDouble(),
          deadline: r['deadline'] != null
              ? DateTime.tryParse(r['deadline'].toString())
              : null,
          createdAt: DateTime.tryParse(r['created_at']?.toString() ?? '') ??
              DateTime.now(),
        ),
      );
    }
    return list;
  }

  Future<int> saveSavingGoal(SavingGoal goal) async {
    final db = await database;
    final isNew = goal.id == 0;
    final id = isNew ? -DateTime.now().millisecondsSinceEpoch : goal.id;
    double oldSaved = 0;
    if (!isNew) {
      final rows = await db.query(
        'saving_goal_cache',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (rows.isNotEmpty) {
        oldSaved = (rows.first['saved_amount'] as num? ?? 0).toDouble();
      }
    }

    final nowIso = (goal.createdAt ?? DateTime.now()).toIso8601String();
    if (!isNew && id > 0) {
      await db.delete(
        'saving_goal_cache',
        where: 'id < 0 AND LOWER(TRIM(name)) = ?',
        whereArgs: [goal.name.trim().toLowerCase()],
      );
    }
    await db.insert(
      'saving_goal_cache',
      {
        'id': id,
        'name': goal.name,
        'target_amount': goal.targetAmount,
        'saved_amount': goal.savedAmount,
        'deadline': goal.deadline?.toIso8601String(),
        'created_at': nowIso,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    final delta = isNew ? goal.savedAmount : (goal.savedAmount - oldSaved);
    if (delta != 0) {
      final note = (goal.note != null && goal.note!.trim().isNotEmpty)
          ? goal.note!.trim()
          : (isNew
              ? 'Số tiền tích lũy ban đầu'
              : (delta > 0 ? 'Nạp thêm tiền tiết kiệm' : 'Điều chỉnh số tiền tiết kiệm'));
      await db.insert('saving_history_cache', {
        'goal_id': id,
        'goal_name': goal.name,
        'amount': delta,
        'total_after': goal.savedAmount,
        'note': note,
        'created_at': DateTime.now().toIso8601String(),
      });
    }
    return id;
  }

  Future<void> deleteSavingGoal(int id) async {
    final db = await database;
    await db.delete('saving_history_cache', where: 'goal_id = ?', whereArgs: [id]);
    await db.delete('saving_goal_cache', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> replaceSavingGoalHistory(
    List<SavingGoalHistory> values, {
    int? goalId,
  }) async {
    if (values.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    if (goalId != null) {
      batch.delete('saving_history_cache', where: 'goal_id = ?', whereArgs: [goalId]);
    } else {
      batch.delete('saving_history_cache', where: 'goal_id > 0');
    }
    for (final h in values) {
      batch.insert(
        'saving_history_cache',
        {
          if (h.id > 0) 'id': h.id,
          'goal_id': h.goalId,
          'goal_name': h.goalName,
          'amount': h.amount,
          'total_after': h.totalAfter,
          'note': h.note,
          'created_at': h.createdAt.toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<SavingGoalHistory>> savingGoalHistory({int? goalId}) async {
    final db = await database;
    final rows = await db.query(
      'saving_history_cache',
      where: goalId != null ? 'goal_id = ?' : null,
      whereArgs: goalId != null ? [goalId] : null,
      orderBy: 'created_at DESC, id DESC',
    );
    return rows
        .map(
          (r) => SavingGoalHistory(
            id: (r['id'] as num? ?? 0).toInt(),
            goalId: (r['goal_id'] as num? ?? 0).toInt(),
            goalName: r['goal_name']?.toString() ?? '',
            amount: (r['amount'] as num? ?? 0).toDouble(),
            totalAfter: (r['total_after'] as num? ?? 0).toDouble(),
            note: r['note']?.toString() ?? '',
            createdAt: DateTime.tryParse(r['created_at']?.toString() ?? '') ??
                DateTime.now(),
          ),
        )
        .toList();
  }


  Future<DashboardData> computeDashboard(DateTime month) async {
    final all = await transactions();
    double totalBalance = 0;
    double incomeMonth = 0;
    double expenseMonth = 0;
    final spendingMap = <int, Map<String, dynamic>>{};

    for (final t in all) {
      if (t.type == TransactionType.income) {
        totalBalance += t.amount;
      } else {
        totalBalance -= t.amount;
      }

      if (t.date.year == month.year && t.date.month == month.month) {
        if (t.type == TransactionType.income) {
          incomeMonth += t.amount;
        } else {
          expenseMonth += t.amount;
          final existing = spendingMap[t.categoryId];
          if (existing == null) {
            spendingMap[t.categoryId] = {
              'categoryId': t.categoryId,
              'categoryName': t.categoryName,
              'amount': t.amount,
            };
          } else {
            existing['amount'] = (existing['amount'] as double) + t.amount;
          }
        }
      }
    }

    final spendingList = spendingMap.values.toList()
      ..sort((a, b) => (b['amount'] as double).compareTo(a['amount'] as double));

    return DashboardData(
      totalBalance: totalBalance,
      income: incomeMonth,
      expense: expenseMonth,
      spending: spendingList,
    );
  }

  Future<MonthlyReport> computeMonthlyReport(
    DateTime date, {
    String period = 'month',
  }) async {
    final all = await transactions();
    final mode = period.trim().toLowerCase();

    final filtered = all.where((t) {
      if (mode == 'day') {
        return t.date.year == date.year &&
            t.date.month == date.month &&
            t.date.day == date.day;
      } else if (mode == 'year') {
        return t.date.year == date.year;
      } else {
        return t.date.year == date.year && t.date.month == date.month;
      }
    }).toList();

    double totalInc = 0;
    double totalExp = 0;
    final incByCat = <String, Map<String, dynamic>>{};
    final expByCat = <int, Map<String, dynamic>>{};
    final dailyMap = <String, Map<String, dynamic>>{};

    for (final t in filtered) {
      final dayKey =
          '${t.date.year}-${t.date.month.toString().padLeft(2, '0')}-${t.date.day.toString().padLeft(2, '0')}';
      final dayEntry = dailyMap.putIfAbsent(
        dayKey,
        () => {'date': dayKey, 'income': 0.0, 'expense': 0.0},
      );

      if (t.type == TransactionType.income) {
        totalInc += t.amount;
        dayEntry['income'] = (dayEntry['income'] as double) + t.amount;
        final c = incByCat.putIfAbsent(
          t.categoryName,
          () => {'categoryName': t.categoryName, 'amount': 0.0},
        );
        c['amount'] = (c['amount'] as double) + t.amount;
      } else {
        totalExp += t.amount;
        dayEntry['expense'] = (dayEntry['expense'] as double) + t.amount;
        final c = expByCat.putIfAbsent(
          t.categoryId,
          () => {
            'categoryId': t.categoryId,
            'categoryName': t.categoryName,
            'amount': 0.0,
          },
        );
        c['amount'] = (c['amount'] as double) + t.amount;
      }
    }

    final incList = incByCat.values.toList()
      ..sort((a, b) => (b['amount'] as double).compareTo(a['amount'] as double));
    final expList = expByCat.values.toList()
      ..sort((a, b) => (b['amount'] as double).compareTo(a['amount'] as double));
    final dailyList = dailyMap.values.toList()
      ..sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));

    return MonthlyReport(
      totalIncome: totalInc,
      totalExpense: totalExp,
      incomeByCategory: incList,
      expenseByCategory: expList,
      dailyBreakdown: dailyList,
    );
  }

  Future<List<MonthlyTrend>> computeTrend({int months = 6}) async {
    final all = await transactions();
    final now = DateTime.now();
    final result = <MonthlyTrend>[];

    for (int i = months - 1; i >= 0; i--) {
      final targetMonth = DateTime(now.year, now.month - i, 1);
      double inc = 0;
      double exp = 0;
      for (final t in all) {
        if (t.date.year == targetMonth.year &&
            t.date.month == targetMonth.month) {
          if (t.type == TransactionType.income) {
            inc += t.amount;
          } else {
            exp += t.amount;
          }
        }
      }
      result.add(MonthlyTrend(month: targetMonth, income: inc, expense: exp));
    }
    return result;
  }
}
