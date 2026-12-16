import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../animations/toss_duration.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';
import 'toss_checkbox.dart';

/// 약관 항목
class TossAgreementItem {
  const TossAgreementItem({
    required this.id,
    required this.title,
    this.description,
    this.isRequired = false,
    this.detailUrl,
    this.children,
  });

  /// 고유 ID
  final String id;

  /// 제목
  final String title;

  /// 설명
  final String? description;

  /// 필수 여부
  final bool isRequired;

  /// 상세 페이지 URL
  final String? detailUrl;

  /// 하위 약관 항목
  final List<TossAgreementItem>? children;
}

/// 토스 스타일 약관 동의
///
/// 약관 동의 UI를 제공하는 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossAgreement(
///   items: [
///     TossAgreementItem(
///       id: 'terms',
///       title: '서비스 이용약관',
///       isRequired: true,
///     ),
///     TossAgreementItem(
///       id: 'privacy',
///       title: '개인정보 처리방침',
///       isRequired: true,
///     ),
///     TossAgreementItem(
///       id: 'marketing',
///       title: '마케팅 정보 수신',
///       isRequired: false,
///     ),
///   ],
///   onChanged: (agreedIds) => print(agreedIds),
/// )
/// ```
class TossAgreement extends StatefulWidget {
  const TossAgreement({
    super.key,
    required this.items,
    this.onChanged,
    this.initialAgreedIds = const [],
    this.showAllAgree = true,
    this.allAgreeLabel = '전체 동의',
    this.onDetailTap,
  });

  /// 약관 항목 목록
  final List<TossAgreementItem> items;

  /// 동의 상태 변경 콜백
  final ValueChanged<Set<String>>? onChanged;

  /// 초기 동의된 항목 ID
  final List<String> initialAgreedIds;

  /// 전체 동의 표시 여부
  final bool showAllAgree;

  /// 전체 동의 라벨
  final String allAgreeLabel;

  /// 상세 보기 탭 콜백
  final void Function(TossAgreementItem item)? onDetailTap;

  @override
  State<TossAgreement> createState() => _TossAgreementState();
}

class _TossAgreementState extends State<TossAgreement> {
  late Set<String> _agreedIds;

  @override
  void initState() {
    super.initState();
    _agreedIds = Set.from(widget.initialAgreedIds);
  }

  List<String> get _allItemIds {
    List<String> ids = [];
    for (final item in widget.items) {
      ids.add(item.id);
      if (item.children != null) {
        ids.addAll(item.children!.map((e) => e.id));
      }
    }
    return ids;
  }

  bool get _isAllAgreed => _allItemIds.every((id) => _agreedIds.contains(id));

  void _toggleItem(String id, bool value) {
    setState(() {
      if (value) {
        _agreedIds.add(id);
      } else {
        _agreedIds.remove(id);
      }
    });
    widget.onChanged?.call(_agreedIds);
  }

  void _toggleAll(bool value) {
    setState(() {
      if (value) {
        _agreedIds.addAll(_allItemIds);
      } else {
        _agreedIds.clear();
      }
    });
    widget.onChanged?.call(_agreedIds);
  }

