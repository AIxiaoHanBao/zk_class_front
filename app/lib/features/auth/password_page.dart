import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import 'session.dart';

/// 修改密码。批量导入 / 管理员重置的初始密码第一次登录时强制打开（改完才能用 App，可以换账号）；
/// 平时从「我的」进来就是普通的改密码。
class PasswordPage extends ConsumerStatefulWidget {
  const PasswordPage({super.key});

  @override
  ConsumerState<PasswordPage> createState() => _PasswordPageState();
}

class _PasswordPageState extends ConsumerState<PasswordPage> {
  final _form = GlobalKey<FormState>();
  final _old = TextEditingController();
  final _pwd = TextEditingController();
  final _again = TextEditingController();
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    _old.dispose();
    _pwd.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _submit(bool forced) async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref.read(sessionProvider.notifier).changePassword(_old.text, _pwd.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('密码已修改，其他设备上的登录已失效')));
      if (forced) {
        context.go('/splash'); // 改完初始密码：进 App（splash 会跳到第一个能用的页面）
      } else if (context.canPop()) {
        context.pop();
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    final forced = me?.mustChangePassword ?? false;
    final theme = Theme.of(context);
    final eye = IconButton(
      icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
      onPressed: () => setState(() => _obscure = !_obscure),
    );
    return PopScope(
      canPop: !forced,
      child: Scaffold(
        appBar: AppBar(
          title: Text(forced ? '设置新密码' : '修改密码'),
          automaticallyImplyLeading: !forced,
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (forced) ...[
                    Text('${me?.displayName ?? ''}，欢迎使用知序', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 8),
                    Text(
                      '你的账号是学校 / 管理员统一创建的，现在用的是初始密码。为了账号安全，请先设置一个只有你知道的新密码。',
                      style: TextStyle(color: theme.colorScheme.outline),
                    ),
                    const SizedBox(height: 20),
                  ],
                  TextFormField(
                    controller: _old,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      labelText: forced ? '初始密码' : '原密码',
                      prefixIcon: const Icon(Icons.lock_outline),
                    ),
                    validator: (v) => (v ?? '').isEmpty ? '请输入${forced ? '初始密码' : '原密码'}' : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _pwd,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      labelText: '新密码（8–64 位）',
                      prefixIcon: const Icon(Icons.key_outlined),
                      suffixIcon: eye,
                    ),
                    validator: (v) {
                      v ??= '';
                      if (v.length < 8 || v.length > 64) return '密码长度 8–64 位';
                      if (v == _old.text) return '新密码不能和原密码一样';
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _again,
                    obscureText: _obscure,
                    decoration: const InputDecoration(
                      labelText: '再输一次新密码',
                      prefixIcon: Icon(Icons.key_outlined),
                    ),
                    validator: (v) => v != _pwd.text ? '两次输入的密码不一样' : null,
                    onFieldSubmitted: (_) => _submit(forced),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _busy ? null : () => _submit(forced),
                    child: Text(_busy ? '提交中…' : '确定'),
                  ),
                  if (forced) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _busy ? null : () => ref.read(sessionProvider.notifier).logout(),
                      child: const Text('换个账号登录'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
