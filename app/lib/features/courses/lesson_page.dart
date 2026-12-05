import 'dart:async';

import 'package:flutter_quill/flutter_quill.dart' show Attribute, QuillController;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../core/app_fab.dart';
import '../../core/api_client.dart';
import '../../core/ui.dart';
import '../engagement/ai_tasks_page.dart';
import '../engagement/engagement_api.dart';
import '../engagement/seek_tracker.dart';
import '../notes/note_images.dart';
import '../offline/download_button.dart';
import '../offline/downloads.dart';
import '../offline/outbox.dart';
import '../review/cards_button.dart';
import '../notes/rich_editor.dart';
import 'ai_reports.dart';
import '../../core/theme.dart';
import '../auth/session.dart';
import '../notes/notes_api.dart';
import 'courses_api.dart';
import 'courses_page.dart' show showError;
import 'doc_reader.dart';
import 'models.dart';
import 'subtitles.dart';

// ---------------- 数据 ----------------

enum MarkerKind {
  key('key', '重点', Icons.star_rounded, AppColors.mark),
  question('question', '疑问', Icons.help_rounded, Color(0xFFE5484D)),
  review('review', '复习', Icons.replay_rounded, AppColors.sky),
  custom('custom', '标记', Icons.bookmark_rounded, AppColors.cyan);

  const MarkerKind(this.code, this.label, this.icon, this.color);
  final String code;
  final String label;
  final IconData icon;
  final Color color;

  static MarkerKind of(String c) =>
      values.firstWhere((k) => k.code == c, orElse: () => custom);
}

class Marker {
  Marker({
    required this.id,
    required this.timeMs,
    required this.kind,
    required this.label,
    required this.note,
  });

  factory Marker.fromJson(Json j) => Marker(
    id: j['id'] as int,
    timeMs: j['time_ms'] as int,
    kind: MarkerKind.of(j['kind'] as String),
    label: j['label'] as String? ?? '',
    note: j['note'] as String? ?? '',
  );

  final int id;
  final int timeMs;
  final MarkerKind kind;
  final String label;
  final String note;
}

class StudyData {
  StudyData({
    required this.courseTitle,
    required this.item,
    required this.fileUrl,
    required this.positionSec,
    required this.markers,
    required this.notes,
  });

  factory StudyData.fromJson(Json j) => StudyData(
    courseTitle: (j['course'] as Json)['title'] as String,
    item: CourseItem.fromJson(j['item'] as Json),
    fileUrl: j['file_url'] as String?,
    positionSec: (j['item'] as Json)['position_sec'] as int? ?? 0,
    markers: (j['markers'] as List)
        .map((e) => Marker.fromJson(e as Json))
        .toList(),
    notes: (j['notes'] as List).map((e) => Note.fromJson(e as Json)).toList(),
  );

  final String courseTitle;
  final CourseItem item;
  final String? fileUrl;
  final int positionSec;
  final List<Marker> markers;
  final List<Note> notes;
}

final studyProvider = FutureProvider.autoDispose.family<StudyData, (int, int)>((
  ref,
  key,
) async {
  final (cid, iid) = key;
  return StudyData.fromJson(
    await ref
        .watch(apiClientProvider)
        .get<Json>('/courses/$cid/items/$iid/study'),
  );
});

/// web 上时长未知时 video_player 返回一个很大的负数，原生端可能是 0
bool hasKnownDuration(VideoPlayerValue v) =>
    v.isInitialized && v.duration > Duration.zero;

// ---------------- 页面 ----------------

/// 视频学习页：播放、进度条标记、一键打标记、不暂停的快速笔记、时间线跳转。
class LessonPage extends ConsumerWidget {
  const LessonPage({
    super.key,
    required this.courseId,
    required this.itemId,
    this.startMs,
    this.startPage,
  });

