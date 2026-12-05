import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/brand.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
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
    hapticTap();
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
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: Stack(
        children: [
          // 柔和品牌氛围渐变底
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? const [Color(0xFF0A1120), Color(0xFF0F1E3A), Color(0xFF0A162B)]
                      : const [Color(0xFFE9F2FF), Color(0xFFF6F9FE), Color(0xFFEAF7FE)],
                ),
              ),
            ),
          ),
          // 右上角柔光装饰圆
          Positioned(
            top: -110,
            right: -90,
            child: IgnorePointer(
              child: Container(
                width: 300,
                height: 300,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.cyan.withValues(alpha: isDark ? 0.14 : 0.22),
                      AppColors.cyan.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // 左下角柔光装饰圆
          Positioned(
            bottom: -120,
            left: -80,
            child: IgnorePointer(
              child: Container(
                width: 320,
                height: 320,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.blue.withValues(alpha: isDark ? 0.16 : 0.15),
                      AppColors.blue.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: cs.surface.withValues(alpha: isDark ? 0.88 : 0.96),
                            boxShadow: AppColors.softShadow(context, tint: AppColors.blue),
                          ),
                          child: const BrandMark(size: 64),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        kBrandName,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 8,
                          color: isDark ? Colors.white : AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '看课、记笔记，让 AI 帮你整理知识脉络',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(color: cs.outline),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          StatusPill('智能字幕', color: cs.primary, icon: Icons.subtitles_outlined),
                          StatusPill('知识图谱', color: AppColors.aiColorOf(context), icon: Icons.hub_outlined),
                          const StatusPill('AI 排课', color: AppColors.success, icon: Icons.auto_awesome_rounded),
                        ],
                      ),
                      const SizedBox(height: 22),
                      SoftCard(
                        padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                        radius: 24,
                        child: Form(
                          key: _form,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // 登录 / 注册 胶囊分段切换
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: AppColors.softSurfaceOf(context),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  children: [
                                    _ModeTab(
                                      label: '密码登录',
                                      selected: !_registerMode,
                                      onTap: _busy ? null : () => setState(() => _registerMode = false),
                                    ),
                                    _ModeTab(
                                      label: '注册账号',
                                      selected: _registerMode,
                                      onTap: _busy ? null : () => setState(() => _registerMode = true),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 20),
                              TextFormField(
                                controller: _username,
                                decoration: const InputDecoration(
                                  hintText: '用户名',
                                  prefixIcon: Icon(Icons.person_outline_rounded),
                                ),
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
                              AnimatedSize(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                                child: _registerMode
                                    ? Padding(
                                        padding: const EdgeInsets.only(top: 12),
                                        child: TextFormField(
                                          controller: _nickname,
                                          decoration: const InputDecoration(
                                            hintText: '昵称（可选，用于展示）',
                                            prefixIcon: Icon(Icons.badge_outlined),
                                          ),
                                          textInputAction: TextInputAction.next,
                                        ),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _password,
                                obscureText: _obscure,
                                decoration: InputDecoration(
                                  hintText: _registerMode ? '设置密码（至少 8 位）' : '密码',
                                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                                  suffixIcon: IconButton(
                                    tooltip: _obscure ? '显示密码' : '隐藏密码',
                                    icon: Icon(
                                      _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                    ),
                                    onPressed: () => setState(() => _obscure = !_obscure),
                                  ),
                                ),
                                autofillHints: [
                                  _registerMode ? AutofillHints.newPassword : AutofillHints.password,
                                ],
                                onFieldSubmitted: (_) => _submit(),
                                validator: (v) {
                                  if ((v ?? '').isEmpty) return '请输入密码';
                                  if (_registerMode && v!.length < 8) return '密码至少 8 位';
                                  return null;
                                },
                              ),
                              const SizedBox(height: 12),
                              AgreeCheck(value: _agreed, onChanged: (v) => setState(() => _agreed = v)),
                              AnimatedSize(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                                child: _registerMode
                                    ? AllowAiCheck(value: _allowAi, onChanged: (v) => setState(() => _allowAi = v))
                                    : const SizedBox.shrink(),
                              ),
                              const SizedBox(height: 14),
                              SizedBox(
                                height: 50,
                                child: FilledButton(
                                  onPressed: _busy ? null : _submit,
                                  child: _busy
                                      ? const SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                                        )
                                      : Text(_registerMode ? '创建账号并开启学习' : '立即登录'),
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
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({required this.label, required this.selected, this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: GestureDetector(
        onTap: onTap == null
            ? null
            : () {
                hapticSelect();
                onTap!();
              },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? cs.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            boxShadow: selected ? AppColors.softShadow(context) : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? cs.primary : cs.outline,
            ),
          ),
        ),
      ),
    );
  }
}
