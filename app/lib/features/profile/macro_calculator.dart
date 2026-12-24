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

/// 목표 방향. key는 서버 goal_type과 같아요 (메뉴 용도 태그와 짝).
/// 단백질(몸무게 1kg당)은 근육 늘리기만 운동 영양 수준(2.0g), 나머지는 일반 건강식 기준으로 낮췄어요
/// (2026-12-24, 건강한 식단을 다양하게 주는 앱. 성인 권장량은 약 0.9g).
enum Goal {
  diet('diet', '체지방 줄이기', '열량은 조금 덜, 단백질은 넉넉히', '🥗', -400, 1.6),
  maintain('maintain', '지금 몸 유지하기', '먹는 만큼 쓰게 균형 있게', '⚖️', 0, 1.2),
  muscle('muscle', '근육 늘리기', '살은 조금만 찌우고 단백질을 많이', '🏋️', 200, 2.0);

  const Goal(
    this.key,
    this.label,
    this.description,
    this.emoji,
    this.kcalDelta,
    this.proteinPerKg,
  );
  final String key;
  final String label;
  final String description;
  final String emoji;
  final int kcalDelta;
  final double proteinPerKg;

  static Goal? fromKey(String? key) {
    // 체중 늘리기(bulk)는 2026-12-24 뺐어요. 예전에 고른 사람은 근육 늘리기로 보여줘요.
    if (key == 'bulk') return Goal.muscle;
    for (final g in values) {
      if (g.key == key) return g;
    }
    return null;
  }
}

/// 기기 안에만 두는 몸 정보. 서버로 보내지 않아요.
class BodyInfo {
  const BodyInfo({
    required this.sex,
    required this.age,
    required this.heightCm,
    required this.weightKg,
    required this.activity,
  });

  final Sex sex;
  final int age;
  final double heightCm;
  final double weightKg;
  final Activity activity;

  /// 계산에 쓸 수 있는 범위인지
  bool get valid =>
      age >= 14 &&
      age <= 90 &&
      heightCm >= 120 &&
      heightCm <= 230 &&
      weightKg >= 30 &&
      weightKg <= 250;

  MacroTargets targets(Goal goal) => calculateTargets(
    sex: sex,
    age: age,
    heightCm: heightCm,
    weightKg: weightKg,
    activity: activity,
    goal: goal,
  );

  Map<String, dynamic> toJson() => {
    'sex': sex.name,
    'age': age,
    'height_cm': heightCm,
    'weight_kg': weightKg,
    'activity': activity.name,
  };

  static BodyInfo? fromJson(Map<String, dynamic>? j) {
    if (j == null) return null;
    try {
      return BodyInfo(
        sex: Sex.values.byName(j['sex'] as String),
        age: (j['age'] as num).toInt(),
        heightCm: (j['height_cm'] as num).toDouble(),
        weightKg: (j['weight_kg'] as num).toDouble(),
        activity: Activity.values.byName(j['activity'] as String),
      );
    } catch (_) {
      return null;
    }
  }
}

/// 앱과 서버가 같이 쓰는 최소 열량 (서버 MIN_KCAL과 같아야 해요).
const minKcal = 1200;

class MacroTargets {
  const MacroTargets(this.kcal, this.proteinG, this.carbG, this.fatG);
  final int kcal;
  final int proteinG;
  final int carbG;
  final int fatG;

  /// 저장된 목표 숫자와 같은지 (직접 고친 숫자인지 알아볼 때 써요)
  bool sameAs(num kcal, num protein, num carb, num fat) =>
      this.kcal == kcal.round() &&
      proteinG == protein.round() &&
      carbG == carb.round() &&
      fatG == fat.round();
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
