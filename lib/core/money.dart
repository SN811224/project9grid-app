import 'package:intl/intl.dart';

double? moneyInput(dynamic x) {
  final raw = (x ?? '').toString().trim().replaceAll('，', ',');
  if (!RegExp(r'^(?:[0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)(?:\.[0-9]+)?$')
      .hasMatch(raw))
    return null;
  final value = double.tryParse(raw.replaceAll(',', ''));
  return value != null && value.isFinite ? value : null;
}

double numOf(dynamic x) => moneyInput(x) ?? 0;
String moneyText(num n) => NumberFormat('#,##0.##', 'en_US').format(n);
String frequencyOf(Map row) =>
    (row['payment_frequency'] ?? row['payment_method'] ?? '年繳').toString();
int multiplier(String f) =>
    const {'半年繳': 2, '季繳': 4, '月繳': 12, '躉繳': 0}[f] ?? 1;
double cents(double x) => (x * 100).round() / 100;
Map<String, dynamic> premiumValues(
  double amount,
  String f,
  String currency,
  double rate,
) {
  final n = multiplier(f);
  return {
    'currency_code': currency,
    'exchange_rate': rate,
    'premium_amount': amount,
    'premium_twd': cents(amount * rate),
    'annual_premium': cents(amount * n),
    'annual_premium_twd': cents(amount * rate * n),
    'lump_sum_twd': n == 0 ? cents(amount * rate) : 0.0,
  };
}

double amountOf(Map row) {
  final n = multiplier(frequencyOf(row));
  return moneyInput(row['premium_amount']) ??
      (numOf(row['annual_premium']) / (n == 0 ? 1 : n));
}

double twdOf(Map row, {Map? parent}) {
  final policy = parent ?? row;
  final currency = policy['currency_code'] ?? 'TWD';
  final rate = currency == 'TWD' ? 1.0 : numOf(policy['exchange_rate']);
  final n = multiplier(frequencyOf(row));
  if (rate > 0 &&
      (row['premium_amount'] != null || row['annual_premium'] != null)) {
    return cents(
      (currentRider(row) ?? amountOf(row)) * rate * (n == 0 ? 1 : n),
    );
  }
  return numOf(row[n == 0 ? 'lump_sum_twd' : 'annual_premium_twd']);
}

(double, double) totals(
  Iterable<Map<String, dynamic>> policies,
  Iterable<Map<String, dynamic>> riders,
) {
  final byId = <String, Map<String, dynamic>>{};
  double annual = 0, lump = 0;
  void add(Map row, Map parent) {
    final value = twdOf(row, parent: parent);
    if (frequencyOf(row) == '躉繳') {
      lump += value;
    } else {
      annual += value;
    }
  }

  for (final p in policies) {
    if (p['insurer'] != null && !p['insurer'].toString().contains('安聯'))
      continue;
    if (!['有效', ''].contains((p['policy_status'] ?? '').toString().trim()))
      continue;
    byId[p['id'].toString()] = p;
    add(p, p);
  }
  for (final r in riders) {
    final p = byId[r['policy_id']];
    if (p != null) add(r, p);
  }
  return (cents(annual), cents(lump));
}

// One verified table per product/version, currency, sex and payment frequency.
// Rows: first age, last age, occupation (0 = independent), price per unit.
DateTime? rateDate(dynamic value) {
  final raw = (value ?? '')
      .toString()
      .trim()
      .replaceAll('/', '-')
      .replaceAll('.', '-');
  if (!RegExp(r'^\d{4}-\d{1,2}-\d{1,2}$').hasMatch(raw)) return null;
  final parts = raw.split('-').map(int.parse).toList();
  final d = DateTime.utc(parts[0], parts[1], parts[2]);
  return d.year == parts[0] && d.month == parts[1] && d.day == parts[2]
      ? d
      : null;
}

DateTime taiwanToday() {
  final t = DateTime.now().toUtc().add(const Duration(hours: 8));
  return DateTime.utc(t.year, t.month, t.day);
}

DateTime anniversary(DateTime start, int years) {
  final y = start.year + years;
  final end = DateTime.utc(y, start.month + 1, 0).day;
  return DateTime.utc(y, start.month, start.day > end ? end : start.day);
}

class RateResult {
  final double? price;
  final String label;
  const RateResult(this.price, this.label);
}

RateResult quoteRider(Map spec, double coverage, {DateTime? at}) {
  final date = at ?? taiwanToday();
  final start = rateDate(spec['start']);
  final end = rateDate(spec['end']);
  if (spec['mode'] == 'book' && start != null) {
    if (date.isBefore(start)) return const RateResult(0, '尚未生效');
    if (end != null && !date.isBefore(end)) return const RateResult(0, '已到期');
    var years = date.year - start.year;
    if (date.isBefore(anniversary(start, years))) years--;
    final list = spec['prices'] as List;
    final value = years < list.length ? moneyInput(list[years]) : null;
    final job = spec['job'];
    final code = spec['code'];
    final tag = spec['estimate'] == true
        ? '案例推估'
        : const {'DDNR2', 'DDAR3'}.contains(code) && years > 0
        ? '同表續期估算'
        : '費率庫';
    final age =
        (spec['age'] ?? 0) +
        (const {'WPTD', 'WPR', 'TLR'}.contains(code) ? 0 : years);
    return RateResult(
      value,
      '$tag · 計費 $age 歲 · 第 ${years + 1} 年${job == 0 ? "" : " · 第 $job 類"}',
    );
  }
  final unit = numOf(spec['unit']);
  final initial = int.tryParse('${spec['age']}');
  final job = int.tryParse('${spec['job']}') ?? 0;
  if (start == null ||
      initial == null ||
      initial < 0 ||
      initial > 120 ||
      unit <= 0 ||
      coverage <= 0) {
    return const RateResult(null, '請核對生效日、投保年齡、保額和費率單位');
  }
  if (date.isBefore(start)) return const RateResult(0, '尚未生效');
  if (end != null && !date.isBefore(end)) return const RateResult(0, '已到期');
  int elapsed = date.year - start.year;
  if (date.isBefore(anniversary(start, elapsed))) elapsed--;
  final age = initial + elapsed;
  final label = '$age 歲${job == 0 ? '' : ' · 職業第 $job 類'}';
  final rows = spec['bands'];
  if (rows is! List) return RateResult(null, '$label · 缺費率');
  final matches = rows
      .where(
        (r) =>
            r is List &&
            r.length == 4 &&
            r[2] == job &&
            age >= r[0] &&
            age <= r[1],
      )
      .toList();
  if (matches.length != 1) return RateResult(null, '$label · 費率待確認');
  final per = moneyInput(matches.single[3]);
  if (per == null) return RateResult(null, '$label · 費率無效');
  return RateResult(cents(coverage / unit * per), label);
}

double? currentRider(Map row) {
  final spec = row['pricing_spec'];
  if (spec is! Map) return null;
  if (spec['mode']=='manual')return amountOf(row);
  return quoteRider(spec, numOf(row['coverage_amount'])).price;
}

bool needsRate(Map row) =>
    row['pricing_spec'] is Map && currentRider(row) == null;
