import 'package:material_ui/material_ui.dart';

/// TossFace 이모지를 표시하는 위젯
///
/// TossFace는 토스만의 친근하고 귀여운 스타일의 이모지 폰트입니다.
/// 시스템 이모지 대신 TossFace 폰트를 사용하여 일관된 브랜드 경험을 제공합니다.
///
/// ## 사용 예시
///
/// ```dart
/// // 기본 사용
/// const TossFaceEmoji(emoji: '😊')
///
/// // 크기 지정
/// const TossFaceEmoji(emoji: '🎉', size: 64)
///
/// // Row에서 텍스트와 함께 사용
/// Row(
///   children: [
///     const TossFaceEmoji(emoji: '👋', size: 24),
///     const SizedBox(width: 8),
///     const Text('안녕하세요!'),
///   ],
/// )
/// ```
///
/// ## 크기 가이드
///
/// - 16-24px: 인라인 텍스트, 버튼 내 아이콘
/// - 32-48px: 리스트 아이콘, 카드 헤더
/// - 48-64px: 중요 상태 표시, 모달 헤더
/// - 80-120px: 빈 화면, 성공 화면, 온보딩
///
/// ## 상황별 추천 이모지
///
/// | 상황 | 추천 이모지 |
/// |------|------------|
/// | 성공/완료 | 🎉 ✅ 🙌 |
/// | 환영/온보딩 | 👋 😊 🤗 |
/// | 축하/이벤트 | 🥳 🎁 💰 |
/// | 안내/도움말 | 💡 📢 ℹ️ |
/// | 경고/주의 | ⚠️ 🔒 👀 |
/// | 에러(부드럽게) | 😅 😢 🙈 |
/// | 빈 상태 | 🤔 📭 🔍 |
/// | 금융 관련 | 💳 💸 🏦 |
class TossFaceEmoji extends StatelessWidget {
  /// TossFaceEmoji 위젯을 생성합니다.
  ///
  /// [emoji]는 표시할 이모지 문자입니다.
  /// [size]는 이모지의 크기이며, 기본값은 48입니다.
  const TossFaceEmoji({
    super.key,
    required this.emoji,
    this.size = 48,
    this.color,
  });

  /// 표시할 이모지 문자
  ///
  /// 예: '😊', '🎉', '👋'
  final String emoji;

  /// 이모지 크기
  ///
  /// 기본값: 48
  ///
  /// 권장 크기:
  /// - 인라인: 16-24
  /// - 리스트: 32-48
  /// - 강조: 48-64
  /// - 전체화면: 80-120
  final double size;

  /// 이모지 색상 (선택사항)
  ///
  /// 일부 이모지에서 색상을 덮어씌울 수 있습니다.
  /// null인 경우 원래 이모지 색상이 사용됩니다.
  final Color? color;

  /// TossFace 폰트 패밀리 이름
  static const String fontFamily = 'TossFace';

  /// TossFace 폰트 패키지 이름
  static const String package = 'toss_design_system';

  @override
  Widget build(BuildContext context) {
    return Text(
      emoji,
      style: TextStyle(
        fontFamily: fontFamily,
        package: package,
        fontSize: size,
        color: color,
        // 이모지가 텍스트 베이스라인에 맞도록 조정
        height: 1.0,
        // 레터 스페이싱 제거
        letterSpacing: 0,
      ),
    );
  }
}

/// TossFace 이모지 상수
///
/// 자주 사용되는 이모지를 상수로 정의합니다.
abstract class TossFaceEmojis {
  TossFaceEmojis._();

  // 감정
  static const String smile = '😊';
  static const String grin = '😄';
  static const String party = '🥳';
  static const String hug = '🤗';
  static const String sweat = '😅';
  static const String cry = '😢';
  static const String think = '🤔';
  static const String seeNoEvil = '🙈';

  // 상태
  static const String checkMark = '✅';
  static const String celebrate = '🎉';
  static const String warning = '⚠️';
  static const String bulb = '💡';
  static const String lock = '🔒';
  static const String megaphone = '📢';
  static const String info = 'ℹ️';
  static const String eyes = '👀';

  // 금융
  static const String card = '💳';
  static const String money = '💸';
  static const String moneybag = '💰';
  static const String bank = '🏦';
  static const String gift = '🎁';
  static const String chart = '📊';
  static const String receipt = '🧾';
  static const String chartUp = '📈';

  // UI 상태
  static const String mailbox = '📭';
  static const String search = '🔍';
  static const String rocket = '🚀';
  static const String wave = '👋';
  static const String highFive = '🙌';
  static const String hourglass = '⏳';
  static const String refresh = '🔄';
  static const String sparkles = '✨';

  // 기타
  static const String heart = '❤️';
  static const String blueHeart = '💙';
  static const String star = '⭐';
  static const String fire = '🔥';
  static const String thumbsUp = '👍';
  static const String clap = '👏';
}
