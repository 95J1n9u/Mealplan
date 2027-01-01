import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/storage/local_store.dart';
import '../../core/time/clock.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../profile/macro_calculator.dart';
import 'weight_chart.dart';
import 'weight_log.dart';

enum _Range {
  month('한 달', 31),
  quarter('세 달', 92),
  all('전체', null);

  const _Range(this.label, this.days);
  final String label;
  final int? days;
}

/// 몸무게 기록: 지금 몸무게, 변화 그래프, 날짜별 목록. 이 휴대폰에만 저장해요.
/// 늘고 준 것을 칭찬하거나 나무라지 않고 숫자만 보여 줘요 (목표가 사람마다 달라서).
class WeightScreen extends ConsumerStatefulWidget {
  const WeightScreen({super.key});

  @override
  ConsumerState<WeightScreen> createState() => _WeightScreenState();
}

class _WeightScreenState extends ConsumerState<WeightScreen> {
  _Range _range = _Range.month;

  Future<void> _write([WeightEntry? entry]) async {
    final log = ref.read(weightLogProvider).value ?? const [];
    final r = await showModalBottomSheet<(DateTime, double)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _WeightSheet(
        today: ref.read(clockProvider)(),
        initial: entry,
        last: log.lastOrNull?.kg,
      ),
    );
    if (r == null) return;
    await ref.read(weightLogProvider.notifier).put(r.$2, date: r.$1);
  }

  Future<void> _remove(WeightEntry e) async {
    await ref.read(weightLogProvider.notifier).remove(e.date);
    if (!mounted) return;
    showSnack(
      context,
      '${mdKo(e.date)} 기록을 지웠어요.',
      actionLabel: '되돌리기',
      onAction: () =>
          ref.read(weightLogProvider.notifier).put(e.kg, date: e.date),
    );
  }

  @override
  Widget build(BuildContext context) {
    final log = ref.watch(weightLogProvider);
    final list = log.value ?? const <WeightEntry>[];
    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        title: const Text('몸무게 기록'),
      ),
      body: log.isLoading && !log.hasValue
          ? const Center(child: CircularProgressIndicator())
          : list.isEmpty
          ? EmptyState(
              art: const Mascot(mood: MascotMood.basic, size: 110),
              title: '아직 적은 몸무게가 없어요',
              description: wrapByWords(
                '일주일에 한두 번, 아침에 재서 적으면 변화가 잘 보여요. 이 휴대폰에만 저장하고 서버로 보내지 않아요.',
              ),
            )
          : ListView(
              padding: const EdgeInsets.only(top: 4, bottom: 16),
              children: [
                _chartCard(list),
                _GoalNotice(latest: list.last),
                SectionCard(
                  title: '날짜별 기록',
                  child: Column(
                    children: [
                      for (final e in list.reversed)
                        _EntryRow(
                          entry: e,
                          onTap: () => _write(e),
                          onRemove: () => _remove(e),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    wrapByWords('이 휴대폰에만 저장하고 서버로 보내지 않아요. 앱을 지우면 함께 지워져요.'),
                    textAlign: TextAlign.center,
                    style: TossTextStyle.st12(color: AppColors.hint),
                  ),
                ),
              ],
            ),
      bottomNavigationBar: BottomCta(
        child: FilledButton(
          onPressed: log.hasValue ? _write : null,
          child: const Text('몸무게 적기'),
        ),
      ),
    );
  }

  Widget _chartCard(List<WeightEntry> list) {
    final now = ref.watch(clockProvider)();
    final days = _range.days;
    final shown = days == null
        ? list
        : [
            for (final e in list)
              if (now.difference(e.date).inDays <= days) e,
          ];
    final latest = list.last;
    final diff = shown.length < 2 ? null : latest.kg - shown.first.kg;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${mdKo(latest.date)} 몸무게',
            style: TossTextStyle.st11(color: AppColors.sub),
          ),
          const SizedBox(height: 2),
          Text(
            '${fmtKg(latest.kg)}kg',
            style: TossTextStyle.t2(
              color: AppColors.title,
              weight: TossFontWeight.bold,
            ),
          ),
          if (diff != null) ...[
            const SizedBox(height: 2),
            Text(
              diff.abs() < 0.05
                  ? '${mdKo(shown.first.date)}과 같아요'
                  : '${mdKo(shown.first.date)}보다 '
                        '${fmtKg(diff.abs())}kg ${diff > 0 ? '늘었어요' : '줄었어요'}',
              style: TossTextStyle.st11(color: AppColors.sub),
            ),
          ],
          const SizedBox(height: 16),
          SegmentedButton<_Range>(
            showSelectedIcon: false,
            segments: [
              for (final r in _Range.values)
                ButtonSegment(value: r, label: Text(r.label)),
            ],
            selected: {_range},
            onSelectionChanged: (s) => setState(() => _range = s.first),
          ),
          const SizedBox(height: 16),
          if (shown.length >= 2)
            WeightChart(entries: shown)
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Text(
                list.length < 2 ? '한 번 더 적으면 그래프가 생겨요.' : '이 기간에는 기록이 하나뿐이에요.',
                textAlign: TextAlign.center,
                style: TossTextStyle.st11(color: AppColors.hint),
              ),
            ),
        ],
      ),
    );
  }
}

