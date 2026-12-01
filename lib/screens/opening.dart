import 'package:flutter/material.dart';
import '../core/api.dart';
import '../core/ids.dart';
import '../core/ui.dart';
import '../core/result.dart';

/// Morning stock. Yesterday's closing is only a hint. Owner types what is really there.
class OpeningScreen extends StatefulWidget {
  final Map j;
  const OpeningScreen({super.key, required this.j});
  @override
  State<OpeningScreen> createState() => _OS();
}

class _OS extends State<OpeningScreen> {
  List fish = [];
  final cs = <int, TextEditingController>{};
  final prev = <int, num>{};
  final sel = <int>[];
  final wasConfirmed = <int>{}; // fish whose opening is already saved on the server
  bool hasSuggestions = false;
  bool ok = false;
  String? err;

  @override
  void initState() {
    super.initState();
    init();
  }

  Future<void> init() async {
    try {
      fish = await fetch('/api/v1/fish');
      final rows = L(M(widget.j['stock'])['rows']);
      // Yesterday's closing comes as a separate list of suggestions (it is not stock).
      final sugs = L(M(widget.j['opening_suggestions'])['items']);
      hasSuggestions = M(widget.j['opening_suggestions'])['available'] == true &&
          sugs.isNotEmpty;
      for (final f in fish) {
        final id = f['id'] as int;
        final r = rows
            .cast<dynamic>()
            .firstWhere((x) => x['fish_id'] == id, orElse: () => null);
        final s = sugs
            .cast<dynamic>()
            .firstWhere((x) => x['fish_id'] == id, orElse: () => null);
        final conf = r != null && r['opening_confirmed'] == true;
        final q = conf ? nz(r['opening_quantity']) : (s == null ? 0 : nz(s['quantity']));
        cs[id] = TextEditingController(text: (q > 0 || conf) ? fmt(q) : '');
        prev[id] = s == null ? 0 : nz(s['quantity']);
        if (conf) wasConfirmed.add(id);
        if (q > 0 || conf) sel.add(id);
      }
    } on ApiException catch (e) {
      err = e.message;
    }
    if (mounted) setState(() => ok = true);
  }

  String nm(int id) => '${fish.firstWhere((f) => f['id'] == id)['name']}';

  Future<void> add() async {
    final id = await sheet<int>(
        context,
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Add fish',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final f in fish.where((f) => !sel.contains(f['id'])))
              ActionChip(
                  label: Text('${f['name']}'),
                  onPressed: () => Navigator.pop(context, f['id'] as int)),
            ActionChip(
                avatar: const Icon(Icons.add, size: 18),
                label: const Text('New fish'),
                onPressed: () => Navigator.pop(context, -1)),
          ]),
        ]));
    if (id == null || !mounted) return;
    if (id == -1) {
      final f = await newFishDialog(context);
      if (f == null || !mounted) return;
      final nid = f['id'] as int;
      fish.add(f);
      cs[nid] = TextEditingController();
      prev[nid] = 0;
      setState(() => sel.add(nid));
    } else {
      setState(() => sel.add(id));
    }
  }

  /// Morning stock is optional. Only the fish you list are put into today's stock.
  Future<void> save() async {
    for (final id in sel) {
      if (!isNum(cs[id]!.text)) {
        toast(context, 'Type kg for ${nm(id)}. Type 0 if none.');
        return;
      }
    }
    final removed = wasConfirmed.where((id) => !sel.contains(id)).toList();
    if (sel.isEmpty && removed.isEmpty) {
      Navigator.pop(context, true); // nothing to save: skipping is allowed
      return;
    }
    final key = newKey(); // same key on every retry of this save
    final jid = widget.j['id'];
    final saved = await runWithResult(
      context,
      action: () async {
        for (final id in removed) {
          await Api.req('DELETE', '/api/v1/journals/$jid/opening-stock/$id');
        }
        if (sel.isNotEmpty) {
          await Api.req(
            'PUT',
            '/api/v1/journals/$jid/opening-stock',
            key: key,
            body: {
              'items': [
                for (final id in sel)
                  {'fish_id': id, 'quantity': '${n(cs[id]!.text)}'}
              ],
            },
          );
        }
      },
      working: 'Saving morning stock...',
      okTitle: 'Morning stock saved',
      retryable: true,
    );

    if (saved && mounted) Navigator.pop(context, true);
  }

  /// One tap: yesterday's closing becomes today's morning stock for every fish.
  Future<void> useYesterday() async {
    if (!await confirm(context,
        "Use yesterday's closing as today's morning stock for all fish?")) {
      return;
    }
    if (!mounted) return;
    final key = newKey();
    final saved = await runWithResult(
      context,
      action: () => Api.req(
        'PUT',
        '/api/v1/journals/${widget.j['id']}/opening-stock',
        key: key,
        body: {'accept_all_suggestions': true},
      ),
      working: 'Saving morning stock...',
      okTitle: 'Morning stock saved',
      retryable: true,
    );
    if (saved && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(title: const Text('Morning stock')),
      bottomNavigationBar: !ok || fish.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (hasSuggestions)
                      OutlinedButton(
                          onPressed: useYesterday,
                          child: const Text("Use yesterday's closing for all")),
                    if (hasSuggestions) const SizedBox(height: 8),
                    FilledButton(
                        onPressed: save,
                        child: Text(sel.isEmpty
                            ? (wasConfirmed.isEmpty
                                ? 'Skip morning stock'
                                : 'Remove morning stock')
                            : 'Confirm morning stock')),
                  ]))),
      body: !ok
          ? const Center(child: CircularProgressIndicator())
          : err != null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24), child: Text(err!)))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  const Text(
                      "Optional. Add only the fish you have in hand now. Yesterday's number is only a hint.",
                      style: TextStyle(color: Colors.black54)),
                  const SizedBox(height: 12),
                  if (fish.isEmpty)
                    const Panel(
                        child: Text('No fish added yet. Tap Add fish.')),
                  for (final id in sel)
                    Panel(
                        child: Column(children: [
                      Row(children: [
                        const Icon(Icons.set_meal, color: teal),
                        const SizedBox(width: 10),
                        Expanded(
                            child: Text(nm(id),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 17))),
                        IconButton(
                            tooltip: 'Remove',
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() => sel.remove(id))),
                      ]),
                      const SizedBox(height: 4),
                      Row(children: [
                        Expanded(
                            child: Tile('Yesterday closing', kg(prev[id]),
                                col: Colors.black54)),
                        SizedBox(
                            width: 130,
                            child: numField(cs[id]!, 'Today kg',
                                onChanged: (_) => setState(() {}))),
                      ]),
                    ])),
                  OutlinedButton.icon(
                      onPressed: add,
                      icon: const Icon(Icons.add),
                      label: const Text('Add fish')),
                  const SizedBox(height: 12),
                ]));
}
