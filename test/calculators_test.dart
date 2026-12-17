import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../lib/main.dart';

void main() {
  for (final row in <(Widget, String, String, String)>[
    (const RaiseCalculatorPage(), '40000', '12,5', '₺45.000,00'),
    (const BonusCalculatorPage(), '100.000', '2.5', '₺2.500,00'),
    (const OvertimeCalculatorPage(), '22500', '2', '₺300,00')
  ]) {
    testWidgets('calculation ${row.$1.runtimeType}', (t) async {
      t.view.physicalSize = const Size(390, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: row.$1));
      await t.enterText(find.byType(TextField).first, row.$2);
      await t.enterText(find.byType(TextField).last, row.$3);
      await t.tap(find.text('Hesapla'));
      await t.pumpAndSettle();
      expect(find.textContaining(row.$4), findsWidgets);
      expect(find.byType(AlertDialog), findsNothing);
    });
  }
  testWidgets('Phone navigation and dashboard', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaasSayaciApp());
    await t.pumpAndSettle();
    await t.tap(find.text('Aylık bütçem'));
    await t.pumpAndSettle();
    for (final name in [
      'Ek gelirler',
      'Gider dağılımı',
      'Birikim hedefleri',
      'Hatırlatmalar ve yerel yedek'
    ]) {
      await t.scrollUntilVisible(find.text(name), 180,
          scrollable: find.byType(Scrollable).first);
      await t.tap(find.text(name));
      await t.pumpAndSettle();
    }
    expect(find.text('Şifreli yedek oluştur'), findsOneWidget);
  });
}
