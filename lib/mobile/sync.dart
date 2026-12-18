import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'vault.dart';

typedef Rows = List<Json>;
typedef Batch = List<Rows>;
typedef Upload = Future<void> Function(Json record);

Rows mergeNotes(Rows cloud, Rows pending, String prospect) {
  final local = {
    for (final row in pending)
      if (row['prospect_id'] == prospect) row['id']: {...row, '_pending': true},
  };
  return [
    ...local.values,
    ...cloud.where((row) => !local.containsKey(row['id'])),
  ];
}

class AccountMirror extends ChangeNotifier {
  AccountMirror(this.uid, this.store, this.upload, this.isCurrent);
  final String uid;
  final Future<Documents> store;
  final Upload upload;
  final bool Function() isCurrent;
  final _inFlight = <String, Future<Batch>>{};
  final _generations = <String, int>{};
  Future<void>? _flush;
  Future<void> _writing = Future.value();
  int _epoch = 0;
  bool available = true, _closed = false;
  bool get active => !_closed && isCurrent();
  bool get sending => _flush != null;
  Rows pending = [];
  int sentRevision = 0;
  Json? lastSent;
  bool sendFailed = false;

  void signal() {
    if (active) notifyListeners();
  }

  Future<void> start() async {
    try {
      await refreshPending();
      if (active && pending.isNotEmpty) await flush();
    } catch (_) {
      available = false;
      signal();
    }
  }

  Future<void> clearCache() async {
    _epoch++;
    await _writing;
    await (await store).purgeSnapshots();
  }

  void close() {
    _closed = true;
    pending = [];
    lastSent = null;
    _inFlight.clear();
    unawaited(clearCache().catchError((Object _) {}));
  }

  Future<void> _save(
    String key,
    Batch values,
    int epoch,
    int generation,
  ) async {
    final db = await store;
    if (!active || epoch != _epoch || generation != _generations[key]) return;
    await db.write('cache:$key', {
      'time': DateTime.now().millisecondsSinceEpoch,
      'data': values,
    });
  }

  /// Start network and disk reads concurrently. A delayed local read must
  /// never replace a fresh reply, even if requests complete out of order.
  Future<Batch> read(
    String key,
    int revision,
    Future<Batch> Function() fetch,
    void Function(Batch rows, DateTime date)? showCached,
  ) async {
    if (!active) throw StateError('登入已變更');
    final generation = (_generations[key] ?? 0) + 1;
    _generations[key] = generation;
    final epoch = _epoch;
    bool newest() =>
        active && epoch == _epoch && _generations[key] == generation;
    bool received = false;
    Future<void> preview() async {
      if (showCached == null) return;
      try {
        final doc = await (await store).read('cache:$key');
        if (doc == null || !newest() || received) return;
        final time = DateTime.fromMillisecondsSinceEpoch(doc['time'] as int);
        final age = DateTime.now().difference(time);
        if (age.isNegative || age > const Duration(days: 7)) return;
        final rows = (doc['data'] as List)
            .map((r) => (r as List).cast<Json>())
            .toList();
        showCached(rows, time);
      } catch (_) {
        // An invalid cache must not suppress cloud retrieval.
      }
    }

    final previewed = preview();
    final name = '$key/$revision';
    final future = _inFlight.putIfAbsent(
      name,
      () => Future.sync(fetch).timeout(const Duration(seconds: 14)),
    );
    try {
      final fresh = await future;
      received = true;
      if (!active) throw StateError('登入已變更');
      if (newest()) {
        _writing = _writing
            .then((_) => _save(key, fresh, epoch, generation))
            .catchError((Object _) {
              available = false;
              signal();
            });
      }
      return fresh;
    } catch (_) {
      await previewed;
      rethrow;
    } finally {
      if (identical(_inFlight[name], future)) _inFlight.remove(name);
    }
  }

  int _queueVersion = 0;
  Future<void> refreshPending() async {
    final version = ++_queueVersion;
    final db = await store;
    final rows = <Json>[];
    for (final name in await db.ids('out:')) {
      final row = await db.read(name);
      if (row != null && row['user_id'] == uid && name == 'out:${row['id']}')
        rows.add(row);
    }
    if (active && version == _queueVersion) {
      rows.sort(
        (a, b) => ('${a['created_at']}').compareTo('${b['created_at']}'),
      );
      pending = rows;
      signal();
    }
  }

  Future<Json> addNote(String prospect, Json values) async {
    final record = <String, dynamic>{
      'engaged_on': values['engaged_on'],
      'engaged_at': values['engaged_at'],
      'status_note': values['status_note'],
      'content': values['content'],
      'id': const Uuid().v4(),
      'prospect_id': prospect,
      'user_id': uid,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    final db = await store;
    if (!active) throw StateError('登入已變更');
    await db.write('out:${record['id']}', record);
    // From this point the note is durable. Never ask the user to retype it
    // just because the remote acknowledgement is late.
    if (active) {
      _queueVersion++;
      pending = [...pending.where((r) => r['id'] != record['id']), record];
      signal();
      unawaited(flush());
    }
    return record;
  }

  Future<void> flush() {
    if (!active) return Future.value();
    if (_flush != null) {
      _again = true;
      return _flush!;
    }
    _flush = _run().whenComplete(() {
      _flush = null;
      signal();
    });
    signal();
    return _flush!;
  }

  bool _again = false;
  Future<void> _run() async {
    try {
      final db = await store;
      do {
        _again = false;
        await refreshPending();
        sendFailed = false;
        for (final row in pending) {
          if (!active) return;
          try {
            await upload(row).timeout(const Duration(seconds: 12));
            if (!active) return;
            await db.remove('out:${row['id']}');
            _queueVersion++;
            lastSent = row;
            sentRevision++;
            pending = pending.where((r) => r['id'] != row['id']).toList();
            signal();
          } on TimeoutException {
            sendFailed = true;
            break;
          } catch (_) {
            sendFailed = true;
          }
        }
      } while (_again && active);
    } catch (_) {
      available = false;
      sendFailed = true;
    }
  }
}

class MobileSync {
  static final current = ValueNotifier<AccountMirror?>(null);
  static void bind(String? account) {
    if (!mobileBuild || current.value?.uid == account) return;
    current.value?.close();
    if (account == null) {
      current.value = null;
      return;
    }
    final client = Supabase.instance.client;
    bool valid() => client.auth.currentUser?.id == account;
    final mirror = AccountMirror(account, DeviceVault.open(account), (
      row,
    ) async {
      if (!valid() || row['user_id'] != account) throw StateError('登入已變更');
      try {
        await client.from('engagement_logs').insert(row).select('id').single();
      } on PostgrestException catch (e) {
        if (e.code != '23505' || !valid()) rethrow;
        // A lost response can leave a committed insert. Reconcile by id,
        // owner and parent; never overwrite a later edit.
        final found = await client
            .from('engagement_logs')
            .select('id')
            .eq('id', row['id'])
            .eq('user_id', account)
            .eq('prospect_id', row['prospect_id'])
            .maybeSingle();
        if (found == null) rethrow;
      }
    }, valid);
    current.value = mirror;
    unawaited(mirror.start());
  }

  static Future<Batch> load(
    String key,
    int version,
    Future<Batch> Function() fetch,
    void Function(Batch, DateTime)? showCached,
  ) {
    final mirror = current.value;
    if (mirror == null) return fetch();
    return mirror.read(key, version, fetch, showCached);
  }
}
