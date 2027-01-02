import 'package:mealplan/core/ads/banner_ad.dart';
import 'package:mealplan/core/ads/interstitial_ads.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mealplan/app.dart';
import 'package:mealplan/core/ads/rewarded_ads.dart';
import 'package:mealplan/core/billing/billing.dart';
import 'package:mealplan/core/notify/meal_reminders.dart';
import 'package:mealplan/core/api/api_client.dart';
import 'package:mealplan/core/api/repository.dart';
import 'package:mealplan/core/models/community.dart';
import 'package:mealplan/core/models/models.dart';
import 'package:mealplan/core/storage/local_store.dart';
import 'package:mealplan/core/time/clock.dart';
import 'package:mealplan/features/plan/meal_photos.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

/// 사진 기록을 기억만 해요 (파일은 [file] 하나를 같이 써요)
class FakeMealPhotos implements MealPhotos {
  FakeMealPhotos({this.saved = const [], this.file = 'none.jpg'});

  List<MealPhoto> saved;
  final String file;
  int stored = 0;
  final List<String> deleted = [];

  @override
  Future<XFile?> pick({bool gallery = false}) async => XFile(file);

  @override
  Future<List<MealPhoto>> all() async => saved;

  @override
  Future<String> store(int id, XFile photo) async {
    stored++;
    return file;
  }

  @override
  Future<void> write(List<MealPhoto> photos) async => saved = photos;

  @override
  Future<void> deleteFile(String path) async => deleted.add(path);

  @override
  Future<void> clearAll([String? account]) async => saved = [];
}

Map<String, dynamic> n(double k, double p, double c, double f) => {
  'kcal': k,
  'protein_g': p,
  'carb_g': c,
  'fat_g': f,
};

Map<String, dynamic> itemJson(
  int id,
  int dishId,
  String name,
  double k, {
  String? amountText,
}) => {
  'id': id,
  'dish_id': dishId,
  'name': name,
  'portion': 1.0,
  'grams': 200.0,
  'amount_text': amountText,
  'nutrition': n(k, k / 20, k / 8, k / 40),
};

Map<String, dynamic> mealJson(
  int id,
  int slot,
  String label,
  List<Map<String, dynamic>> items, {
  String state = 'planned',
}) {
  double sum(String key) => items.fold(
    0.0,
    (a, i) => a + ((i['nutrition'] as Map)[key] as num).toDouble(),
  );
  return {
    'id': id,
    'slot_index': slot,
    'label': label,
    'state': state,
    'totals': n(sum('kcal'), sum('protein_g'), sum('carb_g'), sum('fat_g')),
    'items': items,
    if (label == '점심') ...{
      'cost_won': 3400,
      'cost_missing': ['부추'],
    },
  };
}

Map<String, dynamic> dayJson(String date, int base) => {
  'date': date,
  'targets': n(1800, 110, 200, 55),
  'totals': n(1790, 112, 198, 54),
  'within_tolerance': true,
  'meals': [
    mealJson(base + 1, 0, '아침', [
      itemJson(base * 10 + 1, 1, '현미밥', 300, amountText: '즉석밥 1개'),
      itemJson(base * 10 + 2, 2, '닭가슴살 구이', 250),
    ]),
    mealJson(base + 2, 1, '점심', [itemJson(base * 10 + 3, 3, '제육덮밥', 650)]),
    mealJson(base + 3, 2, '저녁', [
      itemJson(base * 10 + 4, 4, '연어 스테이크', 420),
      itemJson(base * 10 + 5, 5, '시금치나물', 80),
    ]),
  ],
};

Map<String, dynamic> planJson({String status = 'ready'}) => {
  'id': 'p1',
  'period': 'week',
  'start_date': '2026-12-14',
  'status': status,
  'generator': 'rule',
  'targets': n(1800, 110, 200, 55),
  'household_size': 1,
  'request_note': null,
  'days': status == 'ready'
      ? [dayJson('2026-12-14', 100), dayJson('2026-12-15', 200)]
      : [],
};

