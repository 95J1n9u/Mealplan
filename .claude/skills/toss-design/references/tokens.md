# 토큰

모두 `package:toss_design_system/toss_design_system.dart`에서 나온다.

## 색 (`TossColors`, 테마 적응형은 `context.tossColors`)

| 이름 | 라이트 | 용도 |
|---|---|---|
| blue500 (primary 기본) | #3182F6 | 주 액션, 링크, 선택 |
| grey900 | #191F28 | 제목, 본문 진한 글자 |
| grey800 | #333D4B | 본문 |
| grey700 | #4E5968 | 보조 글자 |
| grey600 | #6B7684 | 설명 |
| grey500 | #8B95A1 | 캡션, 비활성 글자 |
| grey400 | #B0B8C1 | 플레이스홀더, 아이콘 |
| grey300 | #D1D6DB | 비활성 테두리 |
| grey200 | #E5E8EB | 구분선 |
| grey100 | #F2F4F6 | 회색 면, 두꺼운 구분선 |
| grey50 | #F9FAFB | 아주 옅은 면 |
| red500 | #F04452 | 에러, 위험 |
| green500 | #03B26C | 성공 |
| orange500 | #FE9800 | 경고 |
| yellow500 | #FFC342 | 강조 배지 |

- 팔레트: grey, blue, red, orange, yellow, green, teal, purple 각각 50~900. 다크용 `darkGrey50~900`, `darkBlue…` 등.
- `context.tossColors.primary`, `primary50~primary900`: 테마에 넘긴 브랜드 색에서 만든 팔레트. `blue500`은 항상 토스 블루.
- `context.isDarkMode`로 분기.

## 글꼴 (`TossTextStyle`)

| 메서드 | 크기 | 용도 |
|---|---|---|
| t1() | 30 | 큰 제목, 금액 |
| t2() | 26 | 화면 제목 |
| t3() | 22 | 화면 제목(작게) |
| t4() | 20 | 섹션 제목 |
| t5() | 17 | 강조 텍스트, 리스트 제목 |
| t6() | 15 | 기본 강조, 리스트 본문 |
| t7() | 13 | 작은 강조 |
| body() | 18 | 본문 |
| label() | 14 | 라벨 |
| caption() | 12 | 캡션 |
| hint() | 11 | 힌트 |

인자: `color`, `weight`(`TossFontWeight.thin/light/regular/medium/semiBold/bold`). 예: `TossTextStyle.t5(color: c.grey900, weight: TossFontWeight.bold)`.

## 간격 (`TossSpacing`, `Gap`)

xxs 2 · xs 4 · sm 8 · ms/smMd 12 · md 16 · mdLg 20 · lg 24 · xl 32 · xxl 40 · section 48 · sectionLg 56 · huge 64

의미 상수: `pageHorizontal` 20, `pageTop` 16, `pageBottom` 24, `cardPadding` 16, `listItemPadding` 16, `iconTextGap` 8, `sectionGap` 32, `modalPadding` 20. `pageInsets`, `cardInsets`, `listItemInsets`, `buttonInsets`(EdgeInsets).

`Gap.md`(16 세로/가로 자동), `Gap.horizontal(8)`, `Gap.vertical(8)`, `Gap.expand`(Spacer), 슬리버는 `SliverGap.md`.

## 모서리 (`TossRadius`)

none 0 · xs 4 · sm 8 · md 12 · lg 16 · xl 20 · xxl 24 · full 9999. `TossRadius.borderMd` 같은 BorderRadius 게터.
의미 상수: button 12, input 12, toast 12, card 16, bottomSheet 20, dialog 20, chip 20.

## 애니메이션

- `TossDuration.fast` 150ms · `normal` 300ms · `slow` 500ms
- `TossCurves.expo`(권장) · `ease` · `back`(오버슈트) · `easeIn` · `easeOut`
- `TossSpring.basic` · `small` · `quick` · `bounce` · `slow` → `controller.animateWithSpring(TossSpring.basic)`
