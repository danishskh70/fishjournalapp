import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/api.dart';
import '../core/ui.dart';

/// What was changed or deleted, with the old values and the reason (read only).
class ActivityPage extends StatelessWidget {
  const ActivityPage({super.key});

  static const _names = {
    'purchase': 'Purchase',
    'purchase_bill': 'Purchase bill',
    'hotel_sale': 'Hotel sale',
    'hotel_payment': 'Hotel payment',
    'supplier_payment': 'Supplier payment',
    'expense': 'Expense',
    'savings': 'Savings',
    'udhar': 'Udhar',
    'udhar_payment': 'Udhar payment',
    'journal': 'Business day',
    'normal_day_rate': "Today's walk-in rate",
    'hotel_opening_balance': 'Hotel opening balance',
    'supplier_opening_balance': 'Supplier opening balance',
  };

  static String _what(Map a) {
    final act = '${a['action']}';
    final ent = _names['${a['entity']}'] ?? '${a['entity']}';
    if (act == 'delete') return '$ent deleted';
    if (act == 'reopen') return 'Day opened again';
    if (act == 'update') return '$ent changed';
    return '$ent $act';
  }

  static String _detail(dynamic b) {
    if (b is! Map) return '';
    final parts = <String>[];
    for (final k in const [
      'fish_name',
      'supplier_name',
      'hotel_name',
      'person_name',
      'category',
      'description'
    ]) {
      if (b[k] != null && '${b[k]}'.isNotEmpty) {
        parts.add('${b[k]}');
        break;
      }
    }
    if (b['quantity'] != null) parts.add('${qty(b['quantity'])} kg');
    if (b['amount'] != null) parts.add(inr(b['amount']));
    if (b['rate'] != null && b['amount'] == null) parts.add(inr(b['rate']));
    return parts.join(' \u2022 ');
  }

  static String _when(dynamic s) {
    final d = DateTime.tryParse('$s')?.toLocal();
    return d == null ? '' : DateFormat('d MMM, h:mm a').format(d);
  }

  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(title: const Text('Activity log')),
      body: Fut(
          cacheKey: 'audit-log:100',
          load: () => fetch('/api/v1/audit-log', q: {'limit': '100'}),
          build: (c, x, re) {
            final es = L(x);
            return RefreshIndicator(
                onRefresh: re,
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  const Text(
                      'Every change and delete is kept here with the old values.',
                      style: TextStyle(color: Colors.black54)),
                  const SizedBox(height: 10),
                  if (es.isEmpty) const EmptyNote('Nothing changed yet.'),
                  for (final a in es)
                    Panel(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Row(children: [
                            Expanded(
                                child: Text(_what(a as Map),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800))),
                            Text(_when(a['created_at']),
                                style: const TextStyle(
                                    color: Colors.black54, fontSize: 12)),
                          ]),
                          if (_detail(a['before']).isNotEmpty)
                            Text('Before: ${_detail(a['before'])}',
                                style: const TextStyle(fontSize: 13)),
                          if (a['action'] == 'update' &&
                              _detail(a['after']).isNotEmpty)
                            Text('After: ${_detail(a['after'])}',
                                style: const TextStyle(fontSize: 13)),
                          if ('${a['reason'] ?? ''}'.isNotEmpty)
                            Text('Reason: ${a['reason']}',
                                style: const TextStyle(
                                    color: Colors.black54, fontSize: 12.5)),
                        ])),
                ]));
          }));
}
