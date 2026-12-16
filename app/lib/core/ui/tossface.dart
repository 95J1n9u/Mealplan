import 'package:material_ui/material_ui.dart';

/// 토스페이스 PNG 이모지. assets/tossface/{코드포인트}.png 를 그려요.
/// 파일 이름: FE0F 를 빼고 코드포인트를 소문자 16진수로 (🥗 → 1f957.png).
/// 파일이 없으면 기기 이모지 글꼴로 그려요.
/// 출처 표기: Tossface ⓒ Viva Republica (설정 > 만든 곳)
String tossfaceKey(String emoji) => emoji.runes
    .where((r) => r != 0xFE0F)
    .map((r) => r.toRadixString(16))
    .join('-');

class Tossface extends StatelessWidget {
  const Tossface(this.emoji, {super.key, this.size = 24});

  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: Image.asset(
          'assets/tossface/${tossfaceKey(emoji)}.png',
          width: size,
          height: size,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => Center(
            child: Text(
              emoji,
              style: TextStyle(fontSize: size * 0.82, height: 1),
            ),
          ),
        ),
      ),
    );
  }
}
