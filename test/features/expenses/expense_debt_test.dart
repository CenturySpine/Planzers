import 'package:flutter_test/flutter_test.dart';
import 'package:planerz/features/expenses/data/expense.dart';
import 'package:planerz/features/expenses/presentation/expense_format.dart';

TripExpense _debt({
  ExpenseOperationType operationType = ExpenseOperationType.debt,
  ExpenseSplitMode splitMode = ExpenseSplitMode.equal,
  Map<String, double>? participantShares,
}) {
  return TripExpense(
    id: 'd1',
    groupId: 'g1',
    title: 'Dette resto',
    amount: 58,
    currency: 'EUR',
    paidBy: 'x',
    participantIds: const ['a', 'b', 'c', 'd', 'e'],
    createdAt: DateTime(2025, 1, 1),
    expenseDate: DateTime(2025, 1, 1),
    operationType: operationType,
    splitMode: splitMode,
    participantShares: participantShares ?? const {},
  );
}

void main() {
  test('operationType debt round-trips through toCreateMap', () {
    final map = _debt().toCreateMap(
      paidBy: 'x',
      createdBy: 'u1',
      groupId: 'g1',
    );
    expect(map['operationType'], 'debt');
    expect(map['paidBy'], 'x');
    expect(map['participantIds'], ['a', 'b', 'c', 'd', 'e']);
  });

  test('operationType expense stays the default serialization', () {
    final map = _debt(operationType: ExpenseOperationType.expense)
        .toCreateMap(paidBy: 'x', createdBy: 'u1', groupId: 'g1');
    expect(map['operationType'], 'expense');
  });

  test('custom shares are serialized for a debt with custom split', () {
    final map = _debt(
      splitMode: ExpenseSplitMode.customAmounts,
      participantShares: const {'a': 10, 'b': 48},
    ).toCreateMap(paidBy: 'x', createdBy: 'u1', groupId: 'g1');
    expect(map['splitMode'], 'custom');
    expect(map['participantShares'], {'a': 10.0, 'b': 48.0});
  });

  test('viewerDebtDelta: debtor owes the total, each creditor is owed its share', () {
    expect(
      viewerDebtDelta(
        viewerBillingUnitId: 'x',
        debtorId: 'x',
        creditorIds: const ['a', 'b'],
        amount: 58,
        share: 0,
      ),
      -58,
    );
    expect(
      viewerDebtDelta(
        viewerBillingUnitId: 'a',
        debtorId: 'x',
        creditorIds: const ['a', 'b'],
        amount: 58,
        share: 29,
      ),
      29,
    );
    expect(
      viewerDebtDelta(
        viewerBillingUnitId: 'z',
        debtorId: 'x',
        creditorIds: const ['a', 'b'],
        amount: 58,
        share: 0,
      ),
      isNull,
    );
    expect(
      viewerDebtDelta(
        viewerBillingUnitId: null,
        debtorId: 'x',
        creditorIds: const ['a'],
        amount: 58,
        share: 0,
      ),
      isNull,
    );
  });

  test('involvesMember covers debtor and creditors on a debt', () {
    final debt = _debt();
    expect(debt.involvesMember('x'), isTrue);
    expect(debt.involvesMember('c'), isTrue);
    expect(debt.involvesMember('z'), isFalse);
  });
}
