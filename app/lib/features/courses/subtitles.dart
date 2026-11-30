import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../core/api_client.dart';
import '../notes/notes_api.dart' show formatMs;
import 'courses_page.dart' show showError;

// ---------------- 数据 ----------------

const langLabel = {'zh': '中文', 'en': 'English'};

class SubSeg {
  SubSeg(this.start, this.end, this.text);
  factory SubSeg.fromJson(Json j) =>
      SubSeg(j['start'] as int, j['end'] as int, j['text'] as String);
  final int start;
  final int end;
  final String text;
}

class SubtitleInfo {
  SubtitleInfo({
    required this.id,
    required this.lang,
    required this.source,
    required this.status,
    required this.error,
  });
  factory SubtitleInfo.fromJson(Json j) => SubtitleInfo(
    id: j['id'] as int,
    lang: j['lang'] as String,
    source: j['source'] as String,
    status: j['status'] as String,
    error: j['error'] as String? ?? '',
  );
  final int id;
  final String lang;
  final String source;
  final String status;
  final String error;

  bool get ready => status == 'ready';
  bool get busy => status == 'pending' || status == 'processing';
}

class Chapter {
  Chapter(this.start, this.end, this.title, this.summary);
  factory Chapter.fromJson(Json j) =>
      Chapter(j['start'] as int, j['end'] as int, j['title'] as String, j['summary'] as String? ?? '');
  final int start;
  final int end;
  final String title;
  final String summary;
}

class VideoOutline {
  VideoOutline({
    required this.status,
    required this.error,
    required this.method,
    required this.summary,
    required this.keywords,
    required this.chapters,
  });

  factory VideoOutline.fromJson(Json j) => VideoOutline(
        status: j['status'] as String,
        error: j['error'] as String? ?? '',
        method: j['method'] as String? ?? '',
        summary: j['summary'] as String? ?? '',
        keywords: List<String>.from(j['keywords'] as List? ?? const []),
        chapters: (j['chapters'] as List? ?? const []).map((e) => Chapter.fromJson(e as Json)).toList(),
      );

  final String status;
  final String error;
  final String method; // llm / auto
  final String summary;
  final List<String> keywords;
  final List<Chapter> chapters;

  bool get ready => status == 'ready' && chapters.isNotEmpty;
  bool get busy => status == 'pending' || status == 'processing';
}

class SubtitleOverview {
  SubtitleOverview({
    required this.mediaStatus,
    required this.mediaError,
    required this.subtitles,
    required this.asrAvailable,
    required this.translateAvailable,
    required this.free,
    required this.costAsr,
    required this.costTranslate,
    this.outline,
  });

  factory SubtitleOverview.fromJson(Json j) {
    final media = j['media'] as Json;
    final cost = j['cost'] as Json;
    return SubtitleOverview(
      mediaStatus: media['status'] as String? ?? '',
      mediaError: media['error'] as String? ?? '',
      subtitles: (j['subtitles'] as List)
          .map((e) => SubtitleInfo.fromJson(e as Json))
          .toList(),
      asrAvailable: j['asr_available'] as bool,
      translateAvailable: j['translate_available'] as bool,
      free: j['free'] as bool,
      costAsr: cost['asr'] as int,
      costTranslate: cost['translate'] as int,
      outline: j['outline'] == null ? null : VideoOutline.fromJson(j['outline'] as Json),
    );
  }

  final String mediaStatus;
  final String mediaError;
  final List<SubtitleInfo> subtitles;
  final bool asrAvailable;
  final bool translateAvailable;
  final bool free;
  final int costAsr;
  final int costTranslate;
  final VideoOutline? outline;

  Iterable<SubtitleInfo> get ready => subtitles.where((s) => s.ready);
  bool get busy => mediaStatus == 'processing' || subtitles.any((s) => s.busy) || (outline?.busy ?? false);
  SubtitleInfo? byLang(String lang) =>
      ready.where((s) => s.lang == lang).firstOrNull;
  SubtitleInfo? get original =>
      subtitles.where((s) => s.source == 'asr').lastOrNull;
}

