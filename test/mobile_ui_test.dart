import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project9grid_app/main.dart';
import 'package:project9grid_app/mobile/device.dart';
import 'package:project9grid_app/core/navigation/shell_navigation.dart';

const tw = Locale.fromSubtags(
  languageCode: 'zh',
  scriptCode: 'Hant',
  countryCode: 'TW',
);
Widget app(Widget home) => MaterialApp(
  theme: appTheme(),
  locale: tw,
  supportedLocales: const [tw],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  builder: (_, child) => PrivacyGate(child: child!),
  home: home,
);
void size(WidgetTester t, Size screen) {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = screen;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

void main() {
  for (final screen in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(820, 1180),
    const Size(1194, 834),
  ]) {
    testWidgets(
      'Sign-in, local validation and recovery instructions at $screen',
      (t) async {
        size(t, screen);
        await t.pumpWidget(app(const LoginPage()));
        await t.pumpAndSettle();
        expect(find.text('客戶名單總表'), findsOneWidget);
        await t.ensureVisible(find.text('登入'));
        await t.tap(find.text('登入'));
        await t.pumpAndSettle();
        expect(find.text('請輸入完整的電子信箱。'), findsOneWidget);
        await t.ensureVisible(find.text('忘記密碼'));
        await t.tap(find.text('忘記密碼'));
        await t.pumpAndSettle();
        expect(find.text('重設密碼'), findsOneWidget);
        expect(find.text('開啟網頁'), findsOneWidget);
        await t.tap(find.text('取消'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  testWidgets(
    'Tablet rail responds to split view and preserves tab selection',
    (t) async {
      size(t, const Size(1024, 768));
      final tabStack = GlobalKey();
      shellIndexNotifier.value = 0;
      addTearDown(() => shellIndexNotifier.value = 0);
      await t.pumpWidget(
        app(
          ValueListenableBuilder<int>(
            valueListenable: shellIndexNotifier,
            builder: (_, index, child) => AdaptiveShell(
              stackKey: tabStack,
              index: index,
              visited: {0, index},
              pages: [
                for (int i = 0; i < 5; i++) Center(child: Text('page $i')),
              ],
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('page 1'), findsNothing);
      await t.tap(find.text('九宮格'));
      await t.pumpAndSettle();
      expect(find.text('page 2'), findsOneWidget);
      t.view.physicalSize = const Size(375, 812);
      await t.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.text('page 2'), findsOneWidget);
      await t.tap(find.text('經營'));
      await t.pumpAndSettle();
      expect(find.text('page 3'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Switching away covers open pages until resume', (t) async {
    await t.pumpWidget(app(const Scaffold(body: Text('測試資料'))));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.lock_outline_rounded), findsNothing);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
    expect(find.text('測試資料').hitTestable(), findsNothing);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.lock_outline_rounded), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