Map<String, dynamic> shoppingJson() => {
  'plan_id': 'p1',
  'weeks': [
    {
      'week_index': 0,
      'cost_won': 23600,
      'cost_missing': ['닭가슴살'],
      'aisles': [
        {
          'aisle_code': 'meat',
          'aisle_name': '정육·계란',
          'items': [
            {
              'id': 1,
              'food_id': 10,
              'name': '닭가슴살',
              'need_g': 700.0,
              'buy_label': 'g',
              'buy_qty': 700.0,
              'leftover_g': 0.0,
              'checked': false,
              'status': 'needed',
              'keep_tip': '냉장 2일 · 늦게 먹을 양은 산 날 냉동',
            },
            {
              'id': 5,
              'food_id': 14,
              'name': '돼지고기 앞다리',
              'need_g': 300.0,
              'buy_label': null,
              'buy_qty': null,
              'leftover_g': 100.0,
              'checked': true,
              'status': 'leftover',
              'carried_until': '2026-12-20',
            },
            {
              'id': 2,
              'food_id': 11,
              'name': '달걀',
              'price_won': 6700,
              'need_g': 420.0,
              'buy_label': '10구',
              'buy_qty': 1.0,
              'leftover_g': 80.0,
              'checked': false,
              'status': 'needed',
              'buy_text': '10구',
              'need_text': '9구',
              'leftover_text': '1구',
            },
            {
              'id': 4,
              'food_id': 13,
              'name': '쪽파',
              'need_g': 10.0,
              'buy_label': 'g',
              'buy_qty': 10.0,
              'leftover_g': 0.0,
              'checked': false,
              'status': 'needed',
              'minor': true,
            },
          ],
        },
      ],
      'pantry': [
        {
          'id': 3,
          'food_id': 12,
          'name': '간장',
          'need_g': 30.0,
          'buy_label': null,
          'buy_qty': null,
          'leftover_g': null,
          'checked': false,
          'status': 'needed',
        },
      ],
    },
  ],
};

Dish makeDish(int id, String name, double k) => Dish(
  id: id,
  name: name,
  slotRole: 'main',
  cuisine: 'korean',
  servingG: 200,
  perServing: Nutrition(kcal: k, proteinG: k / 20, carbG: k / 8, fatG: k / 40),
);

/// 서버 대신 쓰는 가짜 저장소. 호출 기록을 남겨 테스트에서 확인해요.
class FakeRepository implements Repository {
  bool loggedIn = false;
  bool carryOnUpdate = true;
  bool planOffline = false;
  Profile? profile;
  int tasteCount = 0;
  Map<String, dynamic> planData = planJson();
  bool hasPlan = true;
  Object? createError;

  /// 새로 만들면 생길 다른 식단 (있으면 createPlan이 이 식단을 만들어요)
  Map<String, dynamic>? nextPlan;
  bool _nextMade = false;
  String? contact;
  List<int>? logSlots;

  /// 끼니 기록·장보기를 부른 식단 id
  final mealPlanIds = <String>[];
  final shoppingPlanIds = <String>[];
  int planPolls = 0;
  final consents = <String, bool>{};
  final calls = <String>[];
  final checked = <int, bool>{};
  ApiException? alternativesError;
  bool adRequired = false;
  bool premium = false;
  DateTime? trialExpiresAt;
  bool trialAvailable = false;
  // 광고 확인이 늦게 오는 걸 흉내 내요: 이만큼 ad_pending을 돌려줘요
  int adPending = 0;

  @override
  set onSessionExpired(void Function()? f) {}

  @override
  Future<bool> hasToken() async => loggedIn;

  @override
  Future<String?> accountId() async => loggedIn ? 'user-1' : null;

  @override
  Future<bool> loginDev([String name = 'local']) async {
    calls.add('loginDev');
    loggedIn = true;
    return true;
  }

