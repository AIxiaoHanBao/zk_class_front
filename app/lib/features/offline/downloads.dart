import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../courses/courses_api.dart';
import 'local_files_stub.dart' if (dart.library.io) 'local_files_io.dart' as files;

export 'local_files_stub.dart' if (dart.library.io) 'local_files_io.dart' show downloadsSupported, localVideo;

/// 下载好的课时视频
class DownloadEntry {
  DownloadEntry(this.j);
  final Json j;
  int get itemId => j['item_id'] as int;
  int get courseId => j['course_id'] as int;
  String get title => j['title'] as String? ?? '';
  String get courseTitle => j['course_title'] as String? ?? '';
  String get path => j['path'] as String;
  int get size => j['size'] as int? ?? 0;
  DateTime get at => DateTime.parse(j['at'] as String);
}

class DownloadsState {
  const DownloadsState({this.done = const {}, this.progress = const {}});
  final Map<int, DownloadEntry> done; // 课时 id → 下载好的
  final Map<int, double> progress; // 正在下载的进度 0~1

  int get totalBytes => done.values.fold(0, (a, e) => a + e.size);
}

/// 离线下载：把课时视频存到 App 目录，没网时也能看（只在手机 App 上有）
class Downloads extends Notifier<DownloadsState> {
  @override
  DownloadsState build() {
    _load();
    return const DownloadsState();
  }

  Future<void> _load() async {
    final raw = await ref.read(offlineStoreProvider).getJson('downloads');
    if (raw is! List) return;
    final done = <int, DownloadEntry>{};
    for (final e in raw) {
      final d = DownloadEntry(Json.from(e as Map));
      if (await files.fileExists(d.path)) done[d.itemId] = d; // 文件被系统清掉了就不算
    }
    state = DownloadsState(done: done, progress: state.progress);
  }

  Future<void> _save() => ref.read(offlineStoreProvider).setJson('downloads', [for (final e in state.done.values) e.j]);

  DownloadEntry? entry(int itemId) => state.done[itemId];

  Future<void> download({
    required int courseId,
    required int itemId,
    required String title,
    String courseTitle = '',
  }) async {
    if (!files.downloadsSupported || state.progress.containsKey(itemId)) return;
    state = DownloadsState(done: state.done, progress: {...state.progress, itemId: 0});
    final path = '${await files.downloadsDir()}/$itemId.mp4';
    try {
      final url = await ref.read(coursesApiProvider).fileUrl(courseId, itemId);
      await Dio().download(
        url,
        path,
        onReceiveProgress: (got, total) {
          if (total > 0) {
            state = DownloadsState(done: state.done, progress: {...state.progress, itemId: got / total});
          }
        },
      );
      final e = DownloadEntry({
        'item_id': itemId,
        'course_id': courseId,
        'title': title,
        'course_title': courseTitle,
        'path': path,
        'size': await files.fileSize(path),
        'at': DateTime.now().toIso8601String(),
      });
      state = DownloadsState(done: {...state.done, itemId: e}, progress: {...state.progress}..remove(itemId));
      await _save();
    } catch (e) {
      await files.deleteFile(path);
      state = DownloadsState(done: state.done, progress: {...state.progress}..remove(itemId));
      throw ApiException('下载失败：${e is DioException ? '网络中断' : e}');
    }
  }

  Future<void> remove(int itemId) async {
    final e = state.done[itemId];
    if (e == null) return;
    await files.deleteFile(e.path);
    state = DownloadsState(done: {...state.done}..remove(itemId), progress: state.progress);
    await _save();
  }

  /// 退出登录时删掉全部下载（换账号不能看到上一个人的课）
  Future<void> removeAll() async {
    for (final e in state.done.values) {
      await files.deleteFile(e.path);
    }
    state = DownloadsState(progress: state.progress);
    await ref.read(offlineStoreProvider).setJson('downloads', null);
  }
}

final downloadsProvider = NotifierProvider<Downloads, DownloadsState>(Downloads.new);

String formatBytes(int b) {
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
  if (b < 1024 * 1024 * 1024) return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
  return '${(b / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}
