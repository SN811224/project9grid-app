import 'core/preferences.dart';
import 'features/referrals/referral_tree_page.dart' as tree;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/data/repo.dart';
import 'core/widgets/common_widgets.dart';
import 'features/customers/customers_page.dart';
import 'features/gifts/gift_management_page.dart';
import 'core/navigation/shell_navigation.dart';

const supabaseUrl = 'https://vgmtonkdgikpfnlkskqm.supabase.co';
const supabaseKey = 'sb_publishable_vpgCkWsA2k69mh9Z2W__cg_Szbz4Iko';

const navy = Color(0xFF153D60);
const jade = Color(0xFF00786D);
const bg = Color(0xFFF2F6F8);

// Reload visited tabs on their next appearance, preserving filters and selection.
mixin _RefreshTab<T extends StatefulWidget> on State<T> {
  int get tabIndex;
  Future<void> load();
  int revision = 0;
  DateTime? loadedAt;
  int seen = -1;
  bool shouldReload()=>seen!=Repo.changes || loadedAt==null || DateTime.now().difference(loadedAt!).inSeconds>=30;
  void stamp(){loadedAt=DateTime.now();seen=Repo.changes;}
  void _onTab() {
    if (mounted && shellIndexNotifier.value == tabIndex && shouldReload()) load();
  }
  @override
  void initState() {
    super.initState();
    shellIndexNotifier.addListener(_onTab);
  }
  @override
  void dispose() {
    shellIndexNotifier.removeListener(_onTab);
    super.dispose();
  }
}

Future<void> _checkedUpdate(Repo repo, String table, String id, Map<String,dynamic> data) async {
  Repo.changes++;
  await repo.client.from(table).update(data).eq('id', id)
      .eq('user_id', repo.uid).select('id').single();
  Repo.changes++;
}

const passwordRecoveryRedirect = 'https://sn811224.github.io/project9grid-app/';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
  };
  ErrorWidget.builder = (details) => Material(
        color: const Color(0xFFF3F6FB),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                '客戶名單總表 發生畫面錯誤\n\n${details.exceptionAsString()}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ),
        ),
      );
  runApp(const Project9GridBootstrap());
}

String formatRocBirthday(dynamic value) {
  if (value == null) return '';
  final raw = value.toString().trim();
  if (raw.isEmpty) return '';

  final normalized = raw
      .replaceAll('民國', '')
      .replaceAll('年', '-')
      .replaceAll('月', '-')
      .replaceAll('日', '')
      .replaceAll('/', '-')
      .replaceAll('.', '-');

  final parts = normalized.split('-').where((e) => e.isNotEmpty).toList();
  if (parts.length != 3) return raw;

  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return raw;

  final rocYear = y >= 1911 ? y - 1911 : y;
  return '$rocYear.${m.toString().padLeft(2, '0')}.${d.toString().padLeft(2, '0')}';
}

String nameWithRocBirthday(dynamic name, dynamic birthday) {
  final n = name?.toString().trim() ?? '';
  final b = formatRocBirthday(birthday);
  return [n, b].where((e) => e.isNotEmpty).join('　');
}

String? normalizeBirthdayInput(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return null;

  final normalized = value
      .replaceAll('民國', '')
      .replaceAll('年', '-')
      .replaceAll('月', '-')
      .replaceAll('日', '')
      .replaceAll('/', '-')
      .replaceAll('.', '-');

  final parts = normalized.split('-').where((e) => e.isNotEmpty).toList();
  if (parts.length != 3) return '__INVALID__';

  final yearText = parts[0];
  final year = int.tryParse(yearText);
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (year == null || month == null || day == null) return '__INVALID__';

  int westernYear;
  if (yearText.length == 4 && year >= 1911) {
    westernYear = year;
  } else if (yearText.length <= 3 && year > 0) {
    westernYear = year + 1911;
  } else {
    return '__INVALID__';
  }

  final date = DateTime(westernYear, month, day);
  if (date.year != westernYear || date.month != month || date.day != day) {
    return '__INVALID__';
  }

  return '${westernYear.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';
}

bool isValidPhoneInput(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return true;
  final compact = value.replaceAll(RegExp(r'[\s\-()]'), '');
  return RegExp(r'^\+?[0-9]{8,15}$').hasMatch(compact);
}

Future<void> showFormWarning(BuildContext context, String message) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('輸入資料有誤'),
      content: Text(message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('確定'),
        ),
      ],
    ),
  );
}

class Project9GridBootstrap extends StatefulWidget {
  const Project9GridBootstrap({super.key});

  @override
  State<Project9GridBootstrap> createState() => _Project9GridBootstrapState();
}

class _Project9GridBootstrapState extends State<Project9GridBootstrap> {
  late final Future<void> _startup = _initialize();

  Future<void> _initialize() async {
    await Supabase.initialize(
      url: supabaseUrl,
      anonKey: supabaseKey,
    ).timeout(const Duration(seconds: 15));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '客戶名單總表',
      theme: appTheme(),
      home: FutureBuilder<void>(
        future: _startup,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('客戶名單總表 啟動中…'),
                  ],
                ),
              ),
            );
          }

          if (snapshot.hasError) {
            return StartupErrorPage(error: snapshot.error);
          }

          return const AuthGate();
        },
      ),
    );
  }
}

ThemeData appTheme() {
  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: bg,
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor:ink,foregroundColor:Colors.white,elevation:2),
    listTileTheme: const ListTileThemeData(iconColor:teal,textColor:ink,
      contentPadding:EdgeInsets.symmetric(horizontal:16,vertical:3)),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor:bg,
      shape:RoundedRectangleBorder(borderRadius:BorderRadius.vertical(top:Radius.circular(24)))),
    filledButtonTheme: FilledButtonThemeData(style:FilledButton.styleFrom(
      backgroundColor:teal,foregroundColor:Colors.white,minimumSize:const Size(48,46),
      shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14)))),
    chipTheme: const ChipThemeData(selectedColor:Color(0xFFCDEEE7),backgroundColor:Colors.white,side:BorderSide.none),

    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white, indicatorColor: Color(0xFFCCF2E9),
      surfaceTintColor: Colors.transparent, elevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFD8E2EA))),
    ),
    colorScheme: ColorScheme.fromSeed(seedColor: navy),
    appBarTheme: const AppBarTheme(
      foregroundColor:ink,titleTextStyle:TextStyle(color:ink,fontWeight:FontWeight.w800,fontSize:20),
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    cardTheme: const CardThemeData(
      shape:RoundedRectangleBorder(borderRadius:BorderRadius.all(Radius.circular(18))),
      margin:EdgeInsets.symmetric(vertical:4),
      color: Colors.white,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
  );
}

class StartupErrorPage extends StatelessWidget {
  const StartupErrorPage({super.key, required this.error});
  final Object? error;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        minimum: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 48),
                    const SizedBox(height: 16),
                    const Text(
                      '無法啟動 客戶名單總表',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Supabase 連線初始化沒有成功。請把下方訊息截圖給我。',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    SelectableText(
                      '$error',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (snapshot.data?.event == AuthChangeEvent.passwordRecovery) {
          return const ResetPasswordPage();
        }
        return Supabase.instance.client.auth.currentSession == null
            ? const LoginPage()
            : ShellPage(key: ValueKey(Supabase.instance.client.auth.currentUser?.id));
      },
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool registerMode = false;
  bool loading = false;
  DateTime? authCooldownUntil;

  String authErrorMessage(String message) {
    final m = message.toLowerCase();
    if (m.contains('email rate limit exceeded') || m.contains('rate limit')) {
      return '驗證信寄送次數已達系統上限，請稍後再試。若持續發生，請提高 Supabase Auth Email Rate Limit 或設定自有 SMTP。';
    }
    if (m.contains('user already registered')) {
      return '此 Email 已建立帳號，請改用登入。';
    }
    if (m.contains('invalid login credentials')) {
      return 'Email 或密碼錯誤。';
    }
    if (m.contains('email not confirmed')) {
      return 'Email 尚未完成驗證，請先至信箱點擊驗證連結。';
    }
    return message;
  }

  Future<void> submit() async {
    final now = DateTime.now();
    if (authCooldownUntil != null && now.isBefore(authCooldownUntil!)) {
      final seconds = authCooldownUntil!.difference(now).inSeconds + 1;
      toast('操作過於頻繁，請約 $seconds 秒後再試');
      return;
    }
    if (email.text.trim().isEmpty || password.text.length < 6) {
      toast('請輸入 Email，密碼至少 6 碼');
      return;
    }
    setState(() => loading = true);
    try {
      if (registerMode) {
        await Supabase.instance.client.auth.signUp(
          email: email.text.trim(),
          password: password.text,
        );
        toast('註冊完成，請至信箱驗證後登入');
      } else {
        await Supabase.instance.client.auth.signInWithPassword(
          email: email.text.trim(),
          password: password.text,
        );
      }
    } on AuthException catch (e) {
      if (e.message.toLowerCase().contains('rate limit')) {
        authCooldownUntil = DateTime.now().add(const Duration(seconds: 60));
      }
      toast(authErrorMessage(e.message));
    } catch (e) {
      toast('發生錯誤：$e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> resetPassword() async {
    final value = email.text.trim();
    if (value.isEmpty) {
      toast('請先輸入 Email');
      return;
    }
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        value,
        redirectTo: passwordRecoveryRedirect,
      );
      toast('密碼重設信已寄出，請到信箱點連結設定新密碼');
    } on AuthException catch (e) {
      if (e.message.toLowerCase().contains('rate limit')) {
        authCooldownUntil = DateTime.now().add(const Duration(seconds: 60));
      }
      toast(authErrorMessage(e.message));
    } catch (e) {
      toast('無法寄送重設信：$e');
    }
  }

  void toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                24,
                24,
                24,
                24,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 48).clamp(0.0,double.infinity).toDouble(),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 430),
                    child: Card(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const OceanPanel(child:Column(children:[
                              Icon(Icons.grid_view_rounded,color:Color(0xFF9BF0DA),size:42),
                              SizedBox(height:10),
                              FittedBox(child:Text('客戶名單總表',style:TextStyle(fontSize:26,fontWeight:FontWeight.w800))),
                            ])),
                            const SizedBox(height: 26),
                            TextField(
                              controller: email,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Email',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextField(
                              controller: password,
                              obscureText: true,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) {
                                if (!loading) submit();
                              },
                              decoration: const InputDecoration(
                                labelText: '密碼',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 20),
                            FilledButton(
                              onPressed: loading ? null : submit,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 30,
                                  vertical: 14,
                                ),
                                child: Text(
                                  loading
                                      ? '處理中…'
                                      : (registerMode ? '建立帳號' : '登入'),
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => setState(
                                () => registerMode = !registerMode,
                              ),
                              child: Text(
                                registerMode ? '已有帳號，改用登入' : '沒有帳號，建立帳號',
                              ),
                            ),
                            if (!registerMode)
                              TextButton(
                                onPressed: resetPassword,
                                child: const Text('忘記密碼'),
                              ),
                          ],
                        ),
                      ),
                    ),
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

class ResetPasswordPage extends StatefulWidget {
  const ResetPasswordPage({super.key});

