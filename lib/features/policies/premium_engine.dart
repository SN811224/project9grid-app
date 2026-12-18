import '../../core/money.dart';

const waivers = {'WPTD', 'WPR', 'WPD1', 'WPS1'};
const inferred = {'WPD1', 'WPS1'};
const jobRated = {'NADR', 'NAHR', 'NAMRA', 'FIR', 'MBR'};
const termRated = {'WPTD', 'WPR', 'WPD1', 'WPS1', 'TLR'};

DateTime? policyDate(String input) {
  final s = input.trim().replaceAll('/', '-').replaceAll('.', '-');
  final m = RegExp(r'^(\d{1,4})-(\d{1,2})-(\d{1,2})$').firstMatch(s);
  if (m == null) return null;
  final y = int.parse(m[1]!);
  if (y == 0 ||
      y > 2200 ||
      (m[1]!.length == 4 && y < 1800) ||
      (m[1]!.length < 4 && y > 200))
    return null;
  return rateDate('${m[1]!.length < 4 ? y + 1911 : y}-${m[2]}-${m[3]}');
}

int issueAge(String dob, DateTime issue) {
  final birth = policyDate(dob);
  if (birth == null || birth.isAfter(issue))
    throw const FormatException('請核對生日及生效日');
  int y = issue.year - birth.year;
  if (anniversary(birth, y).isAfter(issue)) y--;
  final birthday = anniversary(birth, y);
  final last = DateTime.utc(birthday.year, birthday.month + 7, 0).day;
  final half = DateTime.utc(
    birthday.year,
    birthday.month + 6,
    birthday.day > last ? last : birthday.day,
  );
  return y + (issue.isAfter(half) ? 1 : 0);
}

int elapsedYears(DateTime start, DateTime at) {
  int n = at.year - start.year;
  return n - (anniversary(start, n).isAfter(at) ? 1 : 0);
}

double roundedPremium(num x) => (x + 1e-8).roundToDouble();
double periodAmount(double annual, String freq) {
  final factor = const {'年繳': 1.0, '半年繳': .520, '季繳': .262, '月繳': .088}[freq];
  if (factor == null) throw const FormatException('躉繳附約請改用手動保費');
  return roundedPremium(annual * factor);
}

double fromBook(
  Map book,
  String code,
  int age,
  String sex,
  int job,
  int term,
  double cover,
  bool renewal,
) {
  if (cover <= 0) throw const FormatException('請填寫保額（元）');
  if (jobRated.contains(code) && !(job >= 1 && job <= 6))
    throw const FormatException('請選擇核定職等');
  if (!jobRated.contains(code)) job = 0;
  if (!['NAMRA', 'NADR', 'NAHR', 'MBR'].contains(code) &&
      !['男', '女'].contains(sex))
    throw const FormatException('請選擇計費性別');
  if (code == 'FSR' && sex != '女') throw const FormatException('此表只列女性');
  if (inferred.contains(code)) {
    for (final e in book['examples'] as List) {
      if (e['age'] == age &&
          e['term'] == term &&
          e['sex'] == sex &&
          e['code'] == code) {
        return roundedPremium(cover * numOf(e['per_10000']) / 10000);
      }
    }
    throw FormatException('$age 歲無相符的豁免案例，請改用手動保費');
  }
  final options = (book['sheets'] as List)
      .where((s) => s['term'] == term && s['job'] == job)
      .toList();
  if (options.isEmpty) throw const FormatException('尚無對應年期或職等');
  final matches = options.where((s) => s['label'] == '續期保費').toList();
  final normal = options.where((s) => s['label'] != '續期保費').toList();
  final selected = renewal && matches.isNotEmpty ? matches : normal;
  if (selected.length != 1) throw const FormatException('未找到唯一適用費率');
  final sheet = selected.single;
  final key = code == 'NAMRA' ? cover : age;
  final rows = (sheet['rows'] as List).where((r) => r[0] == key);
  if (rows.length != 1)
    throw FormatException(
      code == 'NAMRA' ? '限額須為 3～15 萬元，每級 1 萬元' : '缺 $age 歲的適用費率',
    );
  final v = moneyInput(rows.single[code == 'NAMRA' || sex != '女' ? 1 : 2]);
  if (v == null) throw const FormatException('此條件沒有費率');
  if (code == 'NAMRA') return v;
  final unit = numOf(sheet['unit']);
  if (unit <= 0) throw const FormatException('請核對費率單位');
  return roundedPremium(cover * v / unit);
}

