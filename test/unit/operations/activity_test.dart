import 'package:flutter_test/flutter_test.dart';
import 'package:server_box/core/operations/activity.dart';

void main() {
  final e = OpsEvent(
    DateTime.utc(2026, 12, 5),
    's',
    OpsKind.backup,
    OpsOutcome.requested,
    'start',
  );
  test(
    'round trip preserves requested not success',
    () => expect(OpsEvent.decode(e.encode())?.outcome, OpsOutcome.requested),
  );
  test(
    'bounded history',
    () => expect(OpsEvent.append(List.filled(600, e.encode()), e).length, 500),
  );
  test(
    'invalid payload ignored',
    () => expect(OpsEvent.decode('{"action":"token=abc"}'), isNull),
  );
}
