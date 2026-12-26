typedef ContactRow = Map<String, dynamic>;

String phoneKey(String raw) {
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('8869') && digits.length == 12)
    return '0${digits.substring(3)}';
  return digits;
}

class _Entry {
  final ContactRow row;
  final String words, phone, note;
  final int light, priority, closed, updated;
  const _Entry(
    this.row,
    this.words,
    this.phone,
    this.note,
    this.light,
    this.priority,
    this.closed,
    this.updated,
  );
}

// Kept only in the current tab. Rebuild on new data, a new day or changed thresholds.
class ContactIndex {
  final int group;
  ContactIndex(this.group);
  int? selected;
  List<ContactRow>? _source;
  Map<String, DateTime>? _logs;
  DateTime? _day;
  int? _green, _yellow;
  final _entries = <_Entry>[];
  final _byRow = Map<ContactRow, _Entry>.identity();
  final _byPhone = <String, List<ContactRow>>{};
  final counts = [0, 0, 0];
  int light(ContactRow r) => _byRow[r]!.light;
  String note(ContactRow r) => _byRow[r]!.note;
  List<ContactRow> sameNumber(String raw, Object? id) {
    final number = phoneKey(raw);
    if (number.length < 8) return const [];
    return (_byPhone[number] ?? const <ContactRow>[])
        .where((r) => r['id'] != id)
        .toList();
  }

  List<ContactRow> search(
    List<ContactRow> rows,
    Map<String, DateTime> logs,
    List<int> limits,
    String query, {
    DateTime? now,
  }) {
    final t = now ?? DateTime.now();
    final day = DateTime.utc(t.year, t.month, t.day);
    final green = limits[2 * group], yellow = limits[2 * group + 1];
    if (!identical(rows, _source) ||
        !identical(logs, _logs) ||
        day != _day ||
        green != _green ||
        yellow != _yellow) {
      _entries.clear();
      _byPhone.clear();
      _byRow.clear();
      for (final r in rows) {
        if (group == 1 && r['status'] == '已轉客戶') continue;
        final last = logs['${r['id']}'];
        final initial = DateTime.tryParse(
          '${group == 0 ? r['closed_date'] ?? r['created_at'] : r['created_at']}',
        );
        final updated = last ?? initial;
        final days = updated == null
            ? null
            : day
                  .difference(
                    DateTime.utc(updated.year, updated.month, updated.day),
                  )
                  .inDays;
        final light = days == null || days > yellow
            ? 0
            : days > green
            ? 1
            : 2;
        // Without a log, prospects and recruits still use age for lights and sorting.
        final action = last != null ? '聯絡' : '成交';
        final note = last == null && group != 0
            ? ''
            : days == null
            ? '尚無聯絡紀錄'
            : days < 0
            ? '請確認日期'
            : days == 0
            ? '今天$action'
            : '$days 天前$action';
        final phone = phoneKey('${r['phone'] ?? ''}');
        if (phone.length >= 8) (_byPhone[phone] ??= []).add(r);
        final words = [
          r['name'],
          r['phone'],
          r['occupation'],
          r['company'],
          r['referred_by_name'],
          r['line_id'],
          if (group == 1) r['notes'],
        ].whereType<Object>().join(' ').toLowerCase();
        final entry = _Entry(
          r,
          words,
          phone,
          note,
          light,
          group == 1 ? int.tryParse('${r['priority']}') ?? 0 : 0,
          group == 0 ? initial?.millisecondsSinceEpoch ?? 0 : 0,
          updated?.millisecondsSinceEpoch ?? 0,
        );
        _entries.add(entry);
        _byRow[r] = entry;
      }
      _entries.sort((a, b) {
        final priority = b.priority.compareTo(a.priority);
        if (priority != 0) return priority;
        final light = a.light.compareTo(b.light);
        if (light != 0) return light;
        final age = a.updated.compareTo(b.updated);
        if (age != 0) return age;
        return b.closed.compareTo(a.closed);
      });
      _source = rows;
      _logs = logs;
      _day = day;
      _green = green;
      _yellow = yellow;
    }
    counts.fillRange(0, 3, 0);
    final k = query.toLowerCase().trim();
    final digits = k.isNotEmpty && RegExp(r'^[+0-9() .-]+$').hasMatch(k)
        ? phoneKey(k)
        : '';
    final visible = <ContactRow>[];
    for (final e in _entries) {
      if (k.isNotEmpty &&
          !e.words.contains(k) &&
          !(digits.isNotEmpty && e.phone.contains(digits)))
        continue;
      counts[e.light]++;
      if (selected == null || selected == e.light) visible.add(e.row);
    }
    return visible;
  }
}
