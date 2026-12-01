import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../courses/ai_reports.dart';
import '../courses/courses_page.dart';
import 'plan_api.dart';

/// AI 排课对话：AI 依次问空闲时间、特殊时期、节假日、优先级，用户随便怎么回答都行；
/// 问完后复述给用户确认，点「开始排课」由算法排课。
class PlanChatPage extends ConsumerStatefulWidget {
  const PlanChatPage({super.key});

  @override
  ConsumerState<PlanChatPage> createState() => _PlanChatPageState();
}

/// 每一步的快捷回答
const _quick = [
  ['平时晚上 8 点到 10 点，最多 1 小时；周末上午 9 点到 12 点', '每天晚上 7 点半到 9 点半'],
  ['没有'],
  ['不学', '和周末一样', '每天 1 小时'],
  ['没有'],
];

class _PlanChatPageState extends ConsumerState<PlanChatPage> {
  late final PlanApi _api = ref.read(planApiProvider);
  final _input = TextEditingController();
  final _scroll = ScrollController();
  ChatState? _chat;
  bool _sending = false;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _open({bool restart = false}) async {
    try {
      if (!restart) {
        final d = await _api.load(dateOnly(DateTime.now()), days: 1);
        if (d.chat.active) return _set(d.chat);
      }
      if (!mounted) return;
      final c = await withAiConsent(
        context,
        ref,
        _api.chatStart,
        reason: 'AI 排课需要读取你的课程和学习进度，并把你的回答发给大模型解析。',
      );
      if (c == null) {
        if (mounted) context.pop();
        return;
      }
      _set(c);
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
      context.pop();
    }
  }

  void _set(ChatState c) {
    if (!mounted) return;
    setState(() => _chat = c);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send([String? text]) async {
    final t = (text ?? _input.text).trim();
    if (t.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      // 先把自己的话显示出来
      _chat = ChatState({
        ..._chat!.j,
        'messages': [
          ..._chat!.j['messages'] as List,
          {'role': 'user', 'text': t},
        ],
      });
    });
    _input.clear();
    try {
      _set(await _api.chatSend(t));
    } catch (e) {
      if (mounted) showError(context, e);
      await _open();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _finish() async {
    setState(() => _finishing = true);
    try {
      await _api.chatFinish();
      ref.read(planVersionProvider.notifier).bump();
      if (mounted) context.pop(true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _finishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = _chat;
    return Scaffold(
      appBar: AppBar(
        title: Text(c == null ? 'AI 排课' : 'AI 排课（${c.step.clamp(0, c.steps)}/${c.steps}）'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'restart') {
                await _open(restart: true);
              } else if (v == 'cancel') {
                await _api.chatCancel();
                if (context.mounted) context.pop();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'restart', child: Text('重新开始')),
              PopupMenuItem(value: 'cancel', child: Text('放弃（退回点数）')),
            ],
          ),
        ],
      ),
      body: c == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    children: [
                      for (final (role, text) in c.messages)
                        _Bubble(mine: role == 'user', text: text),
                      if (_sending)
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (c.ready)
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _finishing ? null : () => _open(restart: true),
                              child: const Text('重新回答'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: FilledButton.icon(
                              onPressed: _finishing ? null : _finish,
                              icon: _finishing
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.event_available_rounded),
                              label: Text(_finishing ? '正在排课…' : '开始排课'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  if (c.step < _quick.length)
                    SizedBox(
                      height: 44,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        children: [
                          for (final q in _quick[c.step])
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ActionChip(
                                label: Text(q, overflow: TextOverflow.ellipsis),
                                onPressed: _sending ? null : () => _send(q),
                              ),
                            ),
                        ],
                      ),
                    ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 8, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _input,
                              enabled: !_sending,
                              minLines: 1,
                              maxLines: 4,
                              maxLength: 500,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _send(),
                              decoration: const InputDecoration(
                                hintText: '随便说，比如「工作日晚上 8 点后有空」',
                                counterText: '',
                              ),
                            ),
                          ),
                          IconButton.filled(
                            tooltip: '发送',
                            onPressed: _sending ? null : _send,
                            icon: const Icon(Icons.send_rounded),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (!c.ready)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '这次对话扣 3 点，排完才确认；放弃会退回',
                      style: theme.textTheme.labelSmall?.copyWith(color: cs.outline),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.mine, required this.text});
  final bool mine;
  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: mine ? cs.primary : cs.surfaceContainerHighest,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(mine ? 16 : 4),
              bottomRight: Radius.circular(mine ? 4 : 16),
            ),
          ),
          child: SelectableText(
            text,
            style: TextStyle(color: mine ? cs.onPrimary : cs.onSurface, height: 1.4),
          ),
        ),
      ),
    );
  }
}
