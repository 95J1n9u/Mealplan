// 서버 API(/docs의 OpenAPI) 모양에 맞춘 앱 모델이에요.
// 서버 스키마: backend/app/schemas/api.py

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;
double? _dn(Object? v) => (v as num?)?.toDouble();

class Nutrition {
  const Nutrition({
    required this.kcal,
    required this.proteinG,
    required this.carbG,
    required this.fatG,
  });

  factory Nutrition.fromJson(Map<String, dynamic> j) => Nutrition(
    kcal: _d(j['kcal']),
    proteinG: _d(j['protein_g']),
    carbG: _d(j['carb_g']),
    fatG: _d(j['fat_g']),
  );

  static const zero = Nutrition(kcal: 0, proteinG: 0, carbG: 0, fatG: 0);

  final double kcal;
  final double proteinG;
  final double carbG;
  final double fatG;

  Map<String, dynamic> toJson() => {
    'kcal': kcal,
    'protein_g': proteinG,
    'carb_g': carbG,
    'fat_g': fatG,
  };
}

// ── 내 정보 ──────────────────────────────────────────────────────────

const cuisineNames = {
  'korean': '한식',
  'western': '양식',
  'chinese': '중식',
  'japanese': '일식',
  'other': '기타',
};

/// 서버 app/allergens.py의 ALLERGENS와 같은 순서예요.
const allergenNames = {
  'egg': '달걀',
  'milk': '우유',
  'buckwheat': '메밀',
  'peanut': '땅콩',
  'soybean': '대두',
  'wheat': '밀',
  'mackerel': '고등어',
  'crab': '게',
  'shrimp': '새우',
  'pork': '돼지고기',
  'peach': '복숭아',
  'tomato': '토마토',
  'sulfite': '아황산류',
  'walnut': '호두',
  'chicken': '닭고기',
  'beef': '쇠고기',
  'squid': '오징어·두족류',
  'shellfish': '조개류',
  'pine_nut': '잣',
  'fish': '생선류',
  'tree_nut': '견과류',
};

class Profile {
  const Profile({
    required this.kcal,
    required this.proteinG,
    required this.carbG,
    required this.fatG,
    this.mealsPerDay = 3,
    this.goalType,
    this.householdSize = 1,
    this.allergenCodes = const [],
    this.dislikeFoodIds = const [],
    this.cuisines = const [],
    this.dislikeFoods = const [],
  });

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
    kcal: (j['kcal'] as num).toInt(),
    proteinG: _d(j['protein_g']),
    carbG: _d(j['carb_g']),
    fatG: _d(j['fat_g']),
    mealsPerDay: (j['meals_per_day'] as num?)?.toInt() ?? 3,
    goalType: j['goal_type'] as String?,
    householdSize: (j['household_size'] as num?)?.toInt() ?? 1,
    allergenCodes: List<String>.from(j['allergen_codes'] as List? ?? []),
    dislikeFoodIds: [
      for (final v in j['dislike_food_ids'] as List? ?? []) (v as num).toInt(),
    ],
    cuisines: List<String>.from(j['cuisines'] as List? ?? []),
    dislikeFoods: [
      for (final f in j['dislike_foods'] as List? ?? [])
        FoodRef.fromJson(f as Map<String, dynamic>),
    ],
  );

  final int kcal;
  final double proteinG;
  final double carbG;
  final double fatG;
  final int mealsPerDay;

  /// 목표 방향: diet / maintain / muscle (없으면 숫자만 직접 넣은 거예요)
  final String? goalType;
  final int householdSize;
  final List<String> allergenCodes;
  final List<int> dislikeFoodIds;
  final List<String> cuisines;

  /// 싫어하는 재료 이름 (서버가 함께 돌려줘요. 보낼 때는 id만 써요)
  final List<FoodRef> dislikeFoods;

  Map<String, dynamic> toJson() => {
    'kcal': kcal,
    'protein_g': proteinG,
    'carb_g': carbG,
    'fat_g': fatG,
    'meals_per_day': mealsPerDay,
    'goal_type': goalType,
    'household_size': householdSize,
    'allergen_codes': allergenCodes,
    'dislike_food_ids': dislikeFoodIds,
    'cuisines': cuisines,
  };
}

class Entitlements {
  const Entitlements({
    required this.premium,
    this.aiPlanAvailable = true,
    this.adRequired = false,
    this.appUserId,
    this.expiresAt,
    this.productId,
    this.kakaoId,
    this.contact,
    this.trialAvailable = false,
    this.onTrial = false,
    this.trialExpiresAt,
  });

  factory Entitlements.fromJson(Map<String, dynamic> j) => Entitlements(
    premium: j['premium'] as bool? ?? false,
    aiPlanAvailable: j['ai_plan_available'] as bool? ?? true,
    adRequired: j['ad_required'] as bool? ?? false,
    appUserId: j['app_user_id'] as String?,
    expiresAt: j['expires_at'] == null
        ? null
        : DateTime.parse(j['expires_at'] as String),
    productId: j['product_id'] as String?,
    kakaoId: j['kakao_id'] as String?,
    contact: j['contact'] as String?,
    trialAvailable: j['trial_available'] as bool? ?? false,
    onTrial: j['on_trial'] as bool? ?? false,
    trialExpiresAt: j['trial_expires_at'] == null
        ? null
        : DateTime.parse(j['trial_expires_at'] as String),
  );

  /// 카드 없이 받는 7일 체험권을 받을 수 있는지 (계정당 한 번)
  final bool trialAvailable;
  final bool onTrial;
  final DateTime? trialExpiresAt;

  /// 체험이 며칠 남았는지 (마지막 날은 1일). 체험 중이 아니면 null.
  int? trialDaysLeft(DateTime now) => !onTrial || trialExpiresAt == null
      ? null
      : (trialExpiresAt!.difference(now).inMinutes / (24 * 60)).ceil().clamp(
          1,
          99,
        );