  @override
  State<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<ResetPasswordPage> {
  final password = TextEditingController();
  final confirmPassword = TextEditingController();
  bool loading = false;
  bool obscure = true;

  @override
  void dispose() {
    password.dispose();
    confirmPassword.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final p1 = password.text;
    final p2 = confirmPassword.text;

    if (p1.length < 6) {
      toast('新密碼至少需要 6 碼');
      return;
    }
    if (p1 != p2) {
      toast('兩次輸入的密碼不一致');
      return;
    }

    setState(() => loading = true);
    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: p1),
      );
      toast('密碼修改完成，請重新登入');
      await Supabase.instance.client.auth.signOut();
    } on AuthException catch (e) {
      toast(e.message);
    } catch (e) {
      toast('密碼修改失敗：$e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        minimum: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock_reset, size: 58),
                    const SizedBox(height: 16),
                    const Text(
                      '設定新密碼',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '請輸入新的登入密碼',
                      style: TextStyle(color: Colors.black54),
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: password,
                      obscureText: obscure,
                      decoration: InputDecoration(
                        labelText: '新密碼',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => obscure = !obscure),
                          icon: Icon(
                            obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: confirmPassword,
                      obscureText: obscure,
                      onSubmitted: (_) => loading ? null : save(),
                      decoration: const InputDecoration(
                        labelText: '再次輸入新密碼',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: loading ? null : save,
                      icon: const Icon(Icons.save_outlined),
                      label: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 14,
                        ),
                        child: Text(loading ? '處理中…' : '儲存新密碼'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ShellPage extends StatefulWidget {
  const ShellPage({super.key});

  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> {
  late int index;
  final visited = <int>{};
  late List<Widget> pages=makePages();
  void _settingsChanged(){
    if(mounted)setState(()=>pages=makePages());
  }
  List<Widget> makePages() => [
    DashboardPage(),
    CustomersPage(),
    GridPage(),
    ProspectsPage(),
    RecruitmentPage(),
  ];

  @override
  void initState() {
    super.initState();
    index = shellIndexNotifier.value;
    visited.add(index);
    shellIndexNotifier.addListener(_syncIndex);
    Preferences.revision.addListener(_settingsChanged);
  }

  void _syncIndex() {
    if (!mounted) return;
    setState(() {
      index = shellIndexNotifier.value;
      visited.add(index);
    });
  }

  @override
  void dispose() {
    shellIndexNotifier.removeListener(_syncIndex);
    Preferences.revision.removeListener(_settingsChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tabs=pages;
    return Scaffold(
      body: IndexedStack(index: index, children: [
        for (int i = 0; i < tabs.length; i++)
          if (visited.contains(i)) TickerMode(enabled: index == i, child: tabs[i])
          else const SizedBox.shrink(),
      ]),
      bottomNavigationBar: mainNavigationBar(context, index),
    );
  }
}

NavigationBar mainNavigationBar(BuildContext context, int currentIndex) {
  return NavigationBar(
    selectedIndex: currentIndex,
    height: 72,
    onDestinationSelected: (value) {
      shellIndexNotifier.value = value;
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    },
    destinations: const [
      NavigationDestination(icon: Icon(Icons.home), label: '首頁'),
      NavigationDestination(icon: Icon(Icons.people), label: '客戶'),
      NavigationDestination(icon: Icon(Icons.grid_view), label: '九宮格'),
      NavigationDestination(icon: Icon(Icons.handshake_outlined), label: '經營'),
      NavigationDestination(icon: Icon(Icons.group_add_outlined), label: '增員'),
    ],
  );
}

// Recommendations made before a sale stay in prospects. Resolve their
// current grid owner without copying or rewriting historical records.
List<Map<String,dynamic>> _gridEntries(List<Map<String,dynamic>> customers,
    List<Map<String,dynamic>> contacts, List<Map<String,dynamic>> prospects) {
  final converted = <String,String>{
    for (final p in prospects)
      if (p['converted_customer_id'] != null) p['id'].toString(): p['converted_customer_id'].toString(),
    for (final c in customers)
      if (c['source_prospect_id'] != null) c['source_prospect_id'].toString(): c['id'].toString(),
  };
  final linked = {for (final c in contacts) c['id']};
  return [
    ...contacts,
    for (final p in prospects)
      if (p['referred_by_prospect_id'] != null && !linked.contains(p['source_contact_id']))
        {...p, '_prospect': true, 'category': p['source_category'],
          'customer_id': converted[p['referred_by_prospect_id']],
          'status': p['status'] == '已轉客戶' ? '已成交' : p['status']},
  ];
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage>
    with AutomaticKeepAliveClientMixin, _RefreshTab<DashboardPage> {
  @override
  int get tabIndex => 0;
  final repo = Repo();
  Map<String, int> counts = const {
    'customers': 0,
    'contacts': 0,
    'prospects': 0,
    'recruitments': 0,
  };
  List<Map<String, dynamic>> birthdays = [];
  double gridCompletion = 0;
  bool loading = true;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    stamp();
    final request = ++revision;
    try {
    final data = await Future.wait<List<Map<String, dynamic>>>([
      repo.list('customers'), repo.list('contacts'),
      repo.client.from('prospects').select('id,name,birthday,status,source_contact_id,source_category,referred_by_prospect_id,converted_customer_id').eq('user_id', repo.uid),
      repo.client.from('recruitments').select('id').eq('user_id', repo.uid),
    ]);
    if (!mounted || request != revision) return;
    final customers = data[0];
    final contacts = _gridEntries(customers, data[1], data[2]);
    final newCounts = {
      'customers': customers.length,
      'contacts': contacts.length,
      'prospects': data[2].where((e) => e['status'] != '已轉客戶').length,
      'recruitments': data[3].length,
    };
    final now = DateTime.now();

    const gridCategories = [
      '親戚',
      '同學',
      '鄰居',
      '同事',
      '前同事',
      '家人',
      '朋友',
      '社團',
    ];
    final ids = customers.map((e) => e['id']).toSet();
    final filledSlots = contacts.where((e) => ids.contains(e['customer_id']) &&
        gridCategories.contains(e['category'])).map((e) =>
        (e['customer_id'], e['category'])).toSet().length;
    final completion = customers.isEmpty
        ? 0.0
        : filledSlots / (customers.length * gridCategories.length);

    // 壽星區間：本月全部 + 下個月 1～5 日；同時納入成交客戶與九宮格人脈。
    final birthdayPool = <Map<String,dynamic>>[];
    final known = <String>{};
    final customerIds = <String>{};
    final contactIds = <String>{};
    final prospectIds = <String>{};
    for (final group in [customers, contacts]) {
      final primary = identical(group, customers);
      for (final row in group) {
        final date = DateTime.tryParse(textOf(row['birthday']));
        if (date == null) continue;
        final name = textOf(row['name']).replaceAll(RegExp(r'\s+'), '').toLowerCase();
        final id = textOf(row['id']);
        if (primary) {
          customerIds.add(id);
          if (row['source_contact_id'] != null) contactIds.add(textOf(row['source_contact_id']));
          if (row['source_prospect_id'] != null) prospectIds.add(textOf(row['source_prospect_id']));
        } else if (customerIds.contains(row['converted_customer_id']) ||
            (row['_prospect'] == true ? prospectIds : contactIds).contains(id)) {
          continue;
        }
        if (!known.add('${name.isEmpty ? id : name}|${date.year}|${date.month}|${date.day}')) continue;
        birthdayPool.add({...row, '_birthday_source': primary ? '成交客戶' : '九宮格'});
      }
    }
    final nextMonth = now.month == 12 ? 1 : now.month + 1;
    final upcoming = birthdayPool.where((row) {
      final raw = row['birthday']?.toString();
      final birthday = raw == null ? null : DateTime.tryParse(raw);
      if (birthday == null) return false;
      return birthday.month == now.month ||
          (birthday.month == nextMonth && birthday.day <= 5);
    }).toList()
      ..sort((a, b) {
        final ad = DateTime.tryParse(a['birthday']?.toString() ?? '');
        final bd = DateTime.tryParse(b['birthday']?.toString() ?? '');
        if (ad == null || bd == null) return 0;
        final ak = ad.month == now.month ? ad.day : 100 + ad.day;
        final bk = bd.month == now.month ? bd.day : 100 + bd.day;
        return ak.compareTo(bk);
      });

    if (!mounted) return;
    setState(() {
      counts = newCounts;
      birthdays = upcoming;
      gridCompletion = completion.clamp(0.0, 1.0);
      loading = false;
    });
    } catch (_) {
      if (request==revision) loadedAt=null;
      if (!mounted || request != revision) return;
      setState(() => loading = false);
      snack(context, '首頁更新失敗，請點右上角重新整理');
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final now = DateTime.now();
    final pct = (gridCompletion * 100).round();
    Widget metric(String key, String title, int tab) => Expanded(
      child: InkWell(
        onTap: () => shellIndexNotifier.value = tab,
        borderRadius: BorderRadius.circular(14),
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
          child: Column(children: [
            FittedBox(child: Text(loading ? '—' : '${counts[key]}',
              style: const TextStyle(color: Colors.white,fontWeight: FontWeight.w800,fontSize: 27))),
            FittedBox(child: Text(title, style: const TextStyle(color: Color(0xFFD5E7F4),fontSize: 14))),
          ])),
      ));
    return Scaffold(
      appBar: AppBar(title: const Text('客戶名單總表',style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(tooltip:'設定',icon:const Icon(Icons.settings_outlined),onPressed:() async {
            final saved=await Navigator.push<bool>(context,MaterialPageRoute(builder:(_)=>const SettingsPage()));
            if(saved==true && context.mounted)snack(context,'燈號與送禮級距已更新');
          }),
          IconButton(tooltip: '重新整理', onPressed: load,icon: const Icon(Icons.refresh_rounded)),
          IconButton(tooltip: '登出',onPressed: () => Supabase.instance.client.auth.signOut(),icon: const Icon(Icons.logout)),
        ]),
      body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760),
        child: RefreshIndicator(onRefresh: load,child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16,8,16,36),
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(14,18,14,14),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(22),
                gradient: const LinearGradient(colors: [navy,Color(0xFF135C70)], end: Alignment.bottomRight)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
                Padding(padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text('${now.month} 月 ${now.day} 日   /   名單概況',
                    style: const TextStyle(color: Colors.white,fontWeight: FontWeight.w700))),
                const SizedBox(height: 6),
                Row(children: [
                  metric('customers','成交客戶',1),metric('prospects','經營客戶',3),
                  metric('contacts','九宮格人脈',2),metric('recruitments','增員名單',4),
                ]),
                const Divider(color: Colors.white24),
                InkWell(onTap: () => shellIndexNotifier.value = 2,
                  child: Padding(padding: const EdgeInsets.fromLTRB(6,6,6,4),
                    child: Column(children: [
                      Row(children: [
                        const Expanded(child: Text('成交客戶九宮格完成度',style: TextStyle(color: Colors.white))),
                        Text(loading ? '—' : '$pct%',style: const TextStyle(color: Colors.white,fontWeight: FontWeight.bold)),
                        const Icon(Icons.chevron_right,color: Colors.white,size: 18),
                      ]),
                      const SizedBox(height: 9),
                      LinearProgressIndicator(value: loading ? null : gridCompletion,minHeight: 6,
                        borderRadius: BorderRadius.circular(8),backgroundColor: Colors.white24,color: const Color(0xFF80E4CD)),
                    ]))),
              ])),
            const SizedBox(height: 16),
            Row(children: [
              const Icon(Icons.cake_outlined,color: jade),
              const SizedBox(width: 8),
              const Expanded(child: Text('近期壽星',style: TextStyle(fontSize: 20,fontWeight: FontWeight.w800,color: navy))),
              TextButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GiftManagementPage())),
                icon: const Icon(Icons.card_giftcard_rounded,size: 18),label: const Text('送禮管理')),
            ]),
            const Text('本月及下月 5 日前',style: TextStyle(color: Color(0xFF516777))),
            const SizedBox(height: 10),
            if (loading) const LinearProgressIndicator()
            else if (birthdays.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(20),child: Text('這段期間沒有壽星')))
            else for (final b in birthdays) _BirthdayTile(row: b,now: now),
          ])))),
    );
  }
}

class _BirthdayTile extends StatelessWidget {
  const _BirthdayTile({required this.row,required this.now});
  final Map<String,dynamic> row;
  final DateTime now;
  @override
  Widget build(BuildContext context) {
    final date = DateTime.parse(textOf(row['birthday']));
    final today = date.month == now.month && date.day == now.day;
    return Card(margin: const EdgeInsets.only(bottom: 8),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14,vertical: 12),
        child: Row(children: [
          Container(width: 64,padding: const EdgeInsets.symmetric(horizontal: 5,vertical: 10),
            decoration: BoxDecoration(color: today ? jade : const Color(0xFFE4F5F0),borderRadius: BorderRadius.circular(12)),
            child: FittedBox(fit: BoxFit.scaleDown,child: Text(today ? '今天' : DateFormat('MM/dd').format(date),
              style: TextStyle(color: today ? Colors.white : jade,fontWeight: FontWeight.w800,fontSize: 16)))),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
            Text(textOf(row['name']),softWrap: true,style: const TextStyle(fontSize: 18,height: 1.45,fontWeight: FontWeight.w700,color: navy)),
            const SizedBox(height: 3),
            Text("${row['_birthday_source']}  ·  ${formatRocBirthday(row['birthday'])}",
              style: const TextStyle(fontSize: 14,height: 1.45,color: Color(0xFF536879))),
          ])),
        ])));
  }
}

class GridPage extends StatefulWidget {
  const GridPage({super.key});

  @override
  State<GridPage> createState() => _GridPageState();
}

