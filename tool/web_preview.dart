// Separate Flutter entry point for a temporary, in-memory phone preview.
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:project9grid_app/core/navigation/shell_navigation.dart';
import 'package:project9grid_app/main.dart' show ShellPage, appTheme;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'preview_data.dart';

typedef RowData = Map<String, dynamic>;

class Trial {
  final data = PreviewData();
  int sequence = 0;
  late final tables = <String, List<RowData>>{
    'customers': data.customers,
    'prospects': data.people(false),
    'recruitments': data.people(true),
    'policies': data.policies,
    'policy_riders': [
      for (final p in data.policies) ...(p['policy_riders'] as List).cast<RowData>(),
    ],
    'contacts': [
      for (int i = 0; i < 18; i++)
        {'id': 'person$i', 'name': i == 0 ? '江子洋' : '示範人脈$i',
         'customer_id': 'c${i % 6}', 'category': ['朋友', '同事', '家人'][i ~/ 6],
         if (i == 0) 'birthday': data.birth(1990, data.now.month, 23)},
    ],
    'follow_logs': [
      for (final person in data.customers)
        {'id': 'f${person["id"]}', 'customer_id': person['id'],
         'contacted_at': person['follow_logs'][0]['contacted_at'],
         'channel': '面談', 'summary': '整理保障內容，下次確認需求。'},
    ],
    'engagement_logs': [
      {'id': 'e0', 'prospect_id': 'p2', 'engaged_on': data.daysAgo(32),
       'engaged_at': data.daysAgo(32), 'content': '約下次見面聊聊。'},
    ],
    'recruitment_logs': [
      {'id': 'r0log', 'recruitment_id': 'r2', 'recruited_on': data.daysAgo(32),
       'content': '已邀請參加說明會。'},
    ],
    'families': [
      for (final family in data.families)
        {'id': family.familyId, 'name': family.familyName,
         'family_name': family.familyName, 'primary_customer_id': family.primaryCustomerId,
         'family_members': [for (final id in family.memberIds) {'customer_id': id}]},
    ],
    'family_members': [
      for (final family in data.families)
        for (final id in family.memberIds) {'customer_id': id, 'family_id': family.familyId},
    ],
  };

  static const relations = {
    'prospects': ('engagement_logs', 'prospect_id', 'engaged_on'),
    'recruitments': ('recruitment_logs', 'recruitment_id', 'recruited_on'),
    'customers': ('follow_logs', 'customer_id', 'contacted_at'),
    'policies': ('policy_riders', 'policy_id', ''),
  };

  // Only handles requests intercepted by the fixture's MockClient.
  Object? respond(http.Request req) {
    if (req.url.host != 'example.invalid') throw StateError('Preview only');
    final key = req.url.pathSegments.last;
    if (key == 'crm_agenda') {
      return {'today': 0, 'week': 0, 'date': data.daysAgo(0), 'items': []};
    }
    if (req.url.path.startsWith('/auth/')) {
      if (key == 'logout') return {};
      final user = Supabase.instance.client.auth.currentUser!.toJson();
      if (key == 'user' && req.method == 'PUT') {
        final body = jsonDecode(utf8.decode(req.bodyBytes));
        user['user_metadata'] = {...?(user['user_metadata'] as Map?), ...?(body['data'] as Map?)};
      }
      return user;
    }
    if (!req.url.path.startsWith('/rest/v1/') || req.url.path.contains('/rpc/') ||
        key == 'crm_work_settings' && req.method != 'GET') {
      throw UnsupportedError('此功能需要正式帳號');
    }
    final filters = req.url.queryParameters;
    final table = tables.putIfAbsent(key, () => <RowData>[]);
    bool matches(RowData row) {
      for (final item in filters.entries) {
        final column = item.key;
        final value = item.value;
        if (column.contains('.') || column == 'user_id') continue;
        if (value.startsWith('eq.') && '${row[column]}' != value.substring(3)) return false;
        if (value == 'is.null' && row[column] != null) return false;
        if (value.startsWith('in.(') && !value.substring(4, value.length - 1).split(',').contains('${row[column]}')) return false;
      }
      return true;
    }

    var result = table.where(matches).toList();
    if (req.method == 'POST') {
      final body = jsonDecode(utf8.decode(req.bodyBytes));
      result = [
        for (final v in (body is List ? body : [body]))
          {'id': 'trial-${++sequence}', 'created_at': DateTime.now().toIso8601String(), ...(v as RowData)},
      ];
      table.insertAll(0, result);
    } else if (req.method == 'PATCH') {
      final body = jsonDecode(utf8.decode(req.bodyBytes)) as RowData;
      for (final row in result) { row.addAll(body); }
    } else if (req.method == 'DELETE') {
      table.removeWhere(matches);
    }
    final relation = relations[key];
    if (relation != null) {
      final (child, foreign, date) = relation;
      result = result.map((row) {
        final records = tables[child]!.where((e) => e[foreign] == row['id']).toList();
        if (date.isNotEmpty) records.sort((a,b) => '${b[date]}'.compareTo('${a[date]}'));
        return <String, dynamic>{...row, child: records};
      }).toList();
    }
    if (req.headers['accept']?.contains('vnd.pgrst.object') == true) {
      return result.isEmpty ? null : result.first;
    }
    return result.skip(int.tryParse(filters['offset'] ?? '') ?? 0)
        .take(int.tryParse(filters['limit'] ?? '') ?? result.length).toList();
  }
}

Future<void> main() async {
  if (!kIsWeb) throw UnsupportedError('Web preview only');
  WidgetsFlutterBinding.ensureInitialized();
  final trial = Trial();
  await trial.data.start(preview: trial.respond);
  shellIndexNotifier.value = 3;
  const zh = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant', countryCode: 'TW');
  runApp(MaterialApp(
    title: '客戶名單總表 7.1 試用版',
    debugShowCheckedModeBanner: false,
    theme: appTheme(),
    locale: zh, supportedLocales: const [zh],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => Material(
      color: const Color(0xffccf2e9),
      child: SafeArea(bottom: false, child: Column(children: [
        const Padding(padding: EdgeInsets.symmetric(vertical: 6),
          child: Text('7.1 試用版　請用假資料，重整網頁即還原',
            style: TextStyle(color: Color(0xff153d60), fontSize: 13, fontWeight: FontWeight.w600))),
        Expanded(child: child!),
      ])),
    ),
    home: StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (_, state) => Supabase.instance.client.auth.currentSession == null
          ? const Scaffold(body: Center(child: Text('已結束試用。重新整理網頁即可再試。')))
          : const ShellPage(),
    ),
  ));
}