  @override
  Future<bool> loginKakao(String accessToken) async => true;

  @override
  Future<bool> loginApple(String identityToken, String? code) async => true;

  @override
  Future<void> logout() async => loggedIn = false;

  @override
  Future<void> deleteAccount() async => loggedIn = false;

  @override
  Future<Profile?> getProfile() async => profile;

  @override
  Future<Profile> saveProfile(Profile p) async {
    calls.add('saveProfile:${p.kcal}');
    return profile = p;
  }

  @override
  Future<Set<String>> getConsents() async => {
    for (final e in consents.entries)
      if (e.value) e.key,
  };

  @override
  Future<void> setConsent(
    String type,
    bool agreed, {
    String version = 'v1',
  }) async {
    consents[type] = agreed;
  }

  @override
  Future<Entitlements> entitlements({bool refresh = false}) async =>
      Entitlements(
        premium: premium,
        adRequired: adRequired,
        appUserId: 'user-1',
        contact: contact,
        trialAvailable: trialAvailable,
        onTrial: trialExpiresAt != null,
        trialExpiresAt: trialExpiresAt,
      );

  @override
  Future<Entitlements> startTrial() async {
    calls.add('startTrial');
    premium = true;
    trialAvailable = false;
    trialExpiresAt = DateTime(2026, 12, 21, 9);
    return entitlements();
  }

  @override
  Future<String> rewardToken() async {
    calls.add('rewardToken');
    return 'ad-1';
  }

  // ── 이야기 ──
  String? nickname;
  bool communityAdmin = false;
  ApiException? writeError;
  final blocked = <String>[];
  List<ReportedItem> reported = [];
  List<Post> community = [
    Post(
      id: 2,
      kind: PostKind.place,
      title: '든든식당',
      body: '반찬이 여섯 가지나 나와요. 혼자 가기 좋아요.',
      author: '바삭한두부7',
      createdAt: DateTime(2026, 12, 14, 8, 30),
      sido: '서울',
      area: '망원동',
      menu: '제육 정식',
      likes: 3,
    ),
    Post(
      id: 1,
      kind: PostKind.tip,
      title: '두부 안 부서지게 굽는 법',
      body: '키친타월로 10분 눌러 두었다가 전분을 살짝 묻혀요.',
      author: '고소한감자3',
      createdAt: DateTime(2026, 12, 13, 9),
      comments: 1,
      commentList: [
        PostComment(
          id: 9,
          body: '해 봤는데 정말 안 부서져요!',
          author: '바삭한두부7',
          createdAt: DateTime(2026, 12, 13, 10),
        ),
      ],
    ),
  ];

  @override
  Future<CommunityMember> communityMember() async => CommunityMember(
    nickname: nickname,
    suggestion: nickname == null ? '든든한만두5' : null,
    admin: communityAdmin,
    sidos: const ['서울', '경기', '부산'],
  );

  @override
  Future<void> setNickname(String name) async {
    calls.add('setNickname:$name');
    nickname = name;
  }

  @override
  Future<(List<Post>, int?)> posts(PostFilter f, {int? before}) async => (
    [
      for (final p in community)
        if ((f.kind == null || p.kind == f.kind) &&
            (f.sido == null || p.sido == f.sido) &&
            (!f.mine || p.mine) &&
            !blocked.contains(p.author) &&
            '${p.title}${p.body}${p.area}${p.menu}'.contains(f.query))
          p,
    ],
    null,
  );

  @override
  Future<Post> post(int id) async => community.firstWhere((p) => p.id == id);

  void _putPost(Post p, {int? likes, bool? liked, List<PostComment>? list}) {
    final next = Post(
      id: p.id,
      kind: p.kind,
      title: p.title,
      body: p.body,
      author: p.author,
      createdAt: p.createdAt,
      sido: p.sido,
      area: p.area,
      menu: p.menu,
      mine: p.mine,
      likes: likes ?? p.likes,
      liked: liked ?? p.liked,
      comments: (list ?? p.commentList).length,
      commentList: list ?? p.commentList,
    );
    community = [for (final x in community) x.id == p.id ? next : x];
  }

