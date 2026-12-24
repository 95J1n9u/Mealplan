import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/auth/session.dart';
import '../../core/models/models.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';

/// 입맛 고르기 2단계. 가입할 때(first=true)와 설정에서 다시 고를 때 같이 써요.
/// 1단계 골고루 섞은 메뉴 → 2단계 닮은 메뉴와 가려내는 메뉴 → 저장하고 반영했다고 알려 줘요.
/// AI를 쓰지 않고 서버가 메뉴 특징으로 계산해요.
class TasteScreen extends ConsumerStatefulWidget {
  const TasteScreen({super.key, this.first = false});

  final bool first;

  @override
  ConsumerState<TasteScreen> createState() => _TasteScreenState();
}

/// 메뉴 하나에 대한 대답. 누를 때마다 좋아요 → 별로예요 → 안 고름 순서로 바뀌어요.
enum TasteVote { none, like, dislike }

TasteVote nextVote(TasteVote v) => switch (v) {
  TasteVote.none => TasteVote.like,
  TasteVote.like => TasteVote.dislike,
  TasteVote.dislike => TasteVote.none,
};

/// 1단계에서 다음으로 가려면 좋아요가 이만큼 있어야 해요.
const minLikes = 2;

class _TasteScreenState extends ConsumerState<TasteScreen> {
  int _step = 0;
  List<TasteDish>? _round1;
  List<TasteDish>? _round2;
  final Map<int, TasteVote> _votes = {};
  Object? _error;
  bool _busy = false;

  Repository get _repo => ref.read(repositoryProvider);

  @override
  void initState() {
    super.initState();
    _loadRound1();
  }

  List<int> _ids(TasteVote v) => [
    for (final e in _votes.entries)
      if (e.value == v) e.key,
  ];

  int get _likes => _ids(TasteVote.like).length;

  Future<void> _run(Future<void> Function() job) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await job();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadRound1() => _run(() async {
    final r = await _repo.tasteRound1();
    if (mounted) setState(() => _round1 = r);
  });

  Future<void> _toRound2() => _run(() async {
    final r = await _repo.tasteRound2(
      liked: _ids(TasteVote.like),
      disliked: _ids(TasteVote.dislike),
      shown: [for (final d in _round1 ?? <TasteDish>[]) d.id],
    );
    if (mounted) {
      setState(() {
        _round2 = r;
        _step = 1;
      });
    }
  });

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final saved = await _repo.saveTaste(
        liked: _ids(TasteVote.like),
        disliked: _ids(TasteVote.dislike),
      );
      if (!mounted) return;
      await _leave(saved: saved);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leave({TasteSummary? saved}) async {
    if (saved != null) showSnack(context, savedMessage(saved));
    if (widget.first) {
      await ref
          .read(sessionProvider.notifier)
          .tasteDone(skipped: saved == null);
      if (mounted) context.go('/plan');
    } else {
      context.pop();
    }
  }

