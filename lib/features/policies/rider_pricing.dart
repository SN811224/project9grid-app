import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/money.dart';
import '../../core/preferences.dart';

// Agency product codes from the January and November 2026 schedules.
const agencyMain = {
  "WL1N": "萬世福終身壽險",
  "WDL": "精算家終身壽險",
  "TL0": "定期壽險",
  "ND10": "寶珍多重大疾病暨特定傷病健康保險",
  "WLHA": "寶安康終身健康保險",
  "WLS": "寶安心手術終身健康保險",
  "ISWLH5": "新美利享福外幣利率變動型終身壽險(定額給付型)",
  "NH10": "寶滿滿重大傷病健康保險",
  "ISLU12": "美利高鑽外幣利率變動型養老保險(定額給付型)",
  "NTC": "樂齡長青癌症定期健康保險",
  "ISWLH9": "美利久久外幣利率變動型終身壽險(定額給付型)",
  "WLLTC": "扶力優長期照顧終身健康保險",
  "LPA": "意起平安傷害暨兒童傷害失能保險",
  "TCN": "安勝人生癌症定期健康保險",
  "FCN": "珍愛馨癌症定期健康保險",
  "SPA": "長青守護傷害保險",
  "TA1": "新旅行平安保險",
  "VLMG1": "好鑫人生變額萬能壽險",
  "VFMG1": "好鑫人生外幣變額萬能壽險",
  "VXHZ": "享樂多多變額萬能壽險(112)",
  "VXLTZ": "10來旺變額萬能壽險(112)",
  "VXFTZ": "10來旺外幣變額萬能壽險(112)",
  "VUBAZ": "富貴滿滿變額萬能壽險",
  "VFBAZ": "富貴滿滿外幣變額萬能壽險",
  "V3NZ": "金卓越變額萬能壽險(112)",
  "VUFZ": "世界優越外幣變額萬能壽險(112)",
  "VUBTZ": "璀璨人生變額萬能壽險(112)",
  "VFBTZ": "璀璨人生外幣變額萬能壽險(112)",
  "VAMG1": "好鑫人生變額年金保險",
  "VAFMG1": "好鑫人生外幣變額年金保險",
  "VAZ": "新趨勢變額遞延年金保險(112)",
  "VASZ": "超優越變額年金保險(112)",
  "VAFZ": "國際優越外幣變額年金保險(112)",
  "VAGD1": "智聯人生變額年金保險(110)",
  "VAFGD1": "智聯人生外幣變額年金保險(110)",
};
const agencyRiders = {
  "HMRA": "一年定期住院醫療費用保險附約(113)",
  "NCR2": "一年定期癌症照護健康保險附約(109)",
  "CHR2": "一年定期癌症醫療健康保險附約(109)",
  "DDR2": "一年定期重大疾病暨特定傷病健康保險附約(109)",
  "PDR": "守護寶照護健康保險附約",
  "DDAR3": "安心寶重大疾病暨特定傷病健康保險附約(109)",
  "DAR": "安心智在認知照護健康保險附約",
  "TLR": "定期壽險附約",
  "NHRA": "寶滿分重大傷病健康保險附約",
  "YSS2": "寶術安健康保險附約(110)",
  "FSR": "愛馨守護健康保險附約",
  "CR2C": "新一年定期癌症健康保險附約(109)",
  "DDNR2": "新一年定期重大疾病健康保險附約（乙型）(109)",
  "WPD1": "新安心豁免保險費健康保險附約",
  "WPS1": "新安逸豁免保險費健康保險附約",
  "NADR": "新意外傷害保險附約",
  "NAHR": "新意外傷害醫療保險附約(住院日額型)",
  "NAMRA": "新意外傷害醫療保險附約(限額實支實付型)(113)",
  "YHNR": "日日安健康保險附約",
  "YSTR": "術術安健康保險附約",
  "WPTD": "要保人豁免保險費健康保險附約",
  "MBR": "重大燒燙傷傷害醫療保險附約",
  "WPR": "重大疾病及二至六級失能豁免保險費附約",
  "FIR": "骨力強傷害醫療保險附約",
};
const olderMain = {"LTC": "扶力多長期照顧定期健康保險"};
const olderRiders = {
  "YSR1": "一年定期手術醫療健康保險附約",
  "YHR1": "一年定期住院醫療日額健康保險附約",
  "YHB2": "享健康健康保險附約(110)",
};