  Post _made(int id, PostDraft d) => Post(
    id: id,
    kind: d.kind,
    title: d.title,
    body: d.body,
    author: nickname!,
    createdAt: DateTime(2026, 12, 14, 9),
    sido: d.sido,
    area: d.area,
    menu: d.menu,
    mine: true,
  );

  @override
  Future<Post> writePost(PostDraft d) async {
    if (writeError case final e?) throw e;
    calls.add('writePost:${d.kind.name}:${d.title}:${d.sido}');
    community = [_made(100 + community.length, d), ...community];
    return community.first;
  }

  @override
  Future<Post> editPost(int id, PostDraft d) async {
    final next = _made(id, d);
    community = [for (final x in community) x.id == id ? next : x];
    return next;
  }

  @override
  Future<void> deletePost(int id) async =>
      community = community.where((p) => p.id != id).toList();

  @override
  Future<void> likePost(int id, bool on) async {
    final p = await post(id);
    _putPost(p, likes: p.likes + (on ? 1 : -1), liked: on);
  }

  @override
  Future<void> addComment(int postId, String body) async {
    final p = await post(postId);
    _putPost(
      p,
      list: [
        ...p.commentList,
        PostComment(
          id: 50 + p.commentList.length,
          body: body,
          author: nickname!,
          createdAt: DateTime(2026, 12, 14, 9),
          mine: true,
        ),
      ],
    );
  }

  @override
  Future<void> deleteComment(int id) async {
    for (final p in community) {
      _putPost(p, list: p.commentList.where((c) => c.id != id).toList());
    }
  }

  @override
  Future<void> reportCommunity({
    int? postId,
    int? commentId,
    required String reason,
  }) async => calls.add('report:$postId:$commentId:$reason');

  @override
  Future<void> blockAuthor({int? postId, int? commentId}) async =>
      blocked.add((await post(postId!)).author);

  @override
  Future<List<String>> communityBlocks() async => [...blocked];

  @override
  Future<void> unblockAuthor(String nickname) async => blocked.remove(nickname);

  @override
  Future<List<ReportedItem>> reportedItems() async => reported;

  @override
  Future<void> adminAct(String action, {int? postId, int? commentId}) async {
    calls.add('admin:$action:$postId:$commentId');
    reported = [];
  }

  @override
  Future<List<FoodRef>> searchDislikes(String q) => searchFoods(q);

  @override
  Future<List<FoodRef>> searchFoods(String q) async => [
    const FoodRef(id: 7, name: '오이'),
  ];

  List<int>? savedLiked;

  @override
  Future<List<TasteDish>> tasteRound1() async => [
    for (var i = 1; i <= 6; i++)
      TasteDish(id: i, name: '입맛 메뉴 $i', slotRole: 'main', hint: '닭고기 요리'),
  ];

  @override
  Future<List<TasteDish>> tasteRound2({
    required List<int> liked,
    required List<int> disliked,
    required List<int> shown,
  }) async => [
    for (var i = 11; i <= 14; i++)
      TasteDish(id: i, name: '비슷한 메뉴 $i', slotRole: 'side', hint: '볶음'),
  ];

  @override
  Future<TasteSummary> tastePreview({
    required List<int> liked,
    required List<int> disliked,
  }) async => TasteSummary(
    likes: const ['닭고기 요리'],
    dislikes: const [],
    meals: const [
      TastePreviewMeal(label: '점심', items: [(name: '닭가슴살 구이', grams: 150)]),
    ],
    totals: const Nutrition(kcal: 1800, proteinG: 120, carbG: 200, fatG: 55),
  );

  @override
  Future<TasteSummary> getTaste() async =>
      TasteSummary(likes: const [], dislikes: const [], count: tasteCount);