  final int courseId;
  final int itemId;
  final int? startMs; // 从笔记里的时间链接跳进来
  final int? startPage; // 从笔记里的页码链接跳进来

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(studyProvider((courseId, itemId)));
    return async.when(
      loading: () => Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(e is ApiException ? e.message : '$e')),
      ),
      // 只在第一次加载时创建播放器；之后标记 / 笔记刷新走 _Lesson 内部状态，不重建视频
      // 教案和图片用各自的阅读页，其余（视频、文本、链接）用学习页
      data: (d) => d.item.kind == ItemKind.doc
          ? DocLesson(
              key: ValueKey('doc-$itemId'),
              courseId: courseId,
              initial: d,
              startPage: startPage,
            )
          : d.item.kind == ItemKind.image
          ? ImageLesson(courseId: courseId, initial: d)
          : _Lesson(
              key: ValueKey('$courseId-$itemId'),
              courseId: courseId,
              initial: d,
              startMs: startMs,
            ),
    );
  }
}

class _Lesson extends ConsumerStatefulWidget {
  const _Lesson({
    super.key,
    required this.courseId,
    required this.initial,
    this.startMs,
  });

  final int courseId;
  final StudyData initial;
  final int? startMs;

  @override
  ConsumerState<_Lesson> createState() => _LessonState();
}

class _LessonState extends ConsumerState<_Lesson> {
  VideoPlayerController? _video;
  String? _videoError;
  late List<Marker> _markers = widget.initial.markers;
  late List<Note> _notes = widget.initial.notes;
  late bool _done = widget.initial.item.done;
  Timer? _saveTimer;
  int _lastSavedSec = -1;

  // 字幕
  SubtitleOverview? _subs;
  final Map<int, List<SubSeg>> _segs = {}; // 字幕 id → 分段
  CaptionMode _caption = CaptionMode.off;
  Timer? _subPoll;
  late final CoursesApi _api = ref.read(coursesApiProvider);
  late final ApiClient _client = ref.read(apiClientProvider); // dispose 时 ref 已不可用，提前取好
  late final StudySession _study = StudySession(
    ref.read(eventReporterProvider),
    courseId: widget.courseId,
    itemId: widget.initial.item.id,
  );

  // 回看 / 快进：上报给后端，AI 笔记重点讲回看的片段，老师能看到大家反复回看哪里
  late final SeekTracker _seeks = SeekTracker(
    (from, to, source) => ref
        .read(eventReporterProvider)
        .add(
          'seek',
          courseId: widget.courseId,
          itemId: widget.initial.item.id,
          meta: {'from_ms': from, 'to_ms': to, 'source': source},
        ),
  );
  Timer? _seekPoll;

  CourseItem get _item => widget.initial.item;
  String get _base => '/courses/${widget.courseId}/items/${_item.id}';

  @override
  void initState() {
    super.initState();
    _study.start(); // 学习时长统计、拖延检测
    final url = widget.initial.fileUrl;
    // 下载过的视频直接放本地文件（没网也能看）
    final local = ref.read(downloadsProvider).done[_item.id];
    if (_item.kind == ItemKind.video && (url != null || local != null)) {
      final c = local != null
          ? localVideo(local.path)
          : VideoPlayerController.networkUrl(Uri.parse(url!));
      _video = c;
      c
          .initialize()
          .then((_) async {
            if (!mounted) return;
            final start = widget.startMs != null
                ? Duration(milliseconds: widget.startMs!)
                : Duration(seconds: widget.initial.positionSec);
            // 上次看到快结尾了就从头开始
            final known = hasKnownDuration(c.value);
            if (start > Duration.zero &&
                (!known ||
                    start < c.value.duration - const Duration(seconds: 5))) {
              await c.seekTo(start);
            }
            _seeks.reset(c.value.position.inMilliseconds, DateTime.now()); // 跳到上次的位置不算
            _seekPoll = Timer.periodic(const Duration(seconds: 1), (_) => _seeks.poll(DateTime.now()));
            setState(() {});
            c.play();
          })
          .catchError((Object e) {
            if (mounted) {
              setState(() => _videoError = '视频加载失败，可能是格式不支持（建议 MP4 / H.264）');
            }
          });
      _client; // 在 initState 里初始化
      c.addListener(_onTick);
      _loadSubtitles(autoSelect: true);
      _saveTimer = Timer.periodic(
        const Duration(seconds: 10),
        (_) => _savePosition(),
      );
    }
  }

