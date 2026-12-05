import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../engagement/ai_tasks_page.dart';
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
    this.model = '',
    this.quality = 'standard',
  });
  factory SubtitleInfo.fromJson(Json j) => SubtitleInfo(
    id: j['id'] as int,
    lang: j['lang'] as String,
    source: j['source'] as String,
    status: j['status'] as String,
    error: j['error'] as String? ?? '',
    model: j['model'] as String? ?? '',
    quality: j['quality'] as String? ?? 'standard',
  );
  final int id;
  final String lang;
  final String source;
  final String status;
  final String error;
  final String model; // 识别用的模型，如 faster-whisper/large-v3
  final String quality; // standard / high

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
    this.costAsrHigh = 0,
    this.highAvailable = false,
    this.standardModel = '',
    this.highModel = '',
    this.outline,
  });

  factory SubtitleOverview.fromJson(Json j) {
    final media = j['media'] as Json;
    final cost = j['cost'] as Json;
    final models = j['asr_models'] as Json? ?? const {};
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
      costAsrHigh: cost['asr_high'] as int? ?? 0,
      highAvailable: models['high_available'] as bool? ?? false,
      standardModel: models['standard'] as String? ?? '',
      highModel: models['high'] as String? ?? '',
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
  final int costAsrHigh;
  final bool highAvailable; // 能选「高精度」识别
  final String standardModel;
  final String highModel;
  final VideoOutline? outline;

  Iterable<SubtitleInfo> get ready => subtitles.where((s) => s.ready);
  bool get busy => mediaStatus == 'processing' || subtitles.any((s) => s.busy) || (outline?.busy ?? false);
  SubtitleInfo? byLang(String lang) =>
      ready.where((s) => s.lang == lang).firstOrNull;
  /// 原文字幕：重新识别时新旧两份同时存在，优先用已经好了的那份
  SubtitleInfo? get original =>
      subtitles.where((s) => s.source == 'asr' && s.ready).lastOrNull ??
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return ClipRect(
      child: ValueListenableBuilder(
        valueListenable: video,
        builder: (_, v, _) {
          final now = v.position.inMilliseconds;
          return ListView.builder(
            clipBehavior: Clip.hardEdge,
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 100),
            itemCount: segs.length,
            itemBuilder: (_, i) {
              final s = segs[i];
              final active = now >= s.start && now <= s.end;
              final tr = secondary != null && i < secondary!.length
                  ? secondary![i].text
                  : null;
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  decoration: BoxDecoration(
                    color: active
                        ? scheme.primary.withValues(alpha: isDark ? 0.20 : 0.09)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: active
                          ? scheme.primary.withValues(alpha: isDark ? 0.40 : 0.25)
                          : Colors.transparent,
                    ),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onSeek(s.start),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              formatMs(s.start),
                              style: TextStyle(
                                color: active ? scheme.primary : scheme.outline,
                                fontSize: 12,
                                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.text,
                                    style: TextStyle(
                                      fontSize: 14,
                                      height: 1.45,
                                      fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                                      color: active ? scheme.primary : scheme.onSurface,
                                    ),
                                  ),
                                  if (tr != null) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      tr,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: scheme.outline,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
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
    final isDark = theme.brightness == Brightness.dark;
    return ClipRect(
      child: ValueListenableBuilder(
        valueListenable: video,
        builder: (_, v, _) {
          final now = v.position.inMilliseconds;
          return ListView(
            clipBehavior: Clip.hardEdge,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 100),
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
                                color: scheme.primary.withValues(alpha: isDark ? 0.22 : 0.10),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(k, style: TextStyle(fontSize: 12, color: scheme.primary)),
                            ),
                        ]),
                      ],
                    ]),
                  ),
                ),
              if (outline.method == 'auto')
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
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
              const SizedBox(height: 4),
              // 用自定义 Container 绘制选中底色而非 ListTile.selectedTileColor，彻底杜绝滚出列表时穿透遮盖 TabBar
              for (final (i, c) in outline.chapters.indexed)
                Builder(
                  builder: (_) {
                    final active = now >= c.start && now < c.end;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        decoration: BoxDecoration(
                          color: active
                              ? scheme.primary.withValues(alpha: isDark ? 0.20 : 0.085)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: active
                                ? scheme.primary.withValues(alpha: isDark ? 0.42 : 0.26)
                                : Colors.transparent,
                          ),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(13),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => onSeek(c.start),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 28,
                                    height: 28,
                                    margin: const EdgeInsets.only(top: 1),
                                    decoration: BoxDecoration(
                                      color: active
                                          ? scheme.primary
                                          : scheme.primary.withValues(alpha: isDark ? 0.18 : 0.10),
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: active
                                        ? const Icon(Icons.graphic_eq_rounded, size: 15, color: Colors.white)
                                        : Text(
                                            '${i + 1}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: scheme.primary,
                                            ),
                                          ),
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                c.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 14.5,
                                                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                                  color: active
                                                      ? scheme.primary
                                                      : (isDark ? Colors.white : AppColors.navy),
                                                ),
                                              ),
                                            ),
                                            if (active) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: scheme.primary.withValues(alpha: isDark ? 0.28 : 0.13),
                                                  borderRadius: BorderRadius.circular(999),
                                                ),
                                                child: Text(
                                                  '当前',
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: scheme.primary,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          [formatMs(c.start), if (c.summary.isNotEmpty) c.summary].join(' · '),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            height: 1.4,
                                            color: scheme.outline,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          );
        },
      ),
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
  String _quality = 'standard';
  bool _redoOpen = false; // 展开「重新识别」
  bool _sending = false;

  Future<void> _generate({
    String? language,
    String? translateTo,
    String quality = 'standard',
    bool redo = false,
  }) async {
    setState(() => _sending = true);
    try {
      await ref.read(apiClientProvider).post<Json>(
        '${widget.basePath}/subtitles',
        {
          'language': language ?? 'auto',
          'translate_to': ?translateTo,
          'quality': quality,
          'redo': redo,
        },
      );
      widget.onRequested();
      ref.read(aiTasksVersionProvider.notifier).bump();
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
    int asrCost(String q) => q == 'high' ? o.costAsrHigh : o.costAsr;
    final anyBusy = o.subtitles.any((s) => s.busy);
    final hasTranslation = o.subtitles.any((s) => s.source == 'translated' && s.ready);
    Widget qualityPicker() => SegmentedButton<String>(
          segments: [
            ButtonSegment(
              value: 'standard',
              label: const Text('标准'),
              tooltip: o.standardModel.isEmpty ? null : o.standardModel,
            ),
            ButtonSegment(
              value: 'high',
              label: const Text('高精度'),
              enabled: o.highAvailable,
              tooltip: o.highModel.isEmpty ? null : o.highModel,
            ),
          ],
          selected: {_quality},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _quality = s.first),
        );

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
                          s.source == 'asr'
                              ? 'AI 识别${s.quality == 'high' ? ' · 高精度' : ''}'
                              : 'AI 翻译',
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

            // 已有原文字幕：觉得不准可以换精度重新识别
            if (original != null &&
                original.ready &&
                widget.canGenerate &&
                o.asrAvailable &&
                !anyBusy) ...[
              const Divider(height: 28),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() {
                  _redoOpen = !_redoOpen;
                  if (_redoOpen) {
                    _language = original.lang == 'zh' || original.lang == 'en' ? original.lang : 'auto';
                    _quality = o.highAvailable ? 'high' : 'standard';
                  }
                }),
                child: Row(children: [
                  Expanded(child: Text('字幕不准？重新识别', style: theme.textTheme.titleMedium)),
                  Icon(_redoOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                ]),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  if (original.model.isNotEmpty) '当前字幕由 ${original.model} 识别',
                  '新字幕出来之前旧字幕照常显示',
                ].join('，'),
                style: outline,
              ),
              if (_redoOpen) ...[
                const SizedBox(height: 12),
                Text('识别精度', style: outline),
                const SizedBox(height: 6),
                qualityPicker(),
                const SizedBox(height: 4),
                Text(
                  _quality == 'high'
                      ? '高精度更慢，专业名词、同音字更准${o.highModel.isEmpty ? '' : '（${o.highModel}）'}'
                      : '和平时一样${o.standardModel.isEmpty ? '' : '（${o.standardModel}）'}',
                  style: outline,
                ),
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
                  onSelectionChanged: (s) => setState(() => _language = s.first),
                ),
                if (hasTranslation)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('已有的译文会按新字幕重新翻译', style: outline),
                  ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _sending
                      ? null
                      : () => _generate(language: _language, quality: _quality, redo: true),
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(
                    '重新识别（${cost(asrCost(_quality) + (hasTranslation ? o.costTranslate : 0))}）',
                  ),
                ),
              ],
            ],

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
                if (o.highAvailable) ...[
                  const SizedBox(height: 12),
                  Text('识别精度', style: outline),
                  const SizedBox(height: 6),
                  qualityPicker(),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _sending || o.mediaStatus == 'processing'
                      ? null
                      : () => _generate(
                          language: _language,
                          translateTo: _translateTo,
                          quality: _quality,
                        ),
                  icon: const Icon(Icons.closed_caption_rounded),
                  label: Text(
                    '生成字幕（${cost(asrCost(_quality) + (_translateTo == null ? 0 : o.costTranslate))}）',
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