  @override
  Future<TasteSummary> saveTaste({
    required List<int> liked,
    required List<int> disliked,
  }) async {
    calls.add('saveTaste:${liked.join(',')}');
    tasteCount = liked.length + disliked.length;
    savedLiked = liked;
    return const TasteSummary(likes: ['닭고기 요리'], dislikes: []);
  }

  @override
  Future<List<Dish>> searchDishes(String q, {String? role}) async => [
    makeDish(9, '편의점 샌드위치', 420),
  ];

  /// 최근에 먹은 끼니 (기본은 없음)
  List<RecentMeal> recent = [];

  @override
  Future<List<RecentMeal>> recentEaten(String label) async => recent;

  @override
  Future<List<EatOutMenu>> eatOutMenus() async => [
    for (final (name, category, kcal) in [
      ('비빔밥', '한식', 620.0),
      ('쌀국수', '아시안', 480.0),
      ('짜장면', '중식', 800.0),
    ])
      EatOutMenu(
        name: name,
        category: category,
        perServing: makeDish(9, name, kcal).perServing,
        servingG: 500,
      ),
  ];

  @override
  Future<List<EatenOption>> searchEaten(String q) async => [
    EatenOption(
      group: 'processed',
      dishId: null,
      name: '편의점 샌드위치',
      maker: null,
      perServing: makeDish(9, '편의점 샌드위치', 420).perServing,
      servingG: 200,
    ),
    EatenOption(
      group: 'home',
      dishId: 9,
      name: '달걀 샌드위치',
      maker: null,
      perServing: makeDish(9, '달걀 샌드위치', 420).perServing,
      servingG: null,
    ),
  ];

  @override
  Future<PlanDay> addSnack(String planId, DateTime day) async {
    calls.add('addSnack');
    return PlanDay.fromJson(
      (planData['days'] as List).first as Map<String, dynamic>,
    );
  }

  int _extraId = 0;

  Map<String, dynamic> _dayOn(DateTime day) => (planData['days'] as List)
      .cast<Map<String, dynamic>>()
      .firstWhere((d) => DateTime.parse(d['date'] as String) == day);

  /// 하루의 식단에 없는 음식을 바꾸고 합계를 다시 더해요
  PlanDay _setExtras(Map<String, dynamic> day, List<dynamic> extras) {
    day['extras'] = extras;
    planData = {
      ...planData,
      'days': [
        for (final d in planData['days'] as List)
          (d as Map)['date'] == day['date'] ? day : d,
      ],
    };
    return PlanDay.fromJson(day);
  }

  @override
  Future<PlanDay> addExtras(
    String planId,
    DateTime day,
    List<MealItemInput> items, {
    String label = '간식',
  }) async {
    calls.add('addExtras:$planId:$label:${items.length}');
    final d = {..._dayOn(day)};
    return _setExtras(d, [
      ...d['extras'] as List? ?? const [],
      for (final v in items)
        {
          'id': ++_extraId,
          'slot_label': label,
          'dish_id': v is DishItemInput ? v.dishId : null,
          'name': v is CustomItemInput ? v.name : '메뉴',
          'portion': 1,
          'nutrition': n(200, 5, 30, 6),
        },
    ]);
  }

  @override
  Future<PlanDay> removeExtra(String planId, int extraId) async {
    calls.add('removeExtra:$planId:$extraId');
    final d = {
      ...(planData['days'] as List).cast<Map<String, dynamic>>().firstWhere(
        (d) => (d['extras'] as List? ?? const []).any(
          (e) => (e as Map)['id'] == extraId,
        ),
      ),
    };
    return _setExtras(d, [
      for (final e in d['extras'] as List)
        if ((e as Map)['id'] != extraId) e,
    ]);
  }

  List<FridgeItem> fridgeItems = [];

  @override
  Future<List<FridgeItem>> fridge(String planId) async => fridgeItems;

