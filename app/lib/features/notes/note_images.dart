import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../courses/courses_api.dart';

/// 笔记里的图片：截帧和插入的图片存成「我的文件」，笔记里写 ![](kcfile:文件id)，
/// 显示时再换成有时效的下载地址（地址过期也不影响笔记）。
const kcFileScheme = 'kcfile:';

int? kcFileId(String src) => src.startsWith(kcFileScheme) ? int.tryParse(src.substring(kcFileScheme.length)) : null;

/// 文件 id → 下载地址。同一时刻要的多张图合并成一次请求；地址缓存 10 分钟（后端签发的有效期更长）
class FileUrlResolver {
  FileUrlResolver(this._c);
  final ApiClient _c;
  final Map<int, (String?, DateTime)> _cache = {};
  final Map<int, Completer<String?>> _waiting = {};
  Timer? _batch;

  Future<String?> url(int id) {
    final hit = _cache[id];
    if (hit != null && DateTime.now().difference(hit.$2) < const Duration(minutes: 10)) {
      return Future.value(hit.$1);
    }
    final c = _waiting.putIfAbsent(id, Completer.new);
    _batch ??= Timer(const Duration(milliseconds: 30), _flush);
    return c.future;
  }

  /// 刚上传 / 截好的图，直接把地址放进缓存
  void remember(int id, String url) => _cache[id] = (url, DateTime.now());

  Future<void> _flush() async {
    _batch = null;
    final pending = Map.of(_waiting);
    _waiting.clear();
    try {
      final j = await _c.get<Json>('/files/urls', query: {'ids': pending.keys.join(',')});
      for (final e in pending.entries) {
        final u = j['${e.key}'] as String?;
        _cache[e.key] = (u, DateTime.now());
        e.value.complete(u);
      }
    } catch (_) {
      for (final c in pending.values) {
        c.complete(null);
      }
    }
  }
}

final fileUrlResolverProvider = Provider((ref) => FileUrlResolver(ref.watch(apiClientProvider)));

/// 显示一张笔记图片（kcfile: 或普通网址），点开全屏查看
class NoteImage extends ConsumerStatefulWidget {
  const NoteImage({super.key, required this.src, this.maxHeight = 360});
  final String src;
  final double maxHeight;

  @override
  ConsumerState<NoteImage> createState() => _NoteImageState();
}

class _NoteImageState extends ConsumerState<NoteImage> {
  // 编辑器会频繁重建图片块（光标闪烁等），地址只查一次，不然一直停在「加载中」
  Future<String?>? _url;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(NoteImage old) {
    super.didUpdateWidget(old);
    if (old.src != widget.src) _resolve();
  }

  void _resolve() {
    final id = kcFileId(widget.src);
    _url = id == null ? null : ref.read(fileUrlResolverProvider).url(id);
  }

  @override
  Widget build(BuildContext context) {
    final src = widget.src;
    final maxHeight = widget.maxHeight;
    final id = kcFileId(src);
    final cs = Theme.of(context).colorScheme;
    Widget frame(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: ClipRRect(borderRadius: BorderRadius.circular(8), child: child),
      ),
    );
    Widget placeholder(String text, IconData icon) => frame(
      Container(
        height: 120,
        color: cs.surfaceContainerHighest,
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: cs.outline),
            const SizedBox(width: 6),
            Text(text, style: TextStyle(color: cs.outline)),
          ],
        ),
      ),
    );
    Widget shown(String url) => frame(
      GestureDetector(
        onTap: () => showDialog<void>(
          context: context,
          builder: (ctx) => Dialog.fullscreen(
            backgroundColor: Colors.black,
            child: Stack(
              children: [
                Positioned.fill(child: InteractiveViewer(maxScale: 5, child: Image.network(url))),
                Positioned(
                  top: 8,
                  right: 8,
                  child: IconButton(
                    color: Colors.white,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ),
              ],
            ),
          ),
        ),
        child: Image.network(
          url,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => placeholder('图片加载失败', Icons.broken_image_outlined),
        ),
      ),
    );
    if (id == null) return shown(src);
    return FutureBuilder<String?>(
      future: _url,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return placeholder('图片加载中', Icons.image_outlined);
        return snap.data == null ? placeholder('图片已删除', Icons.hide_image_outlined) : shown(snap.data!);
      },
    );
  }
}

/// 编辑器里的图片块
class NoteImageEmbedBuilder extends EmbedBuilder {
  const NoteImageEmbedBuilder();

  @override
  String get key => BlockEmbed.imageType;

  @override
  String toPlainText(Embed node) => '[图片]';

  @override
  Widget build(BuildContext context, EmbedContext embedContext) =>
      NoteImage(src: embedContext.node.value.data as String);
}

/// 在光标处插入一张图片（单独一行）
void insertImage(QuillController controller, String src) {
  final sel = controller.selection;
  final at = sel.isValid ? sel.start : controller.document.length - 1;
  controller.replaceText(at, sel.isValid ? sel.end - sel.start : 0, BlockEmbed.image(src), null);
  controller.replaceText(at + 1, 0, '\n', TextSelection.collapsed(offset: at + 2));
}

/// 从相册 / 文件选一张图片上传成「我的文件」，返回 kcfile: 引用
Future<String?> pickAndUploadImage(WidgetRef ref) async {
  final files = await FilePicker.pickFiles(type: FileType.image);
  if (files.isEmpty) return null;
  final id = await ref.read(coursesApiProvider).upload(files.first);
  return '$kcFileScheme$id';
}