  @override
  void dispose() {
    _seekPoll?.cancel();
    _seeks.flush();
    _study.end();
    _saveTimer?.cancel();
    _subPoll?.cancel();
    _savePosition();
    _video?.removeListener(_onTick);
    _video?.dispose();
    super.dispose();
  }

  int get _nowMs => _video?.value.position.inMilliseconds ?? 0;

  /// 看到 90% 自动算完成
  void _onTick() {
    final v = _video!.value;
    if (v.isInitialized && _seekPoll != null) {
      _seeks.onPosition(
        v.position.inMilliseconds,
        DateTime.now(),
        playing: v.isPlaying && !v.isBuffering,
        speed: v.playbackSpeed,
      );
    }
    if (_done || !v.isInitialized || !hasKnownDuration(v)) return;
    if (v.position.inMilliseconds >= v.duration.inMilliseconds * 0.9) {
      _done = true;
      _api
          .setDone(widget.courseId, _item.id, true)
          .then((_) => ref.invalidate(courseDetailProvider(widget.courseId)));
    }
  }

  void _savePosition() {
    final v = _video?.value;
    if (v == null || !v.isInitialized) return;
    final sec = v.position.inSeconds;
    if (sec == _lastSavedSec) return;
    _lastSavedSec = sec;
    _client.post<Json>('$_base/progress', {
      'position_sec': sec,
    }).ignore();
  }

  /// 从标记 / 章节 / 字幕 / 笔记跳过去：记下来源再跳
  void Function(int ms) _seekVia(String source) => (ms) {
    _seeks.markSource(source);
    _seek(ms);
  };

  Future<void> _seek(int ms) async {
    final c = _video;
    if (c == null || !c.value.isInitialized) return;
    await c.seekTo(Duration(milliseconds: ms));
    if (!c.value.isPlaying) c.play();
  }

  /// 读取字幕列表；有任务在跑时每 4 秒轮询一次，完成后自动打开字幕
  Future<void> _loadSubtitles({bool autoSelect = false}) async {
    try {
      final o = SubtitleOverview.fromJson(
        await ref.read(apiClientProvider).get<Json>('$_base/subtitles'),
      );
      for (final sub in o.ready) {
        if (!_segs.containsKey(sub.id)) {
          final d = await ref
              .read(apiClientProvider)
              .get<Json>('$_base/subtitles/${sub.id}');
          _segs[sub.id] = (d['segments'] as List)
              .map((e) => SubSeg.fromJson(e as Json))
              .toList();
        }
      }
      if (!mounted) return;
      final wasBusy = _subs?.busy ?? false;
      setState(() {
        _subs = o;
        // 第一次进来或刚生成完：默认打开原文字幕
        if ((autoSelect || (wasBusy && !o.busy)) &&
            _caption.isOff &&
            o.ready.isNotEmpty) {
          final orig =
              o.ready.where((x) => x.source == 'asr').firstOrNull ??
              o.ready.first;
          _caption = CaptionMode.single(orig.lang);
        }
      });
      _subPoll?.cancel();
      if (o.busy) _subPoll = Timer(const Duration(seconds: 4), _loadSubtitles);
    } catch (_) {
      // 字幕是附加功能，加载失败不影响看视频
    }
  }

  List<List<SubSeg>> get _captionTracks {
    final o = _subs;
    if (o == null || _caption.isOff) return const [];
    // 双语：原文在上
    final langs = _caption == CaptionMode.bilingual
        ? ([o.original?.lang ?? 'zh', o.original?.lang == 'en' ? 'zh' : 'en'])
        : _caption.langs;
    return [for (final l in langs) ?_segs[o.byLang(l)?.id]];
  }

