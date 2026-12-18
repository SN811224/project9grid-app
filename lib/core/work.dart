import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'data/repo.dart';
import 'preferences.dart';
import 'pending_dates.dart';

typedef WorkMap = Map<String, dynamic>;
const kinds = ['待辦', '拜訪', '經營追蹤', '增員面談', '送禮', '保單健診'];
DateTime _taipei() {
  final d = DateTime.now().toUtc().add(const Duration(hours: 8));
  return DateTime(d.year, d.month, d.day, d.hour, d.minute);
}

String _date(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
String _clock(DateTime d) => DateFormat('HH:mm').format(d);

String _storedTime(DateTime d, {bool dayOnly = false}) => DateTime.utc(
  d.year,
  d.month,
  d.day,
  (dayOnly ? 0 : d.hour) - 8,
  dayOnly ? 0 : d.minute,
).toIso8601String();

String _scheduleLabel(WorkMap item, DateTime start) {
  final day = DateFormat('yyyy/MM/dd');
  if (item['mode'] == 'day') return '${day.format(start)}  整天';
  final label = '${day.format(start)}  ${_clock(start)}';
  final end = DateTime.tryParse("${item['end']}");
  if (end == null) return label;
  final endDate = DateUtils.isSameDay(start, end) ? '' : '${day.format(end)} ';
  return '$label – $endDate${_clock(end)}';
}

void _message(BuildContext context, String text) {
  if (context.mounted)
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

class WorkHome extends StatefulWidget {
  const WorkHome({super.key});
  @override
  State<WorkHome> createState() => _WorkHomeState();
}

class _WorkHomeState extends State<WorkHome> with WidgetsBindingObserver {
  final repo = Repo();
  int? today, week;
  bool failed = false;
  int revision = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true)
      load();
  }

  Future<void> load() async {
    final version = ++revision;
    try {
      final d = await repo.client.rpc('crm_agenda', params: {'p_brief': true});
      if (mounted && version == revision)
        setState(() {
          failed = false;
          today = d['today'];
          week = d['week'];
        });
    } catch (_) {
      if (mounted && version == revision) setState(() => failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const Icon(Icons.event_available_rounded, color: teal),
      title: Text(
        today == null ? '今日工作' : '今日工作  ·  $today 件',
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text(
        failed
            ? '點開重新讀取'
            : week == null
            ? '待辦、預約與保單提醒'
            : '近 7 天到期 $week 件  ·  查看工作清單',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const WorkPage()),
        );
        if (mounted) load();
      },
    ),
  );
}