  @override
  Future<void> markFridge(String planId, int foodId, bool gone) async =>
      calls.add('markFridge:$foodId:$gone');

  @override
  Future<List<PantryFood>> pantry() async => const [
    PantryFood(id: 1, name: '쌀', aisleCode: 'grain', on: true, isDefault: true),
  ];

  @override
  Future<List<PantryFood>> savePantry(List<int> foodIds) async {
    calls.add('savePantry:${foodIds.join(',')}');
    return pantry();
  }

  @override
  Future<List<String>> mainIngredients() async => const ['닭가슴살', '두부'];

  @override
  Future<PhotoResult> photoEaten(String imageB64) async {
    final options = await searchEaten('샌드위치');
    return PhotoResult(
      names: const ['햄 샌드위치'],
      options: options,
      foods: [
        PhotoFood(
          name: '햄 샌드위치',
          search: '샌드위치',
          portion: 1.5,
          box: const [0.1, 0.1, 0.6, 0.6],
          options: options,
        ),
      ],
    );
  }

  @override
  Future<CoachMessage> coachChat(List<CoachMessage> history) async {
    calls.add('coach:${history.length}');
    return const CoachMessage(
      role: 'assistant',
      text: '오늘은 **단백질**을 조금 더 챙겨 봐요.',
      used: ['오늘 식단과 기록 참고'],
    );
  }

  @override
  Future<WeeklyReport> weeklyReport() async => const WeeklyReport(
    days: 3,
    recordedDays: 2,
    proteinDays: 1,
    avgKcal: 2100,
    avgProtein: 120,
    targetKcal: 2200,
    targetProtein: 140,
    skippedMeals: 1,
    tips: ['단백질이 하루 평균 20g 모자랐어요.'],
    recordedMeals: 7,
    totalMeals: 9,
  );

  @override
  Future<DishDetail> dish(int id) async => DishDetail(
    dish: makeDish(id, '메뉴 $id', 300),
    allergens: const ['egg'],
    ingredients: const [DishIngredient(name: '달걀', grams: 50, eaten: true)],
    video: videoReported.contains(id) ? null : videos[id],
  );

  /// 메뉴 id → 요리 영상 (없으면 '준비 중')
  Map<int, DishVideo> videos = {};
  final videoReported = <int>{};

  @override
  Future<void> reportVideo(int dishId) async => videoReported.add(dishId);

  /// 보낸 의견 (종류, 글). [feedbackError]가 있으면 못 보내요.
  final feedback = <(String, String)>[];
  Object? feedbackError;

  @override
  Future<void> sendFeedback({
    required String kind,
    required String text,
    required String platform,
  }) async {
    if (feedbackError case final e?) throw e;
    feedback.add((kind, text));
  }

  @override
  Future<String> createPlan({
    required String period,
    required DateTime startDate,
    String? note,
    MealPrep? mealPrep,
    bool lunchbox = false,
    bool easyCooking = true,
    String? adToken,
    List<int>? logSlots,
    List<int> skipSlots = const [],
    List<String> haveItems = const [],
  }) async {
    if (createError != null) throw createError!;
    if (adToken != null && adPending > 0) {
      adPending--;
      throw const ApiException(409, 'ad_pending', '광고 확인을 기다리고 있어요');
    }
    this.logSlots = logSlots;
    calls.add(
      'createPlan:$period'
      '${adToken == null ? '' : ':ad=$adToken'}'
      '${mealPrep == null ? '' : ':prep=${mealPrep.slots.join(',')}x${mealPrep.batchDays}'}'
      '${lunchbox ? ':lunchbox' : ''}'
      '${easyCooking ? '' : ':notEasy'}',
    );
    hasPlan = true;
    if (nextPlan case final n?) {
      _nextMade = true;
      return n['id'] as String;
    }
    return 'p1';
  }

