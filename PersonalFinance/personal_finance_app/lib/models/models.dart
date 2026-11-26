enum TransactionType { income, expense }

int typeToApi(TransactionType value) => value == TransactionType.income ? 1 : 2;
TransactionType typeFromApi(dynamic value) =>
    value == 1 ? TransactionType.income : TransactionType.expense;

class LoginResult {
  final bool success;
  final String message;
  final String? token;
  final String? email;
  final String? displayName;
  final int? role;
  const LoginResult({
    required this.success,
    required this.message,
    this.token,
    this.email,
    this.displayName,
    this.role,
  });
  factory LoginResult.fromMap(Map<String, dynamic> map) => LoginResult(
    success: map['success'] == true,
    message: map['message'] ?? '',
    token: map['token'],
    email: map['email'],
    displayName: map['displayName'],
    role: map['role'],
  );
}

class FinanceCategory {
  final int id;
  final String name;
  final TransactionType type;
  final String icon;
  final String colorHex;
  final bool system;
  final String? imageUrl;
  const FinanceCategory({
    required this.id,
    required this.name,
    required this.type,
    this.icon = 'category',
    this.colorHex = '#607D8B',
    this.system = false,
    this.imageUrl,
  });
  factory FinanceCategory.fromMap(Map<String, dynamic> m) => FinanceCategory(
    id: m['categoryId'] ?? m['id'] ?? 0,
    name: m['categoryName'] ?? m['name'] ?? '',
    type: typeFromApi(m['type']),
    icon: m['icon'] ?? 'category',
    colorHex: m['colorHex'] ?? m['color_hex'] ?? '#607D8B',
    system: m['isSystem'] == true || m['isSystem'] == 1 || m['is_system'] == 1,
    imageUrl: m['imageUrl'] ?? m['image_url'],
  );
  Map<String, dynamic> toApi() => {
    'categoryName': name,
    'type': typeToApi(type),
    'icon': icon,
    'colorHex': colorHex,
    'imageUrl': imageUrl,
  };
  Map<String, dynamic> toLocal() => {
    'id': id,
    'name': name,
    'type': typeToApi(type),
    'icon': icon,
    'color_hex': colorHex,
    'is_system': system ? 1 : 0,
    'image_url': imageUrl,
  };
}

class MoneyTransaction {
  final int id;
  final String clientId;
  final int categoryId;
  final String categoryName;
  final TransactionType type;
  final double amount;
  final String note;
  final DateTime date;
  final String? receiptUrl;
  final String status;
  final DateTime updatedAt;
  final bool synced;
  MoneyTransaction({
    required this.id,
    required this.clientId,
    required this.categoryId,
    this.categoryName = '',
    required this.type,
    required this.amount,
    this.note = '',
    required this.date,
    this.receiptUrl,
    this.status = 'Pending',
    DateTime? updatedAt,
    this.synced = true,
  }) : updatedAt = updatedAt ?? DateTime.now().toUtc();
  factory MoneyTransaction.fromMap(Map<String, dynamic> m) => MoneyTransaction(
    id: (m['transactionId'] as num? ?? m['id'] as num? ?? 0).toInt(),
    clientId: m['clientId']?.toString() ?? m['client_id']?.toString() ?? '',
    categoryId: (m['categoryId'] as num? ?? m['category_id'] as num? ?? 0).toInt(),
    categoryName: m['categoryName']?.toString() ?? m['category_name']?.toString() ?? '',
    type: typeFromApi(m['type']),
    amount: (m['amount'] as num? ?? 0).toDouble(),
    note: m['note']?.toString() ?? '',
    date: DateTime.tryParse((m['transactionDate'] ?? m['transaction_date'] ?? '').toString()) ?? DateTime.now(),
    receiptUrl: m['receiptUrl']?.toString() ?? m['receipt_url']?.toString(),
    status: m['status']?.toString() ?? 'Pending',
    updatedAt: (m['updatedAt'] ?? m['updated_at']) != null
        ? DateTime.tryParse((m['updatedAt'] ?? m['updated_at']).toString())?.toUtc()
        : DateTime.now().toUtc(),
    synced: m['synced'] == null || m['synced'] == 1 || m['synced'] == true,
  );
  Map<String, dynamic> toApi() => {
    'clientId': clientId,
    'categoryId': categoryId,
    'type': typeToApi(type),
    'amount': amount,
    'note': note,
    'transactionDate': date.toIso8601String(),
    'receiptUrl': receiptUrl,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };
  Map<String, dynamic> toLocal() => {
    'id': id,
    'client_id': clientId,
    'category_id': categoryId,
    'category_name': categoryName,
    'type': typeToApi(type),
    'amount': amount,
    'note': note,
    'transaction_date': date.toIso8601String(),
    'receipt_url': receiptUrl,
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'synced': synced ? 1 : 0,
  };
}

