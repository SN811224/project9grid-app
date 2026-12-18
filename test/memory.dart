import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:project9grid_app/mobile/vault.dart';
import 'package:project9grid_app/mobile/sync.dart';

class Memory implements Documents {
  final data = <String, Json>{};
  bool full = false;
  Completer<void>? wait;
  @override
  Future<Json?> read(String id) async {
    if (wait != null) await wait!.future;
    return data[id];
  }

  @override
  Future<void> write(String id, Json value) async {
    if (full) throw StateError('full');
    data[id] = value;
  }

  @override
  Future<void> remove(String id) async {
    data.remove(id);
  }

  @override
  Future<List<String>> ids(String prefix) async =>
      data.keys.where((k) => k.startsWith(prefix)).toList();
  @override
  Future<void> purgeSnapshots() async {
    data.removeWhere((k, v) => k.startsWith('cache:'));
  }
}

Future<void> idle(AccountMirror m) async {
  for (int n = 0; n < 100 && m.sending; n++) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  expect(m.sending, isFalse);
}
