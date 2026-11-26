import 'package:flutter_test/flutter_test.dart';
import 'package:personal_finance_app/models/models.dart';

void main() {
  test('budget calculates remaining and percentage', () {
    final budget = Budget(
      id: 1,
      categoryId: 2,
      monthStart: DateTime(2026, 11),
      limit: 1000000,
      spent: 250000,
    );
    expect(budget.remaining, 750000);
    expect(budget.percent, 0.25);
  });
  test('transaction type conversion matches API contract', () {
    expect(typeToApi(TransactionType.income), 1);
    expect(typeFromApi(2), TransactionType.expense);
  });
}
