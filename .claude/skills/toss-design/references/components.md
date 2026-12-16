# 위젯

전체 모습은 `toss_design_system/example`과 `docs/index.html`. 정확한 인자는 `toss_design_system/lib/src/widgets/<파일>.dart`를 열어 본다.

## 자주 쓰는 것

```dart
// 버튼: primary / secondary / danger / ghost / outlined / primaryWeak / dangerWeak / small / icon
TossButton.primary(onPressed: save, child: const Text('저장하기'));
TossButton.primary(onPressed: null, isDisabled: true, child: const Text('다음'));
TossButton.primary(onPressed: () {}, isLoading: true, child: const Text('저장 중'));

// 화면 아래 고정 버튼
TossBottomCTA(...);              // .withSubButton / .horizontal / .withLink
TossKeyboardCTA(...);            // 키보드 위에 붙는 버튼

// 토스트
TossToast.show(context, message: '저장했어요');   // type, position, icon, action

// 다이얼로그
await TossDialog.alert(context, title: '알림', message: '...');
final ok = await TossDialog.confirm(context, title: '삭제할까요?', message: '되돌릴 수 없어요');
TossDialog.success(...); TossDialog.error(...); TossDialog.show(context, child: ...);
final text = await TossInputDialog.show(context, title: '이름 바꾸기');

// 바텀시트
TossBottomSheet.show(context, child: ...);
TossBottomSheet.showWithTitle(context, title: '정렬', child: ...);
TossBottomSheet.showActions(context, actions: [TossBottomSheetAction(...)]);

// 리스트
TossListHeader(...);  // .action / .count / .subtitle, TossSectionHeader
TossListRow(...);     // TossListGroup 으로 묶음
TossListFooter(...);  // .more / .info / .link / .button
TossTableRow(...);    // 라벨-값 표. .emphasized / .total / .link / .copyable

// 결과·빈 화면
TossResult.success(...); // .error / .warning / .info / .empty, TossResultPage, TossResultAnimated

// 이모지
const TossFaceEmoji(emoji: '🎉', size: 64);
```

## 전체 목록 (파일 → 클래스)

| 분류 | 위젯 |
|---|---|
| 기본 | `Gap`, `SliverGap`, `TossContainer`(.outlined/.elevated/.filled), `TossDivider`(.thick), `TossBorder`, `TossBoxBorder`, `TossShadowBox`, `TossCard` |
| 버튼·입력 | `TossButton`, `TossTextField`, `TossTextArea`, `TossSearchField`, `TossSplitTextField`(.pin/.otp), `TossCheckbox`, `TossCircleCheckbox`, `TossSwitch`, `TossSlider`, `TossRangeSlider`, `TossStepSlider`, `TossSegmentedControl`, `TossNumericSpinner`, `TossAmountSpinner`, `TossKeypad`(.amount/.pin), `TossAmountDisplay`, `TossRating` |
| 이동·구조 | `TossTopBar`(.transparent/.search/.large/.tabs), `TossSliverTopBar`, `TossTopBanner`, `TossTabBar`(.scrollable/.chip), `TossTabPageView`, `TossStepper`, `TossProgressStepper`, `TossContentStepper` |
| 리스트·콘텐츠 | `TossListHeader`, `TossListRow`, `TossListGroup`, `TossListFooter`, `TossTableRow`, `TossBoardRow`, `TossGridList`, `TossGridItem`, `TossPost`, `TossPostList`, `TossParagraph`, `TossRichParagraph`, `TossHighlight`, `TossHighlightText`, `TossKeywordBadge`, `TossBubble` |
| 피드백 | `TossToast`, `TossDialog`, `TossInputDialog`, `TossBottomSheet`, `TossModal`, `TossFullScreenModal`, `TossImageViewerModal`, `TossMenu`, `TossPopupMenu`, `TossContextMenu`, `TossTooltip`, `TossPopover`, `TossCoachMark`, `TossLoader`, `TossFullScreenLoader`, `TossSkeleton`, `TossProgressBar`, `TossCircularProgress`, `TossStepProgress`, `TossGoalProgress`, `TossResult`, `TossResultPage`, `TossBadge`, `TossBadgeWrapper` |
| 하단 | `TossBottomCTA`, `TossFloatingCTA`, `TossKeyboardCTA`, `TossBottomInfo`(.disclaimer/.notice/.links/.company), `TossBottomInfoBar` |
| 금융·데이터 | `TossAssetCard`, `TossAssetSummary`, `TossAssetList`, `TossAssetChangeCard`, `TossAssetRatio`, `TossBarChart`, `TossLineChart`, `TossPieChart`, `TossProgressChart`, `TossSparkline` |
| 약관 | `TossAgreement`, `TossAgreementCheckbox`, `TossAgreementViewer`, `TossMarketingAgreement` |
| 이모지 | `TossFaceEmoji`, `TossFaceEmojis`(상수 모음) |

`BuildContext` 확장: `context.tossColors`, `context.tossTextStyles`, `context.toss`, `context.isDarkMode`, `context.screenWidth`, `context.bottomSafeArea` 등.
