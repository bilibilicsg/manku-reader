import 'package:flutter/foundation.dart';
import 'package:mhk_source/mhk_source.dart';

import '../data/source_provider.dart';
import '../storage/library_store.dart';

/// 站内账号登录态：保存 cookie 与昵称，供「我的」页展示。
///
/// 登录能力来自当前数据源（[AuthSource]）。纯阅读器版没有源、或导入的 JSON
/// 源不支持登录时，[supported] 为 false，UI 自动隐藏登录入口。
class AuthState extends ChangeNotifier {
  AuthState({required SourceProvider provider, required LibraryStore store})
      : _provider = provider,
        _store = store;

  final SourceProvider _provider;
  final LibraryStore _store;

  bool ready = false;
  String? email;
  String? nickname;
  String? _cookie;

  /// 当前源是否支持登录。
  bool get supported => _api != null;

  bool get isLoggedIn => _cookie != null && _cookie!.isNotEmpty;

  AuthSource? get _api {
    final s = _provider.activeSource;
    return s is AuthSource ? s as AuthSource : null;
  }

  AuthSource get _requireApi {
    final a = _api;
    if (a == null) throw StateError('当前数据源不支持登录');
    return a;
  }

  Future<void> init() async {
    final session = await _store.loadSession();
    if (session != null) {
      email = session['email'];
      nickname = session['nickname'];
      _cookie = session['cookie'];
    }
    ready = true;
    notifyListeners();
  }

  Future<LoginResult> login({
    required String email,
    required String password,
    required String captchaId,
    required String captcha,
  }) async {
    final result = await _requireApi.login(
      email: email,
      password: password,
      captchaId: captchaId,
      captcha: captcha,
    );
    if (result.success) {
      final nick = email.split('@').first;
      this.email = email;
      nickname = nick;
      _cookie = result.cookies;
      await _store.saveSession({
        'email': email,
        'nickname': nick,
        'cookie': result.cookies,
      });
      notifyListeners();
    }
    return result;
  }

  Future<void> logout() async {
    _cookie = null;
    email = null;
    nickname = null;
    await _store.clearSession();
    notifyListeners();
  }

  Future<Captcha> fetchCaptcha() => _requireApi.captcha();

  /// 注册：成功不自动登录，由 UI 提示后切回登录表单。
  Future<LoginResult> register({
    required String nickname,
    required String email,
    required String password,
  }) =>
      _requireApi.register(nickname: nickname, email: email, password: password);
}
