import 'package:flutter/material.dart';

import 'rider_pricing.dart';
import 'premium_engine.dart';
import '../../core/money.dart';
import '../../core/data/repo.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/preferences.dart';

String itemCode(String name) {
  for (final e in {...agencyRiders, ...olderRiders}.entries) {
    if (name == e.value || name.toUpperCase() == e.key) return e.key;
  }
  return '';
}

String netText(Map p, List<Map<String, dynamic>> rows) {
  final profile = p['quote_profile'];
  if (profile is! Map || numOf(profile['discount']) == 0) return '';
  final discount = numOf(profile['discount']);
  final main = amountOf(p);
  final n = multiplier(frequencyOf(p));
  double regular = 0, lump = 0;
  double net(double a) => roundedPremium(a * (1 - discount / 100));
  final v = profile['discountMain'] == true ? net(main) : main;
  if (n == 0) {
    lump = v;
  } else {
    regular = v * n;
  }
  for (final r in rows) {
    final f = multiplier(frequencyOf(r));
    final amount = net(currentRider(r) ?? amountOf(r));
    if (f == 0) {
      lump += amount;
    } else {
      regular += amount * f;
    }
  }
  return '折讓 ${moneyText(discount)}% 後估算（${p["currency_code"]}）\n年繳換算 ${moneyText(regular)} · 躉繳 ${moneyText(lump)}';
}

