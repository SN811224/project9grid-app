// Only imported by tests and isolated preview entry points.
// No network fallback, no production endpoint, no persisted session.
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:project9grid_app/core/preferences.dart';
import 'package:project9grid_app/features/gifts/gift_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MemoryAuth extends GotrueAsyncStorage {
  @override
  Future<String?> getItem({required String key}) async => null;
  @override
  Future<void> removeItem({required String key}) async {}
  @override
  Future<void> setItem({required String key, required String value}) async {}
}

class PreviewData {
  final requests = <http.Request>[];
  final now = DateTime.now();
  String daysAgo(int n) => now.subtract(Duration(days: n)).toIso8601String().split('T').first;
  String birth(int y, int m, int d) => DateTime(y, m, d).toIso8601String().split('T').first;

  late final customers = [
    for (final (i, name) in ['林若晴', '葉嘉誠', '鄭文山', '宋語安', '彭俊輝', '徐佩妤'].indexed)
      <String, dynamic>{
        'id': 'c$i', 'name': name, 'user_id': 'preview',
        'phone': '09•• ••• 10$i',
        'birthday': birth(1991 - i, now.month + i, [12, 3, 18, 9, 22, 25][i]),
        'closed_date': daysAgo(270 - i * 7), 'created_at': daysAgo(270 - i * 7),
        'source_prospect_id': 'lead$i', 'occupation_class': 1,
        'rating_sex': i == 0 || i == 3 || i == 5 ? '女' : '男',
        'follow_logs': [{'contacted_at': daysAgo([63, 45, 39, 34, 12, 1][i])}],
      },
  ];

  final policies = <Map<String, dynamic>>[
    {
      'id': 'contract', 'customer_id': 'c0', 'insurer': '安聯人壽',
      'product_name': '示範保單・終身壽險', 'policy_status': '有效',
      'currency_code': 'TWD', 'payment_frequency': '年繳',
      'premium_amount': 18600, 'coverage_amount': 1000000,
      'policy_riders': [
        {'policy_id': 'contract', 'name': '示範附約 A', 'id': 'a',
          'premium_amount': 2400, 'payment_frequency': '年繳'},
        {'policy_id': 'contract', 'name': '示範附約 B', 'id': 'b',
          'premium_amount': 250, 'payment_frequency': '月繳'},
      ],
    },
    {
      'id': 'term', 'customer_id': 'c0', 'insurer': '安聯人壽',
      'product_name': '示範保單・定期壽險', 'policy_status': '有效',
      'currency_code': 'TWD', 'payment_frequency': '月繳',
      'premium_amount': 750, 'coverage_amount': 2000000, 'policy_riders': [],
    },
  ];

  final families = const [
    FamilyGiftSummary(familyId: 'f1', familyName: '林家', tierName: '黑鑽級',
      annualPremium: 237000, lumpSumTotal: 0, memberCount: 2,
      memberNames: ['林若晴', '葉嘉誠'], memberIds: ['c0', 'c1'],
      primaryCustomerId: 'c0', primaryRecipient: '林若晴', giftQuantity: 1),
    FamilyGiftSummary(familyId: 'f2', familyName: '宋家', tierName: '白金級',
      annualPremium: 136000, lumpSumTotal: 0, memberCount: 1,
      memberNames: ['宋語安'], memberIds: ['c3'],
      primaryCustomerId: 'c3', primaryRecipient: '宋語安', giftQuantity: 1),
  ];

  List<Map<String, dynamic>> people(bool recruiting) {
    final names = recruiting
        ? ['洪子安', '徐曉柔', '羅宥庭', '何佳文', '莊品睿']
        : ['周欣語', '林晏辰', '徐允安', '溫心瑜', '黃紹文', '張羽欣',
           '陳小禾', '簡沛文', '呂尚恩', '李晴安', '劉宇喬', '吳欣和'];
    return [
      for (final (i, name) in names.indexed)
        {
          'id': '${recruiting ? "r" : "p"}$i', 'name': name,
          'created_at': daysAgo(i == 0 ? 90 : i == 1 ? 63 : i == 2 ? 42 : (i - 2) * 3),
          'status': recruiting ? '增員中' : (i < 3 ? '待成交' : '經營中'),
          if (!recruiting) 'priority': i < 3 ? 5 : 2,
          if (i == 0) 'phone': '09•• ••• 001',
          if (i == 0) 'birthday': '1995-01-09',
          'referred_by_name': i == 0 ? '朋友' : i == 1 ? '同學' : i == 2 ? '前同事' : '自行新增',
          if (i == 2 && !recruiting) 'engagement_logs': [{'engaged_on': daysAgo(32)}],
          if (i == 2 && recruiting) 'recruitment_logs': [{'recruited_on': daysAgo(32)}],
        },
    ];
  }

  Future<void> start({Object? Function(http.Request)? preview}) async {
    final api = MockClient((r) async {
      if (r.url.host != 'example.invalid') throw StateError('Preview only');
      if (preview != null) {
        return http.Response.bytes(utf8.encode(jsonEncode(preview(r))), 200,
            request: r, headers: {'content-type': 'application/json; charset=utf-8'});
      }
      final table = r.url.pathSegments.last;
      requests.add(r);
      if (r.method != 'GET' && !(r.method == 'POST' && table == 'crm_agenda')) {
        throw StateError('Read-only simulator fixture');
      }
      final Object data = switch (table) {
        'crm_agenda' => {'today': 3, 'week': 8},
        'customers' => customers,
        'policies' => policies,
        'follow_logs' => [
          {'id': 'l1', 'channel': '面談', 'contacted_at': daysAgo(63),
           'summary': '已整理保障內容，約下次一起確認家庭需求。'},
        ],
        'contacts' => [
          for (int i = 0; i < 18; i++)
            {'id': 'person$i', 'name': i == 0 ? '江子洋' : '示範人脈$i',
             'customer_id': 'c${i % 6}', 'category': ['朋友', '同事', '家人'][i ~/ 6],
             if (i == 0) 'birthday': birth(1990, now.month, 23)},
        ],
        'prospects' => people(false),
        'recruitments' => people(true),
        _ => [],
      };
      return http.Response.bytes(utf8.encode(jsonEncode(data)), 200,
          request: r, headers: {'content-type': 'application/json; charset=utf-8'});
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
        pkceAsyncStorage: _MemoryAuth(),
      ),
    );
    await sb.client.auth.setInitialSession(jsonEncode({
      'access_token': 'local.test.only',
      'token_type': 'bearer',
      'user': {
        'id': 'preview', 'aud': 'authenticated', 'app_metadata': {},
        'created_at': '2026-01-01T00:00:00Z',
        'user_metadata': {Preferences.profileKey: ['示範顧問', 'DEMO01', 'TEST0001']},
      },
    }));
  }
}