const occupationCodes = {'NADR', 'NAHR', 'NAMRA', 'FIR', 'MBR'};
bool byJob(String name) => occupationCodes.any(
  (c) => name == agencyRiders[c] || name.toUpperCase() == c,
);
String hintFor(String code) {
  if (code == 'FIR') return '核對年齡與職業類別';
  if (occupationCodes.contains(code)) return '核對職業類別';
  return '請核對商品版本及計費方式';
}

TextEditingController control(Map r, String key) =>
    r[key] as TextEditingController;
String val(Map r, String key) => control(r, key).text.trim();
void initPricing(Map<String, dynamic> r, Map? saved, String date) {
  final spec = saved ?? const {};
  r['book']=spec['mode']=='book';
  r['exclude']=spec['exclude']==true;
  r['auto'] = saved != null && spec['mode']!='manual' && r['book']!=true;
  r['sex'] = spec['sex'] ?? '不分性別';
  r['jobFixed'] = saved != null && spec['mode']!='manual';
  r['job'] = spec['job'] ?? 0;
  for (final key in ['version', 'start', 'age', 'unit', 'rates']) {
    r[key] = TextEditingController(
      text: spec[key]?.toString() ?? (key == 'start' ? date : ''),
    );
  }
  r['validatedFor'] = saved == null || r['book']==true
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

Future<String?> chooseAgency(BuildContext context, {required bool main}) async {
  String q = '';
  bool older = false;
  final current = main ? agencyMain : agencyRiders;
  final history = main ? olderMain : olderRiders;
  return showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) {
        final entries = (older ? history : current).entries
            .where(
              (e) =>
                  e.key.toLowerCase().contains(q) ||
                  e.value.toLowerCase().contains(q),
            )
            .toList();
        return FractionallySizedBox(
          heightFactor: .92,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              10,
              16,
              MediaQuery.of(ctx).viewInsets.bottom + 8,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        main ? '安聯主約' : '安聯附約',
                        style: const TextStyle(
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
                    hintText: '搜尋名稱或商品代碼',
                  ),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      selected: !older,
                      onSelected: (_) => refresh(() => older = false),
                      label: Text('115.11 版 · ${current.length}'),
                    ),
                    ChoiceChip(
                      selected: older,
                      onSelected: (_) => refresh(() => older = true),
                      label: Text('補登舊單 · ${history.length}'),
                    ),
                  ],
                ),
                if (older) const Text('補登歷史保單，請核對保單上的名稱及代碼'),
                Expanded(
                  child: entries.isEmpty
                      ? const Center(child: Text('此清單查無商品'))
                      : ListView.builder(
                          key: ValueKey((older, q)),
                          itemCount: entries.length,
                          itemBuilder: (_, i) {
                            final e = entries[i];
                            return ListTile(
                              title: Text(e.value),
                              subtitle: Text(
                                main ? e.key : '${e.key}  ·  ${hintFor(e.key)}',
                              ),
                              onTap: () => Navigator.pop(ctx, e.value),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

Future<void> chooseRider(
  BuildContext context,
  Map r,
  StateSetter redraw,
  int policyJob,
) async {
  final selected = await chooseAgency(context, main: false);
  if (selected != null && context.mounted && val(r, 'name') != selected)
    redraw(() {
      control(r, 'name').text = selected;
      r['book']=true;
      r['auto']=false;
      r['exclude']=false;
      r['jobFixed'] = false;
      r['job'] = byJob(selected) ? policyJob : 0;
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
            key: ValueKey(r['job']),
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
              if (v != null)
                redraw(() {
                  r['job'] = v;
                  r['jobFixed'] = true;
                });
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
  var c = numOf(row['coverage_amount']);
  final spec = row['pricing_spec'];
  final result = spec is Map && spec['mode']!='manual' ? quoteRider(spec, c) : null;
  if(spec is Map && spec['bases'] is List){
    final d=rateDate(spec['start'])!,today=taiwanToday();
    int y=today.year-d.year;
    if(today.isBefore(anniversary(d,y)))y--;
    if(y>=0 && y<spec['bases'].length)c=moneyInput(spec['bases'][y])??c;
  }
  final price = result?.price ?? amountOf(row);
  final state = result == null
      ? '手動'
      : result.price == null
      ? '費率待確認，沿用上次儲存值'
      : '試算 · ${result.label}';
  final title=spec is Map && spec['bases'] is List?'豁免基礎':'保額／份數';
  return "${row['name']}\n$title ${moneyText(c)}  ·  ${frequencyOf(row)} $currency ${moneyText(price)}\n$state";
}
