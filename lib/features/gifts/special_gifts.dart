import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/preferences.dart';
import 'gift_repository.dart';

typedef _Row = Map<String, dynamic>;
const _table = 'personal_gift_lists';
String _ymd(DateTime value) => value.toIso8601String().substring(0, 10);
String _today() => _ymd(DateTime.now().toUtc().add(const Duration(hours: 8)));
const _bold = TextStyle(color: ink, fontWeight: FontWeight.w800);
String _name(_Row p) => (p['name'] ?? '').toString().trim().isEmpty
    ? '未命名'
    : p['name'].toString().trim();
String _type(_Row p) => switch (p['type']) {
  'customer' => '成交客戶',
  'prospect' => '經營客戶',
  _ => '朋友',
};
bool _sent(_Row p) => p['sent'] != null;
int _qty(Iterable<_Row> rows) =>
    rows.fold<int>(0, (n, p) => n + (p['qty'] as int));
List<_Row> _people(_Row list) => (list['recipients'] as List).cast<_Row>();
bool _matches(String s, String q) =>
    s.toLowerCase().contains(q.trim().toLowerCase());
int? _capacity(String value) {
  final n = int.tryParse(value.trim());
  return n != null && n >= 0 && n <= 2147483647 ? n : null;
}

int? _remaining(int? total, Iterable<_Row> rows) =>
    total == null ? null : total - _qty(rows);
// An unknown supply is not zero. Demand includes recipients already served.
int? _supplyAfter(int? current, String entry) {
  final n = _capacity(entry);
  if (n == null || (current != null && n == 0)) return null;
  final result = (current ?? 0) + n;
  return result <= 2147483647 ? result : null;
}

String _balanceText(int left) => left < 0
    ? '還需追加 ${-left} 份'
    : left == 0
    ? '數量剛好'
    : '剩餘可分 $left 份';

int? _inHand(int? total, Iterable<_Row> people) =>
    _remaining(total, people.where(_sent));

bool _complete(_Row g) {
  final rows = _people(g);
  return rows.isNotEmpty &&
      rows.every(_sent) &&
      (g['closed_with_spares'] == true ||
          (_remaining(g['total_quantity'], rows) ?? 0) == 0);
}

class _Stock extends StatelessWidget {
  const _Stock(this.total, this.people);
  final int? total;
  final Iterable<_Row> people;
  @override
  Widget build(BuildContext context) {
    final left = _remaining(total, people);
    final over = left != null && left < 0;
    Widget cell(String label, String value, {Color color = ink}) => Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: Color(0xff476172)),
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      decoration: BoxDecoration(
        color: const Color(0xffedf6f6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          cell('已取得', total == null ? '待確認' : '$total 份'),
          cell('已選人數', '${people.length} 人'),
          cell('需求份數', '${_qty(people)} 份'),
          cell(
            over || left == null ? '還需追加' : '剩餘可分',
            left == null ? '—' : '${left.abs()} 份',
            color: over ? const Color(0xffad303b) : teal,
          ),
        ],
      ),
    );
  }
}

String _summary(_Row list) {
  final all = _people(list), done = all.where(_sent);
  return '已發 ${done.length} / ${all.length} 人　待發 ${all.length - done.length} 人';
}

