import 'package:flutter/material.dart';
import '../core/api.dart';
import '../core/ids.dart';
import '../core/result.dart';
import '../core/ui.dart';

/// Add or edit one expense (ice, transport, labour...). Returns true when saved.
Future<bool> showExpenseSheet(BuildContext c, {Map? existing}) async =>
    (await sheet<bool>(c, ExpenseForm(existing: existing))) == true;

/// Add or edit one savings entry. Returns true when saved.
Future<bool> showSavingsSheet(BuildContext c, {Map? existing}) async =>
    (await sheet<bool>(c, SavingsForm(existing: existing))) == true;

const _expenseKinds = [
  'Ice',
  'Transport',
  'Labour',
  'Packing',
  'Fuel',
  'Rent',
  'Food',
  'Other'
];

Future<DateTime?> _pickDate(BuildContext c, DateTime? current) {
  final now = DateTime.now();
  return showDatePicker(
      context: c,
      initialDate: current ?? now,
      firstDate: DateTime(now.year - 3),
      lastDate: now.add(const Duration(days: 1)));
}

Widget _modeButtons(String? mode, void Function(String?) on) =>
    SegmentedButton<String>(
        emptySelectionAllowed: true,
        segments: const [
          ButtonSegment(
              value: 'cash', label: Text('Cash'), icon: Icon(Icons.payments)),
          ButtonSegment(
              value: 'upi', label: Text('UPI'), icon: Icon(Icons.qr_code))
        ],
        selected: mode == null ? <String>{} : {mode},
        onSelectionChanged: (s) => on(s.isEmpty ? null : s.first));

// ====================================================================== expenses
class ExpenseForm extends StatefulWidget {
  final Map? existing;
  const ExpenseForm({super.key, this.existing});
  @override
  State<ExpenseForm> createState() => _EF();
}

class _EF extends State<ExpenseForm> {
  final amount = TextEditingController();
  final other = TextEditingController();
  final note = TextEditingController();
  final String key = newKey();
  String kind = 'Ice';
  String? mode;
  DateTime date = DateTime.now();

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      amount.text = fmt(nz(e['amount']));
      final cat = '${e['category'] ?? ''}';
      if (_expenseKinds.contains(cat)) {
        kind = cat;
      } else if (cat.isNotEmpty) {
        kind = 'Other';
        other.text = cat;
      } else {
        kind = 'Other';
        other.text = '${e['description'] ?? ''}';
      }
      mode = e['payment_mode'] == null ? null : '${e['payment_mode']}';
      note.text = '${e['note'] ?? ''}';
      date = DateTime.tryParse('${e['expense_date']}') ?? DateTime.now();
    }
  }

  Future<void> save() async {
    if (n(amount.text) <= 0) {
      toast(context, 'Type the amount');
      return;
    }
    final cat = kind == 'Other' && other.text.trim().isNotEmpty
        ? other.text.trim()
        : kind;
    final body = <String, dynamic>{
      'amount': fmt(n(amount.text)),
      'category': cat,
      'expense_date': isoDate(date),
      'note': note.text.trim(),
      if (mode != null) 'payment_mode': mode,
    };
    final ex = widget.existing;
    final saved = await runWithResult(
      context,
      action: () => ex == null
          ? Api.req('POST', '/api/v1/expenses', body: body, key: key)
          : Api.req('PUT', '/api/v1/expenses/${ex['id']}', body: body),
      working: 'Saving expense...',
      okTitle: ex == null ? 'Expense saved' : 'Expense updated',
      okLines: (_) => [inr(n(amount.text)), cat],
      retryable: true,
    );
    if (saved && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext c) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        Text(widget.existing == null ? 'Add expense' : 'Edit expense',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        numField(amount, 'Amount (₹)', autofocus: true),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in _expenseKinds)
            ChoiceChip(
                label: Text(k),
                selected: kind == k,
                onSelected: (_) => setState(() => kind = k)),
        ]),
        if (kind == 'Other') ...[
          const SizedBox(height: 10),
          TextField(
              controller: other,
              maxLength: 60,
              decoration: const InputDecoration(
                  labelText: 'What for?', counterText: '')),
        ],
        const SizedBox(height: 10),
        _modeButtons(mode, (m) => setState(() => mode = m)),
        const SizedBox(height: 10),
        OutlinedButton.icon(
            onPressed: () async {
              final d = await _pickDate(context, date);
              if (d != null) setState(() => date = d);
            },
            icon: const Icon(Icons.calendar_today),
            label: Text('Date: ${niceDate(isoDate(date))}')),
        const SizedBox(height: 10),
        TextField(
            controller: note,
            maxLength: 500,
            decoration: const InputDecoration(
                labelText: 'Note (optional)', counterText: '')),
        const SizedBox(height: 10),
        FilledButton(onPressed: save, child: const Text('Save expense')),
      ]);
}

