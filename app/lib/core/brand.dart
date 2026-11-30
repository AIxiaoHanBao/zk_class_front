import 'package:material_ui/material_ui.dart';

/// 品牌名，界面和标题统一从这里取
const kBrandName = '知序';

/// 品牌图标（logo 中的书本 + 知识图谱部分，透明底，深浅色都可用）。
/// 完整横版 logo 在 assets/brand/logo_full.png，字标是藏青色，只适合浅色背景。
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 52});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/brand/logo_mark.png',
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
      semanticLabel: kBrandName,
    );
  }
}