class _GridPageState extends State<GridPage>
    with AutomaticKeepAliveClientMixin, _RefreshTab<GridPage> {
  @override
  int get tabIndex => 2;
  static const categories = [
    '親戚',
    '同學',
    '鄰居',
    '同事',
    '前同事',
    '家人',
    '朋友',
    '社團',
  ];

  final repo = Repo();
  List<Map<String,dynamic>> closed = [];
  List<Map<String,dynamic>> active = [];
  List<Map<String,dynamic>> contacts = [];
  bool prospectMode = false;
  bool loadingGrid = true;
  String? closedId;
  String? activeId;
  String? get selectedCustomerId => prospectMode ? activeId : closedId;
  set selectedCustomerId(String? id) {
    if (prospectMode) {activeId = id;} else {closedId = id;}
  }
  List<Map<String,dynamic>> get customers => prospectMode ? active : closed;
  String get kind => prospectMode ? '經營客戶' : '成交客戶';
  bool owns(Map<String,dynamic> e) => prospectMode
      ? e['customer_id'] == null && e['referred_by_prospect_id'] == activeId
      : e['customer_id'] == closedId;

  @override
  bool get wantKeepAlive => true;

  Map<String, dynamic>? get selectedCustomer {
    if (selectedCustomerId == null) return null;
    for (final c in customers) {
      if (c['id'].toString() == selectedCustomerId) return c;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    stamp();
    final request = ++revision;
    try {
      final data = await Future.wait([repo.list('customers'), repo.list('contacts'), repo.list('prospects')]);
      if (!mounted || request != revision) return;
      setState(() {
        closed = data[0];
        active = data[2].where((p) => p['status'] != '已轉客戶' && p['converted_customer_id'] == null).toList();
        contacts = _gridEntries(closed, data[1],data[2]);
        if (!closed.any((c) => c['id'] == closedId)) closedId = null;
        if (!active.any((p) => p['id'] == activeId)) activeId = null;
        loadingGrid = false;
      });
    } catch (_) {
      if (request==revision) loadedAt=null;
      if (!mounted || request != revision) return;
      setState(() => loadingGrid = false);
      snack(context, '九宮格更新失敗，請重新整理');
    }
  }

  int countFor(String category) {
    if (selectedCustomerId == null) return 0;
    return contacts
        .where((e) =>
            owns(e) &&
            e['category']?.toString() == category)
        .length;
  }

  Future<void> chooseCustomer() async {
    if (customers.isEmpty) {
      snack(context, loadingGrid ? '名單載入中' : '目前沒有$kind');
      return;
    }
    var query = '';
    final picked = await showModalBottomSheet<String?>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          final q = query.trim().toLowerCase();
          final filtered = customers.where((c) {
            if (q.isEmpty) return true;
            return textOf(c['name']).toLowerCase().contains(q) ||
                textOf(c['phone']).toLowerCase().contains(q);
          }).toList();
          return SizedBox(
            height: MediaQuery.of(context).size.height * .88,
            child: Padding(padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(children: [
                  Expanded(
                      child: Text('選擇$kind',
                          style: TextStyle(
                              fontSize: 22, fontWeight: FontWeight.w900))),
                  IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close)),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  autofocus: true,
                  onChanged: (v) => setSheetState(() => query = v),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: '搜尋姓名或電話',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.clear),
                title: const Text('清除選擇'),
                onTap: () => Navigator.pop(context, ''),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? Center(child: Text('找不到符合的$kind'))
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final c = filtered[index];
                          return ListTile(
                            title: Text(textOf(c['name'])),
                            trailing: selectedCustomerId == c['id'].toString()
                                ? const Icon(Icons.check)
                                : null,
                            onTap: () =>
                                Navigator.pop(context, c['id'].toString()),
                          );
                        },
                      ),
              ),
            ])),
          );
        },
      ),
    );
    if (!mounted || picked == null) return;
    setState(() => selectedCustomerId = picked.isEmpty ? null : picked);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final customer = selectedCustomer;
    final enabled = customer != null;
    final total = enabled ? contacts.where(owns).length : 0;
    final filled = enabled ? categories.where((c) => countFor(c) > 0).length : 0;
    Widget menu(bool mode,String title,int count) {
      final chosen = prospectMode == mode;
      return Expanded(child: Material(
        color: chosen ? navy : Colors.white, borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            setState(() => prospectMode = mode);
            if (!loadingGrid) chooseCustomer();
          },
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 16,horizontal: 8),
            child: FittedBox(fit: BoxFit.scaleDown,child: Row(mainAxisSize: MainAxisSize.min,children: [
              Text('$title  $count',style: TextStyle(fontSize: 16,fontWeight: FontWeight.w800,color: chosen ? Colors.white : navy)),
              Icon(Icons.expand_more_rounded,color: chosen ? Colors.white : navy),
            ]))),
        )));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('九宮格',style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          if (customer != null) IconButton(tooltip: '推薦樹狀圖',icon: const Icon(Icons.account_tree_outlined),
            onPressed: () => Navigator.push(context,MaterialPageRoute(builder: (_) => tree.ReferralTreePage(
              rootCustomer: prospectMode ? {...customer,'id':'p:${customer['id']}','_active':true} : customer)))),
          IconButton(tooltip: '重新整理',onPressed: load,icon: const Icon(Icons.refresh))]),
      body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 600),
        child: RefreshIndicator(
        onRefresh: load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 40),
          children: [
            Row(children: [menu(false,'成交客戶',closed.length),const SizedBox(width: 8),menu(true,'經營客戶',active.length)]),
            const SizedBox(height: 16),
            if (loadingGrid) const LinearProgressIndicator()
            else if (customer != null) OceanPanel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
                Text(textOf(customer['name']),style: const TextStyle(fontSize: 22,color: Colors.white,fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text('$kind  ·  已填 $filled / 8 格  ·  推薦 $total 人',style: const TextStyle(color: Color(0xFF9AF4DC),fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: filled / 8,color: Color(0xFF9AF4DC),backgroundColor: const Color(0x553C8494),borderRadius: BorderRadius.circular(6)),
              ]))
            else const Text('選擇上方名單或點中央格搜尋推薦人',textAlign: TextAlign.center,style: TextStyle(color: navy)),
            const SizedBox(height: 18),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 9,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: .91,
              ),
              itemBuilder: (context, index) {
                if (index == 4) {
                  return Card(
                    color: navy,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20)),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: chooseCustomer,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: FittedBox(fit: BoxFit.scaleDown,child: SizedBox(width: 100,child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                customer == null
                                    ? '點此選擇\n$kind'
                                    : textOf(customer['name']),
                                textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 16),
                              ),
                              if (customer != null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  '推薦 $total 人',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          ))),
                        ),
                      ),
                    ),
                  );
                }

                final categoryIndex = index < 4 ? index : index - 1;
                final category = categories[categoryIndex];
                final count = countFor(category);

                return Card(
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20)),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: !enabled
                        ? () {
                            chooseCustomer();
                          }
                        : () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ContactCategoryPage(
                                  category: category,
                                  customerId: selectedCustomerId!,
                                  prospectMode: prospectMode,
                                  inheritedIds: contacts.where((e) => owns(e) && e['_prospect'] == true && e['category'] == category)
                                      .map((e) => textOf(e['id'])).toList(),
                                  customerName: textOf(customer['name']),
                                ),
                              ),
                            );
                            await load();
                          },
                    child: Opacity(
                      opacity: enabled ? 1 : .45,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(category,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w900)),
                            const SizedBox(height: 6),
                            Text(enabled ? '$count 人' : '—',style: TextStyle(fontSize: 17,fontWeight: FontWeight.w800,color: count > 0 ? jade : navy)),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ))),
    );
  }
}

class ContactCategoryPage extends StatefulWidget {
  const ContactCategoryPage({
    super.key,
    required this.category,
    required this.customerId,
    required this.customerName,
    required this.prospectMode,
    required this.inheritedIds,
  });

  final String category;
  final String customerId;
  final String customerName;
  final bool prospectMode;
  final List<String> inheritedIds;

  @override
  State<ContactCategoryPage> createState() => _ContactCategoryPageState();
}

