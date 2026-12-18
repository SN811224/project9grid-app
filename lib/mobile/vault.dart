import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show LocalStorage;

bool get mobileBuild =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android);

const keyStore = FlutterSecureStorage(
  iOptions: IOSOptions(
    accessibility: KeychainAccessibility.unlocked_this_device,
  ),
);

// Session material never goes into the offline database or preferences.
class DeviceSession extends LocalStorage {
  static const _key = 'grid.session.v1';
  Future<void> _last = Future.value();
  Future<void> _enqueue(Future<void> Function() work) {
    final next = _last.then((_) => work());
    _last = next.catchError((Object _) {});
    return next;
  }

  @override
  Future<void> initialize() async {}
  @override
  Future<String?> accessToken() async {
    await _last;
    return keyStore.read(key: _key);
  }

  @override
  Future<bool> hasAccessToken() async => (await accessToken()) != null;
  @override
  Future<void> persistSession(String persistSessionString) =>
      _enqueue(() => keyStore.write(key: _key, value: persistSessionString));
  @override
  Future<void> removePersistedSession() =>
      _enqueue(() => keyStore.delete(key: _key));
}

typedef Json = Map<String, dynamic>;

abstract interface class Documents {
  Future<Json?> read(String id);
  Future<void> write(String id, Json data);
  Future<void> remove(String id);
  Future<List<String>> ids(String prefix);
  Future<void> purgeSnapshots();
}

// Authenticated encryption binds each payload to both its account and its slot.
class BoxCodec {
  final SecretKey key;
  final String owner;
  final cipher = AesGcm.with256bits();
  BoxCodec(this.owner, this.key);
  List<int> _aad(String slot) => utf8.encode('grid:v1:$owner:$slot');
  // Move JSON conversion and authenticated encryption of large lists off
  // the UI isolate. Small pending writes do not pay the worker startup cost.
  Future<Uint8List> seal(String slot, Json data) async {
    if (slot.startsWith('cache:')) {
      return compute(_pack, (owner, await key.extractBytes(), slot, data));
    }
    return _seal(slot, data);
  }

  static Future<Uint8List> _pack((String, List<int>, String, Json) args) {
    final (owner, bytes, slot, data) = args;
    return BoxCodec(owner, SecretKey(bytes))._seal(slot, data);
  }

  Future<Uint8List> _seal(String slot, Json data) async {
    final box = await cipher.encrypt(
      utf8.encode(jsonEncode(data)),
      secretKey: key,
      aad: _aad(slot),
    );
    return box.concatenation();
  }

  Future<Json> open(String slot, Uint8List value) async {
    if (value.length >= 16384) {
      return compute(_unpack, (owner, await key.extractBytes(), slot, value));
    }
    return _open(slot, value);
  }

  static Future<Json> _unpack((String, List<int>, String, Uint8List) args) {
    final (owner, bytes, slot, data) = args;
    return BoxCodec(owner, SecretKey(bytes))._open(slot, data);
  }

  Future<Json> _open(String slot, Uint8List value) async {
    final box = SecretBox.fromConcatenation(
      value,
      nonceLength: cipher.nonceLength,
      macLength: cipher.macAlgorithm.macLength,
    );
    final bytes = await cipher.decrypt(box, secretKey: key, aad: _aad(slot));
    return jsonDecode(utf8.decode(bytes)) as Json;
  }
}

class DeviceVault implements Documents {
  final Database db;
  final String owner;
  final BoxCodec codec;
  DeviceVault._(this.db, this.owner, this.codec);

  static Future<DeviceVault> open(String uid) async {
    final hash = await Sha256().hash(utf8.encode('customergrid/v1/$uid'));
    final owner = base64UrlEncode(hash.bytes);
    final db = await openDatabase(
      'customer-grid-v1.db',
      version: 1,
      onCreate: (db, version) => db.execute(
        'CREATE TABLE documents(owner TEXT NOT NULL,slot TEXT NOT NULL,body BLOB NOT NULL,PRIMARY KEY(owner,slot))',
      ),
    );
    final alias = 'grid.key.$owner';
    var key = await keyStore.read(key: alias);
    if (key == null) {
      final existing = await db.query(
        'documents',
        columns: ['slot'],
        where: 'owner = ?',
        whereArgs: [owner],
        limit: 1,
      );
      if (existing.isNotEmpty) throw StateError('裝置金鑰無法使用');
      key = base64Encode(
        await (await AesGcm.with256bits().newSecretKey()).extractBytes(),
      );
      await keyStore.write(key: alias, value: key);
      if (await keyStore.read(key: alias) != key) throw StateError('裝置無法保管金鑰');
    }
    return DeviceVault._(
      db,
      owner,
      BoxCodec(owner, SecretKey(base64Decode(key))),
    );
  }

  @override
  Future<Json?> read(String id) async {
    final rows = await db.query(
      'documents',
      columns: ['body'],
      where: 'owner = ? AND slot = ?',
      whereArgs: [owner, id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return codec.open(id, rows.single['body'] as Uint8List);
  }

  @override
  Future<void> write(String id, Json data) async {
    final body = await codec.seal(id, data);
    await db.insert('documents', {
      'owner': owner,
      'slot': id,
      'body': body,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> remove(String id) async {
    await db.delete(
      'documents',
      where: 'owner = ? AND slot = ?',
      whereArgs: [owner, id],
    );
  }

  @override
  Future<List<String>> ids(String prefix) async {
    final rows = await db.query(
      'documents',
      columns: ['slot'],
      where: 'owner = ? AND slot LIKE ?',
      whereArgs: [owner, '$prefix%'],
      orderBy: 'slot',
    );
    return rows.map((r) => r['slot'] as String).toList();
  }

  @override
  Future<void> purgeSnapshots() async {
    await db.delete(
      'documents',
      where: "owner = ? AND slot LIKE 'cache:%'",
      whereArgs: [owner],
    );
  }
}
