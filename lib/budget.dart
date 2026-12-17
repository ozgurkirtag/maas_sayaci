part of 'main.dart';

const categories = [
  'Kira / aidat',
  'Elektrik',
  'Su',
  'Doğalgaz',
  'Mutfak',
  'Kredi',
  'İnternet / telefon',
  'Ulaşım',
  'Sağlık',
  'Diğer'
];
const months = [
  'Ocak',
  'Şubat',
  'Mart',
  'Nisan',
  'Mayıs',
  'Haziran',
  'Temmuz',
  'Ağustos',
  'Eylül',
  'Ekim',
  'Kasım',
  'Aralık'
];
int monthKey(DateTime d) => d.year * 12 + d.month - 1;
String monthName(int key) => '${months[key % 12]} ${key ~/ 12}';
String tl(int cents) => money(cents / 100);

class Bill {
  int get remainingDebt {
    if (count == 0) return 0;
    var sum = 0;
    for (int m = start; m < start + count; m++) {
      if (!paid.contains(m)) sum += amount(m);
    }
    return sum;
  }

  final String name, category;
  final int start, count, day, cents;
  final List<int> paid;
  final Map<String, int> amounts;
  Bill(this.name, this.category, this.start, this.count, this.day, this.cents,
      this.paid, this.amounts);
  bool active(int m) => m >= start && (count == 0 || m < start + count);
  int amount(int m) => amounts['$m'] ?? cents;
  DateTime due(int m) => DateTime(
      m ~/ 12, m % 12 + 1, day.clamp(1, DateTime(m ~/ 12, m % 12 + 2, 0).day));
  Map<String, dynamic> toJson() => {
        'name': name,
        'category': category,
        'start': start,
        'count': count,
        'day': day,
        'cents': cents,
        'paid': paid,
        'amounts': amounts
      };
  factory Bill.read(Map<String, dynamic> j) => Bill(
      j['name'],
      j['category'],
      j['start'],
      j['count'],
      j['day'],
      j['cents'],
      List<int>.from(j['paid']),
      Map<String, int>.from(j['amounts']));
}

class Ledger {
  final List<Bill> bills;
  final Map<String, int> income;
  final Map<String, int> extra = {};
  final Map<String, List<int>> goals = {};
  int bonus(int m) => extra.entries
      .where((e) => e.key.startsWith('$m-'))
      .fold(0, (s, e) => s + e.value);
  int byCat(int m, String cat) => items(m)
      .where((b) => b.category == cat)
      .fold(0, (s, b) => s + b.amount(m));
  Ledger(this.bills, this.income);
  factory Ledger.read(String data) {
    final obj = jsonDecode(data);
    return Ledger([for (final j in obj['bills']) Bill.read(j)],
        Map<String, int>.from(obj['income']))
      ..extra.addAll(Map<String, int>.from(obj['extra'] ?? {}))
      ..goals.addAll({
        for (final e in (obj['goals'] as Map? ?? {}).entries)
          e.key: List<int>.from(e.value)
      });
  }
  String encode() => jsonEncode(
      {'bills': bills, 'income': income, 'goals': goals, 'extra': extra});
  List<Bill> items(int m) => bills.where((b) => b.active(m)).toList()
    ..sort((a, b) => a.day.compareTo(b.day));
  int total(int m, {bool? paid}) => items(m)
      .where((b) => paid == null || b.paid.contains(m) == paid)
      .fold(0, (sum, b) => sum + b.amount(m));
}

