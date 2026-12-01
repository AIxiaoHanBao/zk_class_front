import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/markdown.dart';
import 'session.dart';

class Agreement {
  Agreement({required this.version, required this.title, required this.content});

  factory Agreement.fromJson(Map<String, dynamic> j) =>
      Agreement(version: j['version'] as String, title: j['title'] as String, content: j['content'] as String);

  final String version;
  final String title;
  final String content;
}

/// 用户协议与隐私说明（登录前就能看，管理端「系统设置」里可改）
final agreementProvider = FutureProvider<Agreement>(
  (ref) async => Agreement.fromJson(await ref.read(apiClientProvider).get<Map<String, dynamic>>('/auth/agreement')),
);

class AgreementPage extends ConsumerWidget {
  const AgreementPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(agreementProvider);
    return Scaffold(
      appBar: AppBar(title: Text(a.value?.title ?? '用户协议与隐私说明')),
      body: a.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (a) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('版本 ${a.version}', style: TextStyle(color: Theme.of(context).colorScheme.outline)),
                  const SizedBox(height: 8),
                  AppMarkdown(data: a.content),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 「我已阅读并同意《用户协议与隐私说明》」，点书名号打开协议
class AgreeCheck extends StatelessWidget {
  const AgreeCheck({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Checkbox(value: value, onChanged: (v) => onChanged(v ?? false)),
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              GestureDetector(onTap: () => onChanged(!value), child: const Text('我已阅读并同意')),
              GestureDetector(
                onTap: () => context.push('/agreement'),
                child: Text('《用户协议与隐私说明》', style: TextStyle(color: cs.primary)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 「允许 AI 分析我的笔记和标记」：同意协议时默认勾选，可以取消
class AllowAiCheck extends StatelessWidget {
  const AllowAiCheck({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => onChanged(!value),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Checkbox(value: value, onChanged: (v) => onChanged(v ?? false)),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('允许 AI 分析我的笔记和标记'),
                  const SizedBox(height: 2),
                  Text('用于生成 AI 笔记、侧重点总结、知识图谱和学习建议，随时可以在「我的」里关闭', style: TextStyle(fontSize: 12, color: cs.outline)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 协议更新后（或老账号第一次）打开 App：请用户重新确认
Future<void> showReconsent(BuildContext context, WidgetRef ref, Me me) async {
  var agree = false;
  var allowAi = true;
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('用户协议更新'),
        content: SizedBox(
          width: 380, // AlertDialog 按内容的固有宽度排版，不给宽度时长说明文字不会换行
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('继续使用前，请阅读并同意最新的用户协议与隐私说明。'),
              const SizedBox(height: 8),
              AgreeCheck(value: agree, onChanged: (v) => setState(() => agree = v)),
              AllowAiCheck(value: allowAi, onChanged: (v) => setState(() => allowAi = v)),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('不同意并退出')),
          FilledButton(onPressed: agree ? () => Navigator.pop(ctx, true) : null, child: const Text('同意')),
        ],
      ),
    ),
  );
  final session = ref.read(sessionProvider.notifier);
  if (ok == true) {
    try {
      await session.agree(me.agreementVersion, allowAi);
    } on ApiException catch (e) {
      ref.invalidate(agreementProvider);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      await session.reload();
    }
  } else {
    await session.logout();
  }
}
