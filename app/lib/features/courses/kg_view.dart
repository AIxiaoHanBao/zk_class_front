import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import 'ai_reports.dart';
import 'courses_page.dart';

/// 知识图谱（§2.5）：节点大小 = 关注度（标记、疑问、笔记），颜色 = 掌握程度；
/// 边 = 前置 / 包含 / 相关 / 易混淆。点节点看说明和对应课时。
class KgNode {
  KgNode(this.j);
  final Json j;
  int get id => j['id'] as int;
  String get name => j['name'] as String;
  String get desc => j['desc'] as String? ?? '';
  int get weight => j['weight'] as int? ?? 0;
  int get questions => j['questions'] as int? ?? 0;
  double? get mastery => (j['mastery'] as num?)?.toDouble();
  List<Json> get items => [for (final i in j['items'] as List? ?? const []) i as Json];
}

class KgEdge {
  KgEdge(this.source, this.target, this.relation);
  final int source;
  final int target;
  final String relation;
}

const relationNames = {'prereq': '前置', 'contains': '包含', 'related': '相关', 'confusable': '易混淆'};

/// 掌握程度的颜色：未学灰色，低红、中黄、高绿
Color masteryColor(double? m, ColorScheme cs) {
  if (m == null) return cs.surfaceContainerHighest;
  if (m < 0.4) return const Color(0xFFEF6C5A);
  if (m < 0.7) return const Color(0xFFF2B33D);
  return const Color(0xFF4CAF7A);
}

Color relationColor(String r, ColorScheme cs) => switch (r) {
  'prereq' => cs.primary,
  'confusable' => const Color(0xFFEF6C5A),
  'contains' => cs.outline,
  _ => cs.outlineVariant,
};

double nodeRadius(KgNode n) => 18 + math.min(n.weight, 12) * 2.0;

/// Fruchterman-Reingold 力导向布局：相连的节点互相吸引，所有节点互相排斥。节点不多（≤24），一次算完。
Map<int, Offset> layoutGraph(List<int> ids, List<KgEdge> edges, double side) {
  final n = ids.length;
  final c = side / 2;
  final rnd = math.Random(7); // 固定种子：同一张图每次打开布局一样；加抖动避免一开始就共线
  final pos = <int, Offset>{
    for (var i = 0; i < n; i++)
      ids[i]: Offset(
        c + math.cos(2 * math.pi * i / n) * side / 4 + rnd.nextDouble() * 20 - 10,
        c + math.sin(2 * math.pi * i / n) * side / 4 + rnd.nextDouble() * 20 - 10,
      ),
  };
  if (n < 2) return {for (final id in ids) id: Offset(c, c)};
  final k = math.sqrt(side * side / n) * 0.5;
  var temp = side / 8;
  const margin = 60.0;
  for (var iter = 0; iter < 300; iter++) {
    final disp = {for (final id in ids) id: Offset.zero};
    for (var i = 0; i < n; i++) {
      for (var j = i + 1; j < n; j++) {
        final a = ids[i], b = ids[j];
        final delta = pos[a]! - pos[b]!;
        final d = math.max(delta.distance, 0.01);
        final f = k * k / d;
        disp[a] = disp[a]! + delta / d * f;
        disp[b] = disp[b]! - delta / d * f;
      }
    }
    for (final e in edges) {
      if (!pos.containsKey(e.source) || !pos.containsKey(e.target)) continue;
      final delta = pos[e.source]! - pos[e.target]!;
      final d = math.max(delta.distance, 0.01);
      final f = d * d / k;
      disp[e.source] = disp[e.source]! - delta / d * f;
      disp[e.target] = disp[e.target]! + delta / d * f;
    }
    for (final id in ids) {
      // 向中心的引力：不相连的节点不会被推到角落
      final toCenter = Offset(c, c) - pos[id]!;
      disp[id] = disp[id]! + toCenter * (toCenter.distance / k) * 1.2;
      final d = disp[id]!;
      final len = d.distance;
      var p = len > 0 ? pos[id]! + d / len * math.min(len, temp) : pos[id]!;
      p = Offset(p.dx.clamp(margin, side - margin), p.dy.clamp(margin, side - margin));
      pos[id] = p;
    }
    temp = math.max(1, temp * 0.97);
  }
  // 最后把挨得太近的节点推开，保证名字不重叠
  const minDist = 100.0;
  for (var iter = 0; iter < 60; iter++) {
    var moved = false;
    for (var i = 0; i < n; i++) {
      for (var j = i + 1; j < n; j++) {
        final a = ids[i], b = ids[j];
        var delta = pos[a]! - pos[b]!;
        final d = delta.distance;
        if (d >= minDist) continue;
        moved = true;
        if (d < 0.01) delta = Offset(math.cos(i + j * 1.0), math.sin(i + j * 1.0));
        final push = delta / math.max(d, 0.01) * (minDist - d) / 2;
        Offset clampIn(Offset p) =>
            Offset(p.dx.clamp(margin, side - margin), p.dy.clamp(margin, side - margin));
        pos[a] = clampIn(pos[a]! + push);
        pos[b] = clampIn(pos[b]! - push);
      }
    }
    if (!moved) break;
  }
  return pos;
}

