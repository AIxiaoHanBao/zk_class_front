/// 识别视频里的「回看 / 快进」：比较播放位置和按时间推算的位置，跳动超过 2 秒就是一次跳转。
///
/// - 拖进度条时会连续跳很多次：从第一次跳之前的位置到最后停下的位置，合成一次
/// - 缓冲卡住时位置不动（不算跳转）；暂停时不推算前进
/// - 点标记、章节、字幕跳过去的，先 [markSource] 记下来源，上报时带上
/// - 跳动不到 3 秒的不报
class SeekTracker {
  SeekTracker(this.onSeek, {this.settle = const Duration(milliseconds: 1200)});

  /// (起点毫秒, 终点毫秒, 来源)：终点 < 起点是回看，> 起点是快进
  final void Function(int fromMs, int toMs, String source) onSeek;
  final Duration settle;

  static const jumpMs = 2000;
  static const minReportMs = 3000;

  int? _lastPos;
  DateTime? _lastAt;
  int? _from;
  int? _to;
  DateTime? _jumpAt;
  String _source = 'drag';
  String? _nextSource;

  /// 下一次跳转是程序触发的（点了标记 / 章节 / 字幕等）
  void markSource(String source) => _nextSource = source;

  /// 重新开始计算（比如打开视频时跳到上次的位置，不算回看）
  void reset(int posMs, DateTime now) {
    _lastPos = posMs;
    _lastAt = now;
    _from = _to = _jumpAt = null;
    _nextSource = null;
  }

  void onPosition(int posMs, DateTime now, {required bool playing, double speed = 1}) {
    final last = _lastPos, lastAt = _lastAt;
    _lastPos = posMs;
    _lastAt = now;
    if (last == null || lastAt == null) return;
    final elapsed = now.difference(lastAt).inMilliseconds;
    final expected = last + (playing ? (elapsed * speed).round() : 0);
    if (posMs != last && (posMs - expected).abs() > jumpMs) {
      if (_from == null) {
        _from = last;
        _source = _nextSource ?? 'drag';
        _nextSource = null;
      }
      _to = posMs;
      _jumpAt = now;
      return;
    }
    poll(now);
  }

  /// 跳完停下超过 [settle] 就上报（播放器暂停时没有位置更新，所以外面定时调一下）
  void poll(DateTime now) {
    final at = _jumpAt;
    if (at != null && now.difference(at) >= settle) flush();
  }

  void flush() {
    final a = _from, b = _to;
    _from = _to = _jumpAt = null;
    if (a != null && b != null && (b - a).abs() >= minReportMs) onSeek(a, b, _source);
  }
}
