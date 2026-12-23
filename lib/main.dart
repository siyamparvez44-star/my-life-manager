import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

late Database db;
String lang = 'bn';

const words = {
  'app': ['My Life Manager', 'আমার জীবন ব্যবস্থাপক'],
  'home': ['Home', 'হোম'],
  'reports': ['Reports', 'রিপোর্ট'],
  'tasks': ['Tasks', 'কাজ'],
  'money': ['Money', 'হিসাব'],
  'add': ['Add', 'যোগ করুন'],
  'save': ['Save', 'সংরক্ষণ'],
  'delete': ['Delete', 'মুছুন'],
  'cancel': ['Cancel', 'বাতিল'],
  'confirm': ['Delete this record?', 'এই তথ্যটি মুছবেন?'],
  'empty': ['Nothing here yet. Tap Add.', 'এখনো কিছু নেই। যোগ করুন চাপুন।'],
  'title': ['Title', 'শিরোনাম'],
  'due': ['Deadline', 'শেষ তারিখ'],
  'priority': ['Priority', 'অগ্রাধিকার'],
  'high': ['High', 'বেশি'],
  'normal': ['Normal', 'সাধারণ'],
  'low': ['Low', 'কম'],
  'done': ['Completed', 'সম্পন্ন'],
  'pending': ['Pending', 'বাকি'],
  'overdue': ['Overdue', 'সময় পেরিয়েছে'],
  'amount': ['Amount (৳)', 'পরিমাণ (৳)'],
  'kind': ['Type', 'ধরন'],
  'income': ['Income', 'আয়'],
  'expense': ['Expense', 'ব্যয়'],
  'farm': ['Farming', 'কৃষি'],
  'date': ['Date', 'তারিখ'],
  'activities': ['Today’s activities', 'আজকের কাজকর্ম'],
  'learned': ['New things learned', 'নতুন যা শিখলাম'],
  'problems': ['Problems', 'সমস্যা'],
  'tomorrow': ['Tomorrow’s plan', 'আগামীকালের পরিকল্পনা'],
  'draft': ['Draft', 'খসড়া'],
  'search': ['Search by date or word', 'তারিখ বা শব্দ দিয়ে খুঁজুন'],
  'today': ['Today', 'আজ'],
  'month': ['This month’s balance', 'এ মাসের ব্যালান্স'],
  'required': ['Required', 'আবশ্যক'],
  'bad': ['Enter a valid amount', 'সঠিক পরিমাণ লিখুন'],
};
String t(String k) => words[k]?[lang == 'bn' ? 1 : 0] ?? k;

String iso(DateTime d) => d.toIso8601String().substring(0, 10);
String today() => iso(DateTime.now().toUtc().add(const Duration(hours: 6)));

// Money is stored as whole paisa, so totals have no rounding errors.
int? paisa(String s) {
  const bn = '০১২৩৪৫৬৭৮৯';
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll(bn[i], '$i');
  }
  s = s.trim();
  if (!RegExp(r'^\d{1,12}(\.\d{1,2})?$').hasMatch(s)) return null;
  final a = s.split('.');
  return int.parse(a[0]) * 100 +
      (a.length > 1 ? int.parse(a[1].padRight(2, '0')) : 0);
}

String plain(int v) =>
    '${v ~/ 100}.${(v % 100).toString().padLeft(2, '0')}';
String taka(int v) => '${v < 0 ? '-' : ''}৳${plain(v.abs())}';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  db = await openDatabase(
    p.join(await getDatabasesPath(), 'life.db'),
    version: 1,
    onCreate: (d, v) async {
      await d.execute('CREATE TABLE tasks(id INTEGER PRIMARY KEY, title TEXT NOT NULL, due TEXT, priority TEXT, done INTEGER DEFAULT 0)');
      await d.execute('CREATE TABLE money(id INTEGER PRIMARY KEY, title TEXT NOT NULL, amount INTEGER NOT NULL, kind TEXT, farm INTEGER DEFAULT 0, date TEXT)');
      await d.execute('CREATE TABLE reports(id INTEGER PRIMARY KEY, date TEXT, activities TEXT NOT NULL, learned TEXT, problems TEXT, tomorrow TEXT, draft INTEGER DEFAULT 0)');
      await d.execute('CREATE TABLE settings(k TEXT PRIMARY KEY, v TEXT)');
    },
  );
  final s = await db.query('settings', where: "k = 'lang'");
  if (s.isNotEmpty) lang = s.first['v'] as String;
  runApp(const App());
}