class _ContactCategoryPageState extends State<ContactCategoryPage> {
  final repo = Repo();
  List<Map<String, dynamic>> rows = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final request = ++categoryRevision;
    try {
      final results = await Future.wait<List<Map<String,dynamic>>>([
        if (!widget.prospectMode)
          repo.client.from('contacts').select().eq('user_id', repo.uid)
              .eq('customer_id',widget.customerId).eq('category',widget.category).order('created_at',ascending:false),
        if (widget.prospectMode)
          repo.client.from('prospects').select().eq('user_id',repo.uid)
              .eq('referred_by_prospect_id',widget.customerId).eq('source_category',widget.category).order('created_at',ascending:false)
        else if (widget.inheritedIds.isNotEmpty)
          repo.client.from('prospects').select().eq('user_id',repo.uid)
              .inFilter('id',widget.inheritedIds).eq('source_category',widget.category),
      ]);
      if (!mounted || categoryRevision != request) return;
      setState(() {
        rows = [
          if (!widget.prospectMode) ...results.first,
          if (widget.prospectMode || results.length > 1)
            for (final p in results.last)
              {...p, '_prospect': true, 'status': p['status']=='已轉客戶' ? '已成交' : p['status']},
        ];
        categoryLoading = false;
      });
    } catch (_) {
      if (!mounted || categoryRevision != request) return;
      setState(() => categoryLoading = false);
      snack(context,'推薦名單讀取失敗，請重新整理');
    }
  }

  int categoryRevision = 0;
  bool categoryLoading = true;

  Future<void> syncProspect(
    String contactId,
    Map<String, dynamic> values,
    Set<String> changed,
  ) async {
    final existing = await repo.prospectBySourceContact(contactId);
    final prospectValues = {
      'name': values['name'],
      'phone': values['phone'],
      'birthday': values['birthday'],
      'occupation': values['occupation'],
      'company': values['company'],
      'notes': values['notes'],
      'source_customer_id': widget.customerId,
      'source_contact_id': contactId,
      'source_category': widget.category,
      'referred_by_name': '${widget.customerName}${widget.category}',
      'status': existing?['status']?.toString() == '已轉客戶'
          ? '已轉客戶'
          : (values['status']?.toString() ?? '未聯絡'),
    };
    if (existing == null) {
      await repo.insert('prospects', prospectValues);
    } else if (existing['status'] != '已轉客戶') {
      if (changed.isNotEmpty) {
        await _checkedUpdate(repo, 'prospects', existing['id'].toString(), {
          for (final key in changed) key: prospectValues[key],
        });
      }
    }


  }

  Future<void> edit([Map<String, dynamic>? row]) async {
    String? status = row?['status']?.toString() == '已聯絡'
        ? '經營中'
        : (row?['status']?.toString() ?? '未聯絡');
    final name = TextEditingController(text: textOf(row?['name']));
    final phone = TextEditingController(text: textOf(row?['phone']));
    final birthday =
        TextEditingController(text: formatRocBirthday(row?['birthday']));
    final occupation = TextEditingController(text: textOf(row?['occupation']));
    final company = TextEditingController(text: textOf(row?['company']));
    final notes = TextEditingController(text: textOf(row?['notes']));

    bool saving = false;
    Map<String, dynamic>? persisted = row;
    bool partial = false;
    final changed = <String>{};
    final saved = await showModalBottomSheet<bool>(
      isDismissible: false,
      enableDrag: false,
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => PopScope(
          canPop: !saving,
          child: AbsorbPointer(absorbing: saving, child: Padding(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              children: [
                if (row == null)
                  addModalHeader(
                    context,
                    '新增${widget.category}推薦',
                    () => [
                      name.text,
                      phone.text,
                      birthday.text,
                      occupation.text,
                      company.text,
                      notes.text,
                    ].any((e) => e.trim().isNotEmpty),
                  )
                else
                  addModalHeader(context, '編輯推薦人脈', () => true),
                const SizedBox(height: 6),
                Text('推薦客戶：${widget.customerName}',
                    style: const TextStyle(color: Color(0xFF6E788D))),
                const SizedBox(height: 18),
                field(name, '姓名 *'),
                field(phone, '手機'),
                field(birthday, '生日（民國YYY-MM-DD）'),
                field(occupation, '職業'),
                field(company, '公司'),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(
                      labelText: '目前狀態', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: '未聯絡', child: Text('未聯絡')),
                    DropdownMenuItem(value: '經營中', child: Text('經營中')),
                    DropdownMenuItem(value: '待成交', child: Text('待成交')),
                    DropdownMenuItem(value: '已成交', child: Text('已成交')),
                  ],
                  onChanged: (value) => setSheetState(() => status = value),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: status == '已成交'
                          ? const Color(0xFFE5F4E9)
                          : status == '待成交'
                              ? const Color(0xFFFFF0DA)
                              : status == '未聯絡'
                                  ? const Color(0xFFFFE5E5)
                                  : const Color(0xFFE8EEF9),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(
                      '目前：${status ?? '未聯絡'}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: status == '已成交'
                            ? Colors.green.shade700
                            : status == '待成交'
                                ? Colors.orange.shade800
                                : status == '未聯絡'
                                    ? Colors.red.shade700
                                    : navy,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                field(notes, '備註', maxLines: 3),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                      '新增推薦後，會自動加入「經營」名單。',
                      style: TextStyle(color: Color(0xFF6E788D)),
                    ),
                  ),
                ),
                FilledButton(
                  onPressed: saving ? null : () async {
                    if (saving) return;
                      if (name.text.trim().isEmpty) {
                        await showFormWarning(context, '姓名為必填欄位。');
                        return;
                      }
                      if (!isValidPhoneInput(phone.text)) {
                        await showFormWarning(context, '手機格式不正確，請重新輸入。');
                        return;
                      }
                      if (normalizeBirthdayInput(birthday.text) ==
                          '__INVALID__') {
                        await showFormWarning(
                            context, '生日格式不正確。請輸入民國年，例如 81-12-24 或 081-12-24。');
                        return;
                      }
                  setSheetState(() => saving = true);
                  try {
                    final values = <String, dynamic>{
                      'customer_id': widget.customerId,
                      'name': name.text.trim(),
                      'category': widget.category,
                      'status': status ?? '未聯絡',
                      'phone': blank(phone.text),
                      'birthday': normalizeBirthdayInput(birthday.text),
                      'occupation': blank(occupation.text),
                      'company': blank(company.text),
                      'notes': blank(notes.text),
                    };
                    final previous = persisted;
                    if (widget.prospectMode || previous?['_prospect'] == true) {
                      values.remove('customer_id');
                      values.remove('category');
                      values['source_category'] = widget.category;
                      if (previous == null) {
                        values['referred_by_prospect_id'] = widget.customerId;
                        values['referred_by_name'] = '${widget.customerName}${widget.category}';
                        final created = await repo.insertReturning('prospects',values);
                        persisted = {...created, '_prospect':true};
                      } else {
                        if (previous['converted_customer_id'] != null) values.remove('status');
                        await _checkedUpdate(repo,'prospects',textOf(previous['id']),values);
                        persisted = {...previous,...values};
                      }
                    } else {
                    for (final key in ['name','phone','birthday','occupation','company','notes','status']) {
                      if (previous == null || previous[key] != values[key]) changed.add(key);
                    }
                    if (previous == null) {
                      persisted = await repo.insertReturning('contacts', values);
                    } else {
                      await _checkedUpdate(repo, 'contacts', previous['id'].toString(), values);
                      persisted = {...previous, ...values};
                    }
                    partial = true;
                    await syncProspect(persisted!['id'].toString(), values, changed);
                    }
                  } catch (_) {
                    if (!context.mounted) return;
                    setSheetState(() => saving = false);
                    await showFormWarning(context, partial
                        ? '九宮格已儲存，經營同步失敗。請在這裡再按一次儲存。'
                        : '無法確認儲存結果，請檢查連線及欄位。若是新增，請先確認名單。');
                    return;
                  }
                  if (context.mounted) Navigator.pop(context, true);
                },
                child: Text(saving ? '儲存中…' : '儲存')),
              ],
            ),
          ),
        ),
      ),
        )),

    );
    if ((saved != true && !partial) || !mounted) return;
    try {
      await load();
    } catch (_) {
      if (mounted) snack(context, '請重新整理名單');
    }
    if (!mounted || saved != true) return;
    final contact = persisted!;
    snack(context, '已儲存，目前狀態為「${status ?? '未聯絡'}」');
    if (status == '已成交' && contact['converted_customer_id'] == null) {
      await convertToCustomer(contact);
    }
  }

  Future<void> convertToCustomer(Map<String, dynamic> row) async {
    if (row['converted_customer_id'] != null) {
      if (mounted) snack(context, '這位推薦人已經轉為客戶');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('轉為成交客戶'),
        content: Text('將「${textOf(row['name'])}」加入成交客戶名單？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('確認轉入')),
        ],
      ),
    );
    if (ok != true) return;

    final customer = await repo.insertReturning('customers', {
      'name': textOf(row['name']),
      'phone': row['phone'],
      'birthday': row['birthday'],
      'occupation': row['occupation'],
      'company': row['company'],
      'notes': row['notes'],
      'closed_date': DateTime.now().toIso8601String().split('T').first,
      if (!widget.prospectMode) 'referred_by_customer_id': widget.customerId,
      if (row['_prospect'] == true) 'source_prospect_id': row['id'].toString()
      else 'source_contact_id': row['id'].toString(),
    });

    if (row['_prospect'] == true) {
      await _checkedUpdate(repo,'prospects',textOf(row['id']),{
        'status':'已轉客戶','converted_customer_id':customer['id'],
      });
      if (mounted) snack(context,'已轉入成交客戶，推薦關係已保留');
      await load();
      return;
    }
    await repo.update('contacts', row['id'].toString(), {
      'status': '已成交',
      'converted_customer_id': customer['id'].toString(),
    });
    final prospect = await repo.prospectBySourceContact(row['id'].toString());
    if (prospect != null) {
      await repo.update('prospects', prospect['id'].toString(), {
        'status': '已轉客戶',
        'converted_customer_id': customer['id'].toString(),
      });
    }
    if (mounted) snack(context, '已轉入成交客戶，推薦關係已保留');
    await load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: mainNavigationBar(context, 2),
      appBar: AppBar(title: Text('${widget.customerName}｜${widget.category}'),
        actions: [IconButton(onPressed: load,icon: const Icon(Icons.refresh))]),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => edit(),
          icon: const Icon(Icons.person_add),
          label: const Text('新增推薦')),
      body: categoryLoading ? const Center(child: CircularProgressIndicator()) : rows.isEmpty
          ? Center(
              child: Text('${widget.customerName}目前沒有「${widget.category}」推薦人脈'))
          : RefreshIndicator(
              onRefresh: load,
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                itemCount: rows.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final row = rows[index];
                  final converted = row['converted_customer_id'] != null;
                  return Card(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20)),
                    child: ListTile(
                      onTap: () => edit(row),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              textOf(row['name']),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w900),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: converted || textOf(row['status']) == '已成交'
                                  ? const Color(0xFFE5F4E9)
                                  : textOf(row['status']) == '待成交'
                                      ? const Color(0xFFFFF0DA)
                                      : (textOf(row['status']).trim().isEmpty ||
                                              textOf(row['status']).trim() ==
                                                  '未聯絡')
                                          ? const Color(0xFFFFE5E5)
                                          : const Color(0xFFE8EEF9),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Text(
                              converted ? '已成交' : textOf(row['status']),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: converted ||
                                        textOf(row['status']) == '已成交'
                                    ? Colors.green.shade700
                                    : textOf(row['status']) == '待成交'
                                        ? Colors.orange.shade800
                                        : (textOf(row['status'])
                                                    .trim()
                                                    .isEmpty ||
                                                textOf(row['status']).trim() ==
                                                    '未聯絡')
                                            ? Colors.red.shade700
                                            : navy,
                              ),
                            ),
                          ),
                        ],
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) async {
                          if (value == 'edit') {
                            await edit(row);
                          } else if (value == 'convert') {
                            await convertToCustomer(row);
                          } else {
                            await confirmDelete(context, () async {
                              if (row['_prospect'] == true) {
                                await _checkedUpdate(repo,'prospects',textOf(row['id']),{'referred_by_prospect_id': null});
                              } else {
                                await repo.remove('contacts',row['id'].toString());
                              }
                              await load();
                            });
                          }
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(value: 'edit', child: Text('編輯')),
                          if (!converted)
                            const PopupMenuItem(
                                value: 'convert', child: Text('轉為成交客戶')),
                          PopupMenuItem(value: 'delete', child: Text(row['_prospect']==true ? '移出九宮格' : '刪除')),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

class ProspectsPage extends StatefulWidget {
  const ProspectsPage({super.key});
  @override
  State<ProspectsPage> createState() => _ProspectsPageState();
}

class _ProspectsPageState extends State<ProspectsPage>
    with AutomaticKeepAliveClientMixin, _RefreshTab<ProspectsPage> {
  @override
  int get tabIndex => 3;
  final repo = Repo();
  final search = TextEditingController();
  List<Map<String, dynamic>> rows = [];
  @override
  bool get wantKeepAlive => true;
  @override
  void initState() {
    super.initState();
    load();
  }

  Map<String, DateTime> latest = {};
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> load() async {
    stamp();
    final request = ++revision;
    try {
      final data = await Future.wait([repo.list('prospects'), repo.dates('engagement_logs','prospect_id,engaged_on,engaged_at')]);
      if (!mounted || request != revision) return;
      final dates = <String, DateTime>{};
      for (final e in data[1]) {
        final id = e['prospect_id'].toString();
        final d = parseAnyDate(e['engaged_on'] ?? e['engaged_at']);
        if (d != null && (dates[id] == null || d.isAfter(dates[id]!))) dates[id] = d;
      }
      setState(() {
        rows = data[0];
        latest = dates;
      });
    } catch (_) {
      if(request==revision) loadedAt=null;
      if (mounted && request == revision) snack(context, '名單更新失敗，請重新整理');
    }
  }

  DateTime? lastProgressFor(Map<String, dynamic> row) =>
      latest[row['id'].toString()] ?? parseAnyDate(row['created_at']);

  Future<void> edit([Map<String, dynamic>? row]) async {
    final name = TextEditingController(text: textOf(row?['name']));
    final phone = TextEditingController(text: textOf(row?['phone']));
    final lineId = TextEditingController(text: textOf(row?['line_id']));
    final birthday = TextEditingController(text: formatRocBirthday(row?['birthday']));
    final occupation = TextEditingController(text: textOf(row?['occupation']));
    final company = TextEditingController(text: textOf(row?['company']));
    final family = TextEditingController(text: textOf(row?['family_status']));
    final notes = TextEditingController(text: textOf(row?['notes']));
    int priority = int.tryParse(textOf(row?['priority'])) ?? 0;

    String status =
        textOf(row?['status']).isEmpty ? '未聯絡' : textOf(row?['status']);

    // 舊資料「待成交」自動轉成新名稱「待成交」
    if (status == '待成交') {
      status = '待成交';
    }

    String sourceType = textOf(row?['source_category']).isEmpty
        ? '自行新增'
        : textOf(row?['source_category']);
    final referredBy = TextEditingController(
      text: textOf(row?['referred_by_name']),
    );
    const sourceOptions = [
      '自行新增',
      '親戚',
      '同學',
      '鄰居',
      '同事',
      '前同事',
      '家人',
      '朋友',
      '社團',
      '其他',
    ];
    if (!sourceOptions.contains(sourceType)) {
      sourceType = '其他';
    }
    bool saving = false;
    Map<String, dynamic>? persisted = row;
    bool partial = false;
    final changed = <String>{};
    final saved = await showModalBottomSheet<bool>(
      isDismissible: false,
      enableDrag: false,
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => PopScope(
          canPop: !saving,
          child: AbsorbPointer(absorbing: saving, child: Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 24),
        child: SingleChildScrollView(
            child: Column(children: [
          if (row == null)
            addModalHeader(
              context,
              '新增經營名單',
              () => [
                name.text,
                phone.text,
                lineId.text,
                birthday.text,
                occupation.text,
                company.text,
                family.text,
                notes.text
              ].any((e) => e.trim().isNotEmpty),
            )
          else
            addModalHeader(context, '編輯經營名單', () => true),
                const SizedBox(height: 18),
          field(name, '姓名 *'),
          field(phone, '手機'),
          field(lineId, 'LINE ID'),
          field(birthday, '生日（民國YYY-MM-DD）'),
          field(occupation, '職業'),
          field(company, '公司'),
          field(family, '家庭狀況'),
          DropdownButtonFormField<String>(
            initialValue: sourceType,
            decoration: const InputDecoration(
              labelText: '來源',
              border: OutlineInputBorder(),
            ),
            items: sourceOptions
                .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                .toList(),
            onChanged: row?['referred_by_prospect_id'] != null || row?['source_contact_id'] != null ? null : (value) {
              if (value != null) setSheetState(() => sourceType = value);
            },
          ),
          const SizedBox(height: 12),
          if (sourceType != '自行新增') field(referredBy, '來源'),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: priority >= 1 && priority <= 5 ? priority : null,
            decoration: const InputDecoration(
              labelText: '成交機會',
              border: OutlineInputBorder(),
            ),
            items: List.generate(
              5,
              (index) {
                final value = index + 1;
                return DropdownMenuItem<int>(
                  value: value,
                  child: Text(
                    '${'★' * value}${'☆' * (5 - value)}',
                  ),
                );
              },
            ),
            onChanged: (value) {
              if (value != null) priority = value;
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: [
              '未聯絡',
              '經營中',
              '待成交',
              '已成交',
            ].contains(status)
                ? status
                : '未聯絡',
            decoration: const InputDecoration(
              labelText: '狀態',
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(
                value: '未聯絡',
                child: Text('未聯絡'),
              ),
              DropdownMenuItem(
                value: '經營中',
                child: Text('經營中'),
              ),
              DropdownMenuItem(
                value: '待成交',
                child: Text('待成交'),
              ),
              DropdownMenuItem(
                value: '已成交',
                child: Text('已成交'),
              ),
            ],
            onChanged: (value) {
              if (value != null) {
                status = value;
              }
            },
          ),
          const SizedBox(height: 12),
          field(notes, '備註', maxLines: 4),
          FilledButton(
                  onPressed: saving ? null : () async {
                    if (saving) return;
                if (name.text.trim().isEmpty) {
                  await showFormWarning(context, '姓名為必填欄位。');
                  return;
                }
                if (!isValidPhoneInput(phone.text)) {
                  await showFormWarning(context, '手機格式不正確，請重新輸入。');
                  return;
                }
                final birthdayCheck = normalizeBirthdayInput(birthday.text);
                if (birthdayCheck == '__INVALID__') {
                  await showFormWarning(
                    context,
                    '生日格式不正確。請輸入民國年，例如 81-12-24；也可輸入西元 1981-12-24。',
                  );
                  return;
                }
                  setSheetState(() => saving = true);
                  try {
                    final values = <String, dynamic>{
                      'name': name.text.trim(),
                      'phone': blank(phone.text),
                      'line_id': blank(lineId.text),
                      'birthday': normalizeBirthdayInput(birthday.text),
                      'occupation': blank(occupation.text),
                      'company': blank(company.text),
                      'family_status': blank(family.text),
                      'source_category': sourceType,
                      'referred_by_name':
                          sourceType == '自行新增' ? '自行新增' : blank(referredBy.text),
                      'priority': priority,
                      'notes': blank(notes.text),
                      'status': status,
                    };
                    final previous = persisted;
                    for (final key in ['name','phone','birthday','occupation','company','notes','status']) {
                      if (previous == null || previous[key] != values[key]) changed.add(key);
                    }
                    if (previous == null) {
                      persisted = await repo.insertReturning('prospects', values);
                    } else {
                      await _checkedUpdate(repo, 'prospects', previous['id'].toString(), values);

                      final contactId = textOf(previous['source_contact_id']);
                      if (contactId.isNotEmpty && changed.isNotEmpty) {
                        partial = true;
                        await _checkedUpdate(repo, 'contacts', contactId, {
                          for (final key in changed) key: values[key],
                        });
                      }
                    }
                  } catch (_) {
                    if (!context.mounted) return;
                    setSheetState(() => saving = false);
                    await showFormWarning(context, partial
                        ? '經營已儲存，九宮格同步失敗。請在這裡再按一次儲存。'
                        : '無法確認儲存結果，請檢查連線及欄位。若是新增，請先確認名單。');
                    return;
                  }
                  if (context.mounted) Navigator.pop(context, true);
                },
                child: Text(saving ? '儲存中…' : '儲存')),
        ])),
      ),
        )),
      ),
    );
    if ((saved != true && !partial) || !mounted) return;
    try {
      await load();
    } catch (_) {
      if (mounted) snack(context, '請重新整理名單');
    }
    if (!mounted || saved != true) return;
    snack(context, '經營名單已更新');
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final k = search.text.trim().toLowerCase();
    final active = rows.where((e) => e['status'] != '已轉客戶').where((e) {
      final h = [
        e['name'],
        e['phone'],
        e['occupation'],
        e['company'],
        e['notes'],
        e['referred_by_name']
      ].whereType<Object>().join(' ').toLowerCase();
      return k.isEmpty || h.contains(k);
    }).toList()
      ..sort((a, b) {
        final pa = int.tryParse(textOf(a['priority'])) ?? 0;
        final pb = int.tryParse(textOf(b['priority'])) ?? 0;

        final byPriority = pb.compareTo(pa);
        if (byPriority != 0) return byPriority;

        final la = followUpLightFor(lastProgressFor(a));
        final lb = followUpLightFor(lastProgressFor(b));
        final byLight = followUpPriority(la).compareTo(followUpPriority(lb));
        if (byLight != 0) return byLight;

        final da = lastProgressFor(a) ?? DateTime.fromMillisecondsSinceEpoch(0);
        final db = lastProgressFor(b) ?? DateTime.fromMillisecondsSinceEpoch(0);
        return da.compareTo(db);
      });
    return Scaffold(
      appBar: AppBar(title: const Text('經營')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => edit(),
          icon: const Icon(Icons.person_add_alt_1),
          label: const Text('新增經營')),
      body: Column(children: [
        ContactSearch(controller:search,onChange:()=>setState((){}),
          count:active.length,title:'經營',lights:List.generate(3,(i)=>active.where((r)=>followUpLightFor(lastProgressFor(r)).index==i).length)),
        Expanded(
            child: active.isEmpty
                ? const Center(child: Text('目前沒有經營名單'))
                : RefreshIndicator(
                    onRefresh: load,
                    child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
                        itemCount: active.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final row = active[index];
                          final referredByName =
                              textOf(row['referred_by_name']).isNotEmpty
                                  ? textOf(row['referred_by_name'])
                                  : (textOf(row['source_category']).isEmpty
                                      ? '自行新增'
                                      : textOf(row['source_category']));
                          return Card(
                              child: ListTile(
                            onTap: () async {
                              await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          ProspectDetailPage(prospect: row)));
                              await load();
                            },
                            title: Row(children: [
                              followUpDot(
                                followUpLightFor(lastProgressFor(row)),
                                size: 10,
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  nameWithRocBirthday(
                                      row['name'], row['birthday']),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w900),
                                ),
                              ),
                              if (textOf(row['status']).isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Builder(
                                  builder: (context) {
                                    final statusPriorityValue =
                                        int.tryParse(textOf(row['priority'])) ??
                                            0;
                                    final statusStarCount =
                                        statusPriorityValue.clamp(0, 5);
                                    final statusStars =
                                        List.filled(statusStarCount, '★')
                                            .join();

                                    return SizedBox(
                                      width: 92,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Align(
                                            alignment: Alignment.centerRight,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: textOf(row['status']) ==
                                                        '待成交'
                                                    ? const Color(0xFFFFF0DA)
                                                    : textOf(row['status']) ==
                                                            '已成交'
                                                        ? const Color(
                                                            0xFFE5F4E9)
                                                        : textOf(row[
                                                                    'status']) ==
                                                                '未聯絡'
                                                            ? const Color(
                                                                0xFFFFE5E5)
                                                            : const Color(
                                                                0xFFE8EEF9),
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                              ),
                                              child: Text(
                                                textOf(row['status']).isEmpty
                                                    ? '經營中'
                                                    : textOf(row['status']),
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w800,
                                                  color: textOf(
                                                              row['status']) ==
                                                          '待成交'
                                                      ? Colors.orange.shade800
                                                      : textOf(row['status']) ==
                                                              '已成交'
                                                          ? Colors
                                                              .green.shade700
                                                          : textOf(row[
                                                                      'status']) ==
                                                                  '未聯絡'
                                                              ? Colors
                                                                  .red.shade700
                                                              : navy,
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (statusStarCount > 0)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  top: 3, right: 6),
                                              child: SizedBox(
                                                width: 86,
                                                child: Align(
                                                  alignment:
                                                      Alignment.centerRight,
                                                  child: Text(
                                                    statusStars,
                                                    textAlign: TextAlign.right,
                                                    maxLines: 1,
                                                    softWrap: false,
                                                    style: const TextStyle(
                                                      fontSize: 15,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      height: 1,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ]),
                            subtitle: Builder(
                              builder: (context) {
                                int.tryParse(textOf(row['priority'])) ?? 0;

                                return Text([
                                  textOf(row['phone']),
                                  '來源：$referredByName',
                                ].where((e) => e.isNotEmpty).join('\n'));
                              },
                            ),
                            trailing: PopupMenuButton<String>(
                              padding: EdgeInsets.zero,
                              iconSize: 20,
                              onSelected: (v) async {
                                if (v == 'edit') {
                                  await edit(row);
                                } else if (v == 'delete') {
                                  await confirmDelete(context, () async {
                                    await repo.remove(
                                      'prospects',
                                      row['id'].toString(),
                                    );
                                    await load();
                                  });
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text('編輯'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('刪除'),
                                ),
                              ],
                            ),
                          ));
                        }))),
      ]),
    );
  }
}

class ProspectDetailPage extends StatefulWidget {
  const ProspectDetailPage({super.key, required this.prospect});
  final Map<String, dynamic> prospect;
  @override
  State<ProspectDetailPage> createState() => _ProspectDetailPageState();
}

class _ProspectDetailPageState extends State<ProspectDetailPage> {
  final repo = Repo();
  final search = TextEditingController();
  List<Map<String, dynamic>> logs = [];
  String get prospectId => widget.prospect['id'].toString();
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final x = await repo.engagementLogs(prospectId);
    if (mounted) setState(() => logs = x);
  }

  Future<void> addLog() => _writeLog(null);

  Future<void> editLog(Map<String, dynamic> row) => _writeLog(row);

  Future<void> _writeLog(Map<String, dynamic>? row) async {
    final initialDate = row == null
        ? DateFormat('yyyy-MM-dd').format(DateTime.now())
        : formatDateOnly(row['engaged_on'] ?? row['engaged_at']);
    final when = TextEditingController(text: initialDate);
    final status = TextEditingController(text: textOf(row?['status_note']));
    final content = TextEditingController(text: textOf(row?['content']));
    bool saving = false;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, redraw) {
          Future<void> submit() async {
            if (saving) return;
            final date = parseFormDate(when.text);
            if (date == null) {
              await showFormWarning(context, '請輸入有效的西元日期，例如 2026-12-18。');
              return;
            }
            if (content.text.trim().isEmpty) {
              await showFormWarning(context, '請輸入經營內容。');
              return;
            }
            redraw(() => saving = true);
            try {
              final now = DateTime.now();
              final values = <String, dynamic>{
                'engaged_on': DateFormat('yyyy-MM-dd').format(date),
                if (row == null || when.text != initialDate)
                  'engaged_at': DateTime(date.year, date.month, date.day,
                      now.hour, now.minute, now.second).toUtc().toIso8601String(),
                'status_note': blank(status.text),
                'content': content.text.trim(),
              };
              if (row == null) {
                await repo.insert('engagement_logs', {...values, 'prospect_id': prospectId});
              } else {
                await _checkedUpdate(repo, 'engagement_logs', row['id'].toString(), values);
              }
            } catch (_) {
              if (!context.mounted) return;
              redraw(() => saving = false);
              await showFormWarning(context, '無法確認儲存結果，請檢查網路連線。');
              return;
            }
            if (context.mounted) Navigator.pop(context, true);
          }

          return PopScope(
            canPop: !saving,
            child: AbsorbPointer(
              absorbing: saving,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(20, 20, 20,
                    MediaQuery.of(context).viewInsets.bottom + 24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  addModalHeader(context, row == null ? '新增經營紀錄' : '修改經營紀錄',
                    () => when.text != initialDate ||
                        status.text != textOf(row?['status_note']) ||
                        content.text != textOf(row?['content'])),
                  const SizedBox(height: 18),
                  field(when, '經營日期（YYYY-MM-DD）'),
                  field(status, '目前經營狀況'),
                  field(content, '經營備註 / 內容 *', maxLines: 5),
                  FilledButton(
                    onPressed: saving ? null : submit,
                    child: Text(saving ? '儲存中…' : row == null ? '儲存本次紀錄' : '儲存修改'),
                  ),
                ]),
              ),
            ),
          );
        },
      ),
    );
    if (!mounted || saved != true) return;
    try {
      await load();
      if (mounted) snack(context, row == null ? '經營紀錄已新增' : '經營紀錄已修改');
    } catch (_) {
      if (mounted) snack(context, '已儲存，請重新開啟名單查看');
    }
  }

  Future<void> convert() async {
    final p = widget.prospect;
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('轉為成交客戶'),
                content:
                    Text('將「${textOf(p['name'])}」轉入客戶名單？\n原推薦關係與經營紀錄都會保留。'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('取消')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('轉入客戶')),
                ]));
    if (ok != true) return;
    final c = await repo.insertReturning('customers', {
      'name': textOf(p['name']),
      'phone': p['phone'],
      'line_id': p['line_id'],
      'birthday': p['birthday'],
      'occupation': p['occupation'],
      'company': p['company'],
      'family_status': p['family_status'],
      'notes': p['notes'],
      'closed_date': DateTime.now().toIso8601String().split('T').first,
      'source_prospect_id': prospectId,
      'referred_by_customer_id': p['source_customer_id'],
      'source_contact_id': p['source_contact_id'],
    });
    await repo.update('prospects', prospectId,
        {'status': '已轉客戶', 'converted_customer_id': c['id'].toString()});
    final contactId = textOf(p['source_contact_id']);
    if (contactId.isNotEmpty) {
      await repo.update('contacts', contactId,
          {'status': '已成交', 'converted_customer_id': c['id'].toString()});
    }
    if (mounted) {
      snack(context, '已加入成交客戶，推薦鏈已保留');
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.prospect;
    final k = search.text.trim().toLowerCase();
    final filtered = logs
        .where((e) =>
            k.isEmpty ||
            [e['content'], e['status_note'], e['engaged_on']]
                .whereType<Object>()
                .join(' ')
                .toLowerCase()
                .contains(k))
        .toList();

    // 經營歷程顯示排序：最新新增永遠在最上面
    filtered.sort((a, b) {
      DateTime recordTime(Map<String, dynamic> e) {
        return DateTime.tryParse(textOf(e['created_at'])) ??
            parseAnyDate(e['engaged_at']) ??
            parseAnyDate(e['engaged_on']) ??
            parseAnyDate(e['created_at']) ??
            DateTime.fromMillisecondsSinceEpoch(0);
      }

      final result = recordTime(b).compareTo(recordTime(a));
      if (result != 0) return result;

      return textOf(b['id']).compareTo(textOf(a['id']));
    });

    return Scaffold(
      appBar: AppBar(title: Text(textOf(p['name']))),
      bottomNavigationBar: mainNavigationBar(context, 3),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: addLog,
          icon: const Icon(Icons.add_comment_outlined),
          label: const Text('新增經營紀錄')),
      body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
          children: [
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(children: [
                      OceanPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                        Text('經營紀錄  ·  ${logs.length} 筆',style:const TextStyle(color:Colors.white70)),
                        const SizedBox(height:6),
                        Text(textOf(p['name']),style:const TextStyle(fontSize:22,fontWeight:FontWeight.w800)),
                      ])),
                      const SizedBox(height:12),
                      infoRow('手機', textOf(p['phone'])),
                      infoRow('LINE', textOf(p['line_id'])),
                      infoRow('生日', formatRocBirthday(p['birthday'])),
                      infoRow('職業', textOf(p['occupation'])),
                      infoRow('公司', textOf(p['company'])),
                      infoRow('家庭', textOf(p['family_status'])),
                      infoRow(
                        '來源',
                        textOf(p['referred_by_name']).isNotEmpty
                            ? textOf(p['referred_by_name'])
                            : (textOf(p['source_category']).isEmpty
                                ? '自行新增'
                                : textOf(p['source_category'])),
                      ),
                      infoRow('備註', textOf(p['notes'])),
                    ]))),
            Card(
              child: ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: const Text(
                  '目前狀態',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
                trailing: Text(
                  textOf(p['status']).isEmpty ? '未聯絡' : textOf(p['status']),
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: textOf(p['status']) == '待成交'
                        ? Colors.orange.shade800
                        : textOf(p['status']) == '已成交'
                            ? Colors.green.shade700
                            : textOf(p['status']) == '未聯絡'
                                ? Colors.red.shade700
                                : navy,
                  ),
                ),
              ),
            ),
            followUpStatusCard(
              logs
                  .map((e) => parseAnyDate(e['engaged_on'] ?? e['engaged_at']))
                  .whereType<DateTime>()
                  .fold<DateTime?>(
                    parseAnyDate(p['created_at']),
                    (latest, d) =>
                        latest == null || d.isAfter(latest) ? d : latest,
                  ),
            ),
            FilledButton.icon(
                onPressed: convert,
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('轉為成交客戶')),
            const SizedBox(height: 14),
            TextField(
                controller: search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                    labelText: '搜尋經營紀錄',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder())),
            sectionTitle('經營歷程 ${logs.length} 筆'),
            if (filtered.isEmpty)
              const Card(
                  child: Padding(
                      padding: EdgeInsets.all(18), child: Text('尚無符合的經營紀錄'))),
            ...filtered.map((e) => SizedBox(
                height: 92,
                child: Card(
                    child: ListTile(
                  onTap: () => editLog(e),
                  leading: const Icon(Icons.history),
                  title: Text(
                    textOf(e['content']),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    [
                      formatDateOnly(e['engaged_on'] ?? e['engaged_at']),
                      textOf(e['status_note'])
                    ].where((x) => x.isNotEmpty).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) async {
                      if (value == 'edit') {
                        await editLog(e);
                      } else if (value == 'delete') {
                        await confirmDelete(context, () async {
                          await repo.remove(
                              'engagement_logs', e['id'].toString());
                          await load();
                        });
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('修改')),
                      PopupMenuItem(value: 'delete', child: Text('刪除')),
                    ],
                  ),
                )))),
          ]),
    );
  }
}

