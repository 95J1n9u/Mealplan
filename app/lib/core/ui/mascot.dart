import 'dart:math' as math;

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

/// 식단을 만드는 동안 깡충 뛰는 든든이.
///
/// 웅크렸다가(팔 내림) 팔을 번쩍 들며 뛰어오르고, 내려앉을 때 살짝 납작해져요.
/// 표정 PNG 두 장(basic, cheer)이 같은 구도라 번갈아 보여주면 팔이 움직이는 것처럼 보여요.
/// 기기에서 애니메이션 줄이기를 켰으면 가만히 있어요.
class MascotHop extends StatefulWidget {
  const MascotHop({super.key, this.size = 150});

  final double size;

  @override
  State<MascotHop> createState() => _MascotHopState();
}

class _MascotHopState extends State<MascotHop>
    with SingleTickerProviderStateMixin {
  // 한 번 뛰는 데 걸리는 시간
  static const _period = Duration(milliseconds: 1100);
  // 구간 (0~1): 웅크림 → 뛰어오름·내려옴 → 내려앉아 납작 → 쉼
  static const _crouchEnd = 0.14;
  static const _airEnd = 0.62;
  static const _landEnd = 0.78;

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: _period,
  )..repeat();
  bool _cached = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_cached) {
      // 처음 바뀔 때 깜빡이지 않게 두 장을 미리 읽어 둬요.
      for (final mood in [MascotMood.basic, MascotMood.cheer]) {
        precacheImage(AssetImage('assets/mascot/${mood.name}.png'), context);
      }
      _cached = true;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    if (MediaQuery.disableAnimationsOf(context)) {
      return Mascot(mood: MascotMood.cheer, size: size);
    }
    final jump = size * 0.22;
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size + jump,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final p = hopPose(_c.value);
            return Stack(
              alignment: Alignment.bottomCenter,
              children: [
                // 바닥 그림자: 높이 뜰수록 작고 옅어져요
                Positioned(
                  bottom: size * 0.12, // PNG 아래 여백이 있어서 그릇 굽 바로 밑에 오게
                  child: Opacity(
                    opacity: 0.18 * (1 - 0.6 * p.height),
                    child: Container(
                      width: size * 0.5 * (1 - 0.35 * p.height),
                      height: size * 0.07,
                      decoration: const BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.all(
                          Radius.elliptical(100, 30),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: jump * p.height,
                  child: Transform(
                    alignment: Alignment.bottomCenter,
                    transform: Matrix4.diagonal3Values(p.scaleX, p.scaleY, 1),
                    child: Image.asset(
                      'assets/mascot/${p.armsUp ? 'cheer' : 'basic'}.png',
                      width: size,
                      height: size,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.medium,
                      cacheWidth:
                          (size * MediaQuery.devicePixelRatioOf(context))
                              .round(),
                      gaplessPlayback: true,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// 깡충 뛰기 한 순간의 모습. height는 0(바닥)~1(가장 높이).
typedef HopPose = ({double height, double scaleX, double scaleY, bool armsUp});

/// t(0~1)일 때 든든이 모습: 웅크림 → 팔 들고 뛰어오름 → 내려앉아 납작 → 쉼.
HopPose hopPose(double t) {
  const crouchEnd = _MascotHopState._crouchEnd;
  const airEnd = _MascotHopState._airEnd;
  const landEnd = _MascotHopState._landEnd;
  if (t < crouchEnd) {
    final k = math.sin(math.pi * t / crouchEnd / 2); // 0 → 1
    return (
      height: 0,
      scaleX: 1 + 0.06 * k,
      scaleY: 1 - 0.08 * k,
      armsUp: false,
    );
  }
  if (t < airEnd) {
    final k = (t - crouchEnd) / (airEnd - crouchEnd); // 0 → 1
    final h = math.sin(math.pi * k);
    // 떠오를 때 살짝 길쭉하게, 꼭대기에서는 원래 모양
    final stretch = 0.05 * (1 - h);
    return (height: h, scaleX: 1 - stretch, scaleY: 1 + stretch, armsUp: true);
  }
  if (t < landEnd) {
    final k = math.sin(
      math.pi * (t - airEnd) / (landEnd - airEnd),
    ); // 0 → 1 → 0
    return (
      height: 0,
      scaleX: 1 + 0.07 * k,
      scaleY: 1 - 0.09 * k,
      armsUp: false,
    );
  }
  return (height: 0, scaleX: 1, scaleY: 1, armsUp: false);
}