/// 字幕显示方式：关闭 / 某一种语言 / 双语（原文 + 译文）
class CaptionMode {
  const CaptionMode._(this.langs);
  static const off = CaptionMode._([]);
  factory CaptionMode.single(String lang) => CaptionMode._([lang]);
  static const bilingual = CaptionMode._(['zh', 'en']);
  final List<String> langs;
  bool get isOff => langs.isEmpty;
  @override
  bool operator ==(Object other) =>
      other is CaptionMode && other.langs.join() == langs.join();
  @override
  int get hashCode => langs.join().hashCode;
}

/// 二分查找当前时间的字幕
SubSeg? segAt(List<SubSeg> segs, int ms) {
  var lo = 0, hi = segs.length - 1;
  while (lo <= hi) {
    final mid = (lo + hi) >> 1;
    final s = segs[mid];
    if (ms < s.start) {
      hi = mid - 1;
    } else if (ms > s.end) {
      lo = mid + 1;
    } else {
      return s;
    }
  }
  return null;
}

// ---------------- 视频上的字幕 ----------------

class CaptionOverlay extends StatelessWidget {
  const CaptionOverlay({super.key, required this.video, required this.tracks});

  final VideoPlayerController video;
  final List<List<SubSeg>> tracks; // 按显示顺序，双语时原文在上

  @override
  Widget build(BuildContext context) {
    if (tracks.isEmpty) return const SizedBox.shrink();
    // Positioned 必须是 Stack 的直接子节点，所以放在最外层
    return Positioned(
      left: 16,
      right: 16,
      bottom: 14,
      child: ValueListenableBuilder(
        valueListenable: video,
        builder: (_, v, _) {
          final ms = v.position.inMilliseconds;
          final lines = [
            for (final t in tracks) segAt(t, ms)?.text,
          ].whereType<String>().toList();
          if (lines.isEmpty) return const SizedBox.shrink();
          return Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (i, l) in lines.indexed)
                    Text(
                      l,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: i == 0 ? 16 : 13,
                        height: 1.35,
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ---------------- 字幕文稿 ----------------

class TranscriptView extends StatelessWidget {
  const TranscriptView({
    super.key,
    required this.video,
    required this.segs,
    required this.onSeek,
    this.secondary,
  });

  final VideoPlayerController video;
  final List<SubSeg> segs;
  final List<SubSeg>? secondary; // 译文，按同一时间轴对齐
  final void Function(int ms) onSeek;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder(
      valueListenable: video,
      builder: (_, v, _) {
        final now = v.position.inMilliseconds;
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 100),
          itemCount: segs.length,
          itemBuilder: (_, i) {
            final s = segs[i];
            final active = now >= s.start && now <= s.end;
            final tr = secondary != null && i < secondary!.length
                ? secondary![i].text
                : null;
            return ListTile(
              dense: true,
              selected: active,
              selectedTileColor: scheme.primaryContainer.withValues(
                alpha: 0.35,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              leading: Text(
                formatMs(s.start),
                style: TextStyle(color: scheme.outline, fontSize: 12),
              ),
              title: Text(s.text),
              subtitle: tr == null
                  ? null
                  : Text(tr, style: TextStyle(color: scheme.outline)),
              onTap: () => onSeek(s.start),
            );
          },
        );
      },
    );
  }
}

// ---------------- 章节 ----------------

class ChapterView extends StatelessWidget {
  const ChapterView({
    super.key,
    required this.video,
    required this.outline,
    required this.onSeek,
    this.onRegenerate,
  });

  final VideoPlayerController video;
  final VideoOutline outline;
  final void Function(int ms) onSeek;
  final VoidCallback? onRegenerate; // 只有自动分段、且配置了大模型时提供

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ValueListenableBuilder(
      valueListenable: video,
      builder: (_, v, _) {
        final now = v.position.inMilliseconds;
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
          children: [
            if (outline.summary.isNotEmpty || outline.keywords.isNotEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(Icons.auto_awesome_rounded, size: 18, color: scheme.primary),
                      const SizedBox(width: 6),
                      Text('本节大意', style: theme.textTheme.titleSmall),
                    ]),
                    if (outline.summary.isNotEmpty) ...[const SizedBox(height: 8), Text(outline.summary)],
                    if (outline.keywords.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final k in outline.keywords)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(k, style: TextStyle(fontSize: 12, color: scheme.onPrimaryContainer)),
                          ),
                      ]),
                    ],
                  ]),
                ),
              ),
            if (outline.method == 'auto')
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                child: Row(children: [
                  Expanded(
                    child: Text(
                      '按语音停顿自动分段，标题取每段第一句。',
                      style: TextStyle(color: scheme.outline, fontSize: 12),
                    ),
                  ),
                  if (onRegenerate != null)
                    TextButton.icon(
                      onPressed: onRegenerate,
                      icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: const Text('AI 重新分章节'),
                    ),
                ]),
              ),
            for (final (i, c) in outline.chapters.indexed)
              ListTile(
                selected: now >= c.start && now < c.end,
                selectedTileColor: scheme.primaryContainer.withValues(alpha: 0.35),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: scheme.primary.withValues(alpha: 0.12),
                  child: Text('${i + 1}', style: TextStyle(fontSize: 12, color: scheme.primary)),
                ),
                title: Text(c.title),
                subtitle: Text(
                  [formatMs(c.start), if (c.summary.isNotEmpty) c.summary].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => onSeek(c.start),
              ),
          ],
        );
      },
    );
  }
}

