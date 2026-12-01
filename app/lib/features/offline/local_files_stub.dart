import 'package:video_player/video_player.dart';

/// Web：浏览器里不能可靠地存大文件，不提供离线下载
const bool downloadsSupported = false;

Future<String> downloadsDir() => throw UnsupportedError('Web 不支持离线下载');

VideoPlayerController localVideo(String path) => throw UnsupportedError('Web 不支持离线下载');

Future<bool> fileExists(String path) async => false;

Future<int> fileSize(String path) async => 0;

Future<void> deleteFile(String path) async {}
