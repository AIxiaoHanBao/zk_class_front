/// 课程相关的数据结构，对应后端 /courses 接口。
library;

enum BoardStatus {
  inProgress('in_progress', '进行中'),
  notStarted('not_started', '未开始'),
  done('done', '已完成'),
  archived('archived', '已归档');

  const BoardStatus(this.code, this.label);
  final String code;
  final String label;

  static BoardStatus of(String? code) =>
      BoardStatus.values.firstWhere((s) => s.code == code, orElse: () => BoardStatus.notStarted);
}

class MyState {
  MyState({required this.status, required this.progress, this.deadline, this.lastStudiedAt});

  factory MyState.fromJson(Map<String, dynamic> j) => MyState(
        status: BoardStatus.of(j['status'] as String?),
        progress: (j['progress'] as num? ?? 0).toDouble(),
        deadline: j['deadline'] == null ? null : DateTime.parse(j['deadline'] as String),
        lastStudiedAt: j['last_studied_at'] == null ? null : DateTime.parse(j['last_studied_at'] as String).toLocal(),
      );

  final BoardStatus status;
  final double progress;
  final DateTime? deadline;
  final DateTime? lastStudiedAt;
}

class Course {
  Course({
    required this.id,
    required this.title,
    required this.description,
    required this.tags,
    required this.category,
    required this.isSystem,
    required this.lessonCount,
    required this.joined,
    required this.editable,
    required this.items,
    this.coverUrl,
    this.mine,
    this.sourceCourseId,
  });

  factory Course.fromJson(Map<String, dynamic> j) => Course(
        id: j['id'] as int,
        title: j['title'] as String,
        description: j['description'] as String? ?? '',
        tags: List<String>.from(j['tags'] as List? ?? const []),
        category: j['category'] as String? ?? '',
        isSystem: j['is_system'] as bool? ?? false,
        lessonCount: j['lesson_count'] as int? ?? 0,
        joined: j['joined'] as bool? ?? j['mine'] != null,
        editable: j['editable'] as bool? ?? false,
        coverUrl: j['cover_url'] as String?,
        mine: j['mine'] == null ? null : MyState.fromJson(j['mine'] as Map<String, dynamic>),
        sourceCourseId: j['source_course_id'] as int?,
        items: (j['items'] as List? ?? const []).map((e) => CourseItem.fromJson(e as Map<String, dynamic>)).toList(),
      );

  final int id;
  final String title;
  final String description;
  final List<String> tags;
  final String category;
  final bool isSystem;
  final int lessonCount;
  final bool joined;
  final bool editable;
  final String? coverUrl;
  final MyState? mine;
  final int? sourceCourseId;
  final List<CourseItem> items;
}

enum ItemKind {
  chapter('chapter', '章节'),
  video('video', '视频'),
  doc('doc', '文档'),
  image('image', '图片'),
  link('link', '链接'),
  text('text', '文本 / 待办');

  const ItemKind(this.code, this.label);
  final String code;
  final String label;

  bool get isFile => this == video || this == doc || this == image;

  static ItemKind of(String code) => ItemKind.values.firstWhere((k) => k.code == code, orElse: () => ItemKind.text);
}

class CourseItem {
  CourseItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.url,
    required this.content,
    required this.status,
    required this.done,
    required this.children,
    this.parentId,
    this.fileName,
    this.fileSize,
  });

  factory CourseItem.fromJson(Map<String, dynamic> j) {
    final file = j['file'] as Map<String, dynamic>?;
    return CourseItem(
      id: j['id'] as int,
      parentId: j['parent_id'] as int?,
      kind: ItemKind.of(j['kind'] as String),
      title: j['title'] as String,
      url: j['url'] as String? ?? '',
      content: j['content'] as String? ?? '',
      status: j['status'] as String? ?? 'ready',
      done: j['done'] as bool? ?? false,
      fileName: file?['filename'] as String?,
      fileSize: file?['size'] as int?,
      children: (j['children'] as List? ?? const []).map((e) => CourseItem.fromJson(e as Map<String, dynamic>)).toList(),
    );
  }

  final int id;
  final int? parentId;
  final ItemKind kind;
  final String title;
  final String url;
  final String content;
  final String status;
  final bool done;
  final String? fileName;
  final int? fileSize;
  final List<CourseItem> children;

  /// 章节下的课时数和已完成数
  (int, int) get chapterProgress => (children.where((c) => c.done).length, children.length);
}

String formatBytes(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var v = bytes.toDouble();
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v.toStringAsFixed(v >= 100 || i == 0 ? 0 : 1)} ${units[i]}';
}
