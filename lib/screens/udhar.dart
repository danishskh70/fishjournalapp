import 'package:flutter/material.dart';
import '../core/api.dart';
import '../core/ids.dart';
import '../core/result.dart';
import '../core/ui.dart';

/// Give udhar (credit) to a person. Returns true when saved.
Future<bool> showUdharSheet(BuildContext c, {Map? existing, String? name}) async =>
    (await sheet<bool>(c, UdharForm(existing: existing, name: name))) == true;

Future<DateTime?> _pickDate(BuildContext c, DateTime? current) {
  final now = DateTime.now();
  return showDatePicker(
      context: c,
      initialDate: current ?? now,
      firstDate: DateTime(now.year - 3),
      lastDate: now.add(const Duration(days: 1)));
}

Widget _modeSeg(String mode, void Function(String) on) =>
    SegmentedButton<String>(segments: const [
      ButtonSegment(
          value: 'cash', label: Text('Cash'), icon: Icon(Icons.payments)),
      ButtonSegment(value: 'upi', label: Text('UPI'), icon: Icon(Icons.qr_code))
    ], selected: {
      mode
    }, onSelectionChanged: (s) => on(s.first));

// ====================================================================== give udhar
class UdharForm extends StatefulWidget {
  final Map? existing;
  final String? name;
  const UdharForm({super.key, this.existing, this.name});
  @override
  State<UdharForm> createState() => _UF();
}

class _UF extends State<UdharForm> {
  final person = TextEditingController();
  final phone = TextEditingController();
  final amount = TextEditingController();
  final note = TextEditingController();
  final String key = newKey();
  DateTime date = DateTime.now();
  List names = [];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      person.text = '${e['person_name']}';
      phone.text = '${e['phone'] ?? ''}';
      amount.text = fmt(nz(e['amount']));
      note.text = '${e['note'] ?? ''}';
      date = DateTime.tryParse('${e['entry_date']}') ?? DateTime.now();
    } else if (widget.name != null) {
      person.text = widget.name!;
    }
    // known names, so the owner taps instead of typing (no duplicate spellings)
    fetch('/api/v1/udhar/people', q: {'only_open': 'false'}).then((l) {
      if (mounted) setState(() => names = l);
    }).catchError((_) {});
  }

  Future<void> save() async {
    if (person.text.trim().isEmpty) {
      toast(context, 'Type the name');
      return;
    }
    if (n(amount.text) <= 0) {
      toast(context, 'Type the amount');
      return;
    }
    final body = <String, dynamic>{
      'person_name': person.text.trim(),
      'amount': fmt(n(amount.text)),
      'entry_date': isoDate(date),
      'phone': phone.text.trim(),
      'note': note.text.trim(),
    };
    final ex = widget.existing;
    final saved = await runWithResult(
      context,
      action: () => ex == null
          ? Api.req('POST', '/api/v1/udhar', body: body, key: key)
          : Api.req('PUT', '/api/v1/udhar/${ex['id']}', body: body),
      working: 'Saving udhar...',
      okTitle: ex == null ? 'Udhar saved' : 'Udhar updated',
      okLines: (_) => [person.text.trim(), inr(n(amount.text))],
      retryable: true,
    );
    if (saved && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext c) {
    final typed = person.text.trim().toLowerCase();
    final sug = names
        .where((x) {
          final nm = '${x['person_name']}'.toLowerCase();
          return typed.isEmpty ? true : (nm.contains(typed) && nm != typed);
        })
        .take(6)
        .toList();
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text(widget.existing == null ? 'Give udhar' : 'Edit udhar',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 14),
      TextField(
          controller: person,
          textCapitalization: TextCapitalization.words,
          maxLength: 150,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
              labelText: 'Name of person', counterText: '')),
      if (sug.isNotEmpty && widget.existing == null)
        Align(
            alignment: Alignment.centerLeft,
            child: Wrap(spacing: 8, runSpacing: 4, children: [
              for (final x in sug)
                ActionChip(
                    label: Text('${x['person_name']}'),
                    onPressed: () => setState(() {
                          person.text = '${x['person_name']}';
                          if (phone.text.trim().isEmpty && x['phone'] != null) {
                            phone.text = '${x['phone']}';
                          }
                        })),
            ])),
      const SizedBox(height: 10),
      numField(amount, 'Amount (₹)'),
      const SizedBox(height: 12),
      TextField(
          controller: phone,
          keyboardType: TextInputType.phone,
          maxLength: 30,
          decoration: const InputDecoration(
              labelText: 'Phone (optional)', counterText: '')),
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
      FilledButton(onPressed: save, child: const Text('Save udhar')),
    ]);
  }
}

