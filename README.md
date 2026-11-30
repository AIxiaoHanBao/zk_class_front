# 知序 · 前端

AI 学习课程管理平台的前端，后端在私有仓库 `zk_class`。

| 目录 | 内容 |
|---|---|
| `admin/` | 管理端：Vue 3 + TypeScript + Element Plus，动态路由、按钮级权限 `v-perm` |
| `app/` | 用户端：Flutter（Android / iOS / Web），Riverpod + go_router，底部导航由后台菜单权限决定 |

## 本地开发

先把后端跑在 `http://localhost:8000`（见后端仓库 README）。

```bash
# 管理端 http://localhost:5173 （/api 代理到 8000）
cd admin && pnpm install && pnpm dev

# 用户端（Flutter 3.50+）
cd app && flutter pub get && flutter run -d chrome
# Android 模拟器：--dart-define=API_BASE=http://10.0.2.2:8000/api/v1
```

## 发布

```bash
cd admin && pnpm build                                  # 产物在 admin/dist
cd app && flutter build web --no-web-resources-cdn      # 渲染引擎和字体都打进包里，不依赖 Google CDN（国内可用）
```

## 测试

```bash
cd admin && pnpm build
cd app && flutter analyze && flutter test
```

## 约定

- **品牌**：主色 `#1565E0`，藏青 `#0B3A8C`，青色 `#33CFF5`。logo 资源在 `app/assets/brand/` 和 `admin/src/assets/`。用户端的品牌名和标志统一从 `app/lib/core/brand.dart` 取。
- **字体**：用户端内置 Noto Sans SC（SIL OFL 1.1），两个字重，裁剪到 GB2312 的 6763 个汉字。给按钮等组件自定义 `textStyle` 时必须带上 `AppTheme.fontFamily`，否则 Web 会去 Google 下载字体。
- **权限**：管理端菜单和按钮按后端返回的权限标识显示，新页面放在 `admin/src/views/xxx/index.vue`，再在「菜单管理」里登记。用户端入口的图标映射在 `app/lib/core/icons.dart`。