  void _toggleParent(TossAgreementItem item, bool value) {
    setState(() {
      if (value) {
        _agreedIds.add(item.id);
        if (item.children != null) {
          _agreedIds.addAll(item.children!.map((e) => e.id));
        }
      } else {
        _agreedIds.remove(item.id);
        if (item.children != null) {
          for (final child in item.children!) {
            _agreedIds.remove(child.id);
          }
        }
      }
    });
    widget.onChanged?.call(_agreedIds);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 전체 동의
        if (widget.showAllAgree) ...[
          Container(
            padding: const EdgeInsets.all(TossSpacing.md),
            decoration: BoxDecoration(
              color: colors.grey50,
              borderRadius: TossRadius.borderMd,
            ),
            child: Row(
              children: [
                TossCheckbox(
                  value: _isAllAgreed,
                  onChanged: (value) => _toggleAll(value),
                ),
                const SizedBox(width: TossSpacing.sm),
                Expanded(
                  child: Text(
                    widget.allAgreeLabel,
                    style: TossTextStyle.body(
                      color: colors.grey900,
                      weight: TossFontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: TossSpacing.md),
        ],

        // 개별 약관
        ...widget.items.map((item) => _buildItem(context, item)),
      ],
    );
  }

  Widget _buildItem(BuildContext context, TossAgreementItem item) {
    final colors = context.tossColors;
    final hasChildren = item.children != null && item.children!.isNotEmpty;
    final isAgreed = _agreedIds.contains(item.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: TossSpacing.sm),
          child: Row(
            children: [
              TossCheckbox(
                value: hasChildren
                    ? item.children!.every((c) => _agreedIds.contains(c.id))
                    : isAgreed,
                onChanged: (value) {
                  if (hasChildren) {
                    _toggleParent(item, value);
                  } else {
                    _toggleItem(item.id, value);
                  }
                },
              ),
              const SizedBox(width: TossSpacing.sm),
              Expanded(
                child: Row(
                  children: [
                    if (item.isRequired)
                      Text(
                        '[필수] ',
                        style: TossTextStyle.body(
                          color: colors.primary,
                          weight: TossFontWeight.medium,
                        ),
                      )
                    else
                      Text(
                        '[선택] ',
                        style: TossTextStyle.body(
                          color: colors.grey500,
                          weight: TossFontWeight.medium,
                        ),
                      ),
                    Expanded(
                      child: Text(
                        item.title,
                        style: TossTextStyle.body(color: colors.grey900),
                      ),
                    ),
                  ],
                ),
              ),
              if (item.detailUrl != null || widget.onDetailTap != null)
                GestureDetector(
                  onTap: () => widget.onDetailTap?.call(item),
                  child: Icon(
                    Icons.chevron_right,
                    color: colors.grey400,
                    size: 20,
                  ),
                ),
            ],
          ),
        ),

        // 설명
        if (item.description != null)
          Padding(
            padding: const EdgeInsets.only(
              left: 32,
              bottom: TossSpacing.sm,
            ),
            child: Text(
              item.description!,
              style: TossTextStyle.caption(color: colors.grey500),
            ),
          ),

        // 하위 항목
        if (hasChildren)
          Padding(
            padding: const EdgeInsets.only(left: TossSpacing.lg),
            child: Column(
              children: item.children!.map((child) => _buildItem(context, child)).toList(),
            ),
          ),
      ],
    );
  }
}

/// 약관 동의 컨트롤러
class TossAgreementController extends ChangeNotifier {
  TossAgreementController({
    List<String>? initialAgreedIds,
  }) : _agreedIds = Set.from(initialAgreedIds ?? []);

  final Set<String> _agreedIds;

  Set<String> get agreedIds => Set.from(_agreedIds);

  bool isAgreed(String id) => _agreedIds.contains(id);

  void agree(String id) {
    _agreedIds.add(id);
    notifyListeners();
  }

  void disagree(String id) {
    _agreedIds.remove(id);
    notifyListeners();
  }

  void toggle(String id) {
    if (_agreedIds.contains(id)) {
      _agreedIds.remove(id);
    } else {
      _agreedIds.add(id);
    }
    notifyListeners();
  }

  void agreeAll(List<String> ids) {
    _agreedIds.addAll(ids);
    notifyListeners();
  }

  void disagreeAll() {
    _agreedIds.clear();
    notifyListeners();
  }

  bool areAllRequiredAgreed(List<TossAgreementItem> items) {
    for (final item in items) {
      if (item.isRequired && !_agreedIds.contains(item.id)) {
        return false;
      }
      if (item.children != null) {
        for (final child in item.children!) {
          if (child.isRequired && !_agreedIds.contains(child.id)) {
            return false;
          }
        }
      }
    }
    return true;
  }
}

/// 간단한 약관 동의 체크박스
class TossAgreementCheckbox extends StatelessWidget {
  const TossAgreementCheckbox({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.isRequired = false,
    this.onDetailTap,
  });

  /// 제목
  final String title;

  /// 동의 여부
  final bool value;

  /// 변경 콜백
  final ValueChanged<bool> onChanged;

  /// 필수 여부
  final bool isRequired;

