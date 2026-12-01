import 'package:flutter/material.dart';
import '../core/api.dart';
import '../core/cache.dart';
import '../core/ids.dart';
import '../core/result.dart';
import '../core/store.dart';
import '../core/ui.dart';

/// Rate per kg for normal (walk-in) customers. Set it once a day; it is used to show the
/// value of walk-in sales when you end the day. Old days never change when you change a rate.
class NormalRatesPage extends StatefulWidget {
  const NormalRatesPage({super.key});
  @override
  State<NormalRatesPage> createState() => _NR();
}

class _NR extends State<NormalRatesPage> {
  List rates = [];
  bool ready = false, keep = false;
  String? err;
  final cs = <int, TextEditingController>{};

  String get ds => isoDate(DateTime.now());

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final d = await Api.req('GET', '/api/v1/normal-rates',
          q: {'business_date': ds});
      rates = L(M(d)['rates']);
      for (final r in rates) {
        final id = r['fish_id'] as int;
        final c = cs.putIfAbsent(id, () => TextEditingController());
        c.text = r['rate'] == null ? '' : fmt(nz(r['rate']));
      }
      err = null;
    } on ApiException catch (e) {
      err = e.message;
    }
    if (mounted) setState(() => ready = true);
  }

  String sourceText(Map r) {
    final s = '${r['source']}';
    if (s == 'day_override') return 'Set for today';
    if (s == 'default') {
      return r['is_carried_over'] == true
          ? 'Usual rate from ${niceDate('${r['effective_from']}')}. Confirm for today.'
          : 'Usual rate (set today)';
    }
    return 'No rate yet';
  }

  Future<void> save() async {
    final items = <Map<String, dynamic>>[];
    for (final r in rates) {
      final id = r['fish_id'] as int;
      final v = n(cs[id]!.text);
      if (cs[id]!.text.trim().isNotEmpty && v <= 0) {
        toast(context, 'Rate for ${r['fish_name']} must be more than 0');
        return;
      }
      if (v > 0) items.add({'fish_id': id, 'rate': fmt(v)});
    }
    if (items.isEmpty) {
      toast(context, 'Type at least one rate');
      return;
    }
    final dayKey = newKey();
    final keys = <int, String>{for (final i in items) i['fish_id'] as int: newKey()};
    final saved = await runWithResult(
      context,
      action: () async {
        await Api.req('PUT', '/api/v1/normal-rates/day/$ds',
            body: {'rates': items}, key: dayKey);
        if (keep) {
          for (final i in items) {
            await Api.req('PUT', '/api/v1/normal-rates/${i['fish_id']}',
                body: {'rate': i['rate'], 'effective_from': ds},
                key: keys[i['fish_id'] as int]);
          }
        }
      },
      working: 'Saving rates...',
      okTitle: 'Rates saved',
      okLines: (_) => [
        '${items.length} fish',
        keep ? 'Also kept as the usual rate' : 'For today'
      ],
      retryable: true,
    );
    if (saved && mounted) {
      setState(() => ready = false);
      load();
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(title: const Text('Walk-in rates')),
      bottomNavigationBar: ready && err == null && rates.isNotEmpty
          ? SafeArea(
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton(
                      onPressed: save, child: const Text("Save today's rates"))))
          : null,
      body: !ready
          ? const Center(child: CircularProgressIndicator())
          : err != null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(err!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                            onPressed: () {
                              setState(() => ready = false);
                              load();
                            },
                            child: const Text('Retry'))
                      ])))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  const Text(
                      'Rate per kg for normal customers. At End of Day the app uses it to show the value of walk-in sales.',
                      style: TextStyle(color: Colors.black54)),
                  const SizedBox(height: 12),
                  if (rates.isEmpty) const EmptyNote('No fish yet.'),
                  for (final r in rates)
                    Panel(
                        child: Row(children: [
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text('${r['fish_name']}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 16)),
                            Text(sourceText(r as Map),
                                style: TextStyle(
                                    color: r['source'] == 'none' ||
                                            r['is_carried_over'] == true
                                        ? coral
                                        : Colors.black54,
                                    fontSize: 12)),
                          ])),
                      SizedBox(
                          width: 120,
                          child: numField(cs[r['fish_id'] as int]!, 'Rate ₹/kg')),
                    ])),
                  CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text('Keep these as the usual rate from now on'),
                      value: keep,
                      onChanged: (b) => setState(() => keep = b == true)),
                  const SizedBox(height: 60),
                ]));
}

/// Small reminder on Home while the day is open: some walk-in rates are missing or old.
class RatesBanner extends StatefulWidget {
  const RatesBanner({super.key});
  @override
  State<RatesBanner> createState() => _RB();
}

class _RB extends State<RatesBanner> {
  Map? data;
  bool hidden = false;

  String get ds => isoDate(DateTime.now());
  String get key => 'normal-rates:$ds';

  @override
  void initState() {
    super.initState();
    DataCache.i.addListener(_changed);
    final c0 = DataCache.i.peek(key);
    if (c0 is Map) data = c0;
    Store.get('ratebanner_$ds').then((s) {
      if (mounted && s == '1') setState(() => hidden = true);
    });
    _load();
  }

  @override
  void dispose() {
    DataCache.i.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final c = DataCache.i.peek(key);
    if (c is Map) data = c;
    if (!mounted) return;
    setState(() {});
    if (DataCache.i.has(key) && DataCache.i.isStale(key)) _load();
  }

  Future<void> _load() async {
    try {
      final d = await DataCache.i.cached(
          key,
          () => Api.req('GET', '/api/v1/normal-rates',
              q: {'business_date': ds}));
      if (d is Map) data = d;
      if (mounted) setState(() {});
    } catch (_) {
      // a reminder only: stay silent when offline
    }
  }

  @override
  Widget build(BuildContext c) {
    final need = L(M(data)['needs_confirmation']);
    if (hidden || need.isEmpty) return const SizedBox.shrink();
    return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Panel(
            onTap: () async {
              await Navigator.push(c,
                  MaterialPageRoute(builder: (_) => const NormalRatesPage()));
              if (mounted) _load();
            },
            child: Row(children: [
              const Icon(Icons.sell, color: ocean),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    const Text("Set today's walk-in rates",
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    Text('${need.length} fish need a rate for today.',
                        style: const TextStyle(
                            color: Colors.black54, fontSize: 12)),
                  ])),
              TextButton(
                  onPressed: () async {
                    await Store.set('ratebanner_$ds', '1');
                    if (mounted) setState(() => hidden = true);
                  },
                  child: const Text('Later')),
            ])));
  }
}
