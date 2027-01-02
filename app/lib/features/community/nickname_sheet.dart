import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/api_client.dart';
import '../../core/api/repository.dart';
import '../../core/models/community.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import 'community_state.dart';

const communityRules = [
  '욕설, 비방, 음란한 내용은 올리지 않아요.',
  '굶기나 약처럼 몸을 해칠 수 있는 방법은 올리지 않아요.',
  '광고, 링크, 전화번호는 올리지 않아요.',
  '나와 다른 사람의 이름·주소 같은 개인정보는 적지 않아요.',
  '글은 다른 이용자에게 별명과 함께 보여요.',
  '신고가 쌓인 글은 가려지고, 규칙을 어기면 글을 쓸 수 없게 될 수 있어요.',
];

/// 글이나 댓글을 쓰기 전에 별명이 있는지 봐요. 없으면 정하게 해요. 쓸 수 있으면 true.
Future<bool> ensureNickname(BuildContext context, WidgetRef ref) async {
  final CommunityMember m;
  try {
    m = await ref.read(communityMemberProvider.future);
  } catch (e) {
    if (context.mounted) showError(context, e);
    ref.invalidate(communityMemberProvider);
    return false;
  }
  if (!context.mounted) return false;
  if (m.suspended) {
    showSnack(context, '이용 규칙을 어겨서 글을 쓸 수 없어요.');
    return false;
  }
  if (m.nickname != null) return true;
  return showNickname(context, ref, suggestion: m.suggestion);
}

/// 별명 정하기·바꾸기. 정했으면 true.
Future<bool> showNickname(
  BuildContext context,
  WidgetRef ref, {
  String? current,
  String? suggestion,
}) async {
  final done = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _NicknameSheet(current: current, suggestion: suggestion),
  );
  if (done != true) return false;
  ref.invalidate(communityMemberProvider);
  if (current != null) ref.invalidate(postListProvider);
  return true;
}

class _NicknameSheet extends ConsumerStatefulWidget {
  const _NicknameSheet({this.current, this.suggestion});

  final String? current;
  final String? suggestion;

  @override
  ConsumerState<_NicknameSheet> createState() => _NicknameSheetState();
}

class _NicknameSheetState extends ConsumerState<_NicknameSheet> {
  late final _name = TextEditingController(
    text: widget.current ?? widget.suggestion ?? '',
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(repositoryProvider).setNickname(_name.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = toApiException(e).message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.current == null;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              wrapByWords(first ? '이야기에서 쓸 별명을 정해 주세요' : '별명 바꾸기'),
              style: TossTextStyle.t4(
                color: AppColors.title,
                weight: TossFontWeight.bold,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _name,
              enabled: !_busy,
              maxLength: 10,
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                hintText: '한글, 영어, 숫자 2~10글자',
                errorText: _error,
                errorMaxLines: 2,
              ),
            ),
            if (first) ...[
              const SizedBox(height: 8),
              Text(
                '이것만 지켜 주세요',
                style: TossTextStyle.t6(
                  color: AppColors.title,
                  weight: TossFontWeight.semiBold,
                ),
              ),
              const SizedBox(height: 8),
              const _RuleLines(),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy || _name.text.trim().length < 2 ? null : _save,
              child: Text(first ? '규칙에 동의하고 시작하기' : '바꾸기'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RuleLines extends StatelessWidget {
  const _RuleLines();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final r in communityRules)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 3),
                child: Icon(Icons.check, size: 16, color: AppColors.primary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  wrapByWords(r),
                  style: TossTextStyle.st11(color: AppColors.body),
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

Future<void> showRules(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '이용 규칙',
            style: TossTextStyle.t4(
              color: AppColors.title,
              weight: TossFontWeight.bold,
            ),
          ),
          const SizedBox(height: 14),
          const _RuleLines(),
        ],
      ),
    ),
  ),
);
