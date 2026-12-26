import '../lib/core/contact_index.dart';

void check(bool condition, String name) {
  if (!condition) throw StateError(name);
}

// Pure Dart smoke test for the three contact lists.
void main() {
  final today = DateTime(2026, 12, 18);
  final limits = [30, 40, 15, 25, 15, 25];
  final data = <ContactRow>[
    {
      'id': '1',
      'name': 'A',
      'phone': '0912-345-678',
      'created_at': '2026-12-16',
    },
    {
      'id': '2',
      'name': 'B',
      'phone': '+886 912345678',
      'created_at': '2026-12-10',
    },
    {'id': '3', 'name': 'C', 'created_at': '2026-12-09'},
    {'id': '4', 'name': 'D', 'status': '已轉客戶', 'created_at': '2026-12-08'},
  ];
  final logs = {
    '1': DateTime(2026, 12, 3),
    '2': DateTime(2026, 12, 2),
    '3': DateTime(2026, 11, 22),
  };
  final list = ContactIndex(1);
  final matches = list.search(data, logs, limits, '', now: today);
  check(matches.map((r) => r['name']).join() == 'CBA', 'order and conversions');
  check(list.counts.join() == '111', 'boundary counts');
  check(
    list.sameNumber('0912345678', '1').single['id'] == '2',
    'same phone, different person',
  );
  check(list.sameNumber('', null).isEmpty, 'empty phone');
  check(
    list.search(data, logs, limits, '0912 345 678', now: today).length == 2,
    'phone search',
  );
  list.selected = 0;
  check(
    list.search(data, logs, limits, '', now: today).single['name'] == 'C',
    'light filter',
  );
  check(
    list.search(data, logs, [30, 40, 12, 15, 10, 20], '', now: today).length ==
        2,
    'settings reload',
  );
  check(
    list
            .search(
              data,
              logs,
              limits,
              '',
              now: today.add(const Duration(days: 14)),
            )
            .length ==
        3,
    'date rollover',
  );
  final closed = ContactIndex(0), recruit = ContactIndex(2);
  check(
    closed.search(data, {}, limits, '', now: today).first == data.last,
    'oldest follow-up first within the same band',
  );
  check(closed.note(data.first) == '2 天前成交', 'do not invent a contact');
  final listByLight = closed.search(data, {
    '1': DateTime(2026, 11, 17),
    '2': DateTime(2026, 11, 18),
    '3': DateTime(2026, 11, 7),
    '4': DateTime(2026, 11, 8),
  }, limits, '', now: today);
  check(listByLight.map(closed.light).join() == '0112', '41, 40, 31 and 30 days');
  check(listByLight.map((r) => r['name']).join() == 'CDAB', 'light then oldest contact');
  check(
    recruit.search(data, {}, limits, '', now: today).first == data.last,
    'oldest recruit',
  );
  check(recruit.note(data.last).isEmpty, 'hide recruit creation date');
  for (final group in [1, 2]) {
    final index = ContactIndex(group);
    final rows = <ContactRow>[
      {'id': 'new', 'created_at': '2026-12-18'},
      {'id': 'old', 'created_at': '2026-10-16'},
    ];
    final result = index.search(rows, {}, limits, '', now: today);
    check(result.every((r) => index.note(r).isEmpty), 'hide creation age');
    check(result.map(index.light).join() == '02', 'retain follow-up lights');
    index.search(rows, {'old': today, 'new': logs['1']!}, limits, '', now: today);
    check(index.note(rows.last).isEmpty, 'hide same-day contact');
    check(index.note(rows.first).isEmpty, 'hide earlier contact');
    check(index.light(rows.last) == 2, 'today still resets the red light');
  }
  check(
    recruit.search(data, logs, limits, 'A', now: today).single == data.first &&
        recruit.note(data.first).isEmpty && recruit.light(data.first) == 2,
    'log refresh',
  );
}
