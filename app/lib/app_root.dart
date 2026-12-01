import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 整个 App 的根：切换学校时换一个新的 ProviderScope，所有缓存的数据都按新学校重新加载
class AppRoot extends StatefulWidget {
  const AppRoot({super.key, required this.child});

  final Widget child;

  static void restart(BuildContext context) => context.findAncestorStateOfType<_AppRootState>()?.restart();

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  Key _key = UniqueKey();

  void restart() => setState(() => _key = UniqueKey());

  @override
  Widget build(BuildContext context) => ProviderScope(key: _key, child: widget.child);
}
