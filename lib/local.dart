part of 'main.dart';

const local = MethodChannel('salary/local');
Future<SecretKey> _derive(String password, List<int> salt) =>
    Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 600000, bits: 256)
        .deriveKeyFromPassword(password: password, nonce: salt);
Future<String> seal(List<String> args) async {
  final salt = SecretKeyData.random(length: 16).bytes;
  final box = await AesGcm.with256bits()
      .encrypt(utf8.encode(args[0]), secretKey: await _derive(args[1], salt));
  return 'MSB1' + base64Encode([...salt, ...box.concatenation()]);
}

Future<String> unseal(List<String> args) async {
  if (!args[0].startsWith('MSB1')) throw const FormatException();
  final bytes = base64Decode(args[0].substring(4));
  final box = SecretBox.fromConcatenation(bytes.sublist(16),
      nonceLength: 12, macLength: 16);
  return utf8.decode(await AesGcm.with256bits()
      .decrypt(box, secretKey: await _derive(args[1], bytes.sublist(0, 16))));
}

const prefKeys = [
  'monthlyBudget.v1',
  'monthlySalary',
  'payday',
  'goalName',
  'goalAmount'
];
String snapshot(SharedPreferences prefs) => jsonEncode({
      for (final k in prefKeys)
        if (prefs.containsKey(k)) k: prefs.get(k)
    });
Future<void> applySnapshot(SharedPreferences prefs, String text) async {
  final json = jsonDecode(text) as Map<String, dynamic>;
  if (json.keys.any((k) => !prefKeys.contains(k)))
    throw const FormatException();
  if (json.containsKey(prefKeys.first)) Ledger.read(json[prefKeys.first]);
  for (final k in prefKeys) {
    final v = json[k];
    final ok = v == null
        ? await prefs.remove(k)
        : v is String
            ? await prefs.setString(k, v)
            : v is int
                ? await prefs.setInt(k, v)
                : await prefs.setDouble(k, v as double);
    if (!ok) throw StateError('save');
  }
}

List<int> remindersFor(Ledger l, DateTime now) {
  final dates = <int>{};
  for (int m = monthKey(now); m <= monthKey(now) + 12; m++) {
    for (final b in l.items(m)) {
      if (b.paid.contains(m)) continue;
      final due = b.due(m);
      for (int offset in [1, 0]) {
        final time = DateTime(due.year, due.month, due.day - offset, 9);
        if (time.isAfter(now)) dates.add(time.millisecondsSinceEpoch);
      }
    }
  }
  return dates.toList()..sort();
}

extension LocalTools on _BudgetPageState {
  void alert(String s) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> syncDates() async {
    if (!kReleaseMode && defaultTargetPlatform != TargetPlatform.android)
      return;
    try {
      await local.invokeMethod(
          'dates',
          prefs.getBool('remind') == true
              ? remindersFor(data!, DateTime.now())
              : <int>[]);
    } on MissingPluginException {
      return;
    } on PlatformException {
      alert('Hatırlatmalar güncellenemedi.');
    }
  }

  Future<void> toggle(bool value) async {
    if (value && await local.invokeMethod<bool>('permit') != true) {
      alert('Bildirimler için Android ayarlarından izin verin.');
      return;
    }
    await prefs.setBool('remind', value);
    await syncDates();
    if (mounted) refreshPage();
  }

