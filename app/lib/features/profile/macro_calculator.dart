/// 목표 계산 도우미. 기기 안에서만 계산하고 키·몸무게·나이는 서버에 보내지 않아요.
library;

enum Sex { male, female }

enum Activity {
  low('거의 안 움직임', 1.2),
  light('주 1~3회 운동', 1.375),
  moderate('주 3~5회 운동', 1.55),
  high('주 6~7회 운동', 1.725);

  const Activity(this.label, this.factor);
  final String label;
  final double factor;
}

enum Goal {
  cut('감량', -400, 2.0),
  maintain('유지', 0, 1.8),
  bulk('증량', 300, 1.8);

  const Goal(this.label, this.kcalDelta, this.proteinPerKg);
  final String label;
  final int kcalDelta;
  final double proteinPerKg;
}

/// 앱과 서버가 같이 쓰는 최소 열량 (서버 MIN_KCAL과 같아야 해요).
const minKcal = 1200;

class MacroTargets {
  const MacroTargets(this.kcal, this.proteinG, this.carbG, this.fatG);
  final int kcal;
  final int proteinG;
  final int carbG;
  final int fatG;
}

/// Mifflin-St Jeor 기초대사량 × 활동 계수 ± 목표 조정.
/// 단백질은 몸무게 kg당 g, 지방은 열량의 25%, 나머지를 탄수화물로 채워요.
MacroTargets calculateTargets({
  required Sex sex,
  required int age,
  required double heightCm,
  required double weightKg,
  required Activity activity,
  required Goal goal,
}) {
  final bmr =
      10 * weightKg + 6.25 * heightCm - 5 * age + (sex == Sex.male ? 5 : -161);
  var kcal = (bmr * activity.factor + goal.kcalDelta).round();
  if (kcal < minKcal) kcal = minKcal;
  final protein = (weightKg * goal.proteinPerKg).round();
  final fat = (kcal * 0.25 / 9).round();
  var carb = ((kcal - protein * 4 - fat * 9) / 4).round();
  if (carb < 50) carb = 50;
  // 반올림 단위: 열량 10kcal
  kcal = (kcal / 10).round() * 10;
  return MacroTargets(kcal, protein, carb, fat);
}
