import 'dart:async';
import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project9grid_app/core/data/repo.dart';
import 'package:project9grid_app/mobile/vault.dart';
import 'package:project9grid_app/mobile/sync.dart';

import 'memory.dart';

void main() {
  test(
    'Large snapshot round trip in a worker preserves all 1,205 rows',
    () async {
      final codec = BoxCodec('a', await AesGcm.with256bits().newSecretKey());
      final rows = List<Json>.generate(
        1205,
        (i) => {'id': i, 'name': '測試項目$i', 'status': '經營中'},
      );
      final block = await codec.seal('cache:prospects', {
        'data': [rows],
      });
      expect(block.length, greaterThan(16384));
      final data = await codec.open('cache:prospects', block);
      expect(data['data'].first, rows);
    },
  );

  const note = {
    'content': '測試經營內容',
    'engaged_on': '2026-12-18',
    'engaged_at': '2026-12-18T00:00:00Z',
  };
  final cached = <Rows>[
    [
      {'id': 1},
    ],
  ];
  final latest = <Rows>[
    [
      {'id': 2},
    ],
  ];
  test(
    'Authenticated cache encryption rejects changed account, slot or bytes',
    () async {
      final key = await AesGcm.with256bits().newSecretKey();
      final box = BoxCodec('a', key);
      final raw = await box.seal('one', note);
      expect(utf8.decode(raw, allowMalformed: true), isNot(contains('測試經營內容')));
      expect(await box.open('one', raw), note);
      expect(await box.seal('one', note), isNot(equals(raw)));
      await expectLater(
        BoxCodec('b', key).open('one', raw),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
      await expectLater(
        box.open('two', raw),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
      raw[raw.length - 1] ^= 1;
      await expectLater(
        box.open('one', raw),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
    },
  );
  test('Delayed local data cannot overwrite the network reply', () async {
    final db = Memory()..wait = Completer<void>();
    final m = AccountMirror('a', Future.value(db), (_) async {}, () => true);
    await db.write('cache:list', {
      'time': DateTime.now().millisecondsSinceEpoch,
      'data': cached,
    });
    int previews = 0;
    expect(
      await m.read('list', 0, () async => latest, (r, d) => previews++),
      latest,
    );
    db.wait!.complete();
    await Future<void>.delayed(Duration.zero);
    expect(previews, 0);
    expect(db.data['cache:list']!['data'], latest);
    m.close();
  });
  test('Two subscribers share one read, newer revision wins on disk', () async {
    final db = Memory();
    final m = AccountMirror('a', Future.value(db), (_) async {}, () => true);
    final pending = Completer<Batch>();
    int calls = 0;
    Future<Batch> fetch() {
      calls++;
      return pending.future;
    }

    final a = m.read('list', 1, fetch, null);
    final b = m.read('list', 1, fetch, null);
    expect(calls, 1);
    expect(await m.read('list', 2, () async => latest, null), latest);
    pending.complete(cached);
    await Future.wait([a, b]);
    await Future<void>.delayed(Duration.zero);
    expect(db.data['cache:list']!['data'], latest);
    m.close();
  });
  test('Only recent previews are shown during network failure', () async {
    final db = Memory();
    final m = AccountMirror('a', Future.value(db), (_) async {}, () => true);
    for (final days in [0, 8, -1]) {
      await db.write('cache:list', {
        'time': DateTime.now()
            .subtract(Duration(days: days))
            .millisecondsSinceEpoch,
        'data': cached,
      });
      Batch? preview;
      await expectLater(
        m.read(
          'list',
          days,
          () async => throw StateError('offline'),
          (r, d) => preview = r,
        ),
        throwsStateError,
      );
      expect(preview, days == 0 ? cached : null);
    }
    m.close();
  });
  test(
    'Closing an account revokes in-flight results and removes snapshots',
    () async {
      final db = Memory();
      final m = AccountMirror('a', Future.value(db), (_) async {}, () => true);
      final response = Completer<Batch>();
      await db.write('cache:list', {'some': 'data'});
      final read = m.read('list', 1, () => response.future, null);
      m.close();
      response.complete(latest);
      await expectLater(read, throwsStateError);
      await Future<void>.delayed(Duration.zero);
      expect(db.data, isEmpty);
      await expectLater(m.addNote('p', note), throwsStateError);
    },
  );
  test(
    'An unacknowledged write survives sign-out and retries with the same UUID only for its owner',
    () async {
      final db = Memory();
      final attempts = <String>[];
      final a = AccountMirror('a', Future.value(db), (row) async {
        attempts.add(row['id']);
        throw TimeoutException('offline');
      }, () => true);
      final row = await a.addNote('p', {
        ...note,
        'user_id': 'other',
        'id': 'injected',
      });
      await idle(a);
      expect(row['user_id'], 'a');
      expect(row['id'], isNot('injected'));
      expect(a.sendFailed, isTrue);
      expect(a.pending.single, row);
      expect(mergeNotes([row], a.pending, 'p').single['_pending'], true);
      expect(mergeNotes([], a.pending, 'q'), isEmpty);
      a.close();
      final b = AccountMirror('b', Future.value(db), (r) async {
        attempts.add(r['id']);
      }, () => true);
      await b.start();
      expect(b.pending, isEmpty);
      expect(attempts.length, 1);
      b.close();
      final next = AccountMirror('a', Future.value(db), (r) async {
        attempts.add(r['id']);
      }, () => true);
      await next.start();
      expect(attempts, [row['id'], row['id']]);
      expect(next.sentRevision, 1);
      expect(next.pending, isEmpty);
      expect(await db.ids('out:'), isEmpty);
      next.close();
    },
  );
  test(
    'An addition during active upload is sent once, after its predecessor',
    () async {
      final db = Memory();
      final hold = Completer<void>(), started = Completer<void>();
      final attempts = <String>[];
      final m = AccountMirror('a', Future.value(db), (r) async {
        attempts.add(r['id']);
        if (!started.isCompleted) started.complete();
        await hold.future;
      }, () => true);
      final first = await m.addNote('p', note);
      await started.future;
      final second = await m.addNote('q', note);
      hold.complete();
      await idle(m);
      expect(attempts, [first['id'], second['id']]);
      expect(m.pending, isEmpty);
      expect(m.sentRevision, 2);
      m.close();
    },
  );
  test('A failed local write cannot appear as saved', () async {
    final db = Memory()..full = true;
    final m = AccountMirror('a', Future.value(db), (_) async {}, () => true);
    await expectLater(m.addNote('p', note), throwsStateError);
    expect(m.pending, isEmpty);
    expect(m.sentRevision, 0);
    m.close();
  });
  test(
    'Pagination and latest-contact projection keep people with no history',
    () async {
      final values = List<Json>.generate(
        1205,
        (i) => {
          'id': i,
          'follow_logs': i.isEven
              ? [
                  {'contacted_at': '2026-12-18'},
                ]
              : [],
        },
      );
      final rows = await Repo.pages(
        (a, b) async => values.skip(a).take(b - a + 1).toList(),
      );
      final parts = Repo.splitDates(rows, 'follow_logs', 'customer_id');
      expect(parts.first.length, 1205);
      expect(parts.first.first.containsKey('follow_logs'), isFalse);
      expect(parts.last.length, 603);
      expect(parts.last.last['customer_id'], 1204);
    },
  );
}