  /// 상세 보기 탭 콜백
  final VoidCallback? onDetailTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Row(
      children: [
        TossCheckbox(
          value: value,
          onChanged: (v) => onChanged(v),
        ),
        const SizedBox(width: TossSpacing.sm),
        Expanded(
          child: GestureDetector(
            onTap: () => onChanged(!value),
            child: Row(
              children: [
                if (isRequired)
                  Text(
                    '[필수] ',
                    style: TossTextStyle.body(
                      color: colors.primary,
                      weight: TossFontWeight.medium,
                    ),
                  ),
                Expanded(
                  child: Text(
                    title,
                    style: TossTextStyle.body(color: colors.grey900),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (onDetailTap != null)
          GestureDetector(
            onTap: onDetailTap,
            child: Text(
              '보기',
              style: TossTextStyle.caption(
                color: colors.grey500,
              ).copyWith(decoration: TextDecoration.underline),
            ),
          ),
      ],
    );
  }
}

/// 약관 상세 뷰어
class TossAgreementViewer extends StatelessWidget {
  const TossAgreementViewer({
    super.key,
    required this.title,
    required this.content,
    this.onAgree,
    this.agreeLabel = '동의합니다',
  });

  /// 제목
  final String title;

  /// 내용
  final String content;

  /// 동의 콜백
  final VoidCallback? onAgree;

  /// 동의 버튼 라벨
  final String agreeLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 제목
        Text(
          title,
          style: TossTextStyle.t3(
            color: colors.grey900,
            weight: TossFontWeight.bold,
          ),
        ),
        const SizedBox(height: TossSpacing.md),

        // 내용
        Expanded(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(TossSpacing.md),
            decoration: BoxDecoration(
              color: colors.grey50,
              borderRadius: TossRadius.borderMd,
              border: Border.all(color: colors.grey200),
            ),
            child: SingleChildScrollView(
              child: Text(
                content,
                style: TossTextStyle.body(color: colors.grey700),
              ),
            ),
          ),
        ),

        // 동의 버튼
        if (onAgree != null) ...[
          const SizedBox(height: TossSpacing.md),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: onAgree,
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: TossSpacing.md),
                shape: RoundedRectangleBorder(
                  borderRadius: TossRadius.borderMd,
                ),
              ),
              child: Text(agreeLabel),
            ),
          ),
        ],
      ],
    );
  }
}

/// 마케팅 동의
class TossMarketingAgreement extends StatelessWidget {
  const TossMarketingAgreement({
    super.key,
    required this.value,
    required this.onChanged,
    this.title = '마케팅 정보 수신 동의',
    this.description,
    this.channels = const ['SMS', '이메일', '푸시 알림'],
  });

  /// 동의 여부
  final bool value;

  /// 변경 콜백
  final ValueChanged<bool> onChanged;

  /// 제목
  final String title;

  /// 설명
  final String? description;

  /// 수신 채널
  final List<String> channels;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return AnimatedContainer(
      duration: TossDuration.fast,
      padding: const EdgeInsets.all(TossSpacing.md),
      decoration: BoxDecoration(
        color: value ? colors.primary.withValues(alpha: 0.05) : colors.grey50,
        borderRadius: TossRadius.borderMd,
        border: Border.all(
          color: value ? colors.primary.withValues(alpha: 0.3) : colors.grey200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TossCheckbox(
                value: value,
                onChanged: (v) => onChanged(v),
              ),
              const SizedBox(width: TossSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  style: TossTextStyle.body(
                    color: colors.grey900,
                    weight: TossFontWeight.medium,
                  ),
                ),
              ),
            ],
          ),
          if (description != null || channels.isNotEmpty) ...[
            const SizedBox(height: TossSpacing.sm),
            Padding(
              padding: const EdgeInsets.only(left: 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (description != null)
                    Text(
                      description!,
                      style: TossTextStyle.caption(color: colors.grey500),
                    ),
                  if (channels.isNotEmpty) ...[
                    const SizedBox(height: TossSpacing.xs),
                    Text(
                      '수신 채널: ${channels.join(', ')}',
                      style: TossTextStyle.caption(color: colors.grey400),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