class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key});
  @override
  State<ExpensesPage> createState() => _EP();
}

class _EP extends State<ExpensesPage> {
  int v = 0;
  late DateTime from = DateTime(DateTime.now().year, DateTime.now().month, 1);

  Future<void> add() async {
    if (await showExpenseSheet(context) && mounted) setState(() => v++);
  }

  Future<void> edit(Map e) async {
    if (await showExpenseSheet(context, existing: e) && mounted) {
      setState(() => v++);
    }
  }

  Future<void> del(Map e) async {
    if (!await confirm(context, 'Delete this expense?')) return;
    if (!mounted) return;
    final ok = await runWithResult(
      context,
      action: () => Api.req('DELETE', '/api/v1/expenses/${e['id']}',
          key: newKey()),
      working: 'Deleting expense...',
      okTitle: 'Expense deleted',
      retryable: true,
    );
    if (ok && mounted) setState(() => v++);
  }

  Future<void> pickFrom() async {
    final d = await _pickDate(context, from);
    if (d != null) setState(() {
      from = d;
      v++;
    });
  }

  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(title: const Text('Expenses')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: add,
          icon: const Icon(Icons.add),
          label: const Text('Add expense')),
      body: Fut(
          key: ValueKey('$v${isoDate(from)}'),
          cacheKey: 'expenses:${isoDate(from)}',
          load: () => Api.req('GET', '/api/v1/expenses',
              q: {'from_date': isoDate(from)}),
          build: (c, x, re) {
            final d = M(x);
            final es = L(d['entries']);
            return RefreshIndicator(
                onRefresh: re,
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                    children: [
                      Panel(
                          onTap: pickFrom,
                          child: Row(children: [
                            const Icon(Icons.calendar_today, color: ocean),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Text('From ${niceDate(isoDate(from))}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700))),
                            Text(inr(d['total']),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 20,
                                    color: coral)),
                          ])),
                      if (es.isEmpty) const EmptyNote('No expenses in this period.'),
                      for (final e in es)
                        Panel(
                            child: Row(children: [
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(
                                    '${e['category'] ?? e['description'] ?? 'Expense'}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800)),
                                Text(
                                    '${niceDate('${e['expense_date']}')}${e['payment_mode'] == null ? '' : ' \u2022 ${'${e['payment_mode']}'.toUpperCase()}'}',
                                    style: const TextStyle(
                                        color: Colors.black54, fontSize: 12)),
                                if ('${e['note'] ?? ''}'.isNotEmpty)
                                  Text('${e['note']}',
                                      style: const TextStyle(
                                          color: Colors.black54,
                                          fontSize: 12)),
                              ])),
                          Text(inr(e['amount']),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 16)),
                          PopupMenuButton<String>(
                              tooltip: 'More',
                              onSelected: (a) =>
                                  a == 'edit' ? edit(e as Map) : del(e as Map),
                              itemBuilder: (_) => const [
                                    PopupMenuItem(
                                        value: 'edit', child: Text('Update')),
                                    PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Delete')),
                                  ]),
                        ])),
                    ]));
          }));
}

// ====================================================================== savings
class SavingsForm extends StatefulWidget {
  final Map? existing;
  const SavingsForm({super.key, this.existing});
  @override
  State<SavingsForm> createState() => _SF();
}