class RecruitmentPage extends StatefulWidget {
  const RecruitmentPage({super.key});
  @override
  State<RecruitmentPage> createState() => _RecruitmentPageState();
}

class _RecruitmentPageState extends State<RecruitmentPage>
    with AutomaticKeepAliveClientMixin, _RefreshTab<RecruitmentPage> {
  @override
  int get tabIndex=>4;
  final repo = Repo();
  final search = TextEditingController();
  List<Map<String, dynamic>> rows = [];
  @override
  bool get wantKeepAlive => true;
  @override
  void initState() {
    super.initState();
    load();
  }


  Map<String, DateTime> latest = {};
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> load() async {
    stamp();
    final request = ++revision;
    try {
      final data = await Future.wait([repo.list('recruitments'), repo.dates('recruitment_logs','recruitment_id,recruited_on')]);
      if (!mounted || request != revision) return;
      final dates = <String, DateTime>{};
      for (final e in data[1]) {
        final id = e['recruitment_id'].toString();
        final d = parseAnyDate(e['recruited_on']);
        if (d != null && (dates[id] == null || d.isAfter(dates[id]!))) dates[id] = d;
      }
      setState(() {
        rows = data[0];
        latest = dates;
      });
    } catch (_) {
      if(request==revision) loadedAt=null;
      if (mounted && request == revision) snack(context, '名單更新失敗，請重新整理');
    }
  }

  DateTime? lastProgressFor(Map<String, dynamic> row) =>
      latest[row['id'].toString()] ?? parseAnyDate(row['created_at']);

  Future<void> edit([Map<String, dynamic>? row]) async {
    final name = TextEditingController(text: textOf(row?['name']));
    final phone = TextEditingController(text: textOf(row?['phone']));
    final lineId = TextEditingController(text: textOf(row?['line_id']));
    final birthday = TextEditingController(text: textOf(row?['birthday']));
    final occupation = TextEditingController(text: textOf(row?['occupation']));
    final company = TextEditingController(text: textOf(row?['company']));
    final family = TextEditingController(text: textOf(row?['family_status']));
    final notes = TextEditingController(text: textOf(row?['notes']));
    String sourceType = textOf(row?['source_type']).isNotEmpty
        ? textOf(row?['source_type'])
        : (textOf(row?['source_customer_id']).isNotEmpty ? '成交客戶' : '自行新增');
    const sourceOptions = [
      '自行新增',
      '成交客戶',
      '情境',
      '朋友',
      '共電',
      '其他',
    ];
    if (!sourceOptions.contains(sourceType)) {
      sourceType = '其他';
    }
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 24),
        child: SingleChildScrollView(
            child: Column(children: [
          if (row == null)
            addModalHeader(
              context,
              '新增增員名單',
              () => [
                name.text,
                phone.text,
                lineId.text,
                birthday.text,
                occupation.text,
                company.text,
                family.text,
                notes.text
              ].any((e) => e.trim().isNotEmpty),
            )
          else
            const Text('編輯增員資料',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
          const SizedBox(height: 18),
          field(name, '姓名 *'),
          field(phone, '手機'),
          field(lineId, 'LINE ID'),
          field(birthday, '生日（民國YYY-MM-DD）'),
          field(occupation, '職業'),
          field(company, '公司'),
          field(family, '家庭狀況'),
          DropdownButtonFormField<String>(
            initialValue: sourceType,
            decoration: const InputDecoration(
              labelText: '來源',
              border: OutlineInputBorder(),
            ),
            items: sourceOptions
                .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                .toList(),
            onChanged: (value) {
              if (value != null) sourceType = value;
            },
          ),
          field(notes, '備註', maxLines: 4),
          FilledButton(
              onPressed: () async {
                if (name.text.trim().isEmpty) {
                  await showFormWarning(context, '姓名為必填欄位。');
                  return;
                }
                if (!isValidPhoneInput(phone.text)) {
                  await showFormWarning(context, '手機格式不正確，請重新輸入。');
                  return;
                }
                final birthdayCheck = normalizeBirthdayInput(birthday.text);
                if (birthdayCheck == '__INVALID__') {
                  await showFormWarning(
                    context,
                    '生日格式不正確。請輸入民國年，例如 81-12-24；也可輸入西元 1981-12-24。',
                  );
                  return;
                }
                Navigator.pop(context, true);
              },
              child: const Text('儲存')),
        ])),
      ),
    );
    if (saved != true) return;
    if (name.text.trim().isEmpty) {
      await showFormWarning(context, '姓名為必填欄位。');
      return;
    }
    if (!isValidPhoneInput(phone.text)) {
      await showFormWarning(context, '手機格式不正確，請重新輸入。');
      return;
    }
    final normalizedBirthday = normalizeBirthdayInput(birthday.text);
    if (normalizedBirthday == '__INVALID__') {
      await showFormWarning(
        context,
        '生日格式不正確。請輸入民國年，例如 81-12-24 或 081-12-24；也可輸入西元 1981-12-24。',
      );
      return;
    }
    final values = {
      'name': name.text.trim(),
      'phone': blank(phone.text),
      'line_id': blank(lineId.text),
      'birthday': normalizedBirthday,
      'occupation': blank(occupation.text),
      'company': blank(company.text),
      'family_status': blank(family.text),
      'source_type': sourceType,
      'referred_by_name': textOf(row?['source_customer_id']).isNotEmpty &&
              textOf(row?['referred_by_name']).isNotEmpty
          ? textOf(row?['referred_by_name'])
          : sourceType,
      'notes': blank(notes.text),
      'status': row?['status']?.toString() ?? '增員中',
    };
    if (row == null)
      await repo.insert('recruitments', values);
    else
      await repo.update('recruitments', row['id'].toString(), values);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final k = search.text.trim().toLowerCase();
    final filtered = rows
        .where((r) =>
            k.isEmpty ||
            [
              r['name'],
              r['phone'],
              r['occupation'],
              r['company'],
              r['referred_by_name']
            ].whereType<Object>().join(' ').toLowerCase().contains(k))
        .toList()
      ..sort((a, b) {
        final la = followUpLightFor(lastProgressFor(a),group:2);
        final lb = followUpLightFor(lastProgressFor(b),group:2);
        final byLight = followUpPriority(la).compareTo(followUpPriority(lb));
        if (byLight != 0) return byLight;
        final da = lastProgressFor(a) ?? DateTime.fromMillisecondsSinceEpoch(0);
        final db = lastProgressFor(b) ?? DateTime.fromMillisecondsSinceEpoch(0);
        return da.compareTo(db);
      });
    return Scaffold(
      appBar: AppBar(title: const Text('增員')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => edit(),
          icon: const Icon(Icons.group_add_outlined),
          label: const Text('新增增員')),
      body: Column(children: [
        ContactSearch(controller:search,onChange:()=>setState((){}),
          count:filtered.length,title:'增員',lights:List.generate(3,(i)=>filtered.where((r)=>followUpLightFor(lastProgressFor(r),group:2).index==i).length)),
        Expanded(
            child: filtered.isEmpty
                ? const Center(child: Text('目前沒有增員名單'))
                : RefreshIndicator(
                    onRefresh: load,
                    child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final row = filtered[index];
                          return Card(
                              child: ListTile(
                            onTap: () async {
                              await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => RecruitmentDetailPage(
                                          recruitment: row)));
                              await load();
                            },
                            title: Row(children: [
                              followUpDot(
                                  followUpLightFor(lastProgressFor(row),group:2),
                                  size: 10),
                              const SizedBox(width: 7),
                              Expanded(
                                  child: Text(
                                nameWithRocBirthday(
                                    row['name'], row['birthday']),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w900),
                              )),
                            ]),
                            subtitle: Text([
                              textOf(row['phone']),
                              '來源：${textOf(row['referred_by_name']).isNotEmpty ? textOf(row['referred_by_name']) : (textOf(row['source_type']).isNotEmpty ? textOf(row['source_type']) : '自行新增')}',
                            ].where((e) => e.isNotEmpty).join('\n')),
                            trailing: PopupMenuButton<String>(
                                onSelected: (v) async {
                                  if (v == 'edit')
                                    await edit(row);
                                  else
                                    await confirmDelete(context, () async {
                                      await repo.remove(
                                          'recruitments', row['id'].toString());
                                      await load();
                                    });
                                },
                                itemBuilder: (_) => const [
                                      PopupMenuItem(
                                          value: 'edit', child: Text('編輯')),
                                      PopupMenuItem(
                                          value: 'delete', child: Text('刪除')),
                                    ]),
                          ));
                        }))),
      ]),
    );
  }
}

