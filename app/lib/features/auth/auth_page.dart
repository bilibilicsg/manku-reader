import 'package:flutter/material.dart';
import 'package:mhk_source/mhk_source.dart';
import 'package:provider/provider.dart';

import '../../state/auth_state.dart';
import '../../design/design.dart';
import '../../widgets/error_view.dart';

/// 登录 / 注册页：同一个页面切换两种模式。
///
/// - 登录：邮箱 + 密码 + 算术验证码，走站点真实登录接口，成功后 pop(true)。
/// - 注册：昵称 + 邮箱 + 密码 + 确认密码，成功后切回登录并回填邮箱。
class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  late final AuthState _auth;

  final TextEditingController _nickname = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirmPassword = TextEditingController();
  final TextEditingController _captchaInput = TextEditingController();

  Captcha? _captcha;
  bool _captchaLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _submitting = false;
  bool _registerMode = false;

  String? _error;
  String? _nicknameError;
  String? _emailError;
  String? _passwordError;
  String? _confirmError;

  String? get _captchaHint {
    if (_captchaLoading) return '加载中…';
    final captcha = _captcha;
    return captcha == null ? '验证码加载失败' : captcha.text;
  }

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthState>();
    _email.text = _auth.email ?? '';
    _loadCaptcha();
  }

  @override
  void dispose() {
    _nickname.dispose();
    _email.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    _captchaInput.dispose();
    super.dispose();
  }

  Future<void> _loadCaptcha() async {
    setState(() {
      _captchaLoading = true;
      _captchaInput.clear();
    });
    try {
      final captcha = await _auth.fetchCaptcha();
      if (!mounted) return;
      setState(() {
        _captcha = captcha;
        _captchaLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _captchaLoading = false;
        _error = describeError(error);
      });
    }
  }

  void _autoSolve() {
    final answer = _captcha?.solve();
    if (answer == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('这道验证码算不出来，请手动输入')),
        );
      return;
    }
    setState(() => _captchaInput.text = '$answer');
  }

  /// 在同一页面切换登录 / 注册，同时清掉上一次的错误提示。
  void _switchMode(bool register) {
    FocusScope.of(context).unfocus();
    setState(() {
      _registerMode = register;
      _error = null;
      _nicknameError = null;
      _emailError = null;
      _passwordError = null;
      _confirmError = null;
    });
    if (!register && _captcha == null && !_captchaLoading) {
      _loadCaptcha();
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();
    final email = _email.text.trim();
    final password = _password.text;
    final captcha = _captcha;
    final captchaInput = _captchaInput.text.trim();
    if (email.isEmpty) {
      _showError('请输入邮箱');
      return;
    }
    if (password.isEmpty) {
      _showError('请输入密码');
      return;
    }
    if (captcha == null) {
      _showError('验证码还没加载好，请稍后重试');
      return;
    }
    if (captchaInput.isEmpty) {
      _showError('请输入验证码');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final result = await _auth.login(
        email: email,
        password: password,
        captchaId: captcha.id,
        captcha: captchaInput,
      );
      if (!mounted) return;
      if (result.success) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                '登录成功${_auth.nickname == null ? '' : '，欢迎 ${_auth.nickname}'}',
              ),
            ),
          );
        Navigator.of(context).pop(true);
        return;
      }
      setState(() {
        _submitting = false;
        _error = result.message.isEmpty
            ? '登录失败，请检查邮箱、密码和验证码'
            : result.message;
      });
      _loadCaptcha();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = describeError(error);
      });
      _loadCaptcha();
    }
  }

  Future<void> _submitRegister() async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();
    final nickname = _nickname.text.trim();
    final email = _email.text.trim();
    final password = _password.text;
    final confirm = _confirmPassword.text;

    final nicknameError = nickname.isEmpty ? '请输入昵称' : null;
    String? emailError;
    if (email.isEmpty) {
      emailError = '请输入邮箱';
    } else if (!_emailPattern.hasMatch(email)) {
      emailError = '邮箱格式不正确';
    }
    String? passwordError;
    if (password.isEmpty) {
      passwordError = '请输入密码';
    } else if (password.length < 6) {
      passwordError = '密码至少 6 位';
    }
    String? confirmError;
    if (confirm.isEmpty) {
      confirmError = '请再次输入密码';
    } else if (confirm != password) {
      confirmError = '两次输入的密码不一致';
    }

    setState(() {
      _nicknameError = nicknameError;
      _emailError = emailError;
      _passwordError = passwordError;
      _confirmError = confirmError;
      _error = null;
    });
    if (nicknameError != null ||
        emailError != null ||
        passwordError != null ||
        confirmError != null) {
      return;
    }

    setState(() => _submitting = true);
    try {
      final result = await _auth.register(
        nickname: nickname,
        email: email,
        password: password,
      );
      if (!mounted) return;
      if (result.success) {
        setState(() {
          _submitting = false;
          _registerMode = false;
          _error = null;
          _password.clear();
          _confirmPassword.clear();
          _nickname.clear();
        });
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('注册成功，请登录')));
        _loadCaptcha();
        return;
      }
      setState(() {
        _submitting = false;
        _error = result.message.isEmpty
            ? '注册失败，请稍后重试'
            : result.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = describeError(error);
      });
    }
  }

  void _showError(String message) {
    setState(() => _error = message);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(_registerMode ? '注册' : '登录')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          const SizedBox(height: 8),
          const Center(child: MankuLogo(size: 64, radius: 16, shadow: true)),
          const SizedBox(height: 8),
          Text(
            _registerMode ? '注册漫库' : '登录漫库',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _registerMode ? '创建 manhuaku.com.cn 账号' : '使用 manhuaku.com.cn 账号登录',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          if (_error != null) ...[
            _ErrorBanner(message: _error!),
            const SizedBox(height: 12),
          ],
          if (_registerMode)
            ..._buildRegisterForm()
          else
            ..._buildLoginForm(theme, scheme),
        ],
      ),
    );
  }

  List<Widget> _buildLoginForm(ThemeData theme, ColorScheme scheme) {
    return [
      TextField(
        key: const Key('auth_email'),
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(
          labelText: '邮箱',
          hintText: 'you@example.com',
          prefixIcon: Icon(Icons.mail_outline),
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 14),
      TextField(
        key: const Key('auth_password'),
        controller: _password,
        obscureText: _obscurePassword,
        autofillHints: const [AutofillHints.password],
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(
          labelText: '密码',
          prefixIcon: const Icon(Icons.lock_outline),
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
            tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
            icon: Icon(
              _obscurePassword
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
            onPressed: () => setState(
              () => _obscurePassword = !_obscurePassword,
            ),
          ),
        ),
      ),
      const SizedBox(height: 14),
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: _buildCaptchaBox(scheme, theme)),
          const SizedBox(width: 8),
          IconButton.outlined(
            tooltip: '换一道验证码',
            onPressed: _captchaLoading ? null : _loadCaptcha,
            icon: const Icon(Icons.refresh, size: 20),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: TextField(
              key: const Key('auth_captcha'),
              controller: _captchaInput,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: '验证码',
                hintText: '输入计算结果',
                prefixIcon: Icon(Icons.verified_outlined),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: _captchaLoading ? null : _autoSolve,
            child: const Text('自动计算'),
          ),
        ],
      ),
      const SizedBox(height: 24),
      FilledButton(
        key: const Key('auth_submit'),
        onPressed: _submitting ? null : _submit,
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
        ),
        child: _submitting
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              )
            : const Text('登录'),
      ),
      const SizedBox(height: 10),
      Center(
        child: TextButton(
          key: const Key('auth_goto_register'),
          onPressed: _submitting ? null : () => _switchMode(true),
          child: const Text('还没有账号？注册'),
        ),
      ),
    ];
  }

  List<Widget> _buildRegisterForm() {
    return [
      TextField(
        key: const Key('auth_register_nickname'),
        controller: _nickname,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.nickname],
        decoration: InputDecoration(
          labelText: '昵称',
          hintText: '2-16 个字符',
          prefixIcon: const Icon(Icons.person_outline),
          border: const OutlineInputBorder(),
          errorText: _nicknameError,
        ),
      ),
      const SizedBox(height: 14),
      TextField(
        key: const Key('auth_register_email'),
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(
          labelText: '邮箱',
          hintText: 'you@example.com',
          prefixIcon: const Icon(Icons.mail_outline),
          border: const OutlineInputBorder(),
          errorText: _emailError,
        ),
      ),
      const SizedBox(height: 14),
      TextField(
        key: const Key('auth_register_password'),
        controller: _password,
        obscureText: _obscurePassword,
        autofillHints: const [AutofillHints.newPassword],
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(
          labelText: '密码',
          hintText: '至少 6 位',
          prefixIcon: const Icon(Icons.lock_outline),
          border: const OutlineInputBorder(),
          errorText: _passwordError,
          suffixIcon: IconButton(
            tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
            icon: Icon(
              _obscurePassword
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
            onPressed: () => setState(
              () => _obscurePassword = !_obscurePassword,
            ),
          ),
        ),
      ),
      const SizedBox(height: 14),
      TextField(
        key: const Key('auth_register_confirm'),
        controller: _confirmPassword,
        obscureText: _obscureConfirm,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submitRegister(),
        decoration: InputDecoration(
          labelText: '确认密码',
          prefixIcon: const Icon(Icons.lock_reset_outlined),
          border: const OutlineInputBorder(),
          errorText: _confirmError,
          suffixIcon: IconButton(
            tooltip: _obscureConfirm ? '显示密码' : '隐藏密码',
            icon: Icon(
              _obscureConfirm
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
            onPressed: () => setState(
              () => _obscureConfirm = !_obscureConfirm,
            ),
          ),
        ),
      ),
      const SizedBox(height: 24),
      FilledButton(
        key: const Key('auth_register_submit'),
        onPressed: _submitting ? null : _submitRegister,
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
        ),
        child: _submitting
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              )
            : const Text('注册'),
      ),
      const SizedBox(height: 10),
      Center(
        child: TextButton(
          key: const Key('auth_goto_login'),
          onPressed: _submitting ? null : () => _switchMode(false),
          child: const Text('已有账号？去登录'),
        ),
      ),
    ];
  }

  Widget _buildCaptchaBox(ColorScheme scheme, ThemeData theme) {
    return Container(
      height: 52,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: _captchaLoading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(
              _captchaHint ?? '',
              style: theme.textTheme.titleMedium?.copyWith(
                letterSpacing: 2,
                fontWeight: FontWeight.w600,
                color: _captcha == null ? scheme.error : scheme.onSurface,
              ),
            ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: const BorderRadius.all(Radius.circular(10)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 18, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: scheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
