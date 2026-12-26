import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project9grid_app/core/black_diamond.dart';
import 'package:project9grid_app/core/money.dart';
import 'package:project9grid_app/core/navigation/shell_navigation.dart';
import 'package:project9grid_app/core/preferences.dart';
import 'package:project9grid_app/features/customers/customers_page.dart';
import 'package:project9grid_app/features/gifts/customer_gift_page.dart';
import 'package:project9grid_app/features/policies/policies_page.dart';
import 'package:project9grid_app/main.dart' show ShellPage, ProspectsPage, RecruitmentPage, appTheme;
import 'package:project9grid_app/mobile/sync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../tool/preview_data.dart';
import 'memory.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fixture = PreviewData();
  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await fixture.start();
  });
  tearDownAll(() async {
    await Supabase.instance.dispose();
  });
  setUp(() {
    fixture.requests.clear();
    shellIndexNotifier.value = 0;
  });

  Future<void> show(WidgetTester t, Widget page, {double width = 390}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 844);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MaterialApp(theme: appTheme(), home: page));
    await t.pumpAndSettle();
  }

  testWidgets('Phone header and settings keep profile and device controls', (t) async {
    final mirror = AccountMirror('preview', Future.value(Memory()), (_) async {}, () => true);
    MobileSync.current.value = mirror;
    addTearDown(() {
      mirror.close();
      MobileSync.current.value = null;
    });
    await show(t, const ShellPage());
    for (final value in ['示範顧問', 'DEMO01', 'TEST0001']) {
      expect(find.text(value), findsOneWidget);
    }
    await t.tap(find.byTooltip('設定'));
    await t.pumpAndSettle();
    expect(find.text('本機解鎖保護'), findsOneWidget);
    expect(find.text('首頁個人資料'), findsOneWidget);
    expect(Preferences.profile, ['示範顧問', 'DEMO01', 'TEST0001']);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  for (final page in const [ProspectsPage(), RecruitmentPage()]) {
    testWidgets('${page.runtimeType} shows phone and source without relative dates', (t) async {
      await show(t, page);
      expect(find.textContaining('建檔'), findsNothing);
      expect(find.text('09•• ••• 001\n來源：朋友'), findsOneWidget);
      expect(find.text('來源：同學'), findsOneWidget);
      expect(find.text('來源：前同事'), findsOneWidget);
      expect(find.textContaining('天前聯絡'), findsNothing);
      expect(find.textContaining('今天聯絡'), findsNothing);
      expect(find.textContaining('  ·  '), findsNothing);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('Inline customer editor, equal actions, one fetch and explicit refresh', (t) async {
    await show(t, CustomerDetailPage(customer: fixture.customers.first));
    await t.tap(find.text('基本資料'));
    await t.pumpAndSettle();
    expect(find.byType(TextFormField), findsWidgets);
    await t.tap(find.text('基本資料'));
    await t.pumpAndSettle();
    expect(find.byType(TextFormField), findsNothing);
    final policies = find.text('保單管理（2）');
    final recruit = find.text('成交轉增員');
    await t.ensureVisible(policies);
    await t.pumpAndSettle();
    Size button(Finder label) => t.getSize(find.ancestor(of: label, matching: find.byType(FilledButton)));
    expect(button(policies), button(recruit));
    int reads() => fixture.requests.where((r) => r.url.path.endsWith('/policies')).length;
    expect(reads(), 1);
    await t.tap(policies);
    await t.pumpAndSettle();
    expect(find.byType(CustomerPoliciesPage), findsOneWidget);
    expect(find.text('年繳  NTD 33,000'), findsOneWidget);
    expect(find.text('年繳合計 NTD 24,000'), findsOneWidget);
    expect(find.text('附約 2 筆'), findsOneWidget);
    expect(reads(), 1);
    await t.tap(find.byTooltip('重新整理保單'));
    await t.pumpAndSettle();
    expect(reads(), 2);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Policy preview never reuses a different customer', (t) async {
    await show(t, CustomerPoliciesPage(
      customer: fixture.customers.first,
      initialPolicies: const [{'id': 'another-contract', 'customer_id': 'other'}],
    ));
    expect(fixture.requests.single.url.queryParameters['customer_id'], 'eq.c0');
    expect(find.text('附約 2 筆'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Family filters stay on one line with no width jump', (t) async {
    await show(t, CustomerGiftPage(initialTier: '黑鑽級',
      initialFamilies: fixture.families, initialRecords: const {}), width: 375);
    expect(find.text('家庭級距'), findsOneWidget);
    expect(find.text('林家'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Card && w.color == BlackDiamond.charcoal), findsOneWidget);
    final chips = find.byType(ChoiceChip);
    expect(chips, findsNWidgets(5));
    expect(t.getCenter(chips.first).dy, t.getCenter(chips.last).dy);
    final initial = t.getSize(chips.first);
    await t.tap(find.text('全部家庭'));
    await t.pumpAndSettle();
    expect(t.getSize(chips.first), initial);
    expect(find.text('共 2 戶'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  test('Policy anniversary and rider totals keep current and next amounts separate', () {
    final spec = {'mode': 'book', 'start': '2025-11-23', 'prices': [120, 145, 165]};
    expect(quoteRider(spec, 10000, at: DateTime.utc(2026, 11, 22)).price, 120);
    expect(quoteRider(spec, 10000, at: DateTime.utc(2026, 11, 23)).price, 145);
    expect(quoteRider(spec, 10000, at: DateTime.utc(2027, 11, 23)).price, 165);
  });
}
