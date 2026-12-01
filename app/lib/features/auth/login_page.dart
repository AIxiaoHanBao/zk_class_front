import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/brand.dart';
import '../../core/theme.dart';
import 'agreement.dart';
import 'session.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _nickname = TextEditingController();
  bool _registerMode = false;
  bool _busy = false;
  bool _obscure = true;
  bool _agreed = false;
  bool _allowAi = true; // 同意协议时默认允许 AI 分析，可以取消

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _nickname.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (!_agreed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先阅读并同意《用户协议与隐私说明》')),
      );
      return;
    }
    setState(() => _busy = true);
    final session = ref.read(sessionProvider.notifier);
    try {
      if (_registerMode) {
        await session.register(
          _username.text.trim(),
          _password.text,
          _nickname.text.trim(),
          allowAiAnalysis: _allowAi,
        );
      } else {
        await session.login(_username.text.trim(), _password.text, agree: true);
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: BrandMark(size: 96)),
                    const SizedBox(height: 4),
                    Text(
                      kBrandName,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: 6,
                        color: theme.brightness == Brightness.light ? AppColors.navy : theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(_registerMode ? '创建账号' : '欢迎回来',
                        textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text('看课、记笔记、让 AI 帮你整理重点',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.outline)),
                    const SizedBox(height: 28),
                    TextFormField(
                      controller: _username,
                      decoration: const InputDecoration(hintText: '用户名', prefixIcon: Icon(Icons.person_outline)),
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.username],
                      validator: (v) {
                        final s = v?.trim() ?? '';
                        if (s.isEmpty) return '请输入用户名';
                        if (_registerMode && !RegExp(r'^[A-Za-z0-9_]{3,32}$').hasMatch(s)) {
                          return '3–32 位字母、数字或下划线';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    if (_registerMode) ...[
                      TextFormField(
                        controller: _nickname,
                        decoration: const InputDecoration(hintText: '昵称（可选）', prefixIcon: Icon(Icons.badge_outlined)),
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(
                      controller: _password,
                      obscureText: _obscure,
                      decoration: InputDecoration(
                        hintText: '密码',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      autofillHints: [_registerMode ? AutofillHints.newPassword : AutofillHints.password],
                      onFieldSubmitted: (_) => _submit(),
                      validator: (v) {
                        if ((v ?? '').isEmpty) return '请输入密码';
                        if (_registerMode && v!.length < 8) return '密码至少 8 位';
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    AgreeCheck(value: _agreed, onChanged: (v) => setState(() => _agreed = v)),
                    if (_registerMode) AllowAiCheck(value: _allowAi, onChanged: (v) => setState(() => _allowAi = v)),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                          : Text(_registerMode ? '注册并登录' : '登录'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _busy ? null : () => setState(() => _registerMode = !_registerMode),
                      child: Text(_registerMode ? '已有账号？去登录' : '还没有账号？注册一个'),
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
