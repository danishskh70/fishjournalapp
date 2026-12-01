import 'dart:math';

final _rnd = Random.secure();

/// Random key for the server's Idempotency-Key header (32 hex characters).
/// Make ONE key per user action and reuse it when the same action is retried.
String newKey() {
  final b = StringBuffer();
  for (var i = 0; i < 16; i++) {
    b.write(_rnd.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return b.toString();
}