/// 当前时间所在的章节
Chapter? chapterAt(List<Chapter> chapters, int ms) =>
    chapters.where((c) => ms >= c.start && ms < c.end).firstOrNull;

// ---------------- 字幕设置 / 生成 ----------------

/// 返回选中的显示方式；生成请求成功时返回 null 并由调用方刷新
Future<CaptionMode?> showSubtitleSheet(
  BuildContext context, {
  required SubtitleOverview overview,
  required CaptionMode current,
  required String basePath,
  required bool canGenerate,
  required VoidCallback onRequested,
}) {
  return showModalBottomSheet<CaptionMode>(
    context: context,
    showDragHandle: true,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (_) => _SubtitleSheet(
      overview: overview,
      current: current,
      basePath: basePath,
      canGenerate: canGenerate,
      onRequested: onRequested,
    ),
  );
}

class _SubtitleSheet extends ConsumerStatefulWidget {
  const _SubtitleSheet({
    required this.overview,
    required this.current,
    required this.basePath,
    required this.canGenerate,
    required this.onRequested,
  });

  final SubtitleOverview overview;
  final CaptionMode current;
  final String basePath;
  final bool canGenerate;
  final VoidCallback onRequested;

  @override
  ConsumerState<_SubtitleSheet> createState() => _SubtitleSheetState();
}

class _SubtitleSheetState extends ConsumerState<_SubtitleSheet> {
  String _language = 'auto';
  String? _translateTo;
  bool _sending = false;

