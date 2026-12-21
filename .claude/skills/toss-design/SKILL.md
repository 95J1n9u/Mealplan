---
name: toss-design
description: 토스(Toss) 스타일 Flutter UI를 만들 때 쓰는 스킬. 동봉된 toss_design_system 패키지(색·글꼴·간격·모서리·애니메이션·위젯 60여 개)와 토스페이스 이모지(폰트 + PNG 84개)를 연결하고 토스다운 화면·문구 규칙을 따른다. Flutter 화면을 "토스처럼", "토스 느낌", "TDS로" 만들거나 고칠 때, 토스 이모지(토스페이스)를 넣을 때 사용.
---

# Toss Design (Flutter)

토스 앱 느낌의 Flutter 화면을 만든다. 이 폴더에 다음이 같이 들어 있다.

- `toss_design_system/`: Flutter 패키지 (MIT). 토큰과 위젯 전부.
- `toss_design_system/assets/fonts/TossFaceFont.ttf`: 토스페이스 이모지 폰트 (패키지에 등록됨).
- `assets/tossface/*.png`: 토스페이스 PNG 84개. 파일 이름 = 코드포인트 (목록 `references/tossface.md`).
- `assets/snippets/tossface_png.dart`: PNG 이모지 위젯 예시.
- `references/tokens.md`: 색·글꼴·간격·모서리·애니메이션 값.
- `references/components.md`: 위젯 목록과 자주 쓰는 사용법.
- `references/tossface.md`: 토스페이스 사용법, 출처 표기, PNG 목록.

## 1. 프로젝트에 연결

1. 대상 프로젝트에 이미 `toss_design_system`이 있는지 `pubspec.yaml`에서 먼저 본다. 있으면 그걸 쓴다.
2. 없으면 이 스킬의 `toss_design_system/` 폴더를 프로젝트 안(예: `packages/toss_design_system`)으로 복사하고 path 의존성으로 건다.
   ```yaml
   dependencies:
     toss_design_system:
       path: ../packages/toss_design_system
   ```
   패키지는 `flutter_screenutil`에 의존한다. `flutter pub get` 후 진행.
3. 앱 최상위에서 테마를 건다. 브랜드 색이 있으면 `primaryColor`만 넘긴다.
   ```dart
   import 'package:toss_design_system/toss_design_system.dart';
   MaterialApp(
     theme: TossTheme.light(primaryColor: brand),   // 없으면 토스 블루 #3182F6
     darkTheme: TossTheme.dark(primaryColor: brand),
   );
   ```
4. PNG 이모지가 필요하면 `assets/tossface/`에서 쓸 것만 앱 `assets/tossface/`로 복사하고 `pubspec.yaml` `flutter.assets`에 `- assets/tossface/`를 추가한다.

## 2. 만들 때 규칙

- **색은 테마에서.** `context.tossColors.xxx`를 우선 쓴다 (다크모드 자동). 하드코딩 `Color(0x..)`와 `TossColors.xxx` 정적 색은 다크모드가 필요 없는 곳에만.
- **글꼴은 `TossTextStyle`.** 제목 `t1~t7`, 본문 `body()`, `label()`, `caption()`, `hint()`. 굵기는 `TossFontWeight`. 위계는 크기보다 굵기와 회색 단계(grey900/700/500)로 만든다.
- **간격·모서리는 토큰.** `TossSpacing`, `Gap.md` 등, `TossRadius`. 화면 좌우 여백은 `TossSpacing.pageHorizontal`(20).
- **이미 있는 위젯을 먼저.** 버튼·리스트 행·바텀시트·다이얼로그·토스트·하단 CTA·결과 화면은 `references/components.md`에서 찾고 새로 그리지 않는다.
- **토스다운 화면.**
  - 한 화면에 할 일 하나. 큰 제목 한 줄 + 짧은 설명 + 아래 고정 CTA(`TossBottomCTA`).
  - 배경은 흰색(다크는 거의 검정), 묶음은 회색 배경 위 흰 카드 또는 두꺼운 구분선(`TossDivider.thick`).
  - 강조색은 primary 하나. 빨강은 위험·에러에만. 그라데이션, 진한 그림자, 테두리 남발 금지.
  - 누르면 살짝 눌림(scale/색) 피드백, 애니메이션은 `TossCurves.expo` + `TossDuration.normal` 중심으로 짧게.
- **토스다운 문구.**
  - 해요체, 짧고 쉬운 말. "~하시겠습니까?" 대신 "~할까요?", "완료되었습니다" 대신 "완료했어요".
  - 버튼은 동사로 끝낸다: "확인" 보다 "저장하기", "다음".
  - 에러는 탓하지 않고 다음 행동을 말한다: "다시 시도해 주세요".
- **잇츠플랜 앱은 토스페이스를 쓰지 않는다.** 이모지는 `AppEmoji`(app/lib/core/ui/emoji.dart, 3D PNG `assets/emoji/`)로 그리고, 없는 이모지는 `app/tool/emoji3d/render.py`에 모델을 더해 만든다. 아래 토스페이스 규칙의 "포인트로만·크기" 원칙은 그대로 따른다.
- **토스페이스 이모지는 포인트로만.** 빈 화면·결과 화면·온보딩·리스트 앞머리. 한 화면에 1~2개. 크기는 `references/tossface.md`의 크기 가이드. 쓰면 앱 어딘가(설정 > 오픈소스/출처)에 출처를 밝힌다.
- 대상 프로젝트에 자체 디자인 규칙(예: CLAUDE.md, DESIGN.md)이 있으면 그게 이 스킬보다 우선이다.

## 3. 확인

- `flutter analyze` 통과.
- 라이트·다크 둘 다 눈으로 본다 (시뮬레이터 또는 골든 테스트).
- 글자 크기를 키웠을 때(접근성 텍스트 크기) 줄바꿈이 깨지지 않는지 본다.
- 전체 위젯 모습은 `toss_design_system/example`(`flutter run`)이나 `toss_design_system/docs/index.html`에서 볼 수 있다.
