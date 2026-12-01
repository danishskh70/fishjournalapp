import 'package:flutter_test/flutter_test.dart';
import 'package:fish_journal/core/ids.dart';

void main() {
  test('newKey makes 32 hex characters and never repeats', () {
    final seen = <String>{};
    for (var i = 0; i < 200; i++) {
      final k = newKey();
      expect(k.length, 32);
      expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(k), isTrue);
      expect(seen.add(k), isTrue);
    }
  });
}
