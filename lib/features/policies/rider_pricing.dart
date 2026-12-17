import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/money.dart';
import '../../core/preferences.dart';

// Allianz public contract list, section 4-14. Names are not tariffs.
const riderNames = [
  "一年定期住院醫療費用保險附約(113)",
  "一年定期癌症照護健康保險附約(109)",
  "一年定期癌症醫療健康保險附約(109)",
  "一年定期重大疾病暨特定傷病健康保險附約(109)",
  "守護寶照護健康保險附約",
  "安心Go傷害醫療保險給付附加條款",
  "安心Go海外突發疾病醫療健康保險附約",
  "安心寶重大疾病暨特定傷病健康保險附約(109)",
  "安心智在認知照護健康保險附約",
  "定期壽險附約",
  "寶滿分重大傷病健康保險附約",
  "寶術安健康保險附約(110)",
  "愛馨守護健康保險附約",
  "新一年定期癌症健康保險附約(109)",
  "新一年定期重大疾病健康保險附約（乙型）(109)",
  "新安心豁免保險費健康保險附約",
  "新安逸豁免保險費健康保險附約",
  "新意外傷害保險附約",
  "新意外傷害醫療保險附約(住院日額型)",
  "新意外傷害醫療保險附約(限額實支實付型)(113)",
  "日日安健康保險附約",
  "術術安健康保險附約",
  "要保人豁免保險費健康保險附約",
  "重大燒燙傷傷害醫療保險附約",
  "重大疾病及二至六級失能豁免保險費附約",
  "鑫骨力傷害暨兒童意外骨折保險附約",
  "骨力強傷害醫療保險附約",
];
const termCodes = [
  "HMRA-A01",
  "NCR2-D01",
  "CHR2-D01",
  "DDR2-D01",
  "PDR-A01",
  "OTMR-C01",
  "OTOHR-E01",
  "DDAR3-D01",
  "DAR-D01",
  "TLR-U01",
  "NHRA-C01",
  "YSS2-D01",
  "FSR-A01",
  "CR2C-D01",
  "DDNR2-D01",
  "WPD1-C01",
  "WPS1-C01",
  "NADR-D01",
  "NAHR-D01",
  "NAMRA-B01",
  "YHNR-A01",
  "YSTR-A01",
  "WPTD-I01",
  "MBR-H01",
  "WPR-L01",
  "AFIR-A01",
  "FIR-G01",
];
bool byJob(String name) =>
    [17, 18, 19, 25, 26].any((i) => name == riderNames[i]);
String hintFor(int i) {
  if ([17, 18, 19].contains(i)) return '核對職業類別';
  if ([25, 26].contains(i)) return '核對年齡與職業類別';
  if ([5, 6, 9, 22, 23, 24].contains(i)) return '請核對商品計費方式';
  return '核對續保年齡';
}

TextEditingController control(Map r, String key) =>
    r[key] as TextEditingController;
String val(Map r, String key) => control(r, key).text.trim();
void initPricing(Map<String, dynamic> r, Map? saved, String date) {
  final spec = saved ?? const {};
  r['auto'] = saved != null;
  r['sex'] = spec['sex'] ?? '不分性別';
  r['job'] = spec['job'] ?? 0;
  for (final key in ['version', 'start', 'age', 'unit', 'rates']) {
    r[key] = TextEditingController(
      text: spec[key]?.toString() ?? (key == 'start' ? date : ''),
    );
  }
  r['validatedFor'] = saved == null
      ? null
      : [spec['name'], spec['currency'], spec['frequency'], spec['sex']];
}