class App extends StatefulWidget {
  const App({super.key});
  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  Future<void> toggle() async {
    lang = lang == 'bn' ? 'en' : 'bn';
    await db.insert('settings', {'k': 'lang', 'v': lang},
        conflictAlgorithm: ConflictAlgorithm.replace);
    setState(() {});
  }

  ThemeData theme(Brightness b) => ThemeData(
      colorSchemeSeed: const Color(0xFF1F6B4A), brightness: b);

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'My Life Manager',
        theme: theme(Brightness.light),
        darkTheme: theme(Brightness.dark),
        locale: Locale(lang),
        supportedLocales: const [Locale('bn'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Shell(toggle),
      );
}

class Shell extends StatefulWidget {
  const Shell(this.toggle, {super.key});
  final VoidCallback toggle;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  String query = '';
  List<Map<String, Object?>> tasks = [], money = [], reports = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final a = await db.query('tasks', orderBy: 'done, due');
    final b = await db.query('money', orderBy: 'date DESC, id DESC');
    final c = await db.query('reports', orderBy: 'date DESC, id DESC');
    if (mounted) {
      setState(() {
        tasks = a;
        money = b;
        reports = c;
      });
    }
  }

  Future<void> edit(String table, [Map<String, Object?>? row]) async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => EditPage(table, row)));
    await load();
  }

  int sum(String kind, String prefix) => money
      .where((m) => m['kind'] == kind && (m['date'] as String).startsWith(prefix))
      .fold(0, (s, m) => s + (m['amount'] as int));

  Widget stat(String label, String value) => Card(
      child: ListTile(
          title: Text(label),
          trailing: Text(value, style: Theme.of(context).textTheme.titleLarge)));

  Widget taskTile(Map<String, Object?> r) => CheckboxListTile(
        value: r['done'] == 1,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(r['title'] as String),
        subtitle: Text('${r['due']}  ${t(r['priority'] as String)}'),
        secondary: IconButton(
            icon: const Icon(Icons.edit), onPressed: () => edit('tasks', r)),
        onChanged: (v) async {
          await db.update('tasks', {'done': v! ? 1 : 0},
              where: 'id = ?', whereArgs: [r['id']]);
          await load();
        },
      );

  List<Widget> body() {
    final List<Widget> none = [Padding(padding: const EdgeInsets.all(32), child: Text(t('empty')))];
    if (tab == 0) {
      final d = today(), m = d.substring(0, 7);
      final done = tasks.where((r) => r['done'] == 1).length;
      final late = tasks.where((r) => r['done'] == 0 && (r['due'] as String).compareTo(d) < 0).length;
      return [
        Text('${t('today')}: $d', style: Theme.of(context).textTheme.headlineSmall),
        stat(t('done'), '$done'),
        stat(t('pending'), '${tasks.length - done}'),
        stat(t('overdue'), '$late'),
        stat(t('income'), taka(sum('income', d))),
        stat(t('expense'), taka(sum('expense', d))),
        stat(t('month'), taka(sum('income', m) - sum('expense', m))),
      ];
    }
    if (tab == 1) {
      final q = query.toLowerCase();
      final found = reports.where((r) => r.values.join(' ').toLowerCase().contains(q));
      return [
        TextField(
            decoration: InputDecoration(labelText: t('search'), prefixIcon: const Icon(Icons.search)),
            onChanged: (v) => setState(() => query = v)),
        for (final r in found)
          ListTile(
              title: Text('${r['date']}${r['draft'] == 1 ? '  (${t('draft')})' : ''}'),
              subtitle: Text(r['activities'] as String, maxLines: 2, overflow: TextOverflow.ellipsis),
              onTap: () => edit('reports', r)),
        if (found.isEmpty) ...none,
      ];
    }
    if (tab == 2) {
      return tasks.isEmpty ? none : tasks.map(taskTile).toList();
    }
    return money.isEmpty
        ? none
        : [
            for (final r in money)
              ListTile(
                  title: Text(r['title'] as String),
                  subtitle: Text('${r['date']}  ${t(r['kind'] as String)}${r['farm'] == 1 ? ', ${t('farm')}' : ''}'),
                  trailing: Text(taka(r['amount'] as int)),
                  onTap: () => edit('money', r)),
          ];
  }

  @override
  Widget build(BuildContext context) {
    const names = ['home', 'reports', 'tasks', 'money'];
    const icons = [Icons.home, Icons.book, Icons.check_circle, Icons.payments];
    return Scaffold(
      appBar: AppBar(title: Text(t('app')), actions: [
        TextButton(onPressed: widget.toggle, child: Text(lang == 'bn' ? 'English' : 'বাংলা'))
      ]),
      body: ListView(
          key: ValueKey(tab),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
          children: body()),
      floatingActionButton: tab == 0
          ? null
          : FloatingActionButton.extended(
              onPressed: () => edit(names[tab]),
              icon: const Icon(Icons.add),
              label: Text(t('add'))),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() {
          tab = i;
          query = '';
        }),
        destinations: [
          for (var i = 0; i < 4; i++)
            NavigationDestination(icon: Icon(icons[i]), label: t(names[i]))
        ],
      ),
    );
  }
}

