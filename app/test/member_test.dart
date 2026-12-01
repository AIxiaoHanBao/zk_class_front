import 'package:flutter_test/flutter_test.dart';
import 'package:kc_app/features/member/member_api.dart';

void main() {
  test('兑换码输入自动分组', () {
    expect(formatCodeInput('abcd efgh-jklm npqr'), 'ABCD-EFGH-JKLM-NPQR');
    expect(formatCodeInput('abcdefg'), 'ABCD-EFG');
    expect(formatCodeInput('ABCDEFGHJKLMNPQRSTUV'), 'ABCD-EFGH-JKLM-NPQR'); // 多余的截掉
    expect(formatCodeInput(''), '');
  });
}
