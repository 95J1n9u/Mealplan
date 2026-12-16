# Toss Design System for Flutter

토스 앱의 디자인 시스템을 Flutter로 구현한 패키지입니다.

## 설치 방법

### pubspec.yaml에 추가

```yaml
dependencies:
  toss_design_system:
    path: ../toss_design_system  # 로컬 경로
```

또는 Git 저장소에서:

```yaml
dependencies:
  toss_design_system:
    git:
      url: https://github.com/your-repo/toss_design_system.git
```

## Quick Start

### 1. 테마 설정

앱의 최상위에서 `TossTheme`을 적용합니다:

```dart
import 'package:toss_design_system/toss_design_system.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: TossTheme.light(),
      darkTheme: TossTheme.dark(),
      themeMode: ThemeMode.system,
      home: const HomeScreen(),
    );
  }
}
```

### 1-1. 커스텀 프라이머리 색상 (브랜드 컬러)

앱의 브랜드 색상에 맞게 프라이머리 색상을 변경할 수 있습니다.
한 번만 설정하면 모든 TDS 컴포넌트(버튼, 스위치, 체크박스 등)가 자동으로 해당 색상을 사용합니다:

```dart
class MyApp extends StatelessWidget {
  // 브랜드 색상 정의
  static const brandColor = Color(0xFF10B981); // 예: 그린 컬러

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // primaryColor만 지정하면 모든 컴포넌트에 자동 적용!
      theme: TossTheme.light(primaryColor: brandColor),
      darkTheme: TossTheme.dark(primaryColor: brandColor),
      themeMode: ThemeMode.system,
      home: const HomeScreen(),
    );
  }
}
```

**자동으로 변경되는 요소들:**
- `TossButton.primary()` - 배경색, pressed 상태
- `TossSwitch` - 활성화 색상
- `TossCheckbox` - 체크 상태 색상
- `TossProgressBar` - 진행률 색상
- `TossSlider` - 활성 트랙 색상
- `TossSegmentedControl` - 선택 상태 색상
- 기타 모든 primary 액션 컴포넌트

**위젯에서 primary 색상 접근:**
```dart
// context.tossColors.primary로 현재 primary 색상 사용
Container(
  color: context.tossColors.primary,  // 커스텀 primary 또는 기본 토스 블루
);

// primary 팔레트 사용 (50~900)
Container(
  color: context.tossColors.primary50,   // 가장 밝은 primary
);
Container(
  color: context.tossColors.primary600,  // pressed 상태용
);
```

### 2. 색상 사용

```dart
// BuildContext extension 사용 (권장)
final colors = context.tossColors;
Container(
  color: colors.background,
  child: Text('Hello', style: TextStyle(color: colors.grey900)),
);

// 정적 색상 직접 사용
Container(
  color: TossColors.blue500,
  child: Text('Static color'),
);
```

### 3. 타이포그래피

```dart
// 제목 스타일 (t1 ~ t7)
Text('큰 제목', style: TossTextStyle.t1());
Text('작은 제목', style: TossTextStyle.t6());

// 본문 스타일
Text('본문', style: TossTextStyle.body());
Text('캡션', style: TossTextStyle.caption());
Text('힌트', style: TossTextStyle.hint());

// 커스터마이징
Text(
  '파란색 Bold',
  style: TossTextStyle.t5(
    color: TossColors.blue500,
    weight: TossFontWeight.bold,
  ),
);
```

### 4. 버튼

```dart
// Primary 버튼
TossButton.primary(
  onPressed: () {},
  child: const Text('확인'),
);

// Secondary 버튼
TossButton.secondary(
  onPressed: () {},
  child: const Text('취소'),
);

// Danger 버튼
TossButton.danger(
  onPressed: () {},
  child: const Text('삭제'),
);

// Ghost 버튼 (배경 없음)
TossButton.ghost(
  onPressed: () {},
  child: const Text('더보기'),
);

// Outlined 버튼
TossButton.outlined(
  onPressed: () {},
  child: const Text('테두리'),
);

// 비활성화 상태
TossButton.primary(
  onPressed: null,
  isDisabled: true,
  child: const Text('비활성화'),
);

// 로딩 상태
TossButton.primary(
  onPressed: () {},
  isLoading: true,
  child: const Text('로딩 중...'),
);
```

### 5. 간격 (Spacing & Gap)

```dart
// TossSpacing 상수
Padding(
  padding: const EdgeInsets.all(TossSpacing.md),  // 16px
  child: child,
);

// Gap 위젯 (SizedBox 래퍼)
Column(
  children: [
    Text('첫 번째'),
    Gap.md,  // 16px 간격
    Text('두 번째'),
    Gap.lg,  // 24px 간격
    Text('세 번째'),
  ],
);

// 커스텀 간격
Row(
  children: [
    Icon(Icons.star),
    Gap.horizontal(8),  // 수평 8px
    Text('별점'),
  ],
);
```

### 6. 컨테이너

```dart
// 기본 컨테이너
TossContainer(
  child: Text('기본'),
);

// Outlined 컨테이너
TossContainer.outlined(
  child: Text('테두리'),
);

// Elevated 컨테이너 (그림자)
TossContainer.elevated(
  child: Text('그림자'),
);

// Filled 컨테이너
TossContainer.filled(
  child: Text('배경색'),
);
```