  void _back() {
    if (_step == 0) {
      _leave();
    } else {
      setState(() {
        _step -= 1;
        _error = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 0 && !widget.first,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step > 0) _back();
      },
      child: Scaffold(
        backgroundColor: AppColors.page,
        appBar: AppBar(
          backgroundColor: AppColors.page,
          automaticallyImplyLeading: false,
          leading: _step > 0 || !widget.first
              ? IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _busy ? null : _back,
                )
              : null,
          title: Text('입맛 고르기 ${_step + 1}/2'),
          actions: [
            if (widget.first)
              TextButton(
                onPressed: _busy ? null : () => _leave(),
                child: const Text('건너뛰기'),
              ),
          ],
        ),
        body: _body(),
        bottomNavigationBar: _cta(),
      ),
    );
  }

  Widget _body() {
    final error = _error;
    if (error != null) {
      return ErrorView(
        error: error,
        onRetry: _step == 0 && _round1 == null ? _loadRound1 : null,
      );
    }
    switch (_step) {
      case 0:
        final r = _round1;
        if (r == null) return const Center(child: CircularProgressIndicator());
        return _grid(
          r,
          title: '끌리는 메뉴를 골라 주세요',
          description:
              '한 번 누르면 좋아요, 두 번 누르면 별로예요. '
              '좋아하는 메뉴를 $minLikes개 이상 골라 주세요.',
        );
      default:
        return _grid(
          _round2 ?? const [],
          title: '이런 메뉴는 어때요?',
          description: '비슷한 메뉴와 새로운 메뉴를 섞었어요. 모르면 그냥 넘어가도 돼요.',
        );
    }
  }

  Widget _grid(
    List<TasteDish> dishes, {
    required String title,
    required String description,
  }) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        PageTitle(
          title,
          description: description,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in dishes)
                FractionallySizedBox(
                  widthFactor: 0.485,
                  child: TasteCard(
                    dish: d,
                    vote: _votes[d.id] ?? TasteVote.none,
                    onTap: () => setState(
                      () => _votes[d.id] = nextVote(
                        _votes[d.id] ?? TasteVote.none,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _chips(String label, List<String> items, Color bg, Color fg) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TossTextStyle.st11(color: AppColors.sub)),
        const SizedBox(height: 6),
        if (items.isEmpty)
          Text(
            '아직 뚜렷한 게 없어요. 식단을 쓰면서 알아갈게요.',
            style: TossTextStyle.st11(color: AppColors.hint),
          )
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in items)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    t,
                    style: TossTextStyle.st11(
                      color: fg,
                      weight: TossFontWeight.semiBold,
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget? _cta() {
    if (_error != null && _step == 0 && _round1 == null) return null;
    final (label, onPressed) = switch (_step) {
      0 => (
        _likes < minLikes ? '좋아하는 메뉴를 $minLikes개 이상 골라 주세요' : '다음',
        _likes < minLikes || _round1 == null ? null : _toRound2,
      ),
      _ => ('다 골랐어요', _save),
    };
    return BottomCta(
      child: FilledButton(
        onPressed: _busy ? null : onPressed,
        child: _busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(label),
      ),
    );
  }
}

const _roleNames = {
  'main': '주반찬',
  'side': '반찬',
  'soup': '국·찌개',
  'one_dish': '한 그릇',
  'snack': '간식',
  'staple': '밥',
};

/// 메뉴 카드. 좋아요는 파란 테두리, 별로예요는 흐리게 보여요.
class TasteCard extends StatelessWidget {
  const TasteCard({
    super.key,
    required this.dish,
    required this.vote,
    required this.onTap,
  });

  final TasteDish dish;
  final TasteVote vote;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final liked = vote == TasteVote.like;
    final disliked = vote == TasteVote.dislike;
    return Semantics(
      button: true,
      label:
          '${dish.name}, ${liked
              ? '좋아요'
              : disliked
              ? '별로예요'
              : '안 고름'}',
      child: Material(
        color: liked ? AppColors.primaryWeak : AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 108,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: liked ? AppColors.primary : Colors.transparent,
                width: 1.5,
              ),
            ),
            child: Opacity(
              opacity: disliked ? 0.45 : 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        _roleNames[dish.slotRole] ?? '',
                        style: TossTextStyle.st13(color: AppColors.hint),
                      ),
                      const Spacer(),
                      if (liked)
                        const Icon(
                          Icons.thumb_up_alt,
                          size: 18,
                          color: AppColors.primary,
                        ),
                      if (disliked)
                        const Icon(
                          Icons.thumb_down_alt,
                          size: 18,
                          color: AppColors.sub,
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Text(
                      dish.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TossTextStyle.t6(
                        color: AppColors.title,
                        weight: TossFontWeight.bold,
                      ),
                    ),
                  ),
                  if (dish.hint.isNotEmpty)
                    Text(
                      dish.hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TossTextStyle.st13(color: AppColors.sub),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 저장한 뒤 알림 문구: 좋아하는 특징을 몇 개 보여 줘요.
String savedMessage(TasteSummary t) {
  final likes = t.likes.take(3).join(', ');
  return likes.isEmpty
      ? '입맛을 반영했어요. 다음 식단부터 적용돼요.'
      : '입맛을 반영했어요. 다음 식단부터 $likes처럼 좋아하는 메뉴를 더 자주 넣을게요.';
}
