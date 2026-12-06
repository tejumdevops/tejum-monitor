import 'package:flutter_test/flutter_test.dart';
import 'package:server_box/core/backup/policy.dart';

void main() {
  final p = BackupPolicy(
    id: 'web',
    sourceId: 'a',
    destinationId: 'b',
    paths: ['/srv/web'],
    hourUtc: 2,
    daily: true,
  );
  test(
    'round trip',
    () => expect(BackupPolicy.decode(p.encode()).manifest, p.manifest),
  );
  test('unsafe paths rejected', () {
    for (final x in [
      '/',
      '/proc/x',
      '/srv/../etc',
      '/srv/a;id',
      '/srv//a',
      '/tmp/x',
    ]) {
      expect(BackupPolicy.validPath(x), isFalse);
    }
  });
  test('fixed commands only', () {
    expect(p.command('start'), 'tejum-backup start web');
    expect(() => p.command('start;id'), throwsFormatException);
  });
  test('exact server policy required', () {
    expect(
      p.matchesProvisioned(
        '{"id":"web","destination_id":"b","paths":["/srv/web"],"hour_utc":2,"daily":true}',
      ),
      isTrue,
    );
    expect(
      p.matchesProvisioned(
        '{"id":"web","destination_id":"wrong","paths":["/srv/web"],"hour_utc":2,"daily":true}',
      ),
      isFalse,
    );
    expect(p.matchesProvisioned('bad json'), isFalse);
  });
  test('restore requires exact full snapshot ID', () {
    final snapshot = List.filled(64, 'a').join();
    expect(p.restoreCommand(snapshot), 'tejum-backup restore web $snapshot');
    expect(() => p.restoreCommand('latest'), throwsFormatException);
    expect(() => p.restoreCommand('a;id'), throwsFormatException);
  });
  test('inventory ignores arbitrary text', () {
    expect(
      BackupInventory.parse('restic=yes\nsecret=password\ndocker=no').tools,
      {'restic': true, 'docker': false},
    );
  });
}
