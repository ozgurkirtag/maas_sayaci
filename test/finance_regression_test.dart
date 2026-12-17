import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../lib/main.dart';

void main() {
  final january = monthKey(DateTime(2027, 1));

  test('Recurring bills and instalments retain historical payment status', () {
    final electricity = Bill('Electricity', 'Elektrik', january, 0, 31, 110000,
        [january], {'${january + 1}': 135000});
    final loan = Bill('Loan', 'Kredi', january, 2, 15, 250000, [], {});
    final ledger = Ledger([electricity, loan], {'$january': 4000000})
      ..extra['$january-Prim'] = 180000
      ..goals['Vacation'] = [500000, 220000];

    expect(ledger.total(january, paid: true), 110000);
    expect(ledger.total(january, paid: false), 250000);
    expect(ledger.total(january + 1) - ledger.total(january), 25000);
    expect(ledger.byCat(january + 1, 'Elektrik'), 135000);
    expect(ledger.items(january + 2), [electricity]);
    expect(electricity.due(january + 1).day, 28);
    expect(ledger.bonus(january), 180000);
    expect(ledger.bonus(january + 1), 0);
    expect(Ledger.read(ledger.encode()).goals['Vacation'], [500000, 220000]);
  });

  test('An older ledger opens and round-trips without modifying stored keys',
      () async {
    final oldLedger = jsonEncode({
      'bills': [],
      'income': {'$january': 4750000}
    });
    SharedPreferences.setMockInitialValues({
      'monthlySalary': 47000.25,
      'monthlyBudget.v1': oldLedger,
      'payday': 17,
      'goalName': 'Home',
      'goalAmount': 155000.50,
      'remind': true,
    });
    final prefs = await SharedPreferences.getInstance();
    final bytes = snapshot(prefs);
    expect(Ledger.read(oldLedger).income['$january'], 4750000);
    expect(Ledger.read(oldLedger).extra, isEmpty);
    await applySnapshot(prefs, bytes);
    expect(snapshot(prefs), bytes);
    expect(prefs.getString('monthlyBudget.v1'), oldLedger);
    expect(prefs.getBool('remind'), isTrue);
  });
}
