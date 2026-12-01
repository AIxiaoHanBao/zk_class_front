import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../courses/courses_page.dart' show showError;
import '../courses/models.dart' show formatBytes;
import 'member_api.dart';

/// 存储整理：列出计入配额的文件，勾选清除时要保留的（总量不超过当前额度）。
/// 超额宽限期到期时，没勾选的文件按「最久没访问的先删」清除到额度以内。
class StoragePage extends ConsumerStatefulWidget {
  const StoragePage({super.key});

  @override
  ConsumerState<StoragePage> createState() => _StoragePageState();
}

class _StoragePageState extends ConsumerState<StoragePage> {
  List<StorageFile>? _files;
  int _quota = 0;
  final Set<int> _keep = {};
  bool _dirty = false;
  bool _saving = false;
  bool _byAccess = false; // 排序：按大小 / 按最近访问

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final (q, files) = await ref.read(memberApiProvider).files();
      if (!mounted) return;
      setState(() {
        _quota = q;
        _files = files;
        _keep
          ..clear()
          ..addAll(files.where((f) => f.keep).map((f) => f.id));
        _dirty = false;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  int get _keepBytes =>
      (_files ?? const []).where((f) => _keep.contains(f.id)).fold(0, (a, f) => a + f.size);
  int get _usedBytes => (_files ?? const []).fold(0, (a, f) => a + f.size);

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(memberApiProvider).setKeep(_keep.toList());
      setState(() => _dirty = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已保存要保留的文件')));
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _date(DateTime? d) => d == null ? '从没打开过' : '${d.year}-${d.month}-${d.day}';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final files = _files;
    final over = _keepBytes > _quota;
    final sorted = [...?files]
      ..sort(
        (a, b) => _byAccess
            ? (a.lastAccessedAt ?? a.createdAt).compareTo(b.lastAccessedAt ?? b.createdAt)
            : b.size.compareTo(a.size),
      );
    return Scaffold(
      appBar: AppBar(
        title: const Text('存储整理'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(
              onPressed: !_dirty || _saving || over ? null : _save,
              child: Text(_saving ? '保存中' : '保存'),
            ),
          ),
        ],
      ),
      body: files == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  color: over ? cs.errorContainer : cs.surfaceContainerHighest,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '已选保留 ${formatBytes(_keepBytes)} / 额度 ${formatBytes(_quota)}',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: over ? cs.onErrorContainer : null,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        over
                            ? '勾选的超过额度了，去掉一些再保存'
                            : '共 ${files.length} 个文件 ${formatBytes(_usedBytes)}。超额清除时只删没勾选的，最久没打开的先删，删到额度以内为止；'
                                  '被删的文件对应课时会显示「源文件已清除」，笔记和标记都保留。',
                        style: TextStyle(
                          fontSize: 12,
                          color: over ? cs.onErrorContainer : cs.outline,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Row(
                    children: [
                      SegmentedButton<bool>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(visualDensity: VisualDensity.compact),
                        segments: const [
                          ButtonSegment(value: false, label: Text('按大小')),
                          ButtonSegment(value: true, label: Text('最久没打开')),
                        ],
                        selected: {_byAccess},
                        onSelectionChanged: (v) => setState(() => _byAccess = v.first),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => context.push('/courses'),
                        child: const Text('去删课时'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: files.isEmpty
                      ? Center(
                          child: Text('没有计入配额的文件', style: TextStyle(color: cs.outline)),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.only(bottom: 32),
                          itemCount: sorted.length,
                          itemBuilder: (_, i) {
                            final f = sorted[i];
                            return CheckboxListTile(
                              value: _keep.contains(f.id),
                              onChanged: (v) => setState(() {
                                v == true ? _keep.add(f.id) : _keep.remove(f.id);
                                _dirty = true;
                              }),
                              secondary: Icon(
                                f.mime.startsWith('video')
                                    ? Icons.movie_outlined
                                    : (f.mime.startsWith('image')
                                          ? Icons.image_outlined
                                          : Icons.description_outlined),
                              ),
                              title: Text(f.filename, maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(
                                '${formatBytes(f.size)} · 最近打开 ${_date(f.lastAccessedAt)}'
                                '${f.usedIn.isEmpty ? '' : '\n${f.usedIn.join('、')}'}',
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                              isThreeLine: f.usedIn.isNotEmpty,
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