  Future<void> _generate({String? language, String? translateTo}) async {
    setState(() => _sending = true);
    try {
      await ref.read(apiClientProvider).post<Json>(
        '${widget.basePath}/subtitles',
        {'language': language ?? 'auto', 'translate_to': ?translateTo},
      );
      widget.onRequested();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.overview;
    final theme = Theme.of(context);
    final outline = TextStyle(color: theme.colorScheme.outline, fontSize: 13);
    final original = o.original;
    final ready = o.ready.toList();
    final hasZh = o.byLang('zh') != null, hasEn = o.byLang('en') != null;
    // 已有原文时可以补一个翻译
    final canAddTranslation =
        original != null &&
        original.ready &&
        widget.canGenerate &&
        o.translateAvailable;
    final missingLang = original?.lang == 'zh' ? 'en' : 'zh';
    final translationBusy = o.subtitles.any(
      (s) => s.source == 'translated' && s.lang == missingLang && s.busy,
    );
    String cost(int pts) => o.free ? '系统课程免费' : '约 $pts 点';

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('字幕', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            if (o.mediaStatus == 'processing')
              Text('视频还在处理中，处理完才能生成字幕', style: outline),
            if (o.mediaStatus == 'failed')
              Text(
                '视频处理失败：${o.mediaError}',
                style: TextStyle(color: theme.colorScheme.error),
              ),

            // 显示方式
            if (ready.isNotEmpty) ...[
              RadioGroup<CaptionMode>(
                groupValue: widget.current,
                onChanged: (m) => Navigator.pop(context, m),
                child: Column(
                  children: [
                    const RadioListTile(
                      value: CaptionMode.off,
                      title: Text('关闭字幕'),
                    ),
                    for (final s in ready)
                      RadioListTile(
                        value: CaptionMode.single(s.lang),
                        title: Text(langLabel[s.lang] ?? s.lang),
                        subtitle: Text(
                          s.source == 'asr' ? 'AI 识别' : 'AI 翻译',
                          style: outline,
                        ),
                      ),
                    if (hasZh && hasEn)
                      const RadioListTile(
                        value: CaptionMode.bilingual,
                        title: Text('中英双语'),
                      ),
                  ],
                ),
              ),
            ],

            // 进行中 / 失败
            for (final s in o.subtitles.where((s) => !s.ready))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: s.busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(Icons.error_outline, color: theme.colorScheme.error),
                title: Text(
                  '${s.source == 'asr' ? 'AI 识别' : 'AI 翻译'}${s.lang == 'auto' ? '' : '（${langLabel[s.lang] ?? s.lang}）'}'
                  '${s.busy ? '生成中…' : '失败'}',
                ),
                subtitle: s.busy
                    ? Text('可以先继续看视频，好了会自动显示', style: outline)
                    : Text(s.error, style: outline),
              ),

            if (canAddTranslation &&
                !(missingLang == 'zh' ? hasZh : hasEn) &&
                !translationBusy)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton.icon(
                  onPressed: _sending
                      ? null
                      : () => _generate(translateTo: missingLang),
                  icon: const Icon(Icons.translate_rounded),
                  label: Text(
                    '翻译成${langLabel[missingLang]}（${cost(o.costTranslate)}）',
                  ),
                ),
              ),

            // 还没有原文字幕：生成
            if (original == null || (!original.ready && !original.busy)) ...[
              const Divider(height: 28),
              Text('AI 生成字幕', style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text('根据视频里的语音自动生成，可以同时翻译成中文或英文。', style: outline),
              if (!o.asrAvailable)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '服务器还没有配置语音识别，请联系管理员。',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                )
              else if (!widget.canGenerate)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('你没有生成字幕的权限。', style: outline),
                )
              else ...[
                const SizedBox(height: 12),
                Text('视频里说的是', style: outline),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'auto', label: Text('自动识别')),
                    ButtonSegment(value: 'zh', label: Text('中文')),
                    ButtonSegment(value: 'en', label: Text('英文')),
                  ],
                  selected: {_language},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() {
                    _language = s.first;
                    if (_translateTo == _language) _translateTo = null;
                  }),
                ),
                const SizedBox(height: 12),
                Text('同时翻译成', style: outline),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  segments: [
                    const ButtonSegment(value: '', label: Text('不翻译')),
                    ButtonSegment(
                      value: 'zh',
                      label: const Text('中文'),
                      enabled: o.translateAvailable && _language != 'zh',
                    ),
                    ButtonSegment(
                      value: 'en',
                      label: const Text('英文'),
                      enabled: o.translateAvailable && _language != 'en',
                    ),
                  ],
                  selected: {_translateTo ?? ''},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(
                    () => _translateTo = s.first.isEmpty ? null : s.first,
                  ),
                ),
                if (!o.translateAvailable)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('服务器没有配置翻译模型，暂时只能生成原文字幕', style: outline),
                  ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _sending || o.mediaStatus == 'processing'
                      ? null
                      : () => _generate(
                          language: _language,
                          translateTo: _translateTo,
                        ),
                  icon: const Icon(Icons.closed_caption_rounded),
                  label: Text(
                    '生成字幕（${cost(o.costAsr + (_translateTo == null ? 0 : o.costTranslate))}）',
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