  Future<void> _openSubtitleSheet() async {
    final o = _subs;
    if (o == null) return;
    final mode = await showSubtitleSheet(
      context,
      overview: o,
      current: _caption,
      basePath: _base,
      canGenerate:
          ref.read(sessionProvider).value?.hasPerm('app:subtitle:generate') ??
          false,
      onRequested: _loadSubtitles,
    );
    if (mode != null && mounted) setState(() => _caption = mode);
  }

  Future<void> _regenerateChapters() async {
    try {
      await ref.read(apiClientProvider).post<Json>('$_base/chapters');
      ref.read(aiTasksVersionProvider.notifier).bump();
      await _loadSubtitles();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _reload() async {
    final d = StudyData.fromJson(
      await ref.read(apiClientProvider).get<Json>('$_base/study'),
    );
    if (!mounted) return;
    setState(() {
      _markers = d.markers;
      _notes = d.notes;
    });
  }

  Future<void> _addMarker(MarkerKind kind) async {
    final at = _nowMs;
    try {
      try {
        await ref.read(apiClientProvider).post<Json>('$_base/markers', {
          'time_ms': at,
          'kind': kind.code,
        });
      } on ApiException catch (e) {
        if (!e.offline) rethrow;
        // 离线：先记下，联网后同步；时间线上先显示出来
        await ref.read(outboxProvider.notifier).raw(
          'POST',
          '$_base/markers',
          {'time_ms': at, 'kind': kind.code},
          label: '标记「${kind.label}」',
        );
        if (mounted) {
          setState(() {
            _markers = [
              ..._markers,
              Marker(id: -at, timeMs: at, kind: kind, label: '', note: ''),
            ]..sort((a, b) => a.timeMs.compareTo(b.timeMs));
          });
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text('离线中：已在 ${formatMs(at)} 记下「${kind.label}」，联网后自动同步'),
              ),
            );
        }
        return;
      }
      await _reload();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('已在 ${formatMs(at)} 标记「${kind.label}」'),
              duration: const Duration(seconds: 1),
            ),
          );
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _deleteMarker(Marker m) async {
    try {
      await ref.read(apiClientProvider).delete<void>('$_base/markers/${m.id}');
      await _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  /// 截帧笔记：暂停，服务器截下这一帧，打开快速笔记（图已经放进去），写一句话保存
  Future<void> _captureFrame() async {
    final v = _video;
    if (v == null) return;
    final messenger = ScaffoldMessenger.of(context);
    await v.pause();
    final at = _nowMs;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('正在截取画面…'), duration: Duration(seconds: 10)));
    try {
      final r = await _client.post<Json>('/files/frames/${widget.courseId}/${_item.id}', {'time_ms': at});
      messenger.hideCurrentSnackBar();
      ref.read(fileUrlResolverProvider).remember(r['file_id'] as int, r['url'] as String);
      await _quickNote(at: at, initial: '![](${r['ref']})\n\n');
    } catch (e) {
      messenger.hideCurrentSnackBar();
      if (mounted) showError(context, e);
    }
  }

