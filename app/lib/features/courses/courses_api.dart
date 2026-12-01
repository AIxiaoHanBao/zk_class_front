import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../offline/outbox.dart';
import 'models.dart';

/// 我的课程（自建 + 已加入）
final myCoursesProvider = FutureProvider.autoDispose<List<Course>>((ref) async {
  final list = await ref.watch(apiClientProvider).get<List<dynamic>>('/courses/mine');
  return list.map((e) => Course.fromJson(e as Json)).toList();
});

/// 课程广场（按关键词）
final plazaProvider = FutureProvider.autoDispose.family<List<Course>, String>((ref, keyword) async {
  final page = await ref.watch(apiClientProvider).get<Json>('/courses/plaza', query: {'keyword': keyword, 'size': 50});
  return (page['items'] as List).map((e) => Course.fromJson(e as Json)).toList();
});

/// 课程详情（含章节树和我的进度）
final courseDetailProvider = FutureProvider.autoDispose.family<Course, int>((ref, id) async {
  return Course.fromJson(await ref.watch(apiClientProvider).get<Json>('/courses/$id'));
});

/// 按扩展名判断 MIME（各平台的文件选择器给的类型不统一，这里自己判断）
const _mimeByExt = {
  'mp4': 'video/mp4', 'mov': 'video/quicktime', 'm4v': 'video/x-m4v', 'webm': 'video/webm', 'mkv': 'video/x-matroska',
  'avi': 'video/x-msvideo',
  'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png', 'gif': 'image/gif', 'webp': 'image/webp',
  'heic': 'image/heic',
  'pdf': 'application/pdf', 'txt': 'text/plain', 'md': 'text/markdown',
  'doc': 'application/msword',
  'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'ppt': 'application/vnd.ms-powerpoint',
  'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
};

const uploadExtensions = [
  'mp4', 'mov', 'm4v', 'webm', 'mkv', 'avi', 'jpg', 'jpeg', 'png', 'gif', 'webp', 'heic', //
  'pdf', 'txt', 'md', 'doc', 'docx', 'ppt', 'pptx', 'xls', 'xlsx',
];

String? mimeOf(String filename) => _mimeByExt[filename.split('.').last.toLowerCase()];

ItemKind? kindOfMime(String mime) {
  if (mime.startsWith('video/')) return ItemKind.video;
  if (mime.startsWith('image/')) return ItemKind.image;
  return ItemKind.doc;
}

class CoursesApi {
  CoursesApi(this._api, [this._outbox]);
  final ApiClient _api;
  final Outbox? _outbox;

  Future<Course> create({required String title, String description = '', List<String> tags = const [], DateTime? deadline}) async =>
      Course.fromJson(await _api.post<Json>('/courses', {
        'title': title,
        'description': description,
        'tags': tags,
        if (deadline != null) 'deadline': _date(deadline),
      }));

  Future<void> update(int id, {String? title, String? description, List<String>? tags}) => _api.patch<Json>('/courses/$id', {
        'title': ?title,
        'description': ?description,
        'tags': ?tags,
      });

  Future<void> deleteOrLeave(int id) => _api.delete<void>('/courses/$id');

  Future<void> setState(int id, {BoardStatus? status, DateTime? deadline, bool clearDeadline = false}) =>
      _api.patch<Json>('/courses/$id/state', {
        if (status != null) 'status': status.code,
        if (deadline != null) 'deadline': _date(deadline),
        'clear_deadline': clearDeadline,
      });

  Future<void> join(int id) => _api.post<Json>('/courses/$id/join');

  Future<Course> copy(int id) async => Course.fromJson(await _api.post<Json>('/courses/$id/copy'));

  Future<void> addItem(int courseId, ItemKind kind, String title,
          {int? parentId, int? fileId, String url = '', String content = ''}) =>
      _api.post<Json>('/courses/$courseId/items', {
        'kind': kind.code,
        'title': title,
        'parent_id': parentId,
        'file_id': fileId,
        'url': url,
        'content': content,
      });

  Future<void> updateItem(int courseId, int itemId, {String? title, String? url, String? content}) =>
      _api.patch<Json>('/courses/$courseId/items/$itemId', {'title': ?title, 'url': ?url, 'content': ?content});

  Future<void> deleteItem(int courseId, int itemId) => _api.delete<void>('/courses/$courseId/items/$itemId');

  /// 标记学完 / 没学完；离线时先记下，联网后同步
  Future<void> setDone(int courseId, int itemId, bool done) async {
    final path = '/courses/$courseId/items/$itemId/progress';
    try {
      await _api.post<Json>(path, {'done': done});
    } on ApiException catch (e) {
      if (!e.offline || _outbox == null) rethrow;
      await _outbox.raw('POST', path, {'done': done}, label: done ? '标记学完' : '取消学完');
    }
  }

  Future<String> fileUrl(int courseId, int itemId) async =>
      (await _api.get<Json>('/courses/$courseId/items/$itemId/file'))['url'] as String;

  /// 上传：申请地址 → 直传对象存储 → 确认，返回文件 id
  Future<int> upload(PlatformFile file, {void Function(double)? onProgress}) async {
    final mime = mimeOf(file.name);
    if (mime == null) throw ApiException('不支持这种文件，可以上传视频、图片、PDF、Office 文档或文本');
    final size = file.lengthSync() ?? await file.length() ?? 0;
    final up = await _api.post<Json>('/files/upload', {'filename': file.name, 'size': size, 'mime': mime});
    await _api.putToStorage(
      up['upload_url'] as String,
      file.readAsByteStream(),
      length: size,
      headers: Map<String, String>.from(up['headers'] as Map),
      onProgress: onProgress == null ? null : (sent, total) => onProgress(total <= 0 ? 0 : sent / total),
    );
    final f = await _api.post<Json>('/files/${up['file_id']}/complete');
    return f['id'] as int;
  }

  static String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

final coursesApiProvider = Provider<CoursesApi>(
  (ref) => CoursesApi(ref.watch(apiClientProvider), ref.read(outboxProvider.notifier)),
);
