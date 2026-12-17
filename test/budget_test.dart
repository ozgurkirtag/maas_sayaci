import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../lib/main.dart';

void main() {
  test('finance ledger', () {
    final m = monthKey(DateTime(2026, 12));
    final loan =
        Bill('Taşıt', 'Kredi', m, 3, 31, 10000, [m], {'${m + 1}': 15000});
    final l = Ledger([loan], {})
      ..goals['Ev'] = [100000, 5000]
      ..extra['$m-Prim'] = 1100;
    final decoded = Ledger.read(l.encode());
    expect(decoded.goals['Ev']!.last, 5000);
    expect(decoded.bonus(m), 1100);
    expect(decoded.bonus(m + 1), 0);
    expect(decoded.byCat(m + 1, 'Kredi'), 15000);
    expect(decoded.bills.first.remainingDebt, 25000);
    expect(remindersFor(decoded, DateTime(2026, 12, 1)).length, 4);
  });
  test('encrypted backup rejects tampering', () async {
    final e = await seal(['example', 'sample-backup-pass']);
    expect(await unseal([e, 'sample-backup-pass']), 'example');
    await expectLater(unseal([e, 'another-backup-pass']), throwsA(anything));
  }, timeout: const Timeout(Duration(minutes: 2)));
  test('kuruş', () {
    for (final s in ['1.234,56', '1234.56', '1234,56']) {
      expect(parseMoney(s), 1234.56);
    }
    expect(parseMoney('50.000'), 50000);
    expect(parseMoney('NaN'), 0);
    expect(parseMoney('-1'), 0);
    expect(parseMoney(editAmount(300.05)), 300.05);
  });
  test('month boundary', () {
    for (int m = 1; m <= 12; m++) {
      expect(monthFraction(DateTime(2028, m + 1, 0, 23, 59, 59)), lessThan(1));
      expect(monthFraction(DateTime(2028, m)), 0);
    }
    expect(salaryDate(DateTime(2028, 2, 29, 18), 31), DateTime(2028, 2, 29));
    expect(salaryDate(DateTime(2026, 12, 29), 4), DateTime(2027, 1, 4));
  });
  test('installments and rollover', () {
    final m = monthKey(DateTime(2027, 12));
    final b = Bill('Ev', 'Kredi', m, 3, 31, 5010, [m], {'${m + 1}': 6020});
    final l = Ledger.read(Ledger([
      b,
      Bill('Su', 'Su', m, 0, 1, 50, [], {}),
      Bill('Tek', 'Diğer', m, 1, 3, 25, [], {})
    ], {
      '$m': 999
    }).encode());
    expect(l.total(m - 1), 0);
    expect(l.total(m), 5085);
    expect(l.total(m, paid: false), 75);
    expect(l.total(m + 1, paid: false), 6070);
    expect(l.total(m + 2), 5060);
    expect(l.total(m + 3), 50);
    expect(b.due(m + 2), DateTime(2028, 2, 29));
    expect(l.income['$m'], 999);
  });
  testWidgets('add, settle, next month, reopen', (t) async {
    t.view.physicalSize = const Size(400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'monthlySalary': 20000.0});
    await t.pumpWidget(const MaterialApp(home: BudgetPage()));
    await t.pumpAndSettle();
    await t.tap(find.text('Gider veya taksit ekle'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).at(1), '1000,50');
    await t.tap(find.text('Her ay'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Kaydet'));
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(find.text('₺18.999,50'), findsOneWidget);
    await t.scrollUntilVisible(find.byType(Checkbox), 250);
    await t.tap(find.byType(Checkbox));
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView), const Offset(0, 1200));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Sonraki ay'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.byType(Checkbox), 250);
    expect(t.widget<Checkbox>(find.byType(Checkbox)).value, false);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(const MaterialApp(home: BudgetPage()));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.byType(Checkbox), 250);
    expect(t.widget<Checkbox>(find.byType(Checkbox)).value, true);
  });
}
