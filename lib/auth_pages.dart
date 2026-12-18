part of 'main.dart';

const _authRedirect = 'https://sn811224.github.io/project9grid-app/';

String _authMessage(String? code, String raw) {
  final m = raw.toLowerCase();
  if (code == 'over_email_send_rate_limit' ||
      code == 'over_request_rate_limit' ||
      m.contains('rate limit') ||
      m.contains('after') && m.contains('seconds')) {
    return '請求次數較多，請稍後再試。若已收到多封信，請使用最新一封。';
  }
  if (code == 'email_not_confirmed' || m.contains('email not confirmed'))
    return '信箱尚未驗證，請查看註冊信或重新寄送。';
  if (code == 'invalid_credentials' || m.contains('invalid login credentials'))
    return '信箱或密碼不正確。忘記密碼可以申請重設。';
  if (code == 'user_already_exists' || m.contains('already registered'))
    return '請改用登入，或選擇「忘記密碼」重新設定。';
  if (code == 'same_password') return '請設定與原密碼不同的新密碼。';
  if (code == 'weak_password' || m.contains('password should'))
    return '密碼強度不足，請使用較長的密碼並混合英文字母、數字和符號。';
  if (code == 'email_address_not_authorized' ||
      m.contains('email address not authorized') ||
      m.contains('sending confirmation') ||
      m.contains('sending recovery'))
    return '目前無法寄信到這個信箱，請聯絡管理員確認寄信設定。';
  if (code == 'email_address_invalid' || m.contains('invalid email'))
    return '請檢查電子信箱是否輸入正確。';
  if (code == 'otp_expired' ||
      m.contains('token has expired') ||
      m.contains('invalid token'))
    return '驗證碼有誤、已使用或已過期，請檢查最新一封信或重新寄送。';
  if (code == 'signup_disabled') return '目前暫停開放註冊，請聯絡管理員。';
  return '暫時無法完成，請確認網路連線後再試。';
}

bool _validMailbox(String s) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(s);
bool _validOtp(String s) => RegExp(r'^[0-9]{6,10}$').hasMatch(s);

// Logout can arrive while a modal is open behind the device lock. Remove
// those routes without an exit animation to avoid exposing an old account.
class _AccountRoutes extends NavigatorObserver {
  final _open = <Route<dynamic>>[];
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _open.add(route);
  }
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _open.remove(route);
  }
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _open.remove(route);
  }
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute == null) return;
    final index = _open.indexOf(oldRoute);
    if (index >= 0 && newRoute != null) _open[index] = newRoute;
  }
  void reset() {
    for (final route in _open.skip(1).toList().reversed) {
      if (route.isActive) navigator?.removeRoute(route);
    }
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final StreamSubscription<AuthState> events;
  bool ready = false;
  String? recoveryUser, problem;
  final auth = Supabase.instance.client.auth;

  @override
  void initState() {
    super.initState();
    events = auth.onAuthStateChange.listen(
      (event) {
        if (!mounted) return;
        if (event.event == AuthChangeEvent.signedOut) {
          final routes = context.findAncestorStateOfType<_Project9GridBootstrapState>()?._routeStack;
          if (routes != null) {
            routes.reset();
          } else {
            Navigator.of(context).popUntil((r) => r.isFirst);
          }
          shellIndexNotifier.value=0;
        }
        MobileSync.bind(event.session?.user.id);
        setState(() {
          ready = true;
          problem = null;
          final id = event.session?.user.id;
          if (event.event == AuthChangeEvent.passwordRecovery) {
            recoveryUser = id;
          } else if (id != recoveryUser ||
              event.event == AuthChangeEvent.signedOut ||
              event.event == AuthChangeEvent.signedIn) {
            recoveryUser = null;
          }
        });
      },
      onError: (Object e) {
        if (!mounted) return;
        setState(() {
          ready = true;
          problem = '無法確認這次連結。若已驗證，請直接登入。若要重設密碼，請在原本申請的瀏覽器開啟最新信件，或重新申請。';
        });
      },
    );
  }

  @override
  void dispose() {
    events.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!ready)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final id = auth.currentUser?.id;
    if (id == null) return LoginPage(initialNotice: problem);
    if (id == recoveryUser) return ResetPasswordPage(key: ValueKey(id));
    return ShellPage(key: ValueKey(id));
  }
}