  Future<void> backup(bool restore) async {
    String pass = '', repeat = '';
    final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
                    title: Text(
                        restore ? 'Yerel yedeği aç' : 'Şifreli yedek oluştur'),
                    scrollable: true,
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(restore
                          ? 'Geçerli yedeği açtıktan sonra değiştirme onayı istenir.'
                          : 'Telefonunuzdaki dosyayı yeni telefona kendiniz aktarın. Parolayı unutursanız yedeği kurtaramazsınız.'),
                      TextField(
                          obscureText: true,
                          enableSuggestions: false,
                          autocorrect: false,
                          decoration: const InputDecoration(
                              labelText: 'Parola (en az 10 karakter)'),
                          onChanged: (s) => update(() => pass = s)),
                      if (!restore)
                        TextField(
                            obscureText: true,
                            enableSuggestions: false,
                            autocorrect: false,
                            decoration: const InputDecoration(
                                labelText: 'Parolayı tekrarla'),
                            onChanged: (s) => update(() => repeat = s))
                    ]),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Vazgeç')),
                      FilledButton(
                          onPressed:
                              pass.length >= 10 && (restore || pass == repeat)
                                  ? () => Navigator.pop(ctx, true)
                                  : null,
                          child: const Text('Dosya seç'))
                    ])));
    if (accepted != true || !mounted) return;
    refreshPage(locked: true);
    try {
      final before = snapshot(prefs);
      if (!restore) {
        final encrypted = await compute(seal, [before, pass]);
        if (encrypted.length > 4000000) {
          alert('Yedek dosyası çok büyük.');
          return;
        }
        if (await local.invokeMethod<String>('write', encrypted) == 'ok')
          alert('Şifreli yedek kaydedildi.');
        return;
      }
      final blob = await local.invokeMethod<String>('read');
      if (blob == null) return;
      final raw = await compute(unseal, [blob, pass]);
      final ledger = Ledger.read(
          jsonDecode(raw)[prefKeys.first] ?? '{"bills":[],"income":{}}');
      if (!mounted) return;
      final yes = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
                  title: const Text('Yedeği geri yükle?'),
                  content: Text(
                      'Yedekte ${ledger.bills.length} gider kaydı var. Mevcut maaş, hedef, gelir ve bütçe kayıtlarının yerini alacak.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Vazgeç')),
                    FilledButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: const Text('Değiştir'))
                  ]));
      if (yes != true) return;
      try {
        await applySnapshot(prefs, raw);
      } catch (_) {
        await applySnapshot(prefs, before);
        rethrow;
      }
      data = ledger;
      await syncDates();
      alert('Yedek geri yüklendi.');
    } catch (_) {
      alert('İşlem tamamlanamadı. Dosyayı ve parolayı kontrol edin.');
    } finally {
      if (mounted) refreshPage(locked: false);
    }
  }

  Future<void> addGoal() async {
    String name = '', raw = '';
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, u) => AlertDialog(
                    title: const Text('Yeni birikim hedefi'),
                    scrollable: true,
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      TextField(
                          maxLength: 40,
                          decoration: const InputDecoration(
                              labelText: 'Hedef adı',
                              hintText: 'Araba, tatil, ev'),
                          onChanged: (v) => u(() => name = v.trim())),
                      TextField(
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                              labelText: 'Hedef tutarı (TL)'),
                          onChanged: (v) => u(() => raw = v))
                    ]),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: const Text('Vazgeç')),
                      FilledButton(
                          onPressed: name.isNotEmpty &&
                                  !data!.goals.containsKey(name) &&
                                  parseMoney(raw) > 0
                              ? () => Navigator.pop(c, true)
                              : null,
                          child: const Text('Ekle'))
                    ])));
    if (ok == true)
      await change(
          () => data!.goals[name] = [(parseMoney(raw) * 100).round(), 0]);
  }

  Widget extras(Ledger l, int delta, int total) {
    return Column(children: [
      ExpansionTile(
          title: const Text('Ek gelirler'),
          subtitle: Text(tl(l.bonus(m))),
          children: [
            for (final name in ['Prim', 'İkramiye', 'Kira', 'Diğer'])
              ListTile(
                  title: Text(name),
                  trailing: Text(tl(l.extra['$m-$name'] ?? 0)),
                  onTap: () => amountDialog(name, l.extra['$m-$name'] ?? 0,
                      (v) => l.extra['$m-$name'] = v))
          ]),
      ExpansionTile(
          title: const Text('Gider dağılımı'),
          subtitle: Text(l.items(m - 1).isEmpty
              ? 'Geçen ay için kayıt yok'
              : delta == 0
                  ? 'Geçen ayla aynı'
                  : 'Geçen aya göre ${tl(delta.abs())} ${delta > 0 ? "artış" : "azalış"}'),
          children: [
            Text('Geçen ay: ${tl(l.total(m - 1))} • Bu ay: ${tl(total)}'),
            for (final cat in categories)
              if (l.byCat(m, cat) > 0)
                ListTile(
                    title: Text(cat),
                    subtitle: LinearProgressIndicator(
                        minHeight: 8,
                        value: l.byCat(m, cat) / total,
                        color: Colors.primaries[categories.indexOf(cat)]),
                    trailing: Text(
                        '${tl(l.byCat(m, cat))} • %${(l.byCat(m, cat) * 100 / total).round()}'))
          ]),
      ExpansionTile(title: const Text('Birikim hedefleri'), children: [
        const Text(
            'Biriktirdiğin tutarı güncellemek için hedefe dokun. Bu tutar giderlere eklenmez.'),
        for (final e in l.goals.entries)
          ListTile(
              title: Text(e.key),
              subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${tl(e.value.last)} / ${tl(e.value.first)}'),
                    LinearProgressIndicator(
                        value: (e.value.last / e.value.first).clamp(0, 1))
                  ]),
              onTap: () => amountDialog('Toplam birikim • ${e.key}',
                  e.value.last, (v) => e.value.last = v),
              trailing: IconButton(
                  tooltip: 'Hedefi kaldır',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (await showDialog<bool>(
                            context: context,
                            builder: (c) => AlertDialog(
                                    title: Text('${e.key} silinsin mi?'),
                                    actions: [
                                      TextButton(
                                          onPressed: () => Navigator.pop(c),
                                          child: const Text('Vazgeç')),
                                      TextButton(
                                          onPressed: () =>
                                              Navigator.pop(c, true),
                                          child: const Text('Sil'))
                                    ])) ==
                        true) await change(() => l.goals.remove(e.key));
                  })),
        TextButton(onPressed: addGoal, child: const Text('Hedef ekle'))
      ]),
      ExpansionTile(
          title: const Text('Hatırlatmalar ve yerel yedek'),
          children: [
            SwitchListTile(
                title: const Text('Ödeme bildirimi'),
                subtitle: const Text(
                    'Bir gün önce ve vade günü sabah 09.00 civarında. Pil ayarları geciktirebilir.'),
                value: prefs.getBool('remind') == true,
                onChanged: toggle),
            ListTile(
                title: const Text('Şifreli yedek oluştur'),
                leading: const Icon(Icons.save_alt),
                onTap: busy ? null : () => backup(false)),
            ListTile(
                title: const Text('Yedekten geri yükle'),
                leading: const Icon(Icons.restore),
                onTap: busy ? null : () => backup(true))
          ])
    ]);
  }
}
