import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/ui/widgets.dart';
import 'plan_state.dart';

/// 7. 메뉴 바꾸기 시트: 후보 3개와 바꾼 뒤 하루 합계, 요청 메모(선택)
class SwapSheet extends ConsumerStatefulWidget {
  const SwapSheet({
    super.key,
    required this.planId,
    required this.meal,
    required this.item,
  });

  final String planId;
  final Meal meal;
  final PlanItem item;

  @override
  ConsumerState<SwapSheet> createState() => _SwapSheetState();
}

class _SwapSheetState extends ConsumerState<SwapSheet> {
  final _note = TextEditingController();
  List<Alternative>? _alts;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load({String? note}) async {
    setState(() {
      _alts = null;
      _error = null;
    });
    try {
      final alts = await ref
          .read(repositoryProvider)
          .alternatives(
            widget.planId,
            widget.meal.id,
            widget.item.id,
            note: note,
          );
      if (mounted) setState(() => _alts = alts);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
      _maybeUpgrade(e);
    }
  }

  /// 바꾸기 횟수를 다 썼으면 시트를 닫고 안내 문구를 돌려줘요 (상세 화면이 구독 안내를 띄움).
  void _maybeUpgrade(Object e) {
    final api = toApiException(e);
    if (api.code == 'limit_reached' || api.code == 'premium_required') {
      Navigator.pop(context, api.message);
    }
  }

  Future<void> _swap(Alternative a) async {
    setState(() => _busy = true);
    try {
      final day = await ref
          .read(repositoryProvider)
          .swap(widget.planId, widget.meal.id, widget.item.id, a.dish.id);
      ref.read(currentPlanProvider.notifier).replaceDay(day);
      if (!mounted) return;
      Navigator.pop(context);
      showSnack(context, '${widget.item.name} → ${a.dish.name}(으)로 바꿨어요.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showError(context, e);
      _maybeUpgrade(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final alts = _alts;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${widget.item.name} 바꾸기',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          const Text(
            '바꾸면 하루 합계가 목표에 맞게 양이 다시 맞춰져요.',
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 12),
          if (_error != null)
            SizedBox(
              height: 160,
              child: ErrorView(error: _error!, onRetry: _load),
            )
          else if (alts == null)
            const SizedBox(
              height: 160,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (alts.isEmpty)
            const SizedBox(
              height: 120,
              child: Center(child: Text('바꿀 수 있는 메뉴가 없어요.')),
            )
          else
            for (final a in alts)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: _busy ? null : () => _swap(a),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  a.dish.name,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (a.dish.servingG != null)
                                Text(
                                  '${fmt(a.dish.servingG! * a.portion)}g',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '바꾼 뒤 하루: ${fmt(a.dayTotals.kcal)}kcal · '
                            '단 ${fmt(a.dayTotals.proteinG)} · '
                            '탄 ${fmt(a.dayTotals.carbG)} · '
                            '지 ${fmt(a.dayTotals.fatG)}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (!a.withinTolerance)
                            const Text(
                              '목표와 조금 차이가 나요',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFFC26A1B),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _note,
                  maxLength: 100,
                  decoration: const InputDecoration(
                    hintText: '원하는 메뉴 (예: 매콤한 거, 생선 말고)',
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                style: FilledButton.styleFrom(minimumSize: const Size(72, 44)),
                onPressed: _busy || alts == null
                    ? null
                    : () => _load(note: _note.text),
                child: const Text('다시 찾기'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
