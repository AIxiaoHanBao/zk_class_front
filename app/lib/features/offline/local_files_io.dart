import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

/// 手机 / 桌面：下载到 App 自己的目录（卸载 App 时一起删掉，别的 App 读不到）
const bool downloadsSupported = true;

Future<String> downloadsDir() async {
  final d = Directory('${(await getApplicationSupportDirectory()).path}/kc_downloads');
  if (!await d.exists()) await d.create(recursive: true);
  return d.path;
}

VideoPlayerController localVideo(String path) => VideoPlayerController.file(File(path));

Future<bool> fileExists(String path) => File(path).exists();

Future<int> fileSize(String path) async => await File(path).exists() ? await File(path).length() : 0;

Future<void> deleteFile(String path) async {
  final f = File(path);
  if (await f.exists()) await f.delete();
}