Future<bool> editTask(
  BuildContext context, {
  WorkMap? row,
  String? customer,
}) async {
  final repo = Repo();
  late List<WorkMap> people;
  try {
    people = await repo.client
        .from('customers')
        .select('id,name')
        .eq('user_id', repo.uid)
        .order('name');
  } catch (_) {
    _message(context, '無法讀取名單，請重試。');
    return false;
  }
  if (!context.mounted) return false;
  String? id = row?['customer'] ?? customer;
  if (!people.any((e) => e['id'] == id)) id = null;
  final calendarLabels = <String, String>{
    for (final person in people)
      if ((person['name'] ?? '').toString().trim().isNotEmpty)
        person['id'].toString():
            String.fromCharCode(person['name'].toString().trim().runes.first) +
            '○',
  };
  // The legacy database column named title stores private content.
  String content = row?['detail'] ?? '';
  String calendarTitle = row?['calendar_title'] ?? '';
  String kind = row?['kind'] ?? '待辦';
  var due =
      DateTime.tryParse('${row?['due']}') ??
      _taipei().add(const Duration(hours: 1));
  final originalDue = due;
  String mode = row?['mode'] ?? (row == null ? 'range' : 'point');
  final originalMode = mode;
  var end =
      DateTime.tryParse("${row?['end']}") ?? due.add(const Duration(hours: 1));
  final originalEnd = end;
  var pickedEnd = row?['end'] != null;
  bool saving = false;
  String? error;
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, redraw) {
        void changeTime(DateTime value, bool isEnd) {
          redraw(() {
            error = null;
            if (isEnd) {
              end = value;
              pickedEnd = true;
            } else {
              // Keep an explicitly chosen end time when moving to a different date.
              final shift = DateUtils.dateOnly(value)
                  .difference(DateUtils.dateOnly(due));
              end = pickedEnd
                  ? end.add(shift)
                  : value.add(const Duration(hours: 1));
              due = value;
            }
          });
        }

        Widget timeRow(String label, DateTime value, {bool isEnd = false}) {
          final dayOnly = mode == 'day';
          return Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  child: Text(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: () async {
                      FocusScope.of(ctx).unfocus();
                      final d = await showDatePicker(
                        context: ctx,
                        initialDate: value,
                        firstDate: DateTime(1900),
                        lastDate: DateTime(2200, 12, 31),
                        helpText: '選擇${label}日期',
                        cancelText: '取消',
                        confirmText: '確定',
                      );
                      if (d != null && ctx.mounted) {
                        changeTime(
                          DateTime(
                            d.year,
                            d.month,
                            d.day,
                            value.hour,
                            value.minute,
                          ),
                          isEnd,
                        );
                      }
                    },
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _date(value),
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
                  ),
                ),
                if (!dayOnly) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: () async {
                        FocusScope.of(ctx).unfocus();
                        final t = await showTimePicker(
                          context: ctx,
                          initialTime: TimeOfDay.fromDateTime(value),
                          helpText: '選擇${label}時間',
                          cancelText: '取消',
                          confirmText: '確定',
                          hourLabelText: '時',
                          minuteLabelText: '分',
                          builder: (context, child) => MediaQuery(
                            data: MediaQuery.of(context)
                                .copyWith(alwaysUse24HourFormat: true),
                            child: child!,
                          ),
                        );
                        if (t != null && ctx.mounted) {
                          changeTime(
                            DateTime(
                              value.year,
                              value.month,
                              value.day,
                              t.hour,
                              t.minute,
                            ),
                            isEnd,
                          );
                        }
                      },
                      child: Text(
                        _clock(value),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        }

        Future<void> save({bool cancel = false}) async {
          if (saving) return;
          final shared = calendarTitle.trim();
          if (shared.isEmpty && content.trim().isEmpty && !cancel) {
            redraw(() => error = '請至少填寫待辦標題或待辦內容');
            return;
          }
          if (!cancel && mode == 'range' && !end.isAfter(due)) {
            redraw(() => error = '結束時間要晚於開始時間。若跨日，請調整結束日期。');
            return;
          }
          if (cancel) {
            final yes = await showDialog<bool>(
              context: ctx,
              builder: (d) => AlertDialog(
                title: const Text('取消這筆待辦？'),
                content: const Text('此筆將從工作清單與訂閱移除。'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(d, false),
                    child: const Text('返回'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(d, true),
                    child: const Text('確定取消'),
                  ),
                ],
              ),
            );
            if (yes != true || !ctx.mounted) return;
          }
          redraw(() {
            saving = true;
            error = null;
          });
          try {
            final values = <String, dynamic>{
              'title': content.trim(),
              'calendar_title': shared.isEmpty ? null : shared,
              'work_kind': kind,
              'customer_id': id,
              if (row == null ||
                  due != originalDue ||
                  mode != originalMode ||
                  (mode == 'range' && end != originalEnd)) ...{
                'schedule_mode': mode,
                'due_at': _storedTime(due, dayOnly: mode == 'day'),
                'ends_at': mode == 'range' ? _storedTime(end) : null,
              },
            };
            if (row == null) {
              await repo.client.from('todos').insert({
                ...values,
                'user_id': repo.uid,
              });
            } else {
              await repo.client
                  .from('todos')
                  .update(cancel ? {'status': '已取消'} : values)
                  .eq('id', row['task'])
                  .eq('user_id', repo.uid)
                  .select('id')
                  .single();
            }
            if (ctx.mounted) Navigator.pop(ctx, true);
          } catch (_) {
            if (ctx.mounted)
              redraw(() {
                saving = false;
                error = '無法儲存，請檢查連線後重試。';
              });
          }
        }

        return PopScope(
          canPop: !saving,
          child: AbsorbPointer(
            absorbing: saving,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                18,
                14,
                18,
                MediaQuery.viewInsetsOf(ctx).bottom + 32,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          row == null ? '新增待辦或行程' : '編輯待辦或行程',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '關閉',
                        icon: const Icon(Icons.close),
                        onPressed: () async {
                          if (content.trim() != (row?['detail'] ?? '') ||
                              calendarTitle.trim() !=
                                  (row?['calendar_title'] ?? '') ||
                              kind != (row?['kind'] ?? '待辦') ||
                              id != (row?['customer'] ?? customer) ||
                              due != originalDue ||
                              mode != originalMode ||
                              (mode == 'range' && end != originalEnd)) {
                            final yes = await showDialog<bool>(
                              context: ctx,
                              builder: (d) => AlertDialog(
                                title: const Text('放棄未儲存的修改？'),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(d, false),
                                    child: const Text('繼續編輯'),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.pop(d, true),
                                    child: const Text('放棄'),
                                  ),
                                ],
                              ),
                            );
                            if (yes != true) return;
                          }
                          if (ctx.mounted) Navigator.pop(ctx, false);
                        },
                      ),
                    ],
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: kind,
                    items: [
                      for (final v in kinds)
                        DropdownMenuItem(value: v, child: Text(v)),
                    ],
                    onChanged: (v) => redraw(() => kind = v ?? kind),
                    decoration: const InputDecoration(labelText: '工作類別'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: id ?? '',
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '關聯客戶'),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('不指定客戶')),
                      for (final p in people)
                        DropdownMenuItem<String>(
                          value: p['id'],
                          child: Text(p['name'] ?? '未命名'),
                        ),
                    ],
                    onChanged: (v) => redraw(() => id = v == '' ? null : v),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: calendarTitle,
                    onChanged: (v) => calendarTitle = v,
                    maxLength: 80,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: '待辦標題',
                      floatingLabelBehavior: FloatingLabelBehavior.always,
                      hintText: [
                        kind,
                        if (calendarLabels.containsKey(id)) calendarLabels[id]!,
                      ].join(' '),
                      helperText: '會顯示在行事曆，請避免填入個資',
                      helperMaxLines: 2,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: content,
                    onChanged: (v) => content = v,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 120,
                    decoration: const InputDecoration(
                      labelText: '待辦內容',
                      floatingLabelBehavior: FloatingLabelBehavior.always,
                      hintText: '只在 App 內顯示',
                    ),
                  ),
                  const Text(
                    '行程時間（台灣）',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'range', label: Text('時段')),
                      ButtonSegment(value: 'day', label: Text('整天')),
                      ButtonSegment(value: 'point', label: Text('單次提醒')),
                    ],
                    selected: {mode},
                    onSelectionChanged: (values) => redraw(() {
                      mode = values.first;
                      error = null;
                    }),
                  ),
                  timeRow(
                    mode == 'range'
                        ? '開始'
                        : mode == 'day'
                        ? '整天'
                        : '提醒',
                    due,
                  ),
                  if (mode == 'range') timeRow('結束', end, isEnd: true),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      mode == 'range'
                          ? '可選不同日期，行事曆會顯示完整時段。'
                          : mode == 'day'
                          ? '只排這一天，依首頁設定的提醒時間通知一次。'
                          : '只在指定時間提醒一次，不設定結束時間。',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xff516777),
                      ),
                    ),
                  ),
                  if (error != null)
                    Text(error!, style: const TextStyle(color: Colors.red)),
                  FilledButton(
                    onPressed: () => save(),
                    child: Text(saving ? '儲存中…' : '儲存待辦'),
                  ),
                  if (row != null)
                    TextButton(
                      onPressed: () => save(cancel: true),
                      child: const Text('取消這筆待辦'),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
  return result == true;
}

