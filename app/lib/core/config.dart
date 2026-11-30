/// 运行时配置。通过 --dart-define 覆盖：
///   flutter run --dart-define=API_BASE=http://10.0.2.2:8000/api/v1   （Android 模拟器）
///   flutter run -d chrome                                             （Web，默认 localhost）
class AppConfig {
  static const apiBase = String.fromEnvironment(
    'API_BASE',
    defaultValue: 'http://localhost:8000/api/v1',
  );
}
