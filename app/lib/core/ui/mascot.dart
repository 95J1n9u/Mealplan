import 'package:material_ui/material_ui.dart';

/// 든든이 표정.
/// - basic: 평소 안내
/// - cheer: 시작·만드는 중처럼 힘을 줄 때 (두 팔을 번쩍)
/// - proud: 목표를 채웠거나 장보기를 다 했을 때
/// - worried: 목표와 차이가 날 때 (꾸짖지 않고 다음 행동을 권해요)
enum MascotMood { basic, cheer, proud, worried }

/// 대표 캐릭터 "든든이" (2026-12 3D 점토 스타일).
/// 굽 달린 파란 밥공기에 소복한 밥과 구운 햄(스팸) 한 장, 짧은 팔. 무광 점토 재질에 흰 스티커 테두리.
/// Blender로 만든 3D 모델을 표정마다 PNG로 렌더링해서 써요
/// (tool/mascot3d/render.py, 앱 아이콘도 같은 스크립트가 만들어요).
/// 장식이라 화면 읽기에서는 빼요.
class Mascot extends StatelessWidget {
  const Mascot({super.key, this.mood = MascotMood.basic, this.size = 120});

  final MascotMood mood;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Image.asset(
        'assets/mascot/${mood.name}.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        // 화면 크기에 맞춰 줄여서 읽어요 (메모리 절약)
        cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
        gaplessPlayback: true,
      ),
    );
  }
}
