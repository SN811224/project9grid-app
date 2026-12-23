// Isolated simulator entry point. Never used to compile the distributed app.
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:project9grid_app/core/navigation/shell_navigation.dart';
import 'package:project9grid_app/features/customers/customers_page.dart';
import 'package:project9grid_app/features/gifts/customer_gift_page.dart';
import 'package:project9grid_app/features/policies/policies_page.dart';
import 'package:project9grid_app/main.dart' show ShellPage, appTheme;
import 'preview_data.dart';

Future<void> main() async {
  if (!kDebugMode || !Platform.isIOS) throw UnsupportedError('Simulator only');
  WidgetsFlutterBinding.ensureInitialized();
  final data = PreviewData();
  await data.start();
  const zh = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant', countryCode: 'TW');
  final folder = Directory.systemTemp;
  var failed = false;
  FlutterError.onError = (error) {
    FlutterError.presentError(error);
    failed = true;
  };
  // The host takes a native screenshot only after each real page has settled.
  for (final screen in ['home', 'customers', 'detail', 'policies', 'family']) {
    shellIndexNotifier.value = screen == 'home' ? 0 : 1;
    runApp(MaterialApp(
      key: ValueKey(screen),
      debugShowCheckedModeBanner: false, theme: appTheme(),
      locale: zh, supportedLocales: const [zh],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const ShellPage(),
      initialRoute: ['home', 'customers'].contains(screen) ? '/' : '/$screen',
      routes: {
        '/detail': (_) => CustomerDetailPage(customer: data.customers.first),
        '/policies': (_) => CustomerPoliciesPage(customer: data.customers.first),
        '/family': (_) => CustomerGiftPage(
          initialTier: '黑鑽級', initialFamilies: data.families, initialRecords: const {},
        ),
      },
    ));
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    await WidgetsBinding.instance.endOfFrame;
    if (failed) throw StateError('Preview rendering failed for $screen');
    final marker = File('${folder.path}/ready-$screen');
    await marker.writeAsString('ready');
    for (int n = 0; n < 180 && await marker.exists(); n++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }
}