Map<String, dynamic> makeSpec(Map r, String currency) {
  if (r['auto'] != true) return {};
  final age = int.tryParse(val(r, 'age'));
  final start = rateDate(val(r, 'start')), end = rateDate(val(r, 'maturity'));
  final unit = moneyInput(val(r, 'unit'));
  if (val(r, 'version').isEmpty || val(r, 'name').isEmpty)
    throw const FormatException('請輸入商品名稱和核對過的費率版本');
  if (start == null ||
      age == null ||
      age < 0 ||
      age > 120 ||
      unit == null ||
      unit <= 0)
    throw const FormatException('請核對生效日、投保年齡和費率單位');
  if (val(r, 'maturity').isNotEmpty && (end == null || !end.isAfter(start)))
    throw const FormatException('滿期日須晚於附約生效日');
  if (r['frequency'] == '躉繳') throw const FormatException('躉繳請用手動輸入，避免每年重計');
  if (byJob(val(r, 'name')) && r['job'] == 0)
    throw const FormatException('請先選擇保單核定的職業類別');
  final bands = <List<num>>[];
  for (final line in val(r, 'rates').split('\n')) {
    if (line.trim().isEmpty) continue;
    final parts = line.trim().split(RegExp(r'[\s,，]+'));
    if (parts.length != 4) throw const FormatException('費率每行填四欄，金額請勿使用千分位');
    final lo = int.tryParse(parts[0]),
        hi = int.tryParse(parts[1]),
        job = int.tryParse(parts[2]);
    final price = moneyInput(parts[3]);
    if (lo == null ||
        hi == null ||
        lo < 0 ||
        lo > hi ||
        hi > 120 ||
        job == null ||
        job < 0 ||
        job > 6 ||
        price == null) {
      throw const FormatException('請核對年齡範圍、職類和費率');
    }
    if (bands.any((b) => b[2] == job && b[0] <= hi && b[1] >= lo))
      throw const FormatException('相同職類的年齡區間不可重疊');
    bands.add([lo, hi, job, price]);
  }
  if (bands.isEmpty) throw const FormatException('尚未輸入核對過的費率');
  final checked = r['validatedFor'];
  if (checked != null &&
      (checked[0] != val(r, 'name') ||
          checked[1] != currency ||
          checked[2] != r['frequency'] ||
          checked[3] != r['sex'])) {
    throw const FormatException('商品、幣別、繳別或性別已變更，請重新核對並輸入費率');
  }
  return {
    'name': val(r, 'name'),
    'version': val(r, 'version'),
    'age': age,
    'start': val(r, 'start'),
    'end': val(r, 'maturity'),
    'job': r['job'],
    'unit': unit,
    'sex': r['sex'],
    'currency': currency,
    'frequency': r['frequency'],
    'rates': val(r, 'rates'),
    'bands': bands,
  };
}

Future<void> chooseRider(
  BuildContext context,
  Map r,
  StateSetter redraw,
) async {
  String q = '';
  final selected = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) {
        final names = riderNames
            .where(
              (n) =>
                  n.toLowerCase().contains(q) ||
                  termCodes[riderNames.indexOf(n)].toLowerCase().contains(q),
            )
            .toList();
        return FractionallySizedBox(
          heightFactor: .88,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              14,
              16,
              MediaQuery.of(ctx).viewInsets.bottom + 12,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '安聯附約與附加條款',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                TextField(
                  onChanged: (v) => refresh(() => q = v.trim().toLowerCase()),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: '搜尋商品名稱或條款代碼',
                  ),
                ),
                const SizedBox(height: 8),
                const Text('選取後帶入名稱。舊版商品可自行輸入。'),
                Expanded(
                  child: ListView.builder(
                    itemCount: names.length,
                    itemBuilder: (_, i) => ListTile(
                      title: Text(names[i]),
                      subtitle: Text(
                        '${termCodes[riderNames.indexOf(names[i])]}  ·  ${hintFor(riderNames.indexOf(names[i]))}',
                      ),
                      onTap: () => Navigator.pop(ctx, names[i]),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  if (selected != null && context.mounted && val(r, 'name') != selected)
    redraw(() {
      control(r, 'name').text = selected;
      control(r, 'rates').clear();
      control(r, 'version').clear();
      r['validatedFor'] = null;
    });
}

Future<void> unitsDialog(BuildContext context, Map r) async {
  final unit = TextEditingController(text: val(r, 'unit'));
  final qty = TextEditingController();
  String? error;
  final result = await showDialog<double>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) => AlertDialog(
        title: const Text('計算附約保額'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: unit,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: '每單位保額'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: qty,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: '投保單位數'),
              ),
              if (error != null)
                Text(error!, style: const TextStyle(color: Colors.red)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final amount = numOf(unit.text) * numOf(qty.text);
              if (amount <= 0 || !amount.isFinite) {
                refresh(() => error = '請輸入有效的正數');
                return;
              }
              Navigator.pop(ctx, cents(amount));
            },
            child: const Text('帶入保額'),
          ),
        ],
      ),
    ),
  );
  if (result != null && context.mounted) {
    control(r, 'unit').text = unit.text;
    control(r, 'coverage').text = moneyText(result);
  }
}

