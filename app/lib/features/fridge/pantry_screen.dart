import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../shopping/shopping_screen.dart';

/// 진열대 코드 → 기본 재료 묶음 이름
const _groupNames = {'grain': '밥·곡류', 'sauce': '장·소스', 'seasoning': '양념·기름'};

/// 기본 재료 바꾸기: 칩을 켜면 장보기에서 빼요. 목록에 없는 재료는 찾아 넣어요.
class PantryScreen extends ConsumerStatefulWidget {
  const PantryScreen({super.key});

  @override
  ConsumerState<PantryScreen> createState() => _PantryScreenState();
}

class _PantryScreenState extends ConsumerState<PantryScreen> {
  List<PantryFood>? _foods;
  final Set<int> _on = {};
  final List<PantryFood> _added = [];
  List<FoodRef> _results = [];
  Timer? _debounce;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final foods = await ref.read(repositoryProvider).pantry();
      if (!mounted) return;
      setState(() {
        _foods = [
          for (final f in foods)
            if (f.isDefault) f,
        ];
        _added
          ..clear()
          ..addAll([
            for (final f in foods)
              if (!f.isDefault) f,
          ]);
        _on
          ..clear()
          ..addAll([
            for (final f in foods)
              if (f.on) f.id,
          ]);
      });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _search(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      if (q.trim().isEmpty) {
        setState(() => _results = []);
        return;
      }
      try {
        final r = await ref.read(repositoryProvider).searchFoods(q.trim());
        if (mounted) setState(() => _results = r.take(6).toList());
      } catch (_) {}
    });
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await ref.read(repositoryProvider).savePantry(_on.toList());
      ref.invalidate(shoppingProvider);
      if (mounted) {
        showSnack(context, '기본 재료를 바꿨어요. 장보기에 반영했어요.');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Widget _chip(PantryFood f) => FilterChip(
    label: Text(f.name),
    selected: _on.contains(f.id),
    showCheckmark: false,
    onSelected: (v) => setState(() => v ? _on.add(f.id) : _on.remove(f.id)),
  );

  @override
  Widget build(BuildContext context) {
    final foods = _foods;
    final groups = <String, List<PantryFood>>{};
    for (final f in foods ?? const <PantryFood>[]) {
      groups
          .putIfAbsent(_groupNames[f.aisleCode] ?? '그 밖의 재료', () => [])
          .add(f);
    }
    final known = {
      for (final f in foods ?? const <PantryFood>[]) f.id,
      for (final f in _added) f.id,
    };
    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        title: const Text('기본 재료 바꾸기'),
      ),
      body: foods == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                PageTitle(
                  '집에 늘 있는 재료를 골라 주세요',
                  description: wrapByWords('켠 재료는 장보기에서 빼요. 떨어지면 끄면 다시 사게 돼요.'),
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                ),
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        decoration: const InputDecoration(
                          hintText: '목록에 없는 재료 찾기',
                          prefixIcon: Icon(Icons.search),
                        ),
                        onChanged: _search,
                      ),
                      for (final r in _results)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(r.name),
                          trailing: known.contains(r.id)
                              ? Text(
                                  '목록에 있어요',
                                  style: TossTextStyle.st12(
                                    color: AppColors.hint,
                                  ),
                                )
                              : TextButton(
                                  onPressed: () => setState(() {
                                    _added.add(
                                      PantryFood(
                                        id: r.id,
                                        name: r.name,
                                        aisleCode: '',
                                        on: true,
                                        isDefault: false,
                                      ),
                                    );
                                    _on.add(r.id);
                                  }),
                                  child: const Text('+ 넣기'),
                                ),
                        ),
                    ],
                  ),
                ),
                for (final e in groups.entries)
                  SectionCard(
                    title: e.key,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [for (final f in e.value) _chip(f)],
                    ),
                  ),
                if (_added.isNotEmpty)
                  SectionCard(
                    title: '직접 찾아 넣은 재료',
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [for (final f in _added) _chip(f)],
                    ),
                  ),
              ],
            ),
      bottomNavigationBar: BottomCta(
        child: FilledButton(
          onPressed: _busy || foods == null ? null : _save,
          child: const Text('저장하기'),
        ),
      ),
    );
  }
}