// ====================================================================== people list
class UdharPage extends StatefulWidget {
  const UdharPage({super.key});
  @override
  State<UdharPage> createState() => _UP();
}

class _UP extends State<UdharPage> {
  int v = 0;
  bool showCleared = false;

  Future<void> give() async {
    if (await showUdharSheet(context) && mounted) setState(() => v++);
  }

  Future<void> openPerson(String name) async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => UdharPersonPage(name: name)));
    if (mounted) setState(() => v++);
  }

  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(title: const Text('Udhar')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: give,
          icon: const Icon(Icons.person_add),
          label: const Text('Give udhar')),
      body: Fut(
          key: ValueKey('$v$showCleared'),
          cacheKey: 'udhar:people:$showCleared',
          load: () => fetch('/api/v1/udhar/people',
              q: {'only_open': showCleared ? 'false' : 'true'}),
          build: (c, x, re) {
            final ps = L(x);
            final total = sum(ps, 'outstanding');
            return RefreshIndicator(
                onRefresh: re,
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                    children: [
                      Panel(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            const Text('Total to get back',
                                style: TextStyle(color: Colors.black54)),
                            Text(inr(total),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 28,
                                    color: ocean)),
                          ])),
                      SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Show people who paid everything'),
                          value: showCleared,
                          onChanged: (b) => setState(() => showCleared = b)),
                      if (ps.isEmpty)
                        const EmptyNote('Nobody owes you udhar. Tap Give udhar.'),
                      for (final p in ps)
                        Panel(
                            onTap: () => openPerson('${p['person_name']}'),
                            child: Row(children: [
                              CircleAvatar(
                                  backgroundColor: tint(ocean),
                                  child: const Icon(Icons.person, color: ocean)),
                              const SizedBox(width: 12),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text('${p['person_name']}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 16)),
                                    Text(
                                        nz(p['outstanding']) > 0
                                            ? '${p['open_count']} open \u2022 last ${niceDate('${p['last_entry_date']}')}'
                                            : 'All paid',
                                        style: const TextStyle(
                                            color: Colors.black54,
                                            fontSize: 12)),
                                  ])),
                              Text(
                                  nz(p['outstanding']) > 0
                                      ? inr(p['outstanding'])
                                      : 'Clear',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 18,
                                      color: nz(p['outstanding']) > 0
                                          ? coral
                                          : teal)),
                              const Icon(Icons.chevron_right),
                            ])),
                    ]));
          }));
}

// ====================================================================== one person
class UdharPersonPage extends StatefulWidget {
  final String name;
  const UdharPersonPage({super.key, required this.name});
  @override
  State<UdharPersonPage> createState() => _UPP();
}

class _UPP extends State<UdharPersonPage> {
  int v = 0;

  Future<void> giveMore() async {
    if (await showUdharSheet(context, name: widget.name) && mounted) {
      setState(() => v++);
    }
  }

  Future<void> openOne(int id) async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => UdharDetailPage(id: id)));
    if (mounted) setState(() => v++);
  }

  /// The person paid everything: clear every open udhar of this person.
  Future<void> clearAll(List open) async {
    final res = await sheet<Map>(context, _ClearSheet(total: sum(open, 'outstanding')));
    if (res == null || !mounted) return;
    // one key per udhar, made now, so a retry cannot pay twice
    final keys = <int, String>{for (final u in open) u['id'] as int: newKey()};
    final ok = await runWithResult(
      context,
      action: () async {
        for (final u in open) {
          await Api.req('POST', '/api/v1/udhar/${u['id']}/settle',
              key: keys[u['id'] as int],
              body: {
                'payment_mode': res['mode'],
                'payment_date': res['date'],
              });
        }
      },
      working: 'Clearing udhar...',
      okTitle: 'Udhar cleared',
      okLines: (_) => [widget.name, inr(sum(open, 'outstanding'))],
      retryable: true,
    );
    if (ok && mounted) setState(() => v++);
  }

  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(title: Text(widget.name)),
      body: Fut(
          key: ValueKey(v),
          cacheKey: 'udhar:person:${widget.name}',
          load: () => Api.req('GET', '/api/v1/udhar',
              q: {'person': widget.name, 'status': 'all'}),
          build: (c, x, re) {
            final d = M(x);
            final es = L(d['entries']);
            final open = es.where((e) => e['status'] == 'open').toList();
            return RefreshIndicator(
                onRefresh: re,
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  Panel(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        const Text('Still to get',
                            style: TextStyle(color: Colors.black54)),
                        Text(inr(d['total_outstanding']),
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 28,
                                color: nz(d['total_outstanding']) > 0
                                    ? coral
                                    : teal)),
                        Text(
                            'Given ${inr(d['total_given'])} \u2022 Paid back ${inr(d['total_paid'])}',
                            style: const TextStyle(
                                color: Colors.black54, fontSize: 12)),
                      ])),
                  Row(children: [
                    if (open.isNotEmpty)
                      Expanded(
                          child: Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: FilledButton(
                                  onPressed: () => clearAll(open),
                                  child: const Text('Paid everything')))),
                    Expanded(
                        child: Padding(
                            padding: EdgeInsets.only(left: open.isNotEmpty ? 6.0 : 0.0),
                            child: OutlinedButton(
                                onPressed: giveMore,
                                child: const Text('Give more udhar')))),
                  ]),
                  const SizedBox(height: 12),
                  for (final e in es)
                    Panel(
                        onTap: () => openOne(e['id'] as int),
                        child: Row(children: [
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(niceDate('${e['entry_date']}'),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800)),
                                Text(
                                    'Given ${inr(e['amount'])} \u2022 Paid ${inr(e['paid'])}',
                                    style: const TextStyle(
                                        color: Colors.black54, fontSize: 12)),
                                if ('${e['note'] ?? ''}'.isNotEmpty)
                                  Text('${e['note']}',
                                      style: const TextStyle(
                                          color: Colors.black54,
                                          fontSize: 12)),
                              ])),
                          Text(
                              e['status'] == 'cleared'
                                  ? 'Cleared'
                                  : inr(e['outstanding']),
                              style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                  color: e['status'] == 'cleared'
                                      ? teal
                                      : coral)),
                          const Icon(Icons.chevron_right),
                        ])),
                ]));
          }));
}