Future<void> addBand(BuildContext context, Map r, String currency) async {
  final lo = TextEditingController(text: val(r, 'age'));
  final hi = TextEditingController();
  final per = TextEditingController();
  String? error;
  final job = r['job'];
  final line = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) => AlertDialog(
        title: const Text('新增費率區間'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "${r['sex']} · ${job == 0 ? '不分職類' : '第 $job 類'} · ${r['frequency']}",
              ),
              const SizedBox(height: 14),
              TextField(
                controller: lo,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: '起始保險年齡'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: hi,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: '結束年齡（空白同起齡）'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: per,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(labelText: '每單位每期保費（$currency）'),
              ),
              if (error != null)
                Text(error!, style: const TextStyle(color: Colors.red)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final a = int.tryParse(lo.text.trim());
              final b = hi.text.trim().isEmpty
                  ? a
                  : int.tryParse(hi.text.trim());
              final rate = moneyInput(per.text);
              if (a == null ||
                  b == null ||
                  rate == null ||
                  a < 0 ||
                  a > b ||
                  b > 120) {
                refresh(() => error = '請核對起迄年齡與費率');
                return;
              }
              Navigator.pop(ctx, '$a $b $job $rate');
            },
            child: const Text('加入'),
          ),
        ],
      ),
    ),
  );
  if (line != null && context.mounted) {
    final signature = [val(r, 'name'), currency, r['frequency'], r['sex']];
    if (r['validatedFor'] != null &&
        r['validatedFor'].toString() != signature.toString()) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('計費條件已變更，請先清空舊費率')));
      return;
    }
    r['validatedFor'] = signature;
    control(r, 'rates').text = [
      if (val(r, 'rates').isNotEmpty) val(r, 'rates'),
      line,
    ].join('\n');
  }
}