class RecruitmentDetailPage extends StatefulWidget {
  const RecruitmentDetailPage({super.key, required this.recruitment});
  final Map<String, dynamic> recruitment;
  @override
  State<RecruitmentDetailPage> createState() => _RecruitmentDetailPageState();
}

class _RecruitmentDetailPageState extends State<RecruitmentDetailPage> {
  final repo = Repo();
  final search = TextEditingController();
  List<Map<String, dynamic>> logs = [];
  String get recruitmentId => widget.recruitment['id'].toString();
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final x = await repo.recruitmentLogs(recruitmentId);
    if (mounted) setState(() => logs = x);
  }

  Future<void> addLog() async {
    final when = TextEditingController(
        text: DateFormat('yyyy-MM-dd').format(DateTime.now()));
    final status = TextEditingController();
    final content = TextEditingController();
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 24),
        child: SingleChildScrollView(
            child: Column(children: [
          addModalHeader(
            context,
            '新增增員紀錄',
            () =>
                status.text.trim().isNotEmpty || content.text.trim().isNotEmpty,
          ),
          const SizedBox(height: 18),
          field(when, '增員日期（YYYY-MM-DD）'),
          field(status, '目前增員狀況'),
          field(content, '增員備註 / 內容 *', maxLines: 5),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('儲存本次紀錄')),
        ])),
      ),
    );
    if (saved != true || content.text.trim().isEmpty) return;
    final date = parseFormDate(when.text);
    if (date == null) {
      if (mounted)
        snack(context, '日期格式請輸入 YYYY-MM-DD 或 YYYY/MM/DD 或 YYYY/MM/DD');
      return;
    }
    try {
      await repo.insert('recruitment_logs', {
        'recruitment_id': recruitmentId,
        'recruited_on': DateFormat('yyyy-MM-dd').format(date),
        'status_note': blank(status.text),
        'content': content.text.trim(),
      });
      await load();
      if (mounted) snack(context, '增員紀錄已新增');
    } catch (e) {
      if (mounted) snack(context, '增員紀錄儲存失敗：$e');
    }
  }

  Future<void> editLog(Map<String, dynamic> row) async {
    final when =
        TextEditingController(text: formatDateOnly(row['recruited_on']));
    final status = TextEditingController(text: textOf(row['status_note']));
    final content = TextEditingController(text: textOf(row['content']));
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 24),
        child: SingleChildScrollView(
            child: Column(children: [
          const Text('修改增員紀錄',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
          const SizedBox(height: 18),
          field(when, '增員日期（YYYY-MM-DD）'),
          field(status, '目前增員狀況'),
          field(content, '增員備註 / 內容 *', maxLines: 5),
          FilledButton(
            onPressed: () {
              if (content.text.trim().isEmpty) {
                snack(context, '請輸入增員內容');
                return;
              }
              if (parseFormDate(when.text) == null) {
                snack(context, '日期格式請輸入 YYYY-MM-DD 或 YYYY/MM/DD 或 YYYY/MM/DD');
                return;
              }
              Navigator.pop(context, true);
            },
            child: const Text('儲存修改'),
          ),
        ])),
      ),
    );
    if (saved != true || content.text.trim().isEmpty) return;
    final date = parseFormDate(when.text);
    if (date == null) {
      if (mounted)
        snack(context, '日期格式請輸入 YYYY-MM-DD 或 YYYY/MM/DD 或 YYYY/MM/DD');
      return;
    }
    await repo.update('recruitment_logs', row['id'].toString(), {
      'recruited_on': DateFormat('yyyy-MM-dd').format(date),
      'status_note': blank(status.text),
      'content': content.text.trim(),
    });
    await load();
  }

  Future<void> copyToCustomer() async {
    final r = widget.recruitment;
    final linked = textOf(r['converted_customer_id']);
    if (linked.isNotEmpty) {
      if (mounted) snack(context, '這筆增員已經複製成成交客戶，兩邊資料都保留');
      return;
    }
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('增員轉為成交客戶'),
                content: Text(
                    '將「${textOf(r['name'])}」複製到成交客戶？\n增員資料與增員紀錄都會保留，不會移除。'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('取消')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('複製到客戶')),
                ]));
    if (ok != true) return;
    try {
      final c = await repo.insertReturning('customers', {
        'name': textOf(r['name']),
        'phone': r['phone'],
        'line_id': r['line_id'],
        'birthday': r['birthday'],
        'occupation': r['occupation'],
        'company': r['company'],
        'family_status': r['family_status'],
        'notes': r['notes'],
        'closed_date': DateFormat('yyyy-MM-dd').format(DateTime.now()),
        'source_recruitment_id': recruitmentId,
      });
      await repo.update('recruitments', recruitmentId, {
        'converted_customer_id': c['id'].toString(),
      });
      if (mounted) snack(context, '已複製到成交客戶，增員資料仍保留');
    } catch (e) {
      if (mounted) snack(context, '複製到客戶失敗：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.recruitment;
    final k = search.text.trim().toLowerCase();
    final filtered = logs
        .where((e) =>
            k.isEmpty ||
            [e['content'], e['status_note'], e['recruited_on']]
                .whereType<Object>()
                .join(' ')
                .toLowerCase()
                .contains(k))
        .toList();

    // 增員歷程顯示排序：日期新到舊，同一天後新增的在上面
    filtered.sort((a, b) {
      final dateA = parseAnyDate(a['recruited_on']) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final dateB = parseAnyDate(b['recruited_on']) ??
          DateTime.fromMillisecondsSinceEpoch(0);

      final dateResult = dateB.compareTo(dateA);
      if (dateResult != 0) return dateResult;

      final createdA = parseAnyDate(a['created_at']) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final createdB = parseAnyDate(b['created_at']) ??
          DateTime.fromMillisecondsSinceEpoch(0);

      final createdResult = createdB.compareTo(createdA);
      if (createdResult != 0) return createdResult;

      return textOf(b['id']).compareTo(textOf(a['id']));
    });

    return Scaffold(
      appBar: AppBar(title: Text(textOf(r['name']))),
      bottomNavigationBar: mainNavigationBar(context, 4),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: addLog,
          icon: const Icon(Icons.add_comment_outlined),
          label: const Text('新增增員紀錄')),
      body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
          children: [
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(children: [
                      OceanPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                        Text('增員紀錄  ·  ${logs.length} 筆',style:const TextStyle(color:Colors.white70)),
                        const SizedBox(height:6),
                        Text(textOf(r['name']),style:const TextStyle(fontSize:22,fontWeight:FontWeight.w800)),
                      ])),
                      const SizedBox(height:12),
                      infoRow('手機', textOf(r['phone'])),
                      infoRow('LINE', textOf(r['line_id'])),
                      infoRow('生日', formatRocBirthday(r['birthday'])),
                      infoRow('職業', textOf(r['occupation'])),
                      infoRow('公司', textOf(r['company'])),
                      infoRow('家庭', textOf(r['family_status'])),
                      infoRow(
                        '來源',
                        textOf(r['referred_by_name']).isNotEmpty
                            ? textOf(r['referred_by_name'])
                            : (textOf(r['source_type']).isNotEmpty
                                ? textOf(r['source_type'])
                                : (textOf(r['source_customer_id']).isNotEmpty
                                    ? '成交客戶'
                                    : '自行新增')),
                      ),
                      infoRow('備註', textOf(r['notes'])),
                    ]))),
            followUpStatusCard(
              logs
                  .map((e) => parseAnyDate(e['recruited_on']))
                  .whereType<DateTime>()
                  .fold<DateTime?>(
                    parseAnyDate(r['created_at']),
                    (latest, d) =>
                        latest == null || d.isAfter(latest) ? d : latest,
                  ),
              group:2,
            ),
            FilledButton.icon(
                onPressed: copyToCustomer,
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('增員轉為成交客戶（複製）')),
            const SizedBox(height: 14),
            TextField(
                controller: search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                    labelText: '搜尋增員紀錄',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder())),
            sectionTitle('增員歷程 ${logs.length} 筆'),
            if (filtered.isEmpty)
              const Card(
                  child: Padding(
                      padding: EdgeInsets.all(18), child: Text('尚無符合的增員紀錄'))),
            ...filtered.map((e) => SizedBox(
                height: 92,
                child: Card(
                    child: ListTile(
                  onTap: () => editLog(e),
                  leading: const Icon(Icons.history),
                  title: Text(
                    textOf(e['content']),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    [
                      formatDateOnly(e['recruited_on']),
                      textOf(e['status_note'])
                    ].where((x) => x.isNotEmpty).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: PopupMenuButton<String>(
                      onSelected: (v) async {
                        if (v == 'edit')
                          await editLog(e);
                        else
                          await confirmDelete(context, () async {
                            await repo.remove(
                                'recruitment_logs', e['id'].toString());
                            await load();
                          });
                      },
                      itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('修改')),
                            PopupMenuItem(value: 'delete', child: Text('刪除')),
                          ]),
                )))),
          ]),
    );
  }
}

