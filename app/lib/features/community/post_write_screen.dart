import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/models/community.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import 'community_state.dart';
import 'post_actions.dart';

/// 글쓰기와 고치기. 올린 글을 돌려주며 닫혀요.
class PostWriteScreen extends ConsumerStatefulWidget {
  const PostWriteScreen({super.key, this.kind, this.edit});

  /// 처음 고른 종류 (목록에서 보던 분류)
  final PostKind? kind;

  /// 고칠 글
  final Post? edit;

  @override
  ConsumerState<PostWriteScreen> createState() => _PostWriteScreenState();
}

class _PostWriteScreenState extends ConsumerState<PostWriteScreen> {
  late PostKind _kind = widget.edit?.kind ?? widget.kind ?? PostKind.talk;
  late String? _sido = widget.edit?.sido ?? ref.read(postFilterProvider).sido;
  late final _title = TextEditingController(text: widget.edit?.title);
  late final _body = TextEditingController(text: widget.edit?.body);
  late final _area = TextEditingController(text: widget.edit?.area);
  late final _menu = TextEditingController(text: widget.edit?.menu);
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_title, _body, _area, _menu]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _place => _kind == PostKind.place;

  bool get _ready =>
      _title.text.trim().isNotEmpty &&
      _body.text.trim().isNotEmpty &&
      (!_place || _sido != null);

  bool get _written =>
      [_title, _body, _area, _menu].any((c) => c.text.trim().isNotEmpty);

  Future<void> _send() async {
    setState(() => _busy = true);
    final draft = PostDraft(
      kind: _kind,
      title: _title.text.trim(),
      body: _body.text.trim(),
      sido: _sido,
      area: _area.text.trim(),
      menu: _menu.text.trim(),
    );
    try {
      final repo = ref.read(repositoryProvider);
      final made = widget.edit == null
          ? await repo.writePost(draft)
          : await repo.editPost(widget.edit!.id, draft);
      if (mounted) context.pop(made);
    } catch (e) {
      // 적은 글은 그대로 두고 고쳐서 다시 올릴 수 있게 해요
      if (!mounted) return;
      setState(() => _busy = false);
      showError(context, e);
    }
  }

  Future<void> _pickSido() async {
    final sidos = ref.read(communityMemberProvider).value?.sidos ?? const [];
    final s = await pickSido(context, sidos, _sido);
    if (s != null && mounted) setState(() => _sido = s);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(communityMemberProvider); // 지역 목록을 받아 둬요
    final label = TossTextStyle.st11(
      color: AppColors.sub,
      weight: TossFontWeight.semiBold,
    );
    Widget field(
      String name,
      TextEditingController c,
      int max, {
      String? hint,
      int lines = 1,
    }) => Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(name, style: label),
          const SizedBox(height: 6),
          TextField(
            controller: c,
            enabled: !_busy,
            maxLength: max,
            minLines: lines,
            maxLines: lines == 1 ? 1 : 14,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: hint,
              hintMaxLines: 3,
              counterText: lines == 1 ? '' : null,
            ),
          ),
        ],
      ),
    );
    return PopScope(
      canPop: _busy || widget.edit != null || !_written,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await confirmDo(
          context,
          title: '쓰던 글을 버릴까요?',
          yes: '버리기',
          danger: true,
        );
        if (leave && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(widget.edit == null ? '글쓰기' : '글 고치기')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final k in PostKind.values)
                  PickChip(
                    label: k.label,
                    on: k == _kind,
                    onTap: _busy ? null : () => setState(() => _kind = k),
                  ),
              ],
            ),
            if (_place) ...[
              field('가게 이름', _title, 40),
              const SizedBox(height: 16),
              Text('지역', style: label),
              const SizedBox(height: 6),
              OutlinedButton(
                onPressed: _busy ? null : _pickSido,
                child: Text(_sido ?? '지역 고르기'),
              ),
              field('동네 (안 적어도 돼요)', _area, 20, hint: '예: 망원동, 분당 정자동'),
              field('추천 메뉴 (안 적어도 돼요)', _menu, 30, hint: '예: 제육 정식'),
            ] else
              field('제목', _title, 40),
            field('내용', _body, 1000, hint: wrapByWords(_kind.hint), lines: 7),
            const SizedBox(height: 8),
            Text(
              wrapByWords('글은 다른 이용자에게 별명과 함께 보여요. 전화번호와 링크는 올릴 수 없어요.'),
              style: TossTextStyle.st12(color: AppColors.hint),
            ),
          ],
        ),
        bottomNavigationBar: BottomCta(
          child: FilledButton(
            onPressed: _busy || !_ready ? null : _send,
            child: Text(
              _busy
                  ? '올리는 중'
                  : widget.edit == null
                  ? '올리기'
                  : '고치기',
            ),
          ),
        ),
      ),
    );
  }
}