class PricingFields extends StatelessWidget {
  const PricingFields({
    super.key,
    required this.row,
    required this.currency,
    required this.redraw,
  });
  final Map row;
  final String currency;
  final StateSetter redraw;
  @override
  Widget build(BuildContext context) {
    final r = row;
    Widget input(
      String key,
      String title, {
      bool numeric = false,
      int lines = 1,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: control(r, key),
        onChanged: key != 'rates'
            ? null
            : (v) {
                if (v.trim().isEmpty) {
                  r['validatedFor'] = null;
                } else {
                  r['validatedFor'] ??= [
                    val(r, 'name'),
                    currency,
                    r['frequency'],
                    r['sex'],
                  ];
                }
              },
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : lines == 1
            ? TextInputType.text
            : TextInputType.multiline,
        minLines: lines,
        maxLines: lines == 1 ? 1 : null,
        decoration: InputDecoration(labelText: title, alignLabelWithHint: true),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('依費率表試算'),
          subtitle: const Text('只適用按保額比例計價的附約'),
          value: r['auto'] == true,
          onChanged: (v) => redraw(() {
            r['auto'] = v;
          }),
        ),
        if (r['auto'] != true)
          input('premium', '${r['frequency']}保費（$currency）', numeric: true)
        else ...[
          const Text(
            '請核對附約版本及實際繳別。費率由你輸入，未連線取得安聯報價。',
            style: TextStyle(color: ink),
          ),
          const SizedBox(height: 12),
          input('version', '費率表版本／商品代碼與日期'),
          input('start', '附約生效日 YYYY-MM-DD'),
          input('age', '生效時保險年齡', numeric: true),
          DropdownButtonFormField<String>(
            initialValue: r['sex'],
            decoration: const InputDecoration(labelText: '適用費率性別'),
            items: [
              '不分性別',
              '男',
              '女',
            ].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
            onChanged: (v) {
              if (v != null) redraw(() => r['sex'] = v);
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: r['job'],
            decoration: const InputDecoration(labelText: '核定職業類別'),
            items: List.generate(
              7,
              (i) => DropdownMenuItem<int>(
                value: i,
                child: Text(i == 0 ? '不分職類' : '第 $i 類'),
              ),
            ),
            onChanged: (v) {
              if (v != null) redraw(() => r['job'] = v);
            },
          ),
          const SizedBox(height: 12),
          input('unit', '每單位保額（與保額同單位）', numeric: true),
          OutlinedButton.icon(
            onPressed: () => addBand(context, r, currency),
            icon: const Icon(Icons.add),
            label: const Text('新增費率區間'),
          ),
          const Text('每行依序填入起齡、迄齡、職類、每單位每期保費，以空格分隔。職類 0 表示不分職業。可貼上多行。'),
          const SizedBox(height: 12),
          input('rates', '${r['frequency']}費率（$currency）', lines: 3),
        ],
        AnimatedBuilder(
          animation: Listenable.merge([
            for (final k in [
              'coverage',
              'premium',
              'start',
              'age',
              'unit',
              'rates',
              'version',
              'maturity',
              'name',
            ])
              control(r, k),
          ]),
          builder: (_, child) {
            final coverage = numOf(val(r, 'coverage'));
            final lines = <String>['保額／份數  ${moneyText(coverage)}'];
            if (r['auto'] == true) {
              try {
                final spec = makeSpec(r, currency);
                final start = rateDate(spec['start'])!;
                final now = taiwanToday();
                int n = now.year - start.year;
                if (n < 0) {
                  n = 0;
                } else if (!anniversary(start, n).isAfter(now)) {
                  n++;
                }
                for (final d in [
                  now,
                  anniversary(start, n),
                  anniversary(start, n + 1),
                ]) {
                  final quote = quoteRider(spec, coverage, at: d);
                  final label = d == now
                      ? '本期'
                      : DateFormat('yyyy/MM/dd').format(d);
                  lines.add(
                    '$label  ${quote.label}  ${quote.price == null ? '' : '$currency ${moneyText(quote.price!)}'}',
                  );
                }
              } on FormatException catch (e) {
                lines.add(e.message);
              }
            } else {
              lines.add(
                "${r['frequency']}  $currency ${moneyText(numOf(val(r, 'premium')))}",
              );
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: OceanPanel(
                child: Text(
                  lines.join('\n'),
                  style: const TextStyle(height: 1.6),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

String riderLine(Map row, String currency) {
  final c = numOf(row['coverage_amount']);
  final spec = row['pricing_spec'];
  final result = spec is Map ? quoteRider(spec, c) : null;
  final price = result?.price ?? amountOf(row);
  final state = result == null
      ? '手動'
      : result.price == null
      ? '費率待確認，沿用上次儲存值'
      : '試算 · ${result.label}';
  return "${row['name']}\n保額／份數 ${moneyText(c)}  ·  ${frequencyOf(row)} $currency ${moneyText(price)}\n$state";
}