/// 목표를 계산한 몸무게와 2kg 넘게 달라졌으면 목표를 다시 계산하라고 알려 줘요.
class _GoalNotice extends ConsumerWidget {
  const _GoalNotice({required this.latest});

  final WeightEntry latest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final body = BodyInfo.fromJson(
      ref.watch(localStoreProvider).getJson(Keys.bodyInfo),
    );
    if (body == null || (latest.kg - body.weightKg).abs() < 2) {
      return const SizedBox.shrink();
    }
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            wrapByWords(
              '지금 목표는 ${fmtKg(body.weightKg)}kg일 때 계산했어요. 바뀐 몸무게로 다시 계산해 볼까요?',
            ),
            style: TossTextStyle.t6(color: AppColors.body),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () async {
              await context.push('/goal?edit=1&weight=${latest.kg}');
              ref.invalidate(localStoreProvider);
            },
            child: const Text('목표 다시 계산하기'),
          ),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.onTap,
    required this.onRemove,
  });

  final WeightEntry entry;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final d = entry.date;
    return InkWell(
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${d.month}월 ${d.day}일 ${weekdayKo(d)}요일',
              style: TossTextStyle.t6(color: AppColors.body),
            ),
          ),
          Text(
            '${fmtKg(entry.kg)}kg',
            style: TossTextStyle.t6(
              color: AppColors.title,
              weight: TossFontWeight.semiBold,
            ),
          ),
          IconButton(
            tooltip: '${mdKo(d)} 기록 지우기',
            onPressed: onRemove,
            icon: const Icon(Icons.close, size: 18, color: TossColors.grey400),
          ),
        ],
      ),
    );
  }
}

class _WeightSheet extends StatefulWidget {
  const _WeightSheet({required this.today, this.initial, this.last});

  final DateTime today;
  final WeightEntry? initial;

  /// 지난번 몸무게 (칸에 흐리게 보여 줘요)
  final double? last;

  @override
  State<_WeightSheet> createState() => _WeightSheetState();
}

class _WeightSheetState extends State<_WeightSheet> {
  late DateTime _date = widget.initial?.date ?? widget.today;
  late final _kg = TextEditingController(
    text: widget.initial == null ? '' : fmtKg(widget.initial!.kg),
  );
  String? _error;

  @override
  void dispose() {
    _kg.dispose();
    super.dispose();
  }

  void _save() {
    final kg = double.tryParse(_kg.text.trim());
    if (!validWeight(kg)) {
      setState(() => _error = '30~250kg 사이로 적어 주세요.');
      return;
    }
    Navigator.pop(context, (_date, kg!));
  }

  void _move(int days) => setState(
    () => _date = DateTime(_date.year, _date.month, _date.day + days),
  );

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.isSameDay(_date, widget.today);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        bottomGap(context, 16) + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '몸무게가 얼마예요?',
            style: TossTextStyle.t4(
              color: AppColors.title,
              weight: TossFontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _kg,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d{0,3}\.?\d?')),
            ],
            decoration: InputDecoration(
              labelText: '몸무게',
              hintText: widget.last == null ? null : fmtKg(widget.last!),
              suffixText: 'kg',
              errorText: _error,
            ),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 4),
          if (widget.initial == null)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: '하루 앞으로',
                  onPressed: () => _move(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Text(
                  today
                      ? '오늘 잰 몸무게'
                      : '${mdKo(_date)} ${weekdayKo(_date)}요일에 잰 몸무게',
                  style: TossTextStyle.t6(color: AppColors.body),
                ),
                IconButton(
                  tooltip: '하루 뒤로',
                  onPressed: today ? null : () => _move(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                '${mdKo(_date)} ${weekdayKo(_date)}요일에 잰 몸무게',
                textAlign: TextAlign.center,
                style: TossTextStyle.t6(color: AppColors.body),
              ),
            ),
          const SizedBox(height: 8),
          FilledButton(onPressed: _save, child: const Text('저장하기')),
        ],
      ),
    );
  }
}
