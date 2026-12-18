import 'package:flutter/material.dart';

import 'data/repo.dart';
import '../features/policies/premium_engine.dart';

class PendingDates extends StatefulWidget {
  const PendingDates({super.key});
  @override
  State<PendingDates> createState() => _PendingDatesState();
}

class _PendingDatesState extends State<PendingDates> {
  final repo = Repo();
  List<Map<String, dynamic>>? policies;
  bool failed = false, all = false;
  String query = '';
  int revision = 0;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final request = ++revision;
    try {
      final list = await repo.client
          .from('policies')
          .select(
            'id,product_name,insurer,payment_frequency,effective_date,maturity_date,payment_years,policy_status,customers(name),policy_riders(id)',
          )
          .eq('user_id', repo.uid)
          .order('created_at', ascending: false);
      if (!mounted || request != revision) return;
      setState(() {
        failed = false;
        policies = list
            .where(
              (p) =>
                  p['insurer'].toString().contains('安聯') &&
                  ['有效', null, ''].contains(p['policy_status']),
            )
            .toList();
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  String owner(Map p) => p['customers']?['name'] ?? '未指定';
  Future<void> edit(Map<String, dynamic> p) async {
    final start = TextEditingController(text: p['effective_date'] ?? '');
    final end = TextEditingController(text: p['maturity_date'] ?? '');
    final term = TextEditingController(
      text: p['payment_years']?.toString() ?? '',
    );
    bool busy = false;
    final hasRiders = (p['policy_riders'] as List).isNotEmpty;
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, redraw) {
          Future<void> save() async {
            if (busy) return;
            final a = policyDate(start.text), b = policyDate(end.text);
            final years = int.tryParse(term.text.trim());
            void warn(String t) => redraw(() {
              busy = false;
              error = t;
            });
            if ((start.text.isNotEmpty && a == null) ||
                (end.text.isNotEmpty && b == null)) {
              warn('請核對日期，例 115-10-01。');
              return;
            }
            if (a == null && b == null) {
              warn('請至少填一個已確認日期。');
              return;
            }
            if (a != null && b != null && !b.isAfter(a)) {
              warn('滿期日應晚於生效日。');
              return;
            }
            if (term.text.trim().isNotEmpty &&
                (years == null || years < 1 || years > 150)) {
              warn('請輸入 1 至 150 年。');
              return;
            }
            final changes = <String, dynamic>{
              if (!hasRiders)
                'effective_date': a?.toIso8601String().split('T').first,
              'maturity_date': b?.toIso8601String().split('T').first,
              if (p['payment_frequency'] != '躉繳') 'payment_years': years,
            };
            redraw(() {
              busy = true;
              error = null;
            });
            try {
              var q = repo.client
                  .from('policies')
                  .update(changes)
                  .eq('user_id', repo.uid)
                  .eq('id', p['id']);
              for (final key in changes.keys) {
                q = p[key] == null ? q.isFilter(key, null) : q.eq(key, p[key]);
              }
              await q.select('id').single();
              Repo.changes++;
              if (ctx.mounted) Navigator.pop(ctx, true);
            } catch (_) {
              if (ctx.mounted) warn('資料可能已變更，請檢查連線並重新整理。');
            }
          }

          return PopScope(
            canPop: !busy,
            child: AlertDialog(
              scrollable: true,
              title: Text(owner(p)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${p['product_name']} · ${p['payment_frequency'] ?? ""}',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: start,
                    enabled: !busy && !hasRiders,
                    decoration: const InputDecoration(
                      labelText: '生效日（例 115-10-01）',
                    ),
                  ),
                  if (hasRiders) const Text('此單含附約，請從保單管理調整生效日並重新試算。'),
                  if (p['payment_frequency'] != '躉繳') ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: term,
                      enabled: !busy,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: '繳費年期（年）'),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: end,
                    enabled: !busy,
                    decoration: const InputDecoration(labelText: '滿期日（可留空）'),
                  ),
                  const SizedBox(height: 8),
                  const Text('僅填已確認資料。未填繳費年期時，依有效狀態估算至滿期。躉繳不排主約繳費。'),
                  if (error != null)
                    Text(error!, style: const TextStyle(color: Colors.red)),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(ctx, false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: busy ? null : save,
                  child: Text(busy ? '儲存中…' : '儲存'),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (saved == true && mounted) await load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = (policies ?? [])
        .where(
          (p) =>
              (all ||
                  p['effective_date'] == null ||
                  p['maturity_date'] == null) &&
              '${owner(p)} ${p['product_name']}'.toLowerCase().contains(query),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('保單日期'),
        actions: [
          IconButton(
            onPressed: load,
            tooltip: '重新整理',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
            child: TextField(
              onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: '搜尋客戶或商品',
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(child: Text('共 ${rows.length} 張')),
                FilterChip(
                  label: const Text('只看缺日期'),
                  selected: !all,
                  onSelected: (v) => setState(() => all = !v),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Text('沒有固定滿期日可留空。請依保單填寫，繳費年期與保障期間可能不同。'),
          ),
          if (failed)
            TextButton(onPressed: load, child: const Text('載入失敗，點此重試'))
          else if (policies == null)
            const LinearProgressIndicator(),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              itemCount: rows.length,
              itemBuilder: (_, i) {
                final p = rows[i];
                return Card(
                  child: ListTile(
                    title: Text('${owner(p)} · ${p['product_name']}'),
                    subtitle: Text(
                      '${p['payment_frequency'] ?? ""}  生效 ${p['effective_date'] ?? "未填"}\n滿期 ${p['maturity_date'] ?? "未填"}',
                    ),
                    trailing: const Icon(Icons.edit_calendar_outlined),
                    onTap: () => edit(p),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
