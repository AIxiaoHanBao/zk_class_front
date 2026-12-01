import 'package:flutter/services.dart' show TextEditingValue, TextInputFormatter, TextSelection;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../auth/session.dart';
import '../courses/courses_page.dart' show showError;
import '../courses/models.dart' show formatBytes;
import 'member_api.dart';

/// 会员中心：当前档位和到期时间、存储用量、超额提醒、输入兑换码开通 / 续期、各档位权益对比。
class MemberPage extends ConsumerWidget {
  const MemberPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(memberInfoProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('会员中心')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(e is ApiException ? e.message : '$e')),
        data: (m) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(memberInfoProvider),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _PlanCard(info: m),
              if (m.grace != null) ...[const SizedBox(height: 12), _GraceBanner(info: m)],
              const SizedBox(height: 16),
              const _RedeemCard(),
              const SizedBox(height: 16),
              _Benefits(info: m),
              if (m.history.isNotEmpty) ...[const SizedBox(height: 16), _History(info: m)],
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.info});
  final MemberInfo info;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final vip = info.isVip;
    final fg = vip ? const Color(0xFF5A3A00) : cs.onPrimaryContainer;
    final ratio = info.quotaBytes == 0 ? 0.0 : (info.usedBytes / info.quotaBytes).clamp(0.0, 1.0);
    final e = info.expiresAt;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: vip
            ? const LinearGradient(colors: [Color(0xFFFFE6A8), Color(0xFFF5C25B)])
            : LinearGradient(
                colors: [cs.primaryContainer, cs.primaryContainer.withValues(alpha: 0.6)],
              ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                vip ? Icons.workspace_premium_rounded : Icons.person_outline_rounded,
                color: fg,
                size: 28,
              ),
              const SizedBox(width: 8),
              Text(
                info.plan.name,
                style: Theme.of(
                  context,
                ).textTheme.headlineSmall?.copyWith(color: fg, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            vip && e != null
                ? '${e.year}-${e.month.toString().padLeft(2, '0')}-${e.day.toString().padLeft(2, '0')} 到期'
                      '${info.daysLeft != null ? '，还有 ${info.daysLeft} 天' : ''}'
                : (vip ? '长期有效' : '输入兑换码开通 VIP，获得更多存储和 AI 点数'),
            style: TextStyle(color: fg),
          ),
          const SizedBox(height: 16),
          Text(
            '存储 ${formatBytes(info.usedBytes)} / ${formatBytes(info.quotaBytes)}',
            style: TextStyle(color: fg, fontSize: 13),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              color: info.overQuota ? cs.error : fg,
              backgroundColor: fg.withValues(alpha: 0.15),
            ),
          ),
          const SizedBox(height: 10),
          Text('每月 AI 点数 ${info.plan.aiPoints}', style: TextStyle(color: fg, fontSize: 13)),
        ],
      ),
    );
  }
}

class _GraceBanner extends StatelessWidget {
  const _GraceBanner({required this.info});
  final MemberInfo info;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = info.purgeAt!;
    return Card(
      color: cs.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: cs.onErrorContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '存储超出额度，${info.purgeDaysLeft} 天后清除超出部分',
                    style: TextStyle(color: cs.onErrorContainer, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '清除时间 ${p.year}-${p.month}-${p.day}。在此之前：续费 VIP，或者删到额度以内，就不会清除；'
              '现在不能上传新文件，已有文件照常可以看。也可以先勾选要保留的文件。',
              style: TextStyle(color: cs.onErrorContainer),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonal(
                onPressed: () => context.push('/me/storage'),
                child: const Text('去整理'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 输入时转大写、自动分组加横线
class _CodeFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final t = formatCodeInput(newValue.text);
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

class _RedeemCard extends ConsumerStatefulWidget {
  const _RedeemCard();

  @override
  ConsumerState<_RedeemCard> createState() => _RedeemCardState();
}

class _RedeemCardState extends ConsumerState<_RedeemCard> {
  final _ctl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _redeem() async {
    final code = _ctl.text.trim();
    if (code.replaceAll('-', '').length != 16) {
      showError(context, '兑换码是 16 位字母和数字');
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await ref.read(memberApiProvider).redeem(code);
      _ctl.clear();
      ref.invalidate(memberInfoProvider);
      await ref.read(sessionProvider.notifier).reload(); // 档位、配额、点数都变了
      if (!mounted) return;
      final e = r['expires_at'] == null
          ? null
          : DateTime.parse(r['expires_at'] as String).toLocal();
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.celebration_rounded, size: 40),
          title: Text('已开通 ${r['plan']}'),
          content: Text(e == null ? '长期有效' : '有效期到 ${e.year}-${e.month}-${e.day}'),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('好的'))],
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('兑换会员', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              '已经是会员时：同档位顺延；换到更高档位，剩余天数按档位折算后加上',
              style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ctl,
              inputFormatters: [_CodeFormatter()],
              textCapitalization: TextCapitalization.characters,
              style: const TextStyle(letterSpacing: 1.5, fontWeight: FontWeight.w600),
              decoration: const InputDecoration(
                hintText: 'XXXX-XXXX-XXXX-XXXX',
                prefixIcon: Icon(Icons.redeem_rounded),
              ),
              onSubmitted: (_) => _redeem(),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _busy ? null : _redeem,
                child: Text(_busy ? '兑换中…' : '立即兑换'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 各档位权益对比
class _Benefits extends StatelessWidget {
  const _Benefits({required this.info});
  final MemberInfo info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final plans = info.plans;
    String video(int? m) => m == null ? '不限' : (m >= 60 ? '${m ~/ 60} 小时' : '$m 分钟');
    final rows = <(String, String Function(MemberPlan))>[
      ('存储空间', (p) => formatBytes(p.storageBytes)),
      ('每月 AI 点数', (p) => '${p.aiPoints}'),
      ('单个文件', (p) => formatBytes(p.maxFileBytes)),
      ('AI 字幕单个视频', (p) => video(p.maxVideoMinutes)),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('会员权益', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 20,
                horizontalMargin: 4,
                headingRowHeight: 40,
                dataRowMinHeight: 36,
                dataRowMaxHeight: 40,
                columns: [
                  const DataColumn(label: Text('')),
                  for (final p in plans)
                    DataColumn(
                      label: Text(
                        p.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: p.id == info.plan.id ? cs.primary : null,
                        ),
                      ),
                    ),
                ],
                rows: [
                  for (final (label, value) in rows)
                    DataRow(
                      cells: [
                        DataCell(Text(label, style: TextStyle(color: cs.outline))),
                        for (final p in plans)
                          DataCell(
                            Text(
                              value(p),
                              style: TextStyle(
                                fontWeight: p.id == info.plan.id ? FontWeight.w700 : null,
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _History extends StatelessWidget {
  const _History({required this.info});
  final MemberInfo info;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text('兑换记录', style: Theme.of(context).textTheme.titleMedium),
          ),
          for (final h in info.history)
            ListTile(
              dense: true,
              leading: const Icon(Icons.confirmation_number_outlined),
              title: Text('${h['plan']} · ${h['days']} 天'),
              subtitle: Text('兑换码尾号 ${h['tail']}'),
              trailing: Text(
                (h['used_at'] as String?)?.substring(0, 10) ?? '',
                style: TextStyle(color: cs.outline),
              ),
            ),
        ],
      ),
    );
  }
}