Future<bool> _confirm(
  BuildContext context,
  String prompt,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(prompt),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('返回'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
Future<String?> _deliveryDate(BuildContext context, String value) async {
  final d = await showDatePicker(
    context: context,
    initialDate: DateTime.parse(value),
    firstDate: DateTime(1900),
    lastDate: DateTime.parse(_today()),
    helpText: '發送日期',
    confirmText: '確定',
    cancelText: '取消',
  );
  return d == null ? null : _ymd(d);
}

void _notice(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

// The list and all recipients are saved atomically. A stale phone cannot overwrite newer handoffs.
class _Conflict implements Exception {}

Future<_Row> _write(GiftRepository repo, _Row? old, _Row values) async {
  if (old == null)
    return await repo.client
        .from(_table)
        .insert({...values, 'user_id': repo.uid})
        .select()
        .single();
  final saved = await repo.client
      .from(_table)
      .update({...values, 'revision': (old['revision'] as int) + 1})
      .eq('user_id', repo.uid)
      .eq('id', old['id'])
      .eq('revision', old['revision'])
      .select()
      .maybeSingle();
  if (saved == null) throw _Conflict();
  return saved;
}

// Reorder a copy. Dismissing the sheet never changes the saved list.
void _moveGift(List<_Row> items, int from, int to) {
  if (from < to) to--;
  final row = items.removeAt(from);
  items.insert(to, row);
}

int _kindCount(Iterable<_Row> rows) => rows
    .map((g) => (g['gift_name'] as String).trim().toLowerCase())
    .toSet()
    .length;

class _GiftOrder extends StatefulWidget {
  const _GiftOrder(this.items);
  final List<_Row> items;
  @override
  State<_GiftOrder> createState() => _GiftOrderState();
}

class _GiftOrderState extends State<_GiftOrder> {
  late final items = List<_Row>.of(widget.items);
  final scroll = ScrollController();
  bool saving = false;
  String? error;

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void move(int from, int to) {
    if (saving) return;
    setState(() {
      _moveGift(items, from, to);
      error = null;
    });
  }

  Future<void> save() async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await GiftRepository().client.rpc(
        'sort_personal_gifts',
        params: {
          'gift_ids': [for (final g in items) g['id']],
          'previous_ranks': [for (final g in items) g['display_rank'] ?? 0],
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted)
        setState(() {
          saving = false;
          error = '排序未儲存，請檢查網路。若其他裝置已修改，請返回重新整理。';
        });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Scaffold(
      appBar: AppBar(title: const Text('調整禮品順序')),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Text(
                '拖曳右側把手調整順序，或點上箭頭移到最上方。',
                style: TextStyle(color: ink),
              ),
            ),
            Expanded(
              child: AbsorbPointer(
                absorbing: saving,
                child: ReorderableListView.builder(
                  scrollController: scroll,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  buildDefaultDragHandles: false,
                  itemCount: items.length,
                  onReorder: move,
                  itemBuilder: (context, i) {
                    final g = items[i];
                    final rows = _people(g);
                    return Card(
                      key: ValueKey(g['id']),
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 32,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text('${i + 1}', style: _bold),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(g['gift_name'], style: _bold),
                                  Text(
                                    rows.isEmpty
                                        ? '尚未選擇收禮人'
                                        : '待發 ${rows.where((p) => !_sent(p)).length} 人',
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: '移到最上方',
                              icon: const Icon(Icons.vertical_align_top),
                              onPressed: i == 0
                                  ? null
                                  : () {
                                      move(i, 0);
                                      scroll.animateTo(
                                        0,
                                        duration: const Duration(
                                          milliseconds: 240,
                                        ),
                                        curve: Curves.easeOut,
                                      );
                                    },
                            ),
                            ReorderableDragStartListener(
                              index: i,
                              child: const SizedBox.square(
                                dimension: 48,
                                child: Icon(
                                  Icons.drag_handle,
                                  color: teal,
                                  semanticLabel: '拖曳排序',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(error!, style: const TextStyle(color: Colors.red)),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: saving ? null : save,
                  child: Text(saving ? '儲存中…' : '儲存排序'),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class SpecialGiftsPage extends StatefulWidget {
  const SpecialGiftsPage({super.key});
  @override
  State<SpecialGiftsPage> createState() => _SpecialGiftsPageState();
}

class _SpecialGiftsPageState extends State<SpecialGiftsPage> {
  final repo = GiftRepository();
  List<_Row> gifts = [];
  bool archived = false;
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void showArchive(bool value) {
    if (value == archived) return;
    search.clear();
    setState(() {
      archived = value;
      q = '';
    });
  }

  Future<void> sortGifts(List<_Row> active) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => _GiftOrder(active)),
    );
    if (mounted && saved == true) await load();
  }

  String q = '';
  bool busy = true, failed = false;
  int request = 0;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final seq = ++request;
    try {
      final rows = await repo.client
          .from(_table)
          .select()
          .eq('user_id', repo.uid)
          .order('display_rank', ascending: true, nullsFirst: false)
          .order('created_at', ascending: false)
          .order('id');
      if (mounted && seq == request)
        setState(() {
          gifts = rows;
          busy = false;
          failed = false;
        });
    } catch (_) {
      if (mounted && seq == request)
        setState(() {
          failed = true;
          busy = false;
        });
    }
  }

  Future<void> open(_Row gift) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _Distribution(gift)),
    );
    if (mounted) await load();
  }

  Future<void> create() async {
    final created = await Navigator.push<_Row>(
      context,
      MaterialPageRoute(builder: (_) => const _Editor()),
    );
    if (mounted && created != null) await open(created);
  }

  @override
  Widget build(BuildContext context) {
    final active = <_Row>[], history = <_Row>[];
    for (final gift in gifts) {
      (_complete(gift) ? history : active).add(gift);
    }
    final shown = (archived ? history : active)
        .where(
          (g) =>
              _matches(g['gift_name'], q) ||
              _matches(g['note'], q) ||
              _people(g).any((p) => _matches(_name(p), q)),
        )
        .toList();
    final kinds = _kindCount(active);
    return Scaffold(
      appBar: AppBar(
        title: const Text('指定送禮'),
        actions: [
          IconButton(
            tooltip: '重新整理',
            onPressed: load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: archived
          ? null
          : FloatingActionButton.extended(
              onPressed: create,
              icon: const Icon(Icons.add),
              label: const Text('新增送禮'),
            ),
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 104),
          itemCount: shown.length + 1,
          itemBuilder: (context, i) {
            if (i == 0)
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OceanPanel(
                    child: Row(
                      children: [
                        const Icon(
                          Icons.card_giftcard_outlined,
                          color: Color(0xff9ce5d7),
                          size: 28,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FittedBox(
                            alignment: Alignment.centerLeft,
                            fit: BoxFit.scaleDown,
                            child: Text(
                              busy
                                  ? '讀取中…'
                                  : failed && gifts.isEmpty
                                  ? '暫時無法讀取'
                                  : '待發放 $kinds 種禮品',
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          children: [
                            for (final past in [false, true])
                              ChoiceChip(
                                showCheckmark: false,
                                selected: archived == past,
                                onSelected: (_) => showArchive(past),
                                label: Text(
                                  past
                                      ? '已完成 ${history.length}'
                                      : '進行中 ${active.length}',
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (!archived && active.length > 1)
                        TextButton.icon(
                          icon: const Icon(Icons.sort, size: 20),
                          label: const Text('排序'),
                          onPressed: failed ? null : () => sortGifts(active),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: search,
                    onChanged: (v) => setState(() => q = v.trim()),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: archived ? '搜尋已完成的禮物、收禮人或備註' : '搜尋禮物、收禮人或備註',
                      suffixIcon: q.isEmpty
                          ? null
                          : IconButton(
                              tooltip: '清除搜尋',
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                search.clear();
                                setState(() => q = '');
                              },
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (failed)
                    TextButton(onPressed: load, child: const Text('讀取失敗，點此重試'))
                  else if (!busy && shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        q.isNotEmpty
                            ? '找不到符合的送禮紀錄'
                            : archived
                            ? '還沒有已完成的送禮紀錄'
                            : history.isNotEmpty
                            ? '目前沒有待發放的禮品，可在「已完成」查詢紀錄。'
                            : '點「新增送禮」，記錄公司周邊或旅行伴手禮，自己挑選收禮人。',
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              );
            final g = shown[i - 1], people = _people(g);
            final sent = people.where(_sent).length;
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => open(g),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              g['gift_name'],
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: ink,
                              ),
                            ),
                          ),
                          if (_complete(g))
                            const Icon(Icons.check_circle, color: teal),
                          const Icon(Icons.chevron_right, color: ink),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _Stock(g['total_quantity'], people),
                      const SizedBox(height: 10),
                      LinearProgressIndicator(
                        value: people.isEmpty ? 0.0 : sent / people.length,
                        color: teal,
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        people.isEmpty ? '尚未選擇收禮人' : _summary(g),
                        style: _bold,
                      ),
                      if (q.isNotEmpty)
                        for (final p in people.where(
                          (p) => _matches(_name(p), q),
                        ))
                          Text(
                            "${_name(p)}　${p['qty']} 份　${_sent(p) ? '已發 ' + p['sent'].toString() : '待發'}",
                            style: TextStyle(color: _sent(p) ? teal : ink),
                          ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Distribution extends StatefulWidget {
  const _Distribution(this.gift);
  final _Row gift;
  @override
  State<_Distribution> createState() => _DistributionState();
}

class _DistributionState extends State<_Distribution> {
  final repo = GiftRepository();
  late _Row gift = widget.gift;
  String filter = '全部', q = '';
  bool busy = false;
  Future<void> reload() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final row = await repo.client
          .from(_table)
          .select()
          .eq('user_id', repo.uid)
          .eq('id', gift['id'])
          .maybeSingle();
      if (!mounted) return;
      if (row == null) {
        Navigator.pop(context);
        return;
      }
      setState(() => gift = row);
    } catch (_) {
      if (mounted) _notice(context, '無法重新讀取，請稍後再試');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> updateSupply() async {
    if (busy) return;
    final original = gift;
    final int? current = original['total_quantity'];
    final people = _people(original);
    final issued = _qty(people.where(_sent));
    final demand = _qty(people);
    String entry = '';
    final next = await showDialog<int>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, refresh) {
          final result = _supplyAfter(current, entry);
          final invalid =
              entry.isNotEmpty && (result == null || result < issued);
          return AlertDialog(
            scrollable: true,
            title: Text(current == null ? '確認已取得總數' : '追加禮品'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('需求 $demand 份，已發 $issued 份'),
                const SizedBox(height: 12),
                TextField(
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: current == null ? '已取得總數（含已發）' : '本次追加份數',
                    suffixText: '份',
                    helperText: current == null ? null : '原有 $current 份，含已發放數量',
                    errorText: invalid
                        ? (result == null ? '請輸入有效份數' : '總數不能低於已發的 $issued 份')
                        : null,
                    errorMaxLines: 2,
                  ),
                  onChanged: (v) => refresh(() => entry = v),
                ),
                if (result != null && !invalid)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      '合計 $result 份，${_balanceText(result - demand)}',
                      style: _bold,
                    ),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: result == null || invalid
                    ? null
                    : () => Navigator.pop(c, result),
                child: Text(current == null ? '確認總數' : '確認追加'),
              ),
            ],
          );
        },
      ),
    );
    if (!mounted || next == null || busy) return;
    setState(() => busy = true);
    try {
      final saved = await _write(repo, original, {
        'total_quantity': next,
        'closed_with_spares': false,
      });
      if (mounted) setState(() => gift = saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      await reload();
      if (mounted)
        _notice(
          context,
          e is _Conflict ? '其他裝置已更新，請核對最新數量。' : '未能確認儲存結果，請重新整理核對總數後再追加。',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> deliver(_Row p, String? date) async {
    if (busy || date == p['sent']) return;
    final inHand = _inHand(gift['total_quantity'], _people(gift));
    if (date != null && !_sent(p) && inHand != null && p['qty'] > inHand) {
      _notice(context, "手上剩 $inHand 份，這位需要 ${p['qty']} 份。請先追加或調整份數。");
      return;
    }
    final original = gift;
    final changes = <String, dynamic>{
      if (date == null) 'closed_with_spares': false,
    };
    final updated = [
      for (final r in _people(gift))
        if (r['key'] == p['key']) {...r, 'sent': date} else r,
    ];
    setState(() {
      busy = true;
      changes['recipients'] = updated;
      gift = {...original, ...changes};
    });
    try {
      final result = await _write(repo, original, changes);
      if (mounted) setState(() => gift = result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        gift = original;
        busy = false;
      });
      _notice(context, e is _Conflict ? '名單在其他裝置有變更，請確認後再勾選' : '未能儲存，請確認連線再試');
      await reload();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> closeBatch(bool close) async {
    if (busy) return;
    final left = _remaining(gift['total_quantity'], _people(gift));
    if (close &&
        !await _confirm(
          context,
          '還有 $left 份未分配，要結束這批送禮嗎？收禮紀錄和剩餘數量都會保留。',
          '結束並歸檔',
        ))
      return;
    if (!mounted || busy) return;
    setState(() => busy = true);
    try {
      final result = await _write(repo, gift, {'closed_with_spares': close});
      if (mounted) setState(() => gift = result);
    } catch (e) {
      if (mounted) {
        _notice(context, e is _Conflict ? '其他裝置已修改名單，請再確認' : '無法更新，請確認網路後再試');
        await reload();
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit() async {
    final next = await Navigator.push<_Row>(
      context,
      MaterialPageRoute(builder: (_) => _Editor(gift: gift)),
    );
    if (mounted && next != null) setState(() => gift = next);
  }

  Future<void> remove() async {
    if (!await _confirm(context, '確定刪除這筆尚未發放的送禮名單？', '刪除') || !mounted || busy)
      return;
    setState(() => busy = true);
    try {
      await repo.client
          .from(_table)
          .delete()
          .eq('user_id', repo.uid)
          .eq('id', gift['id'])
          .eq('revision', gift['revision'])
          .select('id')
          .single();
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) _notice(context, '未能刪除，請重新整理後確認名單');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _people(gift), done = all.where(_sent).toList();
    final inHand = _inHand(gift['total_quantity'], all);
    final rows = all
        .where(
          (p) =>
              (filter == '全部' || _sent(p) == (filter == '已發')) &&
              _matches(_name(p), q),
        )
        .toList();
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(gift['gift_name']),
          actions: [
            IconButton(
              tooltip: '編輯禮物與名單',
              onPressed: busy ? null : edit,
              icon: const Icon(Icons.edit_outlined),
            ),
            if (done.isEmpty)
              IconButton(
                tooltip: '刪除未發放名單',
                onPressed: busy ? null : remove,
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: reload,
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
            itemCount: rows.length + 1,
            itemBuilder: (context, i) {
              if (i == 0)
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OceanPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Stock(gift['total_quantity'], all),
                          const SizedBox(height: 10),
                          Text(
                            '已發 ${_qty(done)} 份　待發 ${_qty(all) - _qty(done)} 份' +
                                (inHand == null ? '' : '　手上剩 $inHand 份'),
                          ),
                          const SizedBox(height: 8),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _summary(gift),
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          LinearProgressIndicator(
                            value: all.isEmpty ? 0.0 : done.length / all.length,
                            color: const Color(0xff82e6d0),
                            backgroundColor: Colors.white24,
                            minHeight: 6,
                          ),
                          if (gift['note'] != '')
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(gift['note']),
                            ),
                        ],
                      ),
                    ),
                    if (!_complete(gift))
                      OutlinedButton.icon(
                        icon: const Icon(Icons.add_box_outlined),
                        onPressed: busy ? null : updateSupply,
                        label: Text(
                          gift['total_quantity'] == null ? '確認已取得總數' : '追加禮品',
                        ),
                      ),
                    if (_complete(gift))
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: Text('已歸入「已完成」，取消發放勾選可回到進行中。', style: _bold),
                      ),
                    if (all.isNotEmpty &&
                        all.length == done.length &&
                        (_remaining(gift['total_quantity'], all) ?? 0) > 0)
                      OutlinedButton.icon(
                        icon: Icon(
                          _complete(gift)
                              ? Icons.unarchive_outlined
                              : Icons.archive_outlined,
                        ),
                        label: Text(_complete(gift) ? '繼續分配剩餘禮品' : '結束並歸檔'),
                        onPressed: busy
                            ? null
                            : () => closeBatch(!_complete(gift)),
                      ),
                    const SizedBox(height: 12),
                    TextField(
                      onChanged: (v) => setState(() => q = v),
                      decoration: const InputDecoration(
                        hintText: '搜尋收禮人',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final label in ['全部', '待發', '已發'])
                          ChoiceChip(
                            label: Text(label),
                            showCheckmark: false,
                            selected: filter == label,
                            onSelected: (_) => setState(() => filter = label),
                          ),
                      ],
                    ),
                    if (all.isEmpty)
                      FilledButton.icon(
                        onPressed: busy ? null : edit,
                        icon: const Icon(Icons.group_add),
                        label: const Text('加入收禮人'),
                      )
                    else
                      const Text(
                        '勾選記錄今天發放，點日期可修改。',
                        style: TextStyle(color: ink),
                      ),
                    const SizedBox(height: 8),
                    if (rows.isEmpty && all.isNotEmpty)
                      const Center(child: Text('這裡沒有符合的收禮人')),
                  ],
                );
              final p = rows[i - 1], sent = _sent(p);
              return Card(
                key: ValueKey(p['key']),
                child: ListTile(
                  title: Text(
                    _name(p),
                    style: _bold,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    "${_type(p)} · ${p['qty']} 份",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 96,
                        height: 46,
                        child: TextButton(
                          style: TextButton.styleFrom(padding: EdgeInsets.zero),
                          onPressed: busy
                              ? null
                              : () async {
                                  final date = await _deliveryDate(
                                    context,
                                    p['sent'] ?? _today(),
                                  );
                                  if (mounted && date != null)
                                    await deliver(p, date);
                                },
                          child: FittedBox(
                            child: Text(
                              p['sent'] ?? '待發',
                              style: TextStyle(color: sent ? teal : ink),
                            ),
                          ),
                        ),
                      ),
                      Checkbox(
                        value: sent,
                        onChanged: busy
                            ? null
                            : (v) => deliver(p, v == true ? _today() : null),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Editor extends StatefulWidget {
  const _Editor({this.gift});
  final _Row? gift;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  final repo = GiftRepository();
  late String name = widget.gift?['gift_name'] ?? '';
  late String note = widget.gift?['note'] ?? '';
  late String stock = widget.gift?['total_quantity']?.toString() ?? '';
  int? get total => _capacity(stock);
  String? get warning {
    if (stock.isNotEmpty && total == null) return '請輸入有效的非負整數';
    final issued = _qty(chosen.where(_sent));
    return total != null && total! < issued
        ? '已發 $issued 份，已取得總數不能低於 $issued 份'
        : null;
  }

  late List<_Row> chosen = widget.gift == null
      ? []
      : [
          for (final p in _people(widget.gift!)) {...p},
        ];
  bool busy = false, changed = false;
  String? error;
  void update(VoidCallback fn) => setState(() {
    fn();
    changed = true;
    error = null;
  });
  Future<void> close() async {
    if (busy) return;
    if (changed && !await _confirm(context, '放棄未儲存的送禮修改？', '放棄')) return;
    if (mounted) Navigator.pop(context);
  }

  Future<void> choose() async {
    FocusScope.of(context).unfocus();
    final next = await Navigator.push<List<_Row>>(
      context,
      MaterialPageRoute(builder: (_) => _Picker(chosen, total)),
    );
    if (mounted && next != null) update(() => chosen = next);
  }

  Future<void> friend() async {
    String value = '';
    final result = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('新增名單外的朋友'),
        content: TextField(
          autofocus: true,
          maxLength: 50,
          decoration: const InputDecoration(
            labelText: '姓名或稱呼',
            helperText: '只加入這次送禮',
          ),
          onChanged: (v) => value = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, value.trim()),
            child: const Text('加入'),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;
    if (result.isEmpty) {
      _notice(context, '請輸入姓名或稱呼');
      return;
    }
    if (chosen.any((p) => _name(p) == result) &&
        !await _confirm(context, '已有同名收禮人，仍要另外加入一位？', '加入'))
      return;
    if (mounted)
      update(
        () => chosen.add({
          'type': 'friend',
          'key': 'friend:${DateTime.now().microsecondsSinceEpoch}',
          'name': result,
          'qty': 1,
          'sent': null,
        }),
      );
  }

  Future<void> save() async {
    if (busy) return;
    if (warning != null) return;
    if (name.trim().isEmpty || (chosen.isEmpty && total == null)) {
      setState(() => error = '請填寫禮物名稱，並選擇收禮人或填寫已取得總數');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final saved = await _write(repo, widget.gift, {
        'gift_name': name.trim(),
        'total_quantity': total,
        if (widget.gift?['closed_with_spares'] == true &&
            (chosen.any((p) => !_sent(p)) ||
                total != widget.gift?['total_quantity'] ||
                _qty(chosen) != _qty(_people(widget.gift!))))
          'closed_with_spares': false,
        // The existing schema requires a date on insert. Leave saved dates untouched.
        if (widget.gift == null) 'gift_date': _today(),
        'note': note.trim(),
        'recipients': chosen,
      });
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted)
        setState(() {
          busy = false;
          error = e is _Conflict ? '其他裝置已修改這筆送禮，請返回並下拉更新。' : '未能儲存，請檢查連線後再試';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !busy && !changed,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !busy) close();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(widget.gift == null ? '新增指定送禮' : '修改指定送禮'),
          actions: [
            IconButton(
              tooltip: '關閉',
              onPressed: busy ? null : close,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Stock(total, chosen),
                const SizedBox(height: 6),
                if (warning != null || error != null)
                  Text(
                    warning ?? error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: busy || warning != null ? null : save,
                    child: Text(busy ? '儲存中…' : '儲存名單'),
                  ),
                ),
              ],
            ),
          ),
        ),
        body: AbsorbPointer(
          absorbing: busy,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              TextFormField(
                initialValue: name,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: '禮物名稱',
                  hintText: '例如 北海道伴手禮、公司保溫杯',
                ),
                onChanged: (v) => update(() => name = v),
              ),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: stock,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: '已取得總數（選填）',
                  hintText: '數量未定可留白',
                  helperText: '含已發份數。還不確定可先留白，照常選人。',
                  helperMaxLines: 2,
                  suffixText: '份',
                ),
                onChanged: (v) => update(() => stock = v),
              ),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: note,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: '備註（選填）',
                  hintText: '需求、來源或交付方式',
                ),
                onChanged: (v) => update(() => note = v),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: choose,
                icon: const Icon(Icons.group_add_outlined),
                label: const Text('選擇成交與經營客戶'),
              ),
              OutlinedButton.icon(
                onPressed: friend,
                icon: const Icon(Icons.person_add_alt),
                label: const Text('加入名單外的朋友'),
              ),
              const SizedBox(height: 10),
              const Text('收禮人與份數', style: _bold),
              if (chosen.any(_sent)) const Text('已發放的收禮人須先取消勾選，才能移除。'),
              for (final p in chosen)
                Card(
                  key: ValueKey(p['key']),
                  child: ListTile(
                    contentPadding: const EdgeInsets.only(left: 12),
                    title: Text(_name(p), style: _bold),
                    subtitle: Text(_type(p)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: '減少一份',
                          onPressed: p['qty'] > 1
                              ? () => update(() => p['qty']--)
                              : null,
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                        Text("${p['qty']}", style: _bold),
                        IconButton(
                          tooltip: '增加一份',
                          onPressed: () => update(() => p['qty']++),
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                        IconButton(
                          tooltip: '移除',
                          onPressed: _sent(p)
                              ? null
                              : () => update(() => chosen.remove(p)),
                          icon: Icon(
                            _sent(p) ? Icons.lock_outline : Icons.close,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Picker extends StatefulWidget {
  const _Picker(this.initial, this.total);
  final int? total;
  final List<_Row> initial;
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  final repo = GiftRepository();
  late final selected = <String, _Row>{
    for (final p in widget.initial) p['key'] as String: p,
  };
  List<_Row> candidates = [];
  bool busy = true, failed = false;
  String q = '', filter = '全部';
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final (clients, prospects) = await (
        repo.client
            .from('customers')
            .select('id,name,source_prospect_id,phone')
            .eq('user_id', repo.uid)
            .order('name'),
        repo.client
            .from('prospects')
            .select('id,name,status,converted_customer_id,phone')
            .eq('user_id', repo.uid)
            .order('name'),
      ).wait;
      if (!mounted) return;
      final converted = <String, String>{
        for (final p in prospects)
          if (p['converted_customer_id'] != null)
            p['id'].toString(): p['converted_customer_id'].toString(),
        for (final c in clients)
          if (c['source_prospect_id'] != null)
            c['source_prospect_id'].toString(): c['id'].toString(),
      };
      final taken = {
        for (final p in widget.initial)
          if (p['type'] == 'prospect')
            converted[p['key'].toString().split(':').last],
      };
      _Row person(String type, _Row p) {
        final phone = (p['phone'] ?? '').toString().replaceAll(
          RegExp(r'\D'),
          '',
        );
        return {
          'key': "$type:${p['id']}",
          'name': _name(p),
          'type': type,
          'qty': 1,
          'sent': null,
          'status': p['status'] ?? '成交客戶',
          'suffix': phone.length >= 4 ? phone.substring(phone.length - 4) : '',
        };
      }

      setState(() {
        candidates = [
          for (final c in clients)
            if (!taken.contains(c['id'])) person('customer', c),
          for (final p in orderedGiftProspects(prospects))
            if (!converted.containsKey(p['id']) &&
                !['已成交', '已轉客戶'].contains(p['status']))
              person('prospect', p),
        ];
        busy = false;
      });
    } catch (_) {
      if (mounted)
        setState(() {
          failed = true;
          busy = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = candidates
        .where(
          (p) =>
              (filter == '全部' || filter == _type(p)) &&
              (_matches(_name(p), q) || _matches(p['suffix'], q)),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('選擇收禮人'),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: '取消選擇',
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Stock(widget.total, selected.values),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () =>
                      Navigator.pop(context, selected.values.toList()),
                  child: const Text('確認名單'),
                ),
              ),
            ],
          ),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              decoration: const InputDecoration(
                hintText: '姓名或電話末四碼',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => q = v),
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final v in ['全部', '成交客戶', '經營客戶'])
                  ChoiceChip(
                    showCheckmark: false,
                    label: Text(v),
                    selected: filter == v,
                    onSelected: (_) => setState(() => filter = v),
                  ),
              ],
            ),
            if (busy)
              const LinearProgressIndicator()
            else if (failed)
              TextButton(onPressed: load, child: const Text('讀取失敗，點此重試'))
            else if (visible.isEmpty)
              const Text('沒有符合的客戶')
            else
              Expanded(
                child: ListView.builder(
                  itemCount: visible.length,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  itemBuilder: (_, i) {
                    final p = visible[i], key = p['key'] as String;
                    final status = p['status'].toString();
                    final locked = selected[key]?['sent'] != null;
                    final color =
                        const {
                          '未聯絡': Color(0xffad303b),
                          '經營中': Color(0xff15589b),
                          '待成交': Color(0xff935000),
                        }[status] ??
                        teal;
                    return CheckboxListTile(
                      key: ValueKey(key),
                      contentPadding: EdgeInsets.zero,
                      title: Text(_name(p), style: _bold),
                      subtitle: Text(
                        [
                          status,
                          if (p['suffix'] != '') "末四碼 ${p['suffix']}",
                          if (locked) '已發',
                        ].join(' · '),
                        style: TextStyle(color: color),
                      ),
                      value: selected.containsKey(key),
                      onChanged: locked
                          ? null
                          : (v) => setState(() {
                              if (v == true) {
                                final candidate = widget.initial.firstWhere(
                                  (x) => x['key'] == key,
                                  orElse: () => Map<String, dynamic>.of(p)
                                    ..remove('suffix')
                                    ..remove('status'),
                                );
                                selected[key] = candidate;
                              } else {
                                selected.remove(key);
                              }
                            }),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