/// Ask how the person paid (cash/UPI) and on which date.
class _ClearSheet extends StatefulWidget {
  final num total;
  const _ClearSheet({required this.total});
  @override
  State<_ClearSheet> createState() => _CS();
}

class _CS extends State<_ClearSheet> {
  String mode = 'cash';
  DateTime date = DateTime.now();
  @override
  Widget build(BuildContext c) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Paid ${inr(widget.total)}',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        _modeSeg(mode, (m) => setState(() => mode = m)),
        const SizedBox(height: 10),
        OutlinedButton.icon(
            onPressed: () async {
              final d = await _pickDate(context, date);
              if (d != null) setState(() => date = d);
            },
            icon: const Icon(Icons.calendar_today),
            label: Text('Date: ${niceDate(isoDate(date))}')),
        const SizedBox(height: 14),
        FilledButton(
            onPressed: () =>
                Navigator.pop(c, {'mode': mode, 'date': isoDate(date)}),
            child: const Text('Clear it')),
      ]);
}

// ====================================================================== one udhar
class UdharDetailPage extends StatefulWidget {
  final int id;
  const UdharDetailPage({super.key, required this.id});
  @override
  State<UdharDetailPage> createState() => _UD();
}

class _UD extends State<UdharDetailPage> {
  int v = 0;
  Map? last;

  Future<void> pay(Map u) async {
    final ok = await sheet<bool>(context, _PaySheet(u: u));
    if (ok == true && mounted) setState(() => v++);
  }

  Future<void> clear(Map u) async {
    final res = await sheet<Map>(context, _ClearSheet(total: nz(u['outstanding'])));
    if (res == null || !mounted) return;
    final key = newKey();
    final ok = await runWithResult(
      context,
      action: () => Api.req('POST', '/api/v1/udhar/${u['id']}/settle',
          key: key,
          body: {'payment_mode': res['mode'], 'payment_date': res['date']}),
      working: 'Clearing udhar...',
      okTitle: 'Udhar cleared',
      okLines: (_) => ['${u['person_name']}', inr(u['outstanding'])],
      retryable: true,
    );
    if (ok && mounted) setState(() => v++);
  }

  Future<void> edit(Map u) async {
    if (await showUdharSheet(context, existing: u) && mounted) {
      setState(() => v++);
    }
  }

  Future<void> delUdhar(Map u) async {
    if (!await confirm(context, 'Delete this udhar and its payments?')) return;
    if (!mounted) return;
    final ok = await runWithResult(
      context,
      action: () =>
          Api.req('DELETE', '/api/v1/udhar/${u['id']}', key: newKey()),
      working: 'Deleting...',
      okTitle: 'Udhar deleted',
      retryable: true,
    );
    if (ok && mounted) Navigator.pop(context);
  }