  @override
  Future<List<PlanSummary>> plans() async => hasPlan
      ? [
          PlanSummary(
            id: 'p1',
            period: 'week',
            startDate: DateTime(2026, 12, 14),
            days: 7,
            status: 'ready',
            createdAt: DateTime(2026, 12, 14),
          ),
        ]
      : [];

  @override
  Future<void> deletePlan(String id) async {
    calls.add('deletePlan:$id');
    hasPlan = false;
  }

  @override
  Future<(Plan, Map<String, dynamic>)> plan(String id) async {
    planPolls++;
    if (planOffline) throw const ApiException(0, 'offline', '인터넷 연결 없음');
    if (_nextMade && id == nextPlan!['id']) {
      return (Plan.fromJson(nextPlan!), nextPlan!);
    }
    return (Plan.fromJson(planData), planData);
  }

  @override
  Future<MealUpdateResult> updateMeal(
    String planId,
    int mealId, {
    required String state,
    List<MealItemInput>? items,
  }) async {
    calls.add('updateMeal:$mealId:$state:${items?.length}');
    mealPlanIds.add(planId);
    final days = [...planData['days'] as List];
    final at = days.indexWhere(
      (d) =>
          ((d as Map)['meals'] as List).any((m) => (m as Map)['id'] == mealId),
    );
    final i = at < 0 ? 0 : at;
    final day = Map<String, dynamic>.from(days[i] as Map<String, dynamic>);
    day['meals'] = [
      for (final m in day['meals'] as List)
        (m as Map<String, dynamic>)['id'] == mealId
            ? <String, dynamic>{
                ...m,
                'state': state,
                if (items != null)
                  'items': [
                    for (final (i, v) in items.indexed)
                      itemJson(
                        9000 + i,
                        v is DishItemInput ? v.dishId : 0,
                        v is CustomItemInput ? v.name : '메뉴',
                        100,
                      ),
                  ],
              }
            : m,
    ];
    days[i] = day;
    planData = {...planData, 'days': days};
    return MealUpdateResult(
      day: PlanDay.fromJson(day),
      carryOver: !carryOnUpdate
          ? null
          : CarryOver(
              date: DateTime(2026, 12, 15),
              proteinG: 20,
              message: '오늘 단백질이 20g 부족해서 내일 저녁에 조금 더 넣었어요.',
            ),
      shoppingChanged: true,
    );
  }

  @override
  Future<List<Alternative>> alternatives(
    String planId,
    int mealId,
    int itemId, {
    String? note,
  }) async {
    calls.add('alternatives:$itemId:${note ?? ''}');
    if (alternativesError != null) throw alternativesError!;
    return [
      for (final (i, name) in ['두부조림', '고등어구이', '닭갈비'].indexed)
        Alternative(
          dish: makeDish(50 + i, name, 250.0 + i * 30),
          portion: 1.0,
          dayTotals: const Nutrition(
            kcal: 1800,
            proteinG: 111,
            carbG: 201,
            fatG: 55,
          ),
          withinTolerance: i != 2,
        ),
    ];
  }

  @override
  Future<PlanDay> swap(
    String planId,
    int mealId,
    int itemId,
    int dishId,
  ) async {
    calls.add('swap:$itemId:$dishId');
    return PlanDay.fromJson(
      (planData['days'] as List).first as Map<String, dynamic>,
    );
  }

  @override
  Future<(ShoppingList, Map<String, dynamic>)> shopping(String planId) async {
    shoppingPlanIds.add(planId);
    final raw = {...shoppingJson(), 'plan_id': planId};
    return (ShoppingList.fromJson(raw), raw);
  }

  @override
  Future<NextLeftovers> nextLeftovers(String planId) async {
    calls.add('nextLeftovers:$planId');
    return NextLeftovers(
      startDate: DateTime(2026, 12, 21),
      items: [
        Leftover(name: '돼지고기 앞다리', grams: 400, lastDay: DateTime(2027, 1, 13)),
        Leftover(name: '양파', grams: 150, lastDay: DateTime(2026, 12, 28)),
      ],
    );
  }