// One schedule per rider. Only the selected contract's amounts are persisted.
List<Map<String, dynamic>?> schedules({
  required DateTime start,
  required Map profile,
  required String mainFreq,
  required double main,
  required List<Map<String, dynamic>> lines,
  required Map books,
  required String currency,
  DateTime? date,
}) {
  final today = date ?? taiwanToday();
  final current = elapsedYears(start, today);
  if (current < 0) throw const FormatException('尚未生效，請先以手動方式建檔');
  if (currency != 'TWD') throw const FormatException('費率庫試算限台幣，外幣請手動輸入');
  final out = List<Map<String, dynamic>?>.filled(lines.length, null);
  final w = lines.where((l) => waivers.contains(l['code'])).length;
  final order = List.generate(lines.length, (i) => i)
    ..sort(
      (a, b) =>
          (waivers.contains(lines[a]['code']) ? 1 : 0) -
          (waivers.contains(lines[b]['code']) ? 1 : 0),
    );
  final bases = List<double?>.filled(
    121,
    mainFreq == '躉繳'
        ? 0.0
        : (mainFreq != '年繳' && numOf(profile['annualBase']) > 0
              ? numOf(profile['annualBase'])
              : main * multiplier(mainFreq)),
  );
  for (final i in order) {
    final l = lines[i];
    final String code = l['code'], freq = l['freq'];
    final waiver = waivers.contains(code);
    final end = l['end'] as DateTime?;
    if (l['use'] != true) {
      if (!waiver && freq != '躉繳' && l['exclude'] != true) {
        for (int yr = 0; yr < bases.length; yr++) {
          final at = anniversary(start, yr);
          if (end != null && !at.isBefore(end)) continue;
          final amt = l['spec'] == null
              ? moneyInput(l['manual'])
              : quoteRider(l['spec'], numOf(l['cover']), at: at).price;
          bases[yr] = amt == null || bases[yr] == null
              ? null
              : bases[yr]! + amt * multiplier(freq);
        }
      }
      continue;
    }
    try {
      if (code.isEmpty) throw const FormatException('請從選單選擇商品');
      if (waiver && w > 1) throw const FormatException('多筆豁免請分別核對，改用手動保費');
      if (waiver && mainFreq == '躉繳')
        throw const FormatException('躉繳主約的豁免請另行核對');
      if (waiver && mainFreq != '年繳' && numOf(profile['annualBase']) == 0)
        throw const FormatException('請輸入主約年繳基準保費');
      if (code == 'WPD1' && profile['same'] == true)
        throw const FormatException('新安心須分開填寫要保人與被保險人');
      if (code == 'WPS1' && profile['same'] != true)
        throw const FormatException('新安逸須為同一人');
      final term = termRated.contains(code)
          ? int.tryParse(
                  '${l['term']}'.replaceAll(RegExp(r'\s*年期?$'), '').trim(),
                ) ??
                0
          : 1;
      if (term <= 0) throw const FormatException('請填寫年期');
      final who =
          const {'WPD1', 'WPTD'}.contains(code) && profile['same'] == false
          ? 'owner'
          : 'insured';
      final sex = profile['${who}Sex'] as String;
      final age0 = issueAge(profile['${who}Birth'], start);
      final job = jobRated.contains(code) ? l['job'] as int : 0;
      final book = books[code];
      if (book == null) throw const FormatException('尚無費率，請手動輸入');
      final prices = <double?>[], covers = <double?>[];
      if (end != null && !end.isAfter(start))
        throw const FormatException('滿期日須晚於生效日');
      for (int yr = 0; yr < 121; yr++) {
        final at = anniversary(start, yr);
        final expired =
            (end != null && !at.isBefore(end)) ||
            (termRated.contains(code) && yr >= term);
        double? cover = waiver ? bases[yr] : moneyInput(l['cover']);
        double? price;
        try {
          if (expired) {
            price = 0;
          } else {
            if (cover == null) throw const FormatException('請先核對主約及其他附約金額');
            final lock = const {'TLR', 'WPR', 'WPTD'}.contains(code);
            final gross = fromBook(
              book,
              code,
              age0 + (lock ? 0 : yr),
              sex,
              job,
              term,
              cover,
              yr > 0,
            );
            price = periodAmount(gross, freq);
            if (!waiver && l['exclude'] != true && bases[yr] != null)
              bases[yr] = bases[yr]! + gross;
          }
        } on FormatException {
          if (yr == current) rethrow;
          if (!waiver && l['exclude'] != true) bases[yr] = null;
        }
        prices.add(price);
        if (waiver) covers.add(cover);
      }
      while (prices.isNotEmpty && prices.last == null) {
        prices.removeLast();
        if (waiver) covers.removeLast();
      }
      out[i] = {
        if (end != null) 'end': end.toIso8601String().split('T').first,
        'mode': 'book',
        'code': code,
        'start': start.toIso8601String().split('T').first,
        'age': age0,
        'job': job,
        'sex': sex,
        'term': term,
        'snapshot': book['snapshot'],
        'prices': prices,
        'exclude': l['exclude'] == true,
        'estimate': inferred.contains(code),
        if (waiver) 'bases': covers,
      };
    } on FormatException catch (e) {
      throw FormatException('附約 ${i + 1} $code · ${e.message}');
    }
  }
  return out;
}