  /// 快速笔记：半屏弹层，视频继续播放
  Future<void> _quickNote({int? at, String initial = ''}) async {
    at ??= _video == null ? null : _nowMs;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useRootNavigator: true,
      barrierColor: Colors.black12,
      builder: (_) => QuickNoteSheet(
        courseId: widget.courseId,
        itemId: _item.id,
        anchorMs: at,
        initialMarkdown: initial,
      ),
    );
    if (saved == true) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final canNote =
        ref.watch(sessionProvider).value?.hasPerm('app:note:edit') ?? false;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final player = _PlayerArea(
      video: _video,
      error: _videoError,
      item: _item,
      markers: _markers,
      onSeek: _seekVia('marker'),
      captions: _captionTracks,
      chapterStarts: [
        for (final c in _subs?.outline?.chapters ?? const <Chapter>[])
          if (c.start > 0) c.start,
      ],
      subtitleState: _subs == null
          ? null
          : (_subs!.busy ? 'busy' : (_caption.isOff ? 'off' : 'on')),
      onSubtitle: _openSubtitleSheet,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final actions = _video == null
        ? const SizedBox.shrink()
        : Container(
            margin: const EdgeInsets.fromLTRB(10, 8, 10, 6),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.borderOf(context)),
            ),
            // 全部 5 个高频操作平分一行展示，手机端也无需左右滑动
            child: Row(
              children: [
                for (final k in [MarkerKind.key, MarkerKind.question, MarkerKind.review])
                  Expanded(
                    child: _ActionTile(
                      icon: k.icon,
                      label: k.label,
                      color: k.color,
                      dark: isDark,
                      onTap: () {
                        hapticTap();
                        _addMarker(k);
                      },
                    ),
                  ),
                if (canNote)
                  Expanded(
                    child: _ActionTile(
                      icon: Icons.edit_note_rounded,
                      label: '记笔记',
                      color: AppColors.indigo,
                      dark: isDark,
                      onTap: () {
                        hapticTap();
                        _quickNote();
                      },
                    ),
                  ),
                if (canNote)
                  Expanded(
                    child: _ActionTile(
                      icon: Icons.photo_camera_outlined,
                      label: '截帧',
                      color: AppColors.aiColorOf(context),
                      dark: isDark,
                      tooltip: '截下当前画面，配一句话存成笔记',
                      onTap: () {
                        hapticTap();
                        _captureFrame();
                      },
                    ),
                  ),
              ],
            ),
          );
    final markersPanel = _Timeline(
      markers: _markers,
      notes: _notes,
      onSeek: _video == null ? null : _seekVia('note'),
      onDeleteMarker: _deleteMarker,
      onOpenNote: (n) async {
        await context.push('/notes/${n.id}');
        _reload();
      },
    );
    // 有字幕时多一个「字幕文稿」标签：全文按时间排，点一句跳过去，双语时译文显示在下面
    final orig = _subs?.ready.where((x) => x.source == 'asr').firstOrNull;
    final origSegs = orig == null ? null : _segs[orig.id];
    final trans = _subs?.ready
        .where((x) => x.source == 'translated')
        .firstOrNull;
    final outline = _subs?.outline;
    final tabs = <(String, Widget)>[
      if (_video != null && outline != null && outline.ready)
        (
          '章节',
          ChapterView(
            video: _video!,
            outline: outline,
            onSeek: _seekVia('chapter'),
            onRegenerate:
                outline.method == 'auto' &&
                    _subs!.translateAvailable &&
                    (ref
                            .read(sessionProvider)
                            .value
                            ?.hasPerm('app:subtitle:generate') ??
                        false)
                ? _regenerateChapters
                : null,
          ),
        ),
      ('标记与笔记', markersPanel),
      if (_video != null && origSegs != null)
        (
          '字幕文稿',
          TranscriptView(
            video: _video!,
            segs: origSegs,
            secondary: trans == null ? null : _segs[trans.id],
            onSeek: _seekVia('subtitle'),
          ),
        ),
    ];
    final Widget timeline = tabs.length == 1
        ? ClipRect(child: markersPanel)
        : DefaultTabController(
            key: ValueKey(tabs.length), // 标签数量变化时重建，避免控制器长度不一致
            length: tabs.length,
            child: Column(
              children: [
                Material(
                  color: cs.surface,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TabBar(tabs: [for (final t in tabs) Tab(text: t.$1)]),
                      Divider(height: 1, color: AppColors.borderOf(context)),
                    ],
                  ),
                ),
                Expanded(
                  child: ClipRect(
                    child: TabBarView(children: [for (final t in tabs) t.$2]),
                  ),
                ),
              ],
            ),
          );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                height: 1.25,
                color: isDark ? Colors.white : AppColors.navy,
              ),
            ),
            Text(
              widget.initial.courseTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.25,
                color: cs.outline,
              ),
            ),
          ],
        ),
        actions: [
          if (_item.kind == ItemKind.video && downloadsSupported)
            DownloadButton(
              courseId: widget.courseId,
              itemId: _item.id,
              title: _item.title,
              courseTitle: widget.initial.courseTitle,
            ),
          if (_item.kind == ItemKind.video || _item.kind == ItemKind.text) ...[
            CardsButton(
              courseId: widget.courseId,
              itemId: _item.id,
              nowMs: _video == null ? null : () => _nowMs,
            ),
            AiNoteButton(courseId: widget.courseId, itemId: _item.id),
          ],
        ],
      ),
      floatingActionButton: canNote && _video == null
          ? AppFab(
              onPressed: _quickNote,
              icon: const Icon(Icons.edit_note_rounded),
              label: '记笔记',
            )
          : null,
      body: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: ListView(children: [player, actions])),
                const VerticalDivider(width: 1),
                Expanded(flex: 2, child: timeline),
              ],
            )
          : Column(
              children: [
                player,
                actions,
                const Divider(height: 1),
                Expanded(child: timeline),
              ],
            ),
    );
  }
}

