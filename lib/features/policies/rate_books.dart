import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/data/repo.dart';
import '../../core/preferences.dart';

Widget rateBookButton(BuildContext context) => TextButton.icon(
  onPressed: () => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const RateBooks()),
  ),
  icon: const Icon(Icons.menu_book_outlined, size: 19),
  label: const Text('費率庫'),
);

class RateBooks extends StatefulWidget {
  const RateBooks({super.key});
  @override
  State<RateBooks> createState() => _RateBooksState();
}

class _RateBooksState extends State<RateBooks> {
  final repo = Repo();
  late Future<List<Map<String, dynamic>>> books = load();
  String search = '', category = '附約';
  Future<List<Map<String, dynamic>>> load() async => await repo.client
      .from('agency_rate_books')
      .select('snapshot,code,product_name,category,cell_count')
      .eq('owner_id', repo.uid)
      .order('snapshot', ascending: false)
      .order('code');
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('我的費率庫')),
    body: SafeArea(
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: books,
        builder: (context, result) {
          if (result.hasError)
            return Center(
              child: TextButton(
                onPressed: () => setState(() => books = load()),
                child: const Text('讀取失敗，點此重試'),
              ),
            );
          if (!result.hasData)
            return const Center(child: CircularProgressIndicator());
          final all = result.data!;
          final filtered = all
              .where(
                (b) =>
                    (category == '全部' || category == b['category']) &&
                    '${b['code']} ${b['product_name']}'.toLowerCase().contains(
                      search,
                    ),
              )
              .toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              const OceanPanel(
                child: Text(
                  '按代碼查找費率，點商品查看年期與職等。\n建檔日期僅供追溯，請核對保單適用版本。',
                  style: TextStyle(height: 1.6),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: '搜尋全部商品代碼或名稱',
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() {
                  search = v.trim().toLowerCase();
                  if (search.isNotEmpty) category = '全部';
                }),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [
                  for (final c in ['附約', '舊單附約', '主約', '全部'])
                    ChoiceChip(
                      label: Text(c),
                      selected: category == c,
                      onSelected: (_) => setState(() => category = c),
                    ),
                ],
              ),
              if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('沒有符合的費率表，請確認商品代碼或類別。'),
                ),
              for (final b in filtered)
                Card(
                  child: ListTile(
                    title: Text(
                      '${b['code']}  ·  ${b['product_name']}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${b['category']}　${b['cell_count']} 個費率　${b['snapshot']}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => _BookPage(entry: b)),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _BookPage extends StatefulWidget {
  final Map<String, dynamic> entry;
  const _BookPage({required this.entry});
  @override
  State<_BookPage> createState() => _BookPageState();
}

class _BookPageState extends State<_BookPage> {
  final repo = Repo();
  int index = 0;
  String query = '';
  late Future<Map<String, dynamic>> detail = load();
  final fmt = NumberFormat('#,##0.####', 'en_US');
  Future<Map<String, dynamic>> load() async => await repo.client
      .from('agency_rate_books')
      .select()
      .eq('owner_id', repo.uid)
      .eq('code', widget.entry['code'])
      .eq('snapshot', widget.entry['snapshot'])
      .single();
  String caption(Map s) => [
    if (s['term'] != 0) "${s['term']} 年期",
    if (s['job'] != 0) "職業第 ${s['job']} 類",
    s['label'],
  ].join(' · ');
  Widget row(List<String> cells, {bool head = false, bool stripe = false}) =>
      Container(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
        color: head
            ? ink
            : stripe
            ? const Color(0xffedf5f6)
            : Colors.white,
        child: Row(
          children: [
            for (final text in cells)
              Expanded(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: head ? FontWeight.bold : FontWeight.w500,
                    color: head ? Colors.white : ink,
                  ),
                ),
              ),
          ],
        ),
      );
  @override
  Widget build(BuildContext context) {
    final code = widget.entry['code'] as String;
    return Scaffold(
      appBar: AppBar(title: Text('$code 費率表')),
      body: SafeArea(
        child: FutureBuilder<Map<String, dynamic>>(
          future: detail,
          builder: (context, res) {
            if (res.hasError)
              return Center(
                child: TextButton(
                  onPressed: () => setState(() => detail = load()),
                  child: const Text('重新讀取'),
                ),
              );
            if (!res.hasData)
              return const Center(child: CircularProgressIndicator());
            final b = res.data!, sheets = b['sheets'] as List;
            final s = sheets[index] as Map;
            final bool limits = code == 'NAMRA', female = code == 'FSR';
            final rows = (s['rows'] as List)
                .where((r) => query.isEmpty || r[0].toString() == query)
                .toList();
            final source = b['source_ref'].toString();
            final warnings = <String, String>{
              'FIR': '第 2～6 類僅收錄續期保費。',
              'MBR': '第 2～6 類未取得獨立續期表。',
              'DDAR3': '查詢頁未回傳獨立續期表。',
              'DDNR2': '查詢頁未回傳獨立續期表。',
              'HMRA': '依 Agency 報酬表保留，這次總表未列。',
            };
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 32),
              itemCount: rows.length + 1,
              itemBuilder: (_, i) {
                if (i == 0)
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OceanPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              b['product_name'],
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 17,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              limits
                                  ? '依傷害醫療保險金限額查表（元）'
                                  : '每 ${fmt.format(s['unit'])} 元 · ${female ? "僅女性" : "依表列年齡"}',
                            ),
                            Text(
                              '建檔 ${b['snapshot']} · ${source.startsWith("https") ? "安聯費率查詢" : source}',
                            ),
                            if (s['label'].toString().contains('危險'))
                              const Text('每月危險保費，請勿作為主約應繳保費。'),
                            if (warnings.containsKey(code))
                              Text(warnings[code]!),
                            if (b['conditions']['factors'] != null)
                              const Text('半年繳 × 0.520　季繳 × 0.262　月繳 × 0.088'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (sheets.length > 1)
                        DropdownButtonFormField<int>(
                          initialValue: index,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: '切換費率表',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            for (int j = 0; j < sheets.length; j++)
                              DropdownMenuItem(
                                value: j,
                                child: Text(caption(sheets[j])),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => index = v);
                          },
                        )
                      else
                        Text(caption(s)),
                      const SizedBox(height: 10),
                      TextField(
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          hintText: limits ? '輸入限額，例如 30000' : '輸入年齡，留空看全部',
                          prefixIcon: const Icon(Icons.search),
                          border: const OutlineInputBorder(),
                        ),
                        onChanged: (v) => setState(
                          () => query = v.replaceAll(',', '').trim(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      row(
                        limits
                            ? ['限額', '年繳保費']
                            : ['年齡', if (!female) '男性', '女性'],
                        head: true,
                      ),
                      if (rows.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('此條件沒有費率，請核對表別及範圍。'),
                        ),
                    ],
                  );
                final r = rows[i - 1];
                return row([
                  fmt.format(r[0]),
                  if (!female) fmt.format(r[1]),
                  if (!limits) fmt.format(r[2]),
                ], stripe: i.isEven);
              },
            );
          },
        ),
      ),
    );
  }
}
