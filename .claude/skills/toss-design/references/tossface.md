# 토스페이스 (Tossface)

토스(비바리퍼블리카)가 만든 이모지. 두 가지 방법으로 쓸 수 있다.

## A. 폰트 (패키지 동봉, 모든 이모지)

```dart
const TossFaceEmoji(emoji: '😊');            // 기본 48
const TossFaceEmoji(emoji: '🎉', size: 64);
Text('🎁', style: const TextStyle(fontFamily: TossFaceEmoji.fontFamily, package: TossFaceEmoji.package));
```

- `TossFaceEmojis.celebrate` 같은 상수: smile grin party hug sweat cry think seeNoEvil checkMark celebrate warning bulb lock megaphone info eyes card money moneybag bank gift chart receipt chartUp mailbox search rocket wave highFive hourglass refresh sparkles heart blueHeart star fire.
- 폰트 파일이 약 12MB라 앱 크기가 커진다. 몇 개만 쓰면 B를 권장.

## B. PNG (이 스킬의 `assets/tossface/`, 84개)

- 파일 이름 규칙: 이모지의 코드포인트를 소문자 16진수로, FE0F(변형 선택자)는 빼고, 여러 개면 `-`로 잇는다. 예: 📷 → `1f4f7.png`, 👨‍👩‍👧 → `1f468-200d-1f469-200d-1f467.png`.
- 위젯 예시: `assets/snippets/tossface_png.dart` (`TossfacePng('📷', size: 36)`). 목록에 없는 이모지는 시스템 글꼴로 떨어진다.
- 목록에 없는 이모지가 필요하면 폰트(A)로 쓰거나, 토스페이스 공식 배포본에서 같은 규칙의 PNG를 추가한다.

## 크기 가이드

- 16~24: 글자 옆, 버튼 안
- 32~48: 리스트 앞머리, 카드 머리
- 48~64: 중요한 상태, 모달 머리
- 80~120: 빈 화면, 완료 화면, 온보딩

## 상황별 추천

성공 🎉 ✅ 🙌 · 환영 👋 😊 🤗 · 축하 🥳 🎁 💰 · 안내 💡 📢 · 주의 ⚠️ 🔒 👀 · 부드러운 에러 😅 😢 🙈 · 빈 상태 🤔 📭 🔍

## 출처 표기 (꼭)

토스페이스를 쓰면 출처를 밝혀야 한다: `Tossface ⓒ Viva Republica`, 링크 https://toss.im/tossface/copyright . 보통 설정 > 오픈소스 및 출처 화면에 넣는다. 자세한 조건은 위 링크를 확인.

## PNG 목록

| 이모지 | 파일 |
|---|---|
| 🌊 | `1f30a.png` |
| 🌙 | `1f319.png` |
| 🌱 | `1f331.png` |
| 🌳 | `1f333.png` |
| 🌸 | `1f338.png` |
| 🍀 | `1f340.png` |
| 🍓 | `1f353.png` |
| 🍔 | `1f354.png` |
| 🍕 | `1f355.png` |
| 🍜 | `1f35c.png` |
| 🍣 | `1f363.png` |
| 🍩 | `1f369.png` |
| 🍰 | `1f370.png` |
| 🍳 | `1f373.png` |
| 🍷 | `1f377.png` |
| 🍺 | `1f37a.png` |
| 🎁 | `1f381.png` |
| 🎓 | `1f393.png` |
| 🎡 | `1f3a1.png` |
| 🎤 | `1f3a4.png` |
| 🎨 | `1f3a8.png` |
| 🎬 | `1f3ac.png` |
| 🎮 | `1f3ae.png` |
| 🎵 | `1f3b5.png` |
| 🎸 | `1f3b8.png` |
| 🏃 | `1f3c3.png` |
| 🏕 | `1f3d5.png` |
| 🏖 | `1f3d6.png` |
| 🏝 | `1f3dd.png` |
| 🏠 | `1f3e0.png` |
| 🏡 | `1f3e1.png` |
| 🏢 | `1f3e2.png` |
| 🏨 | `1f3e8.png` |
| 🐰 | `1f430.png` |
| 🐱 | `1f431.png` |
| 🐶 | `1f436.png` |
| 🐻 | `1f43b.png` |
| 👗 | `1f457.png` |
| 👟 | `1f45f.png` |
| 👨‍👩‍👧‍👦 | `1f468-200d-1f469-200d-1f467-200d-1f466.png` |
| 👨‍👩‍👧 | `1f468-200d-1f469-200d-1f467.png` |
| 👫 | `1f46b.png` |
| 👯 | `1f46f.png` |
| 👶 | `1f476.png` |
| 💄 | `1f484.png` |
| 💑 | `1f491.png` |
| 💡 | `1f4a1.png` |
| 💰 | `1f4b0.png` |
| 💻 | `1f4bb.png` |
| 💼 | `1f4bc.png` |
| 📈 | `1f4c8.png` |
| 📊 | `1f4ca.png` |
| 📍 | `1f4cd.png` |
| 📚 | `1f4da.png` |
| 📝 | `1f4dd.png` |
| 📦 | `1f4e6.png` |
| 📱 | `1f4f1.png` |
| 📷 | `1f4f7.png` |
| 🔖 | `1f516.png` |
| 🗂 | `1f5c2.png` |
| 🗺 | `1f5fa.png` |
| 🗼 | `1f5fc.png` |
| 😊 | `1f60a.png` |
| 🙋 | `1f64b.png` |
| 🚆 | `1f686.png` |
| 🚗 | `1f697.png` |
| 🛋 | `1f6cb.png` |
| 🛍 | `1f6cd.png` |
| 🥗 | `1f957.png` |
| 🥰 | `1f970.png` |
| 🧑‍🤝‍🧑 | `1f9d1-200d-1f91d-200d-1f9d1.png` |
| 🧘 | `1f9d8.png` |
| 🧠 | `1f9e0.png` |
| 🧴 | `1f9f4.png` |
| 🧶 | `1f9f6.png` |
| ⌚ | `231a.png` |
| ☀ | `2600.png` |
| ☕ | `2615.png` |
| ⚽ | `26bd.png` |
| ⛰ | `26f0.png` |
| ✈ | `2708.png` |
| ✏ | `270f.png` |
| ❤ | `2764.png` |
| ⭐ | `2b50.png` |