class _PlayerArea extends StatelessWidget {
  const _PlayerArea({
    required this.video,
    required this.error,
    required this.item,
    required this.markers,
    required this.onSeek,
    this.captions = const [],
    this.chapterStarts = const [],
    this.subtitleState,
    this.onSubtitle,
  });

  final VideoPlayerController? video;
  final String? error;
  final CourseItem item;
  final List<Marker> markers;
  final void Function(int ms) onSeek;
  final List<List<SubSeg>> captions;
  final List<int> chapterStarts;
  final String? subtitleState; // null 未加载 / off / on / busy
  final VoidCallback? onSubtitle;

  @override
  Widget build(BuildContext context) {
    final c = video;
    if (c == null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              item.kind == ItemKind.text
                  ? (item.content.isEmpty ? '（没有备注）' : item.content)
                  : '这个课时没有视频，可以在这里记笔记。',
            ),
          ),
        ),
      );
    }
    return Container(
      color: Colors.black,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: ValueListenableBuilder(
              valueListenable: c,
              builder: (_, v, _) {
                if (error != null) {
                  return Center(
                    child: Text(
                      error!,
                      style: const TextStyle(color: Colors.white70),
                      textAlign: TextAlign.center,
                    ),
                  );
                }
                if (!v.isInitialized) {
                  return const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  );
                }
                return GestureDetector(
                  onTap: () => v.isPlaying ? c.pause() : c.play(),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Center(
                        child: AspectRatio(
                          aspectRatio: v.aspectRatio,
                          child: VideoPlayer(c),
                        ),
                      ),
                      CaptionOverlay(video: c, tracks: captions),
                      if (!v.isPlaying)
                        const CircleAvatar(
                          radius: 28,
                          backgroundColor: Colors.black45,
                          child: Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 36,
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
          _Controls(
            video: c,
            markers: markers,
            onSeek: onSeek,
            chapterStarts: chapterStarts,
            subtitleState: subtitleState,
            onSubtitle: onSubtitle,
          ),
        ],
      ),
    );
  }
}

/// 进度条（带标记点）+ 播放 / 倍速
class _Controls extends StatelessWidget {
  const _Controls({
    required this.video,
    required this.markers,
    required this.onSeek,
    this.chapterStarts = const [],
    this.subtitleState,
    this.onSubtitle,
  });