class BudgetPage extends StatefulWidget {
  const BudgetPage({super.key});
  @override
  State<BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends State<BudgetPage> {
  void refreshPage({bool? locked}) => setState(() {
        busy = locked ?? busy;
      });
  static const storage = 'monthlyBudget.v1';
  int m = monthKey(DateTime.now());
  late SharedPreferences prefs;
  Ledger? data;
  bool error = false, busy = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(storage);
      final value = saved == null ? Ledger([], {}) : Ledger.read(saved);
      if (mounted) {
        setState(() => data = value);
        if (prefs.getBool("remind") == true) await syncDates();
      }
    } catch (_) {
      if (mounted) setState(() => error = true);
    }
  }

  Future<void> change(VoidCallback update) async {
    if (busy || !mounted) return;
    final previous = data!.encode();
    setState(() {
      busy = true;
      update();
    });
    try {
      if (!await prefs.setString(storage, data!.encode()))
        throw StateError('save');
      if (prefs.getBool('remind') == true) await syncDates();
    } catch (_) {
      if (mounted) {
        setState(() => data = Ledger.read(previous));
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Kaydedilemedi. Tekrar deneyin.')));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> amountDialog(
      String label, int cents, void Function(int) save) async {
    String raw = cents == 0 ? '' : editAmount(cents / 100);
    final result = await showDialog<int>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, refresh) => AlertDialog(
                    title: Text(label),
                    content: TextFormField(
                        initialValue: raw,
                        autofocus: true,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                            labelText: monthName(m), suffixText: 'TL'),
                        onChanged: (v) => refresh(() => raw = v)),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: const Text('Vazgeç')),
                      FilledButton(
                          onPressed: parseMoney(raw) > 0 || raw == '0'
                              ? () => Navigator.pop(
                                  c, (parseMoney(raw) * 100).round())
                              : null,
                          child: const Text('Kaydet'))
                    ])));
    if (result != null) await change(() => save(result));
  }

  Future<void> add() async {
    final b = await showModalBottomSheet<Bill>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (c) => BillEditor(m));
    if (b != null) await change(() => data!.bills.add(b));
  }

  Future<void> remove(Bill b) async {
    final result = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
                title: Text(b.name),
                content: const Text(
                    'Bu aydan itibaren durdurursan eski kayıtlar korunur. Tümünü silersen geçmiş ödemeler de silinir.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Vazgeç')),
                  if (b.start < m)
                    TextButton(
                        onPressed: () => Navigator.pop(c, 'end'),
                        child: const Text('Bu aydan itibaren durdur')),
                  TextButton(
                      onPressed: () => Navigator.pop(c, 'delete'),
                      child: const Text('Tümünü sil'))
                ]));
    if (result != null)
      await change(() {
        data!.bills.remove(b);
        if (result == 'end')
          data!.bills.add(Bill(
              b.name,
              b.category,
              b.start,
              m - b.start,
              b.day,
              b.cents,
              b.paid.where((x) => x < m).toList(),
              Map.of(b.amounts)..removeWhere((k, v) => int.parse(k) >= m)));
      });
  }

  @override
  Widget build(BuildContext context) {
    final l = data;
    if (l == null)
      return Scaffold(
          appBar: AppBar(),
          body: Center(
              child: error
                  ? const Text('Kayıtlar okunamadı. Veriler korunuyor.')
                  : const CircularProgressIndicator()));
    final baseIncome = l.income['$m'] ??
        ((prefs.getDouble('monthlySalary') ?? 0) * 100).round();
    final income = baseIncome + l.bonus(m);
    final paid = l.total(m, paid: true),
        pending = l.total(m, paid: false),
        balance = income - paid - pending;
    final bills = l.items(m);
    final now = DateTime.now(),
        today = DateTime.now().copyWith(
            hour: 0, minute: 0, second: 0, millisecond: 0, microsecond: 0);
    final next = bills.where((b) => !b.paid.contains(m)).firstOrNull;
    Widget stat(String label, int value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(child: Text(label)),
          Flexible(
              child: Text(tl(value),
                  style: const TextStyle(fontWeight: FontWeight.bold)))
        ]));
    return Scaffold(
        appBar: AppBar(title: const Text('Aylık bütçem'), actions: [
          IconButton(
              tooltip: 'Bu ay',
              onPressed: () => setState(() => m = monthKey(now)),
              icon: const Icon(Icons.today))
        ]),
        bottomNavigationBar: SafeArea(
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                    onPressed: busy ? null : add,
                    icon: const Icon(Icons.add),
                    label: const Text('Gider veya taksit ekle')))),
        body: SafeArea(
            child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                children: [
              Row(children: [
                IconButton(
                    tooltip: 'Önceki ay',
                    onPressed: () => setState(() => m--),
                    icon: const Icon(Icons.chevron_left)),
                Expanded(
                    child: Text(monthName(m),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge)),
                IconButton(
                    tooltip: 'Sonraki ay',
                    onPressed: () => setState(() => m++),
                    icon: const Icon(Icons.chevron_right))
              ]),
              Card(
                  color: const Color(0xff113b31),
                  child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(balance < 0
                                ? 'Planlanan açık'
                                : 'Tüm ödemelerden sonra kalan'),
                            Text(tl(balance.abs()),
                                style: TextStyle(
                                    fontSize: 30,
                                    fontWeight: FontWeight.bold,
                                    color: balance < 0
                                        ? Colors.orangeAccent
                                        : const Color(0xff87ffbf))),
                            const SizedBox(height: 12),
                            LinearProgressIndicator(
                                value: income > 0
                                    ? ((paid + pending) / income).clamp(0, 1)
                                    : 0,
                                minHeight: 7,
                                borderRadius: BorderRadius.circular(6)),
                            const SizedBox(height: 10),
                            TextButton.icon(
                                onPressed: () => amountDialog('Aylık net gelir',
                                    baseIncome, (v) => l.income['$m'] = v),
                                icon: const Icon(Icons.edit, size: 17),
                                label: Text('Ana gelir: ${tl(baseIncome)}')),
                            if (!l.income.containsKey('$m'))
                              const Text(
                                  'Maaş sayacındaki güncel değer. Bu aya özel gelir için düzenle.',
                                  style: TextStyle(fontSize: 12)),
                            stat('Toplam gelir', income),
                            stat('Ödendi', paid),
                            stat('Şu an kalan', income - paid),
                            stat('Bekleyen', pending),
                            const Divider(),
                            stat('Toplam gider', paid + pending)
                          ]))),
              if (next != null)
                Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                        '${next.due(m).isBefore(today) ? "Vadesi geçti" : next.due(m) == today ? "Bugün" : "Sıradaki ödeme"} • ${next.name} • ${next.due(m).day} ${months[m % 12]} • ${tl(next.amount(m))}',
                        style: TextStyle(
                            color: next.due(m).isBefore(today)
                                ? Colors.orangeAccent
                                : Colors.lightGreenAccent))),
              extras(l, paid + pending - l.total(m - 1), paid + pending),
              if (bills.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(18),
                    child: Text(
                        'Bu ay için gider eklenmedi. Kiranı, faturalarını veya bir kredi taksitini ekleyerek başla.')),
              if (bills.isNotEmpty) ...[
                const Padding(
                    padding: EdgeInsets.all(10),
                    child: Text(
                        'Ödeyince işaretle. Bu ayın tutarını değiştirmek için satıra dokun.')),
                for (final b in bills)
                  Card(
                      child: ListTile(
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 6),
                          leading: Checkbox(
                              value: b.paid.contains(m),
                              onChanged: busy
                                  ? null
                                  : (v) => change(() {
                                        if (v == true) {
                                          b.paid.add(m);
                                        } else {
                                          b.paid.remove(m);
                                        }
                                      })),
                          title: Text('${b.name} · ${tl(b.amount(m))}'),
                          subtitle: Text(
                              '${b.category} · ${b.due(m).day} ${months[m % 12]}\n${b.paid.contains(m) ? "Ödendi" : b.due(m).isBefore(today) ? "Gecikti" : "Bekliyor"}${b.count == 0 ? " · Her ay" : b.count == 1 ? "" : " · ${m - b.start + 1}/${b.count} taksit\nBitiş: ${b.due(b.start + b.count - 1).day} ${monthName(b.start + b.count - 1)} · Kalan: ${b.count - b.paid.length} taksit\nKalan taksit borcu: ${tl(b.remainingDebt)}"}'),
                          onTap: () => amountDialog(
                              b.name, b.amount(m), (v) => b.amounts['$m'] = v),
                          trailing: IconButton(
                              tooltip: 'Ödemeyi yönet',
                              icon: const Icon(Icons.more_vert),
                              onPressed: () => remove(b)))),
              ],
              const BudgetAd(),
              const Text(
                  'Yalnızca takip içindir. Banka bağlantısı veya otomatik ödeme yoktur. Veriler bu cihazda saklanır.',
                  style: TextStyle(fontSize: 12))
            ])));
  }
}