### 7. 구분선

```dart
Column(
  children: [
    Text('항목 1'),
    const TossDivider(),  // 기본 구분선
    Text('항목 2'),
    const TossDivider.thick(),  // 두꺼운 구분선
    Text('항목 3'),
  ],
);
```

### 8. 애니메이션

```dart
// Curve 사용
AnimatedContainer(
  duration: TossDuration.normal,
  curve: TossCurves.expo,
  // ...
);

// Spring 애니메이션
controller.animateWithSpring(TossSpring.basic);

// Duration 프리셋
TossDuration.fast     // 150ms
TossDuration.normal   // 300ms
TossDuration.slow     // 500ms
```

## API Reference

### 색상 (Colors)

| 클래스 | 설명 |
|--------|------|
| `TossColors` | 정적 색상 팔레트 (blue, grey, red 등) |
| `TossAdaptiveColors` | 라이트/다크 모드 적응 색상 |
| `TossPrimaryPalette` | 커스텀 프라이머리 색상 팔레트 생성 |
| `context.tossColors` | BuildContext에서 현재 테마 색상 접근 |

**주요 색상:**
- `primary` - 커스터마이징 가능한 Primary 색상 (기본: 토스 블루)
- `primary50` ~ `primary900` - Primary 색상 팔레트
- `blue500` - 정적 파란색 (항상 토스 블루)
- `grey100` ~ `grey900` - 그레이스케일
- `red500` - 에러/위험
- `green500` - 성공
- `orange500` - 경고

**Primary vs Blue:**
```dart
// primary: 커스텀 가능 (앱 브랜드 색상)
Container(color: context.tossColors.primary);  // 커스텀 색상 또는 토스 블루

// blue500: 항상 토스 블루 (정적)
Container(color: context.tossColors.blue500);  // 항상 #3182F6
```

### 타이포그래피 (Typography)

| 메서드 | 크기 | 용도 |
|--------|------|------|
| `t1()` | 30px | 대형 제목 |
| `t2()` | 26px | 제목 |
| `t3()` | 22px | 중형 제목 |
| `t4()` | 20px | 소형 제목 |
| `t5()` | 17px | 강조 텍스트 |
| `t6()` | 15px | 기본 강조 |
| `t7()` | 13px | 작은 강조 |
| `body()` | 18px | 본문 |
| `label()` | 14px | 라벨 |
| `caption()` | 12px | 캡션 |
| `hint()` | 11px | 힌트 |

**Font Weight:**
- `TossFontWeight.thin` (100)
- `TossFontWeight.light` (300)
- `TossFontWeight.regular` (400)
- `TossFontWeight.medium` (500)
- `TossFontWeight.semiBold` (600)
- `TossFontWeight.bold` (700)

### 간격 (Spacing)

| 상수 | 값 |
|------|-----|
| `TossSpacing.xs` | 4px |
| `TossSpacing.sm` | 8px |
| `TossSpacing.md` | 16px |
| `TossSpacing.lg` | 24px |
| `TossSpacing.xl` | 32px |

### 모서리 (Radius)

| 상수 | 값 |
|------|-----|
| `TossRadius.sm` | 8px |
| `TossRadius.md` | 12px |
| `TossRadius.lg` | 16px |
| `TossRadius.xl` | 20px |
| `TossRadius.full` | 9999px |

### 애니메이션 (Animation)

**Curves:**
- `TossCurves.ease` - 기본 이징
- `TossCurves.expo` - 지수 커브 (권장)
- `TossCurves.back` - 오버슈트 효과
- `TossCurves.easeIn` / `easeOut` - 단방향 이징

**Springs:**
- `TossSpring.basic` - 기본 스프링
- `TossSpring.small` - 작은 움직임
- `TossSpring.quick` - 빠른 반응
- `TossSpring.bounce` - 바운스 효과
- `TossSpring.slow` - 느린 움직임

**Durations:**
- `TossDuration.fast` - 150ms
- `TossDuration.normal` - 300ms
- `TossDuration.slow` - 500ms

## 패키지 구조

```
lib/
├── toss_design_system.dart    # Barrel export
└── src/
    ├── colors/                # 색상 시스템
    │   ├── toss_colors.dart
    │   └── toss_adaptive_colors.dart
    ├── typography/            # 타이포그래피
    │   ├── toss_text_style.dart
    │   └── toss_font_weight.dart
    ├── animations/            # 애니메이션
    │   ├── toss_curves.dart
    │   ├── toss_spring.dart
    │   └── toss_duration.dart
    ├── theme/                 # 테마 통합
    │   ├── toss_theme.dart
    │   ├── toss_theme_extension.dart
    │   └── toss_context_extension.dart
    └── widgets/               # 위젯 헬퍼
        ├── toss_button.dart
        ├── toss_container.dart
        ├── toss_divider.dart
        ├── toss_spacing.dart
        ├── toss_radius.dart
        └── gap.dart
```

## 예제 앱

`example/` 폴더에서 전체 예제를 확인할 수 있습니다:

```bash
cd example
flutter run
```

예제 화면:
- 색상 팔레트 (다크모드 지원)
- 타이포그래피 스타일
- 애니메이션 데모
- 위젯 갤러리
- 송금 화면 UI
- 리스트 & 바텀시트

## 라이선스

MIT License
