import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../courses/courses_page.dart' show showError;
import 'review_api.dart';

/// 编辑 / 新建一张卡片；返回 (问题, 答案)
Future<(String, String)?> editCardDialog(BuildContext context, {String front = '', String back = '', String? hint}) {
  final f = TextEditingController(text: front);
  final b = TextEditingController(text: back);
  return showDialog<(String, String)>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(front.isEmpty ? '新建卡片' : '编辑卡片'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hint != null) Text(hint, style: TextStyle(fontSize: 12, color: Theme.of(ctx).colorScheme.outline)),
            TextField(
              controller: f,
              autofocus: true,
              maxLines: 3,
              minLines: 1,
              decoration: const InputDecoration(labelText: '问题'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: b,
              maxLines: 6,
              minLines: 2,
              decoration: const InputDecoration(labelText: '答案'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
        FilledButton(
          onPressed: () {
            if (f.text.trim().isEmpty || b.text.trim().isEmpty) return;
            Navigator.pop(ctx, (f.text.trim(), b.text.trim()));
          },
          child: const Text('保存'),
        ),
      ],
    ),
  );
}

/// 卡片管理：按课时分组，可以编辑、暂停、重新学、删除
class CardsPage extends ConsumerStatefulWidget {
  const CardsPage({super.key, this.courseId, this.itemId});
  final int? courseId;
  final int? itemId;

  @override
  ConsumerState<CardsPage> createState() => _CardsPageState();
}

class _CardsPageState extends ConsumerState<CardsPage> {
  List<Flashcard>? _cards;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final cards = await ref.read(reviewApiProvider).list(courseId: widget.courseId, itemId: widget.itemId);
      if (mounted) setState(() => _cards = cards);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _act(Flashcard c, String action) async {
    final api = ref.read(reviewApiProvider);
    try {
      switch (action) {
        case 'edit':
          final r = await editCardDialog(context, front: c.front, back: c.back);
          if (r == null) return;
          await api.update(c.id, {'front': r.$1, 'back': r.$2});
        case 'suspend':
          await api.update(c.id, {'suspended': !c.suspended});
        case 'reset':
          await api.update(c.id, {'reset': true});
        case 'delete':
          await api.remove(c.id);
        case 'open':
          if (c.route != null) await context.push(c.route!);
          return;
      }
      ref.invalidate(cardStatsProvider);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cards = _cards;
    final cs = Theme.of(context).colorScheme;
    final groups = <String, List<Flashcard>>{};
    for (final c in cards ?? const <Flashcard>[]) {
      groups.putIfAbsent(c.itemTitle ?? '其他', () => []).add(c);
    }
    return Scaffold(
      appBar: AppBar(title: Text('复习卡片${cards != null ? '（${cards.length}）' : ''}')),
      body: cards == null
          ? const Center(child: CircularProgressIndicator())
          : cards.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  '还没有卡片。\n在学习页点右上角的「复习卡」，可以让 AI 出题，或者自己做一张。',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: cs.outline),
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  for (final e in groups.entries) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                      child: Text(e.key, style: Theme.of(context).textTheme.titleSmall),
                    ),
                    for (final c in e.value)
                      Card(
                        child: ListTile(
                          title: Text(c.front, style: TextStyle(color: c.suspended ? cs.outline : null)),
                          subtitle: Text(
                            [
                              c.back,
                              [
                                if (c.ai) 'AI 出题',
                                if (c.anchorLabel != null) c.anchorLabel!,
                                if (c.suspended)
                                  '已暂停'
                                else if (c.isNew)
                                  '新卡'
                                else
                                  '间隔 ${intervalLabel(c.intervalDays)}',
                              ].join(' · '),
                            ].join('\n'),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                          isThreeLine: true,
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) => _act(c, v),
                            itemBuilder: (_) => [
                              const PopupMenuItem(value: 'edit', child: Text('编辑')),
                              if (c.route != null) const PopupMenuItem(value: 'open', child: Text('回到课时')),
                              PopupMenuItem(value: 'suspend', child: Text(c.suspended ? '恢复复习' : '暂停复习')),
                              if (!c.isNew) const PopupMenuItem(value: 'reset', child: Text('重新学')),
                              const PopupMenuItem(value: 'delete', child: Text('删除')),
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}