  /// 문의하기가 메일을 보낼 주소. 서버에 없으면 메뉴를 숨겨요.
  final String? contact;

  /// 내 카카오 회원번호 (개발 빌드 설정에서 점검용 계정 등록에 써요)
  final String? kakaoId;

  final bool premium;

  /// 다음 식단을 AI로 만들 수 있는지. 무료는 첫 식단만이고, 그 뒤로는 기본(규칙) 식단이에요.
  final bool aiPlanAvailable;

  /// 식단을 만들기 전에 보상형 광고를 봐야 하는지 (무료).
  final bool adRequired;

  /// 결제(RevenueCat)에 쓰는 내 사용자 id.
  final String? appUserId;
  final DateTime? expiresAt;
  final String? productId;
}

// ── 재료와 메뉴 ──────────────────────────────────────────────────────

class FoodRef {
  const FoodRef({required this.id, required this.name});

  factory FoodRef.fromJson(Map<String, dynamic> j) =>
      FoodRef(id: (j['id'] as num).toInt(), name: j['name'] as String);

  final int id;
  final String name;
}

const slotRoleNames = {
  'staple': '밥·주식',
  'main': '메인',
  'side': '반찬',
  'soup': '국',
  'one_dish': '한 그릇',
  'snack': '간식',
};

class Dish {
  const Dish({
    required this.id,
    required this.name,
    required this.slotRole,
    required this.cuisine,
    required this.servingG,
    required this.perServing,
  });

  factory Dish.fromJson(Map<String, dynamic> j) => Dish(
    id: (j['id'] as num).toInt(),
    name: j['name'] as String,
    slotRole: j['slot_role'] as String? ?? '',
    cuisine: j['cuisine'] as String? ?? '',
    servingG: _dn(j['serving_g']),
    perServing: Nutrition.fromJson(j['per_serving'] as Map<String, dynamic>),
  );

  final int id;
  final String name;
  final String slotRole;
  final String cuisine;
  final double? servingG;
  final Nutrition perServing;
}

class DishIngredient {
  const DishIngredient({
    required this.name,
    required this.grams,
    required this.eaten,
    this.unit,
    this.unitG,
  });

  factory DishIngredient.fromJson(Map<String, dynamic> j) => DishIngredient(
    name: j['name'] as String,
    grams: _d(j['grams']),
    eaten: j['eaten'] as bool? ?? true,
    unit: j['unit'] as String?,
    unitG: _dn(j['unit_g']),
  );

  final String name;
  final double grams;
  final bool eaten;

  /// 부엌 단위(큰술·개·쪽·장)와 그 단위 하나의 g (없으면 그램만 보여줘요)
  final String? unit;
  final double? unitG;
}

/// 메뉴 요리 영상 (유튜브). 서버가 매일 영상이 없는 메뉴를 찾아 붙여요.
class DishVideo {
  const DishVideo({
    required this.youtubeId,
    this.title = '',
    this.channel = '',
  });

  factory DishVideo.fromJson(Map<String, dynamic> j) => DishVideo(
    youtubeId: j['youtube_id'] as String,
    title: j['title'] as String? ?? '',
    channel: j['channel'] as String? ?? '',
  );

  final String youtubeId;
  final String title;
  final String channel;

  String get thumbnailUrl => 'https://i.ytimg.com/vi/$youtubeId/hqdefault.jpg';
  String get watchUrl => 'https://www.youtube.com/watch?v=$youtubeId';
}

class DishDetail {
  const DishDetail({
    required this.dish,
    required this.allergens,
    required this.ingredients,
    this.prepMinutes,
    this.effort = 'normal',
    this.video,
    this.steps = const [],
  });

  factory DishDetail.fromJson(Map<String, dynamic> j) => DishDetail(
    dish: Dish.fromJson(j),
    allergens: List<String>.from(j['allergens'] as List? ?? []),
    ingredients: [
      for (final i in j['ingredients'] as List? ?? [])
        DishIngredient.fromJson(i as Map<String, dynamic>),
    ],
    prepMinutes: (j['prep_minutes'] as num?)?.toInt(),
    effort: j['effort'] as String? ?? 'normal',
    video: switch (j['video']) {
      final Map<String, dynamic> v => DishVideo.fromJson(v),
      _ => null,
    },
    steps: List<String>.from(j['steps'] as List? ?? []),
  );

  final Dish dish;
  final List<String> allergens;
  final List<DishIngredient> ingredients;

  /// 조리 시간(분). 모르면 null
  final int? prepMinutes;

  /// 만들기 난이도: easy, normal, hard
  final String effort;

  /// 요리 영상. 아직 없으면 null ('준비 중'을 보여줘요)
  final DishVideo? video;

  /// 만드는 순서 글. 영상이 없을 때 대신 보여줘요 (없으면 빈 목록)
  final List<String> steps;

  String get effortKo => switch (effort) {
    'easy' => '쉬운 요리',
    'hard' => '손이 가는 요리',
    _ => '보통 요리',
  };
}

// ── 식단 ────────────────────────────────────────────────────────────

class PlanSummary {
  const PlanSummary({
    required this.id,
    required this.period,
    required this.startDate,
    required this.days,
    required this.status,
    required this.createdAt,
  });

  factory PlanSummary.fromJson(Map<String, dynamic> j) => PlanSummary(
    id: j['id'] as String,
    period: j['period'] as String,
    startDate: DateTime.parse(j['start_date'] as String),
    days: (j['days'] as num).toInt(),
    status: j['status'] as String,
    createdAt: DateTime.parse(j['created_at'] as String),
  );