class Budget {
  final int id;
  final int? categoryId;
  final String categoryName;
  final DateTime monthStart;
  final double limit;
  final double spent;
  const Budget({
    required this.id,
    this.categoryId,
    this.categoryName = '',
    required this.monthStart,
    required this.limit,
    this.spent = 0,
  });
  double get remaining => limit - spent;
  double get percent => limit <= 0 ? 0 : spent / limit;
  factory Budget.fromMap(Map<String, dynamic> m) => Budget(
    id: (m['budgetId'] as num? ?? m['BudgetId'] as num? ?? 0).toInt(),
    categoryId: (m['categoryId'] as num? ?? m['CategoryId'] as num?)?.toInt(),
    categoryName: m['categoryName']?.toString() ?? m['CategoryName']?.toString() ?? 'Tổng ngân sách tháng',
    monthStart: DateTime.tryParse((m['monthStart'] ?? m['MonthStart'] ?? '').toString()) ?? DateTime.now(),
    limit: (m['limitAmount'] as num? ?? m['LimitAmount'] as num? ?? 0).toDouble(),
    spent: (m['spentAmount'] as num? ?? m['SpentAmount'] as num? ?? 0).toDouble(),
  );
  Map<String, dynamic> toApi() => {
    'categoryId': categoryId,
    'monthStart': monthStart.toIso8601String(),
    'limitAmount': limit,
  };
}

class SavingGoal {
  final int id;
  final String name;
  final double targetAmount;
  final double savedAmount;
  final DateTime? deadline;
  final String? note;
  final DateTime? createdAt;
  const SavingGoal({
    required this.id,
    required this.name,
    required this.targetAmount,
    this.savedAmount = 0,
    this.deadline,
    this.note,
    this.createdAt,
  });
  double get remaining => (targetAmount - savedAmount) > 0 ? (targetAmount - savedAmount) : 0;
  double get percent => targetAmount <= 0 ? 0 : (savedAmount / targetAmount);
  bool get isCompleted => targetAmount > 0 && savedAmount >= targetAmount;

  factory SavingGoal.fromMap(Map<String, dynamic> m) => SavingGoal(
    id: (m['goalId'] as num? ?? m['GoalId'] as num? ?? 0).toInt(),
    name: m['goalName']?.toString() ?? m['GoalName']?.toString() ?? '',
    targetAmount: (m['targetAmount'] as num? ?? m['TargetAmount'] as num? ?? 0).toDouble(),
    savedAmount: (m['savedAmount'] as num? ?? m['SavedAmount'] as num? ?? 0).toDouble(),
    deadline: (m['deadline'] ?? m['Deadline']) != null
        ? DateTime.tryParse((m['deadline'] ?? m['Deadline']).toString())
        : null,
    note: (m['note'] ?? m['Note'])?.toString(),
    createdAt: (m['createdAt'] ?? m['CreatedAt']) != null
        ? DateTime.tryParse((m['createdAt'] ?? m['CreatedAt']).toString())
        : null,
  );

  Map<String, dynamic> toApi() => {
    'goalName': name,
    'targetAmount': targetAmount,
    'savedAmount': savedAmount,
    'deadline': deadline?.toIso8601String(),
    if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
  };
}

class SavingGoalHistory {
  final int id;
  final int goalId;
  final String goalName;
  final double amount;
  final double totalAfter;
  final String note;
  final DateTime createdAt;

  const SavingGoalHistory({
    required this.id,
    required this.goalId,
    required this.goalName,
    required this.amount,
    required this.totalAfter,
    required this.note,
    required this.createdAt,
  });

  factory SavingGoalHistory.fromMap(Map<String, dynamic> m) => SavingGoalHistory(
    id: (m['historyId'] as num? ?? m['HistoryId'] as num? ?? 0).toInt(),
    goalId: (m['goalId'] as num? ?? m['GoalId'] as num? ?? 0).toInt(),
    goalName: m['goalName']?.toString() ?? m['GoalName']?.toString() ?? '',
    amount: (m['amount'] as num? ?? m['Amount'] as num? ?? 0).toDouble(),
    totalAfter: (m['totalAfter'] as num? ?? m['TotalAfter'] as num? ?? 0).toDouble(),
    note: m['note']?.toString() ?? m['Note']?.toString() ?? '',
    createdAt: DateTime.tryParse((m['createdAt'] ?? m['CreatedAt'] ?? '').toString()) ?? DateTime.now(),
  );
}