class WorkPage extends StatefulWidget {
  const WorkPage({super.key});
  @override
  State<WorkPage> createState() => _WorkPageState();
}

class _WorkPageState extends State<WorkPage> {
  final repo = Repo();
  List<WorkMap> items = [];
  int revision = 0;
  bool loading = true, failed = false;
  String filter = '今日';
  final saving = <String>{};
  DateTime day = _taipei();
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final request = ++revision;
    try {
      final data = await repo.client.rpc('crm_agenda');
      if (!mounted || request != revision) return;
      setState(() {
        day = DateTime.parse(data['date']);
        items = (data['items'] as List).cast<WorkMap>();
        failed = false;
        loading = false;
      });
    } catch (_) {
      if (mounted && request == revision)
        setState(() {
          failed = true;
          loading = false;
        });
    }
  }

  Future<void> toggle(WorkMap e) async {
    final String key = e['key'];
    if (!saving.add(key)) return;
    setState(() {});
    final done = e['done'] != true;
    try {
      if (e['task'] != null) {
        await repo.client
            .from('todos')
            .update({
              'status': done ? '已完成' : '待處理',
              'completed_at': done
                  ? DateTime.now().toUtc().toIso8601String()
                  : null,
            })
            .eq('id', e['task'])
            .eq('user_id', repo.uid)
            .select('id')
            .single();
      } else if (done) {
        await repo.client.from('crm_work_done').insert({
          'occurrence': key,
          'user_id': repo.uid,
        });
      } else {
        await repo.client
            .from('crm_work_done')
            .delete()
            .eq('occurrence', key)
            .eq('user_id', repo.uid);
      }
      if (mounted)
        setState(() {
          for (final item in items) {
            if (item['key'] == key) item['done'] = done;
          }
        });
    } catch (_) {
      if (mounted) {
        _message(context, '同步失敗，正在重新讀取。');
        await load();
      }
    } finally {
      if (mounted) setState(() => saving.remove(key));
    }
  }

  Future<void> edit([WorkMap? row]) async {
    if (await editTask(context, row: row) && mounted) {
      setState(() => filter = '全部');
      await load();
    }
  }

  bool matches(WorkMap e) {
    if (filter == '已完成') return e['done'] == true;
    if (e['done'] == true) return false;
    if (filter == '今日') return e['today'] == true;
    if (filter == '近 7 天') {
      final d = DateTime.tryParse('${e['due']}');
      final end = DateTime.tryParse("${e['end']}");
      return d != null &&
          (!d.isBefore(day) || (end != null && end.isAfter(day))) &&
          d.isBefore(day.add(const Duration(days: 7)));
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final shown = items.where(matches).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('今日工作'),
        actions: [
          IconButton(
            tooltip: '重新整理',
            icon: const Icon(Icons.refresh),
            onPressed: load,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => edit(),
        icon: const Icon(Icons.add),
        label: const Text('新增待辦或行程'),
      ),
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          itemCount: 1 + shown.length,
          itemBuilder: (context, i) {
            if (i == 0)
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OceanPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_date(day)}  ·  $filter ${shown.length} 件',
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text('今日含提前提醒與逾期待辦。自動提醒列出未來一年，勾選完成只結束該次提醒。'),
                      ],
                    ),
                  ),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.edit_calendar_outlined),
                      title: const Text('待補日期'),
                      subtitle: const Text('補保單生效日、繳費年期及滿期日'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const PendingDates(),
                          ),
                        );
                        if (mounted) await load();
                      },
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final v in ['今日', '近 7 天', '全部', '已完成'])
                        ChoiceChip(
                          label: Text(v),
                          showCheckmark: false,
                          selected: filter == v,
                          onSelected: (_) => setState(() => filter = v),
                        ),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '繳費日期依生效日推估，請核對實際繳費通知。iPhone 同步請至首頁設定。',
                      style: TextStyle(color: Color(0xff516777)),
                    ),
                  ),
                  if (loading)
                    const LinearProgressIndicator()
                  else if (failed)
                    TextButton(onPressed: load, child: const Text('讀取失敗，點此重試'))
                  else if (shown.isEmpty)
                    const Center(child: Text('這段時間沒有工作項目')),
                ],
              );
            final e = shown[i - 1];
            final d = DateTime.tryParse('${e['due']}');
            final end = DateTime.tryParse("${e['end']}");
            final late =
                d != null &&
                d.isBefore(day) &&
                (end == null || !end.isAfter(day)) &&
                e['done'] != true;
            final customTitle = (e['calendar_title'] as String?) ?? '';
            final kind = e['kind'].toString();
            final label = const ['年繳', '半年繳', '季繳', '月繳'].contains(kind)
                ? '$kind · 繳費預估'
                : kind;
            return Card(
              key: ValueKey(e['key']),
              child: ListTile(
                leading: Checkbox(
                  value: e['done'] == true,
                  onChanged: saving.contains(e['key'])
                      ? null
                      : (_) => toggle(e),
                ),
                title: Text(
                  customTitle.isNotEmpty
                      ? customTitle
                      : [
                          label,
                          e['name'],
                        ].where((x) => x.toString().isNotEmpty).join('  ·  '),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  [
                    if (customTitle.isNotEmpty)
                      [
                        label,
                        e['name'],
                      ].where((x) => x.toString().isNotEmpty).join('  ·  '),
                    if (e['detail'] != '') e['detail'],
                    if (d != null)
                      '${late ? "已逾期  " : ""}${_scheduleLabel(e, d)}${!d.isBefore(day.add(const Duration(days: 1))) && e['today'] == true ? "  提前提醒" : ""}',
                  ].join('\n'),
                  style: TextStyle(color: late ? Colors.red.shade800 : ink),
                ),
                trailing: e['task'] == null || e['done'] == true
                    ? null
                    : IconButton(
                        tooltip: '修改',
                        onPressed: () => edit(e),
                        icon: const Icon(Icons.edit_outlined),
                      ),
              ),
            );
          },
        ),
      ),
    );
  }
}