class QuoteInput {
  final Map customer;
  final Map? policy;
  final Repo repo;
  late final Map old = policy?['quote_profile'] ?? {};
  late bool same = old['same'] ?? true;
  late String insuredSex = old['insuredSex'] ?? customer['rating_sex'] ?? '';
  late String ownerSex = old['ownerSex'] ?? '';
  late final insuredBirth = TextEditingController(
    text: old['insuredBirth'] ?? customer['birthday']?.toString() ?? '',
  );
  late final ownerBirth = TextEditingController(text: old['ownerBirth'] ?? '');
  late final ownerName = TextEditingController(text: old['ownerName'] ?? '');
  late final insuredName = TextEditingController(
    text:
        old['insuredName'] ?? policy?['insured_name'] ?? customer['name'] ?? '',
  );
  late final annualBase = TextEditingController(text: old['annualBase'] ?? '');
  late final discount = TextEditingController(text: old['discount'] ?? '');
  late bool discountMain = old['discountMain'] ?? false;
  bool get dirty =>
      !same ||
      discount.text.isNotEmpty ||
      annualBase.text.isNotEmpty ||
      insuredName.text != customer['name'] ||
      insuredSex != (customer['rating_sex'] ?? '') ||
      insuredBirth.text != (customer['birthday'] ?? '');
  final cache = <String, Map>{};
  QuoteInput(this.customer, this.policy, this.repo);
  Map<String, dynamic> values() => {
    'insuredName': insuredName.text.trim(),
    'insuredBirth': insuredBirth.text.trim(),
    'insuredSex': insuredSex,
    'same': same,
    'ownerName': same ? insuredName.text.trim() : ownerName.text.trim(),
    'ownerBirth': same ? insuredBirth.text.trim() : ownerBirth.text.trim(),
    'ownerSex': same ? insuredSex : ownerSex,
    'annualBase': annualBase.text.trim(),
    'discount': discount.text.trim(),
    'discountMain': discountMain,
  };
  Widget panel(StateSetter redraw, String freq) {
    Widget sex(String label, String v, ValueChanged<String> change) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<String>(
        key: ValueKey(label + v),
        initialValue: v,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: [
          for (final x in ['', '男', '女'])
            DropdownMenuItem(value: x, child: Text(x.isEmpty ? '未設定' : x)),
        ],
        onChanged: (x) => redraw(() => change(x ?? '')),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '被保險人與要保人',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        const SizedBox(height: 12),
        field(insuredName, '被保險人'),
        field(insuredBirth, '生日（民國或西元，例 81-12-24）'),
        sex('被保險人性別', insuredSex, (x) => insuredSex = x),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('要保人與被保險人相同'),
          value: same,
          onChanged: (v) => redraw(() => same = v),
        ),
        if (!same) ...[
          field(ownerName, '要保人'),
          field(ownerBirth, '要保人生日'),
          sex('要保人性別', ownerSex, (x) => ownerSex = x),
        ],
        if (!['年繳', '躉繳'].contains(freq))
          field(
            annualBase,
            '主約年繳基準保費（豁免試算用）',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
        field(
          discount,
          '保費折讓 %（留空不折讓）',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('主約也適用折讓'),
          subtitle: const Text('投資型主約通常留空，請以建議書為準'),
          value: discountMain,
          onChanged: (v) => redraw(() => discountMain = v == true),
        ),
      ],
    );
  }

  Widget mode(Map r, StateSetter redraw) {
    final c = itemCode(val(r, 'name'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('使用我的費率庫'),
          value: r['book'] == true,
          onChanged: (v) => redraw(() {
            r['book'] = v;
            r['auto'] = false;
          }),
        ),
        if (r['book'] == true) ...[
          if (c.isEmpty) const Text('請從選單選擇商品'),
          if (jobRated.contains(c))
            DropdownButtonFormField<int>(
              initialValue: r['job'],
              key: ValueKey(r['job']),
              decoration: const InputDecoration(labelText: '核定職業類別'),
              items: [
                for (int j = 0; j <= 6; j++)
                  DropdownMenuItem(
                    value: j,
                    child: Text(j == 0 ? '請選擇' : '第 $j 類'),
                  ),
              ],
              onChanged: (v) => redraw(() {
                r['job'] = v ?? 0;
                r['jobFixed'] = true;
              }),
            ),
          if (waivers.contains(c))
            Text(
              '${const {"WPD1", "WPTD"}.contains(c) ? "依要保人" : "依被保險人"}計費，依折讓前主約與適用附約加總。',
            ),
          if (inferred.contains(c))
            const Text(
              '僅有 20 年期部分年齡的建議書推估值，非正式費率。無對應值請關閉此開關，改填保費。',
              style: TextStyle(color: Color(0xff964800)),
            ),
          if (['DDAR3', 'DDNR2'].contains(c)) const Text('續期暫依同一張逐歲表估算。'),
          const SizedBox(height: 10),
        ],
        if (!waivers.contains(c))
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('不計入豁免基礎'),
            value: r['exclude'] == true,
            onChanged: (v) => redraw(() => r['exclude'] = v == true),
          ),
      ],
    );
  }

  Future<List<Map<String, dynamic>?>> generate(
    List<Map<String, dynamic>> forms,
    String currency,
    String frequency,
    double amount,
    String effective,
  ) async {
    if (discount.text.trim().isNotEmpty &&
        (moneyInput(discount.text) == null || numOf(discount.text) > 100))
      throw const FormatException('折讓請輸入 0 至 100');
    final out = List<Map<String, dynamic>?>.filled(forms.length, null);
    final req = <String>{};
    final lines = <Map<String, dynamic>>[];
    for (int i = 0; i < forms.length; i++) {
      final r = forms[i];
      final code = itemCode(val(r, 'name'));
      final use = r['book'] == true;
      final end = rateDate(val(r, 'maturity'));
      if (use && val(r, 'maturity').isNotEmpty && end == null)
        throw FormatException('附約 ${i + 1} 滿期日格式不正確');
      if (use) {
        if (code.isEmpty) throw FormatException('附約 ${i + 1} 請選擇商品或改用手動輸入');
        req.add(code);
      } else if (r['auto'] == true) {
        out[i] = makeSpec(r, currency);
      }
      lines.add({
        'code': code,
        'use': use,
        'term': val(r, 'paymentTerm'),
        'end': end,
        'freq': r['frequency'],
        'job': r['job'],
        'cover': val(r, 'coverage'),
        'manual': val(r, 'premium'),
        'spec': out[i],
        'exclude': r['exclude'] == true,
      });
    }
    if (req.isEmpty) return out;
    final start = policyDate(effective);
    if (start == null) throw const FormatException('請先填寫主約生效日');
    final missing = req.difference(cache.keys.toSet());
    final user = repo.uid;
    final normal = missing.difference(inferred);
    if (normal.isNotEmpty) {
      final data = await repo.client
          .from('agency_rate_books')
          .select('code,snapshot,sheets')
          .eq('owner_id', user)
          .inFilter('code', normal.toList())
          .order('snapshot', ascending: false);
      for (final b in data) {
        cache.putIfAbsent(b['code'], () => b);
      }
    }
    if (missing.intersection(inferred).isNotEmpty) {
      final data = await repo.client
          .from('waiver_estimates')
          .select('code,age,sex,term,per_10000')
          .eq('owner_id', user);
      for (final c in inferred) {
        cache[c] = {'examples': data};
      }
    }
    final auto = schedules(
      start: start,
      profile: values(),
      mainFreq: frequency,
      main: amount,
      lines: lines,
      books: cache,
      currency: currency,
    );
    for (int i = 0; i < out.length; i++) {
      out[i] ??= auto[i];
    }
    return out;
  }
}