class _SF extends State<SavingsForm> {
  final amount = TextEditingController();
  final note = TextEditingController();
  final String key = newKey();
  String type = 'deposit';
  String? mode;
  DateTime date = DateTime.now();

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      amount.text = fmt(nz(e['amount']));
      type = '${e['entry_type']}' == 'withdrawal' ? 'withdrawal' : 'deposit';
      mode = e['payment_mode'] == null ? null : '${e['payment_mode']}';
      note.text = '${e['note'] ?? ''}';
      date = DateTime.tryParse('${e['entry_date']}') ?? DateTime.now();
    }
  }

  Future<void> save() async {
    if (n(amount.text) <= 0) {
      toast(context, 'Type the amount');
      return;
    }
    final body = <String, dynamic>{
      'amount': fmt(n(amount.text)),
      'entry_type': type,
      'entry_date': isoDate(date),
      'note': note.text.trim(),
      if (mode != null) 'payment_mode': mode,
    };
    final ex = widget.existing;
    final saved = await runWithResult(
      context,
      action: () => ex == null
          ? Api.req('POST', '/api/v1/savings', body: body, key: key)
          : Api.req('PUT', '/api/v1/savings/${ex['id']}', body: body),
      working: 'Saving...',
      okTitle: ex == null ? 'Savings saved' : 'Savings updated',
      okLines: (_) => [
        inr(n(amount.text)),
        type == 'deposit' ? 'Put in savings' : 'Taken out of savings'
      ],
      retryable: true,
    );
    if (saved && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext c) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        Text(widget.existing == null ? 'Savings' : 'Edit savings',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        SegmentedButton<String>(segments: const [
          ButtonSegment(
              value: 'deposit',
              label: Text('Put in'),
              icon: Icon(Icons.south_west)),
          ButtonSegment(
              value: 'withdrawal',
              label: Text('Take out'),
              icon: Icon(Icons.north_east))
        ], selected: {
          type
        }, onSelectionChanged: (s) => setState(() => type = s.first)),
        const SizedBox(height: 12),
        numField(amount, 'Amount (₹)', autofocus: true),
        const SizedBox(height: 10),
        _modeButtons(mode, (m) => setState(() => mode = m)),
        const SizedBox(height: 10),
        OutlinedButton.icon(
            onPressed: () async {
              final d = await _pickDate(context, date);
              if (d != null) setState(() => date = d);
            },
            icon: const Icon(Icons.calendar_today),
            label: Text('Date: ${niceDate(isoDate(date))}')),
        const SizedBox(height: 10),
        TextField(
            controller: note,
            maxLength: 500,
            decoration: const InputDecoration(
                labelText: 'Note (optional)', counterText: '')),
        const SizedBox(height: 10),
        FilledButton(onPressed: save, child: const Text('Save')),
      ]);
}

class SavingsPage extends StatefulWidget {
  const SavingsPage({super.key});
  @override
  State<SavingsPage> createState() => _SP();
}

class _SP extends State<SavingsPage> {
  int v = 0;

  Future<void> add() async {
    if (await showSavingsSheet(context) && mounted) setState(() => v++);
  }

  Future<void> edit(Map e) async {
    if (await showSavingsSheet(context, existing: e) && mounted) {
      setState(() => v++);
    }
  }

  Future<void> del(Map e) async {
    if (!await confirm(context, 'Delete this savings entry?')) return;
    if (!mounted) return;
    final ok = await runWithResult(
      context,
      action: () =>
          Api.req('DELETE', '/api/v1/savings/${e['id']}', key: newKey()),
      working: 'Deleting...',
      okTitle: 'Deleted',
      retryable: true,
    );
    if (ok && mounted) setState(() => v++);
  }

  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(title: const Text('Savings')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: add,
          icon: const Icon(Icons.add),
          label: const Text('Add')),
      body: Fut(
          key: ValueKey(v),
          cacheKey: 'savings:all',
          load: () => Api.req('GET', '/api/v1/savings'),
          build: (c, x, re) {
            final d = M(x);
            final es = L(d['entries']);
            return RefreshIndicator(
                onRefresh: re,
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                    children: [
                      Panel(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            const Text('Savings balance',
                                style: TextStyle(color: Colors.black54)),
                            Text(inr(d['balance']),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 28,
                                    color: teal)),
                            Text(
                                'Put in ${inr(d['deposits_total'])} \u2022 Taken out ${inr(d['withdrawals_total'])}',
                                style: const TextStyle(
                                    color: Colors.black54, fontSize: 12)),
                          ])),
                      if (es.isEmpty) const EmptyNote('Nothing saved yet.'),
                      for (final e in es)
                        Panel(
                            child: Row(children: [
                          CircleAvatar(
                              backgroundColor: tint(
                                  e['entry_type'] == 'withdrawal' ? coral : teal),
                              child: Icon(
                                  e['entry_type'] == 'withdrawal'
                                      ? Icons.north_east
                                      : Icons.south_west,
                                  color: e['entry_type'] == 'withdrawal'
                                      ? coral
                                      : teal)),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(
                                    e['entry_type'] == 'withdrawal'
                                        ? 'Taken out'
                                        : 'Put in',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800)),
                                Text(niceDate('${e['entry_date']}'),
                                    style: const TextStyle(
                                        color: Colors.black54, fontSize: 12)),
                                if ('${e['note'] ?? ''}'.isNotEmpty)
                                  Text('${e['note']}',
                                      style: const TextStyle(
                                          color: Colors.black54,
                                          fontSize: 12)),
                              ])),
                          Text(inr(e['amount']),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 16)),
                          PopupMenuButton<String>(
                              tooltip: 'More',
                              onSelected: (a) =>
                                  a == 'edit' ? edit(e as Map) : del(e as Map),
                              itemBuilder: (_) => const [
                                    PopupMenuItem(
                                        value: 'edit', child: Text('Update')),
                                    PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Delete')),
                                  ]),
                        ])),
                    ]));
          }));
}
