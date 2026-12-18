import 'dart:async';
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'sync.dart';
import 'vault.dart';

const _navy = Color(0xff153d60);
const _mint = Color(0xff00786d);
final _enabled = ValueNotifier(false);
final _manual = ValueNotifier(0);
String _alias(String id) => 'grid.lock.v1.$id';

Future<bool> _verify() async {
  try {
    final auth = LocalAuthentication();
    if (!await auth.isDeviceSupported()) return false;
    return await auth.authenticate(
      localizedReason: '請驗證身分，保護你的客戶與保單資料',
      persistAcrossBackgrounding: true,
    );
  } catch (_) {
    return false;
  }
}

/// Mounted above Navigator so that pushed routes and modal sheets are covered.
class PrivacyGate extends StatefulWidget {
  const PrivacyGate({super.key, required this.child});
  final Widget child;
  @override
  State<PrivacyGate> createState() => _PrivacyGateState();
}

class _PrivacyGateState extends State<PrivacyGate> with WidgetsBindingObserver {
  bool locked = false, initializing = false, verifying = false, paused = false;
  DateTime last = DateTime.now();
  DateTime? left;
  Timer? tick;
  int generation = 0;
  String? message;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    MobileSync.current.addListener(identify);
    _manual.addListener(lock);
    _enabled.addListener(touch);
    identify();
    tick = Timer.periodic(const Duration(seconds: 15), (timer) {
      if (paused || locked || initializing) return;
      if (_enabled.value &&
          DateTime.now().difference(last) >= const Duration(minutes: 5))
        lock();
      if (!locked && timer.tick % 4 == 0) retry();
    });
  }

  void retry() {
    final m = MobileSync.current.value;
    if (m != null && m.pending.isNotEmpty && !m.sending) unawaited(m.flush());
  }

  Future<void> identify() async {
    final id = MobileSync.current.value?.uid;
    final rev = ++generation;
    _enabled.value = false;
    setState(() {
      initializing = id != null;
      locked = false;
      message = null;
      verifying = false;
    });
    if (id == null) return;
    bool required;
    try {
      required = await keyStore.read(key: _alias(id)) == 'on';
    } catch (_) {
      required = true;
    }
    if (!mounted || generation != rev) return;
    _enabled.value = required;
    setState(() {
      locked = required;
      initializing = false;
    });
    if (required) await unlock();
  }

  void touch() {
    last = DateTime.now();
  }

  void lock() {
    if (!_enabled.value || locked) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      locked = true;
      message = null;
    });
  }

  Future<void> unlock() async {
    if (verifying || paused) return;
    final rev = generation;
    setState(() {
      verifying = true;
      message = null;
    });
    final ok = await _verify();
    if (!mounted || generation != rev) return;
    touch();
    setState(() {
      verifying = false;
      locked = !ok;
      if (!ok) message = '尚未解鎖，請再試一次或使用裝置密碼。';
    });
    if (ok) retry();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A hidden application no longer schedules a frame. Cover on the
    // earlier inactive notification so the switcher cannot see the route.
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      left ??= DateTime.now();
      if (!paused) setState(() => paused = true);
    } else if (state == AppLifecycleState.resumed) {
      final away = left;
      left = null;
      setState(() => paused = false);
      if (!verifying &&
          !locked &&
          _enabled.value &&
          (away != null &&
                  DateTime.now().difference(away) >=
                      const Duration(minutes: 1) ||
              DateTime.now().difference(last) >= const Duration(minutes: 5)))
        lock();
      if (locked && !verifying) unawaited(unlock());
      if (!locked && !initializing) retry();
    }
  }

  @override
  void dispose() {
    tick?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    MobileSync.current.removeListener(identify);
    _manual.removeListener(lock);
    _enabled.removeListener(touch);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final covered = locked || initializing || paused;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: covered,
          child: ExcludeSemantics(
            excluding: covered,
            child: IgnorePointer(
              ignoring: covered,
              child: Listener(
                onPointerDown: (_) => touch(),
                onPointerMove: (_) => touch(),
                child: Focus(
                  onKeyEvent: (_, event) {
                    touch();
                    return KeyEventResult.ignored;
                  },
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
        if (covered)
          Material(
            color: _navy,
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.lock_outline_rounded,
                        color: Color(0xff93efdb),
                        size: 56,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        '客戶名單總表',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (locked && !initializing && !paused) ...[
                        const SizedBox(height: 12),
                        Text(
                          message ?? '資料已上鎖',
                          style: const TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: _navy,
                          ),
                          onPressed: verifying ? null : unlock,
                          icon: const Icon(Icons.fingerprint),
                          label: const Text('驗證身分並解鎖'),
                        ),
                        TextButton(
                          onPressed: verifying
                              ? null
                              : () async {
                                  try {
                                    await Supabase.instance.client.auth.signOut(
                                      scope: SignOutScope.local,
                                    );
                                  } catch (_) {
                                    if (mounted)
                                      setState(() => message = '登出失敗，請稍後重試');
                                  }
                                },
                          child: const Text(
                            '登出此裝置',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class CacheStamp extends StatelessWidget {
  const CacheStamp(this.date, this.reload, {super.key});
  final DateTime? date;
  final VoidCallback reload;
  @override
  Widget build(BuildContext context) {
    final d = date;
    if (d == null) return const SizedBox.shrink();
    String two(int n) => n.toString().padLeft(2, '0');
    return Material(
      color: const Color(0xfffff4dc),
      child: InkWell(
        onTap: reload,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              const Icon(
                Icons.offline_bolt_outlined,
                size: 19,
                color: Color(0xff825508),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '裝置暫存 · ${d.month}/${d.day} ${two(d.hour)}:${two(d.minute)}',
                  style: const TextStyle(color: Color(0xff754600)),
                ),
              ),
              const Text(
                '重新整理',
                style: TextStyle(color: _navy, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DevicePanel extends StatefulWidget {
  const DevicePanel({super.key});
  @override
  State<DevicePanel> createState() => _DevicePanelState();
}

class _DevicePanelState extends State<DevicePanel> {
  bool busy = false;
  void show(String text) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> toggle(AccountMirror account, bool next) async {
    setState(() => busy = true);
    try {
      if (!await _verify()) {
        show('請先在裝置設定 Face ID、指紋或鎖定密碼，並完成驗證。');
        return;
      }
      if (!mounted || !account.active) return;
      await keyStore.write(
        key: _alias(account.uid),
        value: next ? 'on' : 'off',
      );
      if (account.active) _enabled.value = next;
    } catch (_) {
      show('裝置設定未儲存');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = MobileSync.current.value;
    if (m == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([m, _enabled]),
      builder: (context, _) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Column(
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.lock_outline_rounded, color: _mint),
              title: const Text(
                '本機解鎖保護',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text('使用 Face ID、指紋或裝置密碼。離開 1 分鐘或閒置 5 分鐘後上鎖。'),
              value: _enabled.value,
              onChanged: busy ? null : (v) => toggle(m, v),
            ),
            if (_enabled.value)
              TextButton.icon(
                onPressed: () => _manual.value++,
                icon: const Icon(Icons.lock),
                label: const Text('立即鎖定'),
              ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.cloud_sync_outlined, color: _mint),
              title: Text(
                m.available ? '經營紀錄 · 待同步 ${m.pending.length} 筆' : '本機加密儲存無法使用',
              ),
              subtitle: Text(
                !m.available
                    ? '請確認裝置空間，重新開啟 App。'
                    : m.pending.isEmpty
                    ? '目前沒有待上傳的紀錄。'
                    : 'App 開啟時會自動重試。重新登入同一帳號可接續上傳。',
              ),
              trailing: m.pending.isEmpty
                  ? null
                  : TextButton(
                      onPressed: m.sending ? null : m.flush,
                      child: Text(m.sending ? '同步中' : '重試'),
                    ),
            ),
            if (m.pending.isNotEmpty)
              ExpansionTile(
                title: const Text('查看待同步內容'),
                children: [
                  for (final row in m.pending)
                    ListTile(
                      title: Text('${row['engaged_on']}'),
                      subtitle: SelectableText('${row['content']}'),
                    ),
                ],
              ),
            ListTile(
              leading: const Icon(Icons.storage_outlined, color: _mint),
              title: const Text('清除本機暫存'),
              subtitle: const Text('暫存供 7 天內離線查閱。清除後仍保留待同步紀錄和雲端資料。'),
              onTap: () async {
                try {
                  await m.clearCache();
                  show('已清除本機暫存');
                } catch (_) {
                  show('無法清除暫存，請稍後重試');
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class UploadStatus extends StatelessWidget {
  const UploadStatus({super.key});
  @override
  Widget build(BuildContext context) {
    final m = MobileSync.current.value;
    if (m == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: m,
      builder: (_, child) {
        if (m.available && m.pending.isEmpty) return const SizedBox.shrink();
        return Card(
          child: ListTile(
            leading: Icon(
              m.sending ? Icons.sync : Icons.cloud_off_outlined,
              color: _mint,
            ),
            title: Text(
              m.available ? '經營紀錄待同步 ${m.pending.length} 筆' : '本機儲存無法使用',
            ),
            subtitle: Text(
              !m.available
                  ? '請檢查儲存空間並重新開啟 App'
                  : m.sending
                  ? '正在上傳'
                  : '已加密保存在這台裝置',
            ),
            trailing: !m.available || m.sending
                ? null
                : TextButton(onPressed: m.flush, child: const Text('重試')),
          ),
        );
      },
    );
  }
}