enum _Entry { login, register, forgot, verifySignup, verifyReset }

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.initialNotice});
  final String? initialNotice;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  late final auth = Supabase.instance.client.auth;
  final email = TextEditingController(),
      password = TextEditingController(),
      otp = TextEditingController();
  _Entry mode = _Entry.login;
  late String? notice = widget.initialNotice;
  bool loading = false, hidden = true;
  bool enterCode = false;
  DateTime? sentAt;
  String? sentTo;
  bool get checking =>
      mode == _Entry.verifySignup || mode == _Entry.verifyReset;
  bool get recovery => mode == _Entry.forgot || mode == _Entry.verifyReset;
  bool get login => mode == _Entry.login;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    otp.dispose();
    super.dispose();
  }

  // A browser cannot complete a PKCE challenge issued in a native process.
  // Keep both steps of mail-based self-service in the same browser.
  Future<void> openWeb(_Entry target) async {
    final label=target==_Entry.forgot?'忘記密碼':'沒有帳號，建立帳號';
    final proceed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(target==_Entry.forgot?'重設密碼':'建立帳號'),
      content:Text('在網頁登入畫面點選「$label」，並用同一個瀏覽器開啟驗證信。若網頁已登入，請先登出網頁版。完成後請回到 App 登入。'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('取消')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('開啟網頁'))]));
    if(proceed!=true || !mounted)return;
    try{
      if(await launchUrl(Uri.parse(_authRedirect),mode:LaunchMode.externalApplication))return;
    }catch(_){}
    if(mounted)setState(()=>notice='無法開啟瀏覽器，請前往 $_authRedirect');
  }

  void go(_Entry next, {String? info, bool showCode = false}) {
    if(mobileBuild && !showCode && (next==_Entry.register || next==_Entry.forgot || next==_Entry.verifySignup)){
      if(info!=null)setState(()=>notice=info);
      unawaited(openWeb(next));
      return;
    }
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() {
      mode = next;
      enterCode = showCode;
      notice = info;
      hidden = true;
      otp.clear();
      password.clear();
    });
  }

  Future<void> submit({bool resend = false}) async {
    if (loading) return;
    final address = email.text.trim();
    final digits = otp.text.trim();
    if (!_validMailbox(address)) {
      setState(() => notice = '請輸入完整的電子信箱。');
      return;
    }
    if (!checking && !recovery && password.text.length < 6) {
      setState(() => notice = '請輸入至少 6 碼的密碼。');
      return;
    }
    if (checking && !resend && !enterCode) return;
    if (checking && !resend && !_validOtp(digits)) {
      setState(() => notice = '請輸入信裡的數字驗證碼。若收到的是連結，請直接點信中的按鈕。');
      return;
    }
    final sending = resend || mode == _Entry.register || mode == _Entry.forgot;
    if (sending && sentAt != null && sentTo == address.toLowerCase()) {
      final wait = 60 - DateTime.now().difference(sentAt!).inSeconds;
      if (wait > 0) {
        setState(() => notice = '請等 $wait 秒再寄送，或先查看垃圾郵件匣。');
        return;
      }
    }
    FocusScope.of(context).unfocus();
    setState(() {
      loading = true;
      notice = null;
    });
    try {
      if (login) {
        await auth.signInWithPassword(email: address, password: password.text);
      } else if (checking && !resend) {
        final result = await auth.verifyOTP(
          email: address,
          token: digits,
          type: recovery ? OtpType.recovery : OtpType.signup,
        );
        if (result.session == null && mounted)
          setState(() => notice = '驗證尚未完成，請確認最新信件。');
      } else {
        if (recovery) {
          await auth.resetPasswordForEmail(address, redirectTo: _authRedirect);
        } else if (resend) {
          await auth.resend(
            email: address,
            type: OtpType.signup,
            emailRedirectTo: _authRedirect,
          );
        } else {
          final result = await auth.signUp(
            email: address,
            password: password.text,
            emailRedirectTo: _authRedirect,
          );
          if (result.session != null) return;
        }
        sentAt = DateTime.now();
        sentTo = address.toLowerCase();
        go(
          recovery ? _Entry.verifyReset : _Entry.verifySignup,
          info: resend ? '已重新提出寄送要求，請查看最新一封信。' : null,
        );
      }
    } on AuthException catch (e) {
      if (!mounted) return;
      final msg = _authMessage(e.code, e.message);
      if (login &&
          (e.code == 'email_not_confirmed' ||
              e.message.toLowerCase().contains('email not confirmed'))) {
        go(_Entry.verifySignup, info: msg);
      } else {
        setState(() => notice = msg);
      }
    } catch (_) {
      if (mounted) setState(() => notice = '暫時無法連線，請檢查網路後再試。');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (mode) {
      _Entry.login => '登入',
      _Entry.register => '建立帳號',
      _Entry.forgot => '忘記密碼',
      _Entry.verifySignup => enterCode ? '驗證註冊信箱' : '請查看註冊驗證信',
      _Entry.verifyReset => enterCode ? '驗證身分' : '請查看密碼重設信',
    };
    return _AccountCard(
      children: [
        const OceanPanel(
          child: Column(
            children: [
              Icon(Icons.contacts_rounded, color: Color(0xFF9BF0DA), size: 40),
              SizedBox(height: 8),
              FittedBox(
                child: Text(
                  '客戶名單總表',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (!login) ...[
          Text(
            title,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.bold,
              color: ink,
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (checking && !enterCode) ...[
          SelectableText(
            email.text.trim(),
            style: const TextStyle(fontWeight: FontWeight.w600, color: teal),
          ),
          const SizedBox(height: 12),
          Text(recovery ? '若這個信箱已有帳號，請在最新的信件中點選' : '請在最新的註冊信中點選'),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
            decoration: BoxDecoration(
              color: const Color(0xffedf6f6),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.mark_email_unread_outlined, color: teal),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        recovery ? 'Reset password' : 'Confirm email address',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                      Text(
                        recovery ? '重設密碼' : '確認電子信箱',
                        style: const TextStyle(color: teal),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            recovery
                ? '請用提出申請的同一台裝置和瀏覽器開啟連結，再輸入兩次新密碼。'
                : '請用同一台裝置和瀏覽器開啟連結。若信箱已驗證，返回登入即可。',
          ),
          const SizedBox(height: 8),
          const Text(
            '英文按鈕就是驗證連結，不需要另外輸入數字。請勿轉傳這封信。',
            style: TextStyle(fontSize: 14, color: Color(0xff496477)),
          ),
        ] else if (checking) ...[
          const Text('請輸入收信的電子信箱和最新一封信裡的數字。'),
          const SizedBox(height: 6),
          TextField(
            key: const ValueKey('verify-mail'),
            controller: email,
            enabled: !loading,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: '電子信箱'),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('otp'),
            controller: otp,
            enabled: !loading,
            autofillHints: const [AutofillHints.oneTimeCode],
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: '信箱驗證碼'),
            onSubmitted: (_) => submit(),
          ),
        ] else ...[
          if (recovery) ...[
            const Text('輸入註冊時使用的信箱，驗證後即可設定新密碼。'),
            const SizedBox(height: 16),
          ],
          TextField(
            key: const ValueKey('mail'),
            controller: email,
            enabled: !loading,
            autocorrect: false,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textInputAction: recovery
                ? TextInputAction.done
                : TextInputAction.next,
            onSubmitted: recovery ? (_) => submit() : null,
            decoration: const InputDecoration(labelText: '電子信箱'),
          ),
          if (!recovery) ...[
            const SizedBox(height: 14),
            TextField(
              key: const ValueKey('password'),
              controller: password,
              enabled: !loading,
              obscureText: hidden,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: [
                login ? AutofillHints.password : AutofillHints.newPassword,
              ],
              onSubmitted: (_) => submit(),
              decoration: InputDecoration(
                labelText: '密碼',
                helperText: login ? null : '至少 6 碼',
                suffixIcon: IconButton(
                  tooltip: hidden ? '顯示密碼' : '隱藏密碼',
                  onPressed: () => setState(() => hidden = !hidden),
                  icon: Icon(
                    hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
            ),
          ],
        ],
        if (notice != null) _AuthNotice(notice!),
        const SizedBox(height: 18),
        if (checking && !enterCode)
          FilledButton(
            onPressed: loading ? null : () => go(_Entry.login),
            child: const Text('返回登入'),
          )
        else
          FilledButton(
            onPressed: loading ? null : () => submit(),
            child: Text(
              loading
                  ? '處理中…'
                  : checking
                  ? '確認驗證碼'
                  : recovery
                  ? '寄送密碼重設信'
                  : title,
            ),
          ),
        if (checking) ...[
          TextButton(
            onPressed: loading ? null : () => submit(resend: true),
            child: const Text('沒收到信？重新寄送'),
          ),
        ],
        if (login)
          TextButton(
            onPressed: loading ? null : () => go(_Entry.forgot),
            child: const Text('忘記密碼'),
          ),
        if (checking && !enterCode) ...[
          TextButton(
            onPressed: loading ? null : () => go(mode, showCode: true),
            child: const Text('收到的是數字驗證碼'),
          ),
          TextButton(
            onPressed: loading
                ? null
                : () => go(recovery ? _Entry.forgot : _Entry.register),
            child: const Text('修改信箱'),
          ),
        ] else ...[
          if (!mobileBuild && !checking && mode != _Entry.register)
            TextButton(
              onPressed: loading
                  ? null
                  : () => go(
                      recovery ? _Entry.verifyReset : _Entry.verifySignup,
                      showCode: true,
                    ),
              child: Text(recovery ? '已有密碼重設驗證碼' : '已有註冊驗證碼'),
            ),
          TextButton(
            onPressed: loading
                ? null
                : () => go(login ? _Entry.register : _Entry.login),
            child: Text(login ? '沒有帳號，建立帳號' : '返回登入'),
          ),
        ],
      ],
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _AuthNotice extends StatelessWidget {
  const _AuthNotice(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Text(
        message,
        style: const TextStyle(color: ink, fontWeight: FontWeight.w600),
      ),
    ),
  );
}

class ResetPasswordPage extends StatefulWidget {
  const ResetPasswordPage({super.key});
  @override
  State<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<ResetPasswordPage> {
  final pass = TextEditingController(), again = TextEditingController();
  final auth = Supabase.instance.client.auth;
  late final String? userId;
  bool loading = false, hidden = true;
  String? notice;

  @override
  void initState() {
    super.initState();
    // Capture the account that actually completed recovery.
    userId = auth.currentUser?.id;
  }

  @override
  void dispose() {
    pass.dispose();
    again.dispose();
    super.dispose();
  }

  Future<void> save({bool cancel = false}) async {
    if (loading || auth.currentUser?.id != userId || userId == null) return;
    if (!cancel && pass.text.length < 6) {
      setState(() => notice = '新密碼至少需要 6 碼。');
      return;
    }
    if (!cancel && pass.text != again.text) {
      setState(() => notice = '兩次輸入的密碼不一致。');
      return;
    }
    setState(() {
      loading = true;
      notice = null;
    });
    var changed = false;
    try {
      if (!cancel) {
        await auth.updateUser(UserAttributes(password: pass.text));
        changed = true;
        if (!mounted || auth.currentUser?.id != userId) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('新密碼已儲存，請重新登入。')));
      }
      await auth.signOut();
    } catch (e) {
      if (mounted)
        setState(
          () => notice = changed
              ? '密碼已更新，請返回登入。'
              : e is AuthException
              ? _authMessage(e.code, e.message)
              : '無法完成，請確認網路後再試。',
        );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AccountCard(
    children: [
      const Icon(Icons.lock_reset, size: 50, color: teal),
      const SizedBox(height: 12),
      const Text(
        '設定新密碼',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: ink),
      ),
      const SizedBox(height: 8),
      Text(auth.currentUser?.email ?? '', textAlign: TextAlign.center),
      const SizedBox(height: 20),
      TextField(
        controller: pass,
        obscureText: hidden,
        enabled: !loading,
        autocorrect: false,
        enableSuggestions: false,
        autofillHints: const [AutofillHints.newPassword],
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(
          labelText: '新密碼',
          helperText: '至少 6 碼',
          suffixIcon: IconButton(
            onPressed: () => setState(() => hidden = !hidden),
            icon: Icon(
              hidden
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
          ),
        ),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: again,
        obscureText: hidden,
        enabled: !loading,
        autocorrect: false,
        enableSuggestions: false,
        onSubmitted: (_) => save(),
        decoration: const InputDecoration(labelText: '再次輸入新密碼'),
      ),
      if (notice != null) _AuthNotice(notice!),
      const SizedBox(height: 18),
      FilledButton(
        onPressed: loading ? null : () => save(),
        child: Text(loading ? '處理中…' : '儲存新密碼'),
      ),
      TextButton(
        onPressed: loading ? null : () => save(cancel: true),
        child: const Text('取消並返回登入'),
      ),
    ],
  );
}