  final String id;
  final String period;
  final DateTime startDate;
  final int days;
  final String status;
  final DateTime createdAt;
}

class PlanItem {
  const PlanItem({
    required this.id,
    required this.dishId,
    required this.name,
    required this.portion,
    required this.grams,
    required this.nutrition,
    this.amountText,
  });

  factory PlanItem.fromJson(Map<String, dynamic> j) => PlanItem(
    id: (j['id'] as num).toInt(),
    dishId: (j['dish_id'] as num?)?.toInt(),
    name: j['name'] as String,
    portion: _d(j['portion']),
    grams: _dn(j['grams']),
    nutrition: Nutrition.fromJson(j['nutrition'] as Map<String, dynamic>),
    amountText: j['amount_text'] as String?,
  );

  final int id;
  final int? dishId;
  final String name;
  final double portion;
  final double? grams;
  final Nutrition nutrition;

  /// 생활 단위 양 (즉석밥 1개, 고등어 반 마리, 1인분 반)
  final String? amountText;

  bool get isCustom => dishId == null;

  /// 화면에 보여 줄 양: "즉석밥 1개 · 210g". 직접 입력한 메뉴는 "직접 입력".
  String? get amountLabel {
    if (isCustom) return '직접 입력';
    final g = grams == null ? null : '${_fmtG(grams!)}g';
    if (amountText == null) return g;
    return g == null ? amountText : '$amountText · $g';
  }

  /// 이 메뉴 그대로 서버에 다시 적을 때
  MealItemInput toInput() => isCustom
      ? CustomItemInput(
          name: name,
          kcal: nutrition.kcal,
          proteinG: nutrition.proteinG,
          carbG: nutrition.carbG,
          fatG: nutrition.fatG,
        )
      : DishItemInput(dishId: dishId!, portion: portion <= 0 ? 1 : portion);
}

/// 어제까지의 날인지 (오늘은 아직 먹는 중이에요)
bool isPastDay(PlanDay day, DateTime now) =>
    day.date.isBefore(DateTime(now.year, now.month, now.day));

/// 그날 먹은 것의 합계: 먹음으로 표시한 끼니와 식단에 없는 음식.
/// 체크하지 않은 끼니는 날이 지나도 먹은 걸로 치지 않아요. 먹은 게 없으면 null이에요.
Nutrition? eatenTotals(PlanDay day) {
  final eaten = [
    for (final m in day.meals)
      if (m.state == 'eaten') m.totals,
    for (final e in day.extras) e.nutrition,
  ];
  if (eaten.isEmpty) return null;
  return Nutrition(
    kcal: eaten.fold(0.0, (a, n) => a + n.kcal),
    proteinG: eaten.fold(0.0, (a, n) => a + n.proteinG),
    carbG: eaten.fold(0.0, (a, n) => a + n.carbG),
    fatG: eaten.fold(0.0, (a, n) => a + n.fatG),
  );
}

const mealStateNames = {
  'planned': '계획',
  'locked': '고정',
  'eaten': '먹음',
  'skipped': '안 먹음',
  'log': '먹고 기록',
};

class Meal {
  const Meal({
    required this.id,
    required this.slotIndex,
    required this.label,
    required this.state,
    required this.totals,
    required this.items,
    this.cost,
  });

  factory Meal.fromJson(Map<String, dynamic> j) => Meal(
    id: (j['id'] as num).toInt(),
    slotIndex: (j['slot_index'] as num).toInt(),
    label: j['label'] as String,
    state: j['state'] as String,
    totals: Nutrition.fromJson(j['totals'] as Map<String, dynamic>),
    items: [
      for (final i in j['items'] as List? ?? [])
        PlanItem.fromJson(i as Map<String, dynamic>),
    ],
    cost: Cost.fromJson(j),
  );

  final int id;
  final int slotIndex;
  final String label;
  final String state;
  final Nutrition totals;
  final List<PlanItem> items;

  /// 재료를 쓰는 만큼의 어림 값. 서버가 값을 모르면 없어요.
  final Cost? cost;
}

/// 재료 값 어림 (서버가 공공데이터 가격으로 계산해요)
class Cost {
  const Cost(this.won, [this.missing = const []]);

  static Cost? fromJson(Map<String, dynamic> j) => switch (j['cost_won']) {
    final num won => Cost(won.toInt(), [
      for (final n in j['cost_missing'] as List? ?? []) n as String,
    ]),
    _ => null,
  };

  final int won;

  /// 값을 몰라서 뺀 재료 이름
  final List<String> missing;

  /// "약 3,400원", 뺀 재료가 있으면 "약 3,400원 (부추 빼고)"
  String get label {
    final base = '약 ${wonText(won)}';
    return switch (missing) {
      [] => base,
      [final one] => '$base ($one 빼고)',
      [final first, ...] => '$base ($first 등 ${missing.length}가지 빼고)',
    };
  }
}

/// 12,300원
String wonText(int won) {
  final s = '$won';
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return '$out원';
}

/// 식단에 없는 음식(간식·야식 등) 하나. 하루 합계에 들어가요.
class ExtraFood {
  const ExtraFood({
    required this.id,
    required this.label,
    required this.dishId,
    required this.name,
    required this.portion,
    required this.nutrition,
  });

  factory ExtraFood.fromJson(Map<String, dynamic> j) => ExtraFood(
    id: (j['id'] as num).toInt(),
    label: j['slot_label'] as String,
    dishId: (j['dish_id'] as num?)?.toInt(),
    name: j['name'] as String,
    portion: _d(j['portion']),
    nutrition: Nutrition.fromJson(j['nutrition'] as Map<String, dynamic>),
  );

  final int id;
  final String label;
  final int? dishId;
  final String name;
  final double portion;
  final Nutrition nutrition;