class DashboardData {
  final double totalBalance;
  final double income;
  final double expense;
  final List<Map<String, dynamic>> spending;
  const DashboardData({
    required this.totalBalance,
    required this.income,
    required this.expense,
    required this.spending,
  });
  factory DashboardData.fromMap(Map<String, dynamic> m) => DashboardData(
    totalBalance: (m['totalBalance'] as num? ?? 0).toDouble(),
    income: (m['incomeThisMonth'] as num? ?? 0).toDouble(),
    expense: (m['expenseThisMonth'] as num? ?? 0).toDouble(),
    spending: List<Map<String, dynamic>>.from(
      m['spendingByCategory'] ?? const [],
    ),
  );
}

class MonthlyReport {
  final double totalIncome;
  final double totalExpense;
  double get net => totalIncome - totalExpense;
  final List<Map<String, dynamic>> incomeByCategory;
  final List<Map<String, dynamic>> expenseByCategory;
  final List<Map<String, dynamic>> dailyBreakdown;
  const MonthlyReport({
    required this.totalIncome,
    required this.totalExpense,
    required this.incomeByCategory,
    required this.expenseByCategory,
    required this.dailyBreakdown,
  });
  factory MonthlyReport.fromMap(Map<String, dynamic> m) => MonthlyReport(
    totalIncome: (m['totalIncome'] as num? ?? 0).toDouble(),
    totalExpense: (m['totalExpense'] as num? ?? 0).toDouble(),
    incomeByCategory: List<Map<String, dynamic>>.from(m['incomeByCategory'] ?? []),
    expenseByCategory: List<Map<String, dynamic>>.from(m['expenseByCategory'] ?? []),
    dailyBreakdown: List<Map<String, dynamic>>.from(m['dailyBreakdown'] ?? []),
  );
}

class MonthlyTrend {
  final DateTime month;
  final double income;
  final double expense;
  const MonthlyTrend({
    required this.month,
    required this.income,
    required this.expense,
  });
  factory MonthlyTrend.fromMap(Map<String, dynamic> m) => MonthlyTrend(
    month: DateTime.parse(m['month']),
    income: (m['income'] as num? ?? 0).toDouble(),
    expense: (m['expense'] as num? ?? 0).toDouble(),
  );
}

class AdminStats {
  final int totalMembers;
  final int activeMembers;
  final int totalTransactions;
  final double totalIncome;
  final double totalExpense;
  final List<MonthlyTrend> trend;
  const AdminStats({
    required this.totalMembers,
    required this.activeMembers,
    required this.totalTransactions,
    required this.totalIncome,
    required this.totalExpense,
    required this.trend,
  });
  factory AdminStats.fromMap(Map<String, dynamic> m) => AdminStats(
    totalMembers: (m['totalMembers'] as num? ?? 0).toInt(),
    activeMembers: (m['activeMembers'] as num? ?? 0).toInt(),
    totalTransactions: (m['totalTransactions'] as num? ?? 0).toInt(),
    totalIncome: (m['totalSystemIncome'] as num? ?? 0).toDouble(),
    totalExpense: (m['totalSystemExpense'] as num? ?? 0).toDouble(),
    trend: (m['systemTrend'] as List?)
            ?.map((e) => MonthlyTrend.fromMap(Map<String, dynamic>.from(e)))
            .toList() ??
        [],
  );
}

class PagedResult<T> {
  final List<T> items;
  final int page;
  final int pageSize;
  final int totalItems;
  final int totalPages;
  const PagedResult({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.totalItems,
    required this.totalPages,
  });
}

class AdminTransaction {
  final int id;
  final String memberId;
  final String memberName;
  final String memberEmail;
  final int categoryId;
  final String categoryName;
  final TransactionType type;
  final double amount;
  final String note;
  final DateTime date;
  final String? receiptUrl;
  final String status;

  const AdminTransaction({
    required this.id,
    required this.memberId,
    required this.memberName,
    required this.memberEmail,
    required this.categoryId,
    required this.categoryName,
    required this.type,
    required this.amount,
    required this.note,
    required this.date,
    this.receiptUrl,
    required this.status,
  });

  factory AdminTransaction.fromMap(Map<String, dynamic> m) => AdminTransaction(
    id: (m['transactionId'] as num? ?? 0).toInt(),
    memberId: m['memberId']?.toString() ?? '',
    memberName: m['memberName']?.toString() ?? '',
    memberEmail: m['memberEmail']?.toString() ?? '',
    categoryId: (m['categoryId'] as num? ?? 0).toInt(),
    categoryName: m['categoryName']?.toString() ?? '',
    type: typeFromApi(m['type']),
    amount: (m['amount'] as num? ?? 0).toDouble(),
    note: m['note']?.toString() ?? '',
    date: DateTime.parse(m['transactionDate']),
    receiptUrl: m['receiptUrl']?.toString(),
    status: m['status']?.toString() ?? 'Pending',
  );
}
