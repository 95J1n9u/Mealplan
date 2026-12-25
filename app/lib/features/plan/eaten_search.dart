import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import 'recent_meals.dart';

/// 먹은 메뉴 검색 시트: 편의점·가공식품 / 식당·배달 / 집밥 메뉴를 같이 찾아요
class EatenSearchSheet extends ConsumerStatefulWidget {
  const EatenSearchSheet({super.key, this.photo, this.label});

  /// 지금 적는 끼니 이름 (있으면 찾기 전에 최근 먹은 메뉴를 보여 줘요)
  final String? label;

  /// 사진으로 찾은 후보 (있으면 검색 전에 보여 줘요)
  final PhotoResult? photo;

  @override
  ConsumerState<EatenSearchSheet> createState() => _EatenSearchSheetState();
}

/// 찾을 말: 앞뒤 빈칸과 아직 다 안 친 낱자(감ㅈ → 감)를 빼요
String searchTerm(String q) =>
    q.trim().replaceFirst(RegExp(r'[\u3131-\u318E]+$'), '').trim();

/// 검색 결과 무리 순서: 이름이 꼭 같은 메뉴가 든 무리 먼저, 그다음 집밥·식당·가공식품.
/// (감자조림을 찾으면 집밥 감자조림이, 콜라를 찾으면 제품 콜라가 맨 위예요)
List<String> eatenGroupOrder(List<EatenOption> results, String term) {
  String norm(String s) => s.replaceAll(' ', '').toLowerCase();
  final exact = {
    for (final r in results)
      if (norm(r.name) == norm(term)) r.group,
  };
  return [
    ...eatenGroupNames.keys.where(exact.contains),
    ...eatenGroupNames.keys.where((g) => !exact.contains(g)),
  ];
}

class _EatenSearchSheetState extends ConsumerState<EatenSearchSheet> {
  late List<EatenOption> _results = widget.photo?.options ?? [];
  Timer? _debounce;
  late bool _searched = widget.photo != null;

  /// 마지막으로 찾은(찾는 중인) 말과 차례. 늦게 온 앞 글자의 답이 새 답을 덮지 않게 세요.
  String _asked = '';
  int _seq = 0;
  bool _loading = false;

  void _search(String q, {bool now = false}) {
    _debounce?.cancel();
    final term = searchTerm(q);
    if (term.isEmpty) {
      if (q.trim().isNotEmpty) return; // 첫 낱자(ㄱ)만 친 상태
      // 다 지우면 다시 최근 먹은 메뉴(사진이면 사진에서 찾은 후보)를 보여 줘요
      setState(() {
        _seq++;
        _asked = '';
        _loading = false;
        _results = widget.photo?.options ?? [];
        _searched = widget.photo != null;
      });
      return;
    }
    if (term == _asked) return;
    _debounce = Timer(Duration(milliseconds: now ? 0 : 200), () => _run(term));
  }

  Future<void> _run(String term) async {
    final seq = ++_seq;
    setState(() {
      _asked = term;
      _loading = true;
    });
    try {
      final r = await ref.read(repositoryProvider).searchEaten(term);
      if (!mounted || seq != _seq) return;
      setState(() {
        _results = r;
        _searched = true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _asked = '';
        _loading = false;
      });
      showError(context, e);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<EatenOption>>{};
    if (widget.label case final label? when !_searched) {
      final recent = ref.watch(recentMealsProvider(label)).value ?? const [];
      final options = <String, EatenOption>{
        for (final m in recent)
          for (final i in m.items) i.toOption().key: i.toOption(),
      };
      if (options.isNotEmpty) {
        groups['recent'] = options.values.take(10).toList();
      }
    }
    for (final g in eatenGroupOrder(_results, _asked)) {
      final list = [
        for (final r in _results)
          if (r.group == g) r,
      ];
      if (list.isNotEmpty) groups[g] = list;
    }
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          children: [
            if (widget.photo case final p?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  p.names.isEmpty
                      ? '사진에서 음식을 못 찾았어요. 이름으로 찾아 주세요.'
                      : '사진에서 찾았어요: ${p.names.join(', ')}',
                  style: TossTextStyle.st11(color: AppColors.sub),
                ),
              ),
            TextField(
              autofocus: widget.photo == null,
              decoration: const InputDecoration(
                hintText: '먹은 메뉴 (예: 김밥, 닭가슴살 도시락)',
                prefixIcon: Icon(Icons.search),
              ),
              textInputAction: TextInputAction.search,
              onChanged: _search,
              onSubmitted: (q) => _search(q, now: true),
            ),
            SizedBox(
              height: 8,
              child: _loading
                  ? const Align(
                      alignment: Alignment.bottomCenter,
                      child: LinearProgressIndicator(minHeight: 2),
                    )
                  : null,
            ),
            Expanded(
              child: ListView(
                children: [
                  if (_searched && _results.isEmpty && !_loading)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        '찾는 메뉴가 없어요. 아래 "직접 입력"으로 적어 주세요.',
                        textAlign: TextAlign.center,
                        style: TossTextStyle.st11(color: AppColors.hint),
                      ),
                    ),
                  for (final e in groups.entries) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                      child: Text(
                        eatenGroupNames[e.key] ?? '최근 먹은 것',
                        style: TossTextStyle.st11(
                          color: AppColors.sub,
                          weight: TossFontWeight.semiBold,
                        ),
                      ),
                    ),
                    for (final o in e.value)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                        ),
                        title: Text(o.name),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: MacroLine(o.perServing),
                        ),
                        trailing: o.maker == null
                            ? null
                            : ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 96),
                                child: Text(
                                  o.maker!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TossTextStyle.st12(
                                    color: AppColors.hint,
                                  ),
                                ),
                              ),
                        onTap: () => Navigator.pop(context, o),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