  /// 그대로 다시 더하기 (뺀 것 되돌리기)
  MealItemInput toInput() => dishId != null
      ? DishItemInput(dishId: dishId!, portion: portion <= 0 ? 1 : portion)
      : CustomItemInput(
          name: name,
          kcal: nutrition.kcal,
          proteinG: nutrition.proteinG,
          carbG: nutrition.carbG,
          fatG: nutrition.fatG,
        );
}

class PlanDay {
  const PlanDay({
    required this.date,
    required this.targets,
    required this.totals,
    required this.withinTolerance,
    required this.meals,
    this.extras = const [],
    this.advice,
    this.planId,
  });

  factory PlanDay.fromJson(Map<String, dynamic> j, {String? planId}) => PlanDay(
    date: DateTime.parse(j['date'] as String),
    targets: Nutrition.fromJson(j['targets'] as Map<String, dynamic>),
    totals: Nutrition.fromJson(j['totals'] as Map<String, dynamic>),
    withinTolerance: j['within_tolerance'] as bool? ?? true,
    meals: [
      for (final m in j['meals'] as List? ?? [])
        Meal.fromJson(m as Map<String, dynamic>),
    ],
    extras: [
      for (final e in j['extras'] as List? ?? [])
        ExtraFood.fromJson(e as Map<String, dynamic>),
    ],
    advice: j['advice'] == null
        ? null
        : Advice.fromJson(j['advice'] as Map<String, dynamic>),
    planId: planId,
  );

  PlanDay inPlan(String? planId) => PlanDay(
    date: date,
    targets: targets,
    totals: totals,
    withinTolerance: withinTolerance,
    meals: meals,
    extras: extras,
    advice: advice,
    planId: planId,
  );

  final DateTime date;
  final Nutrition targets;

  /// 식단 끼니 + 식단에 없는 음식
  final Nutrition totals;
  final bool withinTolerance;
  final List<Meal> meals;

  /// 식단에 없는 음식(간식·야식 등)
  final List<ExtraFood> extras;

  /// 단백질이 모자랄 것 같으면 간식 권고 (메뉴는 바꾸지 않아요)
  final Advice? advice;

  /// 이 날이 든 식단. 다음 식단을 미리 만들면 아직 안 끝난 식단의 날이 앞에 같이 있어서,
  /// 기록·바꾸기는 언제나 이 id로 보내요.
  final String? planId;
}

/// 단백질 간식 권고: "단백질이 25g 모자라요. 간식으로 프로틴 음료 등으로 채워 보세요."
class Advice {
  const Advice({required this.shortG, required this.message});

  factory Advice.fromJson(Map<String, dynamic> j) =>
      Advice(shortG: _d(j['short_g']), message: j['message'] as String);

  final double shortG;
  final String message;
}

/// 하루 끼니 수별 끼니 이름 (서버 planner/templates.py DAY_TEMPLATES와 같은 순서).
const mealSlotLabels = <int, List<String>>{
  2: ['점심', '저녁'],
  3: ['아침', '점심', '저녁'],
  4: ['아침', '점심', '저녁', '간식'],
  5: ['아침', '오전 간식', '점심', '오후 간식', '저녁'],
};

/// 밀프렙: 반복할 끼니 번호(0부터)와 며칠분씩 만들지 (2~4일).
class MealPrep {
  const MealPrep({required this.slots, required this.batchDays});

  factory MealPrep.fromJson(Map<String, dynamic> j) => MealPrep(
    slots: [for (final s in j['slots'] as List? ?? []) (s as num).toInt()],
    batchDays: (j['batch_days'] as num?)?.toInt() ?? 3,
  );

  final List<int> slots;
  final int batchDays;

  Map<String, dynamic> toJson() => {'slots': slots, 'batch_days': batchDays};
}

class Plan {
  const Plan({
    required this.id,
    required this.period,
    required this.startDate,
    required this.status,
    required this.generator,
    required this.targets,
    required this.householdSize,
    required this.requestNote,
    required this.days,
    this.mealPrep,
    this.lunchbox = false,
    this.easyCooking = false,
  });

  factory Plan.fromJson(Map<String, dynamic> j) => Plan(
    id: j['id'] as String,
    period: j['period'] as String,
    startDate: DateTime.parse(j['start_date'] as String),
    status: j['status'] as String,
    generator: j['generator'] as String?,
    targets: Nutrition.fromJson(j['targets'] as Map<String, dynamic>),
    householdSize: (j['household_size'] as num?)?.toInt() ?? 1,
    requestNote: j['request_note'] as String?,
    mealPrep: j['meal_prep'] == null
        ? null
        : MealPrep.fromJson(j['meal_prep'] as Map<String, dynamic>),
    lunchbox: j['lunchbox'] as bool? ?? false,
    easyCooking: j['easy_cooking'] as bool? ?? false,
    days: [
      for (final d in j['days'] as List? ?? [])
        PlanDay.fromJson(d as Map<String, dynamic>, planId: j['id'] as String),
    ],
  );

  final String id;
  final String period;
  final DateTime startDate;
  final String status;
  final String? generator;
  final Nutrition targets;
  final int householdSize;
  final String? requestNote;
  final List<PlanDay> days;
  final MealPrep? mealPrep;

  /// 점심은 도시락으로 짠 식단
  final bool lunchbox;

  /// 만들기 쉬운 요리 위주로 짠 식단
  final bool easyCooking;

  bool get isReady => status == 'ready';
  bool get isFailed => status == 'failed';

  /// 이 식단의 날만 (앞에 붙은 지난 식단의 남은 날은 빼고)
  List<PlanDay> get ownDays => [
    for (final d in days)
      if (d.planId == null || d.planId == id) d,
  ];

