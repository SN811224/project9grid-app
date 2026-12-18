import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:project9grid_app/main.dart';
import 'package:project9grid_app/core/data/repo.dart';
import 'package:project9grid_app/core/navigation/shell_navigation.dart';
import 'package:project9grid_app/mobile/sync.dart';
import 'package:project9grid_app/mobile/vault.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'memory.dart';

class NoPkce extends GotrueAsyncStorage {
  @override
  Future<String?> getItem({required String key}) async => null;
  @override
  Future<void> removeItem({required String key}) async {}
  @override
  Future<void> setItem({required String key, required String value}) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final requests = <Uri>[];
  final cloud = <Json>[];
  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    final api = MockClient((request) async {
      if (request.url.host != 'example.invalid' || request.method != 'GET')
        throw StateError('Unexpected remote request');
      requests.add(request.url);
      final table = request.url.pathSegments.last;
      final records = switch (table) {
        'prospects' => [
          {
            'id': 'p',
            'name': '測試對象',
            'status': '經營中',
            'created_at': '2026-12-01',
            'engagement_logs': [],
          },
        ],
        'engagement_logs' => cloud,
        _ => <Json>[],
      };
      return http.Response.bytes(
        utf8.encode(jsonEncode(records)),
        200,
        request: request,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final sb = await Supabase.initialize(
      url: 'https://example.invalid',
      publishableKey: 'local-test-only',
      httpClient: api,
      debug: false,
      authOptions: FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        localStorage: const EmptyLocalStorage(),
        pkceAsyncStorage: NoPkce(),
      ),
    );
    await sb.client.auth.setInitialSession(
      jsonEncode({
        'access_token': 'local.test.only',
        'token_type': 'bearer',
        'user': {
          'id': 'a',
          'aud': 'authenticated',
          'app_metadata': {},
          'created_at': '2026-12-01T00:00:00Z',
        },
      }),
    );
  });
  tearDownAll(() async {
    await Supabase.instance.dispose();
  });
  test(
    'All three contact tabs request a single matching latest date per person',
    () async {
      for (int i = 0; i < 3; i++) {
        final child = ['follow_logs', 'engagement_logs', 'recruitment_logs'][i];
        final data = await Repo().contactRows(i);
        final params = requests.last.queryParameters;
        expect(params['user_id'], 'eq.a');
        expect(params['$child.user_id'], 'eq.a');
        expect(params['$child.limit'], '1');
        expect(params['$child.order'], contains('.desc'));
        expect(params['limit'], '500');
        if (i == 1) expect(data.first.single['name'], '測試對象');
      }
    },
  );
  testWidgets(
    'Open a prospect, add a note without a network, retry it and view a single synced result',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final db = Memory();
      bool connected = false;
      final account = AccountMirror('a', Future.value(db), (record) async {
        if (!connected) throw StateError('offline');
        cloud.add(record);
      }, () => true);
      MobileSync.current.value = account;
      shellIndexNotifier.value = 0;
      addTearDown(() {
        account.close();
        MobileSync.current.value = null;
        shellIndexNotifier.value = 0;
      });
      await t.pumpWidget(
        MaterialApp(theme: appTheme(), home: const ShellPage()),
      );
      await t.pumpAndSettle();
      expect(find.text('客戶名單總表'), findsOneWidget);
      for (final title in ['客戶', '九宮格', '增員', '經營']) {
        await t.tap(find.text(title).last);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }
      expect(find.text('測試對象'), findsOneWidget);
      await t.tap(find.text('測試對象'));
      await t.pumpAndSettle();
      await t.tap(find.text('新增經營紀錄'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, '測試離線新增');
      await t.ensureVisible(find.text('儲存本次紀錄'));
      await t.tap(find.text('儲存本次紀錄'));
      await t.pumpAndSettle();
      expect(account.pending.single['content'], '測試離線新增');
      expect(cloud, isEmpty);
      expect(find.text('經營紀錄待同步 1 筆'), findsOneWidget);
      connected = true;
      await t.tap(find.text('重試'));
      await t.pumpAndSettle();
      expect(account.pending, isEmpty);
      expect(cloud.single['prospect_id'], 'p');
      expect(find.text('經營紀錄待同步 1 筆'), findsNothing);
      await t.drag(find.byType(ListView).last, const Offset(0, -760));
      await t.pumpAndSettle();
      expect(find.text('測試離線新增'), findsOneWidget);
      expect(find.text('經營歷程 1 筆'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