  final VideoPlayerController video;
  final List<Marker> markers;
  final void Function(int ms) onSeek;
  final List<int> chapterStarts; // 章节起点（不含 0），进度条上画分隔
  final String? subtitleState;
  final VoidCallback? onSubtitle;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: video,
      builder: (_, v, _) {
        final known = hasKnownDuration(v);
        final total = known ? v.duration.inMilliseconds : 0;
        return Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
          child: Row(
            children: [
              IconButton(
                color: Colors.white,
                icon: Icon(
                  v.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                ),
                onPressed: v.isInitialized
                    ? () => v.isPlaying ? video.pause() : video.play()
                    : null,
              ),
              Text(
                known
                    ? '${formatMs(v.position.inMilliseconds)} / ${formatMs(total)}'
                    : formatMs(v.position.inMilliseconds),
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(width: 10),
              Expanded(
                // 时长未知（部分录屏软件导出的 WebM）：不显示进度条和标记点，等服务端转码后就正常了
                child: !known
                    ? const Text(
                        '视频没有时长信息，暂不能拖动',
                        style: TextStyle(color: Colors.white38, fontSize: 12),
                      )
                    : LayoutBuilder(
                        builder: (_, box) {
                          return SizedBox(
                            height: 28,
                            child: Stack(
                              alignment: Alignment.centerLeft,
                              children: [
                                VideoProgressIndicator(
                                  video,
                                  allowScrubbing: true,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                  ),
                                  colors: const VideoProgressColors(
                                    playedColor: AppColors.sky,
                                    bufferedColor: Colors.white30,
                                    backgroundColor: Colors.white12,
                                  ),
                                ),
                                if (total > 0)
                                  for (final t in chapterStarts)
                                    Positioned(
                                      left:
                                          (t / total).clamp(0, 1) *
                                              box.maxWidth -
                                          1,
                                      child: IgnorePointer(
                                        child: Container(
                                          width: 2,
                                          height: 10,
                                          color: Colors.white70,
                                        ),
                                      ),
                                    ),
                                if (total > 0)
                                  for (final m in markers)
                                    Positioned(
                                      left:
                                          (m.timeMs / total).clamp(0, 1) *
                                              box.maxWidth -
                                          5,
                                      child: GestureDetector(
                                        onTap: () => onSeek(m.timeMs),
                                        child: Tooltip(
                                          message:
                                              '${m.kind.label} ${formatMs(m.timeMs)}${m.note.isEmpty ? '' : ' · ${m.note}'}',
                                          child: Container(
                                            width: 10,
                                            height: 10,
                                            decoration: BoxDecoration(
                                              color: m.kind.color,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: Colors.white,
                                                width: 1.5,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              if (subtitleState != null)
                IconButton(
                  tooltip: subtitleState == 'busy' ? '字幕生成中' : '字幕',
                  color: subtitleState == 'on' ? AppColors.sky : Colors.white,
                  onPressed: onSubtitle,
                  icon: subtitleState == 'busy'
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white70,
                          ),
                        )
                      : Icon(
                          subtitleState == 'on'
                              ? Icons.closed_caption_rounded
                              : Icons.closed_caption_off_outlined,
                        ),
                ),
              PopupMenuButton<double>(
                tooltip: '倍速',
                initialValue: v.playbackSpeed,
                onSelected: video.setPlaybackSpeed,
                itemBuilder: (_) => [
                  for (final s in [0.75, 1.0, 1.25, 1.5, 2.0])
                    PopupMenuItem(value: s, child: Text('${s}x')),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    '${v.playbackSpeed}x',
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 标记和笔记按时间合并成一条时间线
class _Timeline extends StatelessWidget {
  const _Timeline({
    required this.markers,
    required this.notes,
    required this.onSeek,
    required this.onDeleteMarker,
    required this.onOpenNote,
  });

  final List<Marker> markers;
  final List<Note> notes;
  final void Function(int ms)? onSeek;
  final void Function(Marker) onDeleteMarker;
  final void Function(Note) onOpenNote;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entries = <(int, Object)>[
      for (final m in markers) (m.timeMs, m),
      for (final n in notes) (n.anchorMs ?? 1 << 40, n),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            '看到重点、疑问时点上面的按钮打个标记，\n或者「记笔记」，视频不会暂停。',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.outline),
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 100),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Text(
            '标记与笔记 · ${markers.length} 个标记 · ${notes.length} 条笔记',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        for (final (_, e) in entries)
          if (e is Marker)
            ListTile(
              dense: true,
              leading: Icon(e.kind.icon, color: e.kind.color),
              title: Text(
                e.note.isEmpty ? e.kind.label : '${e.kind.label} · ${e.note}',
              ),
              subtitle: Text(formatMs(e.timeMs)),
              onTap: onSeek == null ? null : () => onSeek!(e.timeMs),
              trailing: IconButton(
                icon: const Icon(Icons.close_rounded, size: 18),
                tooltip: '删除标记',
                onPressed: () => onDeleteMarker(e),
              ),
            )
          else if (e is Note)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: ListTile(
                leading: Icon(
                  Icons.sticky_note_2_outlined,
                  color: scheme.primary,
                ),
                title: Text(
                  e.displayTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: e.anchorMs == null
                    ? null
                    : Text(formatMs(e.anchorMs!)),
                onTap: () => onOpenNote(e),
                trailing: e.anchorMs == null || onSeek == null
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.play_circle_outline_rounded),
                        tooltip: '跳到这里',
                        onPressed: () => onSeek!(e.anchorMs!),
                      ),
              ),
            ),
      ],
    );
  }
}

/// 快速笔记弹层：常用短语一键插入，可以选择是否带上时间点
/// 快速笔记弹层（视频学习页和教案阅读页共用）：可以带上视频时间点或教案页码
class QuickNoteSheet extends ConsumerStatefulWidget {
  const QuickNoteSheet({
    super.key,
    required this.courseId,
    required this.itemId,
    this.anchorMs,
    this.anchorPage,
    this.initialMarkdown = '',
  });

  final int courseId;
  final int itemId;
  final int? anchorMs;
  final int? anchorPage;

  /// 预先放进去的内容（截帧笔记：截好的图）
  final String initialMarkdown;

  @override
  ConsumerState<QuickNoteSheet> createState() => QuickNoteSheetState();
}

class QuickNoteSheetState extends ConsumerState<QuickNoteSheet> {
  static const phrases = ['考点', '没懂', '回看', '易错', '例题'];
  // 有预置内容（截帧的图）时光标放到最后，接着写说明，不会和图片挤在一行
  late final QuillController _q = controllerFromMarkdown(widget.initialMarkdown)
    ..moveCursorToEnd();
  late bool _withTime = widget.anchorMs != null || widget.anchorPage != null;
  bool _saving = false;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  /// 常用词：加粗插入到光标处，如 **【考点】**
  void _insert(String p) {
    final sel = _q.selection;
    final at = sel.isValid ? sel.start : _q.document.length - 1;
    final word = '【$p】';
    _q.replaceText(at, sel.isValid ? sel.end - sel.start : 0, '$word ', TextSelection.collapsed(offset: at + word.length + 1));
    _q.formatText(at, word.length, Attribute.bold);
    _q.formatText(at + word.length, 1, Attribute.clone(Attribute.bold, null));
  }

  Future<void> _save() async {
    final content = documentToMarkdown(_q.document);
    if (content.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(notesApiProvider)
          .create(
            content: content,
            courseId: widget.courseId,
            itemId: widget.itemId,
            anchorMs: _withTime ? widget.anchorMs : null,
            anchorPage: _withTime ? widget.anchorPage : null,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('快速笔记', style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              if (widget.anchorMs != null || widget.anchorPage != null)
                FilterChip(
                  label: Text(
                    widget.anchorMs != null
                        ? '时间点 ${formatMs(widget.anchorMs!)}'
                        : '第 ${widget.anchorPage} 页',
                  ),
                  selected: _withTime,
                  onSelected: (v) => setState(() => _withTime = v),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final p in phrases)
                ActionChip(
                  label: Text(p),
                  onPressed: () => _insert(p),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: 8),
          RichNoteEditor(
            controller: _q,
            compact: true,
            autofocus: true,
            minHeight: 90,
            maxHeight: 220,
            placeholder: '记下来，视频不会暂停',
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }
}


/// 视频下方的操作按钮：5 项平分一行，图标在上、文字在下，缩放自适应避免截断
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.dark,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool dark;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final tile = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2.5),
      child: Material(
        color: color.withValues(alpha: dark ? 0.16 : 0.08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
          side: BorderSide(color: color.withValues(alpha: dark ? 0.30 : 0.22)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6.5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: color, size: 18),
                const SizedBox(height: 2.5),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? tile : Tooltip(message: tooltip!, child: tile);
  }
}