  /// 앞에 붙은 식단들 (먼저 끝나는 것부터). 어제 끝난 식단도 어제를 기록하게 하루 더 있어요.
  List<String> get earlierPlanIds => {
    for (final d in days)
      if (d.planId != null && d.planId != id) d.planId!,
  }.toList();

  /// 앞에 붙은 식단 중 오늘 이후가 남은 것
  List<String> openEarlierPlanIds(DateTime now) => {
    for (final d in days)
      if (d.planId != null && d.planId != id && !isPastDay(d, now)) d.planId!,
  }.toList();

  /// 하루를 바꾼 응답(PUT meal, swap)을 받아 그날만 갈아 끼워요.
  Plan withDay(PlanDay day) => withDays([
    for (final d in days)
      if (_sameDate(d.date, day.date)) day.inPlan(d.planId) else d,
  ]);

  Plan withDays(List<PlanDay> days) => Plan(
    id: id,
    period: period,
    startDate: startDate,
    status: status,
    generator: generator,
    targets: targets,
    householdSize: householdSize,
    requestNote: requestNote,
    mealPrep: mealPrep,
    lunchbox: lunchbox,
    easyCooking: easyCooking,
    days: days,
  );
}

bool _sameDate(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

class CarryOver {
  const CarryOver({
    required this.date,
    required this.proteinG,
    required this.message,
  });

  factory CarryOver.fromJson(Map<String, dynamic> j) => CarryOver(
    date: DateTime.parse(j['date'] as String),
    proteinG: _d(j['protein_g']),
    message: j['message'] as String,
  );

  final DateTime date;
  final double proteinG;
  final String message;
}

class MealUpdateResult {
  const MealUpdateResult({
    required this.day,
    required this.carryOver,
    required this.shoppingChanged,
    this.replannedFrom,
    this.lunchboxGone = false,
  });

  factory MealUpdateResult.fromJson(Map<String, dynamic> j) => MealUpdateResult(
    day: PlanDay.fromJson(j['day'] as Map<String, dynamic>),
    carryOver: j['carry_over'] == null
        ? null
        : CarryOver.fromJson(j['carry_over'] as Map<String, dynamic>),
    shoppingChanged: j['shopping_changed'] as bool? ?? false,
    replannedFrom: j['replanned_from'] == null
        ? null
        : DateTime.parse(j['replanned_from'] as String),
    lunchboxGone: j['lunchbox_gone'] as bool? ?? false,
  );

  final PlanDay day;
  final CarryOver? carryOver;
  final bool shoppingChanged;

  /// 짜 준 끼니를 안 먹어서 이날부터 식단을 다시 짰어요
  final DateTime? replannedFrom;

  /// 다시 짜면서 내일 도시락이 없어졌어요
  final bool lunchboxGone;
}

/// 먹은 메뉴 고르기 검색 결과. 우리 메뉴(home)는 dishId로, 식약처 음식·제품은 영양값으로 적어요.
class EatenOption {
  const EatenOption({
    required this.group,
    required this.dishId,
    required this.name,
    required this.maker,
    required this.perServing,
    required this.servingG,
  });

  factory EatenOption.fromJson(Map<String, dynamic> j) => EatenOption(
    group: j['group'] as String,
    dishId: (j['dish_id'] as num?)?.toInt(),
    name: j['name'] as String,
    maker: j['maker'] as String?,
    perServing: Nutrition.fromJson(j['per_serving'] as Map<String, dynamic>),
    servingG: _dn(j['serving_g']),
  );

  /// home: 집밥 메뉴 / dish: 식당·배달 / processed: 편의점·가공식품
  final String group;
  final int? dishId;
  final String name;
  final String? maker;
  final Nutrition perServing;
  final double? servingG;

  String get key => dishId != null ? 'd$dishId' : 'f$group$name${maker ?? ''}';
}

/// 외식 메뉴 룰렛에 나오는 메뉴. 영양은 식당 1인분 어림값이에요.
class EatOutMenu {
  const EatOutMenu({
    required this.name,
    required this.category,
    required this.perServing,
    this.servingG,
  });

  factory EatOutMenu.fromJson(Map<String, dynamic> j) => EatOutMenu(
    name: j['name'] as String,
    category: j['category'] as String,
    perServing: Nutrition.fromJson(j['per_serving'] as Map<String, dynamic>),
    servingG: _dn(j['serving_g']),
  );

  final String name;
  final String category;
  final Nutrition perServing;
  final double? servingG;

  /// 먹은 메뉴로 적을 때 (검색해서 고른 것과 같아요)
  EatenOption toOption() => EatenOption(
    group: 'dish',
    dishId: null,
    name: name,
    maker: null,
    perServing: perServing,
    servingG: servingG,
  );
}

/// 최근에 먹은 메뉴 하나. 우리 메뉴는 dishId, 나머지는 그때 적은 이름과 영양이에요.
class RecentItem {
  const RecentItem({
    required this.dishId,
    required this.name,
    required this.portion,
    required this.nutrition,
  });

  factory RecentItem.fromJson(Map<String, dynamic> j) => RecentItem(
    dishId: (j['dish_id'] as num?)?.toInt(),
    name: j['name'] as String,
    portion: _d(j['portion']),
    nutrition: Nutrition.fromJson(j['nutrition'] as Map<String, dynamic>),
  );

  final int? dishId;
  final String name;
  final double portion;

  /// 먹은 양([portion])만큼의 영양
  final Nutrition nutrition;

  Nutrition get perServing {
    final p = portion <= 0 ? 1.0 : portion;
    return Nutrition(
      kcal: nutrition.kcal / p,
      proteinG: nutrition.proteinG / p,
      carbG: nutrition.carbG / p,
      fatG: nutrition.fatG / p,
    );
  }

  MealItemInput toInput() => dishId != null
      ? DishItemInput(dishId: dishId!, portion: portion)
      : CustomItemInput(
          name: name,
          kcal: nutrition.kcal,
          proteinG: nutrition.proteinG,
          carbG: nutrition.carbG,
          fatG: nutrition.fatG,
        );

  /// 검색창에서 하나만 고를 때
  EatenOption toOption() => EatenOption(
    group: dishId != null ? 'home' : 'dish',
    dishId: dishId,
    name: name,
    maker: null,
    perServing: perServing,
    servingG: null,
  );
}

/// 최근에 먹은 끼니 (메뉴 묶음). 누르면 그대로 다시 기록해요.
class RecentMeal {
  const RecentMeal({required this.label, required this.items});

  factory RecentMeal.fromJson(Map<String, dynamic> j) => RecentMeal(
    label: j['slot_label'] as String,
    items: [
      for (final i in j['items'] as List)
        RecentItem.fromJson(i as Map<String, dynamic>),
    ],
  );

  final String label;
  final List<RecentItem> items;

  String get names => items.map((i) => i.name).join(', ');
  double get kcal => items.fold(0, (a, i) => a + i.nutrition.kcal);
}

const eatenGroupNames = {
  'home': '집밥 메뉴',
  'dish': '식당·배달',
  'processed': '편의점·가공식품',
};

/// 냉장고(짐작). 양은 보여 주지 않아요.
class FridgeItem {
  const FridgeItem({
    required this.foodId,
    required this.name,
    required this.aisleCode,
    required this.plenty,
    required this.useFirst,
    required this.freezable,
  });

  factory FridgeItem.fromJson(Map<String, dynamic> j) => FridgeItem(
    foodId: (j['food_id'] as num).toInt(),
    name: j['name'] as String,
    aisleCode: j['aisle_code'] as String,
    plenty: j['plenty'] as bool? ?? true,
    useFirst: j['use_first'] as bool? ?? false,
    freezable: j['freezable'] as bool? ?? false,
  );

  final int foodId;
  final String name;
  final String aisleCode;
  final bool plenty;
  final bool useFirst;
  final bool freezable;
}

/// 집에 있는 기본 재료 칩
class PantryFood {
  const PantryFood({
    required this.id,
    required this.name,
    required this.aisleCode,
    required this.on,
    required this.isDefault,
  });

  factory PantryFood.fromJson(Map<String, dynamic> j) => PantryFood(
    id: (j['id'] as num).toInt(),
    name: j['name'] as String,
    aisleCode: j['aisle_code'] as String,
    on: j['on'] as bool? ?? false,
    isDefault: j['default'] as bool? ?? true,
  );

  final int id;
  final String name;
  final String aisleCode;
  final bool on;
  final bool isDefault;
}

class Alternative {
  const Alternative({
    required this.dish,
    required this.portion,
    required this.dayTotals,
    required this.withinTolerance,
  });

  factory Alternative.fromJson(Map<String, dynamic> j) => Alternative(
    dish: Dish.fromJson(j['dish'] as Map<String, dynamic>),
    portion: _d(j['portion']),
    dayTotals: Nutrition.fromJson(j['day_totals'] as Map<String, dynamic>),
    withinTolerance: j['within_tolerance'] as bool? ?? true,
  );

  final Dish dish;
  final double portion;
  final Nutrition dayTotals;
  final bool withinTolerance;
}

/// 끼니를 고칠 때 보내는 항목: 카탈로그 메뉴 또는 직접 입력.
sealed class MealItemInput {
  const MealItemInput();
  Map<String, dynamic> toJson();
}

class DishItemInput extends MealItemInput {
  const DishItemInput({required this.dishId, this.portion = 1.0});
  final int dishId;
  final double portion;

  @override
  Map<String, dynamic> toJson() => {'dish_id': dishId, 'portion': portion};
}

class CustomItemInput extends MealItemInput {
  const CustomItemInput({
    required this.name,
    required this.kcal,
    this.proteinG = 0,
    this.carbG = 0,
    this.fatG = 0,
  });
  final String name;
  final double kcal;
  final double proteinG;
  final double carbG;
  final double fatG;

  @override
  Map<String, dynamic> toJson() => {
    'custom_name': name,
    'kcal': kcal,
    'protein_g': proteinG,
    'carb_g': carbG,
    'fat_g': fatG,
  };
}

// ── 장보기 ──────────────────────────────────────────────────────────

class ShoppingItem {
  const ShoppingItem({
    required this.id,
    required this.name,
    required this.needG,
    required this.buyLabel,
    required this.buyQty,
    required this.leftoverG,
    required this.checked,
    required this.status,
    this.minor = false,
    this.carriedUntil,
    this.keepTip,
    this.serverBuyText,
    this.needText,
    this.leftoverText,
    this.priceWon,
  });

  factory ShoppingItem.fromJson(Map<String, dynamic> j) => ShoppingItem(
    id: (j['id'] as num).toInt(),
    name: j['name'] as String,
    needG: _d(j['need_g']),
    buyLabel: j['buy_label'] as String?,
    buyQty: _dn(j['buy_qty']),
    leftoverG: _dn(j['leftover_g']),
    checked: j['checked'] as bool? ?? false,
    status: j['status'] as String? ?? 'needed',
    minor: j['minor'] as bool? ?? false,
    carriedUntil: j['carried_until'] == null
        ? null
        : DateTime.parse(j['carried_until'] as String),
    keepTip: j['keep_tip'] as String?,
    serverBuyText: j['buy_text'] as String?,
    needText: j['need_text'] as String?,
    leftoverText: j['leftover_text'] as String?,
    priceWon: (j['price_won'] as num?)?.toInt(),
  );

  /// 이만큼 사면 드는 돈 (어림). 값을 모르거나 이미 산 재료면 없어요.
  final int? priceWon;

  final int id;
  final String name;
  final double needG;
  final String? buyLabel;
  final double? buyQty;
  final double? leftoverG;
  final bool checked;
  final String status;

  /// 한 주에 조금만 쓰는 재료 (장식·향 내기용이 많아요). 목록에서 따로 접어 보여줘요.
  final bool minor;

  /// 지난 식단에서 사고 남아 넘겨받은 재료면 먹을 수 있는 마지막 날
  final DateTime? carriedUntil;

  /// 일주일 안에 상할 수 있는 재료의 보관 안내 ("3일 안에 먹기" 등)
  final String? keepTip;

  /// 서버가 만든 살 양 글자 ("10구", "작은 공기(130g) × 1 + 큰 공기(300g) × 2")
  final String? serverBuyText;

  /// 낱개로 파는 재료(달걀)의 필요량·남는 양 ("8구"). 없으면 g으로 보여줘요.
  final String? needText;
  final String? leftoverText;

  bool get carried => carriedUntil != null;

  bool get notNeeded => status == 'not_needed';

  /// 살 양: "300g", "2개", "10구", "정육 코너 200g"
  String get buyText {
    if (serverBuyText != null) return serverBuyText!;
    final q = buyQty;
    if (buyLabel == null || q == null) return '${needG.round()}g';
    final n = q == q.roundToDouble() ? '${q.round()}' : '$q';
    return switch (buyLabel) {
      'g' => '${n}g',
      // 정육 코너에서 100g 단위로 달아 사요 (buyQty가 무게)
      '정육 코너' => '정육 코너 ${n}g',
      '개' => '$n개',
      _ => q == 1 ? buyLabel! : '$buyLabel × $n',
    };
  }

  ShoppingItem copyWith({bool? checked}) => ShoppingItem(
    id: id,
    name: name,
    needG: needG,
    buyLabel: buyLabel,
    buyQty: buyQty,
    leftoverG: leftoverG,
    checked: checked ?? this.checked,
    status: status,
    minor: minor,
    carriedUntil: carriedUntil,
    keepTip: keepTip,
    serverBuyText: serverBuyText,
    needText: needText,
    leftoverText: leftoverText,
  );
}

class AisleGroup {
  const AisleGroup({
    required this.code,
    required this.name,
    required this.items,
  });

  factory AisleGroup.fromJson(Map<String, dynamic> j) => AisleGroup(
    code: j['aisle_code'] as String,
    name: j['aisle_name'] as String,
    items: [
      for (final i in j['items'] as List? ?? [])
        ShoppingItem.fromJson(i as Map<String, dynamic>),
    ],
  );

  final String code;
  final String name;
  final List<ShoppingItem> items;
}

class ShoppingWeek {
  const ShoppingWeek({
    required this.weekIndex,
    required this.aisles,
    required this.pantry,
    this.cost,
  });

  factory ShoppingWeek.fromJson(Map<String, dynamic> j) => ShoppingWeek(
    weekIndex: (j['week_index'] as num).toInt(),
    aisles: [
      for (final a in j['aisles'] as List? ?? [])
        AisleGroup.fromJson(a as Map<String, dynamic>),
    ],
    pantry: [
      for (final i in j['pantry'] as List? ?? [])
        ShoppingItem.fromJson(i as Map<String, dynamic>),
    ],
    cost: Cost.fromJson(j),
  );

  /// 다 사면 드는 돈 (어림. 기본 재료와 지난 식단에서 남은 재료는 빼요)
  final Cost? cost;
  final int weekIndex;
  final List<AisleGroup> aisles;
  final List<ShoppingItem> pantry;
}

class ShoppingList {
  const ShoppingList({required this.planId, required this.weeks});

  factory ShoppingList.fromJson(Map<String, dynamic> j) => ShoppingList(
    planId: j['plan_id'] as String,
    weeks: [
      for (final w in j['weeks'] as List? ?? [])
        ShoppingWeek.fromJson(w as Map<String, dynamic>),
    ],
  );

  final String planId;
  final List<ShoppingWeek> weeks;
}

// ── 입맛 (가입할 때 선호 메뉴 고르기) ──

class TasteDish {
  const TasteDish({
    required this.id,
    required this.name,
    required this.slotRole,
    required this.hint,
  });

  factory TasteDish.fromJson(Map<String, dynamic> j) => TasteDish(
    id: (j['id'] as num).toInt(),
    name: j['name'] as String,
    slotRole: j['slot_role'] as String? ?? '',
    hint: j['hint'] as String? ?? '',
  );

  final int id;
  final String name;
  final String slotRole;

  /// 메뉴 특징 (예: "닭고기 요리 · 볶음")
  final String hint;
}

class TastePreviewMeal {
  const TastePreviewMeal({required this.label, required this.items});

  factory TastePreviewMeal.fromJson(Map<String, dynamic> j) => TastePreviewMeal(
    label: j['label'] as String,
    items: [
      for (final i in j['items'] as List)
        (
          name: (i as Map<String, dynamic>)['name'] as String,
          grams: (i['grams'] as num?)?.toDouble(),
        ),
    ],
  );

  final String label;
  final List<({String name, double? grams})> items;
}

class TasteSummary {
  const TasteSummary({
    required this.likes,
    required this.dislikes,
    this.count = 0,
    this.meals = const [],
    this.totals,
  });

  factory TasteSummary.fromJson(Map<String, dynamic> j) => TasteSummary(
    likes: List<String>.from(j['likes'] as List? ?? []),
    dislikes: List<String>.from(j['dislikes'] as List? ?? []),
    count: (j['count'] as num?)?.toInt() ?? 0,
    meals: [
      for (final m in j['meals'] as List? ?? [])
        TastePreviewMeal.fromJson(m as Map<String, dynamic>),
    ],
    totals: j['totals'] == null
        ? null
        : Nutrition.fromJson(j['totals'] as Map<String, dynamic>),
  );

  final List<String> likes;
  final List<String> dislikes;

  /// 점수가 있는 메뉴 수 (0이면 아직 안 골랐어요)
  final int count;

  /// 하루 식단 예시 (미리보기에만 있어요)
  final List<TastePreviewMeal> meals;
  final Nutrition? totals;
}

String _fmtG(double v) => v.round().toString();

/// 식단이 끝나고 이어서 만들 때 넘겨 쓸 남은 재료
class Leftover {
  const Leftover({
    required this.name,
    required this.grams,
    required this.lastDay,
  });

  factory Leftover.fromJson(Map<String, dynamic> j) => Leftover(
    name: j['name'] as String,
    grams: (j['grams'] as num).toDouble(),
    lastDay: DateTime.parse(j['last_day'] as String),
  );

  final String name;
  final double grams;
  final DateTime lastDay;
}

class NextLeftovers {
  const NextLeftovers({required this.startDate, required this.items});

  factory NextLeftovers.fromJson(Map<String, dynamic> j) => NextLeftovers(
    startDate: DateTime.parse(j['start_date'] as String),
    items: [
      for (final i in j['items'] as List)
        Leftover.fromJson(i as Map<String, dynamic>),
    ],
  );

  final DateTime startDate;
  final List<Leftover> items;
}

/// 사진으로 찾은 먹은 메뉴 후보 (이름은 AI, 영양은 서버 DB 값)
class PhotoResult {
  const PhotoResult({
    required this.names,
    required this.options,
    this.foods = const [],
  });

  factory PhotoResult.fromJson(Map<String, dynamic> j) => PhotoResult(
    names: [for (final n in j['names'] as List) n as String],
    options: [
      for (final o in j['options'] as List)
        EatenOption.fromJson(o as Map<String, dynamic>),
    ],
    foods: [
      for (final f in (j['foods'] as List?) ?? const [])
        PhotoFood.fromJson(f as Map<String, dynamic>),
    ],
  );

  final List<String> names;
  final List<EatenOption> options;

  /// 음식마다: AI가 본 이름·양 단계·위치 + DB 후보
  final List<PhotoFood> foods;
}

/// 사진에서 찾은 음식 하나. 이름·양 단계·위치는 AI, 영양은 options의 DB 값이에요.
class PhotoFood {
  const PhotoFood({
    required this.name,
    required this.search,
    required this.portion,
    required this.box,
    required this.options,
  });

  factory PhotoFood.fromJson(Map<String, dynamic> j) => PhotoFood(
    name: j['name'] as String,
    search: j['search'] as String,
    portion: (j['portion'] as num).toDouble(),
    box: switch (j['box']) {
      final List b when b.length == 4 => [
        for (final v in b) (v as num).toDouble(),
      ],
      _ => null,
    },
    options: [
      for (final o in j['options'] as List)
        EatenOption.fromJson(o as Map<String, dynamic>),
    ],
  );

  /// 보이는 그대로의 이름 (예: 매운 돈코츠 라멘)
  final String name;

  /// DB에서 찾은 이름 (예: 라면)
  final String search;

  /// 양 (인분): 적게 0.7 · 보통 1 · 많이 1.5
  final double portion;

  /// 사진 위 위치 [왼, 위, 오른, 아래] (0~1)
  final List<double>? box;

  /// 맞는 DB 메뉴 후보 (첫째가 가장 맞아요)
  final List<EatenOption> options;
}

/// 주간 리포트와 코치 한마디 (구독)
class WeeklyReport {
  const WeeklyReport({
    required this.days,
    required this.recordedDays,
    required this.proteinDays,
    required this.avgKcal,
    required this.avgProtein,
    required this.targetKcal,
    required this.targetProtein,
    required this.skippedMeals,
    required this.tips,
    this.recordedMeals = 0,
    this.totalMeals = 0,
  });

  factory WeeklyReport.fromJson(Map<String, dynamic> j) => WeeklyReport(
    days: (j['days'] as num).toInt(),
    recordedDays: (j['recorded_days'] as num).toInt(),
    proteinDays: (j['protein_days'] as num).toInt(),
    avgKcal: (j['avg_kcal'] as num).toDouble(),
    avgProtein: (j['avg_protein'] as num).toDouble(),
    targetKcal: (j['target_kcal'] as num).toDouble(),
    targetProtein: (j['target_protein'] as num).toDouble(),
    skippedMeals: (j['skipped_meals'] as num).toInt(),
    tips: [for (final t in j['tips'] as List) t as String],
    recordedMeals: (j['recorded_meals'] as num?)?.toInt() ?? 0,
    totalMeals: (j['total_meals'] as num?)?.toInt() ?? 0,
  );

  final int days;

  /// 직접 기록한 끼니 수와 전체 끼니 수
  final int recordedMeals;
  final int totalMeals;
  final int recordedDays;
  final int proteinDays;
  final double avgKcal;
  final double avgProtein;
  final double targetKcal;
  final double targetProtein;
  final int skippedMeals;
  final List<String> tips;
}

/// AI 코치 대화 한 줄 (user: 내가, assistant: 든든이가). 대화는 이 폰 메모리에만 있어요.
class CoachMessage {
  const CoachMessage({
    required this.role,
    required this.text,
    this.used = const [],
  });

  final String role;
  final String text;

  /// 든든이가 답하려고 본 것 (예: 오늘 식단과 기록 참고)
  final List<String> used;

  bool get mine => role == 'user';

  Map<String, dynamic> toJson() => {'role': role, 'text': text};
}
