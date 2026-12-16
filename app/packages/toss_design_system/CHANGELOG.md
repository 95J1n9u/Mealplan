# Changelog

이 프로젝트의 모든 주요 변경 사항을 기록합니다.

## [1.0.0] - 2024-02-04

### 추가됨
- 초기 릴리스
- `TossColors`: 토스 브랜드 색상 팔레트
  - Grey, Blue, Red, Green, Orange, Yellow, Teal, Purple (50~900)
  - Light/Dark 테마 adaptive 색상
  - Opacity 변형 색상
- `TossTextStyle`: 토스 타이포그래피 시스템
  - Title 스타일 (t1~t7)
  - Subtitle 스타일 (st1~st13)
  - 접근성 스케일 지원
- `TossAnimations`: 애니메이션 시스템
  - Bezier 이징 곡선 (linear, ease, out, expo, back)
  - 스프링 프리셋 (basic, quick, bounce, slow, rapid)
- `TossTheme`: Material 테마 통합
  - Light/Dark 테마 자동 전환
  - BuildContext extension
- `TossWidgets`: 기본 위젯 헬퍼
  - Gap, TossContainer, TossDivider
  - TossButton variants