class ReferralTreePage extends StatefulWidget {
  const ReferralTreePage({super.key, required this.rootCustomer});
  final Map<String, dynamic> rootCustomer;

  @override
  State<ReferralTreePage> createState() => _ReferralTreePageState();
}

class _ReferralTreePageState extends State<ReferralTreePage> {
  final repo = Repo();
  final search = TextEditingController();

  List<Map<String, dynamic>> customers = [];
  List<Map<String, dynamic>> contacts = [];
  bool loading = true;
  bool expandAll = false;
  Map<String, dynamic>? displayRoot;
  final Set<String> collapsed = <String>{};

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Map<String, dynamic>? byId(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final c in customers) {
      if (c['id'].toString() == id) return c;
    }
    return null;
  }

  Map<String, dynamic> findTopAncestor(Map<String, dynamic> start) {
    var current = start;
    final visited = <String>{};
    while (true) {
      final id = current['id'].toString();
      if (!visited.add(id)) return current;
      final parent = byId(textOf(current['referred_by_customer_id']));
      if (parent == null) return current;
      current = parent;
    }
  }

  Future<void> load() async {
    final c = await repo.list('customers');
    final p = await repo.list('contacts');
    if (!mounted) return;

    customers = c;
    contacts = p;
    final requested =
        byId(widget.rootCustomer['id']?.toString()) ?? widget.rootCustomer;

    setState(() {
      displayRoot = findTopAncestor(requested);
      loading = false;
    });
  }

  List<Map<String, dynamic>> referralsOf(String customerId) => contacts
      .where((e) => e['customer_id']?.toString() == customerId)
      .toList();

  List<Map<String, dynamic>> directCustomerChildren(String customerId) =>
      customers
          .where((e) => textOf(e['referred_by_customer_id']) == customerId)
          .toList();

  Map<String, dynamic>? convertedChild(
    Map<String, dynamic> referral,
    String parentId,
  ) {
    final direct = byId(textOf(referral['converted_customer_id']));
    if (direct != null) return direct;

    final contactId = referral['id']?.toString() ?? '';
    for (final c in directCustomerChildren(parentId)) {
      if (textOf(c['source_contact_id']) == contactId) return c;
    }

    // 舊資料補連結：同一推薦來源且姓名相同時視為同一人。
    final name = textOf(referral['name']).trim();
    if (name.isNotEmpty) {
      for (final c in directCustomerChildren(parentId)) {
        if (textOf(c['name']).trim() == name) return c;
      }
    }
    return null;
  }

  int descendantCount(Map<String, dynamic> customer, [Set<String>? seen]) {
    final visited = seen ?? <String>{};
    final id = customer['id'].toString();
    if (!visited.add(id)) return 0;

    var total = 0;
    final linked = <String>{};

    for (final referral in referralsOf(id)) {
      total++;
      final child = convertedChild(referral, id);
      if (child != null) {
        linked.add(child['id'].toString());
        total += descendantCount(child, visited);
      }
    }

    for (final child in directCustomerChildren(id)) {
      if (linked.contains(child['id'].toString())) continue;
      total++;
      total += descendantCount(child, visited);
    }

    return total;
  }

  bool subtreeMatches(Map<String, dynamic> customer, String keyword,
      [Set<String>? seen]) {
    if (keyword.isEmpty) return true;

    final visited = seen ?? <String>{};
    final id = customer['id'].toString();
    if (!visited.add(id)) return false;

    if (textOf(customer['name']).toLowerCase().contains(keyword)) return true;

    for (final referral in referralsOf(id)) {
      if (textOf(referral['name']).toLowerCase().contains(keyword)) return true;
      final child = convertedChild(referral, id);
      if (child != null && subtreeMatches(child, keyword, visited)) return true;
    }

    for (final child in directCustomerChildren(id)) {
      if (subtreeMatches(child, keyword, visited)) return true;
    }
    return false;
  }

  Widget statusBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget customerNode(
    Map<String, dynamic> customer,
    int depth,
    Set<String> visited, {
    String? relation,
  }) {
    final id = customer['id'].toString();
    if (visited.contains(id) || depth > 40) {
      return const SizedBox.shrink();
    }

    final nextVisited = {...visited, id};
    final referrals = referralsOf(id);
    final directChildren = directCustomerChildren(id);
    final linkedCustomerIds = <String>{};
    final keyword = search.text.trim().toLowerCase();

    final hasChildren = referrals.isNotEmpty || directChildren.isNotEmpty;
    final shouldAutoCollapse =
        !expandAll && keyword.isEmpty && depth >= 2 && hasChildren;
    final isCollapsed = collapsed.contains(id) || shouldAutoCollapse;

    final childWidgets = <Widget>[];

    if (!isCollapsed || keyword.isNotEmpty) {
      for (final referral in referrals) {
        final child = convertedChild(referral, id);

        if (child != null) {
          linkedCustomerIds.add(child['id'].toString());

          if (keyword.isEmpty ||
              subtreeMatches(child, keyword) ||
              textOf(referral['name']).toLowerCase().contains(keyword)) {
            childWidgets.add(
              customerNode(
                child,
                depth + 1,
                nextVisited,
                relation: textOf(referral['category']),
              ),
            );
          }
        } else {
          if (keyword.isNotEmpty &&
              !textOf(referral['name']).toLowerCase().contains(keyword)) {
            continue;
          }

          childWidgets.add(
            _leafReferral(
              referral,
              depth + 1,
            ),
          );
        }
      }

      // 補顯示已是成交客戶，但舊資料 contact 關聯缺漏的節點。
      for (final child in directChildren) {
        if (linkedCustomerIds.contains(child['id'].toString())) continue;
        if (keyword.isNotEmpty && !subtreeMatches(child, keyword)) continue;

        childWidgets.add(
          customerNode(
            child,
            depth + 1,
            nextVisited,
          ),
        );
      }
    }

    return Padding(
      padding: EdgeInsets.only(
        left: depth == 0 ? 0 : 22,
        top: depth == 0 ? 0 : 7,
      ),
      child: Container(
        decoration: depth == 0
            ? null
            : BoxDecoration(
                border: Border(
                  left: BorderSide(color: Colors.grey.shade300),
                ),
              ),
        padding: EdgeInsets.only(left: depth == 0 ? 0 : 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Material(
              color: depth == 0 ? const Color(0xFFE8EEF9) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: hasChildren
                    ? () {
                        setState(() {
                          expandAll = false;
                          if (collapsed.contains(id)) {
                            collapsed.remove(id);
                          } else {
                            collapsed.add(id);
                          }
                        });
                      }
                    : null,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              textOf(customer['name']),
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              [
                                if (relation != null &&
                                    relation.trim().isNotEmpty)
                                  relation.trim(),
                                '推薦 ${referrals.length} 人',
                                if (hasChildren)
                                  '下層 ${descendantCount(customer)} 人',
                              ].join(' · '),
                              style: TextStyle(
                                color: Colors.grey.shade700,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      statusBadge('成交客戶', Colors.green),
                      if (hasChildren) ...[
                        const SizedBox(width: 6),
                        Icon(
                          isCollapsed && keyword.isEmpty
                              ? Icons.keyboard_arrow_down
                              : Icons.keyboard_arrow_up,
                          color: Colors.grey.shade700,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            ...childWidgets,
          ],
        ),
      ),
    );
  }

  Widget _leafReferral(Map<String, dynamic> referral, int depth) {
    return Padding(
      padding: EdgeInsets.only(left: 22, top: 7),
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: Colors.grey.shade300),
          ),
        ),
        padding: const EdgeInsets.only(left: 12),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        textOf(referral['name']),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        textOf(referral['category']).isEmpty
                            ? '推薦人脈'
                            : textOf(referral['category']),
                        style: TextStyle(
                          color: Colors.grey.shade700,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                statusBadge(
                  textOf(referral['status']).isEmpty
                      ? '未聯絡'
                      : textOf(referral['status']),
                  textOf(referral['status']) == '已成交'
                      ? Colors.green
                      : textOf(referral['status']) == '待成交'
                          ? Colors.orange
                          : const Color(0xFF315A9B),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('推薦樹狀圖'),
        actions: [
          IconButton(
            tooltip: expandAll ? '恢復精簡顯示' : '全部展開',
            onPressed: () {
              setState(() {
                expandAll = !expandAll;
                collapsed.clear();
              });
            },
            icon: Icon(
              expandAll ? Icons.unfold_less : Icons.unfold_more,
            ),
          ),
          IconButton(
            tooltip: '重新整理',
            onPressed: load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : displayRoot == null
              ? const Center(child: Text('找不到推薦關係'))
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final maxWidth = constraints.maxWidth > 1000
                        ? 1000.0
                        : constraints.maxWidth;

                    return RefreshIndicator(
                      onRefresh: load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
                        children: [
                          Align(
                            alignment: Alignment.topCenter,
                            child: SizedBox(
                              width: maxWidth,
                              child: TextField(
                                controller: search,
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(
                                  hintText: '搜尋樹狀圖姓名',
                                  prefixIcon: const Icon(Icons.search),
                                  suffixIcon: search.text.isEmpty
                                      ? null
                                      : IconButton(
                                          onPressed: () {
                                            search.clear();
                                            setState(() {});
                                          },
                                          icon: const Icon(Icons.close),
                                        ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.topCenter,
                            child: SizedBox(
                              width: maxWidth,
                              child: customerNode(
                                displayRoot!,
                                0,
                                <String>{},
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}

enum FollowUpLight { red, yellow, green }

FollowUpLight customerFollowUpLightFor(DateTime? lastUpdate) {
  if (lastUpdate == null) return FollowUpLight.red;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final d = DateTime(lastUpdate.year, lastUpdate.month, lastUpdate.day);
  final days = today.difference(d).inDays;
  if (days <= Preferences.values[0]) return FollowUpLight.green;
  if (days <= Preferences.values[1]) return FollowUpLight.yellow;
  return FollowUpLight.red;
}

String customerFollowUpLabel(FollowUpLight light) => Preferences.label(0,light.index);

FollowUpLight followUpLightFor(DateTime? lastUpdate,{int group=1}) {
  if (lastUpdate == null) return FollowUpLight.red;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final d = DateTime(lastUpdate.year, lastUpdate.month, lastUpdate.day);
  final days = today.difference(d).inDays;
  if (days <= Preferences.values[2*group]) return FollowUpLight.green;
  if (days <= Preferences.values[2*group+1]) return FollowUpLight.yellow;
  return FollowUpLight.red;
}

Color followUpColor(FollowUpLight light) {
  switch (light) {
    case FollowUpLight.red:
      return Colors.red;
    case FollowUpLight.yellow:
      return Colors.amber.shade700;
    case FollowUpLight.green:
      return Colors.green;
  }
}

String followUpLabel(FollowUpLight light,{int group=1}) => Preferences.label(group,light.index);

int followUpPriority(FollowUpLight light) {
  switch (light) {
    case FollowUpLight.red:
      return 0;
    case FollowUpLight.yellow:
      return 1;
    case FollowUpLight.green:
      return 2;
  }
}

DateTime? parseAnyDate(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}

Widget followUpDot(FollowUpLight light, {double size = 12}) {
  final color = followUpColor(light);
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(
          color: color.withValues(alpha: .30),
          blurRadius: 5,
          spreadRadius: 1,
        ),
      ],
    ),
  );
}

Widget followUpStatusCard(DateTime? lastUpdate,{int group=1}) {
  final light = followUpLightFor(lastUpdate,group:group);
  return Card(
    child: ListTile(
      leading: followUpDot(light, size: 16),
      title: Text(
        followUpLabel(light,group:group),
        style: TextStyle(
          color: followUpColor(light),
          fontWeight: FontWeight.w900,
        ),
      ),
      subtitle: Text(
        lastUpdate == null
            ? '尚無進度紀錄'
            : '最近更新：${DateFormat('yyyy-MM-dd').format(lastUpdate)}',
      ),
    ),
  );
}

Widget addModalHeader(
  BuildContext context,
  String title,
  bool Function() hasUnsavedChanges,
) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Expanded(
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
      IconButton(
        tooltip: '關閉',
        onPressed: () => closeAddModal(context, hasUnsavedChanges),
        icon: const Icon(Icons.close),
      ),
    ],
  );
}

Widget field(
  TextEditingController controller,
  String label, {
  TextInputType? keyboardType,
  int maxLines = 1,
}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    ),
  );
}

Widget infoRow(String label, String value) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 92,
          child: Text(
            label,
            style: const TextStyle(
              color: Color(0xFF6E788D),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Expanded(child: Text(value.isEmpty ? '未填寫' : value)),
      ],
    ),
  );
}

Widget sectionTitle(String text) {
  return Padding(
    padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
    child: Text(
      text,
      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
    ),
  );
}

String textOf(dynamic value) => value?.toString() ?? '';

String? blank(String value) {
  final text = value.trim();
  return text.isEmpty ? null : text;
}

DateTime? parseFormDate(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return null;

  final normalized = value.replaceAll('/', '-').replaceAll('.', '-');

  final parts = normalized.split('-');
  if (parts.length != 3 || parts.first.length != 4) return null;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (year == null || month == null || day == null ||
      year < 1 || month < 1 || month > 12 || day < 1 || day > 31) return null;
  final date = DateTime(year, month, day);
  return date.day == day ? date : null;
}

String formatDateOnly(dynamic raw) {
  final value = raw?.toString();
  if (value == null || value.isEmpty) return '';
  final dt = DateTime.tryParse(value)?.toLocal();
  if (dt == null)
    return value.length >= 10
        ? value.substring(0, 10).replaceAll('-', '/')
        : value;
  return DateFormat('yyyy/MM/dd').format(dt);
}

String formatDateTime(dynamic raw) {
  final value = raw?.toString();
  if (value == null || value.isEmpty) return '';
  final dt = DateTime.tryParse(value)?.toLocal();
  if (dt == null) return value;
  return DateFormat('yyyy/MM/dd HH:mm').format(dt);
}

void snack(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

Future<void> confirmDelete(
  BuildContext context,
  Future<void> Function() action,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('確認刪除'),
      content: const Text('刪除後無法復原，確定繼續嗎？'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('刪除'),
        ),
      ],
    ),
  );
  if (confirmed == true) await action();
}
