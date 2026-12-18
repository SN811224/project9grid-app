import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/repo.dart';

const _rules = <String, List<int>>{
  '生日': [7, 0],
  '年繳': [30, 7, 0],
  '半年繳': [14, 3, 0],
  '季繳': [7, 3, 0],
  '月繳': [3, 0],
  '滿期': [90, 30, 7, 0],
  '保單健診': [7, 0],
  '待辦': [0],
};

class WorkSettings extends StatefulWidget {
  const WorkSettings({super.key});
  @override
  State<WorkSettings> createState() => _WorkSettingsState();
}

class _WorkSettingsState extends State<WorkSettings> {
  final repo = Repo();
  final fields = {for (final k in _rules.keys) k: TextEditingController()};
  bool ready = false, busy = false;
  String? secret, error;
  int hour = 9;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    for (final f in fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    try {
      final data = await repo.client
          .from('crm_work_settings')
          .select()
          .eq('user_id', repo.uid)
          .maybeSingle();
      if (!mounted) return;
      for (final k in fields.keys) {
        fields[k]!.text = ((data?['leads']?[k] ?? _rules[k]) as List).join(
          ', ',
        );
      }
      setState(() {
        hour = data?['alert_hour'] ?? 9;
        secret = data?['feed_key'];
        ready = true;
        error = null;
      });
    } catch (_) {
      if (mounted) setState(() => error = '無法讀取提醒偏好，請重試。');
    }
  }

  void msg(String s) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> save(Map<String, dynamic> changes) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await repo.client
          .from('crm_work_settings')
          .upsert({'user_id': repo.uid, ...changes}, onConflict: 'user_id')
          .select('feed_key')
          .single();
      if (!mounted) return;
      setState(() => secret = result['feed_key']);
      msg(
        changes.containsKey('leads')
            ? '提醒時間已儲存'
            : secret == null
            ? '連結已停用'
            : '已建立私人連結，請在 iPhone 完成設定',
      );
    } catch (_) {
      if (mounted) setState(() => error = '未能儲存，請檢查連線後重試。');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> updateRules() async {
    final values = <String, List<int>>{};
    for (final e in fields.entries) {
      final raw = e.value.text.trim();
      final parts = raw.isEmpty
          ? <int>[]
          : raw
                .split(RegExp(r'[,，、\s]+'))
                .map((s) => int.tryParse(s) ?? -1)
                .toSet()
                .toList();
      if (parts.any((x) => x < 0 || x > 90) || parts.length > 6) {
        setState(() => error = '${e.key}請填 0 至 90 的整數，最多 6 個提醒時間。');
        return;
      }
      if (e.key == '待辦' && !parts.contains(0)) parts.add(0);
      parts.sort((a, b) => b.compareTo(a));
      values[e.key] = parts;
      fields[e.key]!.text = parts.join(', ');
    }
    await save({'leads': values, 'alert_hour': hour});
  }

  Future<void> link(bool enable) async {
    if (secret != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(enable ? '更換私人連結？' : '停用私人連結？'),
          content: const Text('原訂閱和捷徑網址會一起失效。已存入手機的項目仍需在手機上移除。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('確定'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final random = Random.secure();
    final key = enable
        ? List.generate(
            32,
            (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
          ).join()
        : null;
    await save({'feed_key': key});
  }

  Future<void> copyLink(String file) async {
    if (secret == null) return;
    final url =
        'https://vgmtonkdgikpfnlkskqm.supabase.co/functions/v1/crm-apple/$file?k=$secret';
    try {
      await Clipboard.setData(ClipboardData(text: url));
      msg('已複製，請勿分享這個私人網址');
    } catch (_) {
      if (mounted)
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('長按複製私人連結'),
            content: SelectableText(url),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('關閉'),
              ),
            ],
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('提醒與 iPhone 同步')),
    body: !ready
        ? (error == null
              ? const Center(child: CircularProgressIndicator())
              : Center(
                  child: TextButton(onPressed: load, child: Text(error!)),
                ))
        : AbsorbPointer(
            absorbing: busy,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          secret == null ? '私人訂閱尚未啟用' : '私人訂閱已啟用',
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          '連結持有人可讀取姓氏首字、工作類別、日期及時間。完整內容只在 App 內查看。手機修改或勾選不會回寫，請以 App 為主。',
                        ),
                        const SizedBox(height: 10),
                        if (secret == null)
                          FilledButton.icon(
                            onPressed: () => link(true),
                            icon: const Icon(Icons.lock_outline),
                            label: const Text('建立私人訂閱連結'),
                          )
                        else ...[
                          FilledButton.icon(
                            onPressed: () => copyLink('calendar.ics'),
                            icon: const Icon(Icons.calendar_month),
                            label: const Text('複製行事曆訂閱網址'),
                          ),
                          const Text(
                            '在 iPhone「行事曆」點底部「行事曆」→ 加入行事曆 → 加入訂閱行事曆，貼上網址並訂閱。請保留 SSL 並檢查提示設定。更新時間由 iPhone 決定。',
                          ),
                          const Divider(height: 26),
                          OutlinedButton.icon(
                            onPressed: () => copyLink('reminders.txt'),
                            icon: const Icon(Icons.checklist),
                            label: const Text('複製提醒事項捷徑網址'),
                          ),
                          const Text('一次設定後可每天匯入當日提醒。建議先在「提醒事項」建立「客戶工作」列表。'),
                          const ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            title: Text('如何設定每天自動匯入？'),
                            children: [
                              Text(
                                '1. 在「捷徑」製作新捷徑，加入「URL」並貼上剛複製的網址，再加入「取得 URL 的內容」，使用 GET。\n\n2. 若結果有值，用「分割文字」依新行切分，再「重複每一個項目」。\n\n3. 在重複內「尋找提醒事項」，條件為列表是「客戶工作」、標題是「重複項目」。包含已完成項目。只在找不到時「加入新的提醒事項」，標題使用「重複項目」，列表選「客戶工作」。\n\n4. 需要通知時，將新提醒的提示設為今天指定時間。先執行一次並允許網路及提醒事項權限。\n\n5. 捷徑 → 自動化 → 特定時間 → 每天，例如早上 7 點，選擇立即執行這個捷徑。\n\n捷徑只新增當日待做事項，時間寫在標題。每次修改後可手動重跑。已匯入項目的日期變更或取消需在手機調整。',
                                style: TextStyle(height: 1.55),
                              ),
                            ],
                          ),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              TextButton(
                                onPressed: () => link(true),
                                child: const Text('更換連結'),
                              ),
                              TextButton(
                                onPressed: () => link(false),
                                child: const Text(
                                  '停用連結',
                                  style: TextStyle(color: Colors.red),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (busy) const LinearProgressIndicator(),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  '提前提醒天數',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const Text(
                  '用逗號分隔，0 表示當天。留空可關閉該類別，手動待辦保留當天。繳費日期依保單推算，請以正式通知為準。',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: hour,
                  decoration: const InputDecoration(labelText: '自動項目時間（台灣）'),
                  items: [
                    for (int i = 0; i < 24; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text("${i.toString().padLeft(2, '0')}:00"),
                      ),
                  ],
                  onChanged: (x) => hour = x ?? hour,
                ),
                for (final e in fields.entries)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: TextField(
                      controller: e.value,
                      decoration: InputDecoration(
                        labelText: e.key == '待辦' ? '手動待辦與預約' : e.key,
                      ),
                    ),
                  ),
                if (error != null)
                  Text(error!, style: const TextStyle(color: Colors.red)),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: updateRules,
                  child: const Text('儲存提醒時間'),
                ),
              ],
            ),
          ),
  );
}