  Future<void> undoPay(Map p) async {
    if (!await confirm(context, 'Undo this payment? The udhar becomes open again.')) {
      return;
    }
    if (!mounted) return;
    final ok = await runWithResult(
      context,
      action: () =>
          Api.req('DELETE', '/api/v1/udhar-payments/${p['id']}', key: newKey()),
      working: 'Undoing payment...',
      okTitle: 'Payment removed',
      retryable: true,
    );
    if (ok && mounted) setState(() => v++);
  }

  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(title: const Text('Udhar'), actions: [
        PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (a) {
              final u = last;
              if (u == null) return;
              if (a == 'edit') edit(u);
              if (a == 'delete') delUdhar(u);
            },
            itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Update')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ]),
      ]),
      body: Fut(
          key: ValueKey(v),
          cacheKey: 'udhar:${widget.id}',
          load: () => Api.req('GET', '/api/v1/udhar/${widget.id}'),
          build: (c, x, re) {
            final u = M(x);
            last = u;
            final open = u['status'] == 'open';
            final ps = L(u['payments']);
            return RefreshIndicator(
                onRefresh: re,
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  Panel(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text('${u['person_name']}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 20)),
                        if ('${u['phone'] ?? ''}'.isNotEmpty)
                          Text('${u['phone']}',
                              style: const TextStyle(color: Colors.black54)),
                        const SizedBox(height: 8),
                        Row(children: [
                          Mini('Given', inr(u['amount'])),
                          Mini('Paid', inr(u['paid']), col: teal),
                          Mini(open ? 'Still to get' : 'Cleared',
                              open ? inr(u['outstanding']) : '\u2713',
                              col: open ? coral : teal),
                        ]),
                        const SizedBox(height: 6),
                        Text(
                            'Given on ${niceDate('${u['entry_date']}')}${u['cleared_on'] == null ? '' : ' \u2022 Cleared on ${niceDate('${u['cleared_on']}')}'}',
                            style: const TextStyle(
                                color: Colors.black54, fontSize: 12)),
                        if ('${u['note'] ?? ''}'.isNotEmpty)
                          Text('${u['note']}',
                              style: const TextStyle(
                                  color: Colors.black54, fontSize: 12)),
                      ])),
                  if (open)
                    Row(children: [
                      Expanded(
                          child: Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: FilledButton(
                                  onPressed: () => clear(u),
                                  child: const Text('Paid everything')))),
                      Expanded(
                          child: Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: OutlinedButton(
                                  onPressed: () => pay(u),
                                  child: const Text('Part payment')))),
                    ]),
                  const SizedBox(height: 12),
                  const Sect('Payments received', Icons.south_west, teal),
                  if (ps.isEmpty) const EmptyNote('No payment yet.'),
                  for (final p in ps)
                    Panel(
                        child: Row(children: [
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(inr(p['amount']),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 16)),
                            Text(
                                '${'${p['payment_mode']}'.toUpperCase()} \u2022 ${niceDate('${p['payment_date']}')}',
                                style: const TextStyle(
                                    color: Colors.black54, fontSize: 12)),
                            if ('${p['note'] ?? ''}'.isNotEmpty)
                              Text('${p['note']}',
                                  style: const TextStyle(
                                      color: Colors.black54, fontSize: 12)),
                          ])),
                      IconButton(
                          tooltip: 'Undo this payment',
                          icon: const Icon(Icons.undo),
                          onPressed: () => undoPay(p as Map)),
                    ])),
                ]));
          }));
}

/// Part payment: amount, cash/UPI, date, note.
class _PaySheet extends StatefulWidget {
  final Map u;
  const _PaySheet({required this.u});
  @override
  State<_PaySheet> createState() => _PSH();
}

class _PSH extends State<_PaySheet> {
  final amount = TextEditingController();
  final note = TextEditingController();
  final String key = newKey();
  String mode = 'cash';
  DateTime date = DateTime.now();

  Future<void> save() async {
    final left = nz(widget.u['outstanding']);
    final a = n(amount.text);
    if (a <= 0) {
      toast(context, 'Type the amount');
      return;
    }
    if (a > left + 0.001) {
      toast(context, 'More than the ${inr(left)} that is left');
      return;
    }
    final ok = await runWithResult(
      context,
      action: () => Api.req('POST', '/api/v1/udhar/${widget.u['id']}/payments',
          key: key,
          body: {
            'amount': fmt(a),
            'payment_mode': mode,
            'payment_date': isoDate(date),
            if (note.text.trim().isNotEmpty) 'note': note.text.trim(),
          }),
      working: 'Saving payment...',
      okTitle: 'Payment saved',
      okLines: (_) => ['${widget.u['person_name']}', inr(a)],
      retryable: true,
    );
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext c) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Part payment from ${widget.u['person_name']}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('Still to get ${inr(widget.u['outstanding'])}',
            style: const TextStyle(color: Colors.black54)),
        const SizedBox(height: 14),
        numField(amount, 'Amount (₹)', autofocus: true),
        const SizedBox(height: 10),
        _modeSeg(mode, (m) => setState(() => mode = m)),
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
        FilledButton(onPressed: save, child: const Text('Save payment')),
      ]);
}