class BillEditor extends StatefulWidget {
  final int month;
  const BillEditor(this.month, {super.key});
  @override
  State<BillEditor> createState() => _BillEditorState();
}

class _BillEditorState extends State<BillEditor> {
  String category = categories.first,
      name = '',
      price = '',
      day = '1',
      count = '';
  int kind = 0;
  @override
  Widget build(BuildContext context) {
    final cents = (parseMoney(price) * 100).round(),
        d = int.tryParse(day) ?? 0,
        n = kind == 0
            ? 1
            : kind == 1
                ? 0
                : int.tryParse(count) ?? 0;
    final ok =
        cents > 0 && d >= 1 && d <= 31 && (kind != 2 || n >= 2 && n <= 600);
    Widget field(String label, ValueChanged<String> fn,
            {String? value, bool numeric = true}) =>
        Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TextFormField(
                initialValue: value,
                keyboardType: numeric
                    ? const TextInputType.numberWithOptions(decimal: true)
                    : TextInputType.text,
                decoration: InputDecoration(
                    labelText: label, border: const OutlineInputBorder()),
                onChanged: (v) => setState(() => fn(v))));
    return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            20, 22, 20, MediaQuery.viewInsetsOf(context).bottom + 26),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Yeni gider · ${monthName(widget.month)}',
              style: Theme.of(context).textTheme.titleLarge),
          DropdownButtonFormField<String>(
              initialValue: category,
              decoration: const InputDecoration(labelText: 'Kategori'),
              items: [
                for (final c in categories)
                  DropdownMenuItem(value: c, child: Text(c))
              ],
              onChanged: (v) => setState(() => category = v!)),
          field('Ad (isteğe bağlı)', (v) => name = v, numeric: false),
          field('Aylık tutar (TL)', (v) => price = v),
          field('Ödeme günü (1–31)', (v) => day = v, value: '1'),
          const Text('Kısa aylarda ayın son günü kullanılır.'),
          Wrap(spacing: 8, children: [
            for (int i = 0; i < 3; i++)
              ChoiceChip(
                  label: Text(['Tek sefer', 'Her ay', 'Taksit'][i]),
                  selected: kind == i,
                  onSelected: (_) => setState(() => kind = i))
          ]),
          if (kind == 2)
            field('Bu ay dahil taksit sayısı (2–600)', (v) => count = v),
          if (kind == 2 && ok)
            Text(
                'Bitiş: ${monthName(widget.month + n - 1)} • Toplam: ${tl(cents * n)}'),
          const SizedBox(height: 16),
          FilledButton(
              onPressed: ok
                  ? () => Navigator.pop(
                      context,
                      Bill(name.trim().isEmpty ? category : name.trim(),
                          category, widget.month, n, d, cents, [], {}))
                  : null,
              child: const Text('Kaydet'))
        ]));
  }
}