const fields = {
  'tasks': ['title', 'due', 'priority'],
  'money': ['title', 'amount', 'kind', 'farm', 'date'],
  'reports': ['date', 'activities', 'learned', 'problems', 'tomorrow', 'draft'],
};

class EditPage extends StatefulWidget {
  const EditPage(this.table, this.row, {super.key});
  final String table;
  final Map<String, Object?>? row;
  @override
  State<EditPage> createState() => _EditState();
}

class _EditState extends State<EditPage> {
  final form = GlobalKey<FormState>();
  final v = <String, Object?>{};
  bool saving = false;

  @override
  void initState() {
    super.initState();
    for (final f in fields[widget.table]!) {
      v[f] = widget.row?[f] ??
          {'due': today(), 'date': today(), 'priority': 'normal', 'kind': 'expense', 'farm': 0, 'draft': 0}[f] ??
          '';
    }
    if (widget.row != null && v.containsKey('amount')) {
      v['amount'] = plain(v['amount'] as int);
    }
  }

  Widget field(String f) {
    if (f == 'farm' || f == 'draft') {
      return SwitchListTile(
          title: Text(t(f)),
          value: v[f] == 1,
          onChanged: (x) => setState(() => v[f] = x ? 1 : 0));
    }
    if (f == 'due' || f == 'date') {
      return ListTile(
          title: Text(t(f)),
          subtitle: Text(v[f] as String),
          trailing: const Icon(Icons.calendar_today),
          onTap: () async {
            final d = await showDatePicker(
                context: context,
                initialDate: DateTime.parse(v[f] as String),
                firstDate: DateTime(2000),
                lastDate: DateTime(2100));
            if (d != null) setState(() => v[f] = iso(d));
          });
    }
    if (f == 'priority' || f == 'kind') {
      final options = f == 'kind' ? ['income', 'expense'] : ['high', 'normal', 'low'];
      return DropdownButtonFormField<String>(
          value: v[f] as String,
          decoration: InputDecoration(labelText: t(f)),
          items: [for (final o in options) DropdownMenuItem(value: o, child: Text(t(o)))],
          onChanged: (x) => v[f] = x);
    }
    final long = widget.table == 'reports';
    return TextFormField(
        initialValue: v[f] as String?,
        decoration: InputDecoration(labelText: t(f)),
        maxLines: long ? null : 1,
        keyboardType: f == 'amount'
            ? const TextInputType.numberWithOptions(decimal: true)
            : long ? TextInputType.multiline : TextInputType.text,
        validator: (x) {
          if (f == 'amount') return paisa(x ?? '') == null ? t('bad') : null;
          if ((f == 'title' || f == 'activities') && (x ?? '').trim().isEmpty) return t('required');
          return null;
        },
        onChanged: (x) => v[f] = x);
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    saving = true;
    final data = Map<String, Object?>.from(v);
    if (data.containsKey('amount')) data['amount'] = paisa(data['amount'] as String);
    if (widget.row == null) {
      await db.insert(widget.table, data);
    } else {
      await db.update(widget.table, data, where: 'id = ?', whereArgs: [widget.row!['id']]);
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> remove() async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(content: Text(t('confirm')), actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))),
              TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('delete'))),
            ]));
    if (yes != true) return;
    await db.delete(widget.table, where: 'id = ?', whereArgs: [widget.row!['id']]);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t(widget.table)), actions: [
          if (widget.row != null)
            IconButton(tooltip: t('delete'), onPressed: remove, icon: const Icon(Icons.delete))
        ]),
        body: Form(
            key: form,
            child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  for (final f in fields[widget.table]!) field(f),
                  const SizedBox(height: 24),
                  FilledButton(onPressed: save, child: Text(t('save'))),
                ]))),
      );
}
