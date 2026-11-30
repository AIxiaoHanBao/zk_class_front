import 'package:flutter_test/flutter_test.dart';
import 'package:kc_app/features/auth/session.dart';

void main() {
  final json = {
    'user': {'id': 1, 'username': 'alice', 'nickname': '', 'allow_ai_analysis': false},
    'roles': ['user'],
    'perms': ['app:home:view', 'app:me:view'],
    'menus': [
      {'id': 1, 'name': '首页', 'path': '/home', 'icon': 'home', 'perms': 'app:home:view'},
    ],
    'membership': {'name': '普通用户', 'storage_quota_bytes': 53687091200},
    'ai_quota': {'period': '2026-11', 'granted': 100, 'bonus': 0, 'used': 5, 'remaining': 95},
  };

  test('解析 /auth/me', () {
    final me = Me.fromJson(json);
    expect(me.displayName, 'alice');
    expect(me.menus.single.path, '/home');
    expect(me.quota.remaining, 95);
    expect(me.hasPerm('app:home:view'), isTrue);
    expect(me.hasPerm('app:class:view'), isFalse);
  });

  test('超级管理员拥有全部权限', () {
    final me = Me.fromJson({...json, 'perms': ['*:*:*']});
    expect(me.hasPerm('anything'), isTrue);
  });
}