  @override
  Future<void> checkShopping(String planId, int itemId, bool c) async {
    checked[itemId] = c;
  }
}

/// 가짜 저장소로 앱 전체를 띄워요. ready=true면 로그인·동의·목표까지 끝난 상태예요.
/// 광고를 띄우지 않고 결과만 정해요.
class FakeRewardedAds implements RewardedAds {
  bool earn = true;
  bool unavailable = false;
  final shown = <String>[];

  @override
  Future<bool> show({required String customData}) async {
    if (unavailable) throw const AdUnavailable();
    shown.add(customData);
    return earn;
  }
}

class FakeReminders implements MealReminders {
  bool on = false;
  bool allow = true;
  Plan? synced;

  @override
  Future<bool> enable() async => on = allow;

  @override
  Future<void> disable() async => on = false;

  @override
  Future<void> sync(Plan plan) async => synced = plan;

  @override
  Future<bool> flush() async => false;
}

/// 스토어 결제를 흉내 내요. 사면 서버(가짜 저장소)가 유료로 바뀌어요.
class FakeBilling implements Billing {
  FakeBilling(this.repo);

  final FakeRepository repo;
  final calls = <String>[];
  bool cancel = false;

  @override
  bool get available => true;

  @override
  Future<List<SubscriptionOffer>> offers(String appUserId) async => const [
    SubscriptionOffer(yearly: true, price: '₩49,000', perMonth: '₩4,083'),
    SubscriptionOffer(yearly: false, price: '₩5,900'),
  ];

  @override
  Future<void> buy(String appUserId, SubscriptionOffer offer) async {
    if (cancel) throw const BillingException('결제를 취소했어요', cancelled: true);
    calls.add('buy:$appUserId:${offer.yearly ? 'yearly' : 'monthly'}');
    repo.premium = true;
  }

  @override
  Future<void> restore(String appUserId) async =>
      calls.add('restore:$appUserId');

  @override
  Future<void> logOut() async => calls.add('logOut');
}

Future<(FakeRepository, MemoryStore)> pumpApp(
  WidgetTester tester, {
  bool ready = true,
  FakeRepository? repo,
  Profile? profile,
  int tasteCount = 3,
  FakeRewardedAds? ads,
  FakeBilling? billing,
  FakeReminders? reminders,
  DateTime? now,
  MemoryStore? memory,
  FakeMealPhotos? photos,
}) async {
  final r = repo ?? FakeRepository();
  final store = memory ?? MemoryStore();
  if (ready) {
    r.loggedIn = true;
    r.profile =
        profile ??
        const Profile(
          kcal: 1800,
          proteinG: 110,
          carbG: 200,
          fatG: 55,
          goalType: 'maintain',
        );
    r.tasteCount = tasteCount;
    await store.setBool(Keys.introSeen, true);
    await store.setBool('consent_done', true);
  }
  await tester.binding.setSurfaceSize(const Size(420, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        repositoryProvider.overrideWithValue(r),
        localStoreProvider.overrideWithValue(store),
        rewardedAdsProvider.overrideWithValue(ads ?? FakeRewardedAds()),
        billingProvider.overrideWithValue(billing ?? FakeBilling(r)),
        mealRemindersProvider.overrideWithValue(reminders ?? FakeReminders()),
        bannerAdsProvider.overrideWithValue(false),
        swapAdsProvider.overrideWithValue(NoSwapAds()),
        mealPhotosProvider.overrideWithValue(photos ?? FakeMealPhotos()),
        // 가짜 식단이 12월 14일에 시작해서, 첫날 탭이 열리게 날짜를 고정해요
        clockProvider.overrideWithValue(() => now ?? DateTime(2026, 12, 14, 9)),
      ],
      child: const MealPlanApp(),
    ),
  );
  await tester.pumpAndSettle();
  return (r, store);
}
