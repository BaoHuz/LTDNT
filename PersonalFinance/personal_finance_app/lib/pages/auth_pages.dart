import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_sign_in_all_platforms/google_sign_in_all_platforms.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../core/api_client.dart';
import '../repositories/repositories.dart';
import 'home_page.dart';

GoogleSignIn? _sharedGoogleAuth;
bool _googleInitialized = false;

GoogleSignIn? _getSharedGoogleAuth() {
  if (_googleInitialized) return _sharedGoogleAuth;
  _googleInitialized = true;

  final clientId = dotenv.env['GOOGLE_CLIENT_ID']?.trim() ?? '';
  final clientSecret = dotenv.env['GOOGLE_CLIENT_SECRET']?.trim() ?? '';
  final isDesktop =
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
  final isAndroid = !kIsWeb && Platform.isAndroid;

  if (!isDesktop || (clientId.isNotEmpty && clientSecret.isNotEmpty)) {
    try {
      _sharedGoogleAuth = GoogleSignIn(
        params: GoogleSignInParams(
          clientId: isAndroid ? null : (clientId.isEmpty ? null : clientId),
          clientSecret: isAndroid
              ? null
              : (clientSecret.isEmpty ? null : clientSecret),
          scopes: const ['openid', 'profile', 'email'],
        ),
      );
    } catch (e) {
      debugPrint('[Auth.Google] GoogleSignIn already initialized: $e');
    }
  }
  return _sharedGoogleAuth;
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscurePassword = true;
  bool _loading = false;
  String? _error;
  GoogleSignIn? get _googleAuth => _getSharedGoogleAuth();

  @override
  void initState() {
    super.initState();
    _getSharedGoogleAuth();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AuthRepository.login(_email.text, _password.text);
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const HomePage()),
        (_) => false,
      );
    } on ApiException catch (e) {
      debugPrint('[Auth.Login] ApiException (${e.statusCode}): ${e.message}');
      if (mounted) setState(() => _error = e.message);
    } catch (e, st) {
      debugPrint('[Auth.Login] Unexpected error: $e\n$st');
      if (mounted) setState(() => _error = 'Lỗi đăng nhập: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _googleSignIn() async {
    final googleSignIn = _googleAuth;
    if (googleSignIn == null && (kIsWeb || !(Platform.isAndroid || Platform.isIOS))) {
      setState(() {
        _error = 'Chưa cấu hình Google OAuth cho Windows. Hãy thêm GOOGLE_CLIENT_ID và GOOGLE_CLIENT_SECRET vào file .env.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      debugPrint('[Auth.Google] Starting Google Sign-In...');
      GoogleSignInCredentials? credentials;
      if (googleSignIn != null) {
        try {
          credentials = await googleSignIn.signIn();
        } catch (e) {
          debugPrint('[Auth.Google] Native signIn() threw: $e');
        }
      }

      String? idToken = credentials?.idToken;
      String? accessToken = credentials?.accessToken;

      if (!kIsWeb &&
          Platform.isAndroid &&
          (idToken == null || idToken.isEmpty) &&
          (accessToken == null || accessToken.isEmpty)) {
        debugPrint(
          '[Auth.Google] Native Android signIn returned null, falling back to OAuth 2.0 Loopback Browser flow on port 8000...',
        );
        final tokens = await _googleSignInViaLoopbackBrowser();
        idToken = tokens['id_token'];
        accessToken = tokens['access_token'];
      }

      if ((idToken == null || idToken.isEmpty) &&
          (accessToken == null || accessToken.isEmpty)) {
        throw const ApiException(
          'Không nhận được thông tin xác thực từ Google. Vui lòng chọn tài khoản Google để hoàn tất đăng nhập.',
          401,
        );
      }

      try {
        await AuthRepository.googleLogin(
          idToken: idToken,
          accessToken: accessToken,
        );
      } on ApiException catch (e) {
        final canRefreshToken =
            e.statusCode == 401 &&
            googleSignIn != null &&
            (e.message.contains('ID Token Google không hợp lệ') ||
                e.message.contains('ID Token Google đã hết hạn') ||
                e.message.contains('Access Token Google không hợp lệ'));
        if (!canRefreshToken) rethrow;

        await googleSignIn.signOut();
        final refreshedCredentials = await googleSignIn.signInOnline();
        if (refreshedCredentials == null) {
          throw const ApiException(
            'Không nhận được phiên đăng nhập mới từ Google. Vui lòng thử lại.',
            401,
          );
        }
        await AuthRepository.googleLogin(
          idToken: refreshedCredentials.idToken,
          accessToken: refreshedCredentials.accessToken,
        );
      }
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const HomePage()),
        (_) => false,
      );
    } on ApiException catch (e) {
      debugPrint('[Auth.Google] ApiException (${e.statusCode}): ${e.message}');
      if (mounted) setState(() => _error = e.message);
    } catch (e, st) {
      debugPrint('[Auth.Google] Exception during Google Sign-In: $e\n$st');
      if (mounted) {
        setState(() => _error = 'Lỗi đăng nhập Google: $e');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }


  Future<Map<String, String>> _googleSignInViaLoopbackBrowser() async {
    final clientId = dotenv.env['GOOGLE_CLIENT_ID']?.trim() ?? '';
    final clientSecret = dotenv.env['GOOGLE_CLIENT_SECRET']?.trim() ?? '';
    if (clientId.isEmpty || clientSecret.isEmpty) {
      throw const ApiException(
        'Thiếu GOOGLE_CLIENT_ID hoặc GOOGLE_CLIENT_SECRET trong file .env.',
        400,
      );
    }

    const redirectUri = 'http://localhost:8000';
    final server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      8000,
      shared: true,
    );

    try {
      final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
        'client_id': clientId,
        'redirect_uri': redirectUri,
        'response_type': 'code',
        'scope': 'openid profile email',
        'prompt': 'select_account',
      });

      final launched = await launchUrl(
        authUri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        throw const ApiException(
          'Không thể mở trình duyệt để đăng nhập Google.',
          500,
        );
      }

      final request = await server.first.timeout(const Duration(minutes: 3));
      final code = request.uri.queryParameters['code'];
      final error = request.uri.queryParameters['error'];

      request.response
        ..statusCode = 200
        ..headers.contentType = ContentType.html
        ..write(
          '<!DOCTYPE html><html lang="vi"><head><meta charset="utf-8">'
          '<meta name="viewport" content="width=device-width,initial-scale=1">'
          '<title>Đăng nhập Google</title></head>'
          '<body style="font-family:sans-serif;text-align:center;padding:40px;">'
          '<h2 style="color:#1B5E20;">Đăng nhập Google thành công!</h2>'
          '<p>Bạn có thể quay lại ứng dụng Thu Chi Cá Nhân.</p>'
          '</body></html>',
        );
      await request.response.close();

      if (error != null || code == null || code.isEmpty) {
        throw ApiException(
          'Đăng nhập Google bị từ chối hoặc bị hủy (${error ?? "no_code"}).',
          401,
        );
      }

      final tokenResponse = await http
          .post(
            Uri.parse('https://oauth2.googleapis.com/token'),
            headers: {'content-type': 'application/x-www-form-urlencoded'},
            body: {
              'code': code,
              'client_id': clientId,
              'client_secret': clientSecret,
              'redirect_uri': redirectUri,
              'grant_type': 'authorization_code',
            },
          )
          .timeout(const Duration(seconds: 15));

      if (tokenResponse.statusCode < 200 || tokenResponse.statusCode >= 300) {
        throw ApiException(
          'Không thể đổi mã xác thực Google (HTTP ${tokenResponse.statusCode}).',
          401,
        );
      }

      final payload =
          jsonDecode(utf8.decode(tokenResponse.bodyBytes)) as Map<String, dynamic>;
      return {
        if (payload['id_token'] != null)
          'id_token': payload['id_token'].toString(),
        if (payload['access_token'] != null)
          'access_token': payload['access_token'].toString(),
      };
    } finally {
      await server.close(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 800;
          if (isWide) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 960),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 5,
                          child: Container(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [Color(0xFF1B5E20), Color(0xFF2E7D32)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                            ),
                            padding: const EdgeInsets.all(40),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(20),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.18),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.account_balance_wallet,
                                    size: 64,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 24),
                                const Text(
                                  'Quản Lý Thu Chi Cá Nhân',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 26,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'Kiểm soát chi tiêu • Đặt ngân sách • Tự do tài chính',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.white70, fontSize: 14),
                                ),
                                const SizedBox(height: 32),
                                _buildFeaturePill(Icons.pie_chart_outline, 'Báo cáo trực quan & xuất Excel/PDF'),
                                const SizedBox(height: 12),
                                _buildFeaturePill(Icons.sync, 'Tự động sao lưu & đồng bộ ngoại tuyến'),
                                const SizedBox(height: 12),
                                _buildFeaturePill(Icons.savings_outlined, 'Theo dõi ngân sách & mục tiêu tiết kiệm'),
                              ],
                            ),
                          ),
                        ),

                        Expanded(
                          flex: 6,
                          child: Padding(
                            padding: const EdgeInsets.all(40),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 420),
                                child: _buildForm(context),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          return SingleChildScrollView(
            child: Column(
              children: [
                _buildMobileHero(context),
                Padding(
                  padding: EdgeInsets.all(constraints.maxWidth < 360 ? 16 : 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: _buildForm(context),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildFeaturePill(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.white70, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileHero(BuildContext context) {
    final isShort = MediaQuery.sizeOf(context).height < 600;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.only(
        top: isShort ? 36 : 72,
        bottom: isShort ? 24 : 36,
        left: 20,
        right: 20,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1B5E20), Color(0xFF2E7D32)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(36),
          bottomRight: Radius.circular(36),
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.account_balance_wallet,
              size: 56,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Quản Lý Thu Chi Cá Nhân',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Kiểm soát chi tiêu • Tự do tài chính',
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Text(
            'Đăng nhập tài khoản',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: const Color(0xFF1B5E20),
            ),
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email',
              hintText: 'vidu@gmail.com',
              prefixIcon: Icon(Icons.email_outlined),
            ),
            validator: (v) => v != null && v.contains('@')
                ? null
                : 'Vui lòng nhập email hợp lệ',
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _password,
            obscureText: _obscurePassword,
            decoration: InputDecoration(
              labelText: 'Mật khẩu',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off
                      : Icons.visibility,
                ),
                onPressed: () => setState(
                  () => _obscurePassword = !_obscurePassword,
                ),
              ),
            ),
            validator: (v) => (v?.length ?? 0) >= 6
                ? null
                : 'Mật khẩu tối thiểu 6 ký tự',
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      ForgotPasswordPage(initialEmail: _email.text),
                ),
              ),
              child: const Text('Quên mật khẩu? (OTP Email)'),
            ),
          ),
          if (_error != null)
            Container(
              margin: const EdgeInsets.only(top: 14),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline,
                    color: Colors.red,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: Colors.red,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _loading ? null : _submit,
            icon: _loading
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.login),
            label: Text(
              _loading ? 'Đang đăng nhập...' : 'Đăng nhập',
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              side: BorderSide(color: Colors.red.shade400),
            ),
            onPressed: _loading ? null : _googleSignIn,
            icon: const Icon(
              Icons.g_mobiledata,
              color: Colors.red,
              size: 28,
            ),
            label: const Text(
              'Đăng nhập bằng Google',
              style: TextStyle(
                color: Colors.black87,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              side: const BorderSide(color: Color(0xFF1B5E20)),
            ),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const RegisterPage(),
              ),
            ),
            child: const Text(
              'Chưa có tài khoản? Đăng ký ngay',
              style: TextStyle(
                color: Color(0xFF1B5E20),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});
  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscurePassword = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_password.text != _confirm.text) {
      setState(() => _error = 'Mật khẩu xác nhận chưa khớp.');
      return;
    }
    if (!_key.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AuthRepository.register(_name.text, _email.text, _password.text);
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const HomePage()),
        (_) => false,
      );
    } on ApiException catch (e) {
      debugPrint('[Auth.Register] ApiException (${e.statusCode}): ${e.message}');
      if (mounted) setState(() => _error = e.message);
    } catch (e, st) {
      debugPrint('[Auth.Register] Unexpected error: $e\n$st');
      if (mounted) setState(() => _error = 'Lỗi đăng ký: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tạo tài khoản mới')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Card(
              elevation: 1,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: Color(0xFFE8ECE5)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
                child: Form(
                  key: _key,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: const BoxDecoration(
                            color: Color(0xFFE8F5E9),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.person_add_outlined,
                            size: 44,
                            color: Color(0xFF1B5E20),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Bắt đầu quản lý tài chính',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Tự động tạo sẵn các danh mục thu chi thông dụng',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.black54),
                      ),
                      const SizedBox(height: 24),
                      TextFormField(
                        controller: _name,
                        decoration: const InputDecoration(
                          labelText: 'Họ và tên',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        validator: (v) => (v?.trim().isNotEmpty ?? false)
                            ? null
                            : 'Vui lòng nhập họ tên',
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                        validator: (v) => v != null && v.contains('@')
                            ? null
                            : 'Email không hợp lệ',
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _password,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: 'Mật khẩu',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                            ),
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                          ),
                        ),
                        validator: (v) => (v?.length ?? 0) >= 6
                            ? null
                            : 'Mật khẩu tối thiểu 6 ký tự',
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _confirm,
                        obscureText: _obscurePassword,
                        decoration: const InputDecoration(
                          labelText: 'Xác nhận lại mật khẩu',
                          prefixIcon: Icon(Icons.lock_reset),
                        ),
                        validator: (v) => v == _password.text
                            ? null
                            : 'Mật khẩu xác nhận không khớp',
                      ),
                      if (_error != null)
                        Container(
                          margin: const EdgeInsets.only(top: 14),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.red.shade200),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline,
                                color: Colors.red,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: const TextStyle(
                                    color: Colors.red,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        onPressed: _loading ? null : _submit,
                        icon: _loading
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline),
                        label: Text(_loading ? 'Đang tạo...' : 'Đăng ký tài khoản'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ForgotPasswordPage extends StatefulWidget {
  final String initialEmail;
  const ForgotPasswordPage({super.key, this.initialEmail = ''});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _email = TextEditingController();
  final _otp = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _otpSent = false;
  bool _loading = false;
  String? _infoMessage;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email.text = widget.initialEmail;
  }

  @override
  void dispose() {
    _email.dispose();
    _otp.dispose();
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    if (!_email.text.contains('@')) {
      setState(() => _error = 'Vui lòng nhập email hợp lệ.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await AuthRepository.forgotPassword(_email.text);
      final otpDemo = res['otpDemo']?.toString();
      if (mounted) {
        setState(() {
          _otpSent = true;
          _infoMessage =
              '${res['message'] ?? 'Đã gửi OTP.'}${otpDemo != null ? '\n(Mã OTP: $otpDemo)' : ''}';
          if (otpDemo != null) _otp.text = otpDemo;
        });
      }
    } on ApiException catch (e) {
      debugPrint('[Auth.Register] ApiException (${e.statusCode}): ${e.message}');
      if (mounted) setState(() => _error = e.message);
    } catch (e, st) {
      debugPrint('[Auth.Register] Unexpected error: $e\n$st');
      if (mounted) setState(() => _error = 'Lỗi đăng ký: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resetPassword() async {
    if (_otp.text.trim().length < 6) {
      setState(() => _error = 'Vui lòng nhập đủ 6 chữ số OTP.');
      return;
    }
    if (_newPassword.text.length < 6 ||
        _newPassword.text != _confirmPassword.text) {
      setState(
        () => _error = 'Mật khẩu mới tối thiểu 6 ký tự và phải trùng khớp.',
      );
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AuthRepository.resetPassword(
        email: _email.text,
        otp: _otp.text,
        newPassword: _newPassword.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đặt lại mật khẩu thành công! Vui lòng đăng nhập.'),
        ),
      );
      Navigator.pop(context);
    } on ApiException catch (e) {
      debugPrint('[Auth.Register] ApiException (${e.statusCode}): ${e.message}');
      if (mounted) setState(() => _error = e.message);
    } catch (e, st) {
      debugPrint('[Auth.Register] Unexpected error: $e\n$st');
      if (mounted) setState(() => _error = 'Lỗi đăng ký: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Quên mật khẩu (OTP Email)')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Card(
              elevation: 1,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: Color(0xFFE8ECE5)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.mark_email_read_outlined,
                      size: 56,
                      color: Color(0xFF1B5E20),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Khôi phục mật khẩu bằng mã OTP',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email tài khoản',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _loading ? null : _sendOtp,
                      icon: const Icon(Icons.send),
                      label: Text(
                        _otpSent ? 'Gửi lại mã OTP' : 'Gửi mã OTP qua Email',
                      ),
                    ),
                    if (_infoMessage != null)
                      Container(
                        margin: const EdgeInsets.only(top: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.green.shade200),
                        ),
                        child: Text(
                          _infoMessage!,
                          style: TextStyle(
                            color: Colors.green.shade900,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    if (_otpSent) ...[
                      const SizedBox(height: 16),
                      TextField(
                        controller: _otp,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Mã OTP (6 chữ số)',
                          prefixIcon: Icon(Icons.pin_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _newPassword,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Mật khẩu mới (tối thiểu 6 ký tự)',
                          prefixIcon: Icon(Icons.lock_outline),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _confirmPassword,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Xác nhận mật khẩu mới',
                          prefixIcon: Icon(Icons.lock_reset),
                        ),
                      ),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: _loading ? null : _resetPassword,
                        icon: const Icon(Icons.check_circle_outline),
                        label: const Text('Xác nhận đặt lại mật khẩu'),
                      ),
                    ],
                    if (_error != null)
                      Container(
                        margin: const EdgeInsets.only(top: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Colors.red),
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
