import 'package:flutter/material.dart';

/// 토스페이스 PNG 이모지. assets/tossface/{코드포인트}.png 를 그린다.
/// 파일 이름: FE0F 를 빼고 코드포인트를 소문자 16진수로, 여러 개면 - 로 잇는다 (📷 → 1f4f7.png).
/// 파일이 없으면 시스템 이모지 글꼴로 그린다.
/// 출처 표기 필요: Tossface ⓒ Viva Republica (https://toss.im/tossface/copyright)
String tossfaceKey(String emoji) => emoji.runes.where((r) => r != 0xFE0F).map((r) => r.toRadixString(16)).join('-');

class TossfacePng extends StatelessWidget {
  const TossfacePng(this.emoji, {super.key, this.size = 24});

  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: Center(
          child: Image.asset(
            'assets/tossface/${tossfaceKey(emoji)}.png',
            width: size,
            height: size,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) => Text(emoji, style: TextStyle(fontSize: size * 0.82, height: 1)),
          ),
        ),
      ),
    );
  }
}