class KgView extends ConsumerStatefulWidget {
  const KgView({super.key, required this.courseId});
  final int courseId;

  @override
  ConsumerState<KgView> createState() => _KgViewState();
}

class _KgViewState extends ConsumerState<KgView> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  late final ApiClient _client = ref.read(apiClientProvider);
  bool _loading = true;
  bool _alive = true;
  Object? _err;
  AiReport? _report;
  List<KgNode> _nodes = [];
  List<KgEdge> _edges = [];
  Map<int, Offset> _pos = {};
  double _side = 400;
  final _tc = TransformationController();
  Size? _fittedFor;

  String get _url => '/courses/${widget.courseId}/graph';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _alive = false;
    _tc.dispose();
    super.dispose();
  }

  Future<AiReport?> _fetch() async {
    final g = await _client.get<Json>(_url);
    final r = g['report'] as Json?;
    final nodes = [for (final n in g['nodes'] as List) KgNode(n as Json)];
    final edges = [
      for (final e in g['edges'] as List)
        KgEdge((e as Json)['source'] as int, e['target'] as int, e['relation'] as String),
    ];
    if (!mounted) return null;
    final side = math.max(520.0, math.sqrt(nodes.length) * 200);
    setState(() {
      _report = r == null ? null : AiReport(r);
      _nodes = nodes;
      _edges = edges;
      _side = side;
      _pos = layoutGraph([for (final n in nodes) n.id], edges, side);
      _fittedFor = null;
      _loading = false;
      _err = null;
    });
    return _report;
  }

  Future<void> _load() async {
    try {
      final r = await _fetch();
      if (r != null && r.busy) {
        await pollReport(() async {
          final g = await _client.get<Json>(_url);
          final j = g['report'] as Json?;
          return j == null ? null : AiReport(j);
        }, () => _alive);
        if (_alive) await _fetch();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = e;
          _loading = false;
        });
      }
    }
  }

  Future<void> _generate() async {
    try {
      final r = await startWithConsent(
        context,
        ref,
        () async => AiReport(await _client.post<Json>(_url, {})),
      );
      if (r != null && mounted) setState(() => _report = r);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  /// 第一次显示时缩放到整张图都在屏幕里
  void _fit(Size viewport) {
    if (_fittedFor == viewport) return;
    _fittedFor = viewport;
    if (_pos.isEmpty) return;
    // 按节点实际占的范围（留出名字的位置）缩放并居中，而不是整块画布
    final xs = _pos.values.map((p) => p.dx), ys = _pos.values.map((p) => p.dy);
    final box = Rect.fromLTRB(
      xs.reduce(math.min) - 70,
      ys.reduce(math.min) - 50,
      xs.reduce(math.max) + 70,
      ys.reduce(math.max) + 60,
    );
    final s = math.min(1.3, math.min(viewport.width / box.width, viewport.height / box.height));
    _tc.value = Matrix4.diagonal3Values(s, s, 1)
      ..setTranslationRaw(
        (viewport.width - box.width * s) / 2 - box.left * s,
        (viewport.height - box.height * s) / 2 - box.top * s,
        0,
      );
  }

  void _showNode(KgNode n) {
    final theme = Theme.of(context);
    final byId = {for (final x in _nodes) x.id: x};
    final rel = <(String, KgNode)>[
      for (final e in _edges)
        if (e.target == n.id && byId[e.source] != null)
          (
            switch (e.relation) {
              'prereq' => '先学',
              'contains' => '属于', // 对方包含我
              _ => relationNames[e.relation] ?? '相关',
            },
            byId[e.source]!,
          )
        else if (e.source == n.id && byId[e.target] != null)
          (e.relation == 'prereq' ? '后续' : relationNames[e.relation] ?? '相关', byId[e.target]!),
    ];
    final m = n.mastery;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              Text(n.name, style: theme.textTheme.titleLarge),
              if (n.desc.isNotEmpty) ...[const SizedBox(height: 6), Text(n.desc)],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Chip(
                    avatar: CircleAvatar(
                      backgroundColor: masteryColor(m, theme.colorScheme),
                      radius: 6,
                    ),
                    label: Text(m == null ? '还没学' : '掌握 ${(m * 100).round()}%'),
                  ),
                  if (n.questions > 0) Chip(label: Text('疑问 ${n.questions}')),
                  if (n.weight > 0) Chip(label: Text('关注度 ${n.weight}')),
                ],
              ),
              if (rel.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('关联知识点', style: theme.textTheme.titleSmall),
                for (final (label, other) in rel)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Text(label, style: TextStyle(color: theme.colorScheme.outline)),
                    title: Text(other.name),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showNode(other);
                    },
                  ),
              ],
              if (n.items.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('讲到它的课时', style: theme.textTheme.titleSmall),
                for (final it in n.items)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      it['done'] == true
                          ? Icons.check_circle_rounded
                          : Icons.play_circle_outline_rounded,
                      color: it['done'] == true
                          ? const Color(0xFF4CAF7A)
                          : theme.colorScheme.outline,
                    ),
                    title: Text(it['title'] as String),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.pop(ctx);
                      context.push('/courses/${widget.courseId}/items/${it['id']}');
                    },
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final r = _report;
    final busy = r?.busy ?? false;
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_err != null) {
      return Center(child: Text(_err is ApiException ? (_err as ApiException).message : '$_err'));
    }

    final banner = <Widget>[
      if (busy)
        const ListTile(
          leading: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
          title: Text('AI 正在梳理知识点…'),
          subtitle: Text('一般半分钟到一两分钟'),
        ),
      if (r?.status == 'failed')
        Card(
          color: cs.errorContainer,
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: ListTile(title: const Text('生成失败'), subtitle: Text(r!.error)),
        ),
    ];

    if (_nodes.isEmpty) {
      return ListView(
        children: [
          ...banner,
          if (!busy)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: [
                  Icon(Icons.hub_outlined, size: 48, color: cs.outline),
                  const SizedBox(height: 12),
                  const Text(
                    'AI 根据课程内容梳理出知识点和它们之间的关系（前置、包含、相关、易混淆）。\n'
                    '节点颜色表示你的掌握程度，大小表示你的关注度，会随着学习自动更新。',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _generate,
                    icon: const Icon(Icons.auto_awesome_outlined),
                    label: const Text('生成知识图谱（10 点）'),
                  ),
                ],
              ),
            ),
        ],
      );
    }

    final byId = {for (final n in _nodes) n.id: n};
    return Column(
      children: [
        ...banner,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(
            children: [
              Expanded(child: _Legend(cs: cs)),
              if (!busy)
                IconButton(
                  tooltip: '重新生成（10 点）',
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: _generate,
                ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              _fit(box.biggest);
              return ClipRect(
                child: InteractiveViewer(
                  transformationController: _tc,
                  constrained: false,
                  minScale: 0.3,
                  maxScale: 3,
                  boundaryMargin: const EdgeInsets.all(200),
                  child: SizedBox(
                    width: _side,
                    height: _side,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(painter: _EdgePainter(_edges, _pos, byId, cs)),
                        ),
                        for (final n in _nodes)
                          if (_pos[n.id] != null) _nodeWidget(n, _pos[n.id]!, theme),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _nodeWidget(KgNode n, Offset p, ThemeData theme) {
    final r = nodeRadius(n);
    final cs = theme.colorScheme;
    const labelW = 104.0;
    return Positioned(
      left: p.dx - labelW / 2,
      top: p.dy - r,
      width: labelW,
      child: GestureDetector(
        onTap: () => _showNode(n),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: r * 2,
              height: r * 2,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: masteryColor(n.mastery, cs),
                border: Border.all(color: cs.surface, width: 2),
                boxShadow: [BoxShadow(color: cs.shadow.withValues(alpha: 0.12), blurRadius: 4)],
              ),
              child: n.questions > 0
                  ? Text(
                      '?',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    )
                  : null,
            ),
            const SizedBox(height: 2),
            Text(
              n.name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                backgroundColor: cs.surface.withValues(alpha: 0.8),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.cs});
  final ColorScheme cs;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(color: cs.outline);
    Widget dot(Color c, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(radius: 5, backgroundColor: c),
        const SizedBox(width: 4),
        Text(t, style: style),
      ],
    );
    Widget line(String r) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 14, height: 2, color: relationColor(r, cs)),
        const SizedBox(width: 4),
        Text(relationNames[r]!, style: style),
      ],
    );
    return Wrap(
      spacing: 10,
      runSpacing: 4,
      children: [
        dot(masteryColor(0.9, cs), '已掌握'),
        dot(masteryColor(0.5, cs), '一般'),
        dot(masteryColor(0.1, cs), '薄弱'),
        dot(masteryColor(null, cs), '未学'),
        line('prereq'),
        line('contains'),
        line('confusable'),
      ],
    );
  }
}

class _EdgePainter extends CustomPainter {
  _EdgePainter(this.edges, this.pos, this.nodes, this.cs);
  final List<KgEdge> edges;
  final Map<int, Offset> pos;
  final Map<int, KgNode> nodes;
  final ColorScheme cs;

  @override
  void paint(Canvas canvas, Size size) {
    for (final e in edges) {
      final a = pos[e.source], b = pos[e.target];
      final na = nodes[e.source], nb = nodes[e.target];
      if (a == null || b == null || na == null || nb == null) continue;
      final d = b - a;
      final len = d.distance;
      if (len < 1) continue;
      final u = d / len;
      final start = a + u * nodeRadius(na);
      final end = b - u * (nodeRadius(nb) + 2);
      final paint = Paint()
        ..color = relationColor(e.relation, cs)
        ..strokeWidth = e.relation == 'prereq' ? 2 : 1.5
        ..style = PaintingStyle.stroke;
      if (e.relation == 'confusable') {
        // 虚线
        final total = (end - start).distance;
        for (var t = 0.0; t < total; t += 10) {
          canvas.drawLine(start + u * t, start + u * math.min(t + 5, total), paint);
        }
      } else {
        canvas.drawLine(start, end, paint);
      }
      if (e.relation == 'prereq' || e.relation == 'contains') {
        // 箭头指向后学 / 被包含的知识点
        final n = Offset(-u.dy, u.dx);
        final path = Path()
          ..moveTo(end.dx, end.dy)
          ..lineTo((end - u * 9 + n * 4.5).dx, (end - u * 9 + n * 4.5).dy)
          ..lineTo((end - u * 9 - n * 4.5).dx, (end - u * 9 - n * 4.5).dy)
          ..close();
        canvas.drawPath(path, Paint()..color = paint.color);
      }
    }
  }

  @override
  bool shouldRepaint(_EdgePainter old) => old.edges != edges || old.pos != pos || old.cs != cs;
}
